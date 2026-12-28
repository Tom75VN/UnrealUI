-- unrealUI :: mobile/minimap.lua
--
-- Mobile client: square minimap under a zone name bar that opens / closes it
-- (user requests 2026-12-01: a square shows the most map for the corner it
-- takes; the bar replaced a round button beside the map).
-- The map surface stays native. Its round mask is swapped for the modern-wow
-- square one through Minimap:SetMaskTexture, the one mask API on mobile, and
-- the ring art for a plain gold frame. A failed mask keeps the native round
-- map untouched. Art: tools/make_mobile_minimap_bar.py.
-- The square map rests on an Edit Mode anchor, moved and scaled there (user
-- request 2026-12-08). Scale is MinimapCluster's, as desktop's mover; the zone
-- bar follows. Once moved or scaled, the buff row keeps its default place.
-- The native buff / debuff rows have their own anchor (same request): moved,
-- they stay where dropped. Scale writes the icons' size; the client's gaps and
-- the time text keep theirs.
-- Its Edit Mode panel picks square (the default) or round (user request
-- 2026-12-09): round is the client's own round mask under the desktop Modern
-- WoW round border; everything else on and around the map stays the same.
-- What was found is kept in UnrealUIDiagDB.mobileMinimap.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local round = M.roundButtons

local mm = {}
M.minimap = mm

local ART = "Interface\\AddOns\\unrealUI\\media\\Textures\\modern-wow\\minimap\\"
mm.maskPath = ART .. "square-mask"
mm.framePath = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\minimap-gold-frame"
mm.frameOffset = 0.02  -- the frame's outer edge past the map / map width
-- Round: the stock round mask (core/media.lua M.minimapRoundMask) and the
-- desktop Modern WoW border, its offset 10 at the stock 140 wide map.
mm.roundMask = "Textures\\MinimapMask"
mm.ringPath = ART .. "uiminimapborder"
mm.ringOffset = 10 / 140
mm.zoomGap = 4         -- units between the frame and the zoom buttons
mm.zoomShare = 0.65    -- zoom button side / native side
-- Corner place, as shares of the framed map's width. No right margin: the map
-- touches the screen's right side (user request 2026-12-02); the rim buttons
-- are in the Quick Menu now.
mm.screenRight = 0
mm.rightGap = 4    -- UIParent units kept between the map's frame and the screen's right side
mm.screenTop = 0.01

-- Zone bar, as shares of the framed map's width.
mm.barPath = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\minimap-bar-"
mm.barHeight = 0.2
mm.barEdge = 3 / 64    -- the art's transparent margin / its height; art tool EDGE
mm.barTouch = 0.08     -- extra touch height above the bar
mm.barCap = 40 / 256   -- a cap's share of the texture; CAP in the art tool
mm.barCapAspect = 40 / 64
mm.barFont = 0.105
mm.barFontMin = 0.75   -- smallest share of barFont, then the bar grows left
mm.barPad = 0.1        -- each end of the text's space
mm.barArrow = 0.1

-- The native round ring and its decorations. Each is hidden only if present.
mm.ringRegions = {
  "MinimapBorder", "MinimapBorderTop", "MinimapCompassTexture",
}

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Scale(frame)
  local ok, scale = pcall(frame.GetEffectiveScale, frame)
  scale = ok and tonumber(scale) or 1
  if scale <= 0 then scale = 1 end
  return scale
end

local function Shown(obj)
  local ok, v = pcall(obj.IsShown, obj)
  return ok and v and true or false
end

-- Per character.
local function Saved()
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  if type(UnrealUIMobileDB.minimap) ~= "table" then UnrealUIMobileDB.minimap = {} end
  return UnrealUIMobileDB.minimap
end

-- ---------------------------------------------------------------------------
-- Diagnostics: the native minimap's children and regions, once per login.
-- ---------------------------------------------------------------------------
local function Describe(obj)
  local d = {}
  local ok, v = pcall(obj.GetName, obj)
  d.name = ok and v or nil
  ok, v = pcall(obj.GetObjectType, obj)
  d.type = ok and v or nil
  ok, v = pcall(obj.IsShown, obj)
  d.shown = ok and v and true or false
  ok, v = pcall(obj.GetWidth, obj)
  d.w = ok and tonumber(v) and math.floor(v * 10 + 0.5) / 10 or nil
  ok, v = pcall(obj.GetHeight, obj)
  d.h = ok and tonumber(v) and math.floor(v * 10 + 0.5) / 10 or nil
  if type(obj.GetTexture) == "function" then
    ok, v = pcall(obj.GetTexture, obj)
    d.texture = ok and v or nil
  end
  if type(obj.GetPoint) == "function" then
    local p, rel, rp, x, y
    ok, p, rel, rp, x, y = pcall(obj.GetPoint, obj, 1)
    if ok and p then
      local relName
      if rel then
        local okName, n = pcall(rel.GetName, rel)
        relName = okName and n or "?"
      end
      d.point = p .. " " .. tostring(relName) .. " " .. tostring(rp) .. " " ..
        tostring(x and math.floor(x * 10 + 0.5) / 10) .. " " ..
        tostring(y and math.floor(y * 10 + 0.5) / 10)
    end
  end
  return d
end

local function Scan(frame)
  local out = { self = Describe(frame), children = {}, regions = {} }
  local list = { pcall(frame.GetChildren, frame) }
  local i
  if list[1] then
    for i = 2, table.getn(list) do
      table.insert(out.children, Describe(list[i]))
    end
  end
  list = { pcall(frame.GetRegions, frame) }
  if list[1] then
    for i = 2, table.getn(list) do
      table.insert(out.regions, Describe(list[i]))
    end
  end
  return out
end

function mm.Diagnose()
  local log = { time = GetTime() }
  local names = { "MinimapCluster", "Minimap", "MinimapBackdrop" }
  local i
  for i = 1, table.getn(names) do
    local f = Global(names[i])
    if f then log[names[i]] = Scan(f) end
  end
  log.mask = mm.maskOk
  log.shape = mm.shapeShown
  log.clock = { flag = tostring(Global("TwentyFourHourTime")),
    text = mm.TimeText and mm.TimeText() }
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  UnrealUIDiagDB.mobileMinimap = log
end

-- ---------------------------------------------------------------------------
-- Square shape
-- ---------------------------------------------------------------------------
local function HideRegion(name)
  local r = Global(name)
  if not r then return end
  pcall(r.SetAlpha, r, 0)
  pcall(r.Hide, r)
end

-- "square" (default) or "round", per character.
function mm.Shape()
  return Saved().shape == "round" and "round" or "square"
end

-- The chosen mask and its frame art. Named Square from when it was the only
-- shape; the round one replaces the native ring art the same way.
function mm.Square()
  local minimap = Global("Minimap")
  if not minimap or type(minimap.SetMaskTexture) ~= "function" then return false end
  local isRound = mm.Shape() == "round"
  local mask = isRound and mm.roundMask or mm.maskPath
  if not pcall(minimap.SetMaskTexture, minimap, mask) then return false end

  local i
  for i = 1, table.getn(mm.ringRegions) do HideRegion(mm.ringRegions[i]) end

  if not mm.frame then mm.frame = minimap:CreateTexture(nil, "ARTWORK") end
  mm.frame:SetTexture(isRound and mm.ringPath or mm.framePath)
  local width = tonumber(minimap:GetWidth()) or 140
  local o = width * (isRound and mm.ringOffset or mm.frameOffset)
  mm.frame:ClearAllPoints()
  mm.frame:SetPoint("TOPLEFT", minimap, "TOPLEFT", -o, o)
  mm.frame:SetPoint("BOTTOMRIGHT", minimap, "BOTTOMRIGHT", o, -o)
  mm.frame:Show()
  mm.edge = o
  mm.shapeShown = mm.Shape()
  return true
