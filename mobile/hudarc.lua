-- unrealUI :: mobile/hudarc.lua
--
-- Mobile client: places the HUD spell buttons (ActionButton1-8) in a fan
-- around a larger ActionButton1, bottom-right (user mock-up 2026-12-01).
--
-- Every size and offset below is in UIParent units, measured from the
-- mock-up (screen 768 high): ActionButton1's centre sits at a fixed offset
-- from the screen's bottom-right corner, the others on two rings around it
-- (user layout 2026-12-01, sizes 1 : 0.7 : 0.55): 2-4 medium on the inner
-- ring, 5-10 small on the outer ring, clockwise from bottom-left, 9-10 (held
-- pages only) last, so the most used slots sit nearest the thumb and every
-- page keeps the same positions. Each button is scaled so its width matches, and its
-- anchor offsets are converted to its own units (SetPoint offsets are in the
-- anchored frame's units) from the effective-scale ratio.
--
-- The client lays the arc out itself and may do it again, so the layout is
-- checked on every button update and twice a second. Never moved in combat
-- (InCombatLockdown exists on this client).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local arc = {}
M.hudArc = arc

-- Visible disc = 0.846 of the button (roundbuttons iconShare).
arc.bigSize = 164           -- disc ~139
arc.mediumSize = 116        -- disc ~98
arc.smallSize = 92          -- disc ~78
arc.medium = { [2] = true, [3] = true, [4] = true }
-- Big centre from screen bottom-right; 31 further left than the mock-up so a
-- medium target fits on its right.
arc.bigX, arc.bigY = -200, 147
-- Centres from the big centre. Inner ring radius 155 at 45 degree steps,
-- outer ring radius 273 at 22 degree steps: discs at least ~20 apart.
arc.offsets = {
  [2] = { -155,   0 },
  [3] = { -110, 110 },
  [4] = {    0, 155 },
  [5] = { -269, -47 },
  [6] = { -267,  57 },
  [7] = { -226, 153 },
  [8] = { -153, 226 },
  -- The client shows 9-10 only while page 2-4 is held (user screenshot
  -- 2026-12-01); on page 1 hudextra.lua's buttons take these places.
  [9]  = {  -57, 267 },
  [10] = {   47, 269 },
}
arc.last = 10               -- highest ActionButton placed
arc.period = 0.5

-- Target and jump, right of the big button (user request 2026-12-01). Target
-- is pressed about as often as a rotation spell: medium size, right beside
-- the big button. Jump below it. Centres from the big centre; a button with
-- no nativeSize keeps its own size.
arc.native = {
  NearestTargetButton = { 130, 40 },
  JumpButton = { 128, -67 },
}
arc.nativeSize = { NearestTargetButton = arc.mediumSize }
-- Holding one moves it (quickmove.lua); the place is saved under this key.
arc.moveKey = "hud:"

-- Soft dark crescent behind both rings of spells (user choice 2026-12-01).
-- Drawn by tools/make_mobile_hud_arc.py, which prints the size and centre
-- (from the big centre, same units as bigSize) below: adjust its OUTER table
-- and rerun it when offsets change.
-- The client draws the HUD buttons ~1.47x larger than plain UIParent units
-- say (in-game screenshot 2026-12-01; not visible through
-- GetEffectiveScale), so the art is a sibling of ActionButton1 with its
-- scale, anchored to it and sized from its width, never in UIParent units.
arc.artPath = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\ability-wheel-arc"
arc.artW, arc.artH = 411.0, 411.0
arc.artX, arc.artY = -121.5, 77.5
arc.artAlpha = 0.25

local STRATA_BELOW = {
  LOW = "BACKGROUND", MEDIUM = "LOW", HIGH = "MEDIUM", DIALOG = "HIGH",
  FULLSCREEN = "DIALOG", FULLSCREEN_DIALOG = "FULLSCREEN", TOOLTIP = "FULLSCREEN_DIALOG",
}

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

local function Num(object, method)
  local ok, v = Call(object, method)
  v = ok and tonumber(v) or nil
  if v and v > 0 then return v end
  return nil
end

local function Locked()
  if type(InCombatLockdown) ~= "function" then return false end
  local ok, locked = pcall(InCombatLockdown)
  return ok and locked and true or false
end

local function Near(a, b, tol)
  a = tonumber(a)
  b = tonumber(b)
  if not a or not b then return false end
  return math.abs(a - b) < (tol or 0.5)
end

-- With a controller the gamepad bar (gamepadbar.lua) replaces the arc.
arc.away = 4000   -- UIParent units past the right screen edge
function arc.Replaced()
  return M.gamepadBar and M.gamepadBar.active and true or false
end

-- Scale so the button is `size` UIParent units wide (nil keeps its scale),
-- then centre it at (x, y) UIParent units from the screen's bottom-right corner.
local function Place(button, size, x, y, uiEff, keepPoint)
  -- Moved, not hidden: the client's ActionButtonDown / Up still reach them.
  if arc.Replaced() then x = x + arc.away end
  local width = Num(button, "GetWidth")
  local scale = Num(button, "GetScale")
  local eff = Num(button, "GetEffectiveScale")
  if not width or not scale or not eff then return end

  -- eff / scale is the parent's effective scale.
  local want = size and size * uiEff / (width * eff / scale)
  if want and not Near(scale, want, 0.001) then
    Call(button, "SetScale", want)
    eff = eff / scale * want
  end

  if keepPoint then return end
  local r = eff / uiEff
  local ox, oy = x / r, y / r
  local okN, n = Call(button, "GetNumPoints")
  if okN and n == 1 then
    local ok, point, rel, relPoint, px, py = Call(button, "GetPoint", 1)
    if ok and point == "CENTER" and rel == UIParent and relPoint == "BOTTOMRIGHT"
      and Near(px, ox) and Near(py, oy) then
      return
    end
  end
  Call(button, "ClearAllPoints")
  Call(button, "SetPoint", "CENTER", UIParent, "BOTTOMRIGHT", ox, oy)
end

-- Our own frame (not protected): a sibling of ActionButton1 with its scale,
-- so it is drawn in the buttons' units; kept just under the lowest HUD
-- button and shown only while ActionButton1 is.
function arc.Art(big)
  local art = arc.art
  if not art then
    local _, parent = Call(big, "GetParent")
    art = CreateFrame("Frame", "UnrealUIMobileHudArc", parent or UIParent)
    Call(art, "EnableMouse", false)
    local tex = art:CreateTexture(nil, "BACKGROUND")
    tex:SetTexture(arc.artPath)
    tex:SetAllPoints(art)
    tex:SetAlpha(arc.artAlpha)
    arc.art, arc.tex = art, tex
  end

  -- bigSize arc units = ActionButton1's own width; same scale, same units.
  local width = Num(big, "GetWidth")
  local scale = Num(big, "GetScale")
  if width and scale then
    if not Near(Num(art, "GetScale"), scale, 0.001) then Call(art, "SetScale", scale) end
    local u = width / arc.bigSize
    if not Near(Num(art, "GetWidth"), arc.artW * u) then
      art:SetWidth(arc.artW * u)
      art:SetHeight(arc.artH * u)
      art:ClearAllPoints()
      art:SetPoint("CENTER", big, "CENTER", arc.artX * u, arc.artY * u)
    end
  end

  local _, strata = Call(big, "GetFrameStrata")
  local low
  local i
  for i = 1, 8 do
    local _, lv = Call(Global("ActionButton" .. i), "GetFrameLevel")
    lv = tonumber(lv)
    if lv and (not low or lv < low) then low = lv end
  end
  if strata then
    local level = 0
    if low and low > 1 then
      level = low - 1
    else
      strata = STRATA_BELOW[strata] or strata
    end
    local _, curStrata = Call(art, "GetFrameStrata")
    if curStrata ~= strata then Call(art, "SetFrameStrata", strata) end
    local _, curLevel = Call(art, "GetFrameLevel")
    if curLevel ~= level then Call(art, "SetFrameLevel", level) end
  end

  local _, visible = Call(big, "IsVisible")
  if visible and not arc.Replaced() then
    if not art:IsShown() then art:Show() end
  elseif art:IsShown() then
    art:Hide()
  end
end

-- Page held through the bar page buttons (2-4), else 1.
function arc.Page()
  if type(GetActionBarPage) == "function" then
    local ok, page = pcall(GetActionBarPage)
    if ok and tonumber(page) then return tonumber(page) end
  end
  return tonumber(CURRENT_ACTIONBAR_PAGE) or 1
end

-- The client hides target and jump while page 2-4 is held (user screenshot
-- 2026-12-01; whether by Hide or alpha is not known, both are undone). They
-- stay while the HUD shows (user request 2026-12-01). Page 1 is left to the
-- client.
function arc.KeepNative(name)
  if arc.Page() <= 1 or Locked() then return end
  -- The full screen chat (chat.lua) keeps them invisible.
  if M.chat and M.chat.full then return end
  local _, visible = Call(Global("ActionButton1"), "IsVisible")
  if not visible then return end
  local button = Global(name)
  local _, shown = Call(button, "IsShown")
  if not shown then Call(button, "Show") end
  local _, alpha = Call(button, "GetAlpha")
  if tonumber(alpha) and tonumber(alpha) < 0.01 then Call(button, "SetAlpha", 1) end
end

-- OnHide re-shows at once, not on the next half-second tick.
function arc.HookNative(name)
  arc.nativeHooked = arc.nativeHooked or {}
  if arc.nativeHooked[name] then return end
  local button = Global(name)
  if not button or type(button.HookScript) ~= "function" then return end
  arc.nativeHooked[name] = true
  Call(button, "HookScript", "OnHide", function() arc.KeepNative(name) end)
end

-- In a stance the client shows BonusActionButton1-8 and keeps ActionButton1-8
-- at alpha 0 (warrior, emulator diag 2026-12-03). Both sets go on the same
-- arc, so each bonus button is kept just above its ActionButton: an
-- invisible ActionButton on top would take the tap. A hidden bonus button
-- takes no tap, so outside a stance the ActionButtons get it.
arc.prefixes = { "ActionButton", "BonusActionButton" }

function arc.Lift()
  local i
  for i = 1, arc.last do
    local under = Global("ActionButton" .. i)
    local over = Global("BonusActionButton" .. i)
    if under and over then
      local _, strata = Call(under, "GetFrameStrata")
      local _, own = Call(over, "GetFrameStrata")
      if strata and own ~= strata then Call(over, "SetFrameStrata", strata) end
      local _, low = Call(under, "GetFrameLevel")
      local _, level = Call(over, "GetFrameLevel")
      low, level = tonumber(low), tonumber(level)
      if low and (not level or level <= low) then
        Call(over, "SetFrameLevel", low + 1)
      end
    end
  end
end

local function ApplyAll()
  local big = Global("ActionButton1")
  if not big then return end
  arc.Art(big)
  local name
  for name in pairs(arc.native) do
    arc.HookNative(name)
    arc.KeepNative(name)
  end
  if Locked() and not (M.gamepadBar and M.gamepadBar.movesHud) then return end
  local uiEff = Num(UIParent, "GetEffectiveScale")
  if not uiEff then return end
  local i, p
  for p = 1, table.getn(arc.prefixes) do
    local prefix = arc.prefixes[p]
    Place(Global(prefix .. "1"), arc.bigSize, arc.bigX, arc.bigY, uiEff)
    for i = 2, arc.last do
      local off = arc.offsets[i]
      local button = Global(prefix .. i)
      if button and off then
        local size = arc.medium[i] and arc.mediumSize or arc.smallSize
        Place(button, size, arc.bigX + off[1], arc.bigY + off[2], uiEff)
      end
    end
  end
  arc.Lift()
  local name, off
  local mv = M.quickActions and M.quickActions.mover
  for name, off in pairs(arc.native) do
    local button = Global(name)
    if button then
      -- Held long enough, it was moved by the player (quickmove.lua): their
      -- place wins, except while the gamepad bar sends the arc away.
      local key = arc.moveKey .. name
      local own = mv and mv.AttachNative and not arc.Replaced()
        and (mv.Moved(key) or mv.index == key)
      if mv and mv.AttachNative then pcall(mv.AttachNative, key, button) end
      Place(button, arc.nativeSize[name], arc.bigX + off[1], arc.bigY + off[2], uiEff, own)
      if own then pcall(mv.Apply, key, button) end
    end
  end
  -- Page 1's slots 9-10 (hudextra.lua) take the held pages' places.
  if M.hudExtra then
    for i, button in pairs(M.hudExtra.buttons) do
      local off = arc.offsets[i]
      Place(button, arc.smallSize, arc.bigX + off[1], arc.bigY + off[2], uiEff)
    end
  end
end

-- `busy` stops our own SetPoint / SetScale from re-entering through the
-- button hooks below.
function arc.Apply()
  if arc.busy then return end
  arc.busy = true
  pcall(ApplyAll)
  arc.busy = false
end

-- The buttons used to show at the client's spot first and jump to the arc up
-- to a tick later on login / reload (user report 2026-12-01). Now they are
-- placed at load, re-placed right after any client SetPoint / SetScale or
-- OnShow (widget-instance hooksecurefunc and HookScript, both verified on
-- this client, wotlkports.v1 2026-11-26), and checked every frame for
-- arc.settle seconds after load, entering the world or a scale change, in
-- case the client moves them without going through Lua.
arc.settle = 3
arc.settleUntil = 0

function arc.Settle()
  arc.settleUntil = GetTime() + arc.settle
end

local function OnMoved()
  if not arc.busy then arc.Apply() end
end

local function OnShown()
  arc.Settle()
  arc.Apply()
end

function arc.HookButton(name)
  arc.buttonHooked = arc.buttonHooked or {}
  if arc.buttonHooked[name] then return end
  local button = Global(name)
  if not button then return end
  arc.buttonHooked[name] = true
  if type(hooksecurefunc) == "function" then
    pcall(hooksecurefunc, button, "SetPoint", OnMoved)
    pcall(hooksecurefunc, button, "SetScale", OnMoved)
  end
  Call(button, "HookScript", "OnShow", OnShown)
end

-- Native updates can re-run the client's layout: re-check right after.
function arc.Hook()
  if not arc.hooked and type(hooksecurefunc) == "function" then
    arc.hooked = pcall(hooksecurefunc, "ActionButton_Update", arc.Apply)
  end
  local i, p
  for p = 1, table.getn(arc.prefixes) do
    for i = 1, arc.last do
      arc.HookButton(arc.prefixes[p] .. i)
    end
  end
  local name
  for name in pairs(arc.native) do
    arc.HookButton(name)
  end
end

local driver = CreateFrame("Frame", nil, UIParent)
local elapsed = 0
local lastTick

local function Watch(event)
  pcall(driver.RegisterEvent, driver, event)
end
Watch("PLAYER_REGEN_ENABLED")
Watch("PLAYER_ENTERING_WORLD")
Watch("UI_SCALE_CHANGED")
Watch("DISPLAY_SIZE_CHANGED")
driver:SetScript("OnEvent", function(a1, a2)
  -- (self, event) on 3.3.5-style handlers, the `event` global on 1.12 ones.
  local ev = type(a2) == "string" and a2 or event
  if ev ~= "PLAYER_REGEN_ENABLED" then arc.Settle() end
  arc.Hook()
  arc.Apply()
end)
driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if lastTick then elapsed = elapsed + (now - lastTick) end
  lastTick = now
  if now >= arc.settleUntil and elapsed < arc.period then return end
  elapsed = 0
  if not Global("ActionButton1") then return end
  arc.Hook()
  arc.Apply()
  -- Jump / target art (roundbuttons.lua) is re-checked on the same tick.
  if M.roundButtons and M.roundButtons.StyleNativeAll then
    M.roundButtons.StyleNativeAll()
  end
end)

-- First placement at load, before the HUD is ever drawn.
arc.Settle()
if Global("ActionButton1") then
  arc.Hook()
  arc.Apply()
end
