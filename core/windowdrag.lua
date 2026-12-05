-- unrealUI :: core/windowdrag.lua
--
-- Adds a drag handle to native stock window headers so windows with no
-- Vanilla title-bar (Quest Log, Spellbook, Character, World Map, ...) can be
-- repositioned by the user, independent of unrealUI's edit/mover mode.
--
-- Reuses the Button-handle drag recipe verified in core/mover.lua (knowledge.
-- json / frames.movable_drag_requires_button_handle): a Button parented to the
-- frame it moves, SetMovable immediately before each drag, a throwaway
-- StartMoving/StopMovingOrSizing pair before the real StartMoving, and
-- SetFrameLevel to raise the handle above the frame's own content. Unlike
-- mover.lua this handle only spans the header strip -- not the whole frame --
-- so window content and buttons underneath it stay clickable, and it is
-- always active rather than gated behind edit mode.

if not UnrealUI then return end -- mobile client: see core/init.lua
local U = UnrealUI

-- Twice the former 24px strip: large enough to grab comfortably without
-- covering an excessive amount of the interactive content below the header.
-- Callers can override this per interface when its layout needs another size.
local HEADER_HEIGHT = 48
local HEADER_INSET = 26
local WINDOW_GAP = 10
local SCREEN_MARGIN = 10
-- Keep the drag surface just above the window background while allowing the
-- window's normal child controls to remain above it and receive mouse input.
-- The offset stays relative to the parent so background windows cannot jump
-- ahead merely because their drag handles were created later.
local HANDLE_LEVEL_OFFSET = 1
local dragCount = 0
local windowStates = {}
local frameStates = {}
local CapturePosition

local function IsShown(state)
  if not state or not state.frame or not state.frame.IsShown then return false end
  local ok, shown = pcall(state.frame.IsShown, state.frame)
  return ok and shown and true or false
end

local function PointFactor(point, low, high)
  if type(point) ~= "string" then return 0.5 end
  if string.find(point, low, 1, true) then return 0 end
  if string.find(point, high, 1, true) then return 1 end
  return 0.5
end

local function LayoutRatio(frame)
  local frameOk, frameScale = pcall(frame.GetEffectiveScale, frame)
  local uiOk, uiScale = pcall(UIParent.GetEffectiveScale, UIParent)
  frameScale = frameOk and tonumber(frameScale) or nil
  uiScale = uiOk and tonumber(uiScale) or nil
  if not frameScale or frameScale <= 0 or not uiScale or uiScale <= 0 then
    return 1
  end
  return frameScale / uiScale
end

-- Positions come from the window's measured edges (U.GetFramePlacement,
-- core/screenguard.lua), not from GetPoint's offsets: this client reports Y in
-- SetPoint's own sign, and U.GetFramePoint negates it, so offsets read through
-- it came back mirrored. GetFramePlacement returns offsets in the frame's own
-- anchor units; LayoutRatio maps them into the shared UIParent layout space.
local function CurrentPosition(state)
  return U.GetFramePlacement(state.frame)
end

local function WindowBounds(state, position)
  if not state or type(position) ~= "table" then return nil end

  local widthOk, width = pcall(state.frame.GetWidth, state.frame)
  local heightOk, height = pcall(state.frame.GetHeight, state.frame)
  width, height = tonumber(width), tonumber(height)
  if not widthOk or not heightOk or not width or not height or
     width <= 0 or height <= 0 then return nil end

  local x = tonumber(position.x) or 0
  local y = tonumber(position.y) or 0
  local relativePoint = position.relativePoint or position.point
  local ratio = LayoutRatio(state.frame)
  local layoutWidth, layoutHeight = U.UILayoutWidth(), U.UILayoutHeight()
  -- Every field is in UIParent's layout space, so the extent is scaled once
  -- here and the edges are built from it.
  width, height = width * ratio, height * ratio
  local left = layoutWidth * PointFactor(relativePoint, "LEFT", "RIGHT") +
               x * ratio - width * PointFactor(position.point, "LEFT", "RIGHT")
  local bottom = layoutHeight * PointFactor(relativePoint, "BOTTOM", "TOP") +
                 y * ratio - height * PointFactor(position.point, "BOTTOM", "TOP")
  return {
    left = left,
    right = left + width,
    bottom = bottom,
    top = bottom + height,
    width = width,
    height = height,
  }