end

-- From the Edit Mode panel: applied now, the anchor resized to the new frame.
function mm.SetShape(value)
  Saved().shape = value == "round" and "round" or nil
  if mm.shapeShown == mm.Shape() then return end
  mm.maskOk = nil
  pcall(mm.Setup)
  pcall(mm.SizeAnchor)
  pcall(mm.PlaceMap)
end

function mm.ShapeItems()
  local U = UnrealUI
  return {
    { value = "square", text = U.L("SETTINGS_MINIMAP_SHAPE_SQUARE") },
    { value = "round", text = U.L("SETTINGS_MINIMAP_SHAPE_CIRCLE") },
  }
end

function mm.BuildPanel(frame, contentTop, width)
  local U = UnrealUI
  local drop = U.CreateDropdown(frame, {
    name = "UnrealUIMobileMinimapShape",
    title = U.L("SETTINGS_MINIMAP_SHAPE"),
    width = width, height = 24, rowHeight = 20,
    value = mm.Shape(),
    items = mm.ShapeItems(),
    onChange = function(value) mm.SetShape(value) end,
  })
  drop.SetPoint("TOPLEFT", frame, "TOPLEFT", U.MoverPanelPad(), contentTop)
  local function Refresh() drop.SetValue(mm.Shape(), false) end
  return { drop }, Refresh
end

local function Shrink(button)
  mm.zoomSize = mm.zoomSize or {}
  local size = mm.zoomSize[button]
  if not size then
    local okW, w = pcall(button.GetWidth, button)
    local okH, h = pcall(button.GetHeight, button)
    w, h = okW and tonumber(w), okH and tonumber(h)
    if not w or not h or w <= 0 or h <= 0 then return end
    size = { w, h }
    mm.zoomSize[button] = size
  end
  local w, h = size[1] * mm.zoomShare, size[2] * mm.zoomShare
  local ok, now = pcall(button.GetWidth, button)
  if ok and now and math.abs(now - w) < 0.1 then return end
  pcall(button.SetWidth, button, w)
  pcall(button.SetHeight, button, h)
end

local function PinZoom(button, point, minimap, relPoint, y)
  local ok, p, rel, rp, px, py = pcall(button.GetPoint, button, 1)
  if ok and p == point and rel == minimap and rp == relPoint and px and py
    and math.abs(px) < 0.5 and math.abs(py - y) < 0.5
    and button:GetNumPoints() == 1 then
    return
  end
  pcall(button.ClearAllPoints, button)
  pcall(button.SetPoint, button, point, minimap, relPoint, 0, y)
end

-- Zoom buttons under the square, "-" at the bottom-left and "+" at the
-- bottom-right (apart, for touch), smaller than native (user request 2026-12-01/02).
-- Ticked, written only on change: the client's own HUD layout can put them back
-- at their native places and size (emulator 2026-12-14).
function mm.PlaceZoom()
  local minimap = Global("Minimap")
  local zoomIn, zoomOut = Global("MinimapZoomIn"), Global("MinimapZoomOut")
  if not minimap then return end
  local below = (mm.edge or 0) + mm.zoomGap
  if zoomIn then Shrink(zoomIn) end
  if zoomOut then Shrink(zoomOut) end
  if zoomIn then PinZoom(zoomIn, "TOPRIGHT", minimap, "BOTTOMRIGHT", -below) end
  if zoomOut then PinZoom(zoomOut, "TOPLEFT", minimap, "BOTTOMLEFT", -below) end
end

-- Modern WoW's + / - art (the desktop Modern WoW minimap's files), on the
-- native buttons' own state textures.
mm.zoomArt = {
  MinimapZoomIn = { "ZoomIn32", "ZoomIn32-over", "ZoomIn32-push", "ZoomIn32-disabled" },
  MinimapZoomOut = { "ZoomOut32", "ZoomOut32-over", "ZoomOut32-push", "ZoomOut32-disabled" },
}
local ZOOM_SETTERS = { "SetNormalTexture", "SetHighlightTexture",
  "SetPushedTexture", "SetDisabledTexture" }

function mm.StyleZoom()
  local name, files
  for name, files in pairs(mm.zoomArt) do
    local button = Global(name)
    if button then
      local i
      for i = 1, table.getn(ZOOM_SETTERS) do
        local setter = button[ZOOM_SETTERS[i]]
        if type(setter) == "function" then pcall(setter, button, ART .. files[i]) end
      end
    end
  end
end

