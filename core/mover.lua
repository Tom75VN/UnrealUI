-- unrealUI :: core/mover.lua
--
-- The shared mover system. Modules register the frames they want the user to
-- be able to place; unlocking shows a drag handle over each one.
--
-- Deliberately small. This is not pfUI's mover/config framework: it provides
-- only an alignment grid, nearby-mover magnets, pixel nudging and an opt-in
-- per-anchor scale -- no configuration machinery. Only intended unrealUI
-- elements are ever registered. Explicitly requested native widgets use either
-- their native root (modules/minimap.lua) or an unrealUI-owned placement anchor
-- (modules/durabilityframe.lua); their artwork and visibility remain
-- client-owned.

if not UnrealUI then return end
local U = UnrealUI
local M = U.media

local movers = {}       -- id -> entry
local moverOrder = {}
local unlocked = false
local activeMover
-- Snap tracer state. One table rather than a set of loose locals, per
-- rules/unreal-ui.md: a diagnostic has no business spending top-level slots.
local trace = { on = false, samples = {}, max = 400, seq = 0, dropped = 0,
                current = nil, startedAt = nil, reason = nil, before = nil,
                -- Diagnostic logs beside the snap samples: what the mouse is
                -- over, anchors that move on their own, and store writes.
                focus = {}, drift = {}, events = {}, rects = {},
                maxLog = 300, lastFocus = nil, nextDrift = 0,
                lockedAt = nil, afterLock = nil, LOCK_WATCH = 20 }
local grid, editPanel, editKeys, alignmentGuides, clickCatcher
local IsEntryAvailable, IsEntryVisible
local UpdateAlignmentGuides, HideAlignmentGuides
local advanced = {
  width = 350,
  -- Eleven rows of the game settings checkbox, 22 apart from 40 down.
  height = 292,
  rowSpacing = 22,
  closedWidth = 1,
  duration = 0.22,
  currentWidth = 1,
  open = false,
  rows = {},
  hiddenEntries = {},
  hiddenCount = 0,
  groupLookup = {},
  -- One callback per group key: the module that owns an element registers it
  -- so its own views re-read the switch this drawer just wrote.
  changed = {},
  rowsPerColumn = 11,
  columnWidth = 162,
  groups = {
    { key = "petbar", labelKey = "MOVER_LABEL_PET_BAR",
      movers = { "petbar" } },
    { key = "petunit", labelKey = "MOVER_LABEL_PET_UNIT_FRAME",
      movers = { "unitframes.pet", "castbar.pet" } },
    -- The Hunter's Feed button (core/petfeed.lua).
    { key = "petfeed", labelKey = "MOVER_LABEL_PET_FEED",
      movers = { "petfeed" } },
    { key = "buffs", labelKey = "MOVER_LABEL_BUFFS",
      nativeAuras = true, movers = { "buffs", "debuffs" } },
    { key = "swingbar", labelKey = "MOVER_LABEL_SWING_BAR",
      setting = { module = "swingbar", key = "enabled", default = true,
                  apply = "ApplySwingBar" }, movers = { "swingbar" } },
    { key = "targettarget", labelKey = "MOVER_LABEL_TARGET_TARGET",
      movers = { "unitframes.targettarget" } },
    { key = "targetcast", labelKey = "MOVER_LABEL_TARGET_CASTBAR",
      movers = { "castbar.target" } },
    { key = "xpbar", labelKey = "MOVER_LABEL_XP_BAR",
      movers = { "xpbar.xp" } },
    { key = "repbar", labelKey = "MOVER_LABEL_REP_BAR",
      setting = { module = "xpbar", key = "repEnabled", default = false,
                  apply = "ApplyXPBar" }, movers = { "xpbar.reputation" } },
    -- keepAnchor: switched off, the overlay hides its own content and its
    -- anchor stays in edit mode, so it can be switched back on there.
    { key = "status", labelKey = "MOVER_LABEL_STATUS", keepAnchor = true,
      setting = { module = "status", key = "enabled", default = true,
                  apply = "ApplyStatusOverlay" },
      movers = { "status.overlay" } },
    { key = "online", labelKey = "MOVER_LABEL_ONLINE_COUNT", keepAnchor = true,
      setting = { module = "status", key = "onlineEnabled", default = true,
                  apply = "ApplyOnlineOverlay" },
      movers = { "status.population" } },
    { key = "microbar", labelKey = "MOVER_LABEL_MICRO_BAR",
      setting = { module = "microbar", key = "enabled", default = true,
                  apply = "ApplyMicroBar" }, movers = { "microbar" } },
    { key = "actionbar1", labelKey = "MOVER_LABEL_ACTION_BAR", labelArg = 1,
      actionBar = 1, movers = { "actionbar.bar1", "actionbar.native1" } },
    { key = "actionbar2", labelKey = "MOVER_LABEL_ACTION_BAR", labelArg = 2,
      actionBar = 2, movers = { "actionbar.bar2" } },
    { key = "actionbar3", labelKey = "MOVER_LABEL_ACTION_BAR", labelArg = 3,
      actionBar = 3, movers = { "actionbar.bar3" } },
    { key = "actionbar4", labelKey = "MOVER_LABEL_ACTION_BAR", labelArg = 4,
      actionBar = 4, movers = { "actionbar.bar4" } },
    { key = "actionbar5", labelKey = "MOVER_LABEL_ACTION_BAR", labelArg = 5,
      actionBar = 5, movers = { "actionbar.bar5" } },
    { key = "actionbar6", labelKey = "MOVER_LABEL_ACTION_BAR", labelArg = 6,
      actionBar = 6, movers = { "actionbar.bar6" } },
    { key = "actionbar7", labelKey = "MOVER_LABEL_ACTION_BAR", labelArg = 7,
      actionBar = 7, movers = { "actionbar.bar7" } },
    { key = "actionbar8", labelKey = "MOVER_LABEL_ACTION_BAR", labelArg = 8,
      actionBar = 8, movers = { "actionbar.bar8" } },
    { key = "actionbar9", labelKey = "MOVER_LABEL_ACTION_BAR", labelArg = 9,
      actionBar = 9, movers = { "actionbar.bar9" } },
    { key = "actionbar10", labelKey = "MOVER_LABEL_ACTION_BAR", labelArg = 10,
      actionBar = 10, movers = { "actionbar.bar10" } },
  },
  moverKeys = {
    petbar = "petbar",
    ["unitframes.pet"] = "petunit",
    ["castbar.pet"] = "petunit",
    petfeed = "petfeed",
    buffs = "buffs",
    debuffs = "buffs",
    swingbar = "swingbar",
    ["unitframes.targettarget"] = "targettarget",
    ["castbar.target"] = "targetcast",
    ["xpbar.xp"] = "xpbar",
    ["xpbar.reputation"] = "repbar",
    ["status.overlay"] = "status",
    ["status.population"] = "online",
    microbar = "microbar",
    ["actionbar.bar1"] = "actionbar1",
    ["actionbar.native1"] = "actionbar1",
    ["actionbar.bar2"] = "actionbar2",
    ["actionbar.bar3"] = "actionbar3",
    ["actionbar.bar4"] = "actionbar4",
    ["actionbar.bar5"] = "actionbar5",
    ["actionbar.bar6"] = "actionbar6",
    ["actionbar.bar7"] = "actionbar7",
    ["actionbar.bar8"] = "actionbar8",
    ["actionbar.bar9"] = "actionbar9",
    ["actionbar.bar10"] = "actionbar10",
  },
  moverActionBars = {
    ["actionbar.bar1"] = 1, ["actionbar.native1"] = 1,
    ["actionbar.bar2"] = 2,
    ["actionbar.bar3"] = 3, ["actionbar.bar4"] = 4,
    ["actionbar.bar5"] = 5, ["actionbar.bar6"] = 6,
    ["actionbar.bar7"] = 7, ["actionbar.bar8"] = 8,
    ["actionbar.bar9"] = 9, ["actionbar.bar10"] = 10,
  },
}
-- Frames that are drag-placed outside this system still store their position
-- through U.SavePosition, so /uui reset has to be able to put them back. They
-- register a callback rather than a mover entry because their default anchor
-- is not UIParent-relative and cannot be expressed as a mover default -- the
-- minimap settings button sits beside Minimap, not at a screen coordinate.
local resetHooks = {}

-- Edit-mode grid. Sized in UIParent units, which is the only space layout may
-- be driven from (frames.json context: GetScreenWidth and UIParent:GetWidth are
-- not the same unit space on this client).
-- Forever's Constants.EditModeConsts: default 100, 20 to 300 in steps of 10
-- (EditModeManager.lua, EditModeGridSpacingSliderMixin).
local DEFAULT_GRID_SIZE = 100
local MIN_GRID_SIZE = 5
local MAX_GRID_SIZE = 300
local GRID_SIZE_STEP = 5
local MAGNET_DISTANCE = 8
local ALIGNMENT_EPSILON = 0.01
-- Reach between anchors of one alignGroup (RegisterMover): the mobile HUD's
-- buttons, placed with a finger, line up from twice as far (user report
-- 2026-12-07, an extra button left a few units off its column). Magnet on
-- only on mobile: see `hint`.
local GROUP_ALIGN_DISTANCE = 16
-- Mobile with Magnet off (user request 2026-12-07: a bar could not be set
-- midway between two others, the group alignment kept pulling it): nothing
-- pulls an anchor while it is dragged. The red guides only show a line, or
-- equal gaps to the neighbours either side, within TOL UIParent units of the
-- anchor, and the drop settles onto what they show (at most TOL away).
local hint = { TOL = 3, segs = {} }

-- The stored table that last passed the full check below. Every write to it
-- goes through this file's typed setters, and a profile change replaces the
-- table itself, so the same table needs the nine type() reads only once.
local moverConfigChecked

local function MoverConfig()
  -- Read every frame while a mover is switched off: return the saved table
  -- without building the defaults below (garbage) when nothing needs filling.
  local modules = U.db and U.db.modules
  if moverConfigChecked and modules and
     modules.mover == moverConfigChecked then
    return moverConfigChecked
  end
  local saved = type(modules) == "table" and modules.mover
  if type(saved) == "table" and type(saved.gridShown) == "boolean" and
     type(saved.gridSize) == type(DEFAULT_GRID_SIZE) and
     type(saved.magnet) == "boolean" and
     type(saved.mobileMagnet) == "boolean" and
     type(saved.groupTouching) == "boolean" and
     type(saved.anchorEnabled) == "table" and type(saved.scales) == "table" and
     saved.gridMagnetic == true then
    moverConfigChecked = saved
    return saved
  end
  moverConfigChecked = nil
  local config = U.ModuleConfig("mover", {
    gridShown = true,
    gridSize = DEFAULT_GRID_SIZE,
    magnet = true,
    -- The mobile client's own Magnet, off by default there (user request
    -- 2026-12-07); `magnet` stays the desktop one. Read through MagnetOn.
    mobileMagnet = false,
    -- Anchors that touch travel as one block. Off moves the anchor under the
    -- cursor and nothing else, for placing a single element out of a stack.
    -- Off by default.
    groupTouching = false,
    anchorEnabled = {},
    -- Player scale per scalable mover id, in percent; absent means 100.
    scales = {},
  })
  -- A size chosen for the old stepped grid (5 to 50) is meaningless as a
  -- magnetic line spacing, so it is reset once to Forever's default.
  if type(config) == "table" and config.gridMagnetic ~= true then
    config.gridSize = DEFAULT_GRID_SIZE
    config.gridMagnetic = true
  end
  return config
end

-- Magnet for this client: desktop and mobile share the profile but not it.
local function MagnetOn()
  local config = MoverConfig()
  if U.mobile then return config.mobileMagnet and true or false end
  return config.magnet and true or false
end

local function GridSize()
  local size = tonumber(MoverConfig().gridSize) or DEFAULT_GRID_SIZE
  size = math.floor(size / GRID_SIZE_STEP + 0.5) * GRID_SIZE_STEP
  if size < MIN_GRID_SIZE then size = MIN_GRID_SIZE end
  if size > MAX_GRID_SIZE then size = MAX_GRID_SIZE end
  return size
end

-- ---------------------------------------------------------------------------
-- Position handling
--
-- knowledge.json / frames.getpoint_relative_name_y_inverted (BEHAVIOR_VERIFIED)
-- is the whole reason this file reads anchors through U.GetFramePoint: GetPoint
-- hands back the relative frame as a name string and inverts Y. That record
-- also lists two failed approaches, both avoided here:
--
--   * persisting the raw GetPoint tuple as if it were Blizzard-compatible
--   * recapturing a point and immediately clearing/re-applying it
--
-- so a drop is captured and stored, and the frame is left exactly where the
-- user released it rather than being re-anchored on the spot.
-- ---------------------------------------------------------------------------
-- ---------------------------------------------------------------------------
-- Bottom-anchored windows
--
-- A window whose height follows its content grows away from the point it is
-- anchored by, so one the client left on a TOP* corner pushes its lower rows
-- off the bottom of the screen as it gets taller. The bag's category view is
-- the first UnrealUI window that changes height this way. anchorEdge =
-- "BOTTOM" pins such a frame by its bottom edge instead, so it can only ever
-- extend upwards, and the converted point is stored so a reload keeps it.
--
-- The conversion is done in screen space rather than by arithmetic over the
-- stored offsets: GetLeft/GetBottom report where the frame actually is, so one
-- expression covers whichever of the eight point names a drag was collapsed
-- onto, with no second Y convention to get wrong. Reading a rect and then
-- applying a stored-shaped point is the direction knowledge.json /
-- frames.getpoint_relative_name_y_inverted confirms works; the failed approach
-- that record warns about -- recapturing through GetPoint and immediately
-- re-applying that same tuple -- is not what happens here.
-- ---------------------------------------------------------------------------
local BOTTOM_POINTS = { BOTTOM = true, BOTTOMLEFT = true, BOTTOMRIGHT = true }

local function Edge(frame, method)
  local fn = frame and frame[method]
  if type(fn) ~= "function" then return nil end
  local ok, value = pcall(fn, frame)
  if not ok then return nil end
  return tonumber(value)
end

-- Conversion from a mover's own anchor units to UIParent's grid units.
-- uiscale.v2 plus /uui movesnap measured three current-client cases: a normal
-- frame at ratio 1, a scale-immune unit frame above 1, and a cast bar below 1.
-- Cursor deltas, reference spans, edges and dimensions all require this ratio
-- once client UI scaling is enabled.
local function EntryScale(entry)
  local frame = entry and entry.frame
  if not frame then return 1 end

  local ok, scale = pcall(frame.GetEffectiveScale, frame)
  local uiOk, uiScale = pcall(UIParent.GetEffectiveScale, UIParent)
  scale, uiScale = tonumber(scale), tonumber(uiScale)
  if not ok or not uiOk or not scale or not uiScale or
     scale <= 0 or uiScale <= 0 then return 1 end
  return scale / uiScale
end

local function NormaliseAnchorEdge(entry)
  if not entry or entry.anchorEdge ~= "BOTTOM" then return end

  -- Already growing upwards: a frame held by any bottom point keeps its bottom
  -- edge when it is resized, which is the whole point of the conversion.
  local stored = U.GetPosition(entry.id)
  local active = stored or entry.default
  if active and BOTTOM_POINTS[active.point] then return end

  local left = Edge(entry.frame, "GetLeft")
  local bottom = Edge(entry.frame, "GetBottom")
  if not left or not bottom then
    -- A frame registered during load can have no resolved rect yet, and this
    -- runs from RegisterMover. Failing quietly there would leave the window
    -- top-anchored for the whole session, so retry once on the next
    -- shared-driver tick before giving up.
    if entry.anchorEdgeRetried then
      U.Debug("mover " .. entry.id .. ": no readable rect to bottom-anchor")
      return
    end
    entry.anchorEdgeRetried = true

    local update = "mover.anchorEdge." .. entry.id
    U.RegisterUpdate(update, 0, function()
      U.UnregisterUpdate(update)
      NormaliseAnchorEdge(entry)
    end)
    return
  end

  -- UIParent's origin is subtracted rather than assumed to be (0, 0), so a
  -- client that does not place it flush with the screen corner still converts
  -- to the right offsets. The frame's edges and offsets are in its own units,
  -- so UIParent's origin is brought into them through EntryScale.
  local ratio = EntryScale(entry)
  local x = left - (Edge(UIParent, "GetLeft") or 0) / ratio
  local y = bottom - (Edge(UIParent, "GetBottom") or 0) / ratio

  if not U.ApplyFramePoint(entry.frame, {
       point = "BOTTOMLEFT", relativePoint = "BOTTOMLEFT", x = x, y = y }) then
    U.Debug("mover " .. entry.id .. ": failed to apply bottom anchor")
    return
  end

  -- Only a position the player actually placed is written back. A frame still
  -- sitting on its default is re-derived from that default on every login, so
  -- persisting one here would invent a saved placement nobody made.
  if stored then
    U.SavePosition(entry.id, "BOTTOMLEFT", "BOTTOMLEFT", x, y)
  end
end

local function ApplyStoredPosition(entry)
  if U.mobile and U.ApplyMobileUnitFramePosition and
     U.ApplyMobileUnitFramePosition(entry.frame) then return true end
  local saved = U.GetPosition(entry.id)
  local position = saved or entry.default
  if not position then return false end
  -- A placement stored on a larger screen or UI scale is pulled back inside
  -- this one (core/screenguard.lua). Applied only, not re-saved: going back to
  -- the larger screen restores the original placement.
  local source, moved = position, nil
  position, moved = U.ClampPositionToScreen(entry.frame, position)
  -- Where the frame is drawn while its stored position is off screen; valid
  -- only for that exact stored table (EntryPosition). SavePosition always
  -- stores a new one.
  entry.clamped = moved and position or nil
  entry.clampedFrom = moved and source or nil

  local applied = U.ApplyFramePoint(entry.frame, position)
  if not applied then
    U.Debug("mover " .. entry.id .. ": failed to apply position")
    return false
  end

  if saved then
    U.Debug("mover " .. entry.id .. ": restored saved position")
  end
  trace.Event("apply", entry, position, { fromSaved = saved and true or false })

  NormaliseAnchorEdge(entry)
  return true
end

-- Snapping
--
-- The live drag path derives its unconstrained position from the cursor delta
-- at the start of the drag, then applies grid and magnet constraints on the
-- shared driver. Keeping that original cursor origin is important: restarting
-- StartMoving after every snap would continually rebase the grab offset and
-- leave a frame stuck on its first grid line.
--
-- knowledge.json / frames.getpoint_relative_name_y_inverted lists "recapturing
-- then immediately clearing/reapplying the same point" as a failed approach,
-- while the same record confirms that applying a *stored* point with SetPoint
-- restores a frame correctly. The final drop is still captured, stored, and
-- re-applied on the next shared-driver tick; live feedback applies a newly
-- calculated cursor-relative point rather than replaying a raw GetPoint tuple.
local pendingSnap

-- The nearest grid line to any of an axis's three lines (low edge, centre,
-- high edge), as the delta onto it, or nil out of MAGNET_DISTANCE. Lines are
-- measured from `center`, the origin LayoutGrid draws from: knowledge.json /
-- mover.gridalign_top_left_edge_snap measured that an edge lands on a drawn
-- line exactly only against that origin. With `exact` it returns the line an
-- edge or centre already sits on, for the red guide.
local function GridLineDelta(low, high, center, exact)
  local size = GridSize()
  local best, bestDistance = nil, MAGNET_DISTANCE + ALIGNMENT_EPSILON
  local values = { low, (low + high) / 2, high }
  local i
  for i = 1, 3 do
    local value = values[i]
    local line = center + math.floor((value - center) / size + 0.5) * size
    local distance = math.abs(line - value)
    if exact then
      if distance <= ALIGNMENT_EPSILON then return line end
    elseif distance < bestDistance then
      best, bestDistance = line - value, distance
    end
  end
  return best
end

-- Magnetic snapping uses the stored UIParent-relative positions and frame
-- dimensions, never GetLeft/GetRight/GetTop/GetBottom. The latter give mixed
-- coordinate spaces for scaled frames on this client, whereas mover positions
-- and dimensions are already in UIParent's layout space.
local function PointFactor(point, low, high)
  if type(point) ~= "string" then return 0.5 end
  if string.find(point, low, 1, true) then return 0 end
  if string.find(point, high, 1, true) then return 1 end
  return 0.5
end

-- A mover whose drawn element is not its frame's rect (Classic's native unit
-- art around a compact anchor) registers options.outline: how far the element
-- reaches beyond the frame on the left, right, bottom and top, in the frame's
-- units. The handle, drag input and snap bounds all cover that rect.
local outline = {}

function outline.Get(entry)
  if not entry or type(entry.outline) ~= "function" then return 0, 0, 0, 0, false end
  local ok, left, right, bottom, top = pcall(entry.outline)
  if not ok or not tonumber(left) or not tonumber(right) or
     not tonumber(bottom) or not tonumber(top) then
    return 0, 0, 0, 0, false
  end
  return left, right, bottom, top, true
end

function outline.PlaceHandle(entry)
  local handle = entry and entry.handle
  if not handle or not entry.outline then return end
  local left, right, bottom, top, drawn = outline.Get(entry)
  local widthOk, width = pcall(entry.frame.GetWidth, entry.frame)
  local heightOk, height = pcall(entry.frame.GetHeight, entry.frame)
  width, height = tonumber(width), tonumber(height)
  if not drawn or not widthOk or not heightOk or not width or not height then
    -- Already covering the frame unless an outline rect was placed before.
    if entry.outlineRect then
      handle:ClearAllPoints()
      handle:SetAllPoints(entry.frame)
      entry.outlineRect = nil
    end
    return
  end
  -- The handle is a UIParent child: its size and offsets are in UIParent units.
  local frameScale = Edge(entry.frame, "GetEffectiveScale")
  local uiScale = Edge(UIParent, "GetEffectiveScale")
  local ratio = 1
  if frameScale and uiScale and frameScale > 0 and uiScale > 0 then
    ratio = frameScale / uiScale
  end
  local w = (width + left + right) * ratio
  local h = (height + bottom + top) * ratio
  local x, y = (right - left) / 2 * ratio, (top - bottom) / 2 * ratio
  -- An owner may ask again every tick: an unchanged rect is not re-anchored.
  local last = entry.outlineRect
  if last and math.abs(last.w - w) < 0.5 and math.abs(last.h - h) < 0.5 and
     math.abs(last.x - x) < 0.5 and math.abs(last.y - y) < 0.5 then return end
  last = last or {}
  last.w, last.h, last.x, last.y = w, h, x, y
  entry.outlineRect = last
  handle:ClearAllPoints()
  handle:SetWidth(w)
  handle:SetHeight(h)
  handle:SetPoint("CENTER", entry.frame, "CENTER", x, y)
end

local function MoverBounds(entry, position)
  if not entry or type(position) ~= "table" then return nil end

  local widthOk, width = pcall(entry.frame.GetWidth, entry.frame)
  local heightOk, height = pcall(entry.frame.GetHeight, entry.frame)
  width, height = tonumber(width), tonumber(height)
  if not widthOk or not heightOk or not width or not height or
     width <= 0 or height <= 0 then return nil end

  local ratio = EntryScale(entry)
  local referenceWidth = U.UILayoutWidth() / ratio
  local referenceHeight = U.UILayoutHeight() / ratio
  local x = tonumber(position.x) or 0
  local y = tonumber(position.y) or 0
  local relativePoint = position.relativePoint or position.point
  local left = referenceWidth * PointFactor(relativePoint, "LEFT", "RIGHT") + x -
               width * PointFactor(position.point, "LEFT", "RIGHT")
  local bottom = referenceHeight * PointFactor(relativePoint, "BOTTOM", "TOP") + y -
                 height * PointFactor(position.point, "BOTTOM", "TOP")
  local padLeft, padRight, padBottom, padTop = outline.Get(entry)
  return (left - padLeft) * ratio, (left + width + padRight) * ratio,
         (bottom - padBottom) * ratio, (bottom + height + padTop) * ratio
