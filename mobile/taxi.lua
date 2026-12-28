-- unrealUI :: mobile/taxi.lua
--
-- Mobile client: the flight master's map in the mobile windows' design. The
-- client's TaxiFrame, map, route lines, flight points and info band stay the
-- real controls; only its chrome is replaced.
--
-- With unrealMap and its world pack installed, the pack's continent map is
-- drawn in place of the client's flight art, under the same flight points. Its
-- Chinese edition comes first when it is installed and on, as in unrealMap.
--
-- Client structure (emulator dump 2026-12-14): TaxiFrame's mobile chrome is
-- textures named "TaxiFrameMUI_*"; TaxiMap (the texture TAXIMAP1 is Kalimdor,
-- TAXIMAP0 the Eastern Kingdoms) is cropped by its tex coords, and a node at
-- TaxiNodePosition (x right, y up) sits on that map's (x, 1 - y). The client
-- sizes the map in Taxi_ApplyDesignLayout (then places the nodes on it) and
-- the info band from TAXI_BAR_H, both in its design units (panel 596 high,
-- map 114 from the top and 466 high, band 96).

if not UnrealUIMobile or not UnrealUI then return end

local M = UnrealUIMobile
local U = UnrealUI
local bw = M.bags
local mc = M.merchant
if not bw or not mc then return end

local taxi = {}
M.taxiWindow = taxi

taxi.interval = 0.2
-- The client's design units: less room over the map and under the band's text.
taxi.mapTop, taxi.barHeight = 82, 74
taxi.close = 62
taxi.font = { info = 26, state = 20, hint = 19 }
-- The window reaches the screen's top left corner: the portrait sits inside it
-- instead of hanging over it, and the names start after it.
taxi.emblem = { x = 52, y = 52, nameX = 112 }
-- A continent map's 4 x 3 tiles cover 1024 x 768 of which 1002 x 668 is map.
taxi.mapWidth, taxi.mapHeight, taxi.tile, taxi.columns = 1002, 668, 256, 4
taxi.tileCount = 12
taxi.tiles = {}
taxi.coords = {}

-- left / top / width / height: the continent map's world rectangle in yards
-- (left is the largest y, top the largest x), the 1.12 ones: later clients'
-- Eastern Kingdoms rectangle is larger and draws the map out of place.
-- y0 / x0 / size place the square flight art: world y = y0 - u * size and
-- world x = x0 + (1 - v) * size. Both were fitted in game on five flight
-- points, each within 5 yards.
taxi.maps = {
  TAXIMAP1 = {
    name = "Kalimdor",
    left = 17066.6, top = 12799.9, width = 36799.8, height = 24533.2,
    y0 = 10956, x0 = -11880, size = 24337,
  },
  TAXIMAP0 = {
    name = "Azeroth",
    left = 16000, top = 7466.6, width = 35199.9, height = 23466.6,
    y0 = 9922, x0 = -15983, size = 21805,
  },
}

-- ---------------------------------------------------------------------------
-- Layout
-- ---------------------------------------------------------------------------

-- After the client's layout: the map starts higher and ends where it did. The
-- client places the flight points afterwards, from the sizes set here.
function taxi.Resize()
  local top, design = U.G("TAXI_MAP_TOP"), U.G("TAXI_MAP_H")
  local height = U.G("TAXI_MAP_HEIGHT")
  local map, routes = U.G("TaxiMap"), U.G("TaxiRouteMap")
  if type(top) ~= "number" or type(design) ~= "number" or design <= 0
     or type(height) ~= "number" or not map or not routes or top <= taxi.mapTop then
    return
  end
  local unit = height / design
  TAXI_MAP_H = design + top - taxi.mapTop
  TAXI_MAP_TOP = taxi.mapTop
  TAXI_MAP_HEIGHT = TAXI_MAP_H * unit
  local i, region
  for i = 1, 2 do
    region = i == 1 and map or routes
    local point, relative, relativePoint, x = region:GetPoint(1)
    region:ClearAllPoints()
    region:SetPoint(point, relative, relativePoint, x, -taxi.mapTop * unit)
    region:SetHeight(TAXI_MAP_HEIGHT)
  end