-- ---------------------------------------------------------------------------
-- Rim icons: every round button around the map (the client's and other
-- addons') draws its icon inside the gold MiniMap-TrackingBorder ring (frame
-- scan 2026-12-01). That ring is hidden and the icon set on the HUD buttons'
-- dark disc under their small ring, as the open / close button. Owners never
-- learn of it: their frames, scripts and placement are left alone.
-- ---------------------------------------------------------------------------
mm.rimNames = {
  "MiniMapTrackingFrame", "MiniMapMailFrame", "MiniMapBattlefieldFrame",
  "MiniMapMeetingStoneFrame", "LFTMinimapButton", "OOBR_Minimap",
  "unrealMapMinimapButton", "UnrealQuestMinimapButton",
}
mm.rimRing = 0.95   -- ring side / button side (the native ring's drawn size)
mm.rimIcon = 0.78   -- icon side / disc side: its corners tuck under the ring
mm.rimStyled = {}

local function TextureOf(region)
  local ok, path = pcall(region.GetTexture, region)
  if ok and type(path) == "string" then return path end
  ok, path = pcall(region.GetName, region)
  if ok and type(path) == "string" then return path end
  return ""
end

local function IsRing(path)
  return string.find(string.lower(path), "trackingborder", 1, true) ~= nil
end

local function IsHighlight(path)
  return string.find(string.lower(path), "highlight", 1, true) ~= nil
end

-- The dark backing disc (UI-Minimap-Background) is larger than some icons
-- (OOBR_Minimap): never take it for the picture.
local function IsBacking(path)
  return string.find(string.lower(path), "background", 1, true) ~= nil
end

-- The ring and the icon among a button's texture regions.
local function RimParts(button)
  local list = { pcall(button.GetRegions, button) }
  if not list[1] then return nil end
  local ring, icon, iconArea
  local i
  for i = 2, table.getn(list) do
    local r = list[i]
    local okType, kind = pcall(r.GetObjectType, r)
    if okType and kind == "Texture" then
      local path = TextureOf(r)
      if IsRing(path) then
        ring = r
      elseif not IsHighlight(path) and not IsBacking(path) then
        local w = tonumber(r:GetWidth()) or 0
        if not iconArea or w > iconArea then icon, iconArea = r, w end
      end
    end
  end
  return ring, icon
end

function mm.StyleRimButton(button)
  local ring, icon = RimParts(button)
  if not ring then return false end
  local size = tonumber(button:GetWidth()) or 0
  if size <= 0 then return false end
  local S = size * mm.rimRing
  local disc = S * (round and round.ringDisc or 0.875)
  local st = {
    ring = ring,
    bed = button:CreateTexture(nil, "BACKGROUND"),
    rim = button:CreateTexture(nil, "OVERLAY"),
  }
  st.bed:SetTexture("Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\hud-menu-disc")
  st.bed:SetWidth(disc)
  st.bed:SetHeight(disc)
  st.bed:SetPoint("CENTER", button, "CENTER", 0, 0)
  st.rim:SetTexture(round and round.ringPath or
    "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\small-spell-ring")
  st.rim:SetWidth(S)
  st.rim:SetHeight(S)
  st.rim:SetPoint("CENTER", button, "CENTER", 0, 0)
  if icon then
    st.icon = icon -- quickminimap.lua shows the same picture
    pcall(icon.SetDrawLayer, icon, "ARTWORK")
    pcall(icon.ClearAllPoints, icon)
    pcall(icon.SetPoint, icon, "CENTER", button, "CENTER", 0, 0)
    pcall(icon.SetWidth, icon, disc * mm.rimIcon)
    pcall(icon.SetHeight, icon, disc * mm.rimIcon)
  end
  mm.rimStyled[button] = st
  return true
end

-- Ticked: buttons appear late, and owners may show their ring again.
function mm.StyleRim()
  local i
  for i = 1, table.getn(mm.rimNames) do
    local button = Global(mm.rimNames[i])
    if button and not mm.rimStyled[button] then pcall(mm.StyleRimButton, button) end
  end
  local button, st
  for button, st in pairs(mm.rimStyled) do
    if Shown(st.ring) then
      pcall(st.ring.SetAlpha, st.ring, 0)
      pcall(st.ring.Hide, st.ring)
    end
  end
end

-- The day / night dial is one ringed picture with no plain icon to keep; the
-- desktop Modern WoW minimap drops it too.
function mm.HideClock()
  local clock = Global("GameTimeFrame")
  if clock and Shown(clock) then
    pcall(clock.EnableMouse, clock, false)
    pcall(clock.Hide, clock)
  end
end

-- ---------------------------------------------------------------------------
-- Open / close
-- ---------------------------------------------------------------------------
function mm.Target()
  return Global("MinimapCluster") or Global("Minimap")
end

function mm.IsOpen()
  return not Saved().hidden
end

-- MinimapCluster:Hide() reports hidden but its children keep drawing on this
-- client (emulator 2026-12-01), so each shown frame and region under it is
-- hidden itself, plus UIParent frames anchored to the map (rim buttons other
-- addons park there). Only what this file hid is shown again.
mm.closed = {}
mm.closedSet = {}

local function Collect(frame, out, depth)
  table.insert(out, frame)
  local list = { pcall(frame.GetRegions, frame) }
  local i
  if list[1] then
    for i = 2, table.getn(list) do table.insert(out, list[i]) end
  end
  if depth >= 4 then return end
  list = { pcall(frame.GetChildren, frame) }
  if list[1] then
    for i = 2, table.getn(list) do Collect(list[i], out, depth + 1) end
  end
end

-- A frame's rect in screen pixels (rect getters are in its own units).
local function ScreenRect(f)
  local okL, l = pcall(f.GetLeft, f)
  local okR, r = pcall(f.GetRight, f)
  local okT, t = pcall(f.GetTop, f)
  local okB, b = pcall(f.GetBottom, f)
  if not (okL and okR and okT and okB and l and r and t and b) then return nil end
  local s = Scale(f)
  return l * s, r * s, t * s, b * s
end

-- The screen rect, in pixels, a finger needs for the map: the open map's
-- anchor (zone bar, map, zoom row), or the zone bar alone while closed. The
-- right stick grown during auto-run keeps off it (cameratouch.lua).
function mm.TouchRect()
  local minimap = Global("Minimap")
  local f = mm.button
  if minimap and Shown(minimap) then f = mm.anchor or minimap end
  if not f then return nil end
  return ScreenRect(f)
end

-- Edit Mode ----------------------------------------------------------------

mm.moverId = "mobileminimap"
mm.factor = 1

-- Whether the player moved or scaled it.
function mm.Moved()
  if mm.factor ~= 1 then return true end
  local U = UnrealUI
  if not mm.anchor or not U or type(U.GetPosition) ~= "function" then return false end
  return U.GetPosition(mm.moverId) ~= nil
end

function mm.Rescale(factor)
  mm.factor = factor
  local cluster = Global("MinimapCluster")
  if not cluster then return end
  pcall(cluster.SetScale, cluster, mm.clusterScale * factor)
  if not mm.registering then
    pcall(mm.PlaceMap)
    if mm.button then pcall(mm.LayoutButton) end
  end
end

-- The anchor covers the zone bar, the framed map and the zoom row, measured at
-- 100%. Registered once the profile is loaded.
function mm.Anchor(cluster, minimap)
  local U = UnrealUI
  if mm.anchor or not U or not U.db or type(U.RegisterMover) ~= "function" then
    return mm.anchor
  end
  local unit = Scale(minimap) / Scale(UIParent)
  local side = tonumber(minimap:GetWidth())
  if not side or side <= 0 then return nil end
  local W = (side + 2 * (mm.edge or 0)) * unit
  local x, y = -(W * mm.screenRight + mm.rightGap), -W * mm.screenTop

  local anchor = CreateFrame("Frame", "UnrealUIMobileMinimapAnchor", UIParent)
  anchor:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", x, y)
  mm.anchor = anchor
  mm.SizeAnchor()
  mm.clusterScale = tonumber(cluster:GetScale()) or 1
  mm.registering = true
  U.RegisterMover(mm.moverId, anchor, {
    label = U.L("MOVER_LABEL_MINIMAP"),
    default = { point = "TOPRIGHT", relativePoint = "TOPRIGHT", x = x, y = y },
    inputStrata = "HIGH",
    scalable = true,
    onScale = mm.Rescale,
    resettable = true,
  })
  mm.registering = nil
  if type(U.RegisterMoverPanel) == "function" then
    U.RegisterMoverPanel(mm.moverId, {
      name = "UnrealUIMobileMinimapMoverSettings",
      width = 220 + U.MoverPanelPad() * 2,
      height = 70,
      build = mm.BuildPanel,
      title = function() return U.L("MOVER_LABEL_MINIMAP") end,
    })
  end
  return anchor
end

-- The anchor's size at 100%, from the framed map of the current shape.
function mm.SizeAnchor()
  local anchor, minimap = mm.anchor, Global("Minimap")
  if not anchor or not minimap then return end
  local unit = Scale(minimap) / Scale(UIParent) / (mm.factor or 1)
  local side = tonumber(minimap:GetWidth())
  if not side or side <= 0 then return end
  local W = (side + 2 * (mm.edge or 0)) * unit
  local zoomIn = Global("MinimapZoomIn")
  local row = zoomIn and tonumber(zoomIn:GetHeight()) or 20
  anchor:SetWidth(W)
  anchor:SetHeight(W * (1 + mm.barHeight * (1 - 2 * mm.barEdge))
    + (mm.zoomGap + row) * unit)
  mm.baseWidth = W
end

-- The map on its anchor (by default the screen's top right corner), its zone
-- bar above it. The whole cluster moves, so whatever hangs on it or on the map
-- follows.
function mm.PlaceMap()
  local cluster, minimap = Global("MinimapCluster"), Global("Minimap")
  if not cluster or not minimap then return end
  local anchor = mm.Anchor(cluster, minimap)
  local _, cr, ct = ScreenRect(cluster)
  local ml, mr, mt = ScreenRect(minimap)
  if not cr or not mr then return end
  local ms, cs = Scale(minimap), Scale(cluster)
  local edge = (mm.edge or 0) * ms
  local W = mr - ml + 2 * edge
  local right = edge
  local top = W * mm.barHeight * (1 - 2 * mm.barEdge) + edge
  -- Before the anchor exists: the same default place, from the screen.
  if not anchor then
    right = right + W * mm.screenRight + mm.rightGap * Scale(UIParent)
    top = top + W * mm.screenTop
  end
  local to = anchor or UIParent
  -- The map's inset in the cluster does not change as the cluster moves.
  local x = (cr - mr - right) / cs
  local y = (ct - mt - top) / cs
  local ok, point, rel, relPoint, px, py = pcall(cluster.GetPoint, cluster, 1)
  if ok and point == "TOPRIGHT" and rel == to and relPoint == "TOPRIGHT"
    and px and py and math.abs(px - x) < 0.5 and math.abs(py - y) < 0.5 then
    return
  end
  pcall(cluster.ClearAllPoints, cluster)
  pcall(cluster.SetPoint, cluster, "TOPRIGHT", to, "TOPRIGHT", x, y)
end

-- The native buff / debuff row ends right beside the map: its stock anchor
-- leaves room for the larger native cluster (user request 2026-12-04). Desktop
-- modules\buffframe.lua is off on mobile.
mm.buffFrames = { BuffFrame = true, TemporaryEnchantFrame = true }
mm.buffGap = 10  -- UIParent units between the row and the map or its bar

-- Its icons are 15% smaller than native (user request 2026-12-04).
mm.auraShare = 0.85
mm.auraSizes = {}  -- region name -> its native { w, h }, read before any write
mm.buffMoverId = "mobilebuffs"
mm.buffFactor = 1  -- Edit Mode's scale
-- The debuffs have their own anchor and scale (user request 2026-12-20).
mm.debuffMoverId = "mobiledebuffs"
mm.debuffFactor = 1
-- Each anchor's layout at 100%, as desktop modules\buffframe.lua reserves it:
-- two rows of buffs, one of debuffs.
mm.auraColumns, mm.auraRows = 8, 2
-- Between icons, in the buttons' units. A row's gap holds the duration text,
-- which keeps its size when Edit Mode makes the icons smaller.
mm.auraGap, mm.auraRowGap = 3, 21
mm.auraUnit = 1    -- a button's scale / UIParent's
mm.buffInset = 15  -- UIParent units above the first row, where it always sat

function mm.RowGap(factor)
  return mm.auraRowGap * math.max(1, factor)
end

-- Dimensions rather than SetScale, which a Button does not honour here. Each
-- button's icon and border are sized with it.
function mm.ShrinkAura(button, factor)
  local parts = { button, button .. "Icon", button .. "Border" }
  local i
  for i = 1, 3 do
    local name = parts[i]
    local obj = Global(name)
    if obj and not mm.auraSizes[name] then
      local okW, w = pcall(obj.GetWidth, obj)
      local okH, h = pcall(obj.GetHeight, obj)
      w, h = okW and tonumber(w), okH and tonumber(h)
      if w and h and w > 0 and h > 0 then mm.auraSizes[name] = { w, h } end
    end
  end
  for i = 1, 3 do
    local obj, size = Global(parts[i]), mm.auraSizes[parts[i]]
    if obj and size then
      local ok, w = pcall(obj.GetWidth, obj)
      local want = size[1] * mm.auraShare * factor
      if ok and w and math.abs(w - want) > 0.1 then
        pcall(obj.SetWidth, obj, want)
        pcall(obj.SetHeight, obj, size[2] * mm.auraShare * factor)
      end
    end
  end
end

-- BuffButton16-23 are the debuffs (WORKING_SOURCE, as modules\buffframe.lua).
mm.auraButtons = { "TempEnchant1", "TempEnchant2" }
mm.debuffButtons = {}
do
  local i
  for i = 0, 15 do table.insert(mm.auraButtons, "BuffButton" .. i) end
  for i = 16, 23 do table.insert(mm.debuffButtons, "BuffButton" .. i) end
end

function mm.ShrinkAuras()
  local i
  for i = 1, table.getn(mm.auraButtons) do
    mm.ShrinkAura(mm.auraButtons[i], mm.buffFactor)
  end
  for i = 1, table.getn(mm.debuffButtons) do
    mm.ShrinkAura(mm.debuffButtons[i], mm.debuffFactor)
  end
end

-- The client hangs every button on BuffFrame; the debuffs are re-hung on their
-- own anchor, in one row leftwards from its top right corner.
function mm.PlaceDebuffs()
  local anchor = mm.debuffAnchor
  if not anchor then return end
  local i
  for i = 1, table.getn(mm.debuffButtons) do
    local name = mm.debuffButtons[i]
    local button, native = Global(name), mm.auraSizes[name]
    if button and native then
      local x = -(i - 1) * (native[1] * mm.auraShare + mm.auraGap) * mm.debuffFactor
      local ok, point, rel, _, px, py = pcall(button.GetPoint, button, 1)
      if not (ok and point == "TOPRIGHT" and rel == anchor and px and py
        and math.abs(px - x) < 0.5 and math.abs(py) < 0.5) then
        pcall(button.ClearAllPoints, button)
        pcall(button.SetPoint, button, "TOPRIGHT", anchor, "TOPRIGHT", x, 0)
      end
    end
  end
end

-- The mobile client's BuffFrame_UpdateLayout hangs each button on BuffFrame in
-- columns 10 units apart at its native size (measured 2026-12-11: 56 wide,
-- TempEnchant2 at x -66), so shrunken icons end up far apart. Each column
-- offset is scaled down to leave mm.auraGap between buttons (user request
-- 2026-12-11). The rows are laid from the anchor's top, mm.RowGap apart, so
-- they fill the Edit Mode anchor (user request 2026-12-28): the client's own
-- first row starts well below BuffFrame's top.
mm.auraNativeGap = 10
mm.auraPlaces = {}  -- button name -> the client's offsets and our last write

-- The client's offsets of one button: anything but our own last write.
function mm.ReadAura(name)
  local button = Global(name)
  if not button or not mm.auraSizes[name] then return nil end
  -- This client reads y back in SetPoint's own sign (same measurement).
  local ok, point, rel, relPoint, x, y = pcall(button.GetPoint, button, 1)
  if not ok or not point or not x or not y then return nil end
  if rel ~= "BuffFrame" and rel ~= Global("BuffFrame") then return nil end
  local place = mm.auraPlaces[name]
  if not place then
    place = {}
    mm.auraPlaces[name] = place
  end
  if not place.wantX or math.abs(x - place.wantX) > 0.05
    or math.abs(y - place.wantY) > 0.05 then
    place.nativeX, place.nativeY = x, y
  end
  place.point, place.rel, place.relPoint = point, rel, relPoint
  place.x, place.y = x, y
  return place, button
end

-- The client's first row and row pitch, from the shown buttons only: a hidden
-- one may keep an old place. The pitch is unknown until a second row shows.
function mm.ReadAuraRows()
  local top, pitch, i = nil, nil, nil
  for i = 1, table.getn(mm.auraButtons) do
    local place, button = mm.ReadAura(mm.auraButtons[i])
    if place and Shown(button) and (not top or place.nativeY > top) then
      top = place.nativeY
    end
  end
  if not top then return end
  for i = 1, table.getn(mm.auraButtons) do
    local name = mm.auraButtons[i]
    local place, button = mm.auraPlaces[name], Global(name)
    if place and button and Shown(button) then
      local drop = top - place.nativeY
      if drop > 1 and (not pitch or drop < pitch) then pitch = drop end
    end
  end
  mm.auraTop, mm.auraPitch = top, pitch
end

-- `lift` is BuffFrame's top above the anchor's, `height` BuffFrame's own, both
-- in the button's units.
function mm.TightenAura(name, lift, height)
  local place, button = mm.auraPlaces[name], Global(name)
  local native = mm.auraSizes[name]
  if not place or not button or not native then return end
  local factor = mm.buffFactor
  local x = place.nativeX * factor
    * (native[1] * mm.auraShare + mm.auraGap) / (native[1] + mm.auraNativeGap)
  local y = place.y
  if mm.auraTop and lift then
    local row = 0
    if mm.auraPitch then
      row = math.max(0, math.floor((mm.auraTop - place.nativeY) / mm.auraPitch + 0.5))
    end
    local side = native[2] * mm.auraShare * factor
    -- From the button's top edge to the points it hangs by.
    y = -lift - row * (side + mm.RowGap(factor))
    if string.find(place.point, "BOTTOM") then y = y - side
    elseif not string.find(place.point, "TOP") then y = y - side / 2 end
    local to = place.relPoint or place.point
    if string.find(to, "BOTTOM") then y = y + height
    elseif not string.find(to, "TOP") then y = y + height / 2 end
  end
  place.wantX, place.wantY = x, y
  if math.abs(place.x - x) > 0.05 or math.abs(place.y - y) > 0.05 then
    pcall(button.ClearAllPoints, button)
    pcall(button.SetPoint, button, place.point, place.rel, place.relPoint, x, y)
  end
end

function mm.TightenAuras()
  mm.ReadAuraRows()
  local frame, first = Global("BuffFrame"), Global("BuffButton0")
  local lift, height, i
  if frame and first and mm.buffAnchor then
    local _, _, top = ScreenRect(frame)
    local _, _, anchorTop = ScreenRect(mm.buffAnchor)
    local ok, h = pcall(frame.GetHeight, frame)
    if top and anchorTop and ok and tonumber(h) then
      lift = (top - anchorTop) / Scale(first)
      height = h * Scale(frame) / Scale(first)
    end
  end
  for i = 1, table.getn(mm.auraButtons) do
    mm.TightenAura(mm.auraButtons[i], lift, height)
  end
  mm.PlaceDebuffs()
end

-- Straight after each client layout, so the wide spacing never shows.
function mm.HookAuraLayout()
  if mm.auraHooked or type(hooksecurefunc) ~= "function"
    or not Global("BuffFrame_UpdateLayout") then
    return
  end
  mm.auraHooked = pcall(hooksecurefunc, "BuffFrame_UpdateLayout", mm.TightenAuras)
end

-- The name of the frame `f` hangs on.
local function RelativeName(f)
  local ok, _, rel = pcall(f.GetPoint, f, 1)
  if not ok or not rel then return nil end
  if type(rel) == "string" then return rel end
  local okName, name = pcall(rel.GetName, rel)
  return okName and name or nil
end

-- Where the client has the two containers, before the first write: each one's
-- offset from their common top right corner. UIParent units.
function mm.CaptureBuffs()
  local found, right, top = {}, nil, nil
  local name
  for name in pairs(mm.buffFrames) do
    local f = Global(name)
    if f then
      local _, r, t = ScreenRect(f)
      if r then
        table.insert(found, { frame = f, right = r, top = t })
        if not right or r > right then right = r end
        if not top or t > top then top = t end
      end
    end
  end
  if not right then return false end
  local ui = Scale(UIParent)
  local i
  for i = 1, table.getn(found) do
    local e = found[i]
    e.x, e.y = (e.right - right) / ui, (e.top - top) / ui
  end
  mm.buffRoots = found
  return true
end

-- The containers on the anchor. One hanging on the other is left to follow it.
function mm.DriveBuffs()
  local anchor = mm.buffAnchor
  if not anchor then return end
  local ui = Scale(UIParent)
  local i
  for i = 1, table.getn(mm.buffRoots) do
    local e = mm.buffRoots[i]
    local f = e.frame
    local hung = RelativeName(f)
    if not (hung and mm.buffFrames[hung]) then
      local unit = ui / Scale(f) * mm.buffFactor
      local x, y = e.x * unit, e.y * unit
      local ok, point, rel, _, px, py = pcall(f.GetPoint, f, 1)
      if not (ok and point == "TOPRIGHT" and rel == anchor and px and py
        and math.abs(px - x) < 0.5 and math.abs(py - y) < 0.5) then
        pcall(f.ClearAllPoints, f)
        pcall(f.SetPoint, f, "TOPRIGHT", anchor, "TOPRIGHT", x, y)
      end
    end
  end
end

-- An anchor's height for `rows`, in its own units: `factor` is its scale.
function mm.SizeAuraAnchor(anchor, rows, factor)
  if not anchor then return end
  anchor:SetHeight(rows * (mm.auraSide + mm.RowGap(factor) * mm.auraUnit / factor))
end

function mm.RescaleBuffs(factor)
  mm.buffFactor = factor
  pcall(mm.SizeAuraAnchor, mm.buffAnchor, mm.auraRows, factor)
  pcall(mm.ShrinkAuras)
  if not mm.registeringBuffs then pcall(mm.DriveBuffs) end
  pcall(mm.TightenAuras)
end

function mm.RescaleDebuffs(factor)
  mm.debuffFactor = factor
  pcall(mm.SizeAuraAnchor, mm.debuffAnchor, 1, factor)
  pcall(mm.ShrinkAuras)
  pcall(mm.PlaceDebuffs)
end

-- Its default place is right under the two buff rows.
function mm.DebuffAnchor(U, x)
  local y = -mm.buffInset
    - mm.auraRows * (mm.auraSide + mm.auraRowGap * mm.auraUnit)
  local anchor = CreateFrame("Frame", "UnrealUIMobileDebuffAnchor", UIParent)
  anchor:SetWidth(mm.AuraWidth())
  mm.SizeAuraAnchor(anchor, 1, 1)
  anchor:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", x, y)
  mm.debuffAnchor = anchor
  U.RegisterMover(mm.debuffMoverId, anchor, {
    label = U.L("MOVER_LABEL_DEBUFFS"),
    default = { point = "TOPRIGHT", relativePoint = "TOPRIGHT", x = x, y = y },
    inputStrata = "HIGH",
    scalable = true,
    onScale = mm.RescaleDebuffs,
    resettable = true,
  })
end

-- Until the player moves it, the debuff anchor stays under the buff anchor.
function mm.FollowBuffs()
  local anchor = mm.debuffAnchor
  local _, right, top = ScreenRect(mm.buffAnchor)
  local _, uiRight, uiTop = ScreenRect(UIParent)
  if not anchor or not right or not uiRight then return end
  local drop = mm.auraRows * (mm.auraSide * mm.buffFactor
    + mm.RowGap(mm.buffFactor) * mm.auraUnit)
  local ui = Scale(UIParent)
  local unit = ui / Scale(anchor)
  local x = (right - uiRight) / ui * unit
  local y = ((top - uiTop) / ui - drop) * unit
  local ok, point, rel, _, px, py = pcall(anchor.GetPoint, anchor, 1)
  if ok and point == "TOPRIGHT" and rel == UIParent and px and py
    and math.abs(px - x) < 0.5 and math.abs(py - y) < 0.5 then
    return
  end
  anchor:ClearAllPoints()
  anchor:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", x, y)
end

function mm.AuraWidth()
  return mm.auraColumns * mm.auraSide
    + (mm.auraColumns - 1) * mm.auraGap * mm.auraUnit
end

-- Registered once the profile is loaded and the containers are readable.
function mm.BuffAnchor()
  local U = UnrealUI
  if mm.buffAnchor or not mm.anchor or not U or type(U.RegisterMover) ~= "function"
    or not mm.CaptureBuffs() then
    return mm.buffAnchor
  end
  local button = Global("BuffButton0")
  local native = mm.auraSizes.BuffButton0
  if button then mm.auraUnit = Scale(button) / Scale(UIParent) end
  mm.auraSide = (native and native[1] or 30) * mm.auraShare * mm.auraUnit
  local x = -(mm.rightGap + mm.baseWidth + mm.buffGap)
  local anchor = CreateFrame("Frame", "UnrealUIMobileBuffAnchor", UIParent)
  anchor:SetWidth(mm.AuraWidth())
  mm.SizeAuraAnchor(anchor, mm.auraRows, 1)
  anchor:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", x, -mm.buffInset)
  mm.buffAnchor = anchor
  mm.registeringBuffs = true
  U.RegisterMover(mm.buffMoverId, anchor, {
    label = U.L("MOVER_LABEL_BUFF_ROW"),
    default = { point = "TOPRIGHT", relativePoint = "TOPRIGHT", x = x,
      y = -mm.buffInset },
    inputStrata = "HIGH",
    scalable = true,
    onScale = mm.RescaleBuffs,
    resettable = true,
  })
  mm.registeringBuffs = nil
  mm.DebuffAnchor(U, x)
  return anchor
end

-- Until the player moves it, the anchor ends the row just left of the map.
function mm.FollowMap(minimap)
  local left = ScreenRect(minimap)
  if not left then return end
  left = left - (mm.edge or 0) * Scale(minimap)
  local barLeft = ScreenRect(mm.button) -- a long zone name grows the bar
  if barLeft and barLeft < left then left = barLeft end
  local _, uiRight = ScreenRect(UIParent)
  if not uiRight then return end
  local ui = Scale(UIParent)
  -- A map moved in Edit Mode does not take the row with it.
  if mm.Moved() then left = uiRight - (mm.rightGap + mm.baseWidth) * ui end
  local anchor = mm.buffAnchor
  local unit = ui / Scale(anchor)
  local x = ((left - uiRight) / ui - mm.buffGap) * unit
  local y = -mm.buffInset * unit
  local ok, point, rel, _, px, py = pcall(anchor.GetPoint, anchor, 1)
  if ok and point == "TOPRIGHT" and rel == UIParent and px and py
    and math.abs(px - x) < 0.5 and math.abs(py - y) < 0.5 then
    return
  end
  anchor:ClearAllPoints()
  anchor:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", x, y)
end

function mm.PlaceBuffs()
  local minimap = Global("Minimap")
  if not minimap or not mm.button or not mm.BuffAnchor() then return end
  local U = UnrealUI
  -- Never under a drag: Edit Mode holds the anchor then.
  if not U.IsUnlocked() and not U.GetPosition(mm.buffMoverId) then
    mm.FollowMap(minimap)
  end
  if not U.IsUnlocked() and not U.GetPosition(mm.debuffMoverId) then
    mm.FollowBuffs()
  end
  mm.DriveBuffs()
  mm.HookAuraLayout()
  mm.TightenAuras()
end

-- Beside the map now, so the close scan below must not take the row for rim
-- buttons.
local function IsAura(f)
  local ok, name = pcall(f.GetName, f)
  if not ok or type(name) ~= "string" then return false end
  return mm.buffFrames[name] or string.find(name, "^BuffButton") ~= nil
    or string.find(name, "^TempEnchant") ~= nil
    -- The durability figure's anchor (durability.lua), wherever it is moved.
    or name == "UnrealUIMobileDurabilityAnchor"
end

-- UIParent's direct children that are rim buttons: anchored to the map, or
-- small and centred on the map's area (another addon's button may anchor
-- elsewhere). Once per close.
mm.rimMax = 80    -- largest rim button side, UIParent units

-- By name too: a walked frame may come back in another wrapper.
local function IsBar(f)
  if f == mm.button then return true end
  local ok, name = pcall(f.GetName, f)
  return ok and name == "UnrealUIMobileMinimapToggle"
end

function mm.AnchoredOutside(out)
  local roots = {}
  local names = { "MinimapCluster", "Minimap", "MinimapBackdrop" }
  local i
  for i = 1, table.getn(names) do
    local f = Global(names[i])
    if f then roots[f] = true end
  end
  local minimap = Global("Minimap")
  local ml, mr, mt, mb
  if minimap then ml, mr, mt, mb = ScreenRect(minimap) end
  local ui = Scale(UIParent)
  local pad = mm.rimMax * ui * 0.5 + (mm.edge or 0) * (minimap and Scale(minimap) or 1)
  local list = { pcall(UIParent.GetChildren, UIParent) }
  if not list[1] then return end
  for i = 2, table.getn(list) do
    local f = list[i]
    -- Not the full screen chat's close X (chat.lua), which sits over the map.
    local named, name = pcall(f.GetName, f)
    local chatOwn = named and type(name) == "string"
      and string.find(name, "^UnrealUIMobileChat")
    if not chatOwn and not IsBar(f) and not IsAura(f) and Shown(f) then
      local ok, _, rel = pcall(f.GetPoint, f, 1)
      local take = ok and rel and roots[rel]
      if not take and ml and not mm.Moved() then
        local l, r, t, b = ScreenRect(f)
        if l and r - l <= mm.rimMax * ui and t - b <= mm.rimMax * ui then
          local cx, cy = (l + r) / 2, (t + b) / 2
          take = cx >= ml - pad and cx <= mr + pad and cy <= mt + pad and cy >= mb - pad
        end
      end
      if take then Collect(f, out, 1) end
    end
  end
end

function mm.HideAll(scanOutside)
  local cluster = mm.Target()
  if not cluster then return end
  local list = {}
  Collect(cluster, list, 0)
  if scanOutside then mm.AnchoredOutside(list) end
  local i
  for i = 1, table.getn(mm.closed) do table.insert(list, mm.closed[i]) end
  for i = 1, table.getn(list) do
    local obj = list[i]
    if obj ~= mm.button and Shown(obj) then
      pcall(obj.Hide, obj)
      if not mm.closedSet[obj] then
        mm.closedSet[obj] = true
        table.insert(mm.closed, obj)
      end
    end
  end
end

function mm.ShowAll()
  local i
  for i = 1, table.getn(mm.closed) do
    local obj = mm.closed[i]
    pcall(obj.Show, obj)
  end
  mm.closed = {}
  mm.closedSet = {}
  -- The ring art stays off on the square map.
  if mm.maskOk then
    for i = 1, table.getn(mm.ringRegions) do HideRegion(mm.ringRegions[i]) end
  end
  mm.HideNativeZone()
  -- Addon buttons stay in the Quick Menu (quickminimap.lua).
  local icons = M.quickActions and M.quickActions.mapIcons
  if icons then pcall(icons.HideAddons) end
end

function mm.Apply(changed)
  -- Also closed under the full screen chat (chat.lua), without saving that.
  local open = mm.IsOpen() and not (M.chat and M.chat.full)
  if open then
    if changed or table.getn(mm.closed) > 0 then mm.ShowAll() end
  else
    -- Re-checked every tick: the client re-shows some of its own frames.
    -- Other addons' rim buttons may appear late: rescan every 5 ticks.
    mm.scanTick = (mm.scanTick or 0) + 1
    mm.HideAll(changed or mm.scanTick >= 5)
    if changed or mm.scanTick >= 5 then mm.scanTick = 0 end
  end
  if mm.button then mm.ShowState(open) end
end

function mm.Toggle()
  local saved = Saved()
  saved.hidden = not saved.hidden or nil
  mm.Apply(true)
end

-- The bar shows the zone name itself.
function mm.HideNativeZone()
  if not mm.button then return end
  HideRegion("MinimapZoneText")
  local zone = Global("MinimapZoneTextButton")
  if zone and Shown(zone) then
    pcall(zone.EnableMouse, zone, false)
    pcall(zone.Hide, zone)
  end
end

function mm.BuildButton()
  local b = CreateFrame("Button", "UnrealUIMobileMinimapToggle", UIParent)
  b:SetFrameStrata("MEDIUM")
  b:EnableMouse(true)
  -- Left cap, middle, right cap of one picture.
  b.slices = {}
  local i
  for i = 1, 3 do b.slices[i] = b:CreateTexture(nil, "BACKGROUND") end
  b.arrow = b:CreateTexture(nil, "ARTWORK")
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  b.text:SetTextColor(1, 0.82, 0)
  pcall(b.text.SetShadowColor, b.text, 0, 0, 0, 1)
  pcall(b.text.SetShadowOffset, b.text, 1, -1)
  b:SetScript("OnClick", function() mm.Toggle() end)
  mm.button = b
  return b
end

function mm.ShowState(open)
  local b = mm.button
  if b.open == open then return end
  b.open = open
  local path = mm.barPath .. (open and "open" or "closed")
  local cap = mm.barCap
  local i
  for i = 1, 3 do b.slices[i]:SetTexture(path) end
  b.slices[1]:SetTexCoord(0, cap, 0, 1)
  b.slices[2]:SetTexCoord(cap, 1 - cap, 0, 1)
  b.slices[3]:SetTexCoord(1 - cap, 1, 0, 1)
  -- The arrow says what a tap does: up closes, down opens.
  b.arrow:SetTexture(mm.barPath .. (open and "arrow-up" or "arrow-down"))
end

-- FontString:SetFont can draw larger than a font object at the same number,
-- so the factor is measured once.
function mm.FontRecord()
  if mm.fontRecord then return mm.fontRecord end
  local record = { path = "Fonts\\FRIZQT__.TTF", factor = 1 }
  local text = mm.button.text
  pcall(function()
    text:SetText("The Crossroads")
    local path, base = text:GetFont()
    base = tonumber(base)
    if type(path) == "string" and string.find(string.lower(path), "fonts[\\/]") then
      record.path = path
    end
    if not base or base <= 0 then return end
    local before = tonumber(text:GetStringWidth()) or 0
    text:SetFont(record.path, base * 2)
    local after = tonumber(text:GetStringWidth()) or 0
    if before > 0 and after > before * 1.05 then
      record.factor = (before * 2) / after
    end
  end)
  mm.fontRecord = record
  return record
end

function mm.ZoneName()
  local ok, zone
  if type(GetMinimapZoneText) == "function" then
    ok, zone = pcall(GetMinimapZoneText)
    if ok and type(zone) == "string" and zone ~= "" then return zone end
  end
  if type(GetZoneText) == "function" then
    ok, zone = pcall(GetZoneText)
    if ok and type(zone) == "string" then return zone end
  end
  return ""
end

-- Over the map, open or closed, so the bar never moves under the finger. A
-- long name shrinks, then the bar grows to the left.
function mm.LayoutButton()
  local b = mm.button
  local minimap = Global("Minimap")
  if not minimap then return end
  local r = Scale(minimap) / Scale(b)
  local edge = (mm.edge or 0) * r
  local W = (tonumber(minimap:GetWidth()) or 140) * r + 2 * edge
  local zone = mm.ZoneName()
  if b.zone == zone and b.mapWidth == W then return end
  b.zone, b.mapWidth = zone, W

  local record = mm.FontRecord()
  local function SetSize(size)
    pcall(b.text.SetFont, b.text, record.path, math.max(7, math.floor(size * record.factor + 0.5)))
  end
  local size = W * mm.barFont
  local room = W * (1 - 2 * mm.barPad - mm.barArrow - 0.03)
  SetSize(size)
  b.text:SetText(zone)
  local drawn = tonumber(b.text:GetStringWidth()) or 0
  if drawn > room then
    size = size * math.max(mm.barFontMin, room / drawn)
    SetSize(size)
    drawn = tonumber(b.text:GetStringWidth()) or 0
  end
  local width = W + math.max(0, drawn - room)
  local H = W * mm.barHeight

  b:SetWidth(width)
  b:SetHeight(H + W * mm.barTouch)
  b:ClearAllPoints()
  -- Sunk by the art's margin, so the drawn bar touches the frame.
  b:SetPoint("BOTTOMRIGHT", minimap, "TOPRIGHT", edge, edge - H * mm.barEdge)

  local cap = H * mm.barCapAspect
  local left, mid, right = b.slices[1], b.slices[2], b.slices[3]
  local i
  for i = 1, 3 do
    b.slices[i]:ClearAllPoints()
    b.slices[i]:SetHeight(H)
  end
  left:SetWidth(cap)
  left:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
  mid:SetWidth(width - 2 * cap)
  mid:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", cap, 0)
  right:SetWidth(cap)
  right:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)

  local arrow = W * mm.barArrow
  b.arrow:SetWidth(arrow)
  b.arrow:SetHeight(arrow)
  b.arrow:ClearAllPoints()
  b.arrow:SetPoint("CENTER", b, "BOTTOMRIGHT", -W * mm.barPad, H * 0.5)
  b.text:ClearAllPoints()
  b.text:SetPoint("CENTER", b, "BOTTOMLEFT",
    W * mm.barPad + (width - W + room) * 0.5, H * 0.5)
