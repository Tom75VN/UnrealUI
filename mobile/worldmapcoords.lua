-- unrealUI :: mobile/worldmapcoords.lua
--
-- Mobile client: player and touch coordinates in the world map header (user
-- request, 2026-12-11: as the desktop cursor readout). An unrealUI-only
-- addition, so it also runs over unrealMap's mobile map when that owns the
-- map, through the window API the two share.
--
-- mobile.touch_drag_no_mouse_events: the cursor alone follows the finger, so
-- it is read on a tick and stays at the last touch after a lift.

if not UnrealUIMobile then return end

local STEP_SECONDS = 0.1
local REOPEN_SECONDS = 0.3   -- a longer gap between ticks: the map was closed
-- 941-high design units (mobile/worldmap.lua), in from the header's right
-- edge: clear of the close button.
local RIGHT_INSET = 118

local state = {}

local function Window()
  local addon = _G["unrealMap"]
  if type(addon) == "table" and type(addon.MapWindow) == "table" then
    return addon.MapWindow
  end
  return UnrealUIMobile.mapWindow
end

-- u, v on the 0..1 canvas, or nil for no position. Written on change only.
local function Write(line, u, v)
  local x, y
  if u then x, y = math.floor(u * 1000 + 0.5), math.floor(v * 1000 + 0.5) end
  if line.written and line.x == x and line.y == y then return end
  line.written, line.x, line.y = true, x, y
  local value = x and string.format("%.1f, %.1f", x / 10, y / 10) or "--, --"
  line.text:SetText(string.format(UnrealUIMobile.L(line.key), value))
end

local function Line(header, key, point, x, y)
  local text = header:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  text:SetPoint(point, header, "RIGHT", x, y)
  return { text = text, key = key }
end

local function Build(window)
  local host = window.MobileHost and window.MobileHost()
  if not host or not host.header then return false end
  local x = -RIGHT_INSET * host.scale
  state.player = Line(host.header, "MOBILE_MAP_PLAYER", "BOTTOMRIGHT", x, 1)
  state.cursor = Line(host.header, "MOBILE_MAP_CURSOR", "TOPRIGHT", x, -1)
  return true
end

-- GetPlayerMapPosition returns 0, 0 when the player is not on the shown map.
local function StepPlayer()
  local u, v
  if GetPlayerMapPosition then
    local ok, a, b = pcall(GetPlayerMapPosition, "player")
    if ok then u, v = tonumber(a), tonumber(b) end
  end
  if not u or not v or (u == 0 and v == 0) then return Write(state.player) end
  Write(state.player, u, v)
end

local function Current(getter)
  if not getter then return 0 end
  local ok, value = pcall(getter)
  return ok and tonumber(value) or 0
end

local function StepCursor(window)
  local x, y = window.CursorPixels()
  if not x then return Write(state.cursor) end
  local continent, zone = Current(GetCurrentMapContinent), Current(GetCurrentMapZone)
  if continent ~= state.continent or zone ~= state.zone then
    state.continent, state.zone = continent, zone
    state.idleX, state.idleY = x, y
  end
  -- Nothing until a touch moves the cursor on the map shown.
  if state.idleX then
    if x == state.idleX and y == state.idleY then return Write(state.cursor) end
    state.idleX, state.idleY = nil, nil
  end
  -- A tap on the header, a control or a panel keeps the last map point.
  if window.MobileOnChrome(x, y) or window.MobileTouchBlocked(x, y) then return end
  local u, v = window.ZoomCursorCanvas()
  if u and (u < 0 or u > 1 or v < 0 or v > 1) then u, v = nil, nil end
  Write(state.cursor, u, v)
end

local function OnTick()
  local window = Window()
  if not window then return end
  local now = window.Now()
  if not state.tickAt or now - state.tickAt > REOPEN_SECONDS then
    state.continent, state.stepAt = nil, nil
  end
  state.tickAt = now
  if state.stepAt and now - state.stepAt < STEP_SECONDS then return end
  state.stepAt = now
  if not state.player and not Build(window) then return end
  StepPlayer()
  StepCursor(window)
end

-- A WorldMapFrame child, as mobile/worldmapwindow.lua's driver: it ticks only
-- while the map is drawn.
local function OnMapShow()
  if state.driver then return end
  state.driver = CreateFrame("Frame", "UnrealUIMobileMapCoords", _G["WorldMapFrame"])
  state.driver:SetScript("OnUpdate", OnTick)
end

local window = Window()
if window then window.PostHookScript(_G["WorldMapFrame"], "OnShow", OnMapShow) end
