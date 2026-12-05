-- unrealUI :: mobile/worldmapwindow.lua
--
-- Mobile client: the world map's window core when unrealMap is not installed
-- (user request, 2026-12-02: the same world map as unrealMap's mobile layout,
-- without its HD map packs). With unrealMap installed it owns the map and
-- every mobile/worldmap*.lua file stays off.
--
-- Port of unrealMap MapWindow.lua (window core), MapZoom.lua
-- (mobile/worldmapzoom.lua) and MapMobile.lua (mobile/worldmap.lua). The
-- desktop-only parts (minimize, drag, resize, wheel, canvas + / -, "Zoom"
-- hint) and the unrealMap-only ones (HD tiles, terrain, fog of war) are left
-- out. A change to the mobile map in unrealMap gets the same change here.
--
-- Client constraints carried over from unrealMap (knowledge.json):
--   * map.worldmap_child_render_user_confirmed: addon controls on the map draw
--     only as Button children carrying file-backed textures.
--   * UIParent is hidden by the client while the map is open. It is shown at
--     alpha 0 under the map ("veiled") and given its alpha back on close.

if not UnrealUIMobile then return end

-- unrealMap's own copy runs instead. Checked again on every map show: it may
-- load after this file.
local function MapAddonOwns()
  local addon = _G["unrealMap"]
  return type(addon) == "table" and type(addon.MapWindow) == "table"
end
if MapAddonOwns() then return end

local W = {}
UnrealUIMobile.mapWindow = W
W.MapAddonOwns = MapAddonOwns
-- Always the fullscreen layout: this port exists only on the mobile client.
W.fullscreenLayout = true

W.texture = {
  plain = "Interface\\BUTTONS\\WHITE8X8",
}

-- unrealMap's W.layout, the zone name only (measured on this map,
-- mapblackout.scan.v1).
W.layout = {
  zoneLabelWidth = 700,
  zoneLabelHeight = 40,
  zoneLabelY = -3,
  zoneLabelFontScale = 0.4,
}

local layout = W.layout
local state = { pins = {} }
W.state = state

local FALLBACK_FONT = "Fonts\\FRIZQT__.TTF"
local FALLBACK_FONT_SIZE = 20
-- The native label's text before the client's first hover update.
local PLACEHOLDER_TEXT = "BLAH!"
local OPEN_TICK_SECONDS = 0.2

local function Num(object, method)
  if not object or type(object[method]) ~= "function" then return nil end
  local ok, value = pcall(object[method], object)
  if ok then return tonumber(value) end
  return nil
end
W.Num = Num

local function Now()
  if type(GetTime) ~= "function" then return 0 end
  local ok, t = pcall(GetTime)
  return ok and tonumber(t) or 0
end
W.Now = Now

local function CursorPixels()
  if type(GetCursorPosition) ~= "function" then return nil end
  local ok, x, y = pcall(GetCursorPosition)
  if not ok or not tonumber(x) or not tonumber(y) then return nil end
  return tonumber(x), tonumber(y)
end
W.CursorPixels = CursorPixels

-- Runs callback after the frame's current handler for script.
local function PostHookScript(frame, script, callback)
  if not frame or type(frame.GetScript) ~= "function" or
     type(frame.SetScript) ~= "function" then
    return false
  end
  local ok, previous = pcall(frame.GetScript, frame, script)
  if not ok then return false end
  if not previous then return pcall(frame.SetScript, frame, script, callback) end
  return pcall(frame.SetScript, frame, script, function(...)
    previous(...)
    callback(...)
  end)
end
W.PostHookScript = PostHookScript

local function ControlLevel(canvas)
  return math.max((Num(canvas, "GetFrameLevel") or 0) + 20, 120)
end
W.ControlLevel = ControlLevel