end

-- ---------------------------------------------------------------------------
-- The unrealUI logo by the map (user request 2026-12-02): under the square's
-- bottom-left corner, in the zoom buttons' row (the Quick Menu button is under
-- the right side). A tap toggles the desktop settings window, as the desktop
-- minimap button does (user request, 2026-12-02: modules\settings.lua, on
-- mobile since then). Without it, the Quick Menu on its Minimap page. A
-- Minimap child, so it closes and opens with the map. quickminimap.lua lists
-- it by name and takes it off the map like any addon icon.
-- ---------------------------------------------------------------------------
mm.logoPath = "Interface\\AddOns\\unrealUI\\media\\icons\\uUI_logo"
mm.logoSize = 24   -- drawn side: the desktop rim button's (core/media.lua)
mm.logoTouch = 34  -- touch side, the logo centred in it

function mm.TapLogo()
  local host = Global("UnrealUI")
  if type(host) == "table" and type(host.OpenSettings) == "function" then
    host.OpenSettings()
    return
  end
  local qa = M.quickActions
  if not qa or type(qa.Open) ~= "function" then return end
  if qa.IsOpen() then
    qa.Close()
    return
  end
  -- The touch that closed the drawer may still end as a click here.
  local closedAt = qa.outside and qa.outside.closedAt
  if closedAt and GetTime() - closedAt <= 0.5 then return end
  qa.Open()
  if qa.IsOpen() then qa.SetPage("minimap") end
