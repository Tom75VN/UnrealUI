-- unrealUI :: mobile/pagebuttons.lua
--
-- Mobile client: UnrealUI art for the action bar page buttons beside the
-- movement stick.
--
-- They are the client's ActionBarPageButton2-6 (5-6 only when turned on;
-- Frame, parent ActionBarHoldFrame, 57 units) with two textures: <name>Border
-- (UI-Quickslot) and <name>Highlight (CheckButtonHilight, hidden while the
-- page is not selected) (unrealUI diag frame scan read through adb).
-- Both are made transparent, never hidden, so the client's Show / Hide of
-- Highlight still says which page is selected; one own texture below the
-- page number shows the idle or the selected art accordingly.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local pages = {}
M.pageButtons = pages

local TEXTURES = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\"
pages.idlePath = TEXTURES .. "page-button"
pages.selectedPath = TEXTURES .. "page-button-selected"
pages.artScale = 128 / 126   -- tools/make_mobile_page_buttons.py margin
-- 1-3: the client's pages 2-4; 4: own page 1 (tap mode, pages.FirstButton);
-- 5-6: the client's pages 5 and 6, each shown only when turned on in the
-- stick's Edit Mode panel (user request 2026-12-09). The client builds them
-- hidden with the same hold scripts as 2-4 (ActionBarPageButton_OnTouch;
-- unrealUI probe on the emulator 2026-12-09), so hold and tap mode work the
-- same. Pages 5-6 hold slots 41-60 (hudextra.lua PageSlot).
pages.names = {
  "ActionBarPageButton2", "ActionBarPageButton3", "ActionBarPageButton4",
  "UnrealUIMobilePageOne", "ActionBarPageButton5", "ActionBarPageButton6",
}
pages.numbers = { 2, 3, 4, 1, 5, 6 }   -- the page of each name
pages.extra = { 5, 6 }
-- Names and setting keys built once: the driver reads them every frame.
pages.extraNames = { [5] = "ActionBarPageButton5", [6] = "ActionBarPageButton6" }
pages.extraKeys = { [5] = "show5", [6] = "show6" }
pages.period = 0.25
-- How long page 2 has to stay visible before own page 1 shows.
pages.showDelay = 0.25
pages.backdropPeriod = 2
pages.state = {}

-- Arc around the movement stick (user layout 2026-12-01): same distance for
-- every button, page 2 level with the stick's centre (shortest slide), 3 and
-- 4 going up, page 1 below at the same step. 24 degrees (user request
-- 2026-12-04; was 35) also keeps page 1 above the stick art's bottom. Pages
-- 5 and 6 carry on upwards at the same step. Angles in degrees, 0 = right,
-- counter-clockwise. Sizes and gap are shares of the stick's width, so they
-- follow its size.
pages.angles = { 0, 24, 48, -24, 72, 96 }
-- Without page 1 (hold mode) pages 2-6 slide down one step into its slot
-- (user request 2026-12-09): the arc stays low, clear of the chat.
pages.step = 24
-- Whole-arc turn in degrees from the stick's Edit Mode panel (user request
-- 2026-12-09), positive turns it up.
pages.turnMin, pages.turnMax = -60, 60
pages.sizeShare = 0.32      -- button width (user request 2026-12-01; was 0.40)
pages.gapShare = 0.15       -- stick rim to button rim
-- Under the chat (mobile/chat.lua, also LOW but a higher level): at their
-- native layer the buttons drew over its text (user screenshot 2026-12-21).
-- Still over the nameplates, which are in BACKGROUND.
pages.strata, pages.level = "LOW", 0

local function Locked()
  if type(InCombatLockdown) ~= "function" then return false end
  local ok, locked = pcall(InCombatLockdown)
  return ok and locked and true or false
end

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Call(object, method, a, b, c, d, e)
  local fn = object and M.Method(object, method)
  if not fn then return false end
  local ok, r1, r2, r3, r4, r5 = pcall(fn, object, a, b, c, d, e)
  if ok then return true, r1, r2, r3, r4, r5 end
  return false
end

-- Off unless turned on.
function pages.TapMode()
  return type(UnrealUIMobileDB) == "table"
    and type(UnrealUIMobileDB.spellPages) == "table"
    and UnrealUIMobileDB.spellPages.tap == true
end

function pages.Select(page)
  if type(ChangeActionBarPage) ~= "function" then return end
  -- Documented client contract: set the Lua page before notifying the UI.
  CURRENT_ACTIONBAR_PAGE = page
  ChangeActionBarPage()
end