end

local function IntervalsNear(aLow, aHigh, bLow, bHigh)
  return aLow <= bHigh + MAGNET_DISTANCE and
         aHigh >= bLow - MAGNET_DISTANCE
end

-- Edges that touch are not an overlap. The tolerance matters: a flush magnet
-- snap reproduces the neighbour's edge through float arithmetic, and a
-- hundredth over read as a collision would push the anchor back out.
local function Overlaps(left, right, bottom, top,
                        otherLeft, otherRight, otherBottom, otherTop)
  return left < otherRight - ALIGNMENT_EPSILON and
         right > otherLeft + ALIGNMENT_EPSILON and
         bottom < otherTop - ALIGNMENT_EPSILON and
         top > otherBottom + ALIGNMENT_EPSILON
end

local function ClosestDelta(candidate, best, bestDistance, limit)
  local distance = math.abs(candidate)
  if distance <= (limit or MAGNET_DISTANCE) and distance < bestDistance then
    return candidate, distance
  end
  return best, bestDistance
end

-- Smart alignment along one axis: the anchor's low edge, centre and high edge
-- against the same three lines of another anchor, nine pairs, in two tiers.
-- Same-line pairs (low-low, centre-centre, high-high) are kept apart from the
-- six cross pairs and win whenever one is in reach: an anchor's centre and
-- edge are often closer together than a grid cell, and closest-of-nine then
-- let a centre-to-edge match capture every step, so centre-to-centre was
-- never reachable (pandaUI user screenshot 2026-10-26, swing bar beside cast
-- bar).
-- `limit` is the reach, MAGNET_DISTANCE when nil.
local function AlignDelta(low, high, otherLow, otherHigh,
                          same, sameDistance, cross, crossDistance, limit)
  local mid, otherMid = (low + high) / 2, (otherLow + otherHigh) / 2
  same, sameDistance = ClosestDelta(otherLow - low, same, sameDistance, limit)
  same, sameDistance = ClosestDelta(otherMid - mid, same, sameDistance, limit)
  same, sameDistance = ClosestDelta(otherHigh - high, same, sameDistance, limit)
  cross, crossDistance = ClosestDelta(otherLow - high, cross, crossDistance, limit)
  cross, crossDistance = ClosestDelta(otherHigh - low, cross, crossDistance, limit)
  cross, crossDistance = ClosestDelta(otherMid - low, cross, crossDistance, limit)
  cross, crossDistance = ClosestDelta(otherMid - high, cross, crossDistance, limit)
  cross, crossDistance = ClosestDelta(otherLow - mid, cross, crossDistance, limit)
  cross, crossDistance = ClosestDelta(otherHigh - mid, cross, crossDistance, limit)
  return same, sameDistance, cross, crossDistance
end

-- The screen as a magnet, per Forever's EditModeMagnetismManager
-- GetTopLevelParentCheckPoints (Blizzard_EditMode/Shared/EditModeUtil.lua):
-- each edge onto the same screen edge and centre onto centre, then either
-- edge onto the centre line. Not AlignDelta's nine pairs, whose remaining
-- cross pairs would pull a narrow anchor off screen against the clamp.
local function ScreenAlignDelta(low, high, extent,
                                same, sameDistance, cross, crossDistance)
  local mid = extent / 2
  same, sameDistance = ClosestDelta(0 - low, same, sameDistance)
  same, sameDistance = ClosestDelta(mid - (low + high) / 2, same, sameDistance)
  same, sameDistance = ClosestDelta(extent - high, same, sameDistance)
  cross, crossDistance = ClosestDelta(mid - low, cross, crossDistance)
  cross, crossDistance = ClosestDelta(mid - high, cross, crossDistance)
  return same, sameDistance, cross, crossDistance
end

-- The other anchor's line that one of the anchor's own three lines sits
-- exactly on, or nil. sameOnly checks only the same-line pairs, so the guide
-- shows the match the snap preferred. Drives the red alignment guide.
local function AlignedLine(low, high, otherLow, otherHigh, sameOnly)
  local mid = (low + high) / 2
  local otherMid = (otherLow + otherHigh) / 2
  if math.abs(low - otherLow) <= ALIGNMENT_EPSILON then return otherLow end
  if math.abs(mid - otherMid) <= ALIGNMENT_EPSILON then return otherMid end
  if math.abs(high - otherHigh) <= ALIGNMENT_EPSILON then return otherHigh end
  if sameOnly then return nil end
  local line, i
  for i = 1, 3 do
    if i == 1 then line = otherLow
    elseif i == 2 then line = otherMid
    else line = otherHigh end
    if math.abs(low - line) <= ALIGNMENT_EPSILON or
       math.abs(mid - line) <= ALIGNMENT_EPSILON or
       math.abs(high - line) <= ALIGNMENT_EPSILON then
      return line
    end
  end
  return nil
end

-- Where a frame is, as { point, relative, relativePoint, x, y }. Offsets come
-- from its measured edges (U.GetFramePlacement, core/screenguard.lua), never
-- from GetPoint: knowledge.json / frames.getpoint_y_same_sign_as_setpoint
-- (2026-09-17) shows GetPoint keeps SetPoint's Y sign, so U.GetFramePoint's
-- negation mirrored the drag origin -- a TOPLEFT y = -683 bar started its drag
-- at +683 and the screen clamp pinned it to the top edge.
--
-- A frame parented elsewhere but anchored to UIParent is measured by its edges
-- too, when it is drawn at UIParent's scale (so its edges and its offsets share
-- one unit). /uui movesnap 2026-09-17: target-of-target is a child of
-- UnrealUIUnitTarget; after PinToUIParent its BOTTOMLEFT point read back with
-- the negated Y (-244 for a bottom at 244), the screen clamp lifted that to 0,
-- and every drop saved y = 0 -- the frame fell to the bottom of the screen.
--
-- That fix first covered only a frame at UIParent's scale, but target-of-target
-- is scale-immune and scalable (ratio 1.19 in /uui movesnap), so it still took
-- the negated read and stayed stuck to the bottom edge (user report
-- 2026-11-26). Edges and offsets are both in the frame's own units at any
-- scale (frames.ui_scale_frame_anchor_space_ratio), so UIParent's origin and
-- span are brought into those units through the ratio, as PinToUIParent and
-- MoverBounds already do. Only a non-UIParent-anchored frame still falls back
-- to the point read.
local function ReadPlacement(frame)
  local placement = U.GetFramePlacement(frame)
  if placement then
    placement.relative = UIParent
    return placement
  end
  local point, relative, relativePoint, x, y = U.GetFramePoint(frame, 1)
  if not point then return nil end
  relativePoint = relativePoint or point

  local frameScale = Edge(frame, "GetEffectiveScale")
  local uiScale = Edge(UIParent, "GetEffectiveScale")
  local left, bottom = Edge(frame, "GetLeft"), Edge(frame, "GetBottom")
  local width, height = Edge(frame, "GetWidth"), Edge(frame, "GetHeight")
  if (not relative or relative == UIParent) and frameScale and uiScale and
     frameScale > 0 and uiScale > 0 and left and bottom and
     width and height then
    local ratio = frameScale / uiScale
    left = left - (Edge(UIParent, "GetLeft") or 0) / ratio
    bottom = bottom - (Edge(UIParent, "GetBottom") or 0) / ratio
    x = left + width * PointFactor(point, "LEFT", "RIGHT") -
        U.UILayoutWidth() / ratio * PointFactor(relativePoint, "LEFT", "RIGHT")
    y = bottom + height * PointFactor(point, "BOTTOM", "TOP") -
        U.UILayoutHeight() / ratio * PointFactor(relativePoint, "BOTTOM", "TOP")
  end
  return { point = point, relative = relative,
           relativePoint = relativePoint, x = x, y = y }
end

local function EntryPosition(entry)
  local position = U.GetPosition(entry.id) or entry.default
  -- A placement the screen clamp pulled back is drawn at the clamped point.
  if position and entry.clamped and entry.clampedFrom == position then
    return entry.clamped
  end
  if position then return position end

  local placement = ReadPlacement(entry.frame)
  if not placement or (placement.relative and
                       placement.relative ~= UIParent) then return nil end
  return placement
end

-- ---------------------------------------------------------------------------
-- Per-anchor scale (edit mode "Scale (%)")
--
-- A mover registered with `scalable = true` gets a player scale, stored in
-- percent under the mover config's `scales[id]`. It multiplies the scale the
-- owner gives the frame (entry.baseScale: the modern-wow pixel scale, the cast
-- bar trim, or 1). An owner that rescales a scalable frame goes through
-- U.SetMoverBaseScale, so the player's scale is kept.
--
-- Offsets are in the frame's own units (knowledge.json /
-- frames.ui_scale_frame_anchor_space_ratio), so a new scale alone would move
-- the frame. The placement is converted by old/new scale, which keeps the
-- frame's anchor point where it was on screen.
-- ---------------------------------------------------------------------------
local scaling = { MIN = 50, MAX = 200, STEP = 5, byFrame = {}, preview = nil,
  -- A mover with `sizeBase` (its width at 100%) is set by size instead: whole
  -- steps of its width, so anchors of different base sizes can match. The
  -- stored value stays a percent.
  SIZE_MIN = 48, SIZE_MAX = 328, SIZE_STEP = 4 }

function scaling.Percent(entry, value)
  value = tonumber(value)
  if not value and entry.scaleStore then
    value = tonumber(entry.scaleStore.get())
  elseif not value then
    local stored = MoverConfig().scales
    value = type(stored) == "table" and tonumber(stored[entry.id]) or nil
  end
  if not value then return 100 end
  local base = entry.sizeBase
  if base then
    local size = math.floor(base * value / 100 / scaling.SIZE_STEP + 0.5) *
      scaling.SIZE_STEP
    size = math.max(scaling.SIZE_MIN, math.min(scaling.SIZE_MAX, size))
    return size / base * 100
  end
  value = math.floor(value / scaling.STEP + 0.5) * scaling.STEP
  local low, high = entry.scaleMin or scaling.MIN, entry.scaleMax or scaling.MAX
  if value < low then value = low end
  if value > high then value = high end
  return value
end

function scaling.Factor(entry, percent)
  if not entry or not entry.scalable then return 1 end
  return scaling.Percent(entry, percent) / 100
end

-- The scalable mover nearest above `frame` in its parent chain, or nil.
function scaling.Ancestor(frame)
  local depth = 0
  local ok, parent = pcall(frame.GetParent, frame)
  while ok and parent and depth < 20 do
    local entry = scaling.byFrame[parent]
    if entry then return entry end
    ok, parent = pcall(parent.GetParent, parent)
    depth = depth + 1
  end
  return nil
end

-- A scalable mover's own scale replaces an ancestor anchor's rather than
-- compounding it (target-of-target is a child of the target frame): the
-- inherited factor is divided back out. appliedFactor is the live factor,
-- preview included, so children follow a held slider too.
function scaling.Apply(entry, percent)
  local frame = entry.frame
  local factor = scaling.Factor(entry, percent)
  entry.appliedFactor = factor
  local inherited = U.MoverAncestorScale(frame)
  pcall(frame.SetScale, frame, (entry.baseScale or 1) * factor / inherited)
  if type(entry.onScale) == "function" then pcall(entry.onScale, factor) end
  outline.PlaceHandle(entry)
  scaling.ApplyChildren(entry)
end

-- Re-applies every scalable mover whose nearest scalable ancestor is `entry`.
function scaling.ApplyChildren(entry)
  local frame, child
  for frame, child in pairs(scaling.byFrame) do
    if child ~= entry and scaling.Ancestor(frame) == entry then
      scaling.Apply(child)
    end
  end
end

function scaling.FrameScale(frame)
  local ok, value = pcall(frame.GetScale, frame)
  value = ok and tonumber(value) or nil
  if not value or value <= 0 then return nil end
  return value
end

-- The placement and frame scale a change starts from, captured once so a live
-- preview never compounds its own conversion.
function scaling.Reference(entry)
  return { id = entry.id, position = EntryPosition(entry),
           scale = scaling.FrameScale(entry.frame) }
end

function scaling.Place(entry, ref, store)
  local position = ref and ref.position
  local now = scaling.FrameScale(entry.frame)
  if not position or not ref.scale or not now then return end
  local ratio = ref.scale / now
  local moved = {
    point = position.point,
    relativePoint = position.relativePoint or position.point,
    x = (tonumber(position.x) or 0) * ratio,
    y = (tonumber(position.y) or 0) * ratio,
  }
  U.ApplyFramePoint(entry.frame, moved)
  if store and math.abs(ratio - 1) > ALIGNMENT_EPSILON then
    U.SavePosition(entry.id, moved.point, moved.relativePoint, moved.x, moved.y)
  end
end

function U.MoverScalable(id)
  local entry = type(id) == "string" and movers[id] or nil
  return entry and entry.scalable and true or false
end

function U.MoverScaleRange(id)
  local entry = type(id) == "string" and movers[id] or nil
  return entry and entry.scaleMin or scaling.MIN,
    entry and entry.scaleMax or scaling.MAX, scaling.STEP
end

-- For a mover set by size: its width at 100%, then the size range. nil for one
-- set by scale.
function U.MoverSizeRange(id)
  local entry = type(id) == "string" and movers[id] or nil
  if not entry or not entry.scalable or not entry.sizeBase then return nil end
  return entry.sizeBase, scaling.SIZE_MIN, scaling.SIZE_MAX, scaling.SIZE_STEP
end

-- The player's scale for a mover, in percent (100 = the owner's own size).
function U.GetMoverScale(id)
  local entry = type(id) == "string" and movers[id] or nil
  if not entry or not entry.scalable then return 100 end
  return scaling.Percent(entry)
end

-- Live while the slider thumb is held; nothing is stored until it is released.
function U.PreviewMoverScale(id, percent)
  local entry = type(id) == "string" and movers[id] or nil
  if not entry or not entry.scalable then return false end
  if not scaling.preview or scaling.preview.id ~= id then
    scaling.preview = scaling.Reference(entry)
  end
  scaling.Apply(entry, percent)
  scaling.Place(entry, scaling.preview, false)
  return true
end

function U.SetMoverScale(id, percent)
  local entry = type(id) == "string" and movers[id] or nil
  if not entry or not entry.scalable then return nil end
  local ref = scaling.preview
  if not ref or ref.id ~= id then ref = scaling.Reference(entry) end
  scaling.preview = nil

  percent = scaling.Percent(entry, percent)
  if entry.scaleStore then
    entry.scaleStore.set(percent)
  else
    local scales = MoverConfig().scales
    if percent == 100 then scales[id] = nil else scales[id] = percent end
  end
  scaling.Apply(entry)
  scaling.Place(entry, ref, true)
  return percent
end

-- For a module that sets its own scale on a frame that may be a scalable
-- mover: the player's scale is multiplied in rather than overwritten.
function U.SetMoverBaseScale(frame, base)
  if not frame or type(frame.SetScale) ~= "function" then return false end
  base = tonumber(base) or 1
  local entry = scaling.byFrame[frame]
  if not entry then return pcall(frame.SetScale, frame, base) end
  entry.baseScale = base
  scaling.Apply(entry)
  return true
end

-- The player scale `frame` inherits from its scalable ancestors. Only the
-- nearest one's live factor reaches a descendant (each cancels its own
-- ancestors). A child that cancels its parent chain to land on whole pixels
-- (modern-wow unit frames) multiplies this back in so it still follows.
function U.MoverAncestorScale(frame)
  if not frame then return 1 end
  local entry = scaling.Ancestor(frame)
  if not entry then return 1 end
  return entry.appliedFactor or scaling.Factor(entry)
end

-- Bounds of a registered mover in UIParent layout space, as MoverBounds
-- computes them: the same space every other placement decision in this file is
-- made in. Exported so a contextual panel can be placed beside an anchor
-- without repeating the point-factor maths, or reading GetLeft/GetRight, which
-- this client reports in a mixed space for scaled frames.
function U.MoverBounds(id)
  local entry = type(id) == "string" and movers[id] or nil
  if not entry then return nil end
  return MoverBounds(entry, EntryPosition(entry))
end

-- The unrealUI-owned frame a mover is registered on. Exported so
-- core/moversample.lua can draw an empty anchor's placeholder inside it
-- without every module having to hand its own frame over a second time.
function U.MoverFrame(id)
  local entry = type(id) == "string" and movers[id] or nil
  return entry and entry.frame or nil
end