-- ---------------------------------------------------------------------------
-- Public API (unrealMap MapWindow.lua's contract)
-- ---------------------------------------------------------------------------

-- Whether the world map is being drawn: the window driver, a WorldMapFrame
-- child, ticked this frame or the one before. WorldMapFrame:IsVisible does
-- not track the fullscreen presentation reliably on this client.
function W.IsOpen()
  return state.mapTickAt ~= nil and Now() - state.mapTickAt <= OPEN_TICK_SECONDS
end

-- Keeps a named frame on the map fixed while zoomed: counter-scaled and
-- anchored to the zoom view (mobile/worldmapzoom.lua), at point/relativePoint x, y.
function W.Pin(name, point, relativePoint, x, y)
  if type(name) ~= "string" then return false end
  local pins = state.pins
  -- The zoom re-pins only when the zoom or this counter changed.
  state.pinsVersion = (state.pinsVersion or 0) + 1
  local i
  for i = 1, table.getn(pins) do
    if pins[i].name == name then
      pins[i].point, pins[i].relativePoint = point, relativePoint
      pins[i].x, pins[i].y = x or 0, y or 0
      return true
    end
  end
  table.insert(pins, { name = name, point = point, relativePoint = relativePoint,
                       x = x or 0, y = y or 0 })
  return true
end

-- ---------------------------------------------------------------------------
-- Zone name on the map
--
-- The client draws WorldMapFrameAreaLabel twice, and the second copy follows
-- the label's text and alpha, so it cannot be hidden alone: the native label
-- is faded and this label, a level-120 Button child of WorldMapButton with a
-- transparent file-backed texture, shows its text. mobile/worldmap.lua places
-- it under its header (W.PlacePin).
-- ---------------------------------------------------------------------------

local function AreaLabel()
  return _G["WorldMapFrameAreaLabel"]
end

-- Compared against the live alpha, not only the last write: something else
-- can restore the native label's alpha.
local function SetNativeLabelAlpha(area, alpha)
  if not area or type(area.SetAlpha) ~= "function" then return end
  local live = Num(area, "GetAlpha")
  if live then
    if math.abs(live - alpha) < 0.01 then
      state.nativeAlpha = alpha
      return
    end
  elseif state.nativeAlpha == alpha then
    return
  end
  if pcall(area.SetAlpha, area, alpha) then state.nativeAlpha = alpha end
end

local function EnsureZoneLabel()
  if state.zoneLabel then return state.zoneLabel end
  if state.zoneLabelFailed then return nil end
  local canvas = _G["WorldMapButton"]
  if not canvas then return nil end

  local ok, frame = pcall(CreateFrame, "Button", "UnrealUIMobileMapZoneLabel", canvas)
  if not ok or not frame then
    state.zoneLabelFailed = true
    return nil
  end
  frame:SetWidth(layout.zoneLabelWidth)
  frame:SetHeight(layout.zoneLabelHeight)
  frame:SetPoint("TOP", canvas, "TOP", 0, layout.zoneLabelY)
  frame:SetFrameLevel(ControlLevel(canvas))
  if frame.EnableMouse then frame:EnableMouse(false) end

  local fill = frame:CreateTexture(nil, "BACKGROUND")
  fill:SetTexture(W.texture.plain)
  fill:SetAllPoints(frame)
  pcall(fill.SetVertexColor, fill, 0, 0, 0, 0)
  pcall(fill.SetAlpha, fill, 0)

  local made, label = pcall(frame.CreateFontString, frame, nil, "OVERLAY",
                            "GameFontNormalHuge")
  if not made or not label then
    made, label = pcall(frame.CreateFontString, frame, nil, "OVERLAY")
  end
  if not made or not label then
    state.zoneLabelFailed = true
    return nil
  end
  pcall(label.SetWidth, label, layout.zoneLabelWidth)
  pcall(label.SetHeight, label, layout.zoneLabelHeight)
  pcall(label.SetJustifyH, label, "CENTER")
  label:SetPoint("CENTER", frame, "CENTER", 0, 0)

  -- The native label's face at zoneLabelFontScale of its size. FontString:
  -- SetFont does nothing while a font object is assigned, so the size goes on
  -- a named Font attached with SetFontObject (fonts.named_font_justification_wins).
  local area = AreaLabel()
  local path, size, flags
  if area and type(area.GetFont) == "function" then
    local gotFont, p, s, f = pcall(area.GetFont, area)
    if gotFont and type(p) == "string" and tonumber(s) then
      path, size, flags = p, tonumber(s), f
    end
  end
  path = path or FALLBACK_FONT
  size = math.floor((size or FALLBACK_FONT_SIZE) * layout.zoneLabelFontScale + 0.5)
  local sx, sy, sr, sg, sb, sa = 1, -1, 0, 0, 0, 1
  if area and type(area.GetShadowOffset) == "function" then
    local got, x, y = pcall(area.GetShadowOffset, area)
    if got and tonumber(x) and tonumber(y) and (x ~= 0 or y ~= 0) then sx, sy = x, y end
  end
  if area and type(area.GetShadowColor) == "function" then
    local got, r, g, b, a = pcall(area.GetShadowColor, area)
    if got and tonumber(r) and tonumber(g) and tonumber(b) and (tonumber(a) or 1) > 0 then
      sr, sg, sb, sa = r, g, b, tonumber(a) or 1
    end
  end
  if type(CreateFont) == "function" and type(label.SetFontObject) == "function" then
    pcall(function()
      local font = CreateFont("UnrealUIMobileMapZoneFont")
      font:SetFont(path, size, flags)
      if font.SetShadowColor then pcall(font.SetShadowColor, font, sr, sg, sb, sa) end
      if font.SetShadowOffset then pcall(font.SetShadowOffset, font, sx, sy) end
      label:SetFontObject(font)
    end)
  end
  if area and type(area.GetTextColor) == "function" then
    local gotColor, r, g, b = pcall(area.GetTextColor, area)
    if gotColor and tonumber(r) and tonumber(g) and tonumber(b) then
      pcall(label.SetTextColor, label, r, g, b)
    end
  end

  -- An outline through FontString:SetFont with the stock face, sized to the
  -- font object's width of a sample. A plain OUTLINE: the name is drawn at
  -- twice its size under the header (unrealMap, user request 2026-11-28).
  local SAMPLE = "Ashenvale 18-30"
  local function SampleWidth()
    pcall(label.SetText, label, SAMPLE)
    local got, w = pcall(label.GetStringWidth, label)
    return got and tonumber(w) or nil
  end
  local outlined = false
  local wanted = SampleWidth()
  local outline = "OUTLINE"
  if type(label.SetFont) == "function" and
     pcall(label.SetFont, label, FALLBACK_FONT, size, outline) then
    local drawn = SampleWidth()
    if wanted and drawn and wanted > 0 and drawn > 0 and
       math.abs(drawn - wanted) > wanted * 0.05 then
      local fitted = math.max(6, math.floor(size * wanted / drawn + 0.5))
      pcall(label.SetFont, label, FALLBACK_FONT, fitted, outline)
    end
    local got, _, _, gotFlags = pcall(label.GetFont, label)
    outlined = got and type(gotFlags) == "string" and
      string.find(gotFlags, "OUTLINE") ~= nil and true or false
  end
  if outlined then
    pcall(label.SetShadowColor, label, 0, 0, 0, 0)
    pcall(label.SetShadowOffset, label, 0, 0)
  else
    pcall(label.SetShadowOffset, label, sx, sy)
    pcall(label.SetShadowColor, label, sr, sg, sb, sa)
  end

  label:SetText("")
  state.zoneLabel = label
  state.zoneLabelText = ""
  return label
end

local function SetZoneLabelText(text)
  local label = state.zoneLabel
  if not label then
    if text == "" then return end
    label = EnsureZoneLabel()
    if not label then return end
  end
  if text ~= state.zoneLabelText then
    pcall(label.SetText, label, text)
    state.zoneLabelText = text
  end
end

local function RefreshZoneLabel()
  local area = AreaLabel()
  if not EnsureZoneLabel() then
    SetNativeLabelAlpha(area, 1)
    return
  end
  SetNativeLabelAlpha(area, 0)
  local text = ""
  if area and type(area.GetText) == "function" then
    local ok, value = pcall(area.GetText, area)
    if ok and type(value) == "string" and value ~= PLACEHOLDER_TEXT then text = value end
  end
  SetZoneLabelText(text)
end

-- ---------------------------------------------------------------------------
-- Map placement and the HUD under it
-- ---------------------------------------------------------------------------

-- The surround is faded, never hidden: the client's own show/hide of it is
-- untouched.
local function HideBlackout()
  local blackout = _G["WorldMapBlackout"]
  if blackout and blackout.SetAlpha then pcall(blackout.SetAlpha, blackout, 0) end
  local backing = _G["BlackoutWorld"]
  if backing and backing.SetAlpha then pcall(backing.SetAlpha, backing, 0) end
end

-- The native anchor is CENTER on WorldFrame's CENTER at 0, 0; the map is put
-- back exactly there on every show, at scale 1.
local function PlaceMap()
  local map, world = _G["WorldMapFrame"], _G["WorldFrame"]
  if not map or not world then return end
  if type(map.SetScale) == "function" and Num(map, "GetScale") ~= 1 then
    pcall(map.SetScale, map, 1)
  end
  if state.placed then return end
  pcall(map.ClearAllPoints, map)
  if pcall(map.SetPoint, map, "CENTER", world, "CENTER", 0, 0) then state.placed = true end
end

-- UIParent is shown at alpha 0 ("veiled") under the map while the HUD stays
-- unseen; the alpha goes back once the map closes.
local veilDriver
local CheckHudVeil

local function SetHudVeil(on)
  local parent = _G["UIParent"]
  if not parent or type(parent.SetAlpha) ~= "function" or
     type(parent.IsShown) ~= "function" then
    return
  end
  if on then
    if not state.hudVeiled then
      state.hudAlpha = Num(parent, "GetAlpha") or 1
      -- Faded before it is shown, so the HUD never flashes over the map.
      if not pcall(parent.SetAlpha, parent, 0) then return end
      state.hudVeiled = true
      if veilDriver then
        veilDriver:SetScript("OnUpdate", CheckHudVeil)
        veilDriver:Show()
      end
    end
    local ok, shown = pcall(parent.IsShown, parent)
    if ok and not shown and parent.Show then pcall(parent.Show, parent) end
  elseif state.hudVeiled then
    state.hudVeiled = nil
    pcall(parent.SetAlpha, parent, state.hudAlpha or 1)
    if veilDriver then
      veilDriver:SetScript("OnUpdate", nil)
      veilDriver:Hide()
    end
  end
end

-- The map's own tick going stale is the close signal: the fullscreen
-- presentation does not track WorldMapFrame:IsShown reliably.
CheckHudVeil = function()
  if not state.hudVeiled then return end
  if not W.IsOpen() then SetHudVeil(false) end
end

-- A WorldFrame child, so it ticks with the map closed and UIParent hidden.
veilDriver = CreateFrame("Frame", "UnrealUIMobileMapVeilDriver", _G["WorldFrame"] or UIParent)
veilDriver:Hide()

-- The client's hide of UIParent is undone in the same frame: on the map's
-- OnShow, and in UIParent's OnHide when the map opened this frame (GetTime is
-- a per-frame snapshot) or ticked in the last 0.2 s. A HUD hidden with the map
-- closed is left alone.
local function OnHudHidden()
  if not state.built then return end
  local opening = state.mapShownAt == Now()
  if not opening and not W.IsOpen() then return end
  SetHudVeil(true)