end

local function Overlaps(a, b)
  return a and b and a.left < b.right and a.right > b.left and
         a.bottom < b.top and a.top > b.bottom
end

local function ClampCandidate(left, bottom, width, height)
  local minLeft, minBottom = SCREEN_MARGIN, SCREEN_MARGIN
  local maxLeft = U.UILayoutWidth() - SCREEN_MARGIN - width
  local maxBottom = U.UILayoutHeight() - SCREEN_MARGIN - height

  if maxLeft < minLeft then
    left = (U.UILayoutWidth() - width) / 2
  else
    left = math.max(minLeft, math.min(maxLeft, left))
  end
  if maxBottom < minBottom then
    bottom = (U.UILayoutHeight() - height) / 2
  else
    bottom = math.max(minBottom, math.min(maxBottom, bottom))
  end
  return left, bottom
end

local function CandidateIsClear(candidate, blockers)
  local i
  for i = 1, table.getn(blockers) do
    if Overlaps(candidate, blockers[i]) then return false end
  end
  return true
end

local function AddCandidate(candidates, original, blockers, left, bottom)
  left, bottom = ClampCandidate(left, bottom, original.width, original.height)
  local candidate = {
    left = left,
    right = left + original.width,
    bottom = bottom,
    top = bottom + original.height,
    width = original.width,
    height = original.height,
  }
  if not CandidateIsClear(candidate, blockers) then return end

  candidate.distance = math.abs(left - original.left) +
                       math.abs(bottom - original.bottom)
  table.insert(candidates, candidate)
end

local function ApplyBottomLeft(state, left, bottom)
  local ratio = LayoutRatio(state.frame)
  return U.ApplyFramePoint(state.frame, {
    point = "BOTTOMLEFT",
    relativePoint = "BOTTOMLEFT",
    x = left / ratio,
    y = bottom / ratio,
  })
end