-- ---------------------------------------------------------------------------
-- Snap tracer
--
-- Armed before edit mode opens (`/uui movesnap`) because no slash command can
-- be typed while the overlay is up, and disarmed automatically by U.LockUI, so
-- one gesture is recorded end to end without the player leaving edit mode.
--
-- It answers one question: does the rectangle the snapper reasons about match
-- the one the player sees? Every sample therefore carries both -- the
-- UIParent-space rect MoverBounds computes from the stored offsets, and the
-- rect the client reports for the live frame (GetLeft/GetBottom/GetWidth/
-- GetHeight, converted through the frame's own effective scale). The two agree
-- for every mover drawn at UIParent's scale; where a theme scales a frame they
-- are the whole diagnosis.
--
-- Write-only, capped, and never read back by the addon: UnrealUIDiagDB is the
-- established channel for this (core/commands.lua).
-- ---------------------------------------------------------------------------
local function Rounded(value)
  value = tonumber(value)
  if not value then return nil end
  return math.floor(value * 100 + 0.5) / 100
end

-- The live rect converted from the frame's anchor units into the grid space.
local function LiveRect(entry)
  local frame = entry and entry.frame
  if not frame then return nil end

  local left = Edge(frame, "GetLeft")
  local bottom = Edge(frame, "GetBottom")
  local width = Edge(frame, "GetWidth")
  local height = Edge(frame, "GetHeight")
  if not left or not bottom or not width or not height then return nil end

  local ratio = EntryScale(entry)
  left = left * ratio - (Edge(UIParent, "GetLeft") or 0)
  bottom = bottom * ratio - (Edge(UIParent, "GetBottom") or 0)
  width, height = width * ratio, height * ratio
  return left, left + width, bottom, bottom + height
end

function trace.Name(frame)
  if frame == nil then return "none" end
  if frame == UIParent then return "UIParent" end
  if type(frame) == "string" then return frame end
  if type(frame) ~= "table" or type(frame.GetName) ~= "function" then
    return "?"
  end
  local ok, name = pcall(frame.GetName, frame)
  if ok and type(name) == "string" then return name end
  return "unnamed"
end

-- Layering and hit-test state of one widget: the answer to "why can this
-- handle not be clicked" is in strata, level, visibility, mouse and rect.
function trace.Widget(frame)
  if not frame then return nil end
  local row = { name = trace.Name(frame) }
  local left, bottom = Edge(frame, "GetLeft"), Edge(frame, "GetBottom")
  local width, height = Edge(frame, "GetWidth"), Edge(frame, "GetHeight")
  row.l, row.b = Rounded(left), Rounded(bottom)
  row.w, row.h = Rounded(width), Rounded(height)
  row.level = Edge(frame, "GetFrameLevel")
  row.points = Edge(frame, "GetNumPoints")
  row.effScale = Rounded(Edge(frame, "GetEffectiveScale"))

  local ok, value = pcall(frame.IsShown, frame)
  if ok then row.shown = value and true or false end
  if type(frame.IsVisible) == "function" then
    ok, value = pcall(frame.IsVisible, frame)
    if ok then row.visible = value and true or false end
  end
  if type(frame.GetFrameStrata) == "function" then
    ok, value = pcall(frame.GetFrameStrata, frame)
    if ok then row.strata = value end
  end
  if type(frame.IsMouseEnabled) == "function" then
    ok, value = pcall(frame.IsMouseEnabled, frame)
    if ok then row.mouse = value and true or false end
  end
  if type(frame.GetParent) == "function" then
    ok, value = pcall(frame.GetParent, frame)
    if ok then row.parent = trace.Name(value) end
  end
  return row
end

function trace.Log(list, row)
  if not trace.on or table.getn(list) >= trace.maxLog then return end
  row.t = Rounded(GetTime())
  row.unlocked = unlocked and true or false
  table.insert(list, row)
end

-- A write to or a re-application of a stored position.
function trace.Event(kind, entry, position, extra)
  if not trace.on or not entry then return end
  local row = { kind = kind, id = entry.id }
  if type(position) == "table" then
    row.point = position.point
    row.relativePoint = position.relativePoint
    row.x, row.y = Rounded(position.x), Rounded(position.y)
  end
  if type(extra) == "table" then
    local key, value
    for key, value in pairs(extra) do row[key] = value end
  end
  local left, right, bottom, top = LiveRect(entry)
  row.liveLeft, row.liveBottom = Rounded(left), Rounded(bottom)
  row.liveRight, row.liveTop = Rounded(right), Rounded(top)
  trace.Log(trace.events, row)
end

-- Every registered mover, as the snapper sees it and as the client draws it.
function trace.Snapshot()
  local rows, i = {}, nil
  for i = 1, table.getn(moverOrder) do
    local entry = movers[moverOrder[i]]
    if entry then
      local position = EntryPosition(entry)
      local left, right, bottom, top = MoverBounds(entry, position)
      local liveLeft, liveRight, liveBottom, liveTop = LiveRect(entry)
      local shownOk, shown = pcall(entry.frame.IsShown, entry.frame)
      table.insert(rows, {
        id = entry.id,
        visible = IsEntryVisible(entry) and true or false,
        shown = shownOk and (shown and true or false) or "?",
        ratio = Rounded(EntryScale(entry)),
        width = Rounded(Edge(entry.frame, "GetWidth")),
        height = Rounded(Edge(entry.frame, "GetHeight")),
        point = position and position.point or "none",
        relativePoint = position and
                        (position.relativePoint or position.point) or "none",
        x = position and Rounded(position.x),
        y = position and Rounded(position.y),
        -- What the snapper works with.
        snapLeft = Rounded(left), snapRight = Rounded(right),
        snapBottom = Rounded(bottom), snapTop = Rounded(top),
        -- What the client draws.
        liveLeft = Rounded(liveLeft), liveRight = Rounded(liveRight),
        liveBottom = Rounded(liveBottom), liveTop = Rounded(liveTop),
        saved = U.GetPosition(entry.id) and true or false,
        enters = entry.enters, dragStarts = entry.dragStarts,
        dragStops = entry.dragStops,
        frame = trace.Widget(entry.frame),
        handle = trace.Widget(entry.handle),
        input = trace.Widget(entry.dragInput),
      })
    end
  end
  return rows
end

function trace.Start()
  trace.on = true
  trace.samples = {}
  trace.seq = 0
  trace.dropped = 0
  trace.current = nil
  trace.reason = nil
  trace.startedAt = type(U.DiagnosticStamp) == "function"
                    and U.DiagnosticStamp() or "?"
  trace.focus, trace.drift, trace.events, trace.rects = {}, {}, {}, {}
  trace.lastFocus, trace.nextDrift = nil, 0
  trace.lockedAt, trace.afterLock = nil, nil
  trace.lastId, trace.lastInX, trace.lastInY = nil, nil, nil
  trace.atUnlock = nil
  trace.before = trace.Snapshot()
  trace.NewReport()
  -- trace.Watch is defined further down; it is looked up when the driver runs.
  U.RegisterUpdate("mover.diag", 0, function() trace.Watch() end)
  return true
end

-- Called by ResolveSnap. Returns the sample the rest of that call fills in, or
-- nil while the tracer is off or full.
function trace.Begin(entry, point, relativePoint, x, y, config)
  trace.current = nil
  if not trace.on then return nil end
  -- A held but motionless cursor re-resolves the same request every frame;
  -- one sample per distinct request keeps the cap for actual movement.
  if trace.lastId == entry.id and trace.lastInX == x and trace.lastInY == y then
    return nil
  end
  trace.lastId, trace.lastInX, trace.lastInY = entry.id, x, y
  if table.getn(trace.samples) >= trace.max then
    trace.dropped = trace.dropped + 1
    return nil
  end

  trace.seq = trace.seq + 1
  local left, right, bottom, top = MoverBounds(entry, {
    point = point, relativePoint = relativePoint, x = x, y = y })
  local liveLeft, liveRight, liveBottom, liveTop = LiveRect(entry)

  local sample = {
    seq = trace.seq,
    id = entry.id,
    dragging = entry.dragging and true or false,
    grid = config.gridShown and true or false,
    gridSize = GridSize(),
    magnet = MagnetOn(),
    ratio = Rounded(EntryScale(entry)),
    point = point,
    relativePoint = relativePoint,
    -- The position asked for, before any snapping.
    inX = Rounded(x), inY = Rounded(y),
    fromX = Rounded(entry.snapFromX), fromY = Rounded(entry.snapFromY),
    -- The rect that request describes, both ways.
    snapLeft = Rounded(left), snapRight = Rounded(right),
    snapBottom = Rounded(bottom), snapTop = Rounded(top),
    liveLeft = Rounded(liveLeft), liveRight = Rounded(liveRight),
    liveBottom = Rounded(liveBottom), liveTop = Rounded(liveTop),
    hits = {},
  }
  trace.current = sample
  return sample
end

-- One overlap correction, as SnapToMovers resolved it.
function trace.Hit(other, axis, correction, exact, otherLeft, otherRight,
                   otherBottom, otherTop, left, right, bottom, top)
  local sample = trace.current
  if not sample then return end
  if table.getn(sample.hits) >= 8 then return end

  table.insert(sample.hits, {
    other = other and other.id or "?",
    axis = axis,
    correction = Rounded(correction),
    exact = Rounded(exact),
    entryLeft = Rounded(left), entryRight = Rounded(right),
    entryBottom = Rounded(bottom), entryTop = Rounded(top),
    otherLeft = Rounded(otherLeft), otherRight = Rounded(otherRight),
    otherBottom = Rounded(otherBottom), otherTop = Rounded(otherTop),
  })
end

-- The grid pass and the magnet pass, then the position the caller returns.
function trace.Commit(sample, gridX, gridY, x, y)
  if not sample then return end
  sample.gridX, sample.gridY = Rounded(gridX), Rounded(gridY)
  sample.outX, sample.outY = Rounded(x), Rounded(y)
  table.insert(trace.samples, sample)
  trace.current = nil
end

-- The report is written into UnrealUIDiagDB as soon as the run is armed, and
-- every log below is the live table it references. SavedVariables are
-- flushed only on /reload or logout, and this client has no verified logout
-- event to save from, so a report written only at the end was lost whenever
-- the player reloaded first (2026-09-17: reload 3 s after the last lock, 17 s
-- before the post-lock watch would have saved). Now a reload at any point
-- keeps everything recorded up to it.
function trace.Publish(reason)
  local report = trace.report
  if not report then return end
  local scaleOk, uiScale = pcall(UIParent.GetEffectiveScale, UIParent)
  report.stoppedAt = type(U.DiagnosticStamp) == "function"
                     and U.DiagnosticStamp() or "?"
  report.reason = reason
  report.theme = type(U.GetActiveThemeStyle) == "function"
                 and U.GetActiveThemeStyle() or "?"
  report.uiWidth = Rounded(U.UILayoutWidth())
  report.uiHeight = Rounded(U.UILayoutHeight())
  report.uiScale = scaleOk and Rounded(uiScale) or "?"
  report.gridSize = GridSize()
  report.magnetDistance = MAGNET_DISTANCE
  report.dropped = trace.dropped
  report.before = trace.before
  report.atUnlock = trace.atUnlock
  report.afterLock = trace.afterLock
  if type(U.SaveDiagnostic) == "function" then
    U.SaveDiagnostic("moveSnap", report)
  end
end

function trace.NewReport()
  trace.report = {
    startedAt = trace.startedAt,
    samples = trace.samples,
    -- GetMouseFocus changes, with the mover part it belongs to.
    focus = trace.focus,
    -- Live rects that changed, sampled every 0.25 s.
    drift = trace.drift,
    -- Store writes and re-applications (save, apply, pin, pendingSnap).
    events = trace.events,
  }
  trace.Publish("running")
end

-- Disarmed after the post-lock watch or by the command, so the recording ends
-- with the gesture rather than needing a command the player cannot type while
-- the overlay is up.
function trace.Stop(reason)
  if not trace.on then return false, 0, 0 end
  trace.on = false
  trace.current = nil
  trace.reason = reason
  U.UnregisterUpdate("mover.diag")

  if trace.report then
    trace.report.after = trace.Snapshot()
    trace.Publish(reason)
  end

  local count = table.getn(trace.samples)
  trace.report = nil
  trace.samples = {}
  trace.before, trace.afterLock, trace.lockedAt = nil, nil, nil
  trace.atUnlock = nil
  trace.focus, trace.drift, trace.events, trace.rects = {}, {}, {}, {}
  return true, count, trace.dropped
end

-- /uui movesnap. Armed before edit mode, disarmed by U.LockUI or by the
-- command again.
function U.MoverSnapTrace(on)
  if on then return trace.Start() end
  return trace.Stop("command")
end

function U.MoverSnapTraceOn()
  return trace.on and true or false
end

-- An anchor travelling with the drag is not a landmark to snap against: it is
-- moving by the same offset, and for a member with a stored position the store
-- still holds where it started, which would pull the dragged frame back there.
local function IsFollower(entry, other)
  if not entry.followerSet or not other then return false end
  return entry.followerSet[other.id] and true or false
end

function hint.Free()
  return U.mobile and not MagnetOn()
end

-- The smaller move of `best` and putting `value` on `line`, within TOL.
function hint.Try(best, value, line)
  local d = line - value
  if math.abs(d) <= hint.TOL and (not best or math.abs(d) < math.abs(best.d)) then
    return { d = d, line = line }
  end
  return best
end

-- One axis: any of the anchor's three lines onto any of the other's. On the
-- screen, edge onto edge, centre onto centre and either onto the centre line
-- (ScreenAlignDelta's pairs).
function hint.Lines(best, low, high, otherLow, otherHigh, screen)
  local own = { low, (low + high) / 2, high }
  local other = { otherLow, (otherLow + otherHigh) / 2, otherHigh }
  local i, j
  for i = 1, 3 do
    for j = 1, 3 do
      if not screen or i == j or j == 2 then best = hint.Try(best, own[i], other[j]) end
    end
  end
  return best
end

-- One axis: the anchor midway between its nearest neighbours before and
-- after it there, those overlapping it across. `rects` are the others' bounds.
function hint.Gap(best, rects, low, high, crossLow, crossHigh, vertical)
  local mid = (low + high) / 2
  local before, after, i
  for i = 1, table.getn(rects) do
    local r = rects[i]
    local oLow, oHigh, cLow, cHigh = r[1], r[2], r[3], r[4]
    if vertical then oLow, oHigh, cLow, cHigh = r[3], r[4], r[1], r[2] end
    if cLow < crossHigh and cHigh > crossLow then
      if oLow >= mid and oLow - high > -hint.TOL and
         (not after or oLow < after) then after = oLow end
      if oHigh <= mid and low - oHigh > -hint.TOL and
         (not before or oHigh > before) then before = oHigh end
    end
  end
  if not before or not after then return best end
  local d = ((after - high) - (low - before)) / 2
  if math.abs(d) > hint.TOL or (best and math.abs(best.d) <= math.abs(d)) then
    return best
  end
  return { d = d, gap = { before, low + d, high + d, after },
    at = (crossLow + crossHigh) / 2 }
end

-- What the guides show for the anchor at these bounds: per axis { d, line }
-- or { d, gap, at }, or nil.
function hint.Find(entry, left, right, bottom, top)
  local bx = hint.Lines(nil, left, right, 0, U.UILayoutWidth(), true)
  local by = hint.Lines(nil, bottom, top, 0, U.UILayoutHeight(), true)
  local rects, i = {}, nil
  for i = 1, table.getn(moverOrder) do
    local other = movers[moverOrder[i]]
    if other ~= entry and IsEntryVisible(other) and not IsFollower(entry, other) then
      local oLeft, oRight, oBottom, oTop = MoverBounds(other, EntryPosition(other))
      if oLeft then
        bx = hint.Lines(bx, left, right, oLeft, oRight)
        by = hint.Lines(by, bottom, top, oBottom, oTop)
        table.insert(rects, { oLeft, oRight, oBottom, oTop })
      end
    end
  end
  bx = hint.Gap(bx, rects, left, right, bottom, top, false)
  by = hint.Gap(by, rects, bottom, top, left, right, true)
  return bx, by
end

-- The drop: onto what the guides showed.
function hint.Settle(entry, point, relativePoint, x, y)
  local left, right, bottom, top = MoverBounds(entry, {
    point = point, relativePoint = relativePoint, x = x, y = y,
  })
  if not left then return x, y, false, false end
  local bx, by = hint.Find(entry, left, right, bottom, top)
  local ratio = EntryScale(entry)
  if bx then x = x + bx.d / ratio end
  if by then y = y + by.d / ratio end
  return x, y, bx ~= nil, by ~= nil
end

-- Forever's magnetism (Blizzard_EditMode/Shared/EditModeUtil.lua,
-- EditModeMagnetismManager): the anchor follows the cursor freely and is
-- pulled, within MAGNET_DISTANCE on each axis, onto the nearest of:
--
--   * edge contact with another anchor beside it (magnet on only); contact
--     wins over everything else on its axis;
--   * smart alignment -- the screen's edges and centre line (ScreenAlignDelta)
--     and any of the anchor's left/centre/right (bottom/centre/top) lines onto
--     any of another anchor's, touching or not, same-line pairs before cross
--     pairs (AlignDelta);
--   * with the grid shown, the nearest grid line to its left, centre or right
--     (bottom, centre or top) -- Forever's FindClosestGridLine. The grid no
--     longer steps the anchor; it is a magnet, and the weakest one, so a
--     neighbour or the screen centre within reach always wins over a line.
--
-- magnetOn gates everything between anchors -- contact, alignment and the
-- collision barrier -- so with "Magnet elements" off an anchor is pulled only
-- by the screen and the grid (user report, 2026-11-26).
local function SnapToMovers(entry, point, relativePoint, x, y, gridOn,
                            magnetOn)
  local left, right, bottom, top = MoverBounds(entry, {
    point = point, relativePoint = relativePoint, x = x, y = y,
  })
  if not left then return x, y, false, false end
  if hint.Free() then
    if entry.dragging then return x, y, false, false end
    return hint.Settle(entry, point, relativePoint, x, y)
  end
  local gLeft, gRight, gBottom, gTop = left, right, bottom, top

  -- An alignGroup member aligns with the rest of its group from further away,
  -- Magnet on or off on desktop (mobile with it off: hint); contact and the
  -- collision barrier still need Magnet.
  local group = entry.alignGroup
  local reach = (group and GROUP_ALIGN_DISTANCE or MAGNET_DISTANCE) +
    ALIGNMENT_EPSILON
  local bestX, bestY, bestXDistance, bestYDistance = nil, nil,
    MAGNET_DISTANCE + 1, MAGNET_DISTANCE + 1
  -- Same-line tier (screen included) and cross tier, per axis.
  local alignX, alignY, alignXDistance, alignYDistance = nil, nil,
    reach, reach
  local crossX, crossY, crossXDistance, crossYDistance = nil, nil,
    reach, reach
  local i
  alignX, alignXDistance, crossX, crossXDistance = ScreenAlignDelta(
    gLeft, gRight, U.UILayoutWidth(),
    alignX, alignXDistance, crossX, crossXDistance)
  alignY, alignYDistance, crossY, crossYDistance = ScreenAlignDelta(
    gBottom, gTop, U.UILayoutHeight(),
    alignY, alignYDistance, crossY, crossYDistance)
  for i = 1, table.getn(moverOrder) do
    local other = movers[moverOrder[i]]
    if other ~= entry and IsEntryVisible(other) and
       not IsFollower(entry, other) then
      local position = EntryPosition(other)
      local otherLeft, otherRight, otherBottom, otherTop =
        MoverBounds(other, position)
      local grouped = group and other.alignGroup == group
      local limit = grouped and GROUP_ALIGN_DISTANCE or nil
      if otherLeft and (magnetOn or grouped) then
        alignX, alignXDistance, crossX, crossXDistance = AlignDelta(
          gLeft, gRight, otherLeft, otherRight,
          alignX, alignXDistance, crossX, crossXDistance, limit)
        alignY, alignYDistance, crossY, crossYDistance = AlignDelta(
          gBottom, gTop, otherBottom, otherTop,
          alignY, alignYDistance, crossY, crossYDistance, limit)
      end
      if otherLeft and magnetOn then
        if IntervalsNear(bottom, top, otherBottom, otherTop) then
          bestX, bestXDistance = ClosestDelta(
            otherLeft - right, bestX, bestXDistance)
          bestX, bestXDistance = ClosestDelta(
            otherRight - left, bestX, bestXDistance)
        end
        if IntervalsNear(left, right, otherLeft, otherRight) then
          bestY, bestYDistance = ClosestDelta(
            otherBottom - top, bestY, bestYDistance)
          bestY, bestYDistance = ClosestDelta(
            otherTop - bottom, bestY, bestYDistance)
        end
      end
    end
  end
  if gridOn then
    if not alignX and not crossX then
      crossX = GridLineDelta(left, right, U.UILayoutWidth() / 2)
    end
    if not alignY and not crossY then
      crossY = GridLineDelta(bottom, top, U.UILayoutHeight() / 2)
    end
  end

  -- Every delta above is in UIParent units (MoverBounds); the offsets are in
  -- the frame's own, so each correction is divided by the ratio on the way in.
  local ratio = EntryScale(entry)
  if not alignX then alignX = crossX end
  if not alignY then alignY = crossY end
  if bestX then
    x = x + bestX / ratio
  elseif alignX then
    x, bestX = x + alignX / ratio, alignX
  end
  if bestY then
    y = y + bestY / ratio
  elseif alignY then
    y, bestY = y + alignY / ratio, alignY
  end
  if not magnetOn then return x, y, bestX ~= nil, bestY ~= nil end

  -- A magnet is also a collision barrier. Resolve every overlap after the
  -- proximity snap, backing the anchor out the way it came in. Repeating the
  -- walk handles a correction that would otherwise push the mover into a
  -- second neighbour.
  --
  -- The direction matters: taking the SHORTEST of the four ways out reads as a
  -- barrier only while the neighbour is small. Against a tall, wide one -- the
  -- party block -- the nearest edge flips from one side to another between two
  -- ticks, and the anchor is teleported several grid cells across the block
  -- instead of stopping at it. entry.snapFrom* is the last position this drag
  -- settled on, and the overlap is undone across the edge the anchor was
  -- still clear of there -- the edge it actually crossed -- which leaves it
  -- flush against that edge and free to slide along it. With no recorded
  -- position -- one applied outside a drag -- or one that already overlapped,
  -- the shortest-route choice applies.
  --
  -- Not the direction of travel. /uui movesnap 2026-09-17, bar 3 (30 x 382)
  -- held against the quest tracker's right edge while the cursor went left:
  -- a 2-unit upward wobble made "undo the vertical travel" (115 units down)
  -- smaller than "undo the horizontal travel" (135 right), so the bar was
  -- shoved below the tracker into the status bar, whose own escape threw it
  -- 188 units right and the screen clamp dropped it 13 more -- a jump across
  -- the whole corner of the screen from a slow drag.
  local lastX, lastY = tonumber(entry.snapFromX), tonumber(entry.snapFromY)
  local lastLeft, lastRight, lastBottom, lastTop
  if lastX and lastY then
    lastLeft, lastRight, lastBottom, lastTop = MoverBounds(entry, {
      point = point, relativePoint = relativePoint, x = lastX, y = lastY,
    })
  end
  local pass
  for pass = 1, table.getn(moverOrder) do
    local resolved = false
    left, right, bottom, top = MoverBounds(entry, {
      point = point, relativePoint = relativePoint, x = x, y = y,
    })
    if not left then break end

    for i = 1, table.getn(moverOrder) do
      local other = movers[moverOrder[i]]
      if other ~= entry and IsEntryVisible(other) and
         not IsFollower(entry, other) then
        local otherLeft, otherRight, otherBottom, otherTop =
          MoverBounds(other, EntryPosition(other))
        if otherLeft and Overlaps(left, right, bottom, top,
                                  otherLeft, otherRight,
                                  otherBottom, otherTop) then
          local moveLeft = otherLeft - right
          local moveRight = otherRight - left
          local moveDown = otherBottom - top
          local moveUp = otherTop - bottom
          -- Positive x is rightward and positive y upward, here as in
          -- SetPoint. The side the anchor was on at its last position picks
          -- the escape; only an entry across a corner (clear on both axes)
          -- compares the two, so a held edge is never traded for a far one.
          local correction, axis = nil, nil
          if lastLeft then
            local xFix, yFix = nil, nil
            if lastRight <= otherLeft + ALIGNMENT_EPSILON then
              xFix = moveLeft
            elseif lastLeft >= otherRight - ALIGNMENT_EPSILON then
              xFix = moveRight
            end
            if lastTop <= otherBottom + ALIGNMENT_EPSILON then
              yFix = moveDown
            elseif lastBottom >= otherTop - ALIGNMENT_EPSILON then
              yFix = moveUp
            end
            if xFix and yFix then
              if math.abs(yFix) < math.abs(xFix) then
                correction, axis = yFix, "y"
              else
                correction, axis = xFix, "x"
              end
            elseif xFix then
              correction, axis = xFix, "x"
            elseif yFix then
              correction, axis = yFix, "y"
            end
          end

          if not correction then
            correction, axis = moveLeft, "x"
            if math.abs(moveRight) < math.abs(correction) then
              correction, axis = moveRight, "x"
            end
            if math.abs(moveDown) < math.abs(correction) then
              correction, axis = moveDown, "y"
            end
            if math.abs(moveUp) < math.abs(correction) then
              correction, axis = moveUp, "y"
            end
          end
          trace.Hit(other, axis, correction, correction,
                    otherLeft, otherRight, otherBottom, otherTop,
                    left, right, bottom, top)
          if axis == "x" then
            x = x + correction / ratio
            bestX = correction
          else
            y = y + correction / ratio
            bestY = correction
          end
          resolved = true
          break
        end
      end
    end
    if not resolved then break end
  end

  return x, y, bestX ~= nil, bestY ~= nil
end

local function ResolveSnap(entry, point, relative, relativePoint, x, y)
  local config = MoverConfig()
  local snapped = false
  local sample = trace.Begin(entry, point, relativePoint, x, y, config)
  local gridX, gridY = x, y

  -- Alignment and grid lines always; contact and overlap only with the magnet
  -- on.
  if not relative or relative == UIParent then
    local magneticX, magneticY
    x, y, magneticX, magneticY =
      SnapToMovers(entry, point, relativePoint, x, y, config.gridShown,
                   MagnetOn())
    snapped = snapped or magneticX or magneticY
  end
  trace.Commit(sample, gridX, gridY, x, y)

  -- Last, so neither grid nor magnet can place an element off screen. Counts as
  -- a snap: the drop path then re-applies the stored, corrected point.
  if not relative or relative == UIParent then
    local clamped, moved = U.ClampPositionToScreen(entry.frame, {
      point = point, relativePoint = relativePoint, x = x, y = y,
    })
    if moved then
      x, y, snapped = clamped.x, clamped.y, true
    end
    if sample then sample.clamped = moved and true or false end
  end
  -- Committed above, before the clamp; the sample is still the same table.
  if sample then sample.finalX, sample.finalY = Rounded(x), Rounded(y) end
  return x, y, snapped
end

local function ApplyPendingSnap()
  local entry = pendingSnap
  pendingSnap = nil
  U.UnregisterUpdate("mover.snap")
  if not entry then return end

  local stored = U.GetPosition(entry.id)
  if stored then U.ApplyFramePoint(entry.frame, stored) end
  trace.Event("pendingSnap", entry, stored)
  -- After the snap, not before: converting a pre-snap rect would pin the frame
  -- to the bottom edge it had while it was still off the grid.
  NormaliseAnchorEdge(entry)
end

local function CapturePosition(entry)
  local placement = ReadPlacement(entry.frame)
  if not placement then
    U.Debug("mover " .. entry.id .. ": no readable anchor after drag")
    return false
  end
  local point, relative, relativePoint, x, y = placement.point,
    placement.relative, placement.relativePoint, placement.x, placement.y

  -- Stored positions are always UIParent-relative. If the drag left the frame
  -- anchored to something else, say so rather than silently storing an offset
  -- that will be re-applied against a different origin.
  if relative and relative ~= UIParent then
    U.Debug("mover " .. entry.id ..
            ": anchored to a non-UIParent frame after drag; storing anyway")
  end

  local snapped
  x, y, snapped = ResolveSnap(entry, point, relative, relativePoint, x, y)

  local saved = U.SavePosition(entry.id, point, relativePoint, x, y)
  trace.Event("save", entry, {
    point = point, relativePoint = relativePoint, x = x, y = y,
  }, {
    ok = saved and true or false, snapped = snapped and true or false,
    readRelative = trace.Name(relative),
    -- A non-UIParent parent means ReadPlacement fell back to U.GetFramePoint.
    parent = trace.on and trace.Widget(entry.frame).parent or nil,
  })

  if saved and snapped then
    pendingSnap = entry
    U.RegisterUpdate("mover.snap", 0, ApplyPendingSnap)
  elseif saved then
    -- The snapping path converts from ApplyPendingSnap instead, once the frame
    -- has actually been moved onto the grid.
    NormaliseAnchorEdge(entry)
  end

  return saved
end

-- ---------------------------------------------------------------------------
-- Dragging
--
-- The compact DB has no record at all for RegisterForDrag, StartMoving,
-- SetMovable or frame-level mouse input, so none of it can be assumed. The one
-- implementation of frame dragging demonstrably working on this client is
-- UnrealPfUI's dragger (modules/unlock.lua / CreateDragger), and the parts of
-- its recipe that unrealUI's first attempt did not follow are reproduced here:
--
--   * the handle is a **Button**, not a plain Frame. Buttons take mouse input
--     without EnableMouse, and Button is the only widget type this client is
--     known to deliver OnDragStart to.
--   * the handle is parented to the frame it moves and covers it with
--     SetAllPoints, rather than floating over it as a UIParent child.
--   * it is raised with SetFrameLevel rather than a strata change.
--   * SetMovable is applied immediately before each drag, not once at
--     registration.
--   * the real StartMoving is preceded by a StartMoving/StopMovingOrSizing
--     pair, which collapses a multi-point anchor down to the single point the
--     client will actually move.
--
-- Only the behaviour is reused; none of pfUI's selection, grid, scaling or dock
-- machinery is reproduced.
--
-- Failures here are reported through U.Error, not U.Debug: a mover that cannot
-- be dragged is the whole feature failing, and debug output is off by default.
-- ---------------------------------------------------------------------------
-- ---------------------------------------------------------------------------
-- Dragging a group of anchors
--
-- Anchors that touch travel together: dragging the target frame takes the
-- target-of-target frame and the target castbar sitting under it along, and
-- whatever is touching those in turn. The set is collected once, when the drag
-- starts, and every member is then moved by the same offset as the frame under
-- the cursor.
--
-- Movement has to come from that one offset and from nothing else, so a frame
-- riding a live anchor is converted first. A mover's frame is not always
-- anchored to UIParent: target-of-target rests docked under the target frame,
-- and the buff, quest-tracker and pet-bar anchors shadow the client's own
-- frames, which this client hangs off the minimap and the main bar. Left alone,
-- such a frame would be towed by its anchor whether or not it is part of the
-- group -- twice over for a member, and at all for an anchor across the screen
-- that merely shares a chain.
--
-- The conversion is the one NormaliseAnchorEdge performs -- read the live rect,
-- subtract UIParent's origin, apply a stored-shaped point -- which
-- frames.getpoint_relative_name_y_inverted confirms is the safe direction. The
-- modules that shadow a native frame already stop following it while edit mode
-- is open, so this completes their intent rather than fighting it.
--
-- The pin itself is applied, not saved; only anchors the gesture actually moved
-- are written to the position store, alongside the dragged frame's own drop.
-- ---------------------------------------------------------------------------
local function PinToUIParent(entry)
  if not entry or not entry.frame then return false end

  local point, relative = U.GetFramePoint(entry.frame, 1)
  if not point or relative == UIParent then return false end

  -- A frame held by two points is sized by them, and a single replacement point
  -- would collapse it. Only a frame carried by one anchor is converted. If this
  -- client has no GetNumPoints the check simply does not apply.
  local countOk, count = pcall(entry.frame.GetNumPoints, entry.frame)
  if countOk and tonumber(count) and count > 1 then
    U.Debug("mover " .. entry.id .. ": held by " .. count ..
            " points; left riding its anchor")
    return false
  end

  local left = Edge(entry.frame, "GetLeft")
  local bottom = Edge(entry.frame, "GetBottom")
  if not left or not bottom then
    -- Nothing readable to convert (a frame with no resolved rect yet, or one
    -- hidden with none). Leaving the anchor alone is the safe outcome.
    U.Debug("mover " .. entry.id .. ": no readable rect to pin")
    return false
  end

  -- Edges and offsets are both in the frame's own units (EntryScale).
  local ratio = EntryScale(entry)
  local applied = U.ApplyFramePoint(entry.frame, {
    point = "BOTTOMLEFT", relativePoint = "BOTTOMLEFT",
    x = left - (Edge(UIParent, "GetLeft") or 0) / ratio,
    y = bottom - (Edge(UIParent, "GetBottom") or 0) / ratio,
  })
  if applied then
    trace.Event("pin", entry, nil, { fromRelative = trace.Name(relative) })
    U.Debug("mover " .. entry.id .. ": pinned to UIParent so it is not towed")
  end
  return applied
end

local function PinPassengers(dragged)
  local i
  for i = 1, table.getn(moverOrder) do
    local entry = movers[moverOrder[i]]
    if entry and entry ~= dragged and IsEntryVisible(entry) then
      PinToUIParent(entry)
    end
  end
end

-- Two anchors count as touching when their bounds meet, overlap, or leave a gap
-- of no more than two units, on both axes. The tolerance is deliberately far
-- smaller than MAGNET_DISTANCE: the default action-bar stack leaves four units
-- between bars, and those are ten separate anchors, not one block. It is not
-- zero because a flush pair still reads a unit or two apart once each anchor
-- has drawn its own outline.
local TOUCH_TOLERANCE = 3

local function BoundsTouch(a, b)
  return a.left < b.right + TOUCH_TOLERANCE and
         a.right > b.left - TOUCH_TOLERANCE and
         a.bottom < b.top + TOUCH_TOLERANCE and
         a.top > b.bottom - TOUCH_TOLERANCE
end

-- Everything touching the dragged anchor, plus everything touching those, and
-- so on outwards. Each member is recorded with the position it started from, so
-- the drag can keep re-deriving it from one offset instead of accumulating.
local function CollectFollowers(dragged)
  local rects, positions, followers = {}, {}, {}

  local i
  for i = 1, table.getn(moverOrder) do
    local other = movers[moverOrder[i]]
    if other and IsEntryVisible(other) then
      local position = EntryPosition(other)
      local left, right, bottom, top = MoverBounds(other, position)
      if left then
        rects[other.id] = { left = left, right = right,
                            bottom = bottom, top = top }
        positions[other.id] = position
      end
    end
  end

  local frontier = { rects[dragged.id] }
  if not frontier[1] then return followers end

  local taken = { [dragged.id] = true }
  local cursor = 1
  while cursor <= table.getn(frontier) do
    local current = frontier[cursor]
    cursor = cursor + 1
    for i = 1, table.getn(moverOrder) do
      local other = movers[moverOrder[i]]
      local rect = other and rects[other.id]
      if rect and not taken[other.id] and BoundsTouch(current, rect) then
        local position = positions[other.id]
        taken[other.id] = true
        table.insert(frontier, rect)
        table.insert(followers, {
          entry = other,
          point = position.point,
          relativePoint = position.relativePoint or position.point,
          x = tonumber(position.x) or 0,
          y = tonumber(position.y) or 0,
        })
      end
    end
  end

  return followers
end

local function MoveFollowers(entry, deltaX, deltaY)
  entry.followerDeltaX, entry.followerDeltaY = deltaX, deltaY
  local i
  for i = 1, table.getn(entry.followers or {}) do
    local follower = entry.followers[i]
    local factor = EntryScale(entry) / EntryScale(follower.entry)
    U.ApplyFramePoint(follower.entry.frame, {
      point = follower.point, relativePoint = follower.relativePoint,
      x = follower.x + deltaX * factor,
      y = follower.y + deltaY * factor,
    })
  end
end

-- Settles the group on the drop. Each member is computed from the position it
-- started at plus the final offset, never read back from the frame:
-- frames.getpoint_relative_name_y_inverted lists recapturing a freshly applied
-- point as a failed approach, and the arithmetic is exact here anyway.
--
-- The offset is taken from what CapturePosition actually stored for the dragged
-- frame, because that call re-resolves grid and magnet once more on the drop.
-- Reusing the last tick's offset would leave the group a few units behind that
-- correction. It falls back to the tick offset when the point names differ,
-- which is NormaliseAnchorEdge having converted the drop to a bottom anchor --
-- the frame is in the same place, so that offset is still the right one.
local function FinishFollowers(entry, before)
  local deltaX = entry.followerDeltaX or 0
  local deltaY = entry.followerDeltaY or 0

  local after = U.GetPosition(entry.id)
  if before and after and before.point == after.point and
     (before.relativePoint or before.point) ==
     (after.relativePoint or after.point) then
    deltaX = (tonumber(after.x) or 0) - (tonumber(before.x) or 0)
    deltaY = (tonumber(after.y) or 0) - (tonumber(before.y) or 0)
  end

  if deltaX == 0 and deltaY == 0 then return end

  local i
  for i = 1, table.getn(entry.followers or {}) do
    local follower = entry.followers[i]
    local factor = EntryScale(entry) / EntryScale(follower.entry)
    local position = {
      point = follower.point, relativePoint = follower.relativePoint,
      x = follower.x + deltaX * factor,
      y = follower.y + deltaY * factor,
    }
    -- The dragged frame's own clamp does not cover the group it tows.
    position = U.ClampPositionToScreen(follower.entry.frame, position)
    -- Applied as well as stored: an anchor the gesture moved has to keep its
    -- new place across a reload, and a member that was only ever riding a live
    -- anchor has no stored position of its own to fall back on.
    U.ApplyFramePoint(follower.entry.frame, position)
    U.SavePosition(follower.entry.id, position.point, position.relativePoint,
                   position.x, position.y)
    NormaliseAnchorEdge(follower.entry)
  end
end

local function ClearFollowers(entry)
  entry.followers = nil
  entry.followerSet = nil
  entry.followerDeltaX, entry.followerDeltaY = nil, nil
end

local function ReadDragPosition(frame)
  return ReadPlacement(frame)
end

-- GetCursorPosition is in screen space. The active frame's effective scale
-- converts it into that frame's anchor units; using UIParent's scale made a
-- scale-immune unit frame travel 1 / 0.843 times farther than the cursor.
local function ReadCursorPoint(entry, screenX, screenY)
  local cursor = U.G("GetCursorPosition")
  if type(cursor) ~= "function" then return nil end

  local cursorOk, x, y = pcall(cursor)
  -- A caller's own screen point (a touch-down) in place of the cursor's.
  if screenX then x, y = screenX, screenY end
  local frame = entry and entry.frame or UIParent
  local scaleOk, scale = pcall(frame.GetEffectiveScale, frame)
  x, y, scale = tonumber(x), tonumber(y), tonumber(scale)
  if not cursorOk or not scaleOk or not x or not y or
     not scale or scale <= 0 then return nil end
  return x / scale, y / scale
end

local function PositionChanged(before, after)
  if not before or not after then return true end
  return before.point ~= after.point or
         before.relativePoint ~= after.relativePoint or
         before.x ~= after.x or before.y ~= after.y
end

local StopDrag

-- Best effort only, not the safety net: IsMouseButtonDown appears nowhere in
-- this client's documented globals (documentation.json lists GetCursorPosition,
-- GetMouseFocus and the modifier-key queries, and no mouse-button state call),
-- and neither reference addon uses it. Where it is missing this reports "still
-- held" forever, which is why the drag now ends through the input Button's own
-- OnDragStop and OnMouseUp rather than through a poll.
local function LeftButtonStillDown()
  local fn = U.G("IsMouseButtonDown")
  if type(fn) ~= "function" then return true end
  local ok, down = pcall(fn, "LeftButton")
  if not ok then return true end
  return down and down ~= 0 and true or false