end

function taxi.HookLayout()
  local layout = U.G("Taxi_ApplyDesignLayout")
  if type(layout) ~= "function" or type(setglobal) ~= "function" then return end
  setglobal("Taxi_ApplyDesignLayout", function(a, b, c)
    local first, second = layout(a, b, c)
    pcall(taxi.Resize)
    return first, second
  end)
  if type(U.G("TAXI_BAR_H")) == "number" then TAXI_BAR_H = taxi.barHeight end
end

-- ---------------------------------------------------------------------------
-- unrealMap's world pack
-- ---------------------------------------------------------------------------

-- In order of preference; `prefix` starts each of the pack's file names.
taxi.packs = {
  { name = "unrealMap_World_zhCN", prefix = "zhCN_" },
  { name = "unrealMap_World", prefix = "" },
}

function taxi.PackUsable(pack)
  local map = U.G("unrealMap")
  if type(map) ~= "table" or type(map.IsPackInstalled) ~= "function" then return false end
  local ok, installed = pcall(map.IsPackInstalled, pack)
  if not ok or not installed then return false end
  if type(map.IsPackDisabled) == "function" then
    local asked, off = pcall(map.IsPackDisabled, pack)
    if asked and off then return false end
  end
  return true
end

-- The pack to draw from, or nil.
function taxi.Pack()
  local i
  for i = 1, table.getn(taxi.packs) do
    if taxi.PackUsable(taxi.packs[i].name) then return taxi.packs[i] end
  end
  return nil
end

-- ---------------------------------------------------------------------------
-- The continent map over the client's flight art
-- ---------------------------------------------------------------------------

local function HideTiles()
  local i
  for i = 1, taxi.tileCount do
    if taxi.tiles[i] then taxi.tiles[i]:Hide() end
  end
  local native = U.G("TaxiMap")
  if native then native:SetAlpha(1) end
end

function taxi.LayMap(native, map, c, pack)
  local width, height = native:GetWidth(), native:GetHeight()
  if not map or not width or width <= 0 then return HideTiles() end
  local y0, x0, size = map.y0, map.x0, map.size
  -- The view's edges as fractions of the continent map.
  local left = (map.left - (y0 - c[1] * size)) / map.width
  local right = (map.left - (y0 - c[5] * size)) / map.width
  local top = (map.top - (x0 + (1 - c[2]) * size)) / map.height
  local bottom = (map.top - (x0 + (1 - c[4]) * size)) / map.height
  if right - left <= 0 or bottom - top <= 0 then return HideTiles() end
  native:SetAlpha(0)
  local mw, mh, side = taxi.mapWidth, taxi.mapHeight, taxi.tile
  local i
  for i = 1, taxi.tileCount do
    local column = math.mod(i - 1, taxi.columns)
    local row = math.floor((i - 1) / taxi.columns)
    local a = math.max(left, column * side / mw, 0)
    local b = math.min(right, (column + 1) * side / mw, 1)
    local t = math.max(top, row * side / mh, 0)
    local d = math.min(bottom, (row + 1) * side / mh, 1)
    local tile = taxi.tiles[i]
    if a < b and t < d then
      if not tile then
        tile = TaxiFrame:CreateTexture(nil, "ARTWORK")
        taxi.tiles[i] = tile
      end
      if tile.uuiMap ~= map.name then
        tile.uuiMap = map.name
        tile:SetTexture("Interface\\AddOns\\" .. pack.name .. "\\Continents\\" .. map.name
                        .. "\\" .. pack.prefix .. map.name .. i)
      end
      tile:ClearAllPoints()
      tile:SetPoint("TOPLEFT", native, "TOPLEFT", (a - left) / (right - left) * width,
                    -(t - top) / (bottom - top) * height)
      tile:SetWidth((b - a) / (right - left) * width)
      tile:SetHeight((d - t) / (bottom - top) * height)
      tile:SetTexCoord((a * mw - column * side) / side, (b * mw - column * side) / side,
                       (t * mh - row * side) / side, (d * mh - row * side) / side)
      tile:Show()
    elseif tile then
      tile:Hide()
    end
  end