end

function mm.BuildLogo(minimap)
  local b = CreateFrame("Button", "UnrealUIMobileMinimapLogo", minimap)
  b:SetWidth(mm.logoTouch)
  b:SetHeight(mm.logoTouch)
  b:EnableMouse(true)
  local logo = b:CreateTexture(nil, "ARTWORK")
  logo:SetTexture(mm.logoPath)
  logo:SetWidth(mm.logoSize)
  logo:SetHeight(mm.logoSize)
  logo:SetPoint("CENTER", b, "CENTER", 0, 0)
  b.logo = logo
  b:SetScript("OnMouseDown", function() pcall(logo.SetVertexColor, logo, 0.75, 0.75, 0.75, 1) end)
  b:SetScript("OnMouseUp", function() pcall(logo.SetVertexColor, logo, 1, 1, 1, 1) end)
  b:SetScript("OnClick", function() pcall(mm.TapLogo) end)
  mm.logo = b
  return b
end

-- Centred on the zoom buttons' row; its drawn left edge on the map's, as the
-- zoom buttons' right edge (mm.PlaceZoom).
function mm.PlaceLogo()
  local minimap = Global("Minimap")
  if not minimap then return end
  local b = mm.logo or mm.BuildLogo(minimap)
  local zoomIn = Global("MinimapZoomIn")
  local okH, row = false, nil
  if zoomIn then okH, row = pcall(zoomIn.GetHeight, zoomIn) end
  row = okH and tonumber(row) or mm.logoSize
  local x = mm.logoSize * 0.5
  local y = -((mm.edge or 0) + mm.zoomGap + row * 0.5)
  if b.placedX == x and b.placedY == y then return end
  b.placedX, b.placedY = x, y
  b:ClearAllPoints()
  b:SetPoint("CENTER", minimap, "BOTTOMLEFT", x, y)