-- A tap keeps its page: the setting, or while something is being placed on the
-- bar (barpicker.lua), where a held page cannot be tapped into.
function pages.Latched()
  return pages.picking or pages.TapMode()
end

-- Without the setting the page from before the placing comes back.
function pages.SetPicking(on)
  on = on and true or false
  if on == (pages.picking or false) then return end
  pages.picking = on
  local now = tonumber(CURRENT_ACTIONBAR_PAGE) or 1
  if on then
    pages.pickFrom = now
  elseif not pages.TapMode() and now ~= pages.pickFrom then
    pages.Select(pages.pickFrom)
  end
  -- Page 1 comes or goes: the arc moves at once (pages.Angle).
  pages.settleUntil = GetTime() + pages.settle
end

function pages.Config()
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  if type(UnrealUIMobileDB.spellPages) ~= "table" then UnrealUIMobileDB.spellPages = {} end
  return UnrealUIMobileDB.spellPages
end

function pages.SetTapMode(enabled)
  pages.Config().tap = enabled and true or false
  pages.Select(1)
  pages.settleUntil = GetTime() + pages.settle
  -- Page 1 comes or goes: the arc moves (pages.Angle).
  local arc = M.hudArc
  if arc and arc.StickOutline then arc.StickOutline() end
end

-- Page 5 / 6 beside the stick: off unless turned on.
function pages.ExtraOn(page)
  return type(UnrealUIMobileDB) == "table"
    and type(UnrealUIMobileDB.spellPages) == "table"
    and UnrealUIMobileDB.spellPages[pages.extraKeys[page] or ("show" .. page)] == true
end

function pages.SetExtra(page, on)
  pages.Config()["show" .. page] = on and true or false
  -- A page shown when its button goes is let go of.
  if not on and (tonumber(CURRENT_ACTIONBAR_PAGE) or 1) == page then pages.Select(1) end
  pages.settleUntil = GetTime() + pages.settle
  local arc = M.hudArc
  if arc and arc.StickOutline then arc.StickOutline() end
end

-- Whether arc button `n` (pages.names) is in use: the client's 2-4 always,
-- own page 1 while taps keep the page, once made, pages 5-6 while turned on.
function pages.InArc(n)
  if n <= 3 then return true end
  if n == 4 then return pages.first ~= nil and pages.Latched() end
  return pages.ExtraOn(n) or false   -- names 5 and 6 are pages 5 and 6
end

function pages.Turn()
  local turn = type(UnrealUIMobileDB) == "table"
    and type(UnrealUIMobileDB.spellPages) == "table"
    and tonumber(UnrealUIMobileDB.spellPages.angle) or 0
  if turn < pages.turnMin then turn = pages.turnMin end
  if turn > pages.turnMax then turn = pages.turnMax end
  return turn
end

-- `preview` while the slider moves: only the buttons follow (pages.previewTurn);
-- the saved turn, and with it the stick's Edit Mode anchor (pages.Reach),
-- change on release (user request 2026-12-09). Stores the turn that keeps
-- every button on screen (pages.FitTurn) and returns it, so the slider can
-- snap to it.
function pages.SetTurn(turn, preview)
  turn = pages.FitTurn(tonumber(turn) or 0)
  pages.settleUntil = GetTime() + pages.settle
  if preview then
    pages.previewTurn = turn
    return turn
  end
  pages.previewTurn = nil
  pages.Config().angle = turn ~= 0 and turn or nil
  pages.turnNow = turn
  local arc = M.hudArc
  if arc and arc.StickOutline then arc.StickOutline() end
  return turn
end

-- Angle of arc button `n` before the turn: one step lower for 2-6 while
-- page 1 is not shown.
function pages.BaseAngle(n)
  local angle = pages.angles[n]
  if n ~= 4 and not pages.InArc(4) then angle = angle - pages.step end
  return angle
end

-- Whether every button in use stays inside UIParent at `turn` (UIParent
-- units, origin bottom left, like stick.Geometry).
function pages.Fits(turn, sx, sy, radius, size, w, h)
  local half, n = size / 2, nil
  for n = 1, table.getn(pages.angles) do
    if pages.InArc(n) then
      local rad = math.rad(pages.BaseAngle(n) + turn)
      local x = sx + radius * math.cos(rad)
      local y = sy + radius * math.sin(rad)
      if x - half < 0 or x + half > w or y - half < 0 or y + half > h then
        return false
      end
    end
  end
  return true
end

