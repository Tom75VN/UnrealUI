-- unrealUI :: mobile/xpbar.lua
--
-- Mobile client: the client's own XP bar in the Modern WoW art (user request,
-- 2026-12-04), with the desktop recipe and colours (modules/xpbar.lua,
-- M.modernWow.xpbar). It is not part of the unit frame theme choice, so every
-- theme gets it, like the other mobile surfaces (mobile/theme.lua).
--
-- The bar is the native MainMenuExpBar (StatusBar, 1280 wide at the bottom
-- centre): UnrealRuntimeProbe mobilehud dump. Its fill takes our material and
-- colour; height, values and text stay native. It is drawn half as wide at the
-- top centre of the screen (user request, 2026-12-04).
--
-- The frame and the rested band are drawn on an addon child frame above the
-- fill, the band only past the earned XP. The dark bed is the client's own.
--
-- Texture:SetTexture and SetTexCoord must get their exact arguments: through
-- Call, which adds explicit nils, GetTexture stayed nil and nothing drew
-- (UnrealUIDiagDB read on the emulator, 2026-12-04).

if not UnrealUIMobile or not UnrealUI then return end

local U = UnrealUI
local media = U.media

local xp = {
  period = 0.5,   -- the client recolours the bar; put ours back
  elapsed = 0,
  dwarf = 5,      -- MainMenuXPBarTexture0-4
  widthShare = 0.5,  -- of the client's own width
}
UnrealUIMobile.xpBar = xp

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Call(object, method, a, b, c, d, e)
  if not object or type(object[method]) ~= "function" then return false end
  local ok, result = pcall(object[method], object, a, b, c, d, e)
  if ok then return true, result end
  return false
end

local function Texture(region, path)
  pcall(region.SetTexture, region, path)
end

local function Color(object, method, color)
  Call(object, method, color[1], color[2], color[3], color[4])
end

-- Once per bar object. The textures sit on a child of the bar, so they hide
-- with it (max level).
function xp.Build(bar)
  if xp.bar == bar then return true end
  local style = media.modernWow.xpbar
  local okArt, art = pcall(CreateFrame, "Frame", nil, bar)
  if not okArt or not art then return false end
  Call(art, "SetAllPoints", bar)

  local okRest, rested = Call(art, "CreateTexture", nil, "ARTWORK")
  local okLeft, left = Call(art, "CreateTexture", nil, "OVERLAY")
  local okRight, right = Call(art, "CreateTexture", nil, "OVERLAY")
  if not (okRest and okLeft and okRight and rested and left and right) then
    return false
  end

  Call(bar, "SetStatusBarTexture", media.modernWow.texture.xpFill)

  Texture(rested, media.modernWow.texture.xpFill)
  Color(rested, "SetVertexColor", style.rested)
  Call(rested, "Hide")

  Texture(left, media.modernWow.texture.xpBorder)
  Call(left, "SetPoint", "LEFT", art, "LEFT", -style.borderOverhang, 0)
  Texture(right, media.modernWow.texture.xpBorder)
  Call(right, "SetPoint", "RIGHT", art, "RIGHT", style.borderOverhang, 0)
  pcall(right.SetTexCoord, right, 1, 0, 0, 1)

  xp.bar, xp.art, xp.rested, xp.left, xp.right = bar, art, rested, left, right
  xp.width, xp.height = nil, nil
  xp.fullWidth = nil
  return true
end

-- The art above the bar's fill, the bar's text above the art.
function xp.Levels(bar)
  local _, level = Call(bar, "GetFrameLevel")
  level = tonumber(level)
  if not level then return end
  Call(xp.art, "SetFrameLevel", level + 1)
  Call(Global("MainMenuBarOverlayFrame"), "SetFrameLevel", level + 2)
end