end

-- The client crops its map when it opens: lay ours again when the crop, the
-- art or the size changes.
function taxi.UpdateMap()
  local native = U.G("TaxiMap")
  if not native then return end
  local c = taxi.coords
  local ulx, uly, llx, lly, urx = native:GetTexCoord()
  local path = native:GetTexture()
  local width, height = native:GetWidth(), native:GetHeight()
  if not ulx or (path == taxi.path and width == taxi.width
                 and height == taxi.height and ulx == c[1]
                 and uly == c[2] and lly == c[4] and urx == c[5]) then
    return
  end
  taxi.path, taxi.width, taxi.height = path, width, height
  c[1], c[2], c[3], c[4], c[5] = ulx, uly, llx, lly, urx
  local map
  local pack = type(path) == "string" and taxi.Pack()
  if pack then
    local name, art
    for name, art in pairs(taxi.maps) do
      if string.find(string.upper(path), name, 1, true) then map = art end
    end
  end
  taxi.LayMap(native, map, c, pack)
end

-- ---------------------------------------------------------------------------
-- Chrome
-- ---------------------------------------------------------------------------

local function Quiet(region)
  if region and region.SetAlpha then region:SetAlpha(0) end
end

-- The client's window art, portrait, name and close button.
function taxi.HideNative(frame)
  local regions = { frame:GetRegions() }
  local i
  for i = 1, table.getn(regions) do
    local ok, name = pcall(regions[i].GetName, regions[i])
    if ok and type(name) == "string" and string.find(name, "TaxiFrameMUI_", 1, true) then
      regions[i]:SetAlpha(0)
    end
  end
  Quiet(U.G("TaxiPortrait"))
  Quiet(U.G("TaxiMerchant"))
  local close = U.G("TaxiCloseButton")
  if close then close:Hide() end
end

-- A bronze rim round the map, over the info band so its bottom edge shows.
function taxi.MapEdge(frame, unit)
  local native = U.G("TaxiMap")
  local border = M.frameBorder
  if not native or not border then return end
  local edge = CreateFrame("Frame", nil, frame)
  local out = border.FILL_INSET * unit
  edge:SetPoint("TOPLEFT", native, "TOPLEFT", -out, out)
  edge:SetPoint("BOTTOMRIGHT", native, "BOTTOMRIGHT", out, -out)
  local info = U.G("TaxiInfoBarFrame")
  edge:SetFrameLevel((info or frame):GetFrameLevel() + 1)
  border.Lay(border.Build(edge, "ARTWORK"), edge, unit)
end

-- The band naming the chosen destination: dark, under a gold rule.
function taxi.Info()
  local info = U.G("TaxiInfoBarFrame")
  local native = U.G("TaxiInfoBarFrameMobile_mobileInfoBar")
  if not info or not native then return end
  native:SetAlpha(0)
  local fill = bw.Art(info, "BORDER", "Content_Tile")
  fill:SetAllPoints(native)
  local rule = bw.Art(info, "ARTWORK", "Description_Divider")
  rule:SetPoint("LEFT", native, "TOPLEFT", 0, 0)
  rule:SetPoint("RIGHT", native, "TOPRIGHT", 0, 0)
  rule:SetHeight(8 * bw.k)
  local name = U.G("TaxiInfoBarFrameMobile_mobileInfoName")
  if name then
    pcall(name.SetFont, name, bw.FontRecord().path, bw.FontSize(taxi.font.info))
    bw.Color(name, bw.gold)
  end
  local state = U.G("TaxiInfoBarFrameMobile_mobileInfoState")
  if state then
    pcall(state.SetFont, state, bw.FontRecord().path, bw.FontSize(taxi.font.state))
  end
end

function taxi.PlaceHead(head)
  local e, k = taxi.emblem, bw.k
  local holder = taxi.title:GetParent()
  holder:ClearAllPoints()
  holder:SetPoint("CENTER", head, "TOPLEFT", e.x * k, -e.y * k)
  taxi.title:ClearAllPoints()
  taxi.title:SetPoint("LEFT", head, "TOPLEFT", e.nameX * k, -30 * k)
  taxi.subtitle:ClearAllPoints()
  taxi.subtitle:SetPoint("LEFT", head, "TOPLEFT", (e.nameX + 1) * k, -55 * k)