-- The player's turn, eased back towards 0 one degree at a time until every
-- button is on screen (user request 2026-12-09). Unchanged before the stick
-- exists; 0 when even that does not fit (the default layout stays as it was).
function pages.FitTurn(want)
  want = math.floor((want or pages.Turn()) + 0.5)
  local stick = M.moveStick
  if not stick or not stick.Geometry then return want end
  local sx, sy, sw, outer = stick.Geometry()
  local _, w = Call(UIParent, "GetWidth")
  local _, h = Call(UIParent, "GetHeight")
  w, h = tonumber(w), tonumber(h)
  if not sx or not sw or sw <= 0 or not w or not h then return want end
  local size = sw * pages.sizeShare
  local radius = outer / 2 + sw * pages.gapShare + size / 2
  local turn, dir = want, want > 0 and -1 or 1
  while turn ~= 0 and not pages.Fits(turn, sx, sy, radius, size, w, h) do
    turn = turn + dir
  end
  return turn
end

-- Angle of arc button `n`: its base angle turned by the fitted saved setting
-- (pages.turnNow, refreshed by the driver before each placement). `live`
-- (placement only) takes the slider's turn while it moves.
function pages.Angle(n, live)
  local turn = live and pages.previewTurn or pages.turnNow or pages.FitTurn()
  return pages.BaseAngle(n) + turn
end

-- The client pages on touch natively: Lua scripts set on the page buttons
-- never run (unrealUI diag via adb 2026-12-03). In tap mode an own
-- mouse-enabled Button covers each page button and takes the tap instead.
-- The cover exists hidden otherwise: shown, even mouse-disabled, it cuts the
-- client's native hold (OnMouseUp ~0.4 s after the press).
function pages.BindTap(button, page)
  local cover = CreateFrame("Button", nil, button)
  cover:SetAllPoints(button)
  cover:SetFrameLevel(button:GetFrameLevel() + 5)
  cover:SetScript("OnClick", function() pages.Select(page) end)
  cover:EnableMouse(false)
  cover:Hide()
  return cover
end

-- Turns the covers on or off with tap mode.
function pages.SyncCovers()
  local tap = pages.Latched() and not pages.editing and true or false
  if tap == pages.coversOn then return end
  pages.coversOn = tap
  local name, st
  for name, st in pairs(pages.state) do
    if st.cover then
      -- Hidden, not just mouse-disabled: a mouse-disabled cover still ended the
      -- client's native page hold after ~0.4 s (emulator 2026-12-06).
      st.cover:EnableMouse(tap)
      if tap then st.cover:Show() else st.cover:Hide() end
    end
  end
end

-- In Edit Mode a finger here drags the stick's anchor (movestick.lua).
pages.editing = false
function pages.EditMouse()
  local stick = M.moveStick
  local editing = stick and stick.Editing and stick.Editing() or false
  if editing == pages.editing or Locked() then return end
  pages.editing = editing
  local n
  for n = 1, table.getn(pages.names) do
    Call(Global(pages.names[n]), "EnableMouse", not editing)
  end
end

function pages.FirstButton()
  if pages.first or not pages.Latched() then return end
  local button = CreateFrame("Button", "UnrealUIMobilePageOne", UIParent)
  button:SetWidth(57)
  button:SetHeight(57)
  button:SetFrameStrata(pages.strata)
  button:EnableMouse(true)
  local label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  label:SetPoint("CENTER", button, "CENTER", 0, 0)
  label:SetText("1")
  label:SetTextColor(1, 1, 1)   -- white like the client's page numbers
  button:SetScript("OnClick", function() pages.Select(1) end)
  pages.first = button
end

function pages.Fade(region)
  local _, alpha = Call(region, "GetAlpha")
  if tonumber(alpha) ~= 0 then Call(region, "SetAlpha", 0) end
end

function pages.Layer(frame, level)
  local _, strata = Call(frame, "GetFrameStrata")
  if strata and strata ~= pages.strata then Call(frame, "SetFrameStrata", pages.strata) end
  local _, own = Call(frame, "GetFrameLevel")
  if tonumber(own) and tonumber(own) ~= level then Call(frame, "SetFrameLevel", level) end
end

