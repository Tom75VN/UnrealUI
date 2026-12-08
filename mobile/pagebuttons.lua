-- unrealUI :: mobile/pagebuttons.lua
--
-- Mobile client: UnrealUI art for the action bar page buttons beside the
-- movement stick.
--
-- They are the client's ActionBarPageButton2-4 (Frame, parent
-- ActionBarHoldFrame, 57 units) with two textures: <name>Border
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
pages.names = {
  "ActionBarPageButton2", "ActionBarPageButton3", "ActionBarPageButton4",
}
pages.period = 0.25
pages.state = {}

-- Arc around the movement stick (user layout 2026-12-01): same distance for
-- every button, page 2 level with the stick's centre (shortest slide), 3 and
-- 4 going up, page 1 below at the same step. 24 degrees (user request
-- 2026-12-04; was 35) also keeps page 1 above the stick art's bottom. Angles in degrees, 0 = right, counter-clockwise. Sizes and gap
-- are shares of the stick's width, so they follow its size.
pages.angles = { 0, 24, 48 }
pages.sizeShare = 0.32      -- button width (user request 2026-12-01; was 0.40)
pages.gapShare = 0.15       -- stick rim to button rim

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
  if not object or type(object[method]) ~= "function" then return false end
  local ok, r1, r2, r3, r4, r5 = pcall(object[method], object, a, b, c, d, e)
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

function pages.SetTapMode(enabled)
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  if type(UnrealUIMobileDB.spellPages) ~= "table" then UnrealUIMobileDB.spellPages = {} end
  UnrealUIMobileDB.spellPages.tap = enabled and true or false
  pages.Select(1)
  pages.settleUntil = GetTime() + pages.settle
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
  local tap = pages.TapMode() and not pages.editing and true or false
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
  if pages.first or not pages.TapMode() then return end
  local button = CreateFrame("Button", "UnrealUIMobilePageOne", UIParent)
  button:SetWidth(57)
  button:SetHeight(57)
  button:SetFrameStrata("MEDIUM")
  button:EnableMouse(true)
  local label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  label:SetPoint("CENTER", button, "CENTER", 0, 0)
  label:SetText("1")
  label:SetTextColor(1, 1, 1)   -- white like the client's page numbers
  button:SetScript("OnClick", function() pages.Select(1) end)
  pages.first = button
  pages.names[4] = "UnrealUIMobilePageOne"
  pages.angles[4] = -24
end

-- `reassert` also redoes what the client could undo: native alpha and size.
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
    Call(button, "SetBackdrop", nil)
    Call(Global(name .. "Border"), "SetAlpha", 0)
    Call(highlight, "SetAlpha", 0)
    local ok, size = Call(button, "GetWidth")
    size = ok and tonumber(size) or nil
    if size and size > 0 and size ~= st.size then
      st.size = size
      st.art:SetWidth(size * pages.artScale)
      st.art:SetHeight(size * pages.artScale)
    end
  end

  local _, shown
  if pages.TapMode() then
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

-- Scales button `n` (1-3 = pages 2-4) to its size and centres it on the arc,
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
  local rad = math.rad(pages.angles[n])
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
    local rad = math.rad(pages.angles[n])
    local x = radius * math.cos(rad) + size / 2
    local y = radius * math.sin(rad)
    if not right or x > right then right = x end
    if not bottom or y - size / 2 < bottom then bottom = y - size / 2 end
    if not top or y + size / 2 > top then top = y + size / 2 end
  end
  return right, bottom, top
end

-- Shared with mobile/chat.lua: the highest top edge of the arc's buttons in
-- UIParent units, or nil before the stick exists. Taken from the stick's
-- default height and size: the chat is only ever raised (chat.lua), so it must
-- not follow a stick moved or scaled in Edit Mode.
function pages.Top()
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
  local place = reassert or pages.editing or now < pages.settleUntil
  pages.FirstButton()
  if pages.first then
    local _, visible = Call(Global("ActionBarPageButton2"), "IsVisible")
    if pages.TapMode() and visible and visible ~= 0
      and not (M.gamepadBar and M.gamepadBar.active) and not pages.Off() then
      pages.first:Show()
    else
      pages.first:Hide()
    end
  end
  local n
  for n = 1, table.getn(pages.names) do
    pages.Style(pages.names[n], reassert)
    if place then pages.Place(n) end
  end
  pages.SyncCovers()
end)