end

-- What to do, in the room between the header and the map (the client's text).
function taxi.Hint(head)
  local native = U.G("TaxiMap")
  local text = U.G("TAXI_MOBILE_HINT")
  if not native or type(text) ~= "string" then return end
  local hint = bw.Text(head, taxi.font.hint, bw.dim, "CENTER")
  hint:SetPoint("BOTTOM", native, "TOP", 0, 11 * bw.k)
  hint:SetText(text)
end

function taxi.Chrome(frame)
  local ratio = taxi.ratio
  bw.Frame(frame, bw.unit)
  local head = CreateFrame("Frame", nil, frame)
  head:SetAllPoints(frame)
  head:SetFrameLevel(frame:GetFrameLevel() + 1)
  taxi.portrait, taxi.title, taxi.subtitle = mc.Head(head)
  taxi.PlaceHead(head)
  taxi.Hint(head)
  bw.CloseButton(frame, taxi.close, function() M.CallGlobal("HideUIPanel", frame) end, 10)
  taxi.MapEdge(frame, bw.smallUnit * bw.k)
  taxi.Info()
end

-- The client's frame is not on UIParent's scale: the mobile unit is converted
-- for the build, so the header matches the other mobile windows.
function taxi.Build(frame)
  if not bw.built then bw.Build() end
  local ours = tonumber(UIParent:GetEffectiveScale()) or 1
  local theirs = tonumber(frame:GetEffectiveScale()) or 1
  if theirs <= 0 then theirs = 1 end
  taxi.ratio = ours / theirs
  local k = bw.k
  bw.k = k * taxi.ratio
  local ok, err = pcall(taxi.Chrome, frame)
  bw.k = k
  if not ok then error(err, 0) end
end

function taxi.Head()
  local name = U.G("TaxiMerchant")
  taxi.title:SetText(name and name:GetText() or "")
  taxi.subtitle:SetText(U.G("TOUCH_TIP_TAXI_TITLE") or "")
  if type(SetPortraitTexture) ~= "function" or
     not pcall(SetPortraitTexture, taxi.portrait, "npc") then
    taxi.portrait:SetTexture(mc.ui .. "Mobile\\interact-flightmaster")
  end
end

local function Fail(err)
  if taxi.failed then return end
  taxi.failed = true
  HideTiles()
  M.Print("flight map: " .. tostring(err))
end

function taxi.OnShow(frame)
  if taxi.failed then return end
  if not taxi.built then
    taxi.built = true
    local ok, err = pcall(taxi.Build, frame)
    if not ok then return Fail(err) end
  end
  if not taxi.title then return end
  taxi.HideNative(frame)
  -- The name, portrait and crop may be set after OnShow: read on the next tick.
  taxi.path, taxi.fresh, taxi.due = nil, true, 0
end

-- Runs only while the flight window is shown.
function taxi.Tick()
  if taxi.failed or not taxi.title or GetTime() < taxi.due then return end
  taxi.due = GetTime() + taxi.interval
  if taxi.fresh then
    taxi.fresh = nil
    taxi.Head()
  end
  local ok, err = pcall(taxi.UpdateMap)
  if not ok then Fail(err) end
end

function taxi.Hook()
  if taxi.hooked then return end
  local frame = U.G("TaxiFrame")
  if not frame then return end
  taxi.hooked, taxi.due = true, 0
  taxi.HookLayout()
  local watch = CreateFrame("Frame", nil, frame)
  watch:SetScript("OnUpdate", taxi.Tick)
  U.PostHookScript(frame, "OnShow", function() taxi.OnShow(frame) end)
  local ok, shown = pcall(frame.IsShown, frame)
  if ok and shown and shown ~= 0 then taxi.OnShow(frame) end
end

local driver = CreateFrame("Frame", nil, UIParent)
pcall(driver.RegisterEvent, driver, "PLAYER_ENTERING_WORLD")
driver:SetScript("OnEvent", function() taxi.Hook() end)