end

-- ---------------------------------------------------------------------------
-- Clock under the map, between the zoom buttons. The device's local time
-- through date(), 24 hour or AM / PM with the client's TIME_* patterns: the
-- player's choice (settingsdata.lua), until then the client's own
-- TwentyFourHourTime flag. A Minimap region, so it closes and opens with the
-- map.
-- ---------------------------------------------------------------------------
mm.timeFont = 0.1  -- font size / map width

function mm.Use24()
  local chosen = Saved().clock24
  if chosen ~= nil then return chosen and true or false end
  local flag = Global("TwentyFourHourTime")
  return flag and flag ~= 0 and flag ~= "0" and true or false
end

function mm.SetUse24(value)
  Saved().clock24 = value and true or false
  if mm.time then pcall(mm.UpdateTime) end
end

function mm.TimeText()
  if type(date) ~= "function" then return nil end
  local okH, hour = pcall(date, "%H")
  local okM, minute = pcall(date, "%M")
  hour, minute = okH and tonumber(hour), okM and tonumber(minute)
  if not hour or not minute then return nil end
  local name, fallback = "TIME_TWENTYFOURHOURS", "%d:%02d"
  if not mm.Use24() then
    local pm = hour >= 12
    name = pm and "TIME_TWELVEHOURPM" or "TIME_TWELVEHOURAM"
    fallback = pm and "%d:%02d PM" or "%d:%02d AM"
    if pm then hour = hour - 12 end
    if hour == 0 then hour = 12 end
  end
  local pattern = Global(name)
  if type(pattern) ~= "string" then pattern = fallback end
  local ok, stamp = pcall(string.format, pattern, hour, minute)
  return ok and stamp or nil
