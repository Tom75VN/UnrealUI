-- unrealUI :: mobile/hudcooldown.lua
--
-- Mobile client: radial cooldown wipe on the round HUD spell buttons (user
-- request 2026-12-07: Stealth's cooldown was not seen after leaving it) and
-- on the stance menu.
--
-- The native cooldown Model draws nothing an addon can rely on
-- (cooldown.model_swipe_not_rendered), and core/style.lua's square wipe would
-- show past the round icon. So the wipe is cut to the same circle as the icon
-- strips of roundbuttons.lua: per strip, the dark part is at most two runs
-- (left of centre, right of the clock hand), each one plain texture. Regions
-- are built on a button's first cooldown only.
--
-- State is polled, not only read on events: the HUD swaps ActionButton1-8 for
-- BonusActionButton1-8 when a stance ends, with the cooldown already running.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local cd = { state = {}, period = 0.05, scanPeriod = 0.25 }
M.hudCooldown = cd

cd.plain = "Interface\\BUTTONS\\WHITE8X8"
cd.color = { 0, 0, 0, 0.6 }
-- The global cooldown is shown too (user request 2026-12-07), as desktop's
-- GCD wipe; only its countdown number is left out (hudextra.lua).

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Call(object, method, a, b)
  if not object or type(object[method]) ~= "function" then return false end
  local ok, r1, r2 = pcall(object[method], object, a, b)
  if ok then return true, r1, r2 end
  return false
end

-- Stance menu buttons (petbar.lua rounds them with the same strips); their
-- cooldown is the form's, not an action slot's (user request 2026-12-07).
cd.stancePrefix = "ShapeshiftButton"
cd.stanceCount = 10
cd.stance = {}
local i
for i = 1, cd.stanceCount do cd.stance[cd.stancePrefix .. i] = i end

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
  if name == cd.ToggleName() then
    local pet = M.petBar
    local _, _, index = pet.StanceToggleIcon()
    form = index
    if not form then return nil end
  end
  if form then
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

-- Two texture runs per strip, created on the first draw.
function cd.Build(button, st, round)
  st.runs = {}
  -- The toggle's icon is on its art frame, above the button's own regions.
  local host = st.host or button
  local n
  for n = 1, round.strips do
    local pair = {}
    local k
    for k = 1, 2 do
      -- BORDER: above the icon strips (BACKGROUND), under the rim (ARTWORK).
      local tex = host:CreateTexture(nil, "BORDER")
      tex:SetTexture(cd.plain)
      tex:SetVertexColor(cd.color[1], cd.color[2], cd.color[3], cd.color[4])
      tex:Hide()
      pair[k] = { tex = tex }
    end
    st.runs[n] = pair
  end
end

-- One run from x0 to x1 (units from the icon centre) on a strip.
function cd.Run(button, st, run, x0, x1, top, h)
  if not x0 or x1 - x0 < 0.5 then
    if run.shown then run.tex:Hide() run.shown = false end
    return
  end
  local w = x1 - x0
  local key = math.floor(x0 * 2) * 4096 + math.floor(w * 2)
  if run.key ~= key or run.size ~= st.size then
    run.key, run.size = key, st.size
    run.tex:ClearAllPoints()
    -- From the button's centre, like the icon strips (roundbuttons.lua).
    run.tex:SetPoint("TOPLEFT", button, "CENTER", x0, top)
    run.tex:SetWidth(w)
    run.tex:SetHeight(h)
  end
  if not run.shown then run.tex:Show() run.shown = true end
end

-- Dark runs of a strip at height y (positive up) and chord half-width hw,
-- for the clock hand at `a` degrees clockwise from twelve: dark is every
-- point whose angle is past the hand.
function cd.Segments(y, hw, a)
  local rad = math.pi / 180
  if y > 0 then
    local l0, l1, r0, r1
    if a <= 270 then
      l0, l1 = -hw, 0
    else
      l0, l1 = math.max(-hw, -y * math.tan((360 - a) * rad)), 0
    end
    if a < 90 then
      r0, r1 = math.min(hw, y * math.tan(a * rad)), hw
    end
    return l0, l1, r0, r1
  end
  if a <= 90 then return -hw, hw end
  if a >= 270 then return nil end
  local x = -y * math.tan((180 - a) * rad)
  if x > hw then x = hw end
  return -hw, x
end

-- Geometry of the round icon, as roundbuttons.lua's Layout computes it, or
-- of the square one of a desktop-style bar button (round.SquareInset): the
-- whole icon rect, no circle.
function cd.Layout(button, st, round, icon)
  local ok, size = Call(button, "GetWidth")
  size = ok and tonumber(size) or nil
  if not size or size <= 0 then return false end
  local inset = round.SquareInset and round.SquareInset(st.name)
  local key = size .. ":" .. tostring(inset) .. ":" .. round.Scale(button)
    .. ":" .. tostring(icon.pass)
  if key == st.key then return true end
  st.key = key
  local S = size * round.iconShare
  if inset then S = size - 2 * inset end
  st.size = key   -- the runs re-place on a new key (cd.Run)
  st.square = inset ~= nil
  st.half = S / 2
  st.r = st.half * icon.disc
  st.h = S / round.strips
  return true
end

function cd.Hide(st)
  if not st.runs or not st.drawn then return end
  st.drawn = false
  local n, k
  for n = 1, table.getn(st.runs) do
    for k = 1, 2 do
      local run = st.runs[n][k]
      if run.shown then run.tex:Hide() run.shown = false end
    end
  end
end

-- Draws the wipe for `progress` (0 = all dark, 1 = clear).
function cd.Draw(button, st, round, progress)
  local roundSt = cd.Icon(st.name)
  if not roundSt or not cd.Layout(button, st, round, roundSt) then return end
  if not st.runs then cd.Build(button, st, round) end
  -- Above the square icon (BORDER), under its ring (OVERLAY).
  local layer = st.square and "ARTWORK" or "BORDER"
  if st.layer ~= layer then
    st.layer = layer
    local j, k
    for j = 1, table.getn(st.runs) do
      for k = 1, 2 do st.runs[j][k].tex:SetDrawLayer(layer) end
    end
  end
  st.drawn = true
  local a = progress * 360
  local n
  for n = 1, round.strips do
    local pair = st.runs[n]
    -- The icon's own strips (round.Band), or equal rows of a square icon.
    local top, h, hw
    if st.square then
      top, h, hw = st.half - (n - 1) * st.h, st.h, st.half
    else
      top, h, hw = round.Band(n, st.r)
    end
    local l0, l1, r0, r1 = cd.Segments(top - h / 2, hw, a)
    cd.Run(button, st, pair[1], l0, l1, top, h)
    cd.Run(button, st, pair[2], r0, r1, top, h)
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
-- addon's slot 9-10 buttons (hudextra.lua adds them to round.index) and
-- the stance menu.
function cd.Scan(round)
  local name
  for name in pairs(round.index) do cd.ScanOne(round, name) end
  for name in pairs(cd.stance) do cd.ScanOne(round, name) end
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
  "UPDATE_SHAPESHIFT_FORMS" }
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