-- If neither side of a centred first window has enough room, moving only the
-- second window cannot solve the collision even when both windows fit on the
-- screen together. Reflow the pair as a unit in that case. This fallback is
-- intentionally limited to one blocker: the requested two-window guarantee is
-- deterministic, while packing an arbitrary number of large stock windows is
-- not always geometrically possible.
local function ReflowPair(state, original, blocker)
  local other = blocker and blocker.state
  if not other then return false end

  local layouts = {}
  local availableWidth = U.UILayoutWidth() - SCREEN_MARGIN * 2
  local availableHeight = U.UILayoutHeight() - SCREEN_MARGIN * 2

  if original.width + WINDOW_GAP + blocker.width <= availableWidth then
    local totalWidth = original.width + WINDOW_GAP + blocker.width
    local maxGroupLeft = U.UILayoutWidth() - SCREEN_MARGIN - totalWidth

    local groupLeft = (original.left +
      (blocker.left - original.width - WINDOW_GAP)) / 2
    groupLeft = math.max(SCREEN_MARGIN, math.min(maxGroupLeft, groupLeft))
    local _, movingBottom = ClampCandidate(groupLeft, original.bottom,
                                            original.width, original.height)
    local _, otherBottom = ClampCandidate(groupLeft + original.width + WINDOW_GAP,
                                           blocker.bottom,
                                           blocker.width, blocker.height)
    table.insert(layouts, {
      movingLeft = groupLeft,
      movingBottom = movingBottom,
      otherLeft = groupLeft + original.width + WINDOW_GAP,
      otherBottom = otherBottom,
    })

    groupLeft = (blocker.left +
      (original.left - blocker.width - WINDOW_GAP)) / 2
    groupLeft = math.max(SCREEN_MARGIN, math.min(maxGroupLeft, groupLeft))
    _, otherBottom = ClampCandidate(groupLeft, blocker.bottom,
                                     blocker.width, blocker.height)
    _, movingBottom = ClampCandidate(groupLeft + blocker.width + WINDOW_GAP,
                                      original.bottom,
                                      original.width, original.height)
    table.insert(layouts, {
      movingLeft = groupLeft + blocker.width + WINDOW_GAP,
      movingBottom = movingBottom,
      otherLeft = groupLeft,
      otherBottom = otherBottom,
    })
  end

  if original.height + WINDOW_GAP + blocker.height <= availableHeight then
    local totalHeight = original.height + WINDOW_GAP + blocker.height
    local maxGroupBottom = U.UILayoutHeight() - SCREEN_MARGIN - totalHeight

    local groupBottom = (original.bottom +
      (blocker.bottom - original.height - WINDOW_GAP)) / 2
    groupBottom = math.max(SCREEN_MARGIN, math.min(maxGroupBottom, groupBottom))
    local movingLeft = ClampCandidate(original.left, groupBottom,
                                      original.width, original.height)
    local otherLeft = ClampCandidate(blocker.left,
                                     groupBottom + original.height + WINDOW_GAP,
                                     blocker.width, blocker.height)
    table.insert(layouts, {
      movingLeft = movingLeft,
      movingBottom = groupBottom,
      otherLeft = otherLeft,
      otherBottom = groupBottom + original.height + WINDOW_GAP,
    })

    groupBottom = (blocker.bottom +
      (original.bottom - blocker.height - WINDOW_GAP)) / 2
    groupBottom = math.max(SCREEN_MARGIN, math.min(maxGroupBottom, groupBottom))
    otherLeft = ClampCandidate(blocker.left, groupBottom,
                               blocker.width, blocker.height)
    movingLeft = ClampCandidate(original.left,
                                groupBottom + blocker.height + WINDOW_GAP,
                                original.width, original.height)
    table.insert(layouts, {
      movingLeft = movingLeft,
      movingBottom = groupBottom + blocker.height + WINDOW_GAP,
      otherLeft = otherLeft,
      otherBottom = groupBottom,
    })
  end

  if table.getn(layouts) == 0 then return false end

  local best, i = nil, nil
  for i = 1, table.getn(layouts) do
    local layout = layouts[i]
    layout.distance = math.abs(layout.movingLeft - original.left) +
                      math.abs(layout.movingBottom - original.bottom) +
                      math.abs(layout.otherLeft - blocker.left) +
                      math.abs(layout.otherBottom - blocker.bottom)
    if not best or layout.distance < best.distance then best = layout end
  end

  -- The other window was already open and did not ask to move. Its position
  -- before the first reflow is kept and restored when the window that pushed
  -- it closes. Without that, every reopen reflowed from the previous reflow's
  -- result, so the pair crept across the screen on each open (user report,
  -- 2026-09-16: Talents open, Spellbook opened and closed repeatedly).
  if not other.displacedBy then
    other.home = CurrentPosition(other)
  end
  local otherApplied = ApplyBottomLeft(other, best.otherLeft, best.otherBottom)
  if other.home then other.displacedBy = state end
  local movingApplied = ApplyBottomLeft(state, best.movingLeft, best.movingBottom)
  return otherApplied and movingApplied
end

-- Puts back every open window `state` pushed aside in ReflowPair.
local function RestoreDisplaced(state)
  local i
  for i = 1, table.getn(windowStates) do
    local other = windowStates[i]
    if other.displacedBy == state then
      other.displacedBy = nil
      if IsShown(other) and other.home then
        U.ApplyFramePoint(other.frame, other.home)
      end
      other.home = nil
    end
  end
end

