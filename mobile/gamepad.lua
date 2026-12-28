-- unrealUI :: mobile/gamepad.lua
--
-- Both clients (desktop: modules/gamepadhost.lua): whether a game controller is
-- in use, for features that adapt the HUD to it. M.gamepad.OnChange(fn) calls fn(on) at once and on each
-- change.
--
-- The reads live in core\gamepad.lua. The GAMEPAD_* events are undocumented
-- names and their behaviour on Android is NOT_TESTED, so the state is also
-- polled.

if not UnrealUI or not UnrealUI.Gamepad then return end

local M = UnrealUIMobile or UnrealUI.padHost
if not M then return end
local core = UnrealUI.Gamepad
local pad = {}
M.gamepad = pad

pad.period = 0.5
pad.on = false
pad.listeners = {}
pad.events = {
  "GAMEPAD_CONNECTED", "GAMEPAD_DISCONNECTED", "GAMEPAD_ACTIVE_CHANGED",
  "PLAYER_ENTERING_WORLD", "CVAR_UPDATE",
}

pad.Connected = core.Connected
pad.Active = core.Active
pad.Enabled = core.Enabled

function pad.IsOn()
  return pad.on
end

function pad.Check()
  local on = pad.Connected() and pad.Enabled()
  if on == pad.on then return end
  pad.on = on
  local i
  for i = 1, table.getn(pad.listeners) do
    pcall(pad.listeners[i], on)
  end
end

function pad.OnChange(fn)
  table.insert(pad.listeners, fn)
  pcall(fn, pad.on)
end

-- The client's own item ring (GamepadRing_*, frame GamepadRingDriver) opened
-- over the HUD, on top of the radial wheel, when the right stick moved (user
-- request 2026-12-12: not wanted). Its entry points are replaced by an empty
-- function and its driver stopped. NOT_TESTED: the names come from the
-- compat dump (behavior.json) and the stick probe in gamepaddiag.lua; which
-- of them opens it is not known, so every one that exists is neutralised.
pad.ringCalls = { "GamepadRing_Hold", "GamepadRing_Open", "GamepadRing_OnStick" }

function pad.RingOff()
  local nothing = pad.ringNothing
  if not nothing then
    nothing = function() end
    pad.ringNothing = nothing
  end
  local i
  for i = 1, table.getn(pad.ringCalls) do
    local name = pad.ringCalls[i]
    local fn = getglobal(name)
    if type(fn) == "function" and fn ~= nothing then setglobal(name, nothing) end
  end
  local ring = getglobal("GamepadRingDriver")
  if ring and type(ring.SetScript) == "function" then
    pcall(ring.SetScript, ring, "OnUpdate", nil)
    pcall(ring.Hide, ring)
  end
end

local driver = CreateFrame("Frame", nil, UIParent)
local last = 0
local i
for i = 1, table.getn(pad.events) do
  pcall(driver.RegisterEvent, driver, pad.events[i])
end
driver:SetScript("OnEvent", function()
  if event == "PLAYER_ENTERING_WORLD" then pad.RingOff() end
  pad.Check()
end)
driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if now - last < pad.period then return end
  last = now
  pad.Check()
end)

pad.RingOff()
pad.Check()