end

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

-- One tick while the map is drawn: a WorldMapFrame child, so it runs with
-- UIParent hidden.
local function OnMapTick()
  state.mapTickAt = Now()
  SetHudVeil(true)
  RefreshZoneLabel()
  -- Layout first: a tap read there may open a map, which the client draws at
  -- its own place and scale until the zoom holds the canvas again
  -- (HoldCanvas, in ZoomDrive) -- in this frame, not after one drawn there.
  if W.MobileTick then W.MobileTick() end
  if W.ZoomDrive then W.ZoomDrive() end
end

local function Build()
  if state.built then return true end
  local map, canvas = _G["WorldMapFrame"], _G["WorldMapButton"]
  if not map or not canvas then return false end
  state.built = true
  W.Pin("UnrealUIMobileMapZoneLabel", "TOP", "TOP", 0, layout.zoneLabelY)
  if W.ZoomBuild then W.ZoomBuild(map, canvas) end
  if W.MobileBuild then W.MobileBuild(map, canvas) end
  local driver = CreateFrame("Frame", "UnrealUIMobileMapDriver", map)
  driver:SetScript("OnUpdate", OnMapTick)
  PostHookScript(_G["UIParent"], "OnHide", OnHudHidden)
  return true
end

-- The client may re-anchor its map when it opens, so the placement is
-- written again on every show.
local function OnMapShow()
  if not state.built and MapAddonOwns() then return end
  if not Build() then return end
  HideBlackout()
  state.mapShownAt = Now()
  state.placed = nil
  PlaceMap()
  SetHudVeil(true)
  if W.MobileShow then W.MobileShow() end
end

PostHookScript(_G["WorldMapFrame"], "OnShow", OnMapShow)