-- Moves only the window that was just opened or dropped. Saved user positions
-- remain the preferred single-window layout; the temporary side-by-side
-- placement is recalculated whenever another registered interface opens.
local function AvoidOverlap(state)
  if not state.avoidOverlap or not IsShown(state) then return false end

  local position = CurrentPosition(state)
  local original = WindowBounds(state, position)
  if not original then return false end

  local blockers = {}
  local overlaps = false
  local i
  for i = 1, table.getn(windowStates) do
    local other = windowStates[i]
    -- A window of the same group replaces this one in place rather than
    -- sitting beside it, so it is never a blocker.
    local sameGroup = state.group and other.group == state.group
    if other ~= state and other.avoidOverlap and not sameGroup and
       IsShown(other) then
      local bounds = WindowBounds(other, CurrentPosition(other))
      if bounds then
        bounds.state = other
        table.insert(blockers, bounds)
        if Overlaps(original, bounds) then overlaps = true end
      end
    end
  end
  if not overlaps then return false end

  -- Where this opening started, restored when the window closes. A window
  -- with a saved position (Character) is put back on it by OnShow anyway; one
  -- without (Spellbook) kept the previous opening's adjusted anchor, so every
  -- reopen resolved from the last result and the window crept on each open
  -- beside Talents (user report, 2026-09-16; SavedVariables had
  -- window.character but no window.spellbook).
  if not state.openHome then state.openHome = position end

  local candidates = {}
  for i = 1, table.getn(blockers) do
    local blocker = blockers[i]
    AddCandidate(candidates, original, blockers,
                 blocker.right + WINDOW_GAP, original.bottom)
    AddCandidate(candidates, original, blockers,
                 blocker.left - original.width - WINDOW_GAP, original.bottom)
    AddCandidate(candidates, original, blockers,
                 original.left, blocker.bottom - original.height - WINDOW_GAP)
    AddCandidate(candidates, original, blockers,
                 original.left, blocker.top + WINDOW_GAP)
  end
  if table.getn(candidates) == 0 then
    if table.getn(blockers) == 1 and ReflowPair(state, original, blockers[1]) then
      return true
    end
    U.Debug("windowdrag " .. state.id ..
            ": no non-overlapping screen position is large enough")
    return false
  end

  local best = candidates[1]
  for i = 2, table.getn(candidates) do
    if candidates[i].distance < best.distance then best = candidates[i] end
  end

  return ApplyBottomLeft(state, best.left, best.bottom)
end

local function ScheduleOverlapCheck(state, saveAdjustedPosition)
  if not state.avoidOverlap then return end
  U.DeferOnce("windowdrag.overlap." .. state.id, function()
    if AvoidOverlap(state) and saveAdjustedPosition then
      CapturePosition(state)
    end
  end)
end

-- Re-check a registered window after one of its own controls changes its
-- dimensions. Most stock windows are fixed-size; Quest Log's detail toggle is
-- the current caller.
function U.RefreshWindowOverlap(frame)
  local state = frameStates[frame]
  if not state then return false end
  ScheduleOverlapCheck(state, false)
  return true
end

-- True while the player is dragging this registered window by its header.
-- Pollers that read a window's geometry pause on it: every rect in a moving
-- window is stale each frame, so each read makes the client lay it out again.
function U.IsWindowDragging(frame)
  local state = frameStates[frame]
  return state and state.dragging and true or false
end

-- True while ANY registered window is being dragged. For per-frame pollers
-- that do not know which window holds them (a scrollbar): the cursor is on
-- a header, so nothing else is being used, and a rect read inside the
-- moving window makes the client lay it out again that frame.
function U.IsAnyWindowDragging()
  local i
  for i = 1, table.getn(windowStates) do
    if windowStates[i].dragging then return true end
  end
  return false
end

local function ReadDragPosition(frame)
  return U.GetFramePlacement(frame)
end

local function PositionChanged(before, after)
  if not before or not after then return true end
  return before.point ~= after.point or
         before.relativePoint ~= after.relativePoint or
         before.x ~= after.x or before.y ~= after.y
end