-- `reassert` also redoes what the client could undo: native layer, alpha and size.
-- Runs every frame (the selected page shows at once): the button, its
-- highlight and its page are looked up once.
function pages.Style(name, reassert)
  local st = pages.state[name]
  local button = st and st.button or Global(name)
  if not button then return end
  if not st then
    local art = button:CreateTexture(nil, "BORDER")
    art:SetPoint("CENTER", button, "CENTER", 0, 0)
    st = { art = art, button = button }
    pages.state[name] = st
    local _, _, number = string.find(name, "ActionBarPageButton(%d+)")
    local page = tonumber(number)
    st.page = page or 1
    st.own = not page   -- own page 1: no client highlight to read
    if page then
      st.cover = pages.BindTap(button, page)
      pages.coversOn = nil
    end
    reassert = true
  end

  local highlight = st.highlight
  if highlight == nil then
    highlight = Global(name .. "Highlight") or false   -- page 1 has none
    st.highlight = highlight
  end
  if reassert then
    -- Written only when the client brought them back, the backdrop (not
    -- readable) once per backdropPeriod: each write makes it redo its layout.
    local now = GetTime()
    if now >= (st.backdropAt or 0) then
      st.backdropAt = now + pages.backdropPeriod
      Call(button, "SetBackdrop", nil)
    end
    if not Locked() then
      pages.Layer(button, pages.level)
      -- The tap cover stays over its own button.
      if st.cover then pages.Layer(st.cover, pages.level + 1) end
    end
    pages.Fade(Global(name .. "Border"))
    pages.Fade(highlight)
    -- The client lays out pages 2-4 only (HUD_SetPageButtonSize gives their
    -- number its font): 5-6 kept the default yellow. Same font and white.
    if st.page >= 5 then
      local text = Global(name .. "Text")
      local _, font = Call(Global("ActionBarPageButton2Text"), "GetFontObject")
      font = font or Global("MobileFontTab")
      -- Exact arguments: trailing nils blank the text on this client.
      if text and font then pcall(text.SetFontObject, text, font) end
      if text then pcall(text.SetTextColor, text, 1, 1, 1) end
    end
    local ok, size = Call(button, "GetWidth")
    size = ok and tonumber(size) or nil
    if size and size > 0 and size ~= st.size then
      st.size = size
      st.art:SetWidth(size * pages.artScale)
      st.art:SetHeight(size * pages.artScale)
    end
  end

  local _, shown
  if pages.Latched() or st.own then
    shown = (tonumber(CURRENT_ACTIONBAR_PAGE) or 1) == st.page
  else
    _, shown = Call(highlight, "IsShown")
  end
  local path = shown and shown ~= 0 and pages.selectedPath or pages.idlePath
  if path ~= st.path then
    st.path = path
    st.art:SetTexture(path)
  end
end

function pages.Off()
  local arc = M.hudArc
  return arc and arc.PagesOff and arc.PagesOff() and true or false
end

