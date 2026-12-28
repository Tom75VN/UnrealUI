-- unrealUI :: mobile/radialpad.lua
--
-- Both clients: the radial wheel (core/radial.lua) with a controller. What it
-- opens is mobile/radial.lua's or modules/radialmenu.lua's; desktop hangs this
-- off modules/gamepadhost.lua.
--
-- Start held (gamepadbar.lua) opens it, the right stick points at a segment and
-- D-pad right / left step the focus, A runs it, B goes back, LB / RB turn the
-- page, Y opens the emotes, X sits, Back customizes (R.Handle). With the "Hold,
-- release to use" option, letting go of Start runs the focused segment
-- (R.Release).

if not UnrealUI or not UnrealUI.Radial then return end

local U = UnrealUI
local R = U.Radial
local M = UnrealUIMobile or U.padHost
-- Mobile: mobile/radial.lua defined what the wheel opens.
if not M or not (M.radial or M.desktop) then return end

-- A controller is the input in use while the pad bar is bound and active.
function R.Pad()
  local bar = M.gamepadBar
  return bar ~= nil and bar.bound and bar.active and true or false
end

-- The pad bar's button art, in the controller's own glyph set (the bar loads
-- after this file).
function R.PadGlyph(tex, id)
  M.gamepadBar.Glyph(tex, id)
end

-- gamepadbar.lua hands every press here while the wheel is open.
M.radialPad = {
  Active = R.IsOpen,
  Handle = R.Handle,
  Open = R.Open,
  Close = R.Close,
  Release = R.Release,
}

-- The client's pad cursor (user 2026-12-13: the left stick no longer picks;
-- the right stick does, below). With the wheel on Escape's list
-- (R.EscapeCloses) the cursor runs over it: that is what hands the right
-- stick to Lua. It rests on one hidden hub button with nothing beside it, so
-- the left stick and the D-pad move it nowhere; the D-pad steps the focus
-- (R.StepFocus).
local SP = {
  hubName = "UnrealUIRadialStickHub",
  size = 10,
}
M.radialStick = SP

function SP.Button(name, x, y)
  local b = CreateFrame("Button", name, R.root)
  b:SetWidth(SP.size)
  b:SetHeight(SP.size)
  b:SetPoint("CENTER", R.root, "CENTER", x, y + R.discY)
  b:SetFrameLevel(R.root:GetFrameLevel() + 20)
  b:EnableMouse(true)
  b:Hide()
  return b
end

function SP.Build()
  if SP.hub then return true end
  if not R.root then return false end
  SP.hub = SP.Button(SP.hubName, 0, 0)
  -- A child of the wheel: runs only while it is shown.
  SP.driver = CreateFrame("Frame", nil, R.root)
  SP.driver:SetScript("OnUpdate", SP.Update)
  return true
end

-- Shown only while the pad drives: hidden buttons are skipped by the cursor,
-- and touch taps reach the hub under it. The segments and the wheel's hub
-- leave the cursor's path meanwhile (no mouse), so it stays on the hub.
function SP.Show(on)
  SP.on = on
  local method = on and "Show" or "Hide"
  SP.hub[method](SP.hub)
  SP.Mouse()
end

-- Which of the wheel's buttons the client's cursor may walk: none while the pad
-- drives or the picker is. Every action row has a pad button of its own, and
-- one left in the path took the cursor on D-pad down: SP.Update then hid it for
-- a frame to send the cursor home, so it blinked (user 2026-12-13).
function SP.Mouse()
  local off = SP.on or SP.picking
  local n
  for n = 1, R.slots do
    local seg = R.seg[n]
    if seg then seg.btn:EnableMouse(not off) end
  end
  if R.hub then R.hub.btn:EnableMouse(not off) end
  for n = 1, table.getn(R.context or {}) do
    R.context[n]:EnableMouse(not off)
  end
  -- The page strip under the title: D-pad up reaches it (LB / RB turn pages).
  if R.swipe then R.swipe:EnableMouse(not off) end
end

function SP.Node()
  local get = U.G("GetGamepadCursorFrame")
  if type(get) ~= "function" then return nil end
  local ok, node = pcall(get)
  return ok and node or nil
end

-- The segment picker: the cursor starts on the current choice, a frame after
-- the list is drawn, and the list scrolls to follow it.
function SP.Pick()
  if R.pickMove then
    if not SP.moveWait then
      SP.moveWait = true
      return
    end
    SP.moveWait, SP.pickNode, R.pickMove = nil, nil, nil
    local cell, set = R.pickCurrent, U.G("SetGamepadCursorFrame")
    if not cell or type(set) ~= "function" then return end
    local ok, name = pcall(cell.GetName, cell)
    if ok and type(name) == "string" then pcall(set, name) end
    return
  end
  local node = SP.Node()
  if node == SP.pickNode then return end
  SP.pickNode = node
  R.PickFollow(node)
  R.PickHint(node)
end

-- The client's cursor box drew a glow on the hidden hub (MuMu 2026-12-12):
-- kept transparent while the ring is up, given back when the wheel closes.
SP.boxes = { "GamepadCursorHighlight", "GamepadCursorHighlightHint" }

function SP.HideBoxes()
  local n
  for n = 1, table.getn(SP.boxes) do
    local box = U.G(SP.boxes[n])
    if box and box:GetAlpha() ~= 0 then
      box:SetAlpha(0)
      SP.boxHid = true
    end
  end
end

function SP.GiveBoxes()
  if not SP.boxHid then return end
  SP.boxHid = nil
  local n
  for n = 1, table.getn(SP.boxes) do
    local box = U.G(SP.boxes[n])
    if box then box:SetAlpha(1) end
  end
