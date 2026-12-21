-- unrealUI :: mobile/xpbar.lua
--
-- Mobile client: the client's own XP bar in the Modern WoW art (user request,
-- 2026-12-04), with the desktop recipe and colours (modules/xpbar.lua,
-- M.modernWow.xpbar). It is not part of the unit frame theme choice, so every
-- theme gets it, like the other mobile surfaces (mobile/theme.lua).
--
-- The bar is the native MainMenuExpBar (StatusBar, 1280 wide at the bottom
-- centre): UnrealRuntimeProbe mobilehud dump. Its fill takes our material and
-- colour; values and text stay native. It is drawn half as wide at the top
-- centre of the screen (user request, 2026-12-04).
--
-- It rests on an Edit Mode anchor, moved and scaled there (user request,
-- 2026-12-08). Scale resizes the bar and its art; the client's text keeps its
-- size. Its panel adds a reputation bar (off) for the tracked faction, drawn
-- by the addon under the XP bar, or above it in the lower half of the screen.
-- A faction is tracked from the mobile Reputation page (characterpages.lua).
-- GetFactionInfo's isWatched is modules/xpbar.lua's WORKING_SOURCE recipe.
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
  factor = 1,        -- Edit Mode's scale
  moverId = "mobilexpbar",
  anchorName = "UnrealUIMobileXPBarAnchor",
  white = "Interface\\Buttons\\WHITE8X8",
}
UnrealUIMobile.xpBar = xp

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Call(object, method, a, b, c, d, e)
  local fn = object and UnrealUIMobile.Method(object, method)
  if not fn then return false end
  local ok, result = pcall(fn, object, a, b, c, d, e)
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
  Texture(right, media.modernWow.texture.xpBorder)
  pcall(right.SetTexCoord, right, 1, 0, 0, 1)

  xp.bar, xp.art, xp.rested, xp.left, xp.right = bar, art, rested, left, right
  xp.width, xp.height = nil, nil
  xp.fullWidth, xp.fullHeight = nil, nil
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

function xp.Config()
  if not U.db or type(U.ModuleConfig) ~= "function" then return nil end
  return U.ModuleConfig("mobileXPBar", { reputation = false })
end

function xp.ReputationOn()
  local config = xp.Config()
  return config and config.reputation and true or false
end

-- A frame's effective scale against UIParent's.
function xp.Ratio(frame)
  local _, scale = Call(frame, "GetEffectiveScale")
  local _, ui = Call(UIParent, "GetEffectiveScale")
  scale, ui = tonumber(scale), tonumber(ui)
  if not scale or not ui or scale <= 0 or ui <= 0 then return 1 end
  return scale / ui
end

-- Half the client's width, on the Edit Mode anchor; by default the whole frame
-- art is just inside the screen top. Reasserted every pass, in case the client
-- lays its HUD out again.
function xp.Place(bar, capped)
  if not xp.fullWidth then
    local _, width = Call(bar, "GetWidth")
    local _, height = Call(bar, "GetHeight")
    width, height = tonumber(width), tonumber(height)
    if not width or not height or width <= 0 or height <= 0 then return end
    xp.fullWidth, xp.fullHeight = width, height
  end
  local width = xp.fullWidth * xp.widthShare
  xp.Register(bar, width, xp.fullHeight)
  if capped then return end
  Call(bar, "SetWidth", width * xp.factor)
  Call(bar, "SetHeight", xp.fullHeight * xp.factor)
  Call(bar, "ClearAllPoints")
  if xp.anchor then
    Call(bar, "SetPoint", "CENTER", xp.anchor, "CENTER", 0, 0)
  else
    Call(bar, "SetPoint", "TOP", UIParent, "TOP", 0,
         -media.modernWow.xpbar.borderHeightExtra / 2)
  end
end

-- The two mirrored border halves around a bar of this size.
function xp.Border(art, left, right, width, height, factor)
  local style = media.modernWow.xpbar
  local half = width / 2 + style.borderWidthExtra * factor
  local tall = height + style.borderHeightExtra * factor
  Call(left, "ClearAllPoints")
  Call(left, "SetPoint", "LEFT", art, "LEFT", -style.borderOverhang * factor, 0)
  Call(left, "SetWidth", half)
  Call(left, "SetHeight", tall)
  Call(right, "ClearAllPoints")
  Call(right, "SetPoint", "RIGHT", art, "RIGHT", style.borderOverhang * factor, 0)
  Call(right, "SetWidth", half)
  Call(right, "SetHeight", tall)
end