-- ---------------------------------------------------------------------------
-- Layout pinning during a drag
--
-- knowledge.json / frames.anchor_chain_layout_cost: every frame of a move
-- re-resolves each descendant's whole anchor chain with no reuse, and each
-- FontString passed on the way re-measures its wrapped text. The stock Quest
-- Log hangs its reward items (and UnrealQuest its buttons) below a dozen
-- chained FontStrings, and its rows below one another. While the header is
-- held, each of these hangs straight off its container instead, at the same
-- place; its own anchor is put back on release.
-- ---------------------------------------------------------------------------
local pinning = {
  WINDOWS = {
    QuestLogFrame = {
      hooks = { "QuestLog_UpdateQuestDetails" },
      groups = {
        { ref = "QuestLogFrame", names = {},
          series = { { "QuestLogTitle", 30 } } },
        { ref = "QuestLogDetailScrollChildFrame",
          names = {
            "QuestLogObjectivesText", "QuestLogRequiredMoneyText",
            "QuestLogDescriptionTitle", "QuestLogQuestDescription",
            "QuestLogRewardTitleText", "QuestLogItemChooseText",
            "QuestLogItemReceiveText", "QuestLogSpellLearnText",
            "UnrealQuestLogShowButton", "UnrealQuestLogTrackButton",
            "UnrealQuestLogFollowButton",
          },
          series = { { "QuestLogObjective", 10 }, { "QuestLogItem", 10 } } },
      },
    },
  },
}

function pinning.Number(object, method)
  if not object or not object[method] then return nil end
  local ok, value = pcall(object[method], object)
  return ok and tonumber(value) or nil
end

-- Screen position of one of the nine anchor points, from measured edges.
function pinning.PointOf(object, point)
  local left = pinning.Number(object, "GetLeft")
  local right = pinning.Number(object, "GetRight")
  local top = pinning.Number(object, "GetTop")
  local bottom = pinning.Number(object, "GetBottom")
  if not left or not right or not top or not bottom then return nil end
  return left + (right - left) * PointFactor(point, "LEFT", "RIGHT"),
         bottom + (top - bottom) * PointFactor(point, "BOTTOM", "TOP")
end

-- The single anchor of an object, or nil when it carries any other number.
function pinning.Anchor(object)
  if pinning.Number(object, "GetNumPoints") ~= 1 then return nil end
  local ok, point, relative, relativePoint, x, y = pcall(object.GetPoint, object, 1)
  if not ok or type(point) ~= "string" or type(relativePoint) ~= "string" then
    return nil
  end
  if type(relative) ~= "string" then
    local nameOk, name = false, nil
    if relative and relative.GetName then
      nameOk, name = pcall(relative.GetName, relative)
    end
    relative = nameOk and name or nil
  end
  x, y = tonumber(x), tonumber(y)
  if type(relative) ~= "string" or not x or not y then return nil end
  return point, relative, relativePoint, x, y
end

-- GetPoint's Y sign is inconsistent on this client
-- (frames.getpoint_y_same_sign_as_setpoint and
-- frames.getpoint_relative_name_y_inverted), so it is settled against the
-- measured rects. An object whose anchor disagrees with its rect is left alone.
function pinning.Measure(name, group, ref, refX, refY)
  local object = U.G(name)
  if not object then return nil end
  local point, relativeName, relativePoint, x, y = pinning.Anchor(object)
  if not point or relativeName == group.ref then return nil end
  local relative = U.G(relativeName)
  if not relative then return nil end
  local ownX, ownY = pinning.PointOf(object, point)
  local relX, relY = pinning.PointOf(relative, relativePoint)
  if not ownX or not relX then return nil end
  if math.abs(ownX - relX - x) > 1 then return nil end
  if math.abs(ownY - relY - y) > 1 then
    y = -y
    if math.abs(ownY - relY - y) > 1 then return nil end
  end
  return { object = object, point = point, relative = relative,
           relativePoint = relativePoint, x = x, y = y,
           ref = ref, refName = group.ref,
           pinX = ownX - refX, pinY = ownY - refY }