end

-- knowledge.json / widgets.thumb_reposition_during_drag_breaks_drag
-- (RUNTIME_FAILURE_CONFIRMED): re-anchoring a frame while this client is moving
-- it with StartMoving makes the client drop the drag, and with it the
-- OnDragStop that would end the gesture. The live feedback below rewrites
-- entry.frame's point on every tick, and the drag input rides that frame's
-- rect while it is idle -- so the moment a drag begins the input is cut loose
-- into UIParent space, given the anchor's current rect once, and never touched
-- again until the drop. Nothing in its hierarchy moves for the rest of the
-- gesture, which is the condition the settings slider's reliable thumb enjoys.
--
-- This is also why the input cannot simply stay parented to the handle: the
-- handle covers the anchor, so every tick of live movement would re-anchor an
-- ancestor of the frame the client is dragging.
local function DetachDragInput(entry)
  local frame, input = entry.frame, entry.dragInput
  if not frame or not input then return false end

  local widthOk, width = pcall(frame.GetWidth, frame)
  local heightOk, height = pcall(frame.GetHeight, frame)
  local centreOk, centreX, centreY = pcall(frame.GetCenter, frame)
  width, height = tonumber(width), tonumber(height)
  centreX, centreY = tonumber(centreX), tonumber(centreY)

  -- Without a usable rect the input keeps the SetAllPoints(handle) stretch it
  -- was created with. That is the weaker arrangement this record warns about,
  -- so it is reported rather than passed over silently.
  if not widthOk or not heightOk or not centreOk or not width or not height or
     not centreX or not centreY or width <= 0 or height <= 0 then
    U.Debug("mover " .. entry.id .. ": drag input keeps its handle anchor")
    return false
  end

  -- The input lives in UIParent's grid space. Convert the target's centre and
  -- dimensions from its own anchor space before cutting the input loose.
  local ratio = EntryScale(entry)
  local left, right, bottom, top = outline.Get(entry)
  width, height = width + left + right, height + bottom + top
  centreX = centreX + (right - left) / 2
  centreY = centreY + (top - bottom) / 2
  input:ClearAllPoints()
  input:SetWidth(width * ratio)
  input:SetHeight(height * ratio)
  input:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
                 centreX * ratio, centreY * ratio)
  return true
end

-- Returns the input to the handle it covers, so the next press lands on it.
local function ReattachDragInput(entry)
  local input = entry.dragInput
  if not input or not entry.handle then return false end
  input:ClearAllPoints()
  input:SetAllPoints(entry.handle)
  return true
end

-- touchX, touchY: mobile's touch-down point (touchDrag below). The finger is
-- then read from the cursor and nothing enters native movement.
local function StartDrag(entry, touchX, touchY)
  -- Start only after the client recognises its registered drag gesture. The
  -- invisible input Button remains in native StartMoving until OnDragStop, the
  -- same lifecycle used by U.CreateSlider's reliable thumb. The visible anchor
  -- is moved separately from cursor coordinates so snapping cannot interrupt
  -- the input Button's matching release callback.
  if entry.dragging then return true end

  -- Detach everything still riding a live anchor, so what moves is decided by
  -- the group below and by nothing else. The dragged frame is converted too:
  -- until it sits in UIParent space it has no bounds to collect a group with --
  -- EntryPosition rejects a point relative to anything else.
  PinToUIParent(entry)
  PinPassengers(entry)
  -- With grouping off the pins above are the whole of it: every anchor is
  -- independent, and this gesture moves the one under the cursor.
  entry.followers = MoverConfig().groupTouching and CollectFollowers(entry) or {}
  entry.followerSet = {}
  entry.followerDeltaX, entry.followerDeltaY = 0, 0
  local followerIndex
  for followerIndex = 1, table.getn(entry.followers) do
    entry.followerSet[entry.followers[followerIndex].entry.id] = true
  end

  local frame = entry.frame
  local input = entry.dragInput
  if not input then return false end

  if not touchX then
    DetachDragInput(entry)

    if not pcall(input.SetMovable, input, true) then
      U.Error("mover " .. entry.id .. ": SetMovable failed; drag input is unavailable")
      ReattachDragInput(entry)
      return false
    end

    if pcall(input.StartMoving, input) then
      pcall(input.StopMovingOrSizing, input)
    end

    if not pcall(input.StartMoving, input) then
      U.Error("mover " .. entry.id .. ": StartMoving failed; drag input will not move")
      ReattachDragInput(entry)
      return false
    end
  end

  entry.dragging = true
  -- PinToUIParent above has already reduced the visible anchor to one stable
  -- point. Keep that point independent of the native input Button's movement.
  entry.dragStartPosition = ReadDragPosition(frame)
  entry.dragCursorX, entry.dragCursorY = ReadCursorPoint(entry, touchX, touchY)
  -- Where the anchor is now. SnapToMovers reads this to know which way it is
  -- travelling when it has to undo an overlap; it is updated below on every
  -- tick that settles on a position, so it always names the last place the
  -- anchor was clear.
  entry.snapFromX = entry.dragStartPosition and entry.dragStartPosition.x
  entry.snapFromY = entry.dragStartPosition and entry.dragStartPosition.y
  U.RegisterUpdate("mover.drag", 0, function()
    if not entry.dragging then
      U.UnregisterUpdate("mover.drag")
      return
    end
    if not LeftButtonStillDown() then
      StopDrag(entry)
      return
    end

    local origin = entry.dragStartPosition
    local cursorX, cursorY = ReadCursorPoint(entry)
    if not origin or not cursorX or not entry.dragCursorX then return end
    local deltaX = cursorX - entry.dragCursorX
    local deltaY = cursorY - entry.dragCursorY
    -- Selecting a mover with an ordinary click must not silently snap it.
    if deltaX == 0 and deltaY == 0 then return end
    local point, relativePoint = origin.point, origin.relativePoint
    local x = (tonumber(origin.x) or 0) + deltaX
    local y = (tonumber(origin.y) or 0) + deltaY
    local snappedX, snappedY = ResolveSnap(
      entry, point, origin.relative, relativePoint, x, y)

    -- The cursor origin above remains stable for the full gesture, so applying
    -- this point every shared-driver tick gives immediate feedback without
    -- accumulating a new grab offset at each grid or magnet boundary.
    U.ApplyFramePoint(frame, {
      point = point, relativePoint = relativePoint,
      x = snappedX, y = snappedY,
    })
    entry.snapFromX, entry.snapFromY = snappedX, snappedY
    -- The offset the frame actually took, snapping included, is the offset the
    -- rest of the group takes.
    MoveFollowers(entry, snappedX - (tonumber(origin.x) or 0),
                  snappedY - (tonumber(origin.y) or 0))
    UpdateAlignmentGuides(entry, point, relativePoint, snappedX, snappedY)
  end)
  return true
end

StopDrag = function(entry)
  if not entry.dragging then return false end
  entry.dragging = false
  U.UnregisterUpdate("mover.drag")

  local input = entry.dragInput
  if input then
    pcall(input.StopMovingOrSizing, input)
    ReattachDragInput(entry)
  end
  local before = entry.dragStartPosition
  entry.dragStartPosition = nil
  entry.dragCursorX, entry.dragCursorY = nil, nil
  HideAlignmentGuides()
  if not PositionChanged(before, ReadDragPosition(entry.frame)) then
    ClearFollowers(entry)
    return true
  end
  local captured = CapturePosition(entry)
  entry.snapFromX, entry.snapFromY = nil, nil
  FinishFollowers(entry, before)
  ClearFollowers(entry)
  -- The panel follows its anchor while the frame is dragged; once the drop is
  -- stored, reconsider which side of the anchor still has room for it.
  if activeMover == entry and type(U.PlaceMoverPanel) == "function" then
    U.PlaceMoverPanel()
  end
  return captured
end

-- ---------------------------------------------------------------------------
-- Drag handle
--
-- Created on first unlock and reused afterwards. knowledge.json /
-- scripts.child_onupdate_unreliable applies here: the handle is populated
-- synchronously at creation and never waits on an OnUpdate tick to become
-- usable.
--
-- The counters exist so /uui check can report whether the client delivered
-- mouse and drag events at all. Without them a handle that never receives
-- OnDragStart is indistinguishable from one whose StartMoving failed.
-- ---------------------------------------------------------------------------
local handleCount = 0
-- Mover handles cover complete interface elements while edit mode is active.
-- A small offset is not enough for elements with raised child frames (action
-- buttons and their cooldown/readout layers are one example): those children
-- can win mouse hit-testing over part of the mover. Keep the offset relative
-- to the moved frame so separate frame ordering is preserved, but leave enough
-- room above its complete child hierarchy for one continuous drag surface.
local HANDLE_LEVEL_OFFSET = 100

-- Lowest strata a drag input may take (see RaiseHandle). MEDIUM clears the
-- top-right HUD; HIGH would cover the edit panels, which sit there.
local INPUT_STRATA_FLOOR = "MEDIUM"
local INPUT_STRATA_RANK = {
  BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5,
  FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8,
}

-- The anchor draws the client's own Edit Mode selection nine-slice
-- (M.modernWow.moveUI) rather than a flat panel inside a stack of stepped
-- glow strips. The art is Blizzard's, carries its own falloff, and already
-- says what the strips were approximating: cyan for an anchor being pointed
-- at, gold for the one that is selected.
--
-- Every piece is a 16-unit cell centred on the frame's own edge, so the
-- border straddles it by `straddle` in each direction and the centre fill is
-- inset by the same amount. Both kits share one sheet, so a state change is
-- a texture coordinate change rather than a rebuild.
local function CreateHandleArt(handle)
  local token = M.modernWow.moveUI
  if not token or not handle.CreateTexture then return nil end

  local piece, straddle = token.piece, token.straddle
  local art = { pieces = {} }

  -- The fill covers the frame exactly, so it meets the border line rather
  -- than stopping short of it. NineSlice.lua's SetupCenter anchors the Center
  -- to the corner pieces, not to the frame: TOPLEFT to TopLeftCorner's
  -- BOTTOMRIGHT plus the layout's (-8, 8). That corner straddles the frame
  -- corner by `straddle`, so its BOTTOMRIGHT is already `straddle` inside the
  -- frame and the offset puts the fill back on the frame's own edge. Reading
  -- those offsets as frame-relative gives a fill inset or outset by a whole
  -- straddle -- an unfilled band inside the rim, or art spilling past it.
  art.fill = handle:CreateTexture(nil, "BACKGROUND")
  art.fill:SetAllPoints(handle)

  -- `key` names the cell in whichever kit is current; `flipH`/`flipV` reverse
  -- its coordinates, which is how core/media.lua's single authored top-left
  -- corner becomes the other three (the same reversal U.ModernWowHorizontalBar
  -- uses for its flipped divider).
  local function Piece(path, key, flipH, flipV)
    local texture = handle:CreateTexture(nil, "ARTWORK")
    texture:SetTexture(path)
    table.insert(art.pieces, {
      texture = texture, key = key, flipH = flipH, flipV = flipV,
    })
    return texture
  end

  local sheet, vertical = token.texture, token.textureVertical

  local topLeft = Piece(sheet, "corner", false, false)
  topLeft:SetWidth(piece)
  topLeft:SetHeight(piece)
  topLeft:SetPoint("TOPLEFT", handle, "TOPLEFT", -straddle, straddle)

  local topRight = Piece(sheet, "corner", true, false)
  topRight:SetWidth(piece)
  topRight:SetHeight(piece)
  topRight:SetPoint("TOPRIGHT", handle, "TOPRIGHT", straddle, straddle)

  local bottomLeft = Piece(sheet, "corner", false, true)
  bottomLeft:SetWidth(piece)
  bottomLeft:SetHeight(piece)
  bottomLeft:SetPoint("BOTTOMLEFT", handle, "BOTTOMLEFT", -straddle, -straddle)

  local bottomRight = Piece(sheet, "corner", true, true)
  bottomRight:SetWidth(piece)
  bottomRight:SetHeight(piece)
  bottomRight:SetPoint("BOTTOMRIGHT", handle, "BOTTOMRIGHT", straddle, -straddle)

  local top = Piece(sheet, "top", false, false)
  top:SetHeight(piece)
  top:SetPoint("TOPLEFT", handle, "TOPLEFT", straddle, straddle)
  top:SetPoint("TOPRIGHT", handle, "TOPRIGHT", -straddle, straddle)

  local bottom = Piece(sheet, "bottom", false, false)
  bottom:SetHeight(piece)
  bottom:SetPoint("BOTTOMLEFT", handle, "BOTTOMLEFT", straddle, -straddle)
  bottom:SetPoint("BOTTOMRIGHT", handle, "BOTTOMRIGHT", -straddle, -straddle)

  local left = Piece(vertical, "left", false, false)
  left:SetWidth(piece)
  left:SetPoint("TOPLEFT", handle, "TOPLEFT", -straddle, -straddle)
  left:SetPoint("BOTTOMLEFT", handle, "BOTTOMLEFT", -straddle, straddle)

  local right = Piece(vertical, "right", false, false)
  right:SetWidth(piece)
  right:SetPoint("TOPRIGHT", handle, "TOPRIGHT", straddle, -straddle)
  right:SetPoint("BOTTOMRIGHT", handle, "BOTTOMRIGHT", straddle, straddle)

  return art
end

local function SetHandleArtShown(entry, shown)
  local art = entry and entry.handleArt
  if not art then return end

  local index = nil
  for index = 1, table.getn(art.pieces) do
    if shown then
      art.pieces[index].texture:Show()
    else
      art.pieces[index].texture:Hide()
    end
  end
  if shown then art.fill:Show() else art.fill:Hide() end
end

local function ApplyHandleState(entry)
  if not entry or not entry.handle then return end

  local selected = activeMover == entry
  local highlighted = selected or entry.listHovered
  local token = M.modernWow.moveUI
  local art = entry.handleArt

  if art and token then
    local kit = highlighted and token.selected or token.hover
    local state = "idle"
    if highlighted then
      state = "selected"
    elseif entry.hovered then
      state = "hover"
    end

    local index = nil
    for index = 1, table.getn(art.pieces) do
      local part = art.pieces[index]
      local cell = kit[part.key]
      local u1, u2, v1, v2 = cell[1], cell[2], cell[3], cell[4]
      if part.flipH then u1, u2 = u2, u1 end
      if part.flipV then v1, v2 = v2, v1 end
      -- knowledge.json / textures.rle_512_tga_atlas_four_arg_supported: only
      -- the four-argument form is used, guarded like every other texture call
      -- on this client.
      pcall(part.texture.SetTexCoord, part.texture, u1, u2, v1, v2)
      part.texture:SetAlpha((U.mobile and state == "idle" and token.mobileIdle) or
                            token.alpha[state])
    end

    art.fill:SetTexture(kit.fill)
    art.fill:SetAlpha(token.fillAlpha[state])
  end

  -- Shown on hover too, as Forever's selection label is
  -- (EditModeSystemSelectionBaseMixin:ShowEditInstructions). Forever names the
  -- hovered system in a cursor tooltip instead; the shared GameTooltip is not
  -- ours to use here (rules/unreal-ui-design.md), so the label carries it.
  if entry.handle.label then
    if highlighted or entry.hovered then
      entry.handle.label:Show()
    else
      entry.handle.label:Hide()
    end
  end
