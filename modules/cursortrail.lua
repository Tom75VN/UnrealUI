-- unrealUI :: modules/cursortrail.lua
--
-- Desktop client: the glow trail (core/cursortrail.lua) behind the mouse
-- cursor, with its RGB option, both off by default (Settings > General). The
-- mobile client has its own, behind the finger (mobile/cameratouch.lua).
--
-- While mouse look steers the camera the pointer is hidden, so nothing is laid
-- (IsMouselooking: input.ismouselooking_added). Per frame only while the
-- option is on; a resting cursor costs one position read.

if not UnrealUI or UnrealUI.mobile then return end
local U = UnrealUI
local CT = U.cursorTrail

local module = U.RegisterModule("cursortrail", {})

local DEFAULTS = { enabled = false, rgb = false }
-- Smaller and shorter than the finger's: a mouse pointer covers far less.
local STYLE = { size = 30, alpha = 0.8, life = 0.45, spacing = 5,
                shrink = 0.8, count = 150 }
local MAX_JUMP = 400   -- a larger move in one frame is not a stroke

local trail, rainbow
local lastX, lastY
local getCursor, looking

local function Tick()
  local x, y
  if not (looking and looking()) then
    x, y = getCursor()
  end
  if not x then
    lastX = nil
  else
    local scale = UIParent:GetEffectiveScale()
    if not scale or scale <= 0 then scale = 1 end
    x, y = x / scale, y / scale
    if not lastX then
      CT.Start(trail, x, y)
    elseif x ~= lastX or y ~= lastY then
      local dx, dy = x - lastX, y - lastY
      if dx * dx + dy * dy > MAX_JUMP * MAX_JUMP then
        CT.Start(trail, x, y)
      else
        CT.Extend(trail, x, y, GetTime(), rainbow)
      end
    end
    lastX, lastY = x, y
  end
  if trail.live > 0 then CT.Fade(trail, GetTime()) end
end

local function Build()
  local anchor = CreateFrame("Frame", "UnrealUICursorTrail", UIParent)
  anchor:EnableMouse(false)
  anchor:SetFrameStrata("TOOLTIP")
  anchor:SetWidth(1)
  anchor:SetHeight(1)
  anchor:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
  trail = CT.New(anchor, STYLE)
end

function U.ApplyCursorTrail()
  local config = U.ModuleConfig("cursortrail", DEFAULTS)
  getCursor, looking = GetCursorPosition, IsMouselooking
  if not config.enabled or not getCursor then
    U.UnregisterUpdate("cursortrail")
    if trail then CT.Clear(trail) end
    return
  end
  if not trail then Build() end
  rainbow = config.rgb and true or false
  CT.SetTexture(trail, rainbow and CT.whitePath or CT.dotPath)
  lastX = nil
  U.RegisterUpdate("cursortrail", 0, Tick)
end

function module:OnEnable()
  U.ApplyCursorTrail()
end