end

function pinning.Pin(state)
  if not state.pinSpec or state.pinned then return end
  local list = {}
  local i, j, k
  for i = 1, table.getn(state.pinSpec.groups) do
    local group = state.pinSpec.groups[i]
    local ref = U.G(group.ref)
    local refX, refY
    if ref then refX, refY = pinning.PointOf(ref, "TOPLEFT") end
    if refX then
      for j = 1, table.getn(group.names) do
        local entry = pinning.Measure(group.names[j], group, ref, refX, refY)
        if entry then table.insert(list, entry) end
      end
      for j = 1, table.getn(group.series) do
        for k = 1, group.series[j][2] do
          local entry = pinning.Measure(group.series[j][1] .. k, group, ref,
                                        refX, refY)
          if entry then table.insert(list, entry) end
        end
      end
    end
  end

  -- Written only once everything is measured. The object's own point name is
  -- kept, so a native SetPoint during the drag replaces the pin.
  for i = 1, table.getn(list) do
    local entry = list[i]
    pcall(function()
      entry.object:ClearAllPoints()
      entry.object:SetPoint(entry.point, entry.ref, "TOPLEFT",
                            entry.pinX, entry.pinY)
    end)
  end
  state.pinned = list
end

-- Anything the client re-anchored meanwhile keeps the client's anchor.
function pinning.Unpin(state)
  local list = state.pinned
  if not list then return end
  state.pinned = nil
  local i
  for i = 1, table.getn(list) do
    local entry = list[i]
    local _, relativeName = pinning.Anchor(entry.object)
    if relativeName == entry.refName then
      pcall(function()
        entry.object:ClearAllPoints()
        entry.object:SetPoint(entry.point, entry.relative, entry.relativePoint,
                              entry.x, entry.y)
      end)
    end
  end
end

-- A native refresh during a drag re-lays the page out: every anchor goes back
-- to it first, and the new layout is pinned once it has settled.
function pinning.Register(state)
  local ok, name = pcall(state.frame.GetName, state.frame)
  local spec = ok and name and pinning.WINDOWS[name]
  if not spec then return end
  state.pinSpec = spec
  local i
  for i = 1, table.getn(spec.hooks) do
    U.PostHookGlobal(spec.hooks[i], function()
      if not state.pinned then return end
      pinning.Unpin(state)
      U.DeferOnce("windowdrag.pin." .. state.id, function()
        if state.dragging then pinning.Pin(state) end
      end)
    end)
  end
end

local function StartDrag(state)
  -- Start immediately from OnMouseDown. If the client later delivers its
  -- threshold-based OnDragStart too, do not restart an already active move.
  if state.dragging then return true end

  local frame = state.frame
  if not pcall(frame.SetMovable, frame, true) then
    U.Error("windowdrag " .. state.id .. ": SetMovable failed")
    return false
  end

  pinning.Pin(state)
  if pcall(frame.StartMoving, frame) then
    pcall(frame.StopMovingOrSizing, frame)
  end

  if not pcall(frame.StartMoving, frame) then
    pinning.Unpin(state)
    U.Error("windowdrag " .. state.id .. ": StartMoving failed")
    return false
  end

  state.dragging = true
  state.dragStartPosition = ReadDragPosition(frame)
  return true
end

CapturePosition = function(state)
  local position = U.GetFramePlacement(state.frame)
  if not position then
    U.Debug("windowdrag " .. state.id .. ": no readable position after drag")
    return false
  end
  return U.SavePosition(state.id, position.point, position.relativePoint,
                        position.x, position.y)
end

local function StopDrag(state)
  if not state.dragging then return false end
  state.dragging = false
  -- A window the player moves by hand is no longer waiting to go back.
  state.displacedBy = nil
  state.home = nil
  state.openHome = nil
  pcall(state.frame.StopMovingOrSizing, state.frame)
  pinning.Unpin(state)
  U.CheckOnScreen(state.frame)
  local before = state.dragStartPosition
  state.dragStartPosition = nil
  if not PositionChanged(before, ReadDragPosition(state.frame)) then
    return true
  end
  local captured = CapturePosition(state)
  ScheduleOverlapCheck(state, true)
  return captured