function xp.Layout(bar)
  local _, width = Call(bar, "GetWidth")
  local _, height = Call(bar, "GetHeight")
  width, height = tonumber(width), tonumber(height)
  if not width or not height or width <= 0 or height <= 0 then return end
  if width == xp.width and height == xp.height then return end
  xp.width, xp.height = width, height
  xp.Border(xp.art, xp.left, xp.right, width, height, xp.factor)
end

-- Edit Mode ----------------------------------------------------------------

function xp.Rescale(factor)
  xp.factor = factor
  if not xp.registering then xp.Apply() end
end

-- The reputation bar beyond the anchor, for Edit Mode's handle and magnet:
-- left, right, bottom, top.
function xp.Outline()
  if not xp.ReputationOn() or not xp.gap then return 0, 0, 0, 0 end
  if xp.above then return 0, 0, 0, xp.gap end
  return 0, 0, xp.gap, 0
end

function xp.RefreshOutline()
  if type(U.RefreshMoverOutline) == "function" then
    U.RefreshMoverOutline(xp.moverId)
  end
end

function xp.SetReputation(value)
  local config = xp.Config()
  if not config then return end
  config.reputation = value and true or false
  xp.Apply()
  xp.RefreshOutline()
end

function xp.BuildPanel(frame, contentTop)
  local M = UnrealUIMobile
  local check = U.CreateCheckbox(frame, {
    name = "UnrealUIMobileXPBarReputation",
    text = M.L("HUD_REP_BAR"),
    hint = M.L("HUD_REP_BAR_HINT"), card = true,
    value = xp.ReputationOn(),
    onChange = xp.SetReputation,
  })
  check.SetPoint("TOPLEFT", frame, "TOPLEFT", U.MoverPanelPad(), contentTop)
  return { check }, function() check.SetValue(xp.ReputationOn()) end
end

-- Registered once the profile is loaded and the bar's size is read.
function xp.Register(bar, width, height)
  if xp.anchor or not U.db or type(U.RegisterMover) ~= "function" then return end
  local ok, anchor = pcall(CreateFrame, "Frame", xp.anchorName, UIParent)
  if not ok or not anchor then return end
  local M = UnrealUIMobile
  local ratio = xp.Ratio(bar)
  local y = -media.modernWow.xpbar.borderHeightExtra / 2 * ratio
  anchor:SetWidth(width * ratio)
  anchor:SetHeight(height * ratio)
  anchor:SetPoint("TOP", UIParent, "TOP", 0, y)
  xp.anchor, xp.ratio = anchor, ratio
  xp.gap = media.modernWow.xpbar.barSeparation * ratio
  xp.registering = true
  U.RegisterMover(xp.moverId, anchor, {
    label = M.L("HUD_XP_BAR"),
    default = { point = "TOP", relativePoint = "TOP", x = 0, y = y },
    inputStrata = "HIGH",
    scalable = true,
    onScale = xp.Rescale,
    outline = xp.Outline,
    resettable = true,
  })
  xp.registering = nil
  if type(U.RegisterMoverPanel) == "function" then
    U.RegisterMoverPanel(xp.moverId, {
      name = "UnrealUIMobileXPBarMoverSettings",
      width = 220 + U.MoverPanelPad() * 2,
      height = 40,
      build = xp.BuildPanel,
      title = function() return M.L("HUD_XP_BAR") end,
    })
  end
end

-- Reputation bar -------------------------------------------------------------

function xp.BuildReputation(bar)
  if xp.rep then return xp.rep end
  local ok, frame = pcall(CreateFrame, "Frame", nil, UIParent)
  if not ok or not frame then return nil end
  local _, strata = Call(bar, "GetFrameStrata")
  if strata then Call(frame, "SetFrameStrata", strata) end
  local rep = { frame = frame, share = 0 }
  local _
  _, rep.bed = Call(frame, "CreateTexture", nil, "BACKGROUND")
  _, rep.fill = Call(frame, "CreateTexture", nil, "ARTWORK")
  _, rep.left = Call(frame, "CreateTexture", nil, "OVERLAY")
  _, rep.right = Call(frame, "CreateTexture", nil, "OVERLAY")
  if not (rep.bed and rep.fill and rep.left and rep.right) then return nil end
  Texture(rep.bed, xp.white)
  Color(rep.bed, "SetVertexColor", media.modernWow.xpbar.background)
  Call(rep.bed, "SetAllPoints", frame)
  Texture(rep.fill, media.modernWow.texture.xpFill)
  Call(rep.fill, "SetPoint", "TOPLEFT", frame, "TOPLEFT", 0, 0)
  Texture(rep.left, media.modernWow.texture.xpBorder)
  Texture(rep.right, media.modernWow.texture.xpBorder)
  pcall(rep.right.SetTexCoord, rep.right, 1, 0, 0, 1)
  xp.rep = rep
  return rep
end