end

-- SetGamepadCursorFrame does not move the cursor on the wheel (MuMu
-- 2026-12-12, by name or frame). A cursor whose button hides falls back to
-- the hub.
function SP.Update()
  local pad = R.Pad() and not R.closeT
  local on = pad and not R.pickSlot and not R.RingOptionsShown()
  local picking = pad and R.pickSlot and true or false
  if picking ~= SP.picking then
    SP.picking, SP.moveWait, SP.pickNode = picking, nil, nil
    SP.Mouse()
    R.PickGlyphs()
  end
  if on ~= SP.on then SP.Show(on) end
  if not on then
    SP.GiveBoxes()
    if picking then SP.Pick() end
    return
  end
  SP.HideBoxes()
  if SP.away then
    -- Hidden last frame to send the cursor home: back on screen.
    SP.away:Show()
    SP.away = nil
  end
  local node = SP.Node()
  if node and node ~= SP.hub and M.radialPad.Owns(node) then
    -- The cursor opens on one of the wheel's own buttons (a segment): hidden
    -- for a frame, it goes to the hub.
    SP.away = node
    node:Hide()
  end
end

-- Right stick (user request 2026-12-13: a precise pick). The client hands the
-- right stick's analog value to GamepadCursor_OnStick(x, y) every frame while
-- its cursor runs (MuMu 2026-12-13: 0..~0.87, y down), so it points at all
-- 8 segments by their true angle, as Forever's radial stick does. Its up /
-- down also scrolled the wheel (OnMouseWheel, no page turn with a pad now).
-- Past RS.push it lights the
-- 45 degree sector it points into; the lit segment holds until the stick is
-- RS.margin degrees past its sector's edge, so a stick resting on a border
-- does not flicker. Let go, the light stays for A. While the wheel takes the
-- stick the client's own handler does not run.
local RS = {
  push = 0.5,   -- deflection (0..1) before the stick picks
  margin = 10,  -- degrees past a sector's edge before the next one takes over
}
M.radialRightStick = RS

local atan2 = math.atan2 or math.atan

-- y is down: a push up gives y < 0 (MuMu 2026-12-13).
function RS.Slot(x, y)
  local deg = math.deg(atan2(-y, x))
  if deg < 0 then deg = deg + 360 end
  local focus = R.focus
  if focus then
    local off = math.abs(math.mod(deg - (focus - 1) * R.step + 540, 360) - 180)
    if off <= R.step / 2 + RS.margin then return focus end
  end
  return math.mod(math.floor(deg / R.step + 0.5), R.slots) + 1
end

function RS.Stick(x, y)
  x, y = tonumber(x), tonumber(y)
  if not x or not y then return end
  -- The minimap zoom page: up / down zooms instead of picking.
  if R.sub == "minimapzoom" then
    R.ZoomStick(y, RS.push)
    return
  end
  if x * x + y * y < RS.push * RS.push then return end
  local slot = RS.Slot(x, y)
  if R.items[slot] then R.StickDir(slot) end
end

function RS.Wrap()
  local old = getglobal("GamepadCursor_OnStick")
  if RS.wrapped or type(old) ~= "function" then return end
  RS.wrapped = true
  setglobal("GamepadCursor_OnStick", function(...)
    if SP.on and R.IsOpen() then
      RS.Stick(...)
      return
    end
    return old(...)
  end)
end
RS.Wrap()

R.onOpen = function()
  SP.picking = nil
  if SP.Build() then SP.Show(R.Pad()) end
end

R.onClose = function()
  SP.on, SP.picking = nil, nil
  if SP.hub then SP.Mouse() end
  SP.GiveBoxes()
end

-- The wheel stays on Escape's list for the pad cursor (R.EscapeCloses), so the
-- client's B would close it outright. While a controller drives the open wheel
-- the client's close calls do nothing; the wheel's own B (R.Handle) goes back
-- one level, out of the picker too. Ring options still close on the client's B.
-- The B that closes the wheel from its first page reaches the client right
-- after, with nothing left to close, and opened the Game Menu (MuMu
-- 2026-12-12): the same calls do nothing for SP.backGap after the wheel's B.
SP.keep = { "CloseSpecialWindows", "GamepadCursor_CloseLayer", "ToggleGameMenu" }
SP.kept = {}
SP.backGap = 0.3

function SP.Keeps()
  if R.padBackAt and GetTime() - R.padBackAt < SP.backGap then return true end
  return R.IsOpen() and R.Pad() and not R.RingOptionsShown()
end

function SP.Keep(name)
  local old = getglobal(name)
  if type(old) ~= "function" or SP.kept[name] then return end
  SP.kept[name] = old
  setglobal(name, function(...)
    if SP.Keeps() then return 1 end
    return old(...)
  end)
end

local k
for k = 1, table.getn(SP.keep) do SP.Keep(SP.keep[k]) end

-- The client's pad cursor also walks the wheel's segment buttons, and the
-- pad glow (padglow.lua) followed it onto another segment than the wheel's
-- own D-pad focus (MuMu 2026-12-11). The wheel claims its frames, as the
-- dialogue windows do (dialogpad.lua), so only its own light shows.
function M.radialPad.Owns(node)
  local root = R.root
  local depth = 0
  while node and root and depth < 8 do
    -- Panels the client's cursor walks itself: its glow must show there.
    if node == R.picker or node == R.ringPanel then return false end
    if node == root then return true end
    local ok, parent = pcall(node.GetParent, node)
    node = ok and parent or nil
    depth = depth + 1
  end
  return false
end
