-- unrealUI :: modules/screenalerts.lua
--
-- Full-screen Retail warning art for low health and loss of character control.
-- Retail 12.1.0 drives LowHealth at 35% and pulses its additive texture; the
-- current Retail source does not reference OutOfControl, so the blue art is
-- driven by this client's documented HasFullControl state.
--
-- Mobile client: the low-health warning only (user request, 2026-12-03). The
-- out-of-control frame, its poll and its settings row stay off there. The same
-- red edges also warn of a fight while a fullscreen interface covers the
-- character (user request, 2026-12-10), under the same setting.

if not UnrealUI then return end -- mobile client: see core/init.lua
local U = UnrealUI
local M = U.media

local SA = U.RegisterModule("screenalerts")

local PAGE_WIDTH = U.SETTINGS_PAGE_WIDTH
local LOW_HEALTH_START = 0.35
local PULSE_HALF = 0.5236

local lowHealth
local outOfControl

-- One table for every call: Config runs on each player health event and on
-- the 0.1s control poll, and a fresh literal there was garbage each time.
local DEFAULTS = {
  lowHealth = true,
  outOfControl = true,
}

local function Config()
  return U.ModuleConfig("screenalerts", DEFAULTS)
end

local UpdatePulse

-- Mobile client: fullscreen pages missing from UnrealUIMobile.windowNames.
local COVER_NAMES = {
  "UnrealUIMobileMacroWindow",
  "UnrealUIMobileMacroPicker",
  "UnrealUIMobileProfessions",
  "UnrealUIMobileGroupFinder",
  "UnrealUIGameSettings",
}
local underAttack = false
local mapTickAt

local function Visible(name)
  local frame = U.G(name)
  if not frame or not frame.IsVisible then return false end
  local ok, visible = pcall(frame.IsVisible, frame)
  return ok and visible and visible ~= 0
end

-- Whether a fullscreen interface hides the character: the world map, the full
-- screen chat (not the half one) or one of our windows.
local function ScreenCovered()
  if mapTickAt and GetTime() - mapTickAt <= 0.2 then return true end
  local mobile = UnrealUIMobile
  if not mobile then return false end
  local chat = mobile.chat
  if chat and chat.full and not chat.IsHalf() then return true end
  local name
  if mobile.windowNames then
    for name in pairs(mobile.windowNames) do
      if Visible(name) then return true end
    end
  end
  local n
  for n = 1, table.getn(COVER_NAMES) do
    if Visible(COVER_NAMES[n]) then return true end
  end
  return false
end

-- The pulse runs only while an alert is on screen; with none shown there is
-- nothing to animate and no reason to keep a 0.03s timer alive.
local function SyncPulse()
  local any = (lowHealth and lowHealth.shown) or
              (outOfControl and outOfControl.shown)
  if any then
    if not U.IsUpdateRegistered("screenalerts.pulse") then
      U.RegisterUpdate("screenalerts.pulse", 0.03, UpdatePulse)
    end
  else
    U.UnregisterUpdate("screenalerts.pulse")
  end
end

local function SetAlertShown(alert, shown)
  if not alert or not alert.supported then return end
  shown = shown and true or false
  if alert.shown == shown then return end

  alert.shown = shown
  if shown then
    alert.startedAt = GetTime()
    U.SetColor(alert.texture, 1, 1, 1, alert.minAlpha)
    alert.frame:Show()
  else
    alert.frame:Hide()
  end
  SyncPulse()
end

-- Mobile client: the warning must stay visible when a window covers the
-- character. The map hides or veils UIParent (mobile/worldmapwindow.lua), so
-- the frame sits on WorldFrame, in TOOLTIP above the mobile windows.
local function CreateAlert(name, texturePath, minAlpha, maxAlpha, reducedMaxAlpha)
  local world = U.mobile and WorldFrame
  local parent = world or UIParent
  local frame = CreateFrame("Frame", name, parent)
  frame:SetAllPoints(parent)
  if world then
    frame:SetFrameStrata("TOOLTIP")
    frame:SetFrameLevel(100)
  else
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
  end
  frame:Hide()

  local texture = frame:CreateTexture(nil, "BACKGROUND")
  texture:SetTexture(texturePath)
  texture:SetAllPoints(frame)

  local supported = texture.SetBlendMode and
                    pcall(texture.SetBlendMode, texture, "ADD")
  if not supported then
    U.Debug(name .. ": additive textures are unavailable")
  end

  return {
    frame = frame,
    texture = texture,
    minAlpha = minAlpha,
    maxAlpha = maxAlpha,
    reducedMaxAlpha = reducedMaxAlpha,
    supported = supported and true or false,
    shown = false,
    startedAt = 0,
  }
end

local function PlayerDeadOrGhost()
  return UnitIsDead("player") or UnitIsGhost("player")
end

