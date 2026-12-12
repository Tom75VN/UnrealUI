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

-- Camera follow: while a pad drives an auto-run, the character turns with the
-- camera, as with the right button on desktop. Standing, the camera stays free;
-- walking with the stick, the client turns the character itself. Following
-- ends auto-run, so autofollow needs no check of its own.
local look = {}

function look.Running()
  return pad.Active() and Flag("IsAutoRunning")
end

if U.IsMobileClient() then
  -- AlignCharacterYawToCamera is what the touch move stick calls while walking.
  -- Documented protected, it runs from addon code on Android (MuMu 2026-12-11);
  -- MouselookStart does nothing there.
  look.align = U.G("AlignCharacterYawToCamera")

  function look.Align()
    if not look.Running() then return end
    local ok, taxi = Call("UnitOnTaxi", "player")
    if ok and taxi and taxi ~= 0 then return end
    pcall(look.align)
  end

  if type(look.align) == "function" then
    U.RegisterUpdate("gamepad.look", 0, look.Align)
  end
else
  -- Desktop holds mouse look on. Not over a window or ground targeting, which
  -- need the cursor.
  function look.Wanted()
    if not look.Running() then return false end
    return not (Flag("IsGamepadCursorActive") or Flag("SpellIsTargeting"))
  end

  function look.Update()
    if look.Wanted() then
      if Flag("IsMouselooking") then return end
      if Call("MouselookStart") then look.held = true end
    elseif look.held then
      look.held = false
      -- A right-button drag has taken the mouse look over: stopping it here
      -- would cut the player's own camera turn.
      local ok, down = Call("IsMouseButtonDown", "RightButton")
      if not (ok and down and down ~= 0) then Call("MouselookStop") end
    end
  end

  U.RegisterUpdate("gamepad.look", 0.1, look.Update)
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