end

local function ApplyStoredPosition(state)
  local saved = U.GetPosition(state.id)
  if not saved then return false end
  return U.ApplyFramePoint(state.frame, saved)
end

-- A grouped window opening while another of its group is still on screen
-- takes that window's exact placement: the client swaps GossipFrame for
-- QuestFrame when a quest is picked, and the two are one conversation.
local function ApplyGroupPosition(state)
  if not state.group then return false end
  local i
  for i = 1, table.getn(windowStates) do
    local other = windowStates[i]
    if other ~= state and other.group == state.group and IsShown(other) then
      local position = CurrentPosition(other)
      if position then return U.ApplyFramePoint(state.frame, position) end
    end
  end
  return false
end

local function RaiseHandle(state)
  if not state or not state.handle then return false end
  local levelOk, level = pcall(state.frame.GetFrameLevel, state.frame)
  if not levelOk or not tonumber(level) then return false end
  local handleLevel = level + state.handleLevelOffset
  if not pcall(state.handle.SetFrameLevel, state.handle, handleLevel) then
    return false
  end

  local controls = state.interactiveFrames
  if type(controls) == "table" then
    local i
    for i = 1, table.getn(controls) do
      local control = controls[i]
      if control and control.SetFrameLevel then
        local offset = state.interactiveFrameOffsets and
                       tonumber(state.interactiveFrameOffsets[control]) or 1
        pcall(control.SetFrameLevel, control, handleLevel + offset)
      end
    end
  end
  return true
end

local function IsLeftMouseButton(a, b)
  local button
  if type(a) == "string" then
    button = a
  elseif type(b) == "string" then
    button = b
  else
    button = U.G("arg1")
  end
  return button == nil or button == "LeftButton"
end