local function RefreshLowHealth(event, unit)
  if (event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH") and
     unit and unit ~= "player" then
    return
  end

  local shown = false
  if Config().lowHealth and not PlayerDeadOrGhost() then
    local maximum = tonumber(UnitHealthMax("player")) or 0
    local current = tonumber(UnitHealth("player")) or maximum
    shown = underAttack or
            (maximum > 0 and current / maximum <= LOW_HEALTH_START)
  end
  SetAlertShown(lowHealth, shown)
end

local function RefreshAttack()
  local attacked = UnitAffectingCombat("player") and ScreenCovered() and true or
                   false
  if attacked == underAttack then return end
  underAttack = attacked
  RefreshLowHealth()
end

-- The map is not a window of ours, and its IsVisible misreads on this client:
-- a child of it ticks only while it is drawn.
local function WatchMap()
  if not WorldMapFrame then return end
  local driver = CreateFrame("Frame", nil, WorldMapFrame)
  driver:SetScript("OnUpdate", function() mapTickAt = GetTime() end)
end

local function RefreshOutOfControl()
  local shown = false
  if Config().outOfControl and not PlayerDeadOrGhost() and
     (tonumber(UnitHealthMax("player")) or 0) > 0 and
     type(HasFullControl) == "function" then
    local onTaxi = type(UnitOnTaxi) == "function" and UnitOnTaxi("player")
    local ok, hasControl = pcall(HasFullControl)
    shown = ok and not onTaxi and hasControl == false
  end
  SetAlertShown(outOfControl, shown)
end

local function OnEnteringWorld()
  RefreshLowHealth()
  RefreshOutOfControl()
end

local function PulseAlert(alert, now)
  if not alert or not alert.shown then return end

  local elapsed = now - alert.startedAt
  local phase = math.mod(elapsed, PULSE_HALF * 2) / PULSE_HALF
  local amount
  if phase <= 1 then amount = phase else amount = 2 - phase end

  local maximum = alert.maxAlpha
  if alert.reducedMaxAlpha and elapsed > 2 then
    local blend = math.min(1, elapsed - 2)
    maximum = maximum + (alert.reducedMaxAlpha - maximum) * blend
  end

  local alpha = alert.minAlpha + (maximum - alert.minAlpha) * amount
  U.SetColor(alert.texture, 1, 1, 1, alpha)
end

function UpdatePulse()
  local now = GetTime()
  PulseAlert(lowHealth, now)
  PulseAlert(outOfControl, now)
end

function U.ApplyScreenAlerts()
  RefreshLowHealth()
  RefreshOutOfControl()
end

local function BuildSettingsPage(parent)
  local widgets = {}
  local config = Config()

  local header = U.CreateSectionHeader(parent, {
    text = U.L("SCREEN_ALERTS_PAGE"),
    width = PAGE_WIDTH,
    y = -4,
  })
  table.insert(widgets, header)

  local health = U.CreateCheckbox(parent, {
    name = "UnrealUIScreenAlertsLowHealth",
    text = U.L("SCREEN_ALERTS_LOW_HEALTH"),
    value = config.lowHealth,
    onChange = function(value)
      Config().lowHealth = value
      U.ApplyScreenAlerts()
    end,
  })
  health.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -34)
  table.insert(widgets, health)

  local healthHint = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small,
    color = M.color.textDim,
    inherits = "GameFontNormalSmall",
    justify = "LEFT",
    width = PAGE_WIDTH,
  })
  if healthHint then
    U.AnchorSettingsDescription(healthHint, health.box)
    healthHint:SetText(U.L("SCREEN_ALERTS_LOW_HEALTH_HINT"))
    table.insert(widgets, healthHint)
  end

  local control
  if not U.mobile then
    control = U.CreateCheckbox(parent, {
      name = "UnrealUIScreenAlertsOutOfControl",
      text = U.L("SCREEN_ALERTS_OUT_OF_CONTROL"),
      value = config.outOfControl,
      onChange = function(value)
        Config().outOfControl = value
        U.ApplyScreenAlerts()
      end,
    })
    if healthHint then
      control.SetPoint("TOPLEFT", healthHint, "BOTTOMLEFT", 0, -12)
    else
      control.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -78)
    end
    table.insert(widgets, control)

    local controlHint = U.CreateSettingsLabel(parent, {
      size = M.fontSize.small,
      color = M.color.textDim,
      inherits = "GameFontNormalSmall",
      justify = "LEFT",
      width = PAGE_WIDTH,
    })
    if controlHint then
      U.AnchorSettingsDescription(controlHint, control.box)
      controlHint:SetText(U.L("SCREEN_ALERTS_OUT_OF_CONTROL_HINT"))
      table.insert(widgets, controlHint)
    end
  end

  local function Refresh()
    config = Config()
    health.SetValue(config.lowHealth)
    if control then control.SetValue(config.outOfControl) end
  end

  return widgets, Refresh
end

function SA:OnInit()
  if type(U.RegisterSettingsTab) == "function" then
    U.RegisterSettingsTab("screen-alerts", U.L("SCREEN_ALERTS_PAGE"),
                          BuildSettingsPage, { after = "general" })
  end
end

function SA:OnEnable()
  lowHealth = CreateAlert("UnrealUILowHealthFrame",
                          M.texture.fullscreenLowHealth, 0.15, 1.0, 0.5)
  if U.mobile then
    WatchMap()
    U.RegisterUpdate("screenalerts.attack", 0.25, RefreshAttack)
  else
    outOfControl = CreateAlert("UnrealUIOutOfControlFrame",
                               M.texture.fullscreenOutOfControl, 0.2, 0.75)
    U.RegisterUpdate("screenalerts.control", 0.1, RefreshOutOfControl)
  end

  U.RegisterEvent("UNIT_HEALTH", RefreshLowHealth)
  U.RegisterEvent("UNIT_MAXHEALTH", RefreshLowHealth)
  U.RegisterEvent("PLAYER_ENTERING_WORLD", OnEnteringWorld)

  U.ApplyScreenAlerts()
end
