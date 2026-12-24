-- unrealUI :: mobile/hudlatency.lua
--
-- Mobile client: a latency icon on the HUD (user request 2026-12-09), on by
-- default ("Show latency icon" in the settings). Signal bars drawn from
-- media/icons/stone-signal-bars-64.tga and tinted by the world latency, green
-- when low through yellow to red when high. It rests on an anchor of its own,
-- moved and scaled in Edit Mode; it takes no touch, so a camera drag that
-- starts on it still turns the camera.
--
-- GetNetStats (three values on this client, latency last, 0 before the
-- session has data): DOCUMENTED_NOT_RUNTIME_VERIFIED (core/perf.lua scan.Net,
-- core/radial.lua R.PerfLines read it the same way). Read once a second.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local L = {
  id = "mobilelatency",
  size = 44,                -- UIParent units at 100 %
  period = 0.25, elapsed = 0,
  netPeriod = 1, netElapsed = 1,
  good = 60,                -- ms: at or under this, full green
  bad = 300,                -- ms: at or over this, full red
  path = "Interface\\AddOns\\unrealUI\\media\\icons\\stone-signal-bars-64",
}
M.hudLatency = L

function L.Config()
  local U = UnrealUI
  if not U or not U.db or type(U.ModuleConfig) ~= "function" then return nil end
  return U.ModuleConfig("mobileLatency", { enabled = true })
end

function L.Enabled()
  local config = L.Config()
  if not config then return true end
  return config.enabled ~= false
end

function L.SetEnabled(on)
  local config = L.Config()
  if not config then return end
  config.enabled = on and true or false
  L.Refresh()
end

-- Bottom left, the value hangs under the icon; Edit Mode moves it.
function L.Default()
  return { point = "BOTTOMLEFT", relativePoint = "BOTTOMLEFT", x = 24, y = 44 }
end

-- Green at or under `good`, yellow halfway, red at or over `bad`.
function L.Color(ms)
  ms = tonumber(ms)
  if not ms or ms <= 0 then return 0.75, 0.75, 0.75 end
  local t = (ms - L.good) / (L.bad - L.good)
  if t < 0 then t = 0 elseif t > 1 then t = 1 end
  local r, g = t * 2, (1 - t) * 2
  if r > 1 then r = 1 end
  if g > 1 then g = 1 end
  return r, g, 0.1
end

-- World latency in ms, nil while unreadable.
function L.Read()
  local net = getglobal and getglobal("GetNetStats") or (_G and _G.GetNetStats)
  if type(net) ~= "function" then return nil end
  local ok, _, _, lag = pcall(net)
  lag = ok and tonumber(lag) or nil
  return lag
end

function L.Editing()
  local U = UnrealUI
  return U and U.IsUnlocked and U.IsUnlocked() and true or false
end

-- Registered once the profile is loaded.
function L.Register()
  if L.anchor then return true end
  local U = UnrealUI
  if not U or not U.db or type(U.RegisterMover) ~= "function" then return false end
  local default = L.Default()
  local anchor = CreateFrame("Frame", "UnrealUIMobileLatencyAnchor", UIParent)
  anchor:SetFrameStrata("LOW")
  anchor:SetWidth(L.size)
  anchor:SetHeight(L.size)
  anchor:SetPoint(default.point, UIParent, default.relativePoint, default.x, default.y)
  L.anchor = anchor
  U.RegisterMover(L.id, anchor, {
    label = M.L("HUD_LATENCY"),
    default = default,
    visible = function() return L.Enabled() end,
    inputStrata = "HIGH",
    scalable = true,
    sizeBase = L.size,
    resettable = true,
    resetScale = true,
    alignGroup = "mobilehud",
  })
  return true
end

function L.Build()
  if L.frame then return L.frame end
  local f = CreateFrame("Frame", "UnrealUIMobileLatency", L.anchor)
  f:SetAllPoints(L.anchor)
  local tex = f:CreateTexture(nil, "ARTWORK")
  tex:SetTexture(L.path)
  tex:SetAllPoints(f)
  L.icon = tex
  -- GameFontHighlight is the template seen working on this client (hudextra.lua).
  local fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  local ok, path = pcall(fs.GetFont, fs)
  if ok and path then pcall(fs.SetFont, fs, path, 13, "OUTLINE") end
  fs:SetPoint("TOP", f, "BOTTOM", 0, -2)
  L.text = fs
  f:Hide()
  L.frame = f
  return f
end

-- The icon follows the HUD, which the mobile client hides in some views.
function L.Wanted()
  if not L.Enabled() then return false end
  if L.Editing() then return true end
  local extra = M.hudExtra
  if extra and type(extra.HudVisible) == "function" then
    local ok, shown = pcall(extra.HudVisible)
    if ok and not shown then return false end
  end
  return true
end

function L.Paint()
  if not L.icon then return end
  local r, g, b = L.Color(L.ms)
  L.icon:SetVertexColor(r, g, b)
  if L.text then
    local ms = tonumber(L.ms)
    L.text:SetText((ms and ms > 0) and (math.floor(ms) .. " ms") or "-- ms")
    L.text:SetTextColor(r, g, b)
  end
end

function L.Refresh()
  if not L.Register() then return end
  if L.Wanted() then
    local f = L.Build()
    if not f:IsShown() then f:Show() end
    L.Paint()
  elseif L.frame and L.frame:IsShown() then
    L.frame:Hide()
  end
end

-- Named, not a closure built every period.
function L.Step()
  if L.netElapsed >= L.netPeriod then
    L.netElapsed = 0
    L.ms = L.Read()
  end
  L.Refresh()
end

L.driver = CreateFrame("Frame", nil, UIParent)
L.driver:SetScript("OnUpdate", function()
  local now = GetTime()
  local dt = now - (L.lastTick or now)
  L.lastTick = now
  L.elapsed = L.elapsed + dt
  L.netElapsed = L.netElapsed + dt
  if L.elapsed < L.period then return end
  L.elapsed = 0
  local ok, err = pcall(L.Step)
  if not ok and not L.failed then
    L.failed = true
    if UnrealUI and UnrealUI.Error then UnrealUI.Error("mobile latency: " .. tostring(err)) end
  end
end)