end

function mm.UpdateTime()
  local minimap = Global("Minimap")
  if not minimap or not mm.button then return end
  local stamp = mm.TimeText()
  if not stamp then return end

  local text = mm.time
  if not text then
    text = minimap:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetTextColor(1, 0.82, 0)
    pcall(text.SetShadowColor, text, 0, 0, 0, 1)
    pcall(text.SetShadowOffset, text, 1, -1)
    mm.time = text
  end

  local width = tonumber(minimap:GetWidth()) or 140
  local zoomIn = Global("MinimapZoomIn")
  local okH, row = false, nil
  if zoomIn then okH, row = pcall(zoomIn.GetHeight, zoomIn) end
  row = okH and tonumber(row) or mm.logoSize
  local y = -((mm.edge or 0) + mm.zoomGap + row * 0.5)
  if text.placedWidth ~= width or text.placedY ~= y then
    text.placedWidth, text.placedY = width, y
    local record = mm.FontRecord()
    pcall(text.SetFont, text, record.path,
      math.max(7, math.floor(width * mm.timeFont * record.factor + 0.5)))
    text:ClearAllPoints()
    text:SetPoint("CENTER", minimap, "BOTTOM", 0, y)
  end
  text:SetText(stamp)
end

-- ---------------------------------------------------------------------------
-- Player coordinates inside the map's top edge, under the zone bar. Off until
-- chosen (settingsdata.lua). A Minimap region, as the clock.
-- ---------------------------------------------------------------------------
mm.coordsStep = 0.2
mm.coordsTop = 0.04  -- gap under the map's top / map width

