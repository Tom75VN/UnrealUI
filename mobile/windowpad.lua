-- unrealUI :: mobile/windowpad.lua
--
-- Mobile client: every other window with a controller (user request
-- 2026-12-11: "move between each interaction element with the gamepad on all
-- interface"). The Quick Menu, NPC dialogue, merchant, unit menu and radial
-- wheel keep their own pad code (quickpad.lua, dialogpad.lua, merchantpad.lua,
-- gamepadmenu.lua, radial.lua); this file covers the rest:
--
-- - the fullscreen journal windows (UnrealUIMobile.windowNames: character,
--   spellbook, talents, social, trainer, quest log, settings, group finder,
--   inspect, macros, transmog, crafting, emotes, Edit Mode, ...),
-- - the windows Escape closes (UISpecialFrames: bags, bank, mail, trade,
--   professions, the client's own special frames),
-- - a few named addon panels (loot, quick picker, hands, bar picker),
-- - the client's StaticPopups, alone while one is up (modal).
--
-- While one is open and the pad bar is bound, gamepadbinds.lua unbinds every
-- button (ctx.menu, as with the Quick Menu) and gamepadbar.lua hands each
-- press but Start to WP.Handle:
--
-- - D-pad: the pad focus glow (padglow.lua, A glyph on its corner) moves to
--   the nearest pressable element in that direction, in any open window.
--   A list scrolls (mobile/scroll.lua scrollers) before the focus leaves it.
--   On a slider, left / right change its value.
-- - A: presses the framed element (Click, else its OnClick / mouse scripts);
--   an edit box takes the keyboard.
-- - B: the topmost close / cancel button, else hides the window.
-- - LB / RB: the window's previous / next tab (journal tabs, uuiAction "tab").
--
-- Elements are found, not listed: visible, mouse-enabled Buttons, edit boxes,
-- sliders and frames with mouse scripts, not wider than most of the window
-- (veils and backgrounds), not cut off by a scroll clip. A frame sets
-- `uuiPadSkip = true` to stay out, `uuiPadBlock = true` with all it holds.
--
-- The client's pad cursor walks some of these windows too and presses its own
-- node with A (dialogpad.lua): while its node is one of our elements the focus
-- follows it and D-pad / A are left to it, so nothing is pressed twice.
--
-- A pad press sets UnrealUIMobile.padPress around the click: the finger tap
-- guards (scroll.lua, settingswindow.lua, editmode.lua) read the finger's
-- place and would drop it. NOT_TESTED in game.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile or not UnrealUI then return end

local WP = {
  M = UnrealUIMobile,
  U = UnrealUI,
  DP = UnrealUIMobile.dialogPad,
  PG = UnrealUIMobile.padGlow,
  period = 0.1, last = 0,
  -- Elements are walked again at most this often without input.
  rescan = 0.5, scanned = 0,
  depth = 14, budget = 2500,
  -- An element wider and taller than this share of its window is a veil.
  big = 0.7,
  minSize = 6,
  glyph = 40,
  popups = { "StaticPopup1", "StaticPopup2", "StaticPopup3", "StaticPopup4" },
  -- Addon panels that are neither journals nor in UISpecialFrames.
  extra = { "UnrealUIMobileLoot", "UnrealUIMobileQuickPicker",
    "UnrealUIMobileHands", "UnrealUIMobileBarPicker" },
  closeActions = { close = true, cancel = true, menuclose = true, dismiss = true },
  -- Pages in none of those lists (modules/screenalerts.lua), for WP.Covers.
  pages = { "UnrealUIMobileMacroWindow", "UnrealUIMobileMacroPicker",
    "UnrealUIMobileProfessions", "UnrealUIMobileGroupFinder",
    "UnrealUIGameSettings" },
  windows = {}, items = {}, hits = {},
  scripts = { "OnClick", "OnMouseUp", "OnMouseDown" },
}
if not WP.DP or not WP.PG then return end
WP.M.windowPad = WP

function WP.Truthy(value)
  return value and value ~= 0 and true or false
end

function WP.Debug(text)
  if type(WP.U.Debug) == "function" then WP.U.Debug("window pad: " .. tostring(text)) end
end

function WP.Get(object, method, a)
  return WP.PG.Get(object, method, a)
end

-- The pad bar while it is bound (the pad is the input in use), else nil.
function WP.Bar()
  return WP.DP.Bar()
end

-- A window with its own pad code is up: those keep every press.
function WP.Busy()
  local M = WP.M
  local qa, dialogs, merchant = M.quickActions, M.dialogPad, M.merchantPad
  local radial, menu = M.radialPad, M.gamepadMenu
  return (qa and qa.IsOpen()) or (dialogs and dialogs.Active() ~= nil)
    or (merchant and merchant.Active()) or (radial and radial.Active())
    or (menu and menu.open) or false
end

-- Windows --------------------------------------------------------------------

function WP.Shown(frame)
  return frame ~= nil and WP.Truthy(WP.Get(frame, "IsVisible"))
end

-- Parked out of sight (alpha 0 or off screen): not a window the player sees.
function WP.Parked(frame)
  local node, n = frame, 0
  while node and n < 20 do
    local alpha = tonumber(WP.Get(node, "GetAlpha"))
    if alpha and alpha < 0.02 then return true end
    node = WP.Get(node, "GetParent")
    n = n + 1
  end
  local rect = WP.DP.Rect(frame)
  local root = WP.root
  if not rect or not root then return true end
  return rect.x + rect.w / 2 < root.x - root.w / 2 or rect.x - rect.w / 2 > root.x + root.w / 2
    or rect.y + rect.h / 2 < root.y - root.h / 2 or rect.y - rect.h / 2 > root.y + root.h / 2
end

function WP.Add(list, frame)
  if not WP.Shown(frame) or WP.Parked(frame) then return end
  local n
  for n = 1, table.getn(list) do
    if list[n] == frame or WP.DP.Under(frame, list[n]) then return end
  end
  -- A window inside this one was listed first: the outer one replaces it.
  n = 1
  while list[n] do
    if WP.DP.Under(list[n], frame) then table.remove(list, n) else n = n + 1 end
  end
  table.insert(list, frame)
end

-- The open windows into WP.windows (reused); true when a popup is up (only
-- the popups are listed then).
function WP.Windows()
  local list = WP.windows
  while table.getn(list) > 0 do table.remove(list) end
  local G = WP.U.G
  WP.root = WP.DP.Rect(UIParent)
  local n
  for n = 1, table.getn(WP.popups) do WP.Add(list, G(WP.popups[n])) end
  if table.getn(list) > 0 then return list, true end
  WP.Collect(list)
  return list, false
end

-- Every open window but the popups, added to `list`.
function WP.Collect(list)
  local G = WP.U.G
  local n
  local names = WP.M.windowNames
  if names then
    local name
    for name in pairs(names) do WP.Add(list, G(name)) end
  end
  local special = G("UISpecialFrames")
  if type(special) == "table" then
    for n = 1, table.getn(special) do WP.Add(list, G(special[n])) end
  end
  for n = 1, table.getn(WP.extra) do WP.Add(list, G(WP.extra[n])) end
end

-- Whether an open window or popup lies under the point, in cursor pixels
-- (the radial menu's "3 taps", radial.lua). Its own list: the pad's
-- WP.windows stays as it is.
function WP.Covers(x, y)
  local list = WP.hits
  while table.getn(list) > 0 do table.remove(list) end
  local G = WP.U.G
  WP.root = WP.DP.Rect(UIParent)
  local n
  for n = 1, table.getn(WP.popups) do WP.Add(list, G(WP.popups[n])) end
  WP.Collect(list)
  for n = 1, table.getn(WP.pages) do WP.Add(list, G(WP.pages[n])) end
  for n = 1, table.getn(list) do
    local rect = WP.DP.Rect(list[n])
    if rect and math.abs(x - rect.x) <= rect.w / 2
        and math.abs(y - rect.y) <= rect.h / 2 then
      return true
    end
  end
  return false
end

-- Input: an open window and the pad bound (its first press counts).
function WP.Active()
  if not WP.Bar() or WP.Busy() then return false end
  local list = WP.Windows()
  return table.getn(list) > 0
end

-- `node` lies in one of the open windows.
function WP.Owns(node)
  if not node then return false end
  local list = WP.windows
  local n
  for n = 1, table.getn(list) do
    if WP.DP.Under(node, list[n]) then return true end
  end
  return false
end
table.insert(WP.PG.claims, WP.Owns)

-- Elements -------------------------------------------------------------------

function WP.Is(frame, kind)
  return WP.Truthy(WP.Get(frame, "IsObjectType", kind))
end

function WP.HasScript(frame)
  local n
  for n = 1, table.getn(WP.scripts) do
    local ok, script = pcall(frame.GetScript, frame, WP.scripts[n])
    if ok and script then return true end
  end
  return false
end

-- Whether `frame` is something A can press.
function WP.Pressable(frame)
  if frame.uuiPadSkip then return false end
  -- An edit box takes taps without the mouse flag (the bags' Search did).
  if WP.Is(frame, "EditBox") then return true end
  if type(frame.IsMouseEnabled) == "function" then
    local ok, on = pcall(frame.IsMouseEnabled, frame)
    if ok and not WP.Truthy(on) then return false end
  end
  if WP.Is(frame, "Slider") then return true end
  if type(frame.GetScript) ~= "function" then return false end
  return WP.HasScript(frame)
end

-- `rect` is inside `clip` (screen units), with a pixel of slack.
function WP.Inside(rect, clip)
  return rect.x >= clip.x - clip.w / 2 - 1 and rect.x <= clip.x + clip.w / 2 + 1
    and rect.y >= clip.y - clip.h / 2 - 1 and rect.y <= clip.y + clip.h / 2 + 1
end

-- Every pressable element under `frame`, into WP.items. `clip`: the rect of
-- the nearest ScrollFrame above it, `limit`: its window's size.
function WP.Walk(frame, depth, clip, limit)
  -- `uuiPadBlock`: covered by its window's own menu or question (auction.lua).
  if WP.count >= WP.budget or frame.uuiPadBlock then return end
  WP.count = WP.count + 1
  if WP.Is(frame, "ScrollFrame") then clip = WP.DP.Rect(frame) or clip end
  if WP.Pressable(frame) then
    local rect = WP.DP.Rect(frame)
    if rect and rect.w >= WP.minSize and rect.h >= WP.minSize
        and not (rect.w > limit.w * WP.big and rect.h > limit.h * WP.big)
        and (not clip or WP.Inside(rect, clip)) then
      table.insert(WP.items, { frame = frame, rect = rect })
    end
  end
  if depth >= WP.depth then return end
  local ok, kids = pcall(WP.Children, frame)
  if not ok or not kids then return end
  local n
  for n = 1, table.getn(kids) do
    if WP.Shown(kids[n]) then WP.Walk(kids[n], depth + 1, clip, limit) end
  end
end

function WP.Children(frame)
  return { frame:GetChildren() }
end

-- Top to bottom, then left to right (a row is items level within 4 units).
function WP.Before(a, b)
  if math.abs(a.rect.y - b.rect.y) > 4 then return a.rect.y > b.rect.y end
  return a.rect.x < b.rect.x
end

-- Walks the open windows again: WP.items, reading order.
function WP.Scan()
  WP.scanned = GetTime()
  local items = WP.items
  while table.getn(items) > 0 do table.remove(items) end
  WP.count = 0
  local list = WP.windows
  local n
  for n = 1, table.getn(list) do
    local limit = WP.DP.Rect(list[n])
    if limit then WP.Walk(list[n], 1, nil, limit) end
  end
  table.sort(items, WP.Before)
  return items
end

function WP.IndexOf(frame)
  if not frame then return nil end
  local items = WP.items
  local n
  for n = 1, table.getn(items) do
    if items[n].frame == frame then return n end
  end
  return nil
end

-- Distance outside the overlap of two spans (0 when they overlap).
function WP.Gap(a, aSize, b, bSize)
  return math.max(0, math.abs(a - b) - (aSize + bSize) / 2)
end

-- Index of the nearest item in direction `dir` from items[from], or nil.
-- Along the direction first; sideways distance outside the overlap counts
-- three times, so a row or column is kept when it can be.
function WP.Next(from, dir)
  local items = WP.items
  local c = items[from].rect
  local best, bestScore
  local n
  for n = 1, table.getn(items) do
    if n ~= from then
      local r = items[n].rect
      local dx, dy = r.x - c.x, r.y - c.y
      local along
      if dir == "DU" and dy > 1 then along = dy
      elseif dir == "DD" and dy < -1 then along = -dy
      elseif dir == "DR" and dx > 1 then along = dx
      elseif dir == "DL" and dx < -1 then along = -dx
      end
      if along then
        local side
        if dir == "DU" or dir == "DD" then
          side = WP.Gap(c.x, c.w, r.x, r.w)
        else
          side = WP.Gap(c.y, c.h, r.y, r.h)
        end
        -- Anything level with the focus (overlapping across the direction)
        -- comes first: Left from Stack is Sort, not an item below-left.
        local score = along + side * 3
        if side > 0 then score = score + 100000 end
        if not bestScore or score < bestScore then best, bestScore = n, score end
      end
    end
  end
  return best
end

-- A close or cancel button (B presses the topmost).
function WP.IsClose(frame)
  if frame.uuiPadClose or WP.closeActions[frame.uuiAction or ""] then return true end
  local name = WP.Get(frame, "GetName")
  return type(name) == "string" and string.find(name, "Close", 1, true) ~= nil
end

-- The first element: reading order, past the close buttons.
function WP.Start()
  local items = WP.items
  local n
  for n = 1, table.getn(items) do
    if not WP.IsClose(items[n].frame) then return items[n].frame end
  end
  return items[1] and items[1].frame
end

-- Scrolling ------------------------------------------------------------------

-- The scroller (scroll.lua) whose list holds `rect`, or nil.
function WP.ScrollerAt(rect)
  local SC = WP.M.scroll
  local all = SC and SC.all
  if not all or not rect then return nil end
  local n
  for n = 1, table.getn(all) do
    local s = all[n]
    local ok, over = pcall(s.spec.over, rect.x, rect.y)
    if ok and over then return s end
  end
  return nil
end

-- Scrolls `s` by `pixels` screen units (positive: further down the list);
-- false at an end.
function WP.ScrollBy(s, pixels)
  local ok, px = pcall(s.spec.pixels)
  px = ok and tonumber(px) or nil
  if not px or px <= 0 then return false end
  if s.Stop then s:Stop() end
  local moved
  ok, moved = pcall(s.Move, s, s.spec.get() + pixels / px)
  return ok and moved and true or false
end

-- The focused element whole inside its list's clip (spec.clip or s.clip).
function WP.Reveal(frame)
  local rect = WP.DP.Rect(frame)
  local s = WP.ScrollerAt(rect)
  local clip = s and (s.clip or s.spec.clip)
  local box = clip and WP.DP.Rect(clip)
  if not box then return end
  local top, bottom = rect.y + rect.h / 2, rect.y - rect.h / 2
  local clipTop, clipBottom = box.y + box.h / 2, box.y - box.h / 2
  if top > clipTop + 1 then
    WP.ScrollBy(s, -(top - clipTop))
  elseif bottom < clipBottom - 1 then
    WP.ScrollBy(s, clipBottom - bottom)
  end
end

-- Drawing --------------------------------------------------------------------

function WP.Build()
  if WP.glow then return true end
  local bar = WP.M.gamepadBar
  if not bar or not bar.Glyph then return false end
  WP.glow = WP.PG.New(UIParent, "TOOLTIP")
  -- The glyph rides on the glow's own frame, so it is always drawn over it.
  WP.mark = CreateFrame("Frame", nil, WP.glow.holder)
  WP.mark:Hide()
  WP.glyphTex = WP.mark:CreateTexture(nil, "OVERLAY")
  return true
end

function WP.Hide()
  if not WP.glow then return end
  WP.mark:Hide()
  WP.glow:Hide()
  WP.drawn = nil
end

-- The glow and the A glyph over `frame`.
function WP.Draw(frame)
  local bar = WP.M.gamepadBar
  local bags = WP.M.bags
  local k = bags and bags.k or 0.5
  if WP.drawn ~= frame or WP.k ~= k then
    WP.drawn, WP.k = frame, k
    WP.mark:ClearAllPoints()
    WP.mark:SetAllPoints(frame)
    WP.glyphTex:SetWidth(WP.glyph * k)
    WP.glyphTex:SetHeight(WP.glyph * k)
    WP.glyphTex:ClearAllPoints()
    WP.glyphTex:SetPoint("CENTER", WP.mark, "TOPRIGHT", -6 * k, -6 * k)
  end
  if WP.family ~= bar.family then
    WP.family = bar.family
    bar.Glyph(WP.glyphTex, "A")
  end
  WP.glow:Attach(frame, 0)
  WP.mark:SetFrameLevel(WP.glow.holder:GetFrameLevel() + 2)
  WP.mark:Show()
end

-- Focus ----------------------------------------------------------------------

-- The client's cursor node when it is one of our elements, else nil.
function WP.Node()
  local node = WP.PG.node
  if not node or not WP.Shown(node) then return nil end
  local items = WP.items
  local n
  for n = 1, table.getn(items) do
    if WP.DP.Under(node, items[n].frame) then return items[n].frame end
  end
  return nil
end

-- The focused element, kept while it is still pressable and in view.
function WP.Focus(fresh)
  local focus = WP.focus
  if fresh or not focus or not WP.Shown(focus)
      or GetTime() - WP.scanned > WP.rescan then
    WP.Scan()
  end
  if not WP.IndexOf(WP.focus) then WP.focus = WP.Node() or WP.Start() end
  return WP.focus
end

-- The client's pad cursor is up (it walks some of these windows itself).
function WP.CursorOn()
  local fn = WP.U.G("IsGamepadCursorActive")
  if type(fn) ~= "function" then return false end
  local ok, on = pcall(fn)
  return ok and WP.Truthy(on)
end

-- The client's cursor onto our focus: GetGamepadCursorFrame returns the
-- button the cursor is on, and its walk is erratic in our windows (bags,
-- MuMu 2026-12-11: D-pad Down from a tab to Search, Up from Search to the
-- fourth row). Our move leads, the client's cursor follows, and its A
-- presses what the glow shows. Our frames without a name of their own go by
-- the client's generated one (GetName "GeneratedLuaUIObject_n").
function WP.Sync()
  local focus = WP.focus
  if not focus or not WP.CursorOn() then return end
  local node = WP.Node()
  if node == focus then return end
  local set = WP.U.G("SetGamepadCursorFrame")
  local name = WP.Get(focus, "GetName")
  if type(set) ~= "function" or type(name) ~= "string" then return end
  pcall(set, name)
end

-- Every 0.1 s: bindings follow the windows, the glow follows the focus.
function WP.Update()
  local active = WP.Active()
  if active ~= (WP.was or false) then
    WP.was = active
    WP.focus, WP.tab = nil, nil
    local bar = WP.Bar()
    if bar then bar.Turn(true) end
  end
  if not active then
    WP.Hide()
    return
  end
  local bar = WP.Bar()
  if not bar.active or not WP.Build() then
    WP.Hide()
    return
  end
  -- On the client's cursor node too: our claim (WP.Owns) keeps padglow.lua's
  -- own glow off it, so this is the only one.
  local frame = WP.Focus()
  if not frame then
    WP.Hide()
    return
  end
  WP.Sync()
  WP.Draw(frame)
end

-- Input ----------------------------------------------------------------------

-- `script` of `frame` run as a click: `this` and arg1 as the client sets them.
function WP.Run(frame, script)
  local ok, fn = pcall(frame.GetScript, frame, script)
  if not ok or not fn then return false end
  local previous, previousArg = this, arg1
  this, arg1 = frame, "LeftButton"
  local done, why = pcall(fn, frame, "LeftButton")
  this, arg1 = previous, previousArg
  if not done then WP.Debug(why) end
  return true
end

-- A: what a tap on the element does.
function WP.Press(frame)
  if not frame then return end
  WP.M.padPress = true
  if WP.Is(frame, "EditBox") then
    pcall(frame.SetFocus, frame)
  elseif WP.Is(frame, "Slider") then
    -- Nothing to press: left / right move it.
  elseif WP.Is(frame, "Button") and type(frame.Click) == "function"
      and WP.Get(frame, "GetScript", "OnClick") then
    -- A disabled button does nothing, as under a finger.
    local enabled = WP.Get(frame, "IsEnabled")
    if enabled == nil or WP.Truthy(enabled) then
      local previous = this
      this = frame
      local ok, why = pcall(frame.Click, frame)
      this = previous
      if not ok then WP.Debug(why) end
    end
  elseif not WP.Run(frame, "OnClick") then
    -- Frames that read taps from the mouse scripts (a press, then a release).
    WP.Run(frame, "OnMouseDown")
    WP.Run(frame, "OnMouseUp")
  end
  WP.M.padPress = nil
  WP.scanned = 0
end

-- Left / right on a slider: one step (or a twentieth of its range).
function WP.Slide(frame, dir)
  local value = tonumber(WP.Get(frame, "GetValue"))
  local low, high = WP.Get(frame, "GetMinMaxValues")
  low, high = tonumber(low), tonumber(high)
  if not value or not low or not high then return end
  local step = tonumber(WP.Get(frame, "GetValueStep")) or 0
  if step <= 0 then step = (high - low) / 20 end
  value = value + (dir == "DR" and step or -step)
  pcall(frame.SetValue, frame, math.max(low, math.min(high, value)))
end

function WP.Move(dir)
  local focus = WP.Focus(true)
  local from = WP.IndexOf(focus)
  if not from then return end
  if WP.Is(focus, "Slider") and (dir == "DL" or dir == "DR") then
    WP.Slide(focus, dir)
    return
  end
  local to = WP.Next(from, dir)
  -- In a list that scrolls: its next rows come before what lies past it.
  if dir == "DU" or dir == "DD" then
    local rect = WP.items[from].rect
    local s = WP.ScrollerAt(rect)
    if s and (not to or WP.ScrollerAt(WP.items[to].rect) ~= s) then
      local step = math.max(rect.h, 8)
      if WP.ScrollBy(s, dir == "DD" and step or -step) then
        WP.Scan()
        from = WP.IndexOf(focus)
        to = from and WP.Next(from, dir) or nil
      end
    end
  end
  if to and WP.items[to] then
    WP.focus = WP.items[to].frame
    WP.Reveal(WP.focus)
  end
end

-- B: the topmost close or cancel button, else the topmost window hides.
function WP.Back(modal)
  if modal then
    local n
    for n = 1, table.getn(WP.popups) do
      local cancel = WP.U.G(WP.popups[n] .. "Button2")
      if WP.Shown(WP.U.G(WP.popups[n])) and WP.Shown(cancel) then
        WP.Press(cancel)
        return
      end
    end
  end
  WP.Scan()
  local best, bestLevel
  local items = WP.items
  local n
  for n = 1, table.getn(items) do
    local frame = items[n].frame
    if WP.IsClose(frame) then
      local level = tonumber(WP.Get(frame, "GetFrameLevel")) or 0
      if not bestLevel or level > bestLevel then best, bestLevel = frame, level end
    end
  end
  if best then
    WP.Press(best)
    return
  end
  local top, topLevel
  for n = 1, table.getn(WP.windows) do
    local level = tonumber(WP.Get(WP.windows[n], "GetFrameLevel")) or 0
    if not topLevel or level >= topLevel then top, topLevel = WP.windows[n], level end
  end
  if not top then return end
  local hide = WP.U.G("HideUIPanel")
  if type(hide) == "function" then pcall(hide, top) end
  if WP.Shown(top) then pcall(top.Hide, top) end
end

-- Escape (the client's pad B on its cursor, or a key) with a panel open
-- inside a window, such as the bags' item panel: that panel's close button,
-- not the whole window (MuMu 2026-12-11: B closed the bags under it). True
-- when it pressed one. Only with two close buttons or more up.
function WP.InnerClose()
  if WP.closing == GetTime() then return true end
  WP.Windows()
  if table.getn(WP.windows) == 0 then return false end
  WP.Scan()
  local best, bestLevel, count
  count = 0
  local items = WP.items
  local n
  for n = 1, table.getn(items) do
    local frame = items[n].frame
    if WP.IsClose(frame) then
      count = count + 1
      local level = tonumber(WP.Get(frame, "GetFrameLevel")) or 0
      if not bestLevel or level > bestLevel then best, bestLevel = frame, level end
    end
  end
  if count < 2 then return false end
  WP.closing = GetTime()
  WP.Press(best)
  WP.focus = nil
  return true
end

-- The client's Escape chain (CloseAllWindows, CloseSpecialWindows) asks
-- WP.InnerClose first. Arguments passed through (vararg FrameXML).
function WP.HookEscape()
  if WP.escapeHooked then return end
  WP.escapeHooked = true
  local names = { "CloseAllWindows", "CloseSpecialWindows" }
  local n
  for n = 1, 2 do
    local name = names[n]
    local original = WP.U.G(name)
    if type(original) == "function" then
      WP.U.SetG(name, function(...)
        local ok, done = pcall(WP.InnerClose)
        if ok and done then return 1 end
        return original(...)
      end)
    end
  end
end
WP.HookEscape()

-- LB / RB: the tab before / after the selected one, in the focus's window.
function WP.Tab(step)
  WP.Scan()
  local tabs, selected = {}, nil
  local items = WP.items
  local n
  for n = 1, table.getn(items) do
    local frame = items[n].frame
    if frame.uuiAction == "tab" then
      table.insert(tabs, frame)
      if frame.slices and frame.slices.family == "Tab_Selected" then selected = table.getn(tabs) end
    end
  end
  local count = table.getn(tabs)
  if count == 0 then return end
  local at = selected or WP.tab or 1
  at = at + step
  if at < 1 then at = count elseif at > count then at = 1 end
  WP.tab = at
  WP.Press(tabs[at])
  WP.focus = tabs[at]
end

-- Called by gamepadbar.lua for each button while a window is open; true when
-- the press is the window's (all but Start, which toggles the Quick Menu).
function WP.Handle(id, down)
  if id == "START" then return false end
  if not WP.Active() then return false end
  if not down then return true end
  local _, modal = WP.Windows()
  local dpad = id == "DU" or id == "DD" or id == "DL" or id == "DR"
  if id == "A" or id == "B" then
    WP.Focus(true)
    local node = WP.CursorOn() and WP.Node()
    if node then
      -- The client's cursor is on one of our elements (WP.Sync put it on the
      -- focus): its A presses it, its B is Escape. Ours too pressed twice:
      -- B closed the bags and then opened the Game Menu (MuMu 2026-12-11).
      WP.focus = node
      return false
    end
  end
  if id == "B" then
    WP.Back(modal)
  elseif id == "A" then
    WP.Press(WP.Focus())
  elseif id == "LB" then
    WP.Tab(-1)
  elseif id == "RB" then
    WP.Tab(1)
  elseif dpad then
    WP.Move(id)
    WP.Sync()
  end
  local ok, why = pcall(WP.Update)
  if not ok then WP.Debug(why) end
  return true
end

WP.driver = CreateFrame("Frame", nil, UIParent)
WP.driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if now - WP.last < WP.period then return end
  WP.last = now
  if not WP.Bar() and not WP.was then return end
  local ok, why = pcall(WP.Update)
  if not ok then WP.Debug(why) end
end)