-- id       stable string key; stored under "window."..id so it cannot collide
--          with core/mover.lua's own position ids.
-- frame    the native frame to move.
-- options  { headerHeight, headerInset, headerLevelOffset, interactiveFrames,
--            interactiveFrameOffsets, avoidOverlap, group, preserveHeight }
--          headerInset reserves space on the right edge for a close button.
--          interactiveFrames are kept one frame level above the drag handle
--          unless their frame-keyed offset table says otherwise. avoidOverlap
--          defaults to true; modal child windows can opt out explicitly.
--          group names windows that replace each other in place (the quest
--          giver's gossip and quest windows): they never push each other
--          aside, and one opening while another is shown takes its position.
--          Such windows should also share one `id`, so a drag moves them all.
--          preserveHeight keeps the height measured here through later native
--          panel-manager updates. It defaults on for the flat Modern theme;
--          Modern WoW's owning modules already enforce their authored sizes.
function U.MakeWindowDraggable(id, frame, options)
  if type(id) ~= "string" or not frame then
    U.Error("MakeWindowDraggable requires an id and a frame")
    return nil
  end

  options = options or {}
  if frameStates[frame] then return frameStates[frame] end

  local preserveHeight = options.preserveHeight
  if preserveHeight == nil then
    preserveHeight = type(U.GetActiveThemeStyle) == "function" and
                     U.GetActiveThemeStyle() == "modern"
  end
  local fixedHeight
  if preserveHeight and frame.GetHeight then
    local heightOk, height = pcall(frame.GetHeight, frame)
    height = heightOk and tonumber(height) or nil
    if height and height > 0 then fixedHeight = height end
  end

  local state = {
    id = "window." .. id,
    frame = frame,
    dragging = false,
    avoidOverlap = options.avoidOverlap ~= false,
    group = options.group,
    fixedHeight = fixedHeight,
    handleLevelOffset = tonumber(options.headerLevelOffset) or HANDLE_LEVEL_OFFSET,
    interactiveFrames = options.interactiveFrames,
    interactiveFrameOffsets = options.interactiveFrameOffsets,
  }
  table.insert(windowStates, state)
  frameStates[frame] = state
  pinning.Register(state)

  dragCount = dragCount + 1
  local handle = CreateFrame("Button", "UnrealUIWindowDrag" .. dragCount, frame)
  handle:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  handle:SetPoint("TOPRIGHT", frame, "TOPRIGHT",
                  -(options.headerInset or HEADER_INSET), 0)
  handle:SetHeight(options.headerHeight or HEADER_HEIGHT)
  handle:RegisterForDrag("LeftButton")
  pcall(handle.EnableMouse, handle, true)

  handle:SetScript("OnMouseDown", function(a, b)
    if IsLeftMouseButton(a, b) then StartDrag(state) end
  end)
  handle:SetScript("OnMouseUp", function(a, b)
    if IsLeftMouseButton(a, b) then StopDrag(state) end
  end)
  -- Keep the native drag route as a fallback for any mouse path that does not
  -- expose press/release scripts. Both handlers are safe to receive twice.
  handle:SetScript("OnDragStart", function() StartDrag(state) end)
  handle:SetScript("OnDragStop", function() StopDrag(state) end)

  state.handle = handle
  RaiseHandle(state)
  pcall(frame.SetMovable, frame, true)
  U.PostHookScript(frame, "OnShow", function()
    -- Native panel management may change the frame level between openings.
    -- Reassert the window's configured handle/control ordering before it
    -- receives the next mouse press.
    RaiseHandle(state)
    ApplyStoredPosition(state)
    ApplyGroupPosition(state)
    -- Fits and clamps before the overlap check measures it. A saved position
    -- that ended up off screen (resolution or UI-scale change) is corrected
    -- and re-saved by core/screenguard.lua.
    U.CheckOnScreen(frame)
    -- Some native Show functions keep changing anchors after OnShow returns
    -- (QuestLog_OnShow is one known example). Resolve on the next shared-driver
    -- tick, after that call chain has settled and before the next layout sticks.
    ScheduleOverlapCheck(state, false)
  end)
  U.PostHookScript(frame, "OnHide", function()
    if state.dragging then StopDrag(state) end
    -- Its own OnShow re-applies the stored position next time.
    state.displacedBy = nil
    state.home = nil
    if state.openHome then
      U.ApplyFramePoint(frame, state.openHome)
      state.openHome = nil
    end
    -- Deferred like the overlap check, after the native close has settled.
    U.DeferOnce("windowdrag.restore." .. state.id, function()
      RestoreDisplaced(state)
    end)
  end)
  ApplyStoredPosition(state)
  -- Every registered window, any theme: fitted and kept inside the screen on
  -- open, on drop and on the guard's sweep (core/screenguard.lua).
  U.GuardOnScreen(frame, {
    id = state.id,
    fixedHeight = state.fixedHeight,
    suspended = function() return state.dragging end,
  })
  if IsShown(state) then
    RaiseHandle(state)
    U.CheckOnScreen(frame)
    ScheduleOverlapCheck(state, false)
  end

  return state
end

-- Some controls are created after their window (Spellbook's feature toggles
-- are current examples). Register them when they become available so they are
-- raised immediately and included in every later OnShow reassertion.
function U.AddWindowDragInteractiveFrame(frame, control, levelOffset)
  local state = frameStates[frame]
  if not state or not control then return false end

  if type(state.interactiveFrames) ~= "table" then
    state.interactiveFrames = {}
  end

  local found = false
  local i
  for i = 1, table.getn(state.interactiveFrames) do
    if state.interactiveFrames[i] == control then
      found = true
      break
    end
  end
  if not found then table.insert(state.interactiveFrames, control) end

  if tonumber(levelOffset) then
    state.interactiveFrameOffsets = state.interactiveFrameOffsets or {}
    state.interactiveFrameOffsets[control] = tonumber(levelOffset)
  end
  return RaiseHandle(state)
end