end

-- Click-outside deselect.
--
-- A full-screen Button under everything edit mode draws: every anchor's drag
-- input takes its strata from the frame it moves, and the edit panel, the
-- contextual panel and the advanced drawer are ordinary windows, so all of
-- them sit above BACKGROUND and take their own clicks first. What reaches
-- this is a click on nothing -- which is the gesture that deselects.
--
-- It exists only while an anchor is selected, and that is deliberate. A
-- mouse-enabled frame over UIParent also stops clicks reaching WorldFrame, so
-- a catcher shown for all of edit mode would cost camera turning and
-- targeting the whole time it is open. Bound to the selection instead, the
-- capture lasts exactly until the click that ends it, and edit mode with
-- nothing selected still behaves like the rest of the UI.
--
-- Every button deselects, not just the left one: the frame swallows a click
-- whether or not that button can fire OnClick, so registering fewer would
-- leave a right-click both unable to turn the camera and unable to clear the
-- selection that is blocking it.
--
-- Shape taken from quickbind's shade (modules/quickbind.lua CreateShade),
-- which swallows world clicks the same way and is known to work here: a
-- Button over UIParent at BACKGROUND, frame level 0. This one draws nothing,
-- so the alignment grid one level above it is unaffected.
local function CreateClickCatcher(onOutsideClick)
  local catcher = CreateFrame("Button", "UnrealUIMoverClickCatcher", UIParent)
  pcall(catcher.SetAllPoints, catcher, UIParent)
  pcall(catcher.SetFrameStrata, catcher, "BACKGROUND")
  pcall(catcher.SetFrameLevel, catcher, 0)
  pcall(catcher.EnableMouse, catcher, true)
  pcall(catcher.RegisterForClicks, catcher, "LeftButtonUp", "RightButtonUp")
  catcher:SetScript("OnClick", onOutsideClick)
  catcher:Hide()
  return catcher
end

-- ---------------------------------------------------------------------------
-- Arrow keys held off the client while an anchor is selected
--
-- The edit-mode key catcher hears the arrows, but it does not stop the binding
-- layer: this client resolves a bound key before an addon frame hears it
-- (core/searchbox.lua, modules/quickbind.lua), so a nudge also turned or moved
-- the character (user report, 2026-09-29). While an anchor is selected, each
-- bound arrow is taken off the client with SetBinding and put back when the
-- selection ends -- core/searchbox.lua's typing-mode mechanism. The catcher
-- receives unbound keys too, so nudging is unaffected.
--
-- Nothing is saved: the change is to the live set only and SaveBindings is
-- never called. The held list is still written to SavedVariables, so keys left
-- off by a disconnect or crash mid-edit are put back on the next load, and
-- leaving the world releases them first.
-- ---------------------------------------------------------------------------
local nudgeKeys = {
  KEYS = { "LEFT", "RIGHT", "UP", "DOWN" },
  held = {},   -- { { key = , command = }, ... }
}

function nudgeKeys.Call(name, a1, a2)
  local fn = U.G(name)
  if type(fn) ~= "function" then return nil end
  local ok, result = pcall(fn, a1, a2)
  if not ok then return nil end
  return result
end

-- Saved flat, key -> command: core/config.lua keeps one level of nesting in
-- module settings, so a saved list of { key, command } is dropped on reload.
function nudgeKeys.Store(held)
  local config = MoverConfig()
  if held then
    local map, i = {}, nil
    for i = 1, table.getn(held) do map[held[i].key] = held[i].command end
    config.heldKeys = map
  end
  if type(config.heldKeys) ~= "table" then config.heldKeys = {} end
  local list, key, command = {}, nil, nil
  for key, command in pairs(config.heldKeys) do
    table.insert(list, { key = key, command = command })
  end
  return list
end

function nudgeKeys.Hold()
  if table.getn(nudgeKeys.held) > 0 then return end
  local held = {}
  local i
  for i = 1, table.getn(nudgeKeys.KEYS) do
    local key = nudgeKeys.KEYS[i]
    local command = nudgeKeys.Call("GetBindingAction", key)
    if type(command) == "string" and command ~= "" then
      nudgeKeys.Call("SetBinding", key)
      table.insert(held, { key = key, command = command })
    end
  end
  nudgeKeys.held = held
  nudgeKeys.Store(held)
end

-- Puts back every held key the client has not been given to something else.
function nudgeKeys.Release(list)
  list = list or nudgeKeys.held
  local i
  for i = 1, table.getn(list) do
    local entry = list[i]
    if type(entry) == "table" and type(entry.key) == "string" and
       type(entry.command) == "string" then
      local current = nudgeKeys.Call("GetBindingAction", entry.key)
      if type(current) ~= "string" or current == "" then
        nudgeKeys.Call("SetBinding", entry.key, entry.command)
      end
    end
  end
  nudgeKeys.held = {}
  nudgeKeys.Store({})
end

if type(U.RegisterEvent) == "function" then
  U.RegisterEvent("PLAYER_ENTERING_WORLD", function()
    if table.getn(nudgeKeys.held) > 0 then return end
    local leftovers = nudgeKeys.Store()
    if table.getn(leftovers) > 0 then nudgeKeys.Release(leftovers) end
  end)
  U.RegisterEvent("PLAYER_LEAVING_WORLD", function() nudgeKeys.Release() end)
end

-- True once the user closed the selected anchor's panel. The anchor stays
-- selected so it can be moved without the panel in the way; dragging it does
-- not bring the panel back, a plain click on it does.
local panelDismissed = false

-- quiet: select without opening its panel (a mobile drag).
local function SetActiveMover(entry, reopenPanel, quiet)
  local previous = activeMover
  activeMover = entry
  if entry ~= previous or reopenPanel then panelDismissed = false end
  if quiet and entry ~= previous then
    panelDismissed = true
    if type(U.HideMoverPanel) == "function" then U.HideMoverPanel() end
  end
  ApplyHandleState(previous)
  if entry ~= previous then ApplyHandleState(entry) end

  if entry and unlocked then nudgeKeys.Hold() else nudgeKeys.Release() end

  -- A local function is in scope inside its own body, so the catcher can call
  -- straight back here to clear the selection it was created for.
  if entry and unlocked then
    if not clickCatcher then
      clickCatcher = CreateClickCatcher(function() SetActiveMover(nil) end)
    end
    clickCatcher:Show()
  elseif clickCatcher then
    clickCatcher:Hide()
  end

  -- The panel belongs to the anchor, not to the edit window: it is handed the
  -- addon-owned handle so it can sit beside that anchor and carry its label as
  -- the window title. Using the handle rather than entry.frame also keeps the
  -- panel off a client-owned relative when a mover deliberately owns a native
  -- root such as Classic's MainMenuBar.
  --
  -- Which movers have a panel is not decided here: a module registers one for
  -- its own mover id (core/moverpanel.lua), and a mover with no registered
  -- panel simply selects with nothing beside it.
  if entry and panelDismissed then
    -- Closed by the user for this selection: leave it down.
    return
  elseif entry and type(entry.id) == "string" and
     type(U.ShowMoverPanel) == "function" then
    U.ShowMoverPanel(entry.id, {
      id = entry.id, frame = entry.handle or entry.frame, label = entry.label,
    })
  elseif type(U.HideMoverPanel) == "function" then
    U.HideMoverPanel()
  end
end

-- Deselects whatever handle is selected. The contextual panel's close button
-- calls this rather than hiding itself, so the handle stops being highlighted
-- at the same moment its panel goes away; SetActiveMover(nil) is what takes the
-- panel down. Returns false when nothing was selected, which lets
-- U.CloseMoverPanel fall back to a plain hide.
function U.ClearMoverSelection()
  if not activeMover then return false end
  SetActiveMover(nil)
  return true
end

-- The contextual panel's close button: hides the panel but keeps the anchor
-- selected (highlight, arrow-key nudging, click-outside deselect). Returns
-- false when nothing is selected, so U.CloseMoverPanel falls back to a hide.
function U.DismissMoverPanel()
  if not activeMover then return false end
  panelDismissed = true
  if type(U.HideMoverPanel) == "function" then U.HideMoverPanel() end
  return true
end

local function RaiseHandle(entry)
  if not entry or not entry.handle then return false end
  local levelOk, level = pcall(entry.frame.GetFrameLevel, entry.frame)
  if not levelOk or not tonumber(level) then return false end
  local handleLevel = level + HANDLE_LEVEL_OFFSET
  local raised = pcall(entry.handle.SetFrameLevel, entry.handle, handleLevel)

  -- Handles are UIParent children so UI scale is inherited once, not again
  -- from the target. Match the target's resolved strata explicitly.
  local strataOk, targetStrata = pcall(entry.frame.GetFrameStrata, entry.frame)
  if not strataOk or type(targetStrata) ~= "string" or
     targetStrata == "PARENT" then
    targetStrata = "MEDIUM"
  end
  pcall(entry.handle.SetFrameStrata, entry.handle, targetStrata)

  if entry.dragInput then
    -- The input is a UIParent child, so it does not inherit the moved frame's
    -- strata. Without matching it the handle would win hit-testing and the
    -- drag gesture would never reach the Button that owns it.
    --
    -- Read from the moved frame, not the handle. /uui movesnap 2026-09-17: at
    -- unlock every handle read GetFrameStrata "PARENT" (it inherits), so the
    -- input was set to "PARENT" too and resolved against UIParent -- MEDIUM.
    -- That is above a LOW anchor but BELOW the HIGH cast bars, whose handles
    -- then covered their inputs: 0 OnEnter, 0 drag starts, unselectable.
    -- Most anchors inherit their target's strata. A native root may contain
    -- client buttons above that level, so a caller can raise only the temporary
    -- edit-mode input without changing the actual frame's draw order.
    local strata = entry.inputStrata or targetStrata
    -- Floor it at INPUT_STRATA_FLOOR. An anchor under a BACKGROUND or LOW frame
    -- (minimap, quest and craft trackers) otherwise lost its input wherever
    -- MEDIUM HUD overlapped it -- the native buff and debuff buttons in the
    -- top-right corner -- and could not be picked up there (user report,
    -- 2026-09-29). Only the temporary input is raised; the frame keeps its
    -- strata, and the edit panels stay above it at HIGH.
    if not strata or (INPUT_STRATA_RANK[strata] or 0) <
                     INPUT_STRATA_RANK[INPUT_STRATA_FLOOR] then
      strata = INPUT_STRATA_FLOOR
    end
    pcall(entry.dragInput.SetFrameStrata, entry.dragInput, strata)
    pcall(entry.dragInput.SetFrameLevel, entry.dragInput, handleLevel + 1)
  end
  return raised
end

-- Mobile: an anchor moves as soon as the finger on it does, with no hold. The
-- client's own drag starts only after one, and a moving touch sends no press or
-- release to any frame (knowledge.json / mobile.touch_drag_no_mouse_events),
-- so the touch is read from the cursor, which follows the finger: a move after
-- a rest is a new touch, travel past `slop` from an anchor drags it, and a rest
-- drops it. Moving again on the anchor picks it up again. Seconds and UIParent
-- units.
local touchDrag = { gap = 0.2, jump = 200, slop = 6, claims = {} }

-- A mobile owner's own edit-mode control on an anchor (the chat's resize grip,
-- mobile/chatlayout.lua) keeps a touch that starts on it: fn(x, y) gets the
-- touch-down point in screen units and returns true to keep it from the drag.
function U.AddMoverTouchClaim(fn)
  if type(fn) == "function" then table.insert(touchDrag.claims, fn) end
end

function touchDrag.Claimed(x, y)
  local i
  for i = 1, table.getn(touchDrag.claims) do
    local ok, claimed = pcall(touchDrag.claims[i], x, y)
    if ok and claimed then return true end
  end
  return false
end

-- The anchor under a screen point. `hovered` is the client's own hit test, so a
-- window over an anchor keeps the finger; the rect check drops a stale one.
-- A `touchRect` anchor is taken by its rect alone.
function touchDrag.Under(x, y)
  local i
  for i = 1, table.getn(moverOrder) do
    local entry = movers[moverOrder[i]]
    local input = entry and entry.handleShown and
                  (entry.hovered or entry.touchRect) and entry.dragInput
    if input then
      local ok, scale = pcall(input.GetEffectiveScale, input)
      scale = ok and tonumber(scale) or nil
      local left, right = Edge(input, "GetLeft"), Edge(input, "GetRight")
      local bottom, top = Edge(input, "GetBottom"), Edge(input, "GetTop")
      if scale and scale > 0 and left and right and bottom and top and
         x / scale >= left and x / scale <= right and
         y / scale >= bottom and y / scale <= top then
        return entry
      end
    end
  end
  return nil
end

function touchDrag.Drop()
  local entry = touchDrag.entry
  touchDrag.entry = nil
  if entry and entry.dragging then
    entry.dragStops = entry.dragStops + 1
    StopDrag(entry)
  end
end

function touchDrag.Step()
  local cursor = U.G("GetCursorPosition")
  if type(cursor) ~= "function" then return end
  local ok, x, y = pcall(cursor)
  x, y = tonumber(x), tonumber(y)
  if not ok or not x or not y then return end
  if not touchDrag.x then
    touchDrag.x, touchDrag.y = x, y
    return
  end

  local now = GetTime()
  local scaleOk, unit = pcall(UIParent.GetEffectiveScale, UIParent)
  unit = scaleOk and tonumber(unit) or 1
  local dx, dy = math.abs(x - touchDrag.x), math.abs(y - touchDrag.y)
  local rested = not touchDrag.at or now - touchDrag.at > touchDrag.gap

  if dx == 0 and dy == 0 then
    if rested then touchDrag.Drop() end
  else
    local fresh = rested or dx > touchDrag.jump * unit or
                  dy > touchDrag.jump * unit
    touchDrag.x, touchDrag.y, touchDrag.at = x, y, now
    if fresh then
      -- The hover follows the finger: read it from the next frame on.
      touchDrag.Drop()
      touchDrag.startX, touchDrag.startY = x, y
      touchDrag.candidate = nil
      return
    end
  end

  local startX, startY = touchDrag.startX, touchDrag.startY
  if touchDrag.entry or not startX then return end
  -- A finger on the editor's windows never takes the anchor under them.
  if (U.MobileEditor and U.MobileEditor.Covers(startX, startY)) or
     touchDrag.Claimed(startX, startY) then
    touchDrag.startX = nil
    return
  end
  touchDrag.candidate = touchDrag.candidate or touchDrag.Under(startX, startY)
  local entry = touchDrag.candidate
  if not entry or (math.abs(x - startX) < touchDrag.slop * unit and
                   math.abs(y - startY) < touchDrag.slop * unit) then
    return
  end

  -- One drag per touch.
  touchDrag.startX, touchDrag.candidate = nil, nil
  if not entry.handleShown or entry.dragging then return end
  entry.dragGesture = true
  SetActiveMover(entry, nil, true)
  entry.dragStarts = entry.dragStarts + 1
  if StartDrag(entry, startX, startY) then touchDrag.entry = entry end
end

-- The edit window's options: one set of writes for the desktop window below
-- and the mobile editor (mobile/editmode.lua, U.MoverEditOptions).
local editOptions = {
  gridMin = MIN_GRID_SIZE, gridMax = MAX_GRID_SIZE, gridStep = GRID_SIZE_STEP,
  Config = MoverConfig,
  GridSize = GridSize,
}

function editOptions.Dragging() return touchDrag.entry ~= nil end

-- Where an anchor is drawn now, in UIParent units: left, right, bottom, top.
-- The live frame first: a mobile default place is not the entry's default.
function editOptions.Bounds(id)
  local left, right, bottom, top = LiveRect(movers[id])
  if left then return left, right, bottom, top end
  return U.MoverBounds(id)
end

-- The shown anchors' bounds.
function editOptions.Anchors()
  local list, i = {}, nil
  for i = 1, table.getn(moverOrder) do
    local entry = movers[moverOrder[i]]
    if entry and entry.handleShown then
      local left, right, bottom, top = editOptions.Bounds(entry.id)
      if left and right and bottom and top then
        table.insert(list, { left = left, right = right,
                             bottom = bottom, top = top })
      end
    end
  end
  return list
end

editOptions.Exit = function() U.LockUI() end

function U.MoverEditOptions() return editOptions end

-- On with edit mode, off (dropping a held anchor) when it closes.
function touchDrag.Watch(on)
  if not U.mobile then return end
  touchDrag.Drop()
  touchDrag.x, touchDrag.at = nil, nil
  touchDrag.startX, touchDrag.candidate = nil, nil
  if on then
    U.RegisterUpdate("mover.touch", 0, touchDrag.Step)
  else
    U.UnregisterUpdate("mover.touch")
  end
end

local function CreateHandle(entry)
  handleCount = handleCount + 1

  -- Named because an unnamed Button gives the client nothing to report in an
  -- error, and the mover handles are exactly what a drag failure is about.
  local handle = CreateFrame("Button", "UnrealUIMoverHandle" .. handleCount,
                             UIParent)
  handle:SetAllPoints(entry.frame)
  -- Visual only: every script lives on the input below. A mouse-enabled handle
  -- that ends up above its input swallows the hover and the drag.
  pcall(handle.EnableMouse, handle, false)

  -- Match the settings slider's reliable two-layer drag: this visible handle
  -- never enters native movement. A separate transparent Button owns the
  -- complete OnDragStart -> StartMoving -> OnDragStop gesture while the anchor
  -- below it follows the shared cursor updater.
  --
  -- It is a UIParent child rather than a child of the handle, because the
  -- handle covers the anchor and therefore moves with it: see DetachDragInput
  -- for why nothing in the dragged Button's hierarchy may be re-anchored while
  -- the client is moving it. frames.movable_drag_requires_button_handle rules
  -- out a plain Frame raised by strata, not a Button ordered by frame level,
  -- and U.CreateSlider's thumb is the working precedent for a Button that is
  -- not parented to what it moves. While idle it still covers the handle
  -- exactly, so the press that starts a drag lands on it.
  --
  -- Its shown state deliberately follows ShowHandle/HideHandle, not
  -- handle:IsVisible(). Unit and cast frames are hidden while empty and expose
  -- their edit-mode shells on the next shared refresh after U.UnlockUI. If the
  -- UIParent-owned input inherits that brief hidden state, nothing calls back
  -- into the mover when the shell appears and the visible anchor can never be
  -- hovered. The mover lifetime is the authoritative mouse gate.
  local input = CreateFrame("Button", "UnrealUIMoverDragInput" .. handleCount,
                            UIParent)
  input:SetAllPoints(handle)
  -- Mobile drags from the cursor instead (touchDrag).
  if not U.mobile then input:RegisterForDrag("LeftButton") end
  pcall(input.EnableMouse, input, true)

  -- No U.CreateBackdrop here: the Edit Mode art carries its own centre fill
  -- and border, and a flat panel under it would only show through the art's
  -- transparent straddle.
  entry.handleArt = CreateHandleArt(handle)

  -- knowledge.json / buttons.plain_settext_no_fontstring: an untemplated Button
  -- can accept SetText without ever showing a FontString, so the label is a
  -- FontString unrealUI creates and owns rather than the Button's own text.
  local label = U.CreateLabel(handle, {
    size = M.fontSize.small,
    color = M.color.text,
    inherits = "GameFontNormal",
  })
  if label then
    label:SetPoint("CENTER", handle, "CENTER", 0, 0)
    label:SetText(entry.label)
  end
  handle.label = label

  -- knowledge.json / scripts.handler_arguments_direct: these close over entry
  -- instead of depending on the callback argument shape.
  -- dragGesture tells OnClick whether this press was a drag: a drag keeps a
  -- closed panel closed, a plain click on the anchor reopens it.
  input:SetScript("OnMouseDown", function() entry.dragGesture = nil end)

  input:SetScript("OnDragStart", function()
    entry.dragGesture = true
    SetActiveMover(entry)
    entry.dragStarts = entry.dragStarts + 1
    StartDrag(entry)
  end)

  input:SetScript("OnDragStop", function()
    entry.dragStops = entry.dragStops + 1
    StopDrag(entry)
  end)

  -- Second release path. The detached input stays under the cursor for the
  -- whole native move, so a release lands on it even when the client does not
  -- deliver the drag callback; StopDrag is idempotent, so receiving both is
  -- harmless. This matters because this client documents no
  -- IsMouseButtonDown -- see LeftButtonStillDown -- and therefore offers no
  -- way to poll a missed release back out of the shared updater.
  input:SetScript("OnMouseUp", function()
    -- Mobile sends this mid-touch after a hold; a rest ends its drag.
    if not U.mobile then StopDrag(entry) end
  end)

  input:SetScript("OnClick", function()
    SetActiveMover(entry, not entry.dragGesture)
    entry.dragGesture = nil
  end)

  -- OnEnter is instrumentation as much as highlight: if the enter count stays
  -- at zero the client is not routing mouse input to the handle at all, which
  -- is a different failure from a drag that starts and does not move.
  input:SetScript("OnEnter", function()
    entry.enters = entry.enters + 1
    entry.hovered = true
    ApplyHandleState(entry)
  end)

  input:SetScript("OnLeave", function()
    entry.hovered = false
    ApplyHandleState(entry)
  end)

  entry.handle = handle
  entry.dragInput = input
  RaiseHandle(entry)
  ApplyHandleState(entry)
  return handle
end

-- The edit window, its anchor drawer and the per-anchor settings panel all sit
-- at HIGH. A moved frame in HIGH or above (the cast bars, raised over crafting
-- windows) puts its handle there too, at frame level + HANDLE_LEVEL_OFFSET, so
-- the handle drew over those panels. While its handle is shown such a frame is
-- held at MEDIUM; the strata it had is restored when the handle goes away.
local EDIT_CHROME_STRATA = "HIGH"
local EDIT_TARGET_STRATA = "MEDIUM"

local function LowerForEdit(entry)
  if entry.editStrata then return end
  local ok, strata = pcall(entry.frame.GetFrameStrata, entry.frame)
  if not ok or type(strata) ~= "string" then return end
  if (INPUT_STRATA_RANK[strata] or 0) <
     INPUT_STRATA_RANK[EDIT_CHROME_STRATA] then
    return
  end
  if pcall(entry.frame.SetFrameStrata, entry.frame, EDIT_TARGET_STRATA) then
    entry.editStrata = strata
  end
end

local function RestoreEditStrata(entry)
  local strata = entry.editStrata
  if not strata then return end
  entry.editStrata = nil
  pcall(entry.frame.SetFrameStrata, entry.frame, strata)
end

local function HideHandle(entry)
  entry.handleShown = false
  RestoreEditStrata(entry)
  -- An anchor whose element a module has just switched off must not stay
  -- selected: its highlight and panel would be gone, but the click catcher
  -- holding the screen would not.
  if activeMover == entry then SetActiveMover(nil) end
  if type(U.SetMoverSampleShown) == "function" then
    pcall(U.SetMoverSampleShown, entry.id, false)
  end
  if not entry.handle then return end
  -- Hiding a Button during a drag does not reliably promise an OnDragStop on
  -- this client. Finish it explicitly so locking the UI or hiding an element
  -- can never leave its frame attached to the cursor.
  if entry.dragging then StopDrag(entry) end
  entry.hovered = false
  entry.listHovered = false
  if entry.handle.label then entry.handle.label:Hide() end
  SetHandleArtShown(entry, false)
  if entry.dragInput then entry.dragInput:Hide() end
  entry.handle:Hide()
end

-- A module may register a frame that is not always part of the layout -- a
-- disabled action bar keeps its stored position but must not offer a handle to
-- drag. options.visible is that predicate; without one a mover is available.
IsEntryAvailable = function(entry)
  if type(entry.visible) ~= "function" then return true end
  local ok, visible = pcall(entry.visible)
  if not ok then return true end
  return visible and true or false
end

