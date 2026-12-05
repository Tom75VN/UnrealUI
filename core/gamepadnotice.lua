-- unrealUI :: core/gamepadnotice.lua
--
-- Gamepad support is held back from 0.14.0 (it ships in 0.15.0). Until then,
-- a gamepad that connects gets one line in the middle of the screen saying
-- so, on both clients. Remove this file and its .toc line when the
-- "#GAMEPAD-0.15.0#" lines come back.
--
-- Detection is core/gamepad.lua (IsGamepadConnected: seen returning 1 on
-- Android with a pad, knowledge gamepad.active_flag_last_input; desktop
-- NOT_TESTED). Polled once a second: the GAMEPAD_* events are undocumented.

if not UnrealUI or not UnrealUI.Gamepad then return end

local U = UnrealUI

-- Never shown from 0.15.0 on, even if this file is left behind; release.py
-- also refuses a 0.15.0+ release while this file or GAMEPAD_NOTICE remains.
do
  local _, _, major, minor = string.find(tostring(U.version), "^(%d+)%.(%d+)")
  major, minor = tonumber(major) or 0, tonumber(minor) or 0
  if major > 0 or minor >= 15 then return end
end
local notice = {
  period = 1,      -- poll, seconds
  settle = 3,      -- wait after entering the world, so a loading screen
                   -- does not swallow it
  hold = 6,        -- fully shown, seconds
  fade = 1.5,      -- fade out, seconds
  repeatEvery = 60, -- mobile: seconds from one notice to the next
  size = 18,
  mobileSize = 26,
  y = 120,         -- above the screen centre, clear of the character
  connected = false,
  ready = false,
  shownAt = nil,
}
U.GamepadNotice = notice

-- GameFontHighlight + an explicit face, as the mobile HUD texts that are
-- seen working (mobile/hudextra.lua).
function notice.Build()
  if notice.frame then return notice.frame end
  local frame = CreateFrame("Frame", nil, UIParent)
  frame:SetFrameStrata("FULLSCREEN_DIALOG")
  frame:SetWidth(10)
  frame:SetHeight(10)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, notice.y)
  frame:Hide()

  local text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  local size = U.mobile and notice.mobileSize or notice.size
  local ok, path = pcall(text.GetFont, text)
  if ok and path then pcall(text.SetFont, text, path, size, "OUTLINE") end
  text:SetPoint("CENTER", frame, "CENTER", 0, 0)
  text:SetJustifyH("CENTER")
  text:SetTextColor(1, 0.82, 0)
  frame.text = text

  frame:SetScript("OnUpdate", function()
    local t = GetTime() - (notice.shownAt or 0)
    if t >= notice.hold + notice.fade then
      frame:Hide()
    elseif t > notice.hold then
      frame:SetAlpha(1 - (t - notice.hold) / notice.fade)
    end
  end)
  notice.frame = frame
  return frame
end

function notice.Show()
  local frame = notice.Build()
  local text = U.L("GAMEPAD_NOTICE")
  -- Only mobile repeats it, so only mobile says how to stop it.
  if U.mobile then text = text .. "\n" .. U.L("GAMEPAD_NOTICE_STOP") end
  frame.text:SetText(text)
  notice.shownAt = GetTime()
  frame:SetAlpha(1)
  frame:Show()
end

-- Shows on each switch from no pad to a pad, once the world is up. On the
-- mobile client it repeats every repeatEvery seconds while the pad stays
-- connected.
function notice.Check()
  if not notice.ready then return end
  local on = U.Gamepad.Connected() and U.Gamepad.Enabled()
  if on and not notice.connected then
    notice.Show()
  elseif on and U.mobile and notice.shownAt
      and GetTime() - notice.shownAt >= notice.repeatEvery then
    notice.Show()
  end
  notice.connected = on
end

local driver = CreateFrame("Frame")
local last = 0
local enteredAt = nil
U.RegisterEvent("PLAYER_ENTERING_WORLD", function()
  if not enteredAt then enteredAt = GetTime() end
end)
driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if now - last < notice.period then return end
  last = now
  if not notice.ready then
    if not enteredAt or now - enteredAt < notice.settle then return end
    notice.ready = true
  end
  notice.Check()
end)