function mm.Coords()
  return Saved().coords and true or false
end

function mm.SetCoords(value)
  Saved().coords = value and true or nil
  pcall(mm.UpdateCoords)
end

-- Written on change only; emptied, not hidden, so open / close stays the only
-- owner of its visibility.
function mm.UpdateCoords()
  local text = mm.coordsText
  if not mm.Coords() then
    if text and text.value ~= "" then
      text.value, text.x, text.y = "", nil, nil
      text:SetText("")
    end
    mm.coordsState = nil
    return
  end
  local minimap = Global("Minimap")
  if not minimap or not mm.button or not mm.maskOk or not Shown(minimap) then return end

  if not text then
    text = minimap:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetTextColor(1, 0.82, 0)
    pcall(text.SetShadowColor, text, 0, 0, 0, 1)
    pcall(text.SetShadowOffset, text, 1, -1)
    mm.coordsText = text
  end

  local width = tonumber(minimap:GetWidth()) or 140
  if text.placedWidth ~= width then
    text.placedWidth = width
    local record = mm.FontRecord()
    pcall(text.SetFont, text, record.path,
      math.max(7, math.floor(width * mm.timeFont * record.factor + 0.5)))
    text:ClearAllPoints()
    text:SetPoint("TOP", minimap, "TOP", 0, -width * mm.coordsTop)
  end

  mm.coordsState = mm.coordsState or {}
  local ok, u, v = pcall(UnrealUI.PlayerZoneCoords, mm.coordsState)
  if not ok or not u or not v then return end
  local x, y = math.floor(u * 1000 + 0.5), math.floor(v * 1000 + 0.5)
  if text.x == x and text.y == y then return end
  text.x, text.y = x, y
  text.value = (x == 0 and y == 0) and "" or string.format("%.1f, %.1f", x / 10, y / 10)
  text:SetText(text.value)
end

-- ---------------------------------------------------------------------------
-- Driver
-- ---------------------------------------------------------------------------
function mm.Setup()
  if not mm.maskOk then
    mm.maskOk = mm.Square()
    mm.StyleZoom()
  end
  if mm.maskOk then mm.PlaceZoom() end
  pcall(mm.PlaceLogo)
  mm.StyleRim()
  if mm.maskOk then mm.PlaceMap() end
  if mm.IsOpen() then mm.HideClock() end
  if not mm.button then mm.BuildButton() end
  mm.LayoutButton()
  mm.button:Show()
  if mm.maskOk then pcall(mm.UpdateTime) end
  pcall(mm.ShrinkAuras)
  if mm.maskOk then pcall(mm.PlaceBuffs) end
  mm.HideNativeZone()
  mm.Apply()
end

local driver = CreateFrame("Frame", nil, UIParent)
local last, ticks = 0, 0
driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if now - (mm.coordsAt or 0) >= mm.coordsStep then
    mm.coordsAt = now
    pcall(mm.UpdateCoords)
  end
  if now - last < 1 then return end
  last = now
  pcall(mm.Setup)
  ticks = ticks + 1
  if ticks == 8 then
    local ok, err = pcall(mm.Diagnose)
    if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
    UnrealUIDiagDB.mobileMinimapErr = not ok and tostring(err) or nil
  end
end)