-- Advanced visibility is a second gate over module availability. Keeping the
-- two separate lets the drawer distinguish "the user hid this anchor" from
-- "this feature/bar currently has no anchor to show".
IsEntryVisible = function(entry)
  -- U.UnlockMover: that anchor alone. A soloOnly anchor shows in no other case.
  if advanced.solo then return entry.id == advanced.solo end
  if entry.soloOnly then return false end
  if not advanced.UserEnabled(entry) then return false end
  return IsEntryAvailable(entry)
end

local function ShowHandle(entry)
  if not IsEntryVisible(entry) then
    HideHandle(entry)
    return
  end

  if not entry.handle then CreateHandle(entry) end
  -- Before RaiseHandle, which reads the frame's strata for the drag input.
  LowerForEdit(entry)
  -- Parent/native frame levels can change while the handle is hidden. Refresh
  -- on every unlock instead of trusting the value captured at construction.
  RaiseHandle(entry)
  outline.PlaceHandle(entry)
  entry.handle:Show()
  if entry.dragInput then entry.dragInput:Show() end
  -- rendering.parent_alpha_not_propagated: children are shown and hidden
  -- explicitly rather than relying on the parent's visibility carrying.
  SetHandleArtShown(entry, true)
  ApplyHandleState(entry)
  entry.handleShown = true

  -- An anchor that is empty right now gets a sample of the content that will
  -- occupy it, so it is not placed blind. Most movers register none and this
  -- is a no-op for them.
  if type(U.SetMoverSampleShown) == "function" then
    pcall(U.SetMoverSampleShown, entry.id, true)
  end
end

-- ---------------------------------------------------------------------------
-- Edit-mode overlay
--
-- The grid is plain textures on one full-screen frame: behavior.json /
-- textures.pfui_bar_path.v1 verifies that path, and it keeps the overlay off
-- backdrop edges, which are not reliably rasterised here.
--
-- Lines are laid out from UIParent's centre outwards so the grid is symmetric
-- and the centre axes land exactly on 0,0 -- the offsets a snapped drop
-- produces are multiples of the selected grid size from that same origin.
-- ---------------------------------------------------------------------------

local function LayoutGridLine(index, vertical, offset, color, thickness)
  local line = grid.uuiLines[index]
  if not line then
    line = grid:CreateTexture(nil, "BACKGROUND")
    line:SetTexture(M.texture.plain)
    grid.uuiLines[index] = line
  end
  line:ClearAllPoints()
  U.SetColor(line, M.Unpack(color))

  if vertical then
    line:SetWidth(thickness)
    line:SetPoint("TOP", UIParent, "TOP", offset, 0)
    line:SetPoint("BOTTOM", UIParent, "BOTTOM", offset, 0)
  else
    line:SetHeight(thickness)
    line:SetPoint("LEFT", UIParent, "LEFT", 0, offset)
    line:SetPoint("RIGHT", UIParent, "RIGHT", 0, offset)
  end

  line:Show()
  return line
end

local function LayoutGrid(previewSize)
  local width, height = U.UILayoutWidth(), U.UILayoutHeight()
  local thickness = U.BorderSize()
  local offset, index = nil, 0
  local size = tonumber(previewSize)
  if size then
    size = math.floor(size / GRID_SIZE_STEP + 0.5) * GRID_SIZE_STEP
    if size < MIN_GRID_SIZE then size = MIN_GRID_SIZE end
    if size > MAX_GRID_SIZE then size = MAX_GRID_SIZE end
  else
    size = GridSize()
  end

  index = index + 1
  LayoutGridLine(index, true, 0, M.color.gridAxis, thickness)
  index = index + 1
  LayoutGridLine(index, false, 0, M.color.gridAxis, thickness)

  offset = size
  while offset < width / 2 do
    index = index + 1
    LayoutGridLine(index, true, offset, M.color.grid, thickness)
    index = index + 1
    LayoutGridLine(index, true, -offset, M.color.grid, thickness)
    offset = offset + size
  end

  offset = size
  while offset < height / 2 do
    index = index + 1
    LayoutGridLine(index, false, offset, M.color.grid, thickness)
    index = index + 1
    LayoutGridLine(index, false, -offset, M.color.grid, thickness)
    offset = offset + size
  end

  local i
  for i = index + 1, table.getn(grid.uuiLines) do
    grid.uuiLines[i]:Hide()
  end
end

local function CreateGrid()
  grid = CreateFrame("Frame", "UnrealUIGrid", UIParent)
  grid:SetAllPoints(UIParent)
  grid.uuiLines = {}
  pcall(grid.SetFrameStrata, grid, "BACKGROUND")
  -- Keep the decoration above any BACKGROUND-strata shade (quick binding
  -- uses one to swallow world clicks) while remaining below normal UI.
  pcall(grid.SetFrameLevel, grid, 1)
  -- The grid is decoration; it must never eat a click meant for a handle.
  pcall(grid.EnableMouse, grid, false)

  LayoutGrid()
  grid:Hide()
end

-- Live centre guides are independent from the optional grid: hiding the grid
-- makes movement continuous, but a precisely centred anchor still receives
-- the requested red visual confirmation. Full-screen lines keep alignment with
-- both the screen centre and another mover readable across the layout.
local function CreateAlignmentGuides()
  alignmentGuides = CreateFrame("Frame", "UnrealUIAlignmentGuides", UIParent)
  alignmentGuides:SetAllPoints(UIParent)
  pcall(alignmentGuides.SetFrameStrata, alignmentGuides, "HIGH")
  pcall(alignmentGuides.EnableMouse, alignmentGuides, false)

  alignmentGuides.vertical = alignmentGuides:CreateTexture(nil, "OVERLAY")
  alignmentGuides.vertical:SetTexture(M.texture.plain)
  U.SetColor(alignmentGuides.vertical, M.Unpack(M.color.moverGuide))

  alignmentGuides.horizontal = alignmentGuides:CreateTexture(nil, "OVERLAY")
  alignmentGuides.horizontal:SetTexture(M.texture.plain)
  U.SetColor(alignmentGuides.horizontal, M.Unpack(M.color.moverGuide))

  alignmentGuides.vertical:Hide()
  alignmentGuides.horizontal:Hide()
  alignmentGuides:Hide()
end

HideAlignmentGuides = function()
  if not alignmentGuides then return end
  alignmentGuides.vertical:Hide()
  alignmentGuides.horizontal:Hide()
  local i
  for i = 1, table.getn(hint.segs) do hint.segs[i]:Hide() end
  alignmentGuides:Hide()
end

-- A guide segment from a to b along one axis, at `at` across, UIParent units
-- from the bottom-left. Four: two gaps per axis.
function hint.Seg(index, vertical, a, b, at)
  local tex = hint.segs[index]
  if not tex then
    tex = alignmentGuides:CreateTexture(nil, "OVERLAY")
    tex:SetTexture(M.texture.plain)
    U.SetColor(tex, M.Unpack(M.color.moverGuide))
    hint.segs[index] = tex
  end
  local thickness = U.BorderSize() * 2
  local length = math.max(math.abs(b - a), 1)
  local centre = (a + b) / 2
  tex:ClearAllPoints()
  if vertical then
    tex:SetWidth(thickness)
    tex:SetHeight(length)
    tex:SetPoint("CENTER", UIParent, "BOTTOMLEFT", at, centre)
  else
    tex:SetWidth(length)
    tex:SetHeight(thickness)
    tex:SetPoint("CENTER", UIParent, "BOTTOMLEFT", centre, at)
  end
  tex:Show()
end

-- Mobile, Magnet off: a full line for an aligned line, two segments for
-- equal gaps (the gap marks run along the gap's own axis).
function hint.Draw(entry, point, relativePoint, x, y)
  local left, right, bottom, top = MoverBounds(entry, {
    point = point, relativePoint = relativePoint, x = x, y = y,
  })
  local bx, by
  if left then bx, by = hint.Find(entry, left, right, bottom, top) end
  if not bx and not by then
    HideAlignmentGuides()
    return
  end
  if not alignmentGuides then CreateAlignmentGuides() end
  alignmentGuides:Show()
  local thickness = U.BorderSize()
  local width, height = U.UILayoutWidth(), U.UILayoutHeight()
  local lines = { { bx, alignmentGuides.vertical, true }, { by, alignmentGuides.horizontal, false } }
  local i
  for i = 1, 2 do
    local found, tex, vertical = lines[i][1], lines[i][2], lines[i][3]
    if found and found.line then
      local half = thickness / 2
      local at = math.max(half, math.min((vertical and width or height) - half, found.line))
      tex:ClearAllPoints()
      if vertical then
        tex:SetWidth(thickness)
        tex:SetHeight(height)
        tex:SetPoint("CENTER", UIParent, "BOTTOMLEFT", at, height / 2)
      else
        tex:SetWidth(width)
        tex:SetHeight(thickness)
        tex:SetPoint("CENTER", UIParent, "BOTTOMLEFT", width / 2, at)
      end
      tex:Show()
    else
      tex:Hide()
    end
    local base = i * 2 - 1
    if found and found.gap then
      local g = found.gap
      -- bx's gaps run left-right (horizontal marks), by's up-down.
      hint.Seg(base, not vertical, g[1], g[2], found.at)
      hint.Seg(base + 1, not vertical, g[3], g[4], found.at)
    else
      if hint.segs[base] then hint.segs[base]:Hide() end
      if hint.segs[base + 1] then hint.segs[base + 1]:Hide() end
    end
  end
end

UpdateAlignmentGuides = function(entry, point, relativePoint, x, y)
  if hint.Free() then return hint.Draw(entry, point, relativePoint, x, y) end
  local left, right, bottom, top = MoverBounds(entry, {
    point = point, relativePoint = relativePoint, x = x, y = y,
  })
  if not left then
    HideAlignmentGuides()
    return
  end

  local guideX, guideY
  local width, height = U.UILayoutWidth(), U.UILayoutHeight()
  local screenCenterX, screenCenterY = width / 2, height / 2
  local i
  -- Any of the anchor's three lines per axis on any line of another anchor,
  -- touching or not, or on a screen edge or the centre line. Same tiers as
  -- the snap: same-line matches first, then cross matches; the screen leads
  -- each tier.
  local pass
  for pass = 1, 2 do
    if not guideX then guideX = AlignedLine(left, right, 0, width, pass == 1) end
    if not guideY then guideY = AlignedLine(bottom, top, 0, height, pass == 1) end
    -- With Magnet off, only the anchor's own alignGroup, as in the snap.
    local magnetOn = MagnetOn()
    for i = 1, ((magnetOn or entry.alignGroup) and table.getn(moverOrder) or 0) do
      if guideX and guideY then break end
      local other = movers[moverOrder[i]]
      if other ~= entry and IsEntryVisible(other) and
         not IsFollower(entry, other) and
         (magnetOn or other.alignGroup == entry.alignGroup) then
        local otherLeft, otherRight, otherBottom, otherTop =
          MoverBounds(other, EntryPosition(other))
        if otherLeft then
          if not guideX then
            guideX = AlignedLine(left, right, otherLeft, otherRight,
                                 pass == 1)
          end
          if not guideY then
            guideY = AlignedLine(bottom, top, otherBottom, otherTop,
                                 pass == 1)
          end
        end
      end
    end
  end

  -- A grid line the anchor was pulled onto, as Forever previews it.
  if MoverConfig().gridShown then
    if not guideX then
      guideX = GridLineDelta(left, right, screenCenterX, true)
    end
    if not guideY then
      guideY = GridLineDelta(bottom, top, screenCenterY, true)
    end
  end

  if not guideX and not guideY then
    HideAlignmentGuides()
    return
  end
  if not alignmentGuides then CreateAlignmentGuides() end
  alignmentGuides:Show()

  local thickness = U.BorderSize()
  -- A line on a screen edge is drawn just inside it rather than half off it.
  local half = thickness / 2
  if guideX then guideX = math.max(half, math.min(width - half, guideX)) end
  if guideY then guideY = math.max(half, math.min(height - half, guideY)) end
  if guideX then
    alignmentGuides.vertical:ClearAllPoints()
    alignmentGuides.vertical:SetWidth(thickness)
    alignmentGuides.vertical:SetHeight(U.UILayoutHeight())
    alignmentGuides.vertical:SetPoint(
      "CENTER", UIParent, "CENTER", guideX - screenCenterX, 0)
    alignmentGuides.vertical:Show()
  else
    alignmentGuides.vertical:Hide()
  end
  if guideY then
    alignmentGuides.horizontal:ClearAllPoints()
    alignmentGuides.horizontal:SetWidth(U.UILayoutWidth())
    alignmentGuides.horizontal:SetHeight(thickness)
    alignmentGuides.horizontal:SetPoint(
      "CENTER", UIParent, "CENTER", 0, guideY - screenCenterY)
    alignmentGuides.horizontal:Show()
  else
    alignmentGuides.horizontal:Hide()
  end
end

-- Edit mode's housing and controls under every theme: the diamond-metal
-- frame, the red close X and the game settings window's control art, the way
-- Retail's edit-mode dialogs wear one dialog border, UIPanelCloseButton and
-- the settings controls (RetailFrameXML 12.1.0.69933,
-- Blizzard_EditMode/Shared/EditModeDialogs.xml). core/moverpanel.lua uses
-- the same exports.
local editChrome = {}

-- Enlarges the mobile client's edit-mode confirm dialog (core/widgets.lua), as
-- far as a `width` x `height` (its own units) still fits the screen. Returns
-- the scale applied, 1 on desktop.
function U.EditModeScale(frame, width, height)
  if not U.mobile or not frame then return 1 end
  local token = M.editModeChrome.mobile
  local scale = token.scale
  if width and width > 0 then
    scale = math.min(scale, (U.UILayoutWidth() - 2 * token.margin) / width)
  end
  if height and height > 0 then
    scale = math.min(scale, (U.UILayoutHeight() - 2 * token.margin) / height)
  end
  if scale < 1 then scale = 1 end
  if not pcall(frame.SetScale, frame, scale) then return 1 end
  return scale
end

function editChrome.Housing(frame, width, height)
  if type(U.ModernWowMetalFrame) ~= "function" then return end
  if U.ModernWowMetalFrame(frame, width, height, true) then
    U.SetBackdropShown(frame, false)
  end
end

function editChrome.CheckboxSize()
  if type(U.GameSettingsCheckboxSize) == "function" then
    return U.GameSettingsCheckboxSize()
  end
  return 14
end

-- Art only: these windows are laid out around the flat controls.
function editChrome.StyleControls(widgets)
  if type(U.StyleGameSettingsWidgets) == "function" then
    U.StyleGameSettingsWidgets(widgets, true)
  end
end

function editChrome.CloseX(frame, name, onClick)
  local token = M.editModeChrome.close
  local button = U.CreateRedCloseButton(frame, {
    name = name, size = token.size, onClick = onClick,
  })
  if not button then return nil end
  button:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -token.right, -token.top)
  return button
end

function editOptions.SetGrid(value)
  MoverConfig().gridShown = value
  if value then U.ShowAlignmentGrid() else U.HideAlignmentGrid() end
end

function editOptions.Magnet() return MagnetOn() end

function editOptions.SetMagnet(value)
  value = value and true or false
  if U.mobile then MoverConfig().mobileMagnet = value else MoverConfig().magnet = value end
end

function editOptions.SetGroupTouching(value)
  MoverConfig().groupTouching = value
end

function editOptions.PreviewGridSize(value)
  if grid then LayoutGrid(value) end
end

function editOptions.SetGridSize(value)
  MoverConfig().gridSize = value
  if grid then LayoutGrid() end
end

function editOptions.ConfirmReset()
  U.ShowConfirm({
    owner = "mover.reset",
    editMode = true,
    centered = true,
    text = U.L("COMMON_ARE_YOU_SURE"),
    detail = U.L("COMMON_CANNOT_BE_UNDONE"),
    acceptText = U.L("MOVER_RESET"),
    onAccept = function()
      U.ResetPositions()
      if U.MobileEditor then U.MobileEditor.Refresh() end
    end,
  })
end

-- The edit panel is the only way out of edit mode that does not need a slash
-- command. It is deliberately not registered as a mover: it belongs to the mode
-- rather than to the layout.
local function CreateEditPanel()
  editPanel = U.CreatePanel(UIParent, {
    name = "UnrealUIEditPanel",
    width = 280,
    height = 237,
  })
  editPanel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  pcall(editPanel.SetFrameStrata, editPanel, "HIGH")
  editChrome.Housing(editPanel, 280, 237)

  local title = U.CreateLabel(editPanel, {
    size = M.fontSize.large,
    color = M.color.accent,
    inherits = "GameFontNormal",
  })
  if title then
    title:SetPoint("TOP", editPanel, "TOP", 0, -12)
    title:SetText(U.L("MOVER_TITLE"))
  end
  editPanel.title = title

  local hint3 = U.CreateLabel(editPanel, {
    size = M.fontSize.small,
    color = M.color.textDim,
    inherits = "GameFontNormalSmall",
    width = 252,
  })
  if hint3 then
    hint3:SetPoint("TOP", editPanel, "TOP", 0, -34)
    hint3:SetText(U.L("MOVER_HINT_ARROWS"))
  end
  editPanel.hint3 = hint3

  local config = MoverConfig()
  editPanel.gridToggle = U.CreateCheckbox(editPanel, {
    name = "UnrealUIEditGridToggle",
    text = U.L("MOVER_GRID"),
    size = editChrome.CheckboxSize(),
    textWidth = 220,
    value = config.gridShown,
    onChange = editOptions.SetGrid,
  })
  editPanel.gridToggle.SetPoint("TOPLEFT", editPanel, "TOPLEFT", 18, -54)

  editPanel.magnetToggle = U.CreateCheckbox(editPanel, {
    name = "UnrealUIEditMagnetToggle",
    text = U.L("MOVER_MAGNET"),
    size = editChrome.CheckboxSize(),
    textWidth = 220,
    value = MagnetOn(),
    onChange = editOptions.SetMagnet,
  })
  editPanel.magnetToggle.SetPoint("TOPLEFT", editPanel, "TOPLEFT", 18, -76)

  editPanel.groupToggle = U.CreateCheckbox(editPanel, {
    name = "UnrealUIEditGroupToggle",
    text = U.L("MOVER_GROUP"),
    size = editChrome.CheckboxSize(),
    textWidth = 220,
    value = config.groupTouching,
    onChange = editOptions.SetGroupTouching,
  })
  editPanel.groupToggle.SetPoint("TOPLEFT", editPanel, "TOPLEFT", 18, -98)

  editPanel.gridSlider = U.CreateSlider(editPanel, {
    name = "UnrealUIEditGridSize",
    text = U.L("MOVER_GRID_SIZE"),
    width = 220,
    min = MIN_GRID_SIZE,
    max = MAX_GRID_SIZE,
    step = GRID_SIZE_STEP,
    value = GridSize(),
    onInput = editOptions.PreviewGridSize,
    onChange = editOptions.SetGridSize,
  })
  editPanel.gridSlider.SetPoint("TOP", editPanel, "TOP", 0, -135)

  editPanel.save = U.CreateButton(editPanel, {
    name = "UnrealUIEditSave",
    text = U.L("MOVER_SAVE_EXIT"),
    width = 140,
    height = 24,
    onClick = function() U.LockUI() end,
  })
  editPanel.save:SetPoint("BOTTOM", editPanel, "BOTTOM", -38, 12)

  editPanel.reset = U.CreateButton(editPanel, {
    name = "UnrealUIEditReset",
    text = U.L("MOVER_RESET"),
    width = 68,
    height = 24,
    onClick = editOptions.ConfirmReset,
  })
  editPanel.reset:SetPoint("BOTTOM", editPanel, "BOTTOM", 68, 12)

  -- The edit window uses the same persistent header-drag behavior as the other
  -- UnrealUI windows. Only its title strip is a drag surface, leaving every
  -- option below fully interactive.
  -- Retail's edit-mode window closes from a red X at its top-right; here it
  -- leaves edit mode, as Save and exit does. Kept above the title-strip drag
  -- handle and its drag input, which would otherwise take its clicks.
  local close = editChrome.CloseX(editPanel, "UnrealUIEditClose",
    function() U.LockUI() end)
  editPanel.close = close
  local closeOffsets
  if close then
    closeOffsets = {}
    closeOffsets[close] = 2
  end

  U.MakeWindowDraggable("mover.edit", editPanel, {
    headerHeight = 30,
    headerInset = 0,
    avoidOverlap = false,
    interactiveFrames = close and { close } or nil,
    interactiveFrameOffsets = closeOffsets,
  })

  editChrome.StyleControls({
    editPanel.gridToggle, editPanel.magnetToggle, editPanel.groupToggle,
    editPanel.gridSlider, editPanel.save, editPanel.reset,
  })

  editPanel:Hide()
end

local function SetControlShown(control, shown)
  local parts = control and control.uuiParts
  if type(parts) ~= "table" then return end
  local i
  for i = 1, table.getn(parts) do
    if shown then parts[i]:Show() else parts[i]:Hide() end
  end
end

-- ---------------------------------------------------------------------------
-- Advanced anchor drawer
--
-- A row controls edit-mode visibility only. Grouped rows (the pet unit frame)
-- hide and restore all of their mover handles together without touching the
-- underlying interface frames. A row is checked only while at least one of its
-- handles is actually shown by the mover system; unavailable and class-reserved
-- action pages are unchecked and disabled.
-- ---------------------------------------------------------------------------
function advanced.SetContentShown(shown)
  if not shown and advanced.ClearHighlights then advanced.ClearHighlights() end
  if advanced.title then
    if shown then advanced.title:Show() else advanced.title:Hide() end
  end
  local i
  for i = 1, table.getn(advanced.rows) do
    SetControlShown(advanced.rows[i], shown)
  end
end

function advanced.SetArrow(open)
  if not advanced.arrow or not advanced.arrow.label then return end
  local label = U.L("MOVER_ADVANCED_ANCHORS")
  advanced.arrow.label:SetText(open and ("<<  " .. label) or
                                        (label .. "  >>"))
end

function advanced.SetWidth(width)
  width = tonumber(width) or advanced.closedWidth
  if width < advanced.closedWidth then width = advanced.closedWidth end
  if width > advanced.width then width = advanced.width end
  advanced.currentWidth = width
  if advanced.panel then
    advanced.panel:SetWidth(width)
    editChrome.Housing(advanced.panel, width, advanced.height)
  end
end

function advanced.SetOpen(open, immediate)
  if not advanced.panel then return end
  open = open and true or false
  advanced.open = open
  advanced.SetArrow(open)
  advanced.SetContentShown(false)

  local target = open and advanced.width or advanced.closedWidth
  if open then advanced.panel:Show() end

  if immediate then
    U.StopEasing("mover.advanced")
    advanced.SetWidth(target)
    if open then
      advanced.SetContentShown(true)
    else
      advanced.panel:Hide()
    end
    return
  end

  U.StartEasing("mover.advanced", {
    from = advanced.currentWidth,
    to = target,
    duration = advanced.duration,
    ease = open and U.EaseOutCubic or U.EaseInOutCubic,
    onUpdate = advanced.SetWidth,
    onComplete = function()
      if advanced.open then
        advanced.SetContentShown(true)
      else
        advanced.panel:Hide()
      end
    end,
  })
end

function advanced.GroupLocked(group)
  if not group.actionBar then return false end
  if type(U.ActionBarIsNative) == "function" and
     U.ActionBarIsNative(group.actionBar) then return true end
  return type(U.ActionBarReservation) == "function" and
         U.ActionBarReservation(group.actionBar) ~= nil
end

