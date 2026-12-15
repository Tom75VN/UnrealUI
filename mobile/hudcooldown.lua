-- unrealUI :: mobile/hudcooldown.lua
--
-- Mobile client: radial cooldown wipe on the round HUD spell buttons (user
-- request 2026-12-07: Stealth's cooldown was not seen after leaving it), the
-- stance menu and the pet buttons.
--
-- The native cooldown Model draws nothing an addon can rely on
-- (cooldown.model_swipe_not_rendered), and core/style.lua's square wipe would
-- show past the round icon. So every step of the wipe is a cell of a baked
-- sheet (tools/make_mobile_cooldown_wipe.py), already round or square: one
-- texture per button, and a step only changes its texture coordinates. It was
-- up to 32 textures per button, moved and resized 20 times a second on every
-- button during the global cooldown. Built on a button's first cooldown only.
--
-- State is polled, not only read on events: the HUD swaps ActionButton1-8 for
-- BonusActionButton1-8 when a stance ends, with the cooldown already running.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local cd = { state = {}, period = 0.05, scanPeriod = 0.25 }
M.hudCooldown = cd

local TEXTURES = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\"
cd.roundPath = TEXTURES .. "cooldown-wipe-round"
cd.squarePath = TEXTURES .. "cooldown-wipe-square"
cd.columns, cd.rows = 16, 8
cd.cells = cd.columns * cd.rows
-- Half a texel of the 64-unit cell, so no neighbour cell bleeds in.
cd.trimX, cd.trimY = 0.5 / 1024, 0.5 / 512
cd.color = { 0, 0, 0, 0.6 }
-- The global cooldown is shown too (user request 2026-12-07), as desktop's
-- GCD wipe; only its countdown number is left out (hudextra.lua).

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Call(object, method, a, b)
  local fn = object and M.Method(object, method)
  if not fn then return false end
  local ok, r1, r2 = pcall(fn, object, a, b)
  if ok then return true, r1, r2 end
  return false
end

-- Stance menu buttons (petbar.lua rounds them the same way); their
-- cooldown is the form's, not an action slot's (user request 2026-12-07).
cd.stancePrefix = "ShapeshiftButton"
cd.stanceCount = 10
cd.stance = {}
local i
for i = 1, cd.stanceCount do cd.stance[cd.stancePrefix .. i] = i end

-- Pet buttons (petbar.lua rounds them too); the client's square wipe showed
-- over them (user screenshot 2026-12-12). Cooldown from the pet's own slot.
cd.petPrefix = "PetActionButton"
cd.petCount = 10
cd.pet = {}
for i = 1, cd.petCount do cd.pet[cd.petPrefix .. i] = i end

-- The stance menu button (petbar.lua's round toggle, user screenshot
-- 2026-12-09: Stealth's cooldown missing on it): the form it shows, its round
-- state (pet.stanceToggleState) and the art frame its icon is drawn on.
function cd.ToggleName()
  local pet = M.petBar
  return pet and pet.stanceToggleName
end

-- Round state of a button: roundbuttons.lua's, or the stance toggle's.
function cd.Icon(name)
  local round = M.roundButtons
  local st = round and round.state[name]
  if st then return st end
  local pet = M.petBar
  if pet and name == cd.ToggleName() then
    local tst = pet.stanceToggleState
    if tst and tst.frame == Global(name) then return tst end
  end
  return nil
end

-- Start and duration of the button's action, or nil without a cooldown.
function cd.Read(button, name)
  local ok, start, duration, enable
  local form = cd.stance[name]
  local petSlot = cd.pet[name]
  if name == cd.ToggleName() then
    local pet = M.petBar
    local _, _, index = pet.StanceToggleIcon()
    form = index
    if not form then return nil end
  end
  if petSlot then
    if type(GetPetActionCooldown) ~= "function" then return nil end
    ok, start, duration, enable = pcall(GetPetActionCooldown, petSlot)
  elseif form then
    if type(GetShapeshiftFormCooldown) ~= "function" then return nil end
    ok, start, duration, enable = pcall(GetShapeshiftFormCooldown, form)
  else
    local round = M.roundButtons
    local slot = round and round.Slot(button)
    if not slot or type(GetActionCooldown) ~= "function" then return nil end
    ok, start, duration, enable = pcall(GetActionCooldown, slot)
  end
  if not ok then return nil end
  start, duration = tonumber(start), tonumber(duration)
  if not start or not duration or start <= 0 or duration <= 0 then return nil end
  if enable == 0 then return nil end
  return start, duration
end

-- Size and look of the round icon's wipe (the sheet's disc ends under the
-- ring), or of the square one of a desktop-style bar button
-- (round.SquareInset): the whole icon rect. Set again only on a change.
function cd.Layout(button, st, round, icon)
  local ok, size = Call(button, "GetWidth")
  size = ok and tonumber(size) or nil
  if not size or size <= 0 then return false end
  local inset = round.SquareInset and round.SquareInset(st.name) or nil
  local scale = round.Scale(button)
  if size == st.size and inset == st.inset and scale == st.scale
    and icon.pass == st.pass then return true end
  st.size, st.inset, st.scale, st.pass = size, inset, scale, icon.pass

  local tex = st.tex
  if not tex then
    -- The toggle's icon is on its art frame, above the button's own regions.
    tex = (st.host or button):CreateTexture(nil, "BORDER")
    tex:SetVertexColor(cd.color[1], cd.color[2], cd.color[3], cd.color[4])
    tex:Hide()
    st.tex = tex
  end
  local path = inset and cd.squarePath or cd.roundPath
  if st.path ~= path then
    st.path = path
    st.cell = nil
    tex:SetTexture(path)
    -- Round: above the icon (BACKGROUND), under the rim (ARTWORK). Square:
    -- above the icon (BORDER), under its ring (OVERLAY).
    tex:SetDrawLayer(inset and "ARTWORK" or "BORDER")
  end
  local side = inset and size - 2 * inset or size * round.iconShare
  st.side = side   -- the countdown number follows it (cd.PlaceText)
  tex:ClearAllPoints()
  tex:SetWidth(side)
  tex:SetHeight(side)
  tex:SetPoint("CENTER", button, "CENTER", 0, 0)
  return true
end

-- Countdown number on the button (user request 2026-12-15), on by default
-- ("Show cooldown timer" in the settings and on the HUD panels of Edit Mode).
-- It replaces the slot 9-10 / extra buttons' own number (hudextra.lua
-- extra.Cooldown), so every button reads the same. The 1.5 s global cooldown
-- shows its wipe only. Text as desktop's action bars (U.FormatTimeShort), but
-- always white (user request 2026-12-15).
cd.textMin = 1.5          -- s: a cooldown this short or shorter has no number
cd.textShare = 0.38       -- font size / icon side (the wipe's, cd.Layout)
cd.textMinSize = 11
cd.textOn = true

function cd.TextConfig()
  local U = UnrealUI
  if not U or not U.db or type(U.ModuleConfig) ~= "function" then return nil end
  return U.ModuleConfig("mobileCooldownText", { enabled = true })
end

function cd.TextEnabled()
  local config = cd.TextConfig()
  if not config then return true end
  return config.enabled ~= false
end

function cd.HideText(st)
  st.textKey = nil
  if st.label then st.label:SetText("") end
end

function cd.SetTextEnabled(on)
  local config = cd.TextConfig()
  if not config then return end
  config.enabled = on and true or false
  cd.textOn = on and true or false
  if not on then
    local _, st
    for _, st in pairs(cd.state) do cd.HideText(st) end
  end
end

-- GameFontHighlight is the template seen working here (hudextra.lua Font).
function cd.Label(button, st)
  local label = (st.host or button):CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  Call(label, "SetJustifyH", "CENTER")
  Call(label, "SetJustifyV", "MIDDLE")
  label:SetTextColor(1, 1, 1, 1)   -- always white, at every time left
  st.label = label
  return label
end

-- The number sits in a box the size of the icon (the wipe's), centred on the
-- button, justified middle both ways: it stays on the icon's centre whatever
-- the slot size, and the font follows the size. Set again only on a change.
function cd.PlaceText(button, st, label)
  local side = st.side or (st.size and st.size * 0.85) or 58
  if side == st.textSide and st.fontSize then return end
  local size = math.max(cd.textMinSize, math.floor(side * cd.textShare))
  local ok, path = Call(label, "GetFont")
  if not (ok and path) then return end
  Call(label, "SetFont", path, size, "OUTLINE")
  st.fontSize, st.textSide = size, side
  label:ClearAllPoints()
  label:SetPoint("CENTER", button, "CENTER", 0, 0)
  label:SetWidth(side)
  label:SetHeight(side)
end

function cd.DrawText(button, st, remaining)
  if not cd.textOn or st.duration <= cd.textMin then
    if st.textKey then cd.HideText(st) end
    return
  end
  local key
  if remaining <= 5 then key = -math.floor(remaining * 10) - 1
  else key = math.floor(remaining + 0.5) end
  local U = UnrealUI
  if not U or type(U.FormatTimeShort) ~= "function" then return end
  local label = st.label
  if key == st.textKey and label and (st.side or 0) == (st.textSide or 0) then return end
  label = label or cd.Label(button, st)
  cd.PlaceText(button, st, label)
  if key == st.textKey then return end
  local text = U.FormatTimeShort(remaining)
  label:SetText(text)
  st.textKey = key
end

function cd.Hide(st)
  if st.textKey then cd.HideText(st) end
  if not st.drawn then return end
  st.drawn = false
  st.tex:Hide()
end

-- Draws the wipe for `progress` (0 = all dark, 1 = clear).
function cd.Draw(button, st, round, progress)
  local roundSt = cd.Icon(st.name)
  if not roundSt or not cd.Layout(button, st, round, roundSt) then return end
  local cell = math.floor(progress * cd.cells)
  if cell ~= st.cell then
    st.cell = cell
    local row = math.floor(cell / cd.columns)
    local column = cell - row * cd.columns
    st.tex:SetTexCoord(column / cd.columns + cd.trimX, (column + 1) / cd.columns - cd.trimX,
      row / cd.rows + cd.trimY, (row + 1) / cd.rows - cd.trimY)
  end
  if not st.drawn then
    st.drawn = true
    st.tex:Show()
  end
end

-- The client's own cooldown frame ("<button>Cooldown", a Model) still draws a
-- square dark wipe over the round icon on some devices (user screenshot
-- 2026-12-09), on top of this file's radial wipe. It is kept hidden and
-- transparent; the client re-Shows it on every cooldown update, so Show is
-- hooked too. Only this file draws a cooldown on the round HUD buttons.
cd.native = {}

function cd.Suppress(name)
  if cd.native[name] then return end
  local frame = Global(name .. "Cooldown")
  if not frame then return end
  cd.native[name] = true
  local function hide()
    Call(frame, "SetAlpha", 0)
    Call(frame, "Hide")
  end
  hide()
  if type(hooksecurefunc) == "function" then
    pcall(hooksecurefunc, frame, "Show", hide)
  end
end

function cd.ScanOne(round, name)
  local button = Global(name)
  local st = cd.state[name]
  cd.Suppress(name)
  local _, visible = Call(button, "IsVisible")
  local start, duration
  local icon = cd.Icon(name)
  if visible and icon then start, duration = cd.Read(button, name) end
  if start then
    if not st then
      st = { name = name, host = icon.art }
      cd.state[name] = st
    end
    st.button, st.start, st.duration = button, start, duration
  elseif st and st.start then
    st.start = nil
    cd.Hide(st)
  end
end

-- Every rounded HUD button: ActionButton / BonusActionButton 1-10, the
-- addon's slot 9-10 buttons (hudextra.lua adds them to round.index), the
-- stance menu and the pet buttons.
function cd.Scan(round)
  local name
  cd.textOn = cd.TextEnabled()
  for name in pairs(round.index) do cd.ScanOne(round, name) end
  for name in pairs(cd.stance) do cd.ScanOne(round, name) end
  for name in pairs(cd.pet) do cd.ScanOne(round, name) end
  name = cd.ToggleName()
  if name and Global(name) then cd.ScanOne(round, name) end
end

function cd.Tick(round)
  local now = GetTime()
  local _, st
  for _, st in pairs(cd.state) do
    if st.start then
      local progress = (now - st.start) / st.duration
      if progress >= 1 or progress < 0 then
        st.start = nil
        cd.Hide(st)
      else
        cd.Draw(st.button, st, round, progress)
        cd.DrawText(st.button, st, st.start + st.duration - now)
      end
    end
  end
end

local driver = CreateFrame("Frame", nil, UIParent)
local lastTick
local elapsed, scanElapsed = 0, 0
local dirty = true

local events = { "ACTIONBAR_UPDATE_COOLDOWN", "ACTIONBAR_SLOT_CHANGED",
  "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR", "PLAYER_ENTERING_WORLD",
  "UPDATE_SHAPESHIFT_FORMS", "PET_BAR_UPDATE", "PET_BAR_UPDATE_COOLDOWN" }
local _, ev
for _, ev in ipairs(events) do
  pcall(driver.RegisterEvent, driver, ev)
end
driver:SetScript("OnEvent", function() dirty = true end)

driver:SetScript("OnUpdate", function()
  local now = GetTime()
  local delta = lastTick and (now - lastTick) or 0
  lastTick = now
  elapsed = elapsed + delta
  scanElapsed = scanElapsed + delta
  if elapsed < cd.period then return end
  elapsed = 0
  local round = M.roundButtons
  if not round then return end
  if dirty or scanElapsed >= cd.scanPeriod then
    dirty = false
    scanElapsed = 0
    cd.Scan(round)
  end
  cd.Tick(round)
end)