-- Half the client's width, the whole frame art just inside the screen top.
-- Reasserted every pass, in case the client lays its HUD out again.
function xp.Place(bar)
  if not xp.fullWidth then
    local _, width = Call(bar, "GetWidth")
    width = tonumber(width)
    if not width or width <= 0 then return end
    xp.fullWidth = width
  end
  Call(bar, "SetWidth", xp.fullWidth * xp.widthShare)
  Call(bar, "ClearAllPoints")
  Call(bar, "SetPoint", "TOP", UIParent, "TOP", 0,
       -media.modernWow.xpbar.borderHeightExtra / 2)
end

function xp.Layout(bar)
  local _, width = Call(bar, "GetWidth")
  local _, height = Call(bar, "GetHeight")
  width, height = tonumber(width), tonumber(height)
  if not width or not height or width <= 0 or height <= 0 then return end
  if width == xp.width and height == xp.height then return end
  xp.width, xp.height = width, height

  local style = media.modernWow.xpbar
  local half = width / 2 + style.borderWidthExtra
  local tall = height + style.borderHeightExtra
  Call(xp.left, "SetWidth", half)
  Call(xp.left, "SetHeight", tall)
  Call(xp.right, "SetWidth", half)
  Call(xp.right, "SetHeight", tall)
end

local function Number(fn, unit)
  if type(fn) ~= "function" then return 0 end
  local ok, value = pcall(fn, unit)
  return ok and tonumber(value) or 0
end

-- From the end of the earned XP to where the rested XP runs out.
function xp.Rested(bar)
  local value = Number(UnitXP, "player")
  local maximum = Number(UnitXPMax, "player")
  local bonus = Number(GetXPExhaustion)
  if not xp.width or maximum <= 0 or bonus <= 0 or value >= maximum then
    Call(xp.rested, "Hide")
    return
  end
  local from = value / maximum
  local to = math.min(value + bonus, maximum) / maximum
  Call(xp.rested, "ClearAllPoints")
  Call(xp.rested, "SetPoint", "TOPLEFT", xp.art, "TOPLEFT", xp.width * from, 0)
  Call(xp.rested, "SetWidth", xp.width * (to - from))
  Call(xp.rested, "SetHeight", xp.height)
  pcall(xp.rested.SetTexCoord, xp.rested, from, to, 0, 1)
  Call(xp.rested, "Show")

  -- The client places its rest marker from the width it last saw.
  local tick = Global("ExhaustionTick")
  if tick then
    Call(tick, "ClearAllPoints")
    Call(tick, "SetPoint", "CENTER", bar, "LEFT", xp.width * to, 0)
  end
end

function xp.Apply()
  local bar = Global("MainMenuExpBar")
  if not bar or not xp.Build(bar) then return end
  xp.Levels(bar)
  xp.Place(bar)
  xp.Layout(bar)
  Color(bar, "SetStatusBarColor", media.modernWow.xpbar.xp)
  xp.Rested(bar)

  -- The client's own rested band and stock frame, where they do show.
  Call(Global("ExhaustionLevelFillBar"), "SetAlpha", 0)
  local i
  for i = 0, xp.dwarf - 1 do
    Call(Global("MainMenuXPBarTexture" .. i), "SetAlpha", 0)
  end
end

local driver = CreateFrame("Frame", nil, UIParent)
local lastTick

local function Watch(event)
  pcall(driver.RegisterEvent, driver, event)
end
Watch("PLAYER_ENTERING_WORLD")
Watch("PLAYER_XP_UPDATE")
Watch("PLAYER_LEVEL_UP")
Watch("UPDATE_EXHAUSTION")
Watch("PLAYER_UPDATE_RESTING")
driver:SetScript("OnEvent", function()
  -- The client's own handlers may run after this one: repaint next frame too.
  xp.elapsed = xp.period
  xp.Apply()
end)
driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if lastTick then xp.elapsed = xp.elapsed + (now - lastTick) end
  lastTick = now
  if xp.elapsed < xp.period then return end
  xp.elapsed = 0
  xp.Apply()
end)
