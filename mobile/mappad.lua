-- unrealUI :: mobile/mappad.lua
--
-- Mobile client: the fullscreen world map with a controller (user request
-- 2026-12-14). The map is unrealMap's MapMobile.lua when installed, else
-- mobile/worldmap.lua; both give W.MobileControl / W.MobileLayersTap.
--
-- The engine pointer has inverted Y and stops at the canvas edge. Keep its
-- button still while moving the reticle so hover cannot trigger a touch.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile or not UnrealUI then return end

local MP = {
  M = UnrealUIMobile,
  U = UnrealUI,
  -- Seconds between checks while the map is closed.
  idle = 0.2, last = 0,
  -- A trigger held this long zooms on smoothly (the + / - buttons' HOLD_DELAY).
  holdDelay = 0.3,
  -- After the map shows, the client cursor is moved onto the canvas this late.
  pointDelay = 0.3,
  -- Glyph size and its centre's offset from the button's centre, as shares of
  -- the button (its round art fills ~63%: the glyph sits on the rim).
  glyphSize = 0.34, glyphOffset = 0.24,
  -- Zoom steps of each trigger.
  steps = { LT = -1, RT = 1 },
  -- Button kind -> glyph id.
  marks = { ["zoom-in"] = "RT", ["zoom-out"] = "LT", layers = "Y",
    locate = "LS", zones = "RB", back = "LB", close = "B", quests = "X",
    journal = "Y", cardClose = "B", follow = "X", cardJournal = "Y" },
  -- Glyphs placed otherwise: size (share of the button's smaller side), the
  -- button point the glyph's centre sits on, x / y from it (shares of size).
  places = {
    zones = { 0.94, "RIGHT", 0.55, 0 },
    back = { 0.56, "CENTER", 0.3, 0.3 },
    close = { 0.54, "CENTER", -0.42, -0.2 },
    cardClose = { 0.75, "LEFT", -0.2, 0 },
    journal = { 0.75, "RIGHT", 0, 0 },
    follow = { 0.7, "TOPLEFT", 0.1, -0.05 },
    cardJournal = { 0.7, "TOPRIGHT", -0.1, -0.05 },
  },
  stickDead = 0.18, stickSpeed = 0.65, stickGap = 0.2,
  pointerSpeed = 1.2, hoverDelay = 0.08,
  down = {},
  glyphs = {},
  popups = { "StaticPopup1", "StaticPopup2", "StaticPopup3", "StaticPopup4" },
}
MP.M.mapPad = MP

-- The mobile map's window table that offers the controller contract, or nil.
function MP.Window()
  local api = MP.U.G("unrealMap")
  local W = type(api) == "table" and api.MapWindow
  if type(W) == "table" and type(W.MobileControl) == "function" then return W end
  W = MP.M.mapWindow
  if type(W) == "table" and type(W.MobileControl) == "function" then return W end
  return nil
end

-- The window table while its map is on screen, else nil.
function MP.Open()
  local W = MP.Window()
  local root = W and W.MobileControl("root")
  if root and MP.M.Method(root, "IsVisible")(root) then return W end
  return nil
end

function MP.Bar()
  local bar = MP.M.gamepadBar
  if bar and bar.bound then return bar end
  return nil
end

function MP.ActiveInput()
  local bar = MP.Bar()
  return bar and bar.active and not bar.Typing() and true or false
end

function MP.Node()
  local get = MP.U.G("GetGamepadCursorFrame")
  if type(get) == "function" then return get() end
end

function MP.Point(frame)
  local set = MP.U.G("SetGamepadCursorFrame")
  if not frame and MP.cursor and MP.ActiveInput() then
    local W = MP.Open()
    if not W or (not MP.free and W.MobilePadMenu and W.MobilePadMenu()) then return end
    MP.cursor:Show()
  end
  frame = frame or MP.cursor
  if frame and frame:IsVisible() and type(set) == "function" then set(frame:GetName()) end
end

function MP.Click(W, kind)
  local button = W.MobileControl(kind)
  if button and button:IsVisible() then button:Click() end
end

function MP.Drawer()
  local data = MP.M.settingsData
  local d = data and data.UqModule and data.UqModule("MapDrawer")
  if d and d.built and d.toggle and d.toggle:IsVisible() then return d end
end

-- Use the visible control's centre in root units. The native cursor stays
-- parked so moving between quests cannot start a touch or follow a marker.
function MP.Aim(frame)
  local rect = frame and frame:IsVisible() and MP.M.dialogPad.Rect(frame)
  local root = rect and MP.M.dialogPad.Rect(MP.root)
  if not root then return end
  local scale = MP.root:GetEffectiveScale()
  MP.x, MP.y = (rect.x - root.x) / scale, (root.y - rect.y) / scale
  MP.Place()
  MP.Glow(frame)
end

-- unrealQuest's marker card button that does `action`, or nil.
function MP.CardAction(d, action)
  local actions = d.cardShown and d.card and d.card.unrealQuestActions
  local i
  for i = 1, 2 do
    local button = actions and actions[i]
    if button and button.unrealQuestAction == action and button:IsVisible() then
      return button
    end
  end
end

function MP.QuestMove(d, id)
  local target = MP.row
  if d.cardShown and (id == "DL" or id == "DR") then
    local actions = d.card.unrealQuestActions
    local first, second = actions[1], actions[2]
    if id == "DR" and target == first and second and second:IsVisible() then MP.Aim(second)
    elseif id == "DL" and target == first then MP.Aim(d.card.unrealQuestClose)
    else MP.Aim(first) end
    return
  end
  if not d.expanded then MP.Aim(d.toggle) return end
  if id == "DR" then MP.Aim(d.journal) return end
  if id == "DL" then MP.Aim(d.toggle) return end
  local step = id == "DU" and -1 or 1
  local rows = d.rows
  local index = d.scroll - 1
  for i = 1, table.getn(rows) do
    if rows[i] == target then index = d.scroll + i - 1 break end
  end
  if target == d.journal and step < 0 then index = d.lastVisible + 1 end
  -- Expanded quests have variable heights. Keep the absolute index when
  -- scrolling exposes more than one row, skipping continent group headers.
  for i = 1, table.getn(rows) + 1 do
    index = index + step
    if index < d.scroll or index > d.lastVisible then
      local nextScroll = d.scroll + step
      if nextScroll < 1 or nextScroll > d.maxScroll then break end
      d.scroll = nextScroll
      d:Refresh()
    end
    local row = rows[index - d.scroll + 1]
    if not row or not row:IsVisible() then break end
    if row.unrealQuestSubject then MP.Aim(row) return end
  end
  MP.Aim(step > 0 and d.journal or d.toggle)
end

-- Columns can have different lengths, especially the two continents.
function MP.Column(rows, id)
  local from = MP.row or rows[1]
  if not from or not from:IsVisible() then return end
  local x, y = from:GetLeft(), from:GetTop()
  local best, dx, dy
  for i = 1, table.getn(rows) do
    local row = rows[i]
    if row:IsVisible() then
      local across = (row:GetLeft() - x) * (id == "DR" and 1 or -1)
      local along = math.abs(row:GetTop() - y)
      if across > 1 and (not dx or across < dx or (across == dx and along < dy)) then
        best, dx, dy = row, across, along
      end
    end
  end
  -- The client also moves on this press, sometimes after the event.
  MP.column, MP.columnUntil = best or from, GetTime() + 0.16
  MP.Point(MP.column)
  MP.Glow(MP.column)
end

-- Only on a click or after the stick settles, inside the map chrome. Includes
-- drawer buttons under the same root without depending on unrealQuest.
function MP.ButtonAt(parent, x, y, depth, best, level)
  local children = MP.M.windowPad.Children(parent)
  for i = 1, table.getn(children) do
    local child = children[i]
    if child ~= MP.cursor and child ~= MP.reticle and child:IsVisible() then
      local rect = MP.M.dialogPad.Rect(child)
      if rect and math.abs(x - rect.x) <= rect.w / 2 and math.abs(y - rect.y) <= rect.h / 2 then
        local z = child:GetFrameLevel()
        if z >= level and child.Click and child:GetScript("OnClick") then
          best, level = child, z
        end
        if depth > 1 then best, level = MP.ButtonAt(child, x, y, depth - 1, best, level) end
      end
    end
  end
  return best, level
end

function MP.Target(W)
  local rect = MP.M.dialogPad.Rect(MP.reticle)
  if not rect then return end
  local menu = W.MobilePadMenu and W.MobilePadMenu()
  return MP.ButtonAt(menu or MP.root, rect.x, rect.y, 3, nil, 0)
end

function MP.Select()
  local W = MP.Open()
  if not W or not MP.ActiveInput() or MP.Blocked() then return end
  if MP.free then
    local button = MP.Target(W)
    if button then
      local quest = button.unrealQuestSubject
      button:Click()
      -- Following a quest moves it to the front and recycles the row.
      local d = quest and MP.Drawer()
      if d and d.expanded then
        for i = 1, table.getn(d.rows) do
          local row = d.rows[i]
          if row:IsVisible() and row.unrealQuestTitleKey == quest.titleKey then
            MP.Aim(row)
            return
          end
        end
      end
    elseif W.MobilePadMenu and W.MobilePadMenu() then W.MobilePadBack()
    else
      local d = MP.Drawer()
      local rect = d and MP.M.dialogPad.Rect(MP.reticle)
      if rect and d.Tap then d:Tap(rect.x, rect.y) end
    end
    MP.Glow(nil)
    MP.hoverAt = GetTime() + MP.hoverDelay
  elseif W.MobilePadSelect then W.MobilePadSelect() end
end

function MP.Under(node, root)
  local depth = 0
  while node and depth < 12 do
    if node == root then return true end
    node, depth = node:GetParent(), depth + 1
  end
  return false
end

-- Higher windows keep their inputs, including a confirmation over the map.
function MP.Blocked()
  local n
  for n = 1, 4 do
    local popup = MP.U.G(MP.popups[n])
    if popup and popup:IsVisible() then return true end
  end
  local radial, quick = MP.M.radialPad, MP.M.quickActions
  return (radial and radial.Active()) or (quick and quick.IsOpen())
end

function MP.Glow(row)
  if row == MP.row then return end
  MP.row = row
  if not row then MP.glow:Hide() return end
  -- UIParent and the normal controller glow are hidden by the map.
  if not MP.glow then MP.glow = MP.M.padGlow.New(MP.root or MP.Window().MobileControl("root")) end
  MP.glow:Attach(row, 0)
end

function MP.FocusMenu(W)
  local menu, rows
  if W.MobilePadMenu then menu, rows = W.MobilePadMenu() end
  if menu ~= MP.menu then
    MP.column = nil
    if not menu and MP.resumePointer then
      MP.resumePointer = nil
      MP.Pointer(W, true)
    end
  end
  -- The client gives its cursor to any frame taking the mouse, the menu's
  -- own panel included: a left stick push sideways landed there and was
  -- brought straight back, so the next column was never reached.
  if menu then
    menu.gamepadCursorIgnore = true
    local catcher = menu:GetParent()
    if catcher and catcher ~= MP.root then catcher.gamepadCursorIgnore = true end
  end
  if MP.free then
    if MP.menu ~= menu then MP.Glow(nil) MP.hoverAt = GetTime() + MP.hoverDelay end
    if MP.Node() ~= MP.cursor then MP.Point() end
  elseif menu then
    local node = MP.Node()
    if MP.column and GetTime() < MP.columnUntil then
      if node ~= MP.column then MP.Point(MP.column) end
      return menu
    end
    if not MP.row or MP.row ~= node or menu ~= MP.menu then
      local first, focus
      for n = 1, table.getn(rows) do
        local row = rows[n]
        if row:IsVisible() then
          first = first or row
          if row == node then focus = row break end
        end
      end
      if not focus and first then
        focus = menu == MP.menu and MP.row and MP.row:IsVisible() and MP.row or first
        MP.Point(focus)
      end
      MP.Glow(focus)
    end
  else
    -- Panning: A is the centre's, wherever the D-pad or left stick went.
    MP.Glow(nil)
    if MP.cursor and MP.Node() ~= MP.cursor then MP.Point() end
  end
  MP.menu = menu
  return menu
end

-- `quiet`: aimed by the D-pad through unrealQuest's quests and card, without
-- the reticle; the right stick still pans. R3 alone shows the free cursor.
function MP.Pointer(W, on, quiet)
  MP.StopPan(W)
  MP.Glow(nil)
  MP.free, MP.stickAt, MP.pointAt = on, nil, nil
  MP.quiet = on and quiet or nil
  MP.Visuals(W, MP.Bar(), true)
  MP.Point()
end

function MP.Place()
  MP.reticle:ClearAllPoints()
  MP.reticle:SetPoint("CENTER", MP.root, "CENTER", MP.x, -MP.y)
  MP.Glow(nil)
  MP.hoverAt = MP.free and GetTime() + MP.hoverDelay or nil
end

-- Called by gamepadbar.lua for each press ahead of the windows; true when the
-- press is the map's.
function MP.Handle(id, down)
  if not down then MP.down[id] = nil end
  local W = MP.Open()
  if not W or not MP.ActiveInput() or MP.Blocked() then return false end
  if id == "LT" or id == "RT" then
    MP.down[id] = down or nil
  elseif id == "BACK" then
    -- The release of the hold which opened the map must not open bags/close it.
    if down then MP.backDown = true
    elseif MP.backDown then
      MP.backDown = nil
      if W.MobilePadClose then W.MobilePadClose() end
    end
  elseif down then
    local menu, rows
    if W.MobilePadMenu then menu, rows = W.MobilePadMenu() end
    local dir = id == "DU" or id == "DD" or id == "DL" or id == "DR"
    local drawer = not menu and (dir or id == "X" or id == "Y" or id == "B")
      and MP.Drawer()
    -- An open card's buttons take X and Y; open quests take Y for the journal.
    if drawer and (id == "X" or id == "Y") then
      local button = MP.CardAction(drawer, id == "X" and "follow" or "journal")
      if not button and id == "Y" and drawer.expanded and drawer.journal
        and drawer.journal:IsVisible() then button = drawer.journal end
      if button then button:Click() return true end
    end
    if id == "X" and drawer then
      if not MP.free then MP.Pointer(W, true, true) end
      drawer.toggle:Click()
      if drawer.expanded then MP.QuestMove(drawer, "DD") else MP.Aim(drawer.toggle) end
      return true
    elseif dir and drawer and (drawer.expanded or drawer.cardShown) then
      if not MP.free then MP.Pointer(W, true, true) end
      MP.QuestMove(drawer, id)
      return true
    elseif id == "B" and drawer and (drawer.cardShown or drawer.expanded) then
      MP.backUntil = GetTime() + 0.3
      if drawer.cardShown then drawer:CloseCard() else drawer.toggle:Click() end
      if MP.free then MP.Aim(drawer.toggle) end
      return true
    end
    if id == "DU" or id == "DD" then MP.column = nil end
    if MP.free and (id == "Y" or id == "RB" or id == "START" or dir) then
      local hovered = MP.row
      MP.resumePointer = not MP.quiet and (menu ~= nil or not dir)
      MP.Pointer(W, false)
      if menu and hovered and hovered:GetParent() == menu then MP.Glow(hovered) end
    end
    if menu and (id == "DL" or id == "DR") then MP.Column(rows, id) return true end
    if id == "B" then
      if W.MobilePadBack and W.MobilePadBack() then
        MP.backUntil = GetTime() + 0.3
        MP.Point()
      end
    elseif id == "Y" then W.MobileLayersTap()
    elseif id == "RB" or id == "START" then MP.Click(W, "zones")
    elseif id == "LB" then
      if W.MobilePadBack then W.MobilePadBack() end
      MP.Click(W, "back")
      MP.Point()
    elseif id == "LS" then MP.Click(W, "locate") MP.Point()
    elseif id == "RS" then
      MP.resumePointer = nil
      MP.Pointer(W, not MP.free or MP.quiet and true or false)
    end
    if not menu and MP.resumePointer and not (W.MobilePadMenu and W.MobilePadMenu()) then
      MP.resumePointer = nil
      MP.Pointer(W, true)
    end
    MP.FocusMenu(W)
  end
  return true
end

-- Both triggers cancel each other.
function MP.Steps(bar)
  local held = bar.Modifiers()
  local lt = MP.down.LT or string.find(held, "LT", 1, true) ~= nil
  local rt = MP.down.RT or string.find(held, "RT", 1, true) ~= nil
  if lt and not rt then return MP.steps.LT end
  if rt and not lt then return MP.steps.RT end
  return 0
end

function MP.Zoom(W, steps, now)
  if steps ~= MP.zoom then
    if MP.holding and W.ZoomHold then W.ZoomHold(0) end
    MP.zoom, MP.holding, MP.zoomAt = steps, nil, now
    if steps ~= 0 and W.ZoomBy then W.ZoomBy(steps) end
    return
  end
  if steps == 0 then return end
  if not MP.holding and now - MP.zoomAt >= MP.holdDelay then MP.holding = true end
  -- Every frame of the hold, as the buttons do (MapZoom.lua OPEN_TICK_SECONDS).
  if MP.holding and W.ZoomHold then W.ZoomHold(steps) end
end

function MP.StopZoom(W)
  if MP.holding and W and W.ZoomHold then W.ZoomHold(0) end
  MP.zoom, MP.holding, MP.zoomAt = 0, nil, nil
  MP.down.LT, MP.down.RT = nil, nil
end

function MP.StopPan(W)
  if MP.panning and W and W.ZoomPanBy then W.ZoomPanBy(0, 0) end
  MP.panning = nil
end

-- The button `kind`'s glyph goes on now, or nil. A glyph is only where its
-- press does that: with a card open X, Y and B are the card's.
function MP.GlyphButton(W, d, kind)
  if kind == "close" then
    if d and d.cardShown then return nil end
    return MP.U.G("unrealMapMobileClose") or MP.U.G("UnrealUIMobileMapClose")
  end
  if kind == "cardClose" then
    return d and d.cardShown and d.card and d.card.unrealQuestClose or nil
  end
  if kind == "follow" then return d and MP.CardAction(d, "follow") end
  if kind == "cardJournal" then return d and MP.CardAction(d, "journal") end
  if kind == "quests" then
    if not d or MP.CardAction(d, "follow") then return nil end
    return d.toggle
  end
  local cardJournal = d and MP.CardAction(d, "journal")
  if kind == "journal" then
    return d and d.expanded and not cardJournal and d.journal or nil
  end
  if kind == "layers" and (cardJournal or (d and d.expanded)) then return nil end
  return W.MobileControl(kind)
end

-- Glyphs on the buttons; `show` false hides them all.
function MP.Glyphs(W, bar, show)
  local d = show and W and MP.Drawer() or nil
  local kind, id
  for kind, id in pairs(MP.marks) do
    local button
    if show and W then button = MP.GlyphButton(W, d, kind) end
    if button and not button:IsVisible() then button = nil end
    local glyph = MP.glyphs[kind]
    -- The card's buttons trade places: a glyph never stays on the old one.
    if glyph and glyph.owner ~= button then
      glyph:Hide()
      glyph.shown = false
      MP.glyphs[kind], glyph = nil, nil
    end
    if button then
      if not glyph then
        button.uuiPadGlyphs = button.uuiPadGlyphs or {}
        glyph = button.uuiPadGlyphs[kind]
        if not glyph then
          glyph = button:CreateTexture(nil, "OVERLAY")
          glyph.owner = button
          button.uuiPadGlyphs[kind] = glyph
        end
        MP.glyphs[kind] = glyph
      end
      local size = math.min(button:GetWidth(), button:GetHeight())
      local floor = bar.GlyphSide(button)
      local place, point, x, y, share = MP.places[kind], "CENTER", nil, 0, MP.glyphSize
      if kind == "quests" then
        -- Over the side of the quest panel: its own edge, or the drawer's.
        share, point = 0.82, "RIGHT"
        x = d.expanded and 12 * (d.s or 1) or math.max(size * share, floor) * 0.15
      elseif place then
        share, point = place[1], place[2]
        local side = math.max(size * share, floor)
        x, y = place[3] * side, place[4] * side
      else
        x, y = size * MP.glyphOffset, size * MP.glyphOffset
      end
      local layout = size * 1000 + x
      if glyph.layout ~= layout then
        glyph.layout = layout
        glyph:SetWidth(math.max(size * share, floor))
        glyph:SetHeight(math.max(size * share, floor))
        glyph:ClearAllPoints()
        glyph:SetPoint("CENTER", button, point, x, y)
      end
      if glyph.family ~= bar.family then
        glyph.family = bar.family
        bar.Glyph(glyph, id)
      end
      if not glyph.shown then glyph:Show() glyph.shown = true end
    end
  end
end

function MP.Step()
  local now = GetTime()
  local W = MP.open and MP.Open()
  if not W then
    if now - MP.last < MP.idle then return end
    MP.last = now
    W = MP.Open()
  end
  local bar = MP.Bar()
  local open = W ~= nil
  if open ~= MP.open then
    MP.open = open
    -- The client puts its cursor on a node of its own just after the show.
    MP.pointAt = open and now + MP.pointDelay or nil
    if not open then
      MP.StopZoom(MP.Window())
      MP.StopPan(MP.Window())
      MP.Glyphs(nil, bar, false)
      MP.shown = nil
      MP.free, MP.quiet, MP.resumePointer, MP.column = nil, nil, nil, nil
      if MP.hint then MP.hint.key = nil end
      MP.Glow(nil)
      MP.backDown, MP.menu, MP.stickAt = nil, nil, nil
      if MP.cursor then MP.cursor:Hide() MP.reticle:Hide() MP.hint:Hide() end
    end
    if bar then bar.Turn(true) end
  end
  if not open then return end
  -- Glyphs on a change, else at the idle pace (a button may have been rebuilt).
  local active = MP.ActiveInput() and not MP.Blocked()
  W.MobilePadActive = MP.ActiveInput
  if active and not MP.shown then
    MP.pointAt = now + MP.pointDelay
    -- The map opens panning; R3 brings the free cursor.
    MP.free, MP.quiet = false, nil
  end
  if active ~= MP.shown or (active and now - (MP.paintAt or 0) >= MP.idle) then
    MP.shown, MP.paintAt = active, now
    MP.Glyphs(W, bar, active)
    MP.Visuals(W, bar, active)
    if not active then
      MP.Glow(nil)
      MP.free, MP.quiet, MP.resumePointer, MP.column = nil, nil, nil, nil
      if MP.hint then MP.hint.key = nil end
    end
  end
  if active then
    if MP.quiet then
      local d = MP.Drawer()
      if not d or not (d.expanded or d.cardShown) then MP.Pointer(W, false) end
    end
    MP.FocusMenu(W)
    if MP.free and MP.hoverAt and now >= MP.hoverAt then
      MP.hoverAt = nil
      MP.Glow(MP.Target(W))
    end
  end
  if MP.pointAt and now >= MP.pointAt then
    MP.pointAt = nil
    if active and not MP.menu then MP.Point() end
  end
  if active and not MP.menu then MP.Zoom(W, MP.Steps(bar), now) else MP.StopZoom(W) end
  if not active or MP.menu or not MP.stickAt or now - MP.stickAt > MP.stickGap then MP.StopPan(W) end
end

-- Analog input is y down, as in windowpad.lua. A radial deadzone preserves
-- diagonals; a time cap prevents a stale sample jumping after a menu closes.
function MP.Stick(x, y)
  local W = MP.Open()
  if not W or not W.ZoomPanBy or not MP.ActiveInput() or MP.Blocked() then return false end
  if not MP.free and W.MobilePadMenu and W.MobilePadMenu() then return false end
  local node = MP.Node()
  if not MP.free and node and not node.gamepadCursorFree then
    if not MP.Under(node, W.MobileControl("root")) and
      not MP.Under(node, W.ZoomView and W.ZoomView()) then return false end
    -- Quest drawers registered by another addon keep their scrolling.
    if W.MobileTouchBlocked then
      local s, left, top = node:GetEffectiveScale(), node:GetLeft(), node:GetTop()
      if s and left and top and W.MobileTouchBlocked(
        (left + node:GetWidth() / 2) * s, (top - node:GetHeight() / 2) * s) then return false end
    end
  end
  if node and node.gamepadCursorFree then MP.Point() end
  x, y = tonumber(x) or 0, tonumber(y) or 0
  local now, last = GetTime(), MP.stickAt
  MP.stickAt = now
  local dt = last and now - last or 1 / 60
  if dt > MP.stickGap then dt = 1 / 60 end
  dt = math.min(dt, 0.05)
  local length = math.sqrt(x * x + y * y)
  if length <= MP.stickDead then MP.StopPan(W) return true end
  local amount = math.min(1, (length - MP.stickDead) / (1 - MP.stickDead))
  if MP.free and not MP.quiet then
    local speed = amount * amount * MP.pointerSpeed * MP.height * dt / length
    local px = math.max(-MP.width / 2, math.min(MP.width / 2, MP.x + x * speed))
    local py = math.max(-MP.height / 2, math.min(MP.height / 2, MP.y + y * speed))
    if px ~= MP.x or py ~= MP.y then
      MP.x, MP.y = px, py
      MP.Place()
    end
    return true
  end
  local speed = amount * MP.stickSpeed * dt
  if W.ZoomPanBy(x / length * speed, y / length * speed) then MP.panning = true end
  return true
end

function MP.Visuals(W, bar, active)
  local root, view = W.MobileControl("root"), W.ZoomView and W.ZoomView()
  if active and not MP.cursor and root and view then
    local host = W.MobileHost()
    local s = host.scale
    local cursor = CreateFrame("Button", "UnrealUIMobileMapPadCursor", root)
    cursor:SetWidth(36 * s) cursor:SetHeight(36 * s)
    cursor:EnableMouse(true)
    cursor:RegisterForClicks("LeftButtonUp")
    cursor:SetScript("OnClick", MP.Select)
    MP.root, MP.width, MP.height = root, host.width, host.height
    MP.level, MP.header = host.level, host.headerHeight
    local reticle = CreateFrame("Frame", nil, root)
    reticle:EnableMouse(false)
    reticle:SetFrameLevel(host.level + 14)
    reticle:SetWidth(36 * s) reticle:SetHeight(36 * s)
    MP.reticle = reticle
    local n
    for n = 1, 4 do
      local arm = reticle:CreateTexture(nil, "OVERLAY")
      arm:SetTexture("Interface\\Buttons\\WHITE8X8")
      arm:SetVertexColor(1, 1, 1, 0.9)
      local horizontal = n <= 2
      arm:SetWidth((horizontal and 10 or 2) * s)
      arm:SetHeight((horizontal and 2 or 10) * s)
      arm:SetPoint("CENTER", reticle, "CENTER",
        horizontal and (n == 1 and -10 or 10) * s or 0,
        not horizontal and (n == 3 and -10 or 10) * s or 0)
    end
    MP.cursor = cursor
    local hint = CreateFrame("Frame", nil, root)
    hint:EnableMouse(false)
    hint:SetFrameLevel(host.level + 1)
    hint:SetHeight(66 * s)
    hint:SetPoint("BOTTOM", root, "BOTTOM", 0, 40 * s)
    -- The right stick's four arrows (its two glyphs on one spot) for moving,
    -- its press glyph for switching what it moves.
    local function Icon(point, relative, relativePoint, x)
      local icon = hint:CreateTexture(nil, "OVERLAY")
      icon:SetWidth(66 * s) icon:SetHeight(66 * s)
      icon:SetPoint(point, relative, relativePoint, x, 0)
      return icon
    end
    hint.sides = Icon("LEFT", hint, "LEFT", 0)
    hint.ends = Icon("CENTER", hint.sides, "CENTER", 0)
    local label = bar.Font(hint, 22 * s)
    label:SetPoint("LEFT", hint.sides, "RIGHT", 8 * s, 0)
    hint.icon = Icon("LEFT", label, "RIGHT", 24 * s)
    local press = bar.Font(hint, 22 * s)
    press:SetPoint("LEFT", hint.icon, "RIGHT", 8 * s, 0)
    hint.label, hint.press, hint.inset = label, press, 172 * s
    MP.hint = hint
  end
  if MP.cursor then
    local menu = W.MobilePadMenu and W.MobilePadMenu()
    if active and (MP.free or not menu) then
      MP.cursor:Show() MP.hint:Show()
      if MP.quiet then MP.reticle:Hide() else MP.reticle:Show() end
      local free = MP.free and not MP.quiet and true or false
      local key = (MP.free and 2 or 0) + (free and 1 or 0)
      if key ~= MP.hint.key then
        MP.hint.key = key
        MP.hint.label:SetText(MP.M.L(free and "MOBILE_MAP_PAD_POINTER" or "MOBILE_MAP_PAD_PAN"))
        MP.hint.press:SetText(MP.M.L(free and "MOBILE_MAP_PAD_TO_PAN" or "MOBILE_MAP_PAD_TO_POINTER"))
        MP.hint:SetWidth(MP.hint.inset + MP.hint.label:GetStringWidth()
          + MP.hint.press:GetStringWidth())
        -- A covered cursor loses its click to the row under its centre.
        -- Park above the menu catcher, clear of the rows and quest pins.
        MP.cursor:ClearAllPoints()
        if MP.free then
          MP.cursor:SetFrameLevel(MP.level + 13)
          MP.cursor:SetPoint("TOP", root, "TOP", MP.width / 4, -MP.header / 4)
        else
          MP.cursor:SetFrameLevel(MP.level + 1)
          MP.cursor:SetPoint("CENTER", view, "CENTER", 0, 0)
        end
        MP.x, MP.y = 0, 0
        MP.Place()
      end
      if MP.hint.family ~= bar.family then
        bar.Glyph(MP.hint.sides, "RSH")
        bar.Glyph(MP.hint.ends, "RSV")
        bar.Glyph(MP.hint.icon, "RS")
        MP.hint.family = bar.family
      end
    else MP.cursor:Hide() MP.reticle:Hide() MP.hint:Hide() end
  end
  local hint = W.MobileControl("hint")
  if hint then if active then hint:Hide() else hint:Show() end end
end

function MP.HookStick()
  local old = MP.U.G("GamepadCursor_OnStick")
  if MP.stickHooked or type(old) ~= "function" then return end
  MP.stickHooked = true
  MP.U.SetG("GamepadCursor_OnStick", function(...)
    if MP.Stick(...) then return end
    return old(...)
  end)
end
MP.HookStick()

-- Fullscreen maps can hide UIParent; input polling must survive that.
MP.driver = CreateFrame("Frame", nil, WorldFrame)
MP.driver:SetScript("OnUpdate", function()
  local ok, why = pcall(MP.Step)
  if not ok and type(MP.U.Debug) == "function" then MP.U.Debug("map pad: " .. tostring(why)) end
end)

-- The native B arrives after GAMEPAD_BUTTON_PRESSED. Keep it from closing
-- the map as well when the press just dismissed its zone/layer menu.
function MP.Keep(name)
  local old = MP.U.G(name)
  if type(old) ~= "function" then return end
  MP.U.SetG(name, function(...)
    if MP.backUntil and GetTime() < MP.backUntil then return 1 end
    return old(...)
  end)
end
MP.Keep("CloseSpecialWindows")
MP.Keep("GamepadCursor_CloseLayer")
MP.Keep("ToggleGameMenu")

-- MAP_CONTROL_DIAGNOSTIC_BEGIN
SLASH_UUIMAPPROBE1 = "/uuimapprobe"
SlashCmdList.UUIMAPPROBE = function()
  UnrealUIDiagDB = UnrealUIDiagDB or {}
  local log = { samples = {}, functions = {} }
  UnrealUIDiagDB.mapControlV2 = log
  MP.probe = log
  local name, fn
  for name, fn in pairs(_G) do
    if type(name) == "string" and string.find(name, "^GamepadCursor_") and type(fn) == "function" then
      local ok, dump = pcall(string.dump, fn)
      if ok then
        local tokens = {}
        for token in string.gmatch(dump, "[%a_][%w_]+") do tokens[table.getn(tokens)+1] = token end
        log.functions[name] = tokens
      end
    end
  end
  if SaveVariablesNow then SaveVariablesNow() end
end
function MP.ProbeSample(reason)
  local log = MP.probe
  if not log or table.getn(log.samples) >= 70 then return end
  local W = MP.Open()
  local node = MP.Node()
  local entry = { reason = reason, at = GetTime(), node = node and node:GetName(),
    windows = GamepadCursor_GetWindows and GamepadCursor_GetWindows(), active=MP.ActiveInput() }
  if W and W.MobilePadMenu then
    local menu, rows = W.MobilePadMenu()
    entry.menu = menu and menu:GetName()
    entry.rows = {}
    for i=1,table.getn(rows or {}) do
      local row=rows[i]
      entry.rows[i] = {name=row:GetName(), visible=row:IsVisible(), parent=row:GetParent():GetName(),
        x=row:GetLeft(), y=row:GetTop(), w=row:GetWidth(), h=row:GetHeight()}
    end
  end
  table.insert(log.samples,entry)
  if SaveVariablesNow then SaveVariablesNow() end
end
MP.probeHandle = MP.Handle
MP.Handle = function(id, down)
  if MP.probe then
    MP.ProbeSample(id .. (down and " down" or " up"))
    MP.probeLater = GetTime()+0.1
  end
  return MP.probeHandle(id,down)
end
MP.probeStep = MP.Step
MP.Step = function()
  MP.probeStep()
  if MP.probeLater and GetTime()>=MP.probeLater then
    MP.probeLater=nil
    MP.ProbeSample("settled")
  end
end