-- The tracked faction's share and standing. nil with none tracked; false when
-- one is tracked but its row is folded away (the bar then keeps what it had).
function xp.Watched()
  if type(GetFactionInfo) ~= "function" then return nil end
  local i
  for i = 1, 99 do
    local ok, name, _, standing, low, high, value, _, _, _, _, watched =
      pcall(GetFactionInfo, i)
    if not ok or name == nil then break end
    if watched and watched ~= 0 then
      low, high, value = tonumber(low) or 0, tonumber(high) or 0, tonumber(value) or 0
      local share = high > low and (value - low) / (high - low) or 1
      return math.max(0, math.min(1, share)), tonumber(standing)
    end
  end
  if type(GetWatchedFactionInfo) == "function" then
    local ok, name = pcall(GetWatchedFactionInfo)
    if ok and name then return false end
  end
  return nil
end

-- Away from the nearer screen edge, so it is never off screen.
function xp.Side()
  local _, _, y = Call(xp.anchor, "GetCenter")
  local _, _, middle = Call(UIParent, "GetCenter")
  y, middle = tonumber(y), tonumber(middle)
  if not y or not middle then return end
  local above = y * xp.Ratio(xp.anchor) < middle
  if above == xp.above then return end
  xp.above = above
  xp.RefreshOutline()
end

function xp.Reputation(bar)
  local on = xp.anchor and xp.ReputationOn()
  -- The client's own reputation bar would draw over ours; given back when off.
  local native = Global("ReputationWatchBar")
  if native and (on or xp.hidNative) then
    Call(native, "SetAlpha", on and 0 or 1)
    xp.hidNative = on or nil
  end
  if not on then
    if xp.rep then Call(xp.rep.frame, "Hide") end
    return
  end
  local rep = xp.BuildReputation(bar)
  if not rep then return end
  xp.Side()

  local f = xp.factor
  local width = xp.fullWidth * xp.widthShare * xp.ratio * f
  local height = xp.fullHeight * xp.ratio * f
  local offset = xp.gap * f
  Call(rep.frame, "ClearAllPoints")
  Call(rep.frame, "SetPoint", "CENTER", xp.anchor, "CENTER", 0,
       xp.above and offset or -offset)
  Call(rep.frame, "SetWidth", width)
  Call(rep.frame, "SetHeight", height)
  xp.Border(rep.frame, rep.left, rep.right, width, height, xp.ratio * f)

  local share, standing = xp.Watched()
  if share ~= false then
    rep.share = share or 0
    local colors = media.modernWow.xpbar.reputation
    Color(rep.fill, "SetVertexColor", colors[standing or 4] or colors[4])
  end
  if rep.share > 0 then
    Call(rep.fill, "SetWidth", width * rep.share)
    Call(rep.fill, "SetHeight", height)
    pcall(rep.fill.SetTexCoord, rep.fill, 0, rep.share, 0, 1)
    Call(rep.fill, "Show")
  else
    Call(rep.fill, "Hide")
  end
  Call(rep.frame, "Show")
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

-- The level, not UnitXPMax, which is not reliably 0 at the cap.
function xp.MaxLevel()
  return Number(UnitLevel, "player") >= 60
end

-- No XP bar at the cap, nor the client's own strip that takes its place. The
-- anchor and the reputation bar stay.
function xp.HideAtMaxLevel(bar)
  local _, alpha = Call(bar, "GetAlpha")
  if xp.cappedBar ~= bar then
    xp.cappedBar, xp.cappedAlpha = bar, tonumber(alpha) or 1
    Call(xp.art, "Hide")
  end
  if alpha ~= 0 then Call(bar, "SetAlpha", 0) end
  Call(bar, "Hide")
  Call(Global("ExhaustionTick"), "Hide")
  Call(Global("MainMenuBarMaxLevelBar"), "Hide")
  local i
  for i = 0, 3 do
    Call(Global("MainMenuMaxLevelBar" .. i), "Hide")
  end
end

function xp.Apply()
  local bar = Global("MainMenuExpBar")
  if not bar then return end
  if xp.MaxLevel() then
    xp.HideAtMaxLevel(bar)
    xp.Place(bar, true)
    if xp.fullWidth then xp.Reputation(bar) end
    return
  end
  if not xp.Build(bar) then return end
  if xp.cappedBar then
    if xp.cappedBar == bar then Call(bar, "SetAlpha", xp.cappedAlpha) end
    Call(xp.art, "Show")
    xp.cappedBar, xp.cappedAlpha = nil, nil
  end
  xp.Levels(bar)
  xp.Place(bar)
  xp.Layout(bar)
  if xp.fullWidth then xp.Reputation(bar) end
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
Watch("UPDATE_FACTION")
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