-- Scales button `n` (pages.names) to its size and centres it on the arc,
-- in UIParent units converted to its own (SetPoint offsets are in the
-- anchored frame's units). Skipped until the stick exists, and in combat.
function pages.Place(n)
  local button = Global(pages.names[n])
  local stick = M.moveStick
  if not button or not stick or not stick.Geometry then return end
  if Locked() and not (M.gamepadBar and M.gamepadBar.movesHud) then return end
  local sx, sy, sw, outer = stick.Geometry()
  if not sx or not sw or sw <= 0 then return end
  local _, uiEff = Call(UIParent, "GetEffectiveScale")
  local _, width = Call(button, "GetWidth")
  local _, scale = Call(button, "GetScale")
  local _, eff = Call(button, "GetEffectiveScale")
  uiEff, width, scale, eff = tonumber(uiEff), tonumber(width), tonumber(scale), tonumber(eff)
  if not uiEff or not width or not scale or not eff or width <= 0 or scale <= 0 then return end

  local size = sw * pages.sizeShare
  local want = size * uiEff / (width * eff / scale)
  if math.abs(scale - want) > 0.001 then
    Call(button, "SetScale", want)
    eff = eff / scale * want
  end

  local radius = outer / 2 + sw * pages.gapShare + size / 2
  local rad = math.rad(pages.Angle(n, true))
  local r = eff / uiEff
  local ox = (sx + radius * math.cos(rad)) / r
  local oy = (sy + radius * math.sin(rad)) / r
  -- With a controller the gamepad bar has its own page numbers. Free mode's
  -- "Page buttons" off (hudarc.lua) sends them away the same way.
  if (M.gamepadBar and M.gamepadBar.active) or pages.Off() then ox = ox - 4000 / r end
  local ok, point, rel, relPoint, px, py = Call(button, "GetPoint", 1)
  if ok and point == "CENTER" and rel == UIParent and relPoint == "BOTTOMLEFT"
    and math.abs((px or 0) - ox) < 0.5 and math.abs((py or 0) - oy) < 0.5 then
    return
  end
  Call(button, "ClearAllPoints")
  Call(button, "SetPoint", "CENTER", UIParent, "BOTTOMLEFT", ox, oy)
end

-- The arc from the stick's centre: its right, bottom and top edges.
function pages.Reach(sw, outer)
  local size = sw * pages.sizeShare
  local radius = outer / 2 + sw * pages.gapShare + size / 2
  local right, bottom, top
  local n
  for n = 1, table.getn(pages.angles) do
    if pages.InArc(n) then
      local rad = math.rad(pages.Angle(n))
      local x = radius * math.cos(rad) + size / 2
      local y = radius * math.sin(rad)
      if not right or x > right then right = x end
      if not bottom or y - size / 2 < bottom then bottom = y - size / 2 end
      if not top or y + size / 2 > top then top = y + size / 2 end
    end
  end
  return right, bottom, top
end

-- Shared with mobile/chat.lua: the highest top edge of the arc's buttons in
-- UIParent units, or nil before the stick exists. Taken from the stick's
-- default height and size: the chat is only ever raised (chat.lua), so it must
-- not follow a stick moved or scaled in Edit Mode.
function pages.Top()
  -- The arc moved for a placing only: the chat, once raised, would stay there.
  if pages.picking then return nil end
  local stick = M.moveStick
  if not stick or not stick.Geometry then return nil end
  local _, sy, sw, outer = stick.Geometry()
  if not sy or not sw or sw <= 0 then return nil end
  local _, _, top = pages.Reach(sw, outer)
  return (stick.homeY or sy) + top / (stick.factor or 1)
end

local driver = CreateFrame("Frame", nil, UIParent)
local elapsed = pages.period   -- first frame places and styles at once
local lastTick

-- For `settle` seconds after load, entering the world or a scale change the
-- buttons are placed every frame, so they follow the stick's move at once
-- instead of showing at the client's spot first.
pages.settle = 3
pages.settleUntil = GetTime() + pages.settle

local function Watch(event)
  pcall(driver.RegisterEvent, driver, event)
end
Watch("PLAYER_ENTERING_WORLD")
Watch("PLAYER_REGEN_ENABLED")
Watch("UI_SCALE_CHANGED")
Watch("DISPLAY_SIZE_CHANGED")
driver:SetScript("OnEvent", function()
  pages.settleUntil = GetTime() + pages.settle
end)

-- The selected page is read every frame so a tap shows at once.
driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if lastTick then elapsed = elapsed + (now - lastTick) end
  lastTick = now
  local reassert = elapsed >= pages.period
  if reassert then elapsed = 0 end
  pages.EditMouse()
  -- Set in a loading event of a reload, where GetTime() reads 0 (knowledge.json
  -- / api.gettime_zero_at_entering_world): the settling starts now.
  if pages.settleUntil <= pages.settle then pages.settleUntil = now + pages.settle end
  local place = reassert or pages.editing or now < pages.settleUntil
  pages.FirstButton()
  -- Own buttons show with the client's page buttons (Page 2 visible).
  local _, visible = Call(Global("ActionBarPageButton2"), "IsVisible")
  local open = visible and visible ~= 0
    and not (M.gamepadBar and M.gamepadBar.active) and not pages.Off()
  if pages.first then
    local want = open and pages.Latched() and true or false
    -- A window that hides the HUD can see it come back for single frames;
    -- page 1 sits outside the client's HUD and blinked with each of them.
    -- Hidden at once, shown only after a steady stretch.
    if not want then
      pages.openSince = nil
    else
      pages.openSince = pages.openSince or now
      want = now - pages.openSince >= pages.showDelay
    end
    if want ~= pages.firstShown or reassert then
      pages.firstShown = want
      if want then pages.first:Show() else pages.first:Hide() end
    end
  end
  -- The client's pages 5-6 follow their switches (shown inside the hidden
  -- ActionBarHoldFrame they stay invisible with it).
  local e
  for e = 1, table.getn(pages.extra) do
    local page = pages.extra[e]
    local button = Global(pages.extraNames[page] or ("ActionBarPageButton" .. page))
    local want = pages.ExtraOn(page) and not (M.gamepadBar and M.gamepadBar.active)
      and not pages.Off()
    local _, shown = Call(button, "IsShown")
    shown = shown and shown ~= 0
    if want and not shown then
      Call(button, "Show")
    elseif not want and shown then
      Call(button, "Hide")
    end
  end
  if place then pages.turnNow = pages.FitTurn() end
  local n
  for n = 1, table.getn(pages.names) do
    pages.Style(pages.names[n], reassert)
    if place then pages.Place(n) end
  end
  pages.SyncCovers()
end)