-- Existing module toggles remain the single saved source of truth. nil means a
-- group has no module-level setting and therefore uses mover.anchorEnabled.
function advanced.GroupSettingValue(group)
  if not group then return nil end
  if group.actionBar then
    if type(U.ActionBarIsNative) == "function" and
       U.ActionBarIsNative(group.actionBar) then return true end
    if advanced.GroupLocked(group) or
       type(U.GetActionBarSetting) ~= "function" then return nil end
    return U.GetActionBarSetting(group.actionBar, "Enabled")
  end
  if group.nativeAuras then
    if type(U.GetNativeAuraFrameShown) ~= "function" then return nil end
    return U.GetNativeAuraFrameShown()
  end
  local setting = group.setting
  if not setting then return nil end
  -- Read every frame while a row is switched off; one defaults table per
  -- group instead of a new one on each read.
  local defaults = group.settingDefaults
  if not defaults then
    defaults = {}
    defaults[setting.key] = setting.default
    group.settingDefaults = defaults
  end
  local config = U.ModuleConfig(setting.module, defaults)
  return config[setting.key] and true or false
end

function advanced.SetGroupSetting(group, value)
  if group.actionBar then
    if advanced.GroupLocked(group) or
       type(U.SetActionBarSetting) ~= "function" then return false, value end
    local stored = U.SetActionBarSetting(group.actionBar, "Enabled", value)
    return stored ~= nil, stored and true or false
  end
  if group.nativeAuras then
    if type(U.SetNativeAuraFrameShown) ~= "function" then return false, value end
    U.SetNativeAuraFrameShown(value)
    return true, U.GetNativeAuraFrameShown()
  end
  local setting = group.setting
  if not setting then return false, value end
  local defaults = {}
  defaults[setting.key] = setting.default
  U.ModuleConfig(setting.module, defaults)[setting.key] = value and true or false
  local apply = U[setting.apply]
  if type(apply) == "function" then apply() end
  return true, value and true or false
end

-- The group for one drawer key, with the lookup filled on first use.
function advanced.Group(key)
  if type(key) ~= "string" then return nil end
  if advanced.groupLookup[key] then return advanced.groupLookup[key] end
  local i
  for i = 1, table.getn(advanced.groups) do
    advanced.groupLookup[advanced.groups[i].key] = advanced.groups[i]
  end
  return advanced.groupLookup[key]
end

-- One place applies a group's visibility, whoever asked for it: the drawer
-- row, the contextual panel beside the anchor, or the element's settings page.
-- The saved preference, the handles, the content gate and the rows are all
-- written from here, so the views of one element cannot drift into several
-- settings. Returns the value that was actually stored.
function advanced.ApplyGroup(group, value)
  if not group then return nil end

  local handled, stored = advanced.SetGroupSetting(group, value)
  if handled then
    -- Older builds kept a second mover-only gate. Once a real module setting
    -- owns this row, discard that stale value so every view reads and writes
    -- exactly one saved preference.
    MoverConfig().anchorEnabled[group.key] = nil
    value = stored
  else
    MoverConfig().anchorEnabled[group.key] = value and true or false
  end

  local i
  for i = 1, table.getn(group.movers) do
    local entry = movers[group.movers[i]]
    if entry then
      if value or group.keepAnchor then
        -- Handles exist only in edit mode; the content gate is persistent, so
        -- it is released whether or not the drawer is on screen. A settings
        -- page can switch an element back on with edit mode closed.
        if unlocked then ShowHandle(entry) end
        advanced.SetEntryContent(entry, true)
      else
        if activeMover == entry then SetActiveMover(nil) end
        HideHandle(entry)
        advanced.SetEntryContent(entry, false)
      end
    end
  end

  advanced.RefreshRows()

  local notify = advanced.changed[group.key]
  if type(notify) == "function" then pcall(notify, value and true or false) end
  return value and true or false
end

-- ---------------------------------------------------------------------------
-- The drawer rows as a public switch
--
-- A drawer row is the addon's show/hide for a whole HUD element. A module that
-- offers the same switch somewhere else -- a contextual mover panel, its page
-- in the settings window -- reads and writes it through these rather than
-- storing a second preference of its own.
-- ---------------------------------------------------------------------------
function U.MoverGroupEnabled(key)
  local group = advanced.Group(key)
  if not group then return nil end
  local setting = advanced.GroupSettingValue(group)
  if setting ~= nil then return setting and true or false end
  local enabled = MoverConfig().anchorEnabled
  return type(enabled) ~= "table" or enabled[key] ~= false
end

function U.SetMoverGroupEnabled(key, value)
  local group = advanced.Group(key)
  if not group then return nil end
  return advanced.ApplyGroup(group, value and true or false)
end

-- False while the drawer switch for this mover's element is off. A module
-- whose timer shows the frame must ask first: timed updaters run after the
-- per-frame hide above, so a re-show is drawn for a frame and blinks.
function U.MoverContentEnabled(id)
  local entry = movers[id]
  return not entry or advanced.UserEnabled(entry)
end

-- fn(enabled) whenever that element's switch is written from anywhere.
function U.OnMoverGroupChanged(key, fn)
  if type(key) ~= "string" or type(fn) ~= "function" then return false end
  advanced.changed[key] = fn
  return true
end

function advanced.GroupAvailable(group)
  if advanced.GroupSettingValue(group) ~= nil then return true end
  local i
  for i = 1, table.getn(group.movers) do
    local entry = movers[group.movers[i]]
    if entry and IsEntryAvailable(entry) then return true end
  end
  return false
end

function advanced.GroupShown(group)
  local settingValue = advanced.GroupSettingValue(group)
  if settingValue ~= nil then return settingValue and true or false end
  local i
  for i = 1, table.getn(group.movers) do
    local entry = movers[group.movers[i]]
    if entry and entry.handleShown then return true end
  end
  return false
end

function advanced.UserEnabled(entry)
  local groupKey = entry and advanced.moverKeys[entry.id]
  if not groupKey then return true end
  local group = advanced.Group(groupKey)
  -- The module gates its own content and the anchor always stays.
  if group and group.keepAnchor then return true end
  local settingValue = advanced.GroupSettingValue(group)
  if settingValue ~= nil then return settingValue and true or false end
  local enabled = MoverConfig().anchorEnabled
  local actionBar = advanced.moverActionBars[entry.id]
  local reserved = actionBar and type(U.ActionBarReservation) == "function" and
                   U.ActionBarReservation(actionBar) ~= nil
  return reserved or type(enabled) ~= "table" or enabled[groupKey] ~= false
end

function advanced.EnforceHiddenContent()
  local _, entry, i
  -- Runs every frame: reuse one scratch list instead of a new table.
  local release = advanced.releaseScratch
  if not release then
    release = {}
    advanced.releaseScratch = release
  end
  for _, entry in pairs(advanced.hiddenEntries) do
    if advanced.UserEnabled(entry) then
      table.insert(release, entry)
    else
      advanced.SetEntryContent(entry, false)
    end
  end
  local count = table.getn(release)
  if count == 0 then return end
  -- Empty the list before releasing, so a re-entrant call starts clean.
  local pending = {}
  for i = count, 1, -1 do
    pending[i] = release[i]
    table.remove(release, i)
  end
  for i = 1, count do
    advanced.SetEntryContent(pending[i], true)
  end
end

-- The advanced rows control the whole HUD element, not only its edit handle.
-- Most movers own their content frame, so hiding that frame is sufficient.
-- Native-backed movers provide setEditShown to apply the same persistent gate
-- without changing their module's separate feature configuration.
function advanced.SetEntryContent(entry, shown)
  if not entry then return end

  if shown == nil or shown then
    if not entry.editContentHidden then return end
    if type(entry.setEditShown) == "function" then
      pcall(entry.setEditShown, nil)
    else
      -- Rows can only be re-enabled from edit mode. Show the owned frame
      -- directly so modules whose cached edit-state already says "shown" do
      -- not leave content hidden after the persistent gate is removed.
      pcall(entry.frame.Show, entry.frame)
    end
    entry.editContentHidden = false
    if advanced.hiddenEntries[entry.id] then
      advanced.hiddenEntries[entry.id] = nil
      advanced.hiddenCount = math.max(advanced.hiddenCount - 1, 0)
      if advanced.hiddenCount == 0 then
        U.UnregisterUpdate("mover.advanced.hidden")
      end
    end
    return
  end

  local shownOk, nowShown = pcall(entry.frame.IsShown, entry.frame)
  if not entry.editContentHidden then
    advanced.hiddenEntries[entry.id] = entry
    advanced.hiddenCount = advanced.hiddenCount + 1
    if advanced.hiddenCount == 1 then
      U.RegisterUpdate("mover.advanced.hidden", 0, advanced.EnforceHiddenContent)
    end
  end
  entry.editContentHidden = true
  if type(entry.setEditShown) == "function" then
    pcall(entry.setEditShown, false)
  elseif not shownOk or (nowShown and nowShown ~= 0) then
    pcall(entry.frame.Hide, entry.frame)
  end
end

function advanced.RefreshRow(row)
  local group = row and row.uuiAdvancedGroup
  if not group then return end
  local locked = advanced.GroupLocked(group)
  local available = advanced.GroupAvailable(group)
  local checked = advanced.GroupShown(group)
  if row.value ~= checked then row.SetValue(checked) end
  local enabled = available and not locked
  if row.enabled ~= enabled then row.SetEnabled(enabled) end
end

function advanced.RefreshRows()
  local i
  for i = 1, table.getn(advanced.rows) do
    advanced.RefreshRow(advanced.rows[i])
  end
end

function advanced.SetGroupHighlighted(group, shown)
  local i
  for i = 1, table.getn(group.movers) do
    local entry = movers[group.movers[i]]
    if entry then
      entry.listHovered = shown and entry.handleShown and true or false
      ApplyHandleState(entry)
    end
  end
end

function advanced.ClearHighlights()
  local i
  for i = 1, table.getn(moverOrder) do
    local entry = movers[moverOrder[i]]
    if entry and entry.listHovered then
      entry.listHovered = false
      ApplyHandleState(entry)
    end
  end
end

-- While edit mode is open, feature settings can still change underneath the
-- drawer. Keep both sides of the contract aligned: a newly available mover is
-- shown when its checkbox permits it, a mover that becomes unavailable is
-- hidden, and the checkbox follows that same result.
function advanced.Sync()
  if not unlocked then return end
  local i
  for i = 1, table.getn(moverOrder) do
    local entry = movers[moverOrder[i]]
    local shown = IsEntryVisible(entry)
    if shown and not entry.handleShown then
      ShowHandle(entry)
    elseif not shown and entry.handleShown then
      HideHandle(entry)
      -- An anchor that has left the layout cannot stay selected: its
      -- contextual settings panel would be left beside an element that is no
      -- longer there. Unticking Enable in that very panel is the usual way to
      -- get here, so this is what closes it. The bar is re-enabled from its
      -- page in the settings window.
      if activeMover == entry then SetActiveMover(nil) end
    end
    advanced.SetEntryContent(entry, advanced.UserEnabled(entry))
  end
  advanced.RefreshRows()
end

function advanced.AddRow(group)
  if not advanced.panel or not group then return end

  local index = table.getn(advanced.rows) + 1
  local column = math.floor((index - 1) / advanced.rowsPerColumn)
  local line = (index - 1) - column * advanced.rowsPerColumn
  local row
  row = U.CreateCheckbox(advanced.panel, {
    name = "UnrealUIAdvancedAnchorToggle" .. index,
    text = U.L(group.labelKey, group.labelArg),
    size = editChrome.CheckboxSize(),
    textWidth = 132,
    rowHover = true,
    rowWidth = advanced.columnWidth - 10,
    rowHeight = editChrome.CheckboxSize(),
    value = true,
    onEnter = function() advanced.SetGroupHighlighted(group, true) end,
    onLeave = function() advanced.SetGroupHighlighted(group, false) end,
    onChange = function(value)
      advanced.ApplyGroup(group, value)
    end,
  })
  row.uuiAdvancedGroup = group
  editChrome.StyleControls({ row })
  row.SetPoint("TOPLEFT", advanced.panel, "TOPLEFT",
               28 + column * advanced.columnWidth,
               -40 - line * advanced.rowSpacing)
  table.insert(advanced.rows, row)
  advanced.RefreshRow(row)
  SetControlShown(row, advanced.open)
end

function advanced.Build()
  if advanced.panel then return end

  advanced.panel = U.CreatePanel(UIParent, {
    name = "UnrealUIAdvancedMoverPanel",
    width = advanced.closedWidth,
    height = advanced.height,
  })
  advanced.panel:SetPoint("TOPLEFT", editPanel, "TOPRIGHT",
                          M.editModeChrome.drawerGap, 0)
  pcall(advanced.panel.SetFrameStrata, advanced.panel, "HIGH")

  advanced.title = U.CreateLabel(advanced.panel, {
    size = M.fontSize.normal,
    color = M.color.accent,
    inherits = "GameFontNormal",
    width = advanced.width - 40,
    justify = "LEFT",
  })
  if advanced.title then
    advanced.title:SetPoint("TOPLEFT", advanced.panel, "TOPLEFT", 28, -14)
    advanced.title:SetText(U.L("MOVER_ADVANCED_ANCHORS"))
  end

  -- A full-width, labelled row inside the edit window cannot be lost behind
  -- the drawer or missed as an unlabelled edge glyph. The double chevron keeps
  -- its open/close direction explicit while reusing the localized drawer title.
  advanced.arrow = U.CreateButton(editPanel, {
    name = "UnrealUIAdvancedMoverArrow",
    text = U.L("MOVER_ADVANCED_ANCHORS") .. "  >>",
    width = 244,
    height = 24,
    background = M.color.accentFill,
    border = M.color.accent,
    hoverBorder = M.color.accent,
    textColor = M.color.accent,
    onClick = function() advanced.SetOpen(not advanced.open, false) end,
  })
  advanced.arrow:SetPoint("TOP", editPanel, "TOP", 0, -168)
  pcall(advanced.arrow.SetFrameStrata, advanced.arrow, "HIGH")
  editChrome.StyleControls({ advanced.arrow })
  local levelOk, level = pcall(editPanel.GetFrameLevel, editPanel)
  if levelOk and tonumber(level) then
    pcall(advanced.panel.SetFrameLevel, advanced.panel, level + 1)
    pcall(advanced.arrow.SetFrameLevel, advanced.arrow, level + 2)
  end

  local i
  for i = 1, table.getn(advanced.groups) do
    advanced.AddRow(advanced.groups[i])
  end

  advanced.SetContentShown(false)
  advanced.panel:Hide()
  advanced.arrow:Hide()
end

function advanced.Show()
  advanced.Build()
  advanced.RefreshRows()
  -- Several HUD modules refresh every rendered frame while editing. Run after
  -- them on the shared driver so an unchecked entry cannot be re-shown between
  -- slower polling intervals.
  U.RegisterUpdate("mover.advanced.sync", 0, advanced.Sync)
  advanced.arrow:Show()
  advanced.SetOpen(advanced.open, true)
end

function advanced.Hide()
  U.UnregisterUpdate("mover.advanced.sync")
  U.StopEasing("mover.advanced")
  advanced.SetContentShown(false)
  if advanced.panel then advanced.panel:Hide() end
  if advanced.arrow then advanced.arrow:Hide() end
end

editOptions.GroupShown = advanced.GroupShown
editOptions.ApplyGroup = advanced.ApplyGroup
editOptions.Highlight = advanced.SetGroupHighlighted
editOptions.ClearHighlights = advanced.ClearHighlights

function editOptions.GroupEnabled(group)
  return advanced.GroupAvailable(group) and not advanced.GroupLocked(group)
end

-- The drawer's groups that have an anchor on this client.
function editOptions.Groups()
  local list, i, n = {}, nil, nil
  for i = 1, table.getn(advanced.groups) do
    local group = advanced.groups[i]
    for n = 1, table.getn(group.movers) do
      if movers[group.movers[n]] then
        table.insert(list, { group = group,
          label = U.L(group.labelKey, group.labelArg) })
        break
      end
    end
  end
  return list
end

-- Keyboard input is deliberately scoped to edit mode. Runtime evidence shows
-- a shown keyboard-enabled Frame captures every key and cannot propagate the
-- rest of the input layer, but that is safe while this modal edit mode is open.
-- It must be a plain Frame and use OnKeyDown; Buttons and OnKeyUp do not work.
local function ResolveKey(a, b)
  if type(a) == "string" then return a end
  if type(b) == "string" then return b end
  local legacy = U.G("arg1")
  if type(legacy) == "string" then return legacy end
  return nil
end

local function NudgeActiveMover(x, y)
  local entry = activeMover
  if not entry or entry.dragging or not IsEntryVisible(entry) then return false end

  -- Keyboard nudges deliberately bypass both grid and magnet snapping so each
  -- arrow press moves exactly one pixel. They still preserve drag grouping:
  -- nothing is towed by a live anchor, and touching anchors travel together.
  PinToUIParent(entry)
  PinPassengers(entry)

  local position = U.GetPosition(entry.id) or entry.default
  if position then
    position = EntryPosition(entry)
  else
    position = ReadPlacement(entry.frame)
    if not position or position.relative ~= UIParent then
      U.Print(U.L("MOVER_DRAG_FIRST", entry.label))
      return false
    end
  end

  entry.followers = MoverConfig().groupTouching and CollectFollowers(entry) or {}
  entry.followerSet = {}
  local followerIndex
  for followerIndex = 1, table.getn(entry.followers) do
    entry.followerSet[entry.followers[followerIndex].entry.id] = true
  end

  local ratio = EntryScale(entry)
  local nextX = (tonumber(position.x) or 0) + x / ratio
  local nextY = (tonumber(position.y) or 0) + y / ratio
  local target = U.ClampPositionToScreen(entry.frame, {
    point = position.point, relativePoint = position.relativePoint,
    x = nextX, y = nextY,
  })

  local saved = U.SavePosition(entry.id, position.point, position.relativePoint,
                               target.x, target.y)
  if saved then
    U.ApplyFramePoint(entry.frame, U.GetPosition(entry.id))
    FinishFollowers(entry, position)
  end
  ClearFollowers(entry)
  return saved
end

local function CreateEditKeys()
  editKeys = CreateFrame("Frame", "UnrealUIMoverKeys", UIParent)
  pcall(editKeys.SetAllPoints, editKeys, UIParent)
  pcall(editKeys.SetFrameStrata, editKeys, "FULLSCREEN_DIALOG")
  pcall(editKeys.EnableKeyboard, editKeys, true)
  pcall(editKeys.EnableMouse, editKeys, false)

  editKeys:SetScript("OnKeyDown", function(a, b)
    local key = ResolveKey(a, b)
    if key == "LEFT" then
      NudgeActiveMover(-1, 0)
    elseif key == "RIGHT" then
      NudgeActiveMover(1, 0)
    elseif key == "UP" then
      NudgeActiveMover(0, 1)
    elseif key == "DOWN" then
      NudgeActiveMover(0, -1)
    elseif key == "ESCAPE" then
      U.LockUI()
    end
  end)
  editKeys:Hide()
end

-- rendering.parent_alpha_not_propagated: children are shown and hidden
-- explicitly rather than relying on the parent's visibility carrying.
local function ShowEditOverlay()
  if not editKeys then CreateEditKeys() end

  local config = MoverConfig()
  if U.MobileEditor and U.MobileEditor.Open() then
    if config.gridShown then U.ShowAlignmentGrid() else U.HideAlignmentGrid() end
    editKeys:Show()
    -- The drawer's per-frame sync runs without the drawer.
    U.RegisterUpdate("mover.advanced.sync", 0, advanced.Sync)
    return
  end

  if not editPanel then CreateEditPanel() end
  editPanel.gridToggle.SetValue(config.gridShown)
  editPanel.magnetToggle.SetValue(MagnetOn())
  editPanel.gridSlider.SetValue(GridSize())
  if config.gridShown then U.ShowAlignmentGrid() else U.HideAlignmentGrid() end
  editPanel:Show()
  editKeys:Show()
  if editPanel.title then editPanel.title:Show() end
  if editPanel.hint3 then editPanel.hint3:Show() end
  SetControlShown(editPanel.gridToggle, true)
  SetControlShown(editPanel.magnetToggle, true)
  SetControlShown(editPanel.groupToggle, true)
  SetControlShown(editPanel.gridSlider, true)
  if editPanel.save then editPanel.save:Show() end
  if editPanel.reset then editPanel.reset:Show() end
  advanced.Show()
end

local function HideEditOverlay()
  U.HideAlignmentGrid()
  HideAlignmentGuides()
  U.HideConfirm("mover.reset")
  if type(U.HideMoverPanel) == "function" then
    U.HideMoverPanel()
  end
  if editKeys then editKeys:Hide() end
  if U.MobileEditor then
    U.MobileEditor.Close()
    U.UnregisterUpdate("mover.advanced.sync")
    advanced.ClearHighlights()
  end
  if not editPanel then return end

  if editPanel.title then editPanel.title:Hide() end
  if editPanel.hint3 then editPanel.hint3:Hide() end
  SetControlShown(editPanel.gridToggle, false)
  SetControlShown(editPanel.magnetToggle, false)
  SetControlShown(editPanel.groupToggle, false)
  SetControlShown(editPanel.gridSlider, false)
  if editPanel.save then editPanel.save:Hide() end
  if editPanel.reset then editPanel.reset:Hide() end
  advanced.Hide()
  editPanel:Hide()
end

function U.GridSize()
  return GridSize()
end

-- The alignment grid is shared by edit mode and other full-screen placement
-- modes. Callers own their mode lifetime and must hide it when they close.
function U.ShowAlignmentGrid()
  if not grid then CreateGrid() else LayoutGrid() end
  grid:Show()
  return grid
end

function U.HideAlignmentGrid()
  if grid then grid:Hide() end
end

-- ---------------------------------------------------------------------------
-- Edit-mode diagnostic snapshot
--
-- Anchors that appear on the first unlock and not on the second cannot be
-- diagnosed from chat: CreateEditKeys' keyboard capture means no slash command
-- is reachable while edit mode is open, and the per-mover readout is far past
-- what is worth screenshotting. Every unlock and lock therefore appends one
-- machine-readable snapshot to UnrealUIDiagDB.moverLog, read straight out of
-- SavedVariables after a /reload.
--
-- Write-only, capped by U.AppendDiagnostic, and every client call is pcall'd:
-- the diagnostic must never become the thing that breaks edit mode.
-- ---------------------------------------------------------------------------
local function Probe(object, method)
  if not object then return "-" end
  local fn = object[method]
  if type(fn) ~= "function" then return "?" end
  local ok, value = pcall(fn, object)
  if not ok then return "err" end
  if value == nil then return "nil" end
  return value
end

local function Stamp()
  if type(date) ~= "function" then return "?" end
  local ok, formatted = pcall(date, "%Y-%m-%d %H:%M:%S")
  if ok and type(formatted) == "string" then return formatted end
  return "?"
end

-- failures is the list built by the Show/HideHandle walks below: a mover whose
-- handle call threw is exactly what a blank edit mode looks like, and it is
-- invisible in any readback taken afterwards.
local function SnapshotMovers(phase, failures, overlayError)
  if type(U.AppendDiagnostic) ~= "function" then return end

  local entries, i = {}, nil
  for i = 1, table.getn(moverOrder) do
    local entry = movers[moverOrder[i]]
    local handle = entry and entry.handle
    table.insert(entries, {
      id = entry and entry.id or "?",
      order = i,
      entryVisible = entry and IsEntryVisible(entry) and true or false,
      frameShown = Probe(entry and entry.frame, "IsShown"),
      frameVisible = Probe(entry and entry.frame, "IsVisible"),
      frameLevel = Probe(entry and entry.frame, "GetFrameLevel"),
      frameAlpha = Probe(entry and entry.frame, "GetAlpha"),
      hasHandle = handle and true or false,
      handleShown = Probe(handle, "IsShown"),
      handleVisible = Probe(handle, "IsVisible"),
      handleLevel = Probe(handle, "GetFrameLevel"),
      handleWidth = Probe(handle, "GetWidth"),
      handleHeight = Probe(handle, "GetHeight"),
    })
  end

  U.AppendDiagnostic("moverLog", {
    phase = phase,
    at = Stamp(),
    unlocked = unlocked and true or false,
    moverCount = table.getn(moverOrder),
    overlayError = overlayError,
    failures = failures,
    gridShown = Probe(grid, "IsShown"),
    panelShown = Probe(editPanel, "IsShown"),
    keysShown = Probe(editKeys, "IsShown"),
    entries = entries,
  })
