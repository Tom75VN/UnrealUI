-- unrealUI :: core/gamepad.lua
--
-- Controller detection for both clients. U.Gamepad.Detect() returns the
-- detected controller family as a lowercase string, "unknown" for a connected
-- pad the client does not name, or nil when none is connected.
--
-- IsGamepadConnected, IsGamepadActive, GetGamepadGlyphStyle and the
-- gamepadEnable / gamepadGlyphStyle CVars are names read from the Windows
-- client executable; none is documented and their behaviour is NOT_TESTED.
-- The gamepadGlyphStyle CVar can force Xbox or PlayStation, so the family may
-- be the player's glyph choice rather than the device.

if not UnrealUI then return end

local U = UnrealUI
local pad = {}
U.Gamepad = pad

-- ok, first return of a client global; false when it is missing or errors.
local function Call(name, a)
  local fn = U.G(name)
  if type(fn) ~= "function" then return false, "missing" end
  return pcall(fn, a)
end

local function Flag(name)
  local ok, v = Call(name)
  return ok and v and v ~= 0 and true or false
end

function pad.Connected()
  return Flag("IsGamepadConnected")
end

function pad.Active()
  return Flag("IsGamepadActive")
end

-- The client's own controller switch; a missing CVar counts as on.
function pad.Enabled()
  local ok, v = Call("GetCVar", "gamepadEnable")
  return not (ok and tostring(v) == "0")
end

function pad.Detect()
  if not pad.Connected() then return nil end
  local ok, style = Call("GetGamepadGlyphStyle")
  if ok and type(style) == "string" and style ~= "" then
    return string.lower(style)
  end
  return "unknown"
end

local function Show(name, a)
  local ok, v = Call(name, a)
  if not ok then return v == "missing" and "missing" or "error" end
  return type(v) .. " " .. tostring(v)
end

-- "/uui gamepad" prints the detection; "raw" adds the client's own answers.
function pad.Command(rest)
  U.Print("gamepad: " .. tostring(pad.Detect()))
  if string.lower(tostring(rest or "")) ~= "raw" then return end
  U.Print("  IsGamepadConnected: " .. Show("IsGamepadConnected"))
  U.Print("  IsGamepadActive: " .. Show("IsGamepadActive"))
  U.Print("  GetGamepadGlyphStyle: " .. Show("GetGamepadGlyphStyle"))
  U.Print("  CVar gamepadEnable: " .. Show("GetCVar", "gamepadEnable"))
  U.Print("  CVar gamepadGlyphStyle: " .. Show("GetCVar", "gamepadGlyphStyle"))
end