end

-- One mover whose handle call throws must not cost every anchor after it in
-- moverOrder, which an unguarded walk did. Each call is isolated and the
-- failure recorded for the snapshot instead.
local function WalkHandles(action)
  local i, failures = nil, nil
  for i = 1, table.getn(moverOrder) do
    local entry = movers[moverOrder[i]]
    local ok, err = pcall(action, entry)
    if not ok then
      failures = failures or {}
      table.insert(failures, {
        id = entry and entry.id or "?",
        order = i,
        err = tostring(err),
      })
      U.Error("mover " .. (entry and entry.id or "?") .. ": " .. tostring(err))
    end
  end
  return failures
end

-- ---------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------

-- A window that is dragged directly and never registers a mover still needs
-- the same bottom-edge conversion the anchorEdge option gives a mover: a drag
-- the client collapses onto a TOP point would otherwise make a content-sized
-- window grow downwards, pushing its lower rows off the screen. Takes the same
-- id, frame and default a mover entry carries so both paths run one
-- implementation instead of a module-local copy. modules/bags.lua is the
-- current caller.
function U.PinFrameToBottomEdge(id, frame, default)
  if type(id) ~= "string" or not frame then
    U.Error("PinFrameToBottomEdge requires an id and a frame")
    return false
  end

  NormaliseAnchorEdge({
    id = id,
    frame = frame,
    anchorEdge = "BOTTOM",
    default = default,
  })
  return true
end

-- id       stable string key, also the SavedVariables key
-- frame    the frame the user drags
-- options  { label = "Player", default = { point, relativePoint, x, y },
--            visible = function() return true end,
--            setEditShown = function(falseOrNil) end,
--            inputStrata = "HIGH",
--            scalable = true,   -- edit mode offers a Scale (%) slider
--            held = function() return false end,  -- true while the owner has
--                               -- parked the frame somewhere else
--            onScale = function(factor) end,  -- extra frames to follow it
--            sizeBase = 92,      -- the mobile editor offers Size, not Scale
--            resettable = true,  -- the mobile editor offers Reset position
--            resetScale = true,  -- which puts the scale back to 100% first
--            alignGroup = "mobilehud",  -- aligns with the group's other
--                               -- anchors from further (mobile: Magnet on)
--            outline = function() return left, right, bottom, top end }
--                               -- drawn element beyond the frame, frame units
function U.RegisterMover(id, frame, options)
  if type(id) ~= "string" or not frame then
    U.Error("RegisterMover requires an id and a frame")
    return nil
  end
  if movers[id] then
    U.Error("mover already registered: " .. id)
    return movers[id]
  end

  options = options or {}

  local entry = {
    id = id,
    frame = frame,
    label = options.label or id,
    default = options.default,
    visible = options.visible,
    setEditShown = options.setEditShown,
    held = options.held,
    outline = options.outline,
    resettable = options.resettable,
    resetScale = options.resetScale,
    alignGroup = options.alignGroup,
    -- Optional edit-mode-only input override for a native target whose own
    -- children otherwise sit above the transparent drag/click Button.
    inputStrata = options.inputStrata,
    -- Mobile: dragged from its rect, for an anchor a swipe gets no hover on.
    touchRect = options.touchRect,
    -- "BOTTOM" for a window that changes height with its content: it is then
    -- always held by its bottom edge and grows upwards. See NormaliseAnchorEdge.
    anchorEdge = options.anchorEdge,
    -- Offered by U.UnlockMover only, never in the whole edit mode.
    soloOnly = options.soloOnly,
    dragging = false,
    -- Measured drag activity; reported by U.MoverReport.
    enters = 0,
    dragStarts = 0,
    dragStops = 0,
  }

  -- Mobile unit frames rest on their mobile placement (mobile/unitframes.lua),
  -- not on the desktop default, so edit mode starts a drag from where they
  -- really are (EntryPosition reads the frame when there is no default).
  if U.mobile and type(U.MobileUnitFramePlacementId) == "function" and
     U.MobileUnitFramePlacementId(frame) then
    entry.default = nil
  end

  movers[id] = entry
  table.insert(moverOrder, id)

  pcall(frame.SetMovable, frame, true)

  -- Scale before position: the stored offsets are in the scaled frame's units.
  if options.scalable then
    entry.scalable = true
    entry.onScale = options.onScale
    entry.sizeBase = options.sizeBase
    -- A size the owner keeps itself ({ get, set }, percent) and its range.
    entry.scaleStore = options.scaleStore
    entry.scaleMin, entry.scaleMax = options.scaleMin, options.scaleMax
    entry.baseScale = scaling.FrameScale(frame) or 1
    scaling.byFrame[frame] = entry
    -- Also at 100%: a child of a scaled anchor divides that scale out.
    if scaling.Percent(entry) ~= 100 or U.MoverAncestorScale(frame) ~= 1 then
      scaling.Apply(entry)
    end
  end

  -- Position is applied immediately, not deferred to a tick.
  ApplyStoredPosition(entry)

  advanced.SetEntryContent(entry, advanced.UserEnabled(entry))
  if unlocked then
    ShowHandle(entry)
  end
  if advanced.panel then advanced.RefreshRows() end
  return entry
end

-- For an owner whose outline changed while edit mode is open.
function U.RefreshMoverOutline(id)
  if unlocked then outline.PlaceHandle(movers[id]) end
end

function U.IsUnlocked()
  return unlocked
end

-- Selects a mover from code, panel open, as a plain click on it does: for an
-- owner that left edit mode for a moment (mobile Spellbook, Choose spell).
function U.SelectMover(id)
  local entry = type(id) == "string" and movers[id] or nil
  if not unlocked or not entry or not IsEntryVisible(entry) then return false end
  if not entry.handleShown then ShowHandle(entry) end
  SetActiveMover(entry, true)
  return true
end

function U.UnlockUI()
  unlocked = true
  if U.db then U.db.locked = false end

  SetActiveMover(nil)

  -- Isolated for the same reason the handle walk is: the overlay failing must
  -- not stop every anchor from being shown, and the error has to survive into
  -- the snapshot rather than vanishing under error suppression.
  local overlayOk, overlayError = pcall(ShowEditOverlay)
  if not overlayOk then
    U.Error("mover overlay: " .. tostring(overlayError))
  else
    overlayError = nil
  end

  local failures = WalkHandles(ShowHandle)
  if advanced.panel or U.MobileEditor then advanced.Sync() end
  touchDrag.Watch(true)
  SnapshotMovers("unlock", failures, overlayError and tostring(overlayError))
  -- Handles only exist from the first unlock, so the arm-time snapshot has no
  -- layering to show; this one does.
  if trace.on then
    trace.atUnlock = trace.Snapshot()
    trace.lockedAt = nil
    trace.Publish("unlocked")
  end

  U.Print(U.L("MOVER_ENTERED"))
end

-- Edit mode for one anchor: the others stay locked and unmarked. closed() runs
-- once it is locked again. false when edit mode is already open.
function U.UnlockMover(id, closed)
  if unlocked or type(id) ~= "string" or not movers[id] then return false end
  advanced.solo, advanced.soloClosed = id, closed
  U.UnlockUI()
  U.SelectMover(id)
  return true
end

function U.SoloMover() return advanced.solo end

-- Diagnostic driver, every frame while the tracer is armed.
--
--   * focus: GetMouseFocus (documented, pcall-guarded) whenever it changes,
--     named and mapped to the mover part it is, so a handle that cannot be
--     clicked shows what takes the cursor instead.
--   * drift: every mover's live rect every 0.25 s; a change is logged with
--     whether a drag was in progress, so an anchor moved by its own module
--     (after a drop, after lock, on a target change) is caught.
--   * after lock: keeps watching for LOCK_WATCH seconds, then saves.
function trace.Watch()
  if not trace.on then
    U.UnregisterUpdate("mover.diag")
    return
  end
  local now = GetTime()
  local i

  local focusFn = U.G("GetMouseFocus")
  if type(focusFn) == "function" then
    local ok, focus = pcall(focusFn)
    local name = ok and trace.Name(focus) or "error"
    if name ~= trace.lastFocus then
      trace.lastFocus = name
      local part = nil
      if ok and focus then
        for i = 1, table.getn(moverOrder) do
          local entry = movers[moverOrder[i]]
          if entry then
            if focus == entry.handle then part = entry.id .. ":handle"
            elseif focus == entry.dragInput then part = entry.id .. ":input"
            elseif focus == entry.frame then part = entry.id .. ":frame" end
          end
          if part then break end
        end
      end
      local cursorOk, cx, cy = pcall(U.G("GetCursorPosition"))
      local scale = Edge(UIParent, "GetEffectiveScale") or 1
      if scale <= 0 then scale = 1 end
      trace.Log(trace.focus, {
        focus = name, part = part,
        widget = ok and part == nil and focus and trace.Widget(focus) or nil,
        cursorX = cursorOk and Rounded((tonumber(cx) or 0) / scale) or nil,
        cursorY = cursorOk and Rounded((tonumber(cy) or 0) / scale) or nil,
      })
    end
  end

  if now >= trace.nextDrift then
    trace.nextDrift = now + 0.25
    local dragging = nil
    for i = 1, table.getn(moverOrder) do
      local entry = movers[moverOrder[i]]
      if entry and entry.dragging then dragging = entry.id end
    end
    for i = 1, table.getn(moverOrder) do
      local entry = movers[moverOrder[i]]
      if entry then
        local left, right, bottom, top = LiveRect(entry)
        local key = left and (Rounded(left) .. "," .. Rounded(bottom) .. "," ..
                              Rounded(right) .. "," .. Rounded(top)) or "none"
        local last = trace.rects[entry.id]
        if last and last ~= key then
          local stored = U.GetPosition(entry.id)
          trace.Log(trace.drift, {
            id = entry.id, from = last, to = key, dragging = dragging,
            storedX = stored and Rounded(stored.x),
            storedY = stored and Rounded(stored.y),
            storedPoint = stored and stored.point,
            points = Edge(entry.frame, "GetNumPoints"),
            parent = trace.Widget(entry.frame).parent,
          })
        end
        trace.rects[entry.id] = key
      end
    end
  end

  if trace.lockedAt and now - trace.lockedAt >= trace.LOCK_WATCH then
    local _, count, dropped = trace.Stop("lock+" .. trace.LOCK_WATCH .. "s")
    U.Print("mover snap trace: " .. tostring(count) .. " samples" ..
            (dropped > 0 and (", " .. tostring(dropped) .. " dropped") or "") ..
            " saved to UnrealUIDiagDB.moveSnap - |cffffff00/reload|r then " ..
            "open " .. U.SavedVariablesHint() .. " to read it")
  end
end

function U.LockUI()
  touchDrag.Watch(false)
  -- The tracer is armed before edit mode because no command can be typed while
  -- the overlay is up. Closing the overlay starts a short watch instead of
  -- ending the run, so an anchor its module moves after the drop is recorded.
  if trace.on and not trace.lockedAt then
    trace.afterLock = trace.Snapshot()
    trace.lockedAt = GetTime()
    trace.Publish("locked, watching")
    U.Print("mover snap trace: watching " .. trace.LOCK_WATCH ..
            " s more (change target now), then it saves itself")
  end

  -- Before `unlocked` goes false, so the selection is cleared through the same
  -- path a click outside uses and the click catcher comes down with it. A
  -- catcher left shown after edit mode closes would hold the whole screen.
  SetActiveMover(nil)

  unlocked = false
  if U.db then U.db.locked = true end

  HideEditOverlay()

  local failures = WalkHandles(HideHandle)
  SnapshotMovers("lock", failures)

  U.Print(U.L("MOVER_SAVED"))

  local closed = advanced.soloClosed
  advanced.solo, advanced.soloClosed = nil, nil
  if type(closed) == "function" then pcall(closed) end
end

function U.ToggleUI()
  if unlocked then U.LockUI() else U.UnlockUI() end
end

-- Called after /uui reset has cleared the position store, so a callback can
-- re-anchor its frame from scratch. Return true when a frame was restored, so
-- it is counted in the same total the movers are.
function U.OnPositionReset(callback)
  if type(callback) ~= "function" then
    U.Error("OnPositionReset requires a function")
    return false
  end
  table.insert(resetHooks, callback)
  return true
end

-- Drops every saved position and puts each registered frame back on its
-- module-supplied default.
function U.ResetPositions()
  U.ClearAllPositions()
  -- The defaults were authored at the owner's own size, so scales reset too.
  MoverConfig().scales = {}
  scaling.preview = nil

  local i, restored = nil, 0
  for i = 1, table.getn(moverOrder) do
    local entry = movers[moverOrder[i]]
    if entry.scaleStore then entry.scaleStore.set(100) end
    if entry.scalable then scaling.Apply(entry) end
    if ApplyStoredPosition(entry) then restored = restored + 1 end
  end

  for i = 1, table.getn(resetHooks) do
    local ok, handled = pcall(resetHooks[i])
    if ok and handled then restored = restored + 1 end
  end

  U.Print(U.LN("MOVER_RESET", restored))
  return restored
end

function U.MoverResettable(id)
  local entry = type(id) == "string" and movers[id] or nil
  return entry and entry.resettable and true or false
end

-- One mover back on its default place; its player scale is kept, unless it
-- registered resetScale: then the scale goes back to 100% first.
function U.ResetMoverPosition(id)
  local entry = type(id) == "string" and movers[id] or nil
  if not entry or not entry.default then return false end
  if entry.resetScale and entry.scalable then U.SetMoverScale(id, 100) end
  U.ClearPosition(id)
  if not ApplyStoredPosition(entry) then return false end
  -- The default was authored at the owner's own size: converted to the
  -- player's scale, and stored, so it lands on the same spot after a reload.
  if entry.scalable then
    scaling.Place(entry, { position = entry.default,
      scale = (entry.baseScale or 1) / U.MoverAncestorScale(entry.frame) }, true)
  end
  return true
end

-- Re-applies the stored (or default) point of the mover that owns `frame`.
-- For a module that changes a registered frame's own scale after
-- RegisterMover already placed it: the moveSnap trace of 2026-09-11 recorded
-- the 0.75 modern-wow cast bar stored at x=831, y=-344 but drawn at left 623.33,
-- top 318 -- the offsets are resolved with the frame's scale at SetPoint time,
-- so a point applied at scale 1 and then rescaled lands somewhere else after
-- every reload.
function U.ReapplyMoverPosition(frame)
  if not frame then return false end
  local i
  for i = 1, table.getn(moverOrder) do
    local entry = movers[moverOrder[i]]
    if entry and entry.frame == frame then
      return ApplyStoredPosition(entry)
    end
  end
  return false
end

-- Re-places every mover when the UI scale or resolution changes. Offsets are
-- in UIParent layout units, whose span shrinks as the scale grows (compat.lua
-- "Screen metrics"), so a frame placed near an edge at 80% sits past it at
-- 100%. HUD movers are not swept by core/screenguard.lua.
--
-- Also re-places a mover whose own size or scale changed. Most owners register
-- a provisional box and size it later (bars, party and raid blocks, status
-- text, tracked bars), so the clamp made on apply judged the wrong rectangle.
-- Every mover is checked once after login, then only when its size changes,
-- and it is written to only when the clamp has something to correct (or to
-- release). Suspended in edit mode, where the drop and the nudge clamp.
--
-- No scale-change event has client evidence (query_compat: UI_SCALE_CHANGED
-- has no match; CVAR_UPDATE fires only for a SetCVar given a third argument),
-- so the check runs when the windows that change the scale close: the game
-- settings window (modules/gamesettings.lua calls U.RefreshMoverLayout) and the
-- client's own option panels, hooked by exact name. Deferred one tick so the
-- new scale has applied. A reload at a new scale is already covered:
-- ApplyStoredPosition clamps on apply. It clamps without re-saving, so going
-- back to the old scale restores the original placement.
local scaleWatch = {
  EPSILON = 0.5,
  SCALE_EPSILON = 0.001,
  INTERVAL = 0.5,
  -- Layout units between two anchors that still count as one block: above the
  -- action-bar stack's 4 and the status lines' 6.
  BLOCK_GAP = 8,
  -- Share of an axis above which a block is no longer kept rigid on it.
  BLOCK_SPAN = 0.6,
  PANELS = { "OptionsFrame", "UIOptionsFrame" },
}

function scaleWatch.Held(entry)
  if type(entry.held) ~= "function" then return false end
  local ok, held = pcall(entry.held)
  return ok and held and true or false
end

-- Whether the frame's size or scale differs from the last sweep's.
function scaleWatch.Resized(entry)
  local width = Edge(entry.frame, "GetWidth") or 0
  local height = Edge(entry.frame, "GetHeight") or 0
  local scale = Edge(entry.frame, "GetEffectiveScale") or 1
  if entry.sweptWidth and
     math.abs(width - entry.sweptWidth) < scaleWatch.EPSILON and
     math.abs(height - entry.sweptHeight) < scaleWatch.EPSILON and
     math.abs(scale - entry.sweptScale) < scaleWatch.SCALE_EPSILON then
    return false
  end
  entry.sweptWidth, entry.sweptHeight, entry.sweptScale = width, height, scale
  return true
end

-- Pins newly stored positions to the part of the screen they sit in
-- (core/screenguard.lua, "Screen references"). Anchors close together share one
-- reference, so a block of them keeps its shape on another screen; a block
-- spanning most of an axis is split there, or its far ends would leave the
-- screen. Runs while locked only: the edit-mode arithmetic works on the point
-- names a gesture started with.
function scaleWatch.NeedsPin(entry)
  local stored = U.GetPosition(entry.id)
  return stored and not stored.pinned and entry.pinFailed ~= stored and
         not entry.dragging and not scaleWatch.Held(entry) and true or false
end

function scaleWatch.Near(a, b)
  local gap = scaleWatch.BLOCK_GAP
  return a.left <= b.right + gap and a.right >= b.left - gap and
         a.bottom <= b.top + gap and a.top >= b.bottom - gap
end

function scaleWatch.Pin()
  local pending, i = false, nil
  for i = 1, table.getn(moverOrder) do
    if scaleWatch.NeedsPin(movers[moverOrder[i]]) then pending = true end
  end
  if not pending then return end

  local rects = {}
  for i = 1, table.getn(moverOrder) do
    local entry = movers[moverOrder[i]]
    local fresh = scaleWatch.NeedsPin(entry)
    local stored = U.GetPosition(entry.id)
    if stored and (fresh or IsEntryVisible(entry)) and
       not scaleWatch.Held(entry) then
      local position = stored
      if fresh then
        position = U.ClampPositionToScreen(entry.frame, stored)
      end
      local left, bottom, width, height = U.StoredRect(entry.frame, position)
      if left then
        table.insert(rects, {
          entry = entry, fresh = fresh, left = left, right = left + width,
          bottom = bottom, top = bottom + height,
        })
      else
        entry.pinFailed = stored
      end
    end
  end

  local spanX, spanY = U.UILayoutWidth(), U.UILayoutHeight()
  for i = 1, table.getn(rects) do
    if not rects[i].taken then
      local block, cursor = { rects[i] }, 1
      local left, right = rects[i].left, rects[i].right
      local bottom, top = rects[i].bottom, rects[i].top
      local fresh = rects[i].fresh
      rects[i].taken = true
      while cursor <= table.getn(block) do
        local k
        for k = 1, table.getn(rects) do
          local other = rects[k]
          if not other.taken and scaleWatch.Near(block[cursor], other) then
            other.taken = true
            table.insert(block, other)
            left, right = math.min(left, other.left), math.max(right, other.right)
            bottom, top = math.min(bottom, other.bottom), math.max(top, other.top)
            fresh = fresh or other.fresh
          end
        end
        cursor = cursor + 1
      end

      if fresh then
        local factorX, factorY = nil, nil
        if right - left < spanX * scaleWatch.BLOCK_SPAN then
          factorX = U.ScreenReference(left, right, spanX)
        end
        if top - bottom < spanY * scaleWatch.BLOCK_SPAN then
          factorY = U.ScreenReference(bottom, top, spanY)
        end
        local k
        for k = 1, table.getn(block) do
          local entry = block[k].entry
          if U.PinStoredPosition(entry.id, entry.frame, factorX, factorY) then
            ApplyStoredPosition(entry)
          else
            entry.pinFailed = U.GetPosition(entry.id)
          end
        end
      end
    end
  end
end

function scaleWatch.Sweep()
  if unlocked then return end
  scaleWatch.Check()
  scaleWatch.Pin()

  local i
  for i = 1, table.getn(moverOrder) do
    local entry = movers[moverOrder[i]]
    if entry and not entry.dragging and not scaleWatch.Held(entry) and
       scaleWatch.Resized(entry) then
      local position = U.GetPosition(entry.id) or entry.default
      if position then
        local _, moved = U.ClampPositionToScreen(entry.frame, position)
        if moved or entry.clamped then ApplyStoredPosition(entry) end
      end
    end
  end
end

function scaleWatch.Check()
  local width, height = U.UILayoutWidth(), U.UILayoutHeight()
  if not scaleWatch.width then
    scaleWatch.width, scaleWatch.height = width, height
    return
  end
  if math.abs(width - scaleWatch.width) < scaleWatch.EPSILON and
     math.abs(height - scaleWatch.height) < scaleWatch.EPSILON then
    return
  end
  scaleWatch.width, scaleWatch.height = width, height

  -- A drag in progress owns its frame; its drop clamps it.
  local i
  for i = 1, table.getn(moverOrder) do
    local entry = movers[moverOrder[i]]
    if entry and not entry.dragging and not scaleWatch.Held(entry) then
      ApplyStoredPosition(entry)
    end
  end
  U.Debug("mover: UI layout changed to " .. U.Round(width) .. " x " ..
          U.Round(height) .. "; movers re-placed")
end

function U.RefreshMoverLayout()
  U.DeferOnce("mover.scaleWatch", scaleWatch.Check)
end

if type(U.RegisterEvent) == "function" then
  U.RegisterEvent("PLAYER_ENTERING_WORLD", function()
    scaleWatch.Check()
    if scaleWatch.hooked then return end
    scaleWatch.hooked = true
    U.RegisterUpdate("mover.sizeWatch", scaleWatch.INTERVAL, scaleWatch.Sweep)
    local i
    for i = 1, table.getn(scaleWatch.PANELS) do
      U.PostHookScript(U.G(scaleWatch.PANELS[i]), "OnHide", U.RefreshMoverLayout)
    end
  end)
end

function U.MoverCount()
  return table.getn(moverOrder)
end

-- Reports what the client actually did with each mover, so a drag that does not
-- work produces measured detail instead of a shrug. `enters` distinguishes "no
-- mouse input reached the handle" from "input arrived but the move failed", and
-- movable/mouse are read back rather than assumed from the setter succeeding.
function U.MoverReport()
  local report, i = {}, nil

  for i = 1, table.getn(moverOrder) do
    local entry = movers[moverOrder[i]]
    local line = {
      id = entry.id,
      enters = entry.enters,
      dragStarts = entry.dragStarts,
      dragStops = entry.dragStops,
      hasHandle = entry.handle and true or false,
      saved = U.GetPosition(entry.id) and true or false,
    }

    -- A readback of `false` is a real answer and must not be collapsed into the
    -- "call unavailable" case, so ok is tested on its own.
    local ok, value = pcall(entry.frame.IsMovable, entry.frame)
    if ok then line.movable = value else line.movable = "?" end

    line.mouse = "-"
    if entry.handle then
      ok, value = pcall(entry.handle.GetObjectType, entry.handle)
      if ok and value then line.handleType = value else line.handleType = "?" end

      ok, value = pcall(entry.handle.IsMouseEnabled, entry.handle)
      if ok then line.mouse = value else line.mouse = "?" end
    end

    local point, _, _, x, y = U.GetFramePoint(entry.frame, 1)
    line.point = point or "none"
    line.x = x
    line.y = y

    table.insert(report, line)
  end

  return report
end
