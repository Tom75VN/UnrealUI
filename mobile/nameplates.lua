-- unrealUI :: mobile/nameplates.lua
--
-- Mobile client: nameplates in the desktop theme's look (mobile/theme.lua,
-- user request 2026-12-02), with every desktop nameplate option (user
-- request 2026-12-03). The desktop modules/nameplates.lua is off on mobile
-- (core/init.lua), so this is a standalone port of its three paths: Modern
-- WoW's art and geometry (core/media.lua M.modernWow.nameplate), the flat
-- bar Modern draws (its status texture on a dark background), and under
-- Classic WoW that bar inside the client's own nameplate border with the level
-- in its box (np.classic; user request 2026-12-04, mobile only: desktop
-- Classic draws the bare bar). Same discovery and muting.
--
--   Name .............................. Level
--   [=============== 100% ===============]     (selected frame on the target)
--
-- The options are the desktop's own saved table (U.ModuleConfig
-- "nameplates"), set from the touch settings window (mobile/settingsdata.lua)
-- through np.SetSetting. The optional parts -- cast bar, debuffs, combo
-- points, raid mark, guild line, class colours, totems and critters -- are
-- mobile/nameplateparts.lua, which replaces the no-op hooks below.
--
-- Evidence: plate discovery is desktop-verified only
-- (world.nameplates_are_not_lua_widgets); the mobile plate's shape is not
-- measured. What was found is kept in UnrealUIDiagDB.mobileNameplates.
-- Classification is spread over frames (mobile-client.md: never walk many
-- frames in one frame on mobile).
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local M = UnrealUIMobile

local np = {}
M.nameplates = np

local TEX = "Interface\\AddOns\\unrealUI\\media\\Textures\\"
local MW = TEX .. "modern-wow\\"

np.WHITE = "Interface\\Buttons\\WHITE8X8"

-- core/media.lua M.modernWow.nameplate / trackedBars; keep in step.
np.art = {
  texture = MW .. "ui\\cooldown-manager",
  sheet = { 512, 256 },
  fill = { 175, 41, 423, 60 },
  background = { 175, 1, 439, 39 },
  backgroundWindow = { left = 4, top = 5, right = 252, bottom = 24 },
  backgroundSlices = { left = 10, top = 10, right = 20, bottom = 19 },
  selectedTexture = MW .. "ui\\nameplate-selected",
  selectedInset = { left = -3, top = 4, right = 3, bottom = -3 },
  selectedSheet = { 216, 18 },
  selectedSlices = { left = 6, top = 6, right = 6, bottom = 6 },
  scale = 0.7,
  healthHeight = 20,
}
-- The flat looks (desktop BuildOverlay without nameplateArt): the theme's
-- M.unitFrame.statusTexture (themes/modern.lua, themes/classic-wow.lua),
-- M.color.healthBg.
np.flat = {
  ["modern"] = TEX .. "normTex2",
  ["classic-wow"] = "Interface\\TargetingFrame\\UI-StatusBar",
}
np.FLAT_BG = { 0.10, 0.10, 0.10, 0.90 }
-- The stock Vanilla plate border, in texels: `cell` is the drawn part of the
-- file, `window` the hole the health bar shows through, `levelX` the centre of
-- the level box (measured from a MuMu screenshot, 2026-12-04). Sliced left and
-- right only, so a wider bar keeps its ends and level box.
np.classic = {
  texture = "Interface\\Tooltips\\Nameplate-Border",
  sheet = { 128, 32 },
  cell = { 0, 14, 128, 32 },
  window = { left = 4, top = 19, right = 107, bottom = 28 },
  slices = { left = 8, top = 0, right = 28, bottom = 0 },
  levelX = 116,
  -- Bar size from the width / height options, as Modern WoW's art scale.
  scale = 0.7,
}
np.clearTexture = TEX .. "clear"
np.invisibleFont = "Interface\\AddOns\\unrealUI\\media\\Fonts\\Invisible.ttf"

np.LIFT = 14
-- Extra lift of the plate whose unit carries the client's interaction icon,
-- which is drawn over the plate's normal place (user report 2026-12-02).
np.MARKER_LIFT = 60
np.CLASSIFY_PER_TICK = 20
-- Seconds between re-walks of the WorldFrame children not adopted yet: a plate
-- seen before its parts were filled in (shape tex=0 fs=0, typically at login)
-- kept the stock plate for the whole session (MuMu 2026-12-09).
np.SWEEP = 2
np.TARGET_LEVEL = 1
-- Seconds to wait for the saved options before running on the defaults.
np.CONFIG_WAIT = 15

np.COLOR = {
  ENEMY         = { 0.75, 0.27, 0.32 },
  NEUTRAL       = { 0.80, 0.72, 0.26 },
  FRIENDLY_NPC  = { 0.35, 0.66, 0.34 },
  FRIENDLY_UNIT = { 0.26, 0.50, 0.82 },
}

np.OUTLINE_KEY = {
  ENEMY = "outlineEnemy",
  NEUTRAL = "outlineNeutral",
  FRIENDLY_NPC = "outlineFriendlyNpc",
  FRIENDLY_UNIT = "outlineFriendlyPlayer",
}

np.registry = {}     -- native plate -> overlay
np.order = {}
np.watched = {}      -- dense list for the frames between full refreshes
np.scanned = 0       -- WorldFrame children already classified
np.seen = 0          -- highest child index ever classified (arrivals)
np.nextSweep = 0
np.final = setmetatable({}, { __mode = "k" })  -- never a plate: not retried
np.count = 0
np.byName = {}       -- name -> reaction learned from target / mouseover
np.isPlayer = {}     -- name -> whether the unit seen live was a player
np.diag = { plates = 0, rejected = 0, reasons = {}, arrivals = {},
            shows = 0, missedShows = 0, hookFailures = 0,
            failures = 0, withHealthBar = 0, refreshPasses = 0 }

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end
np.Global = Global

-- Named helpers for pcall on the per-frame and per-refresh paths below: a
-- closure handed to pcall was a fresh allocation on every call, several per
-- plate on every frame.
local function IndexOf(object, key) return object[key] end
local function PackRegions(frame) return { frame:GetRegions() } end
local function PackChildren(frame) return { frame:GetChildren() } end

-- A method read and call that cannot error (desktop Call).
local function Call(object, method)
  if not object then return nil end
  local ok, fn = pcall(IndexOf, object, method)
  if not ok or not fn then return nil end
  local ok2, a, b, c, d = pcall(fn, object)
  if not ok2 then return nil end
  return a, b, c, d
end
np.Call = Call

-- The same for a plate and its own parts, which last: the reader is held
-- (widgetread.lua).
local function Read(object, method)
  if not object then return nil end
  local fn = M.Method(object, method)
  if not fn then return nil end
  local ok, a, b, c, d = pcall(fn, object)
  if not ok then return nil end
  return a, b, c, d
end
np.Read = Read

local function Truth(fn, a, b)
  if type(fn) ~= "function" then return false end
  local ok, v = pcall(fn, a, b)
  return ok and v and v ~= 0 and v ~= "" and true or false
end
np.Truth = Truth

local function Clamp(v)
  if v < 0 then return 0 end
  if v > 1 then return 1 end
  return v
end
np.Clamp = Clamp

-- ---------------------------------------------------------------------------
-- Options (modules/nameplates.lua `defaults`; keep in step). levelSize has no
-- control, as on desktop, where its slider is disabled.
-- ---------------------------------------------------------------------------
np.DEFAULTS = {
  enabled = true,
  width = 180,
  healthHeight = 17,
  artHealthHeight = 20,
  nameSize = 11,
  nameAlign = "LEFT",
  levelSize = 12,
  healthTextSize = 11,
  verticalOffset = 0,
  showHealthText = true,
  showName = true,
  showAuras = true,
  onlyMyAuras = false,
  auraPosition = "TOPLEFT",
  auraGap = 16,
  attachTargetCast = true,
  fadeOthers = true,
  otherAlpha = 0.75,
  showHostile = true,
  showFriendly = false,
  healthFormat = "curmax",
  healthTextPos = "CENTER",
  abbrevNumbers = false,
  abbrevNames = true,
  hideEnemyNpc = false,
  hideEnemyPlayer = false,
  hideNeutralNpc = false,
  hideNameLevel = false,
  hideFriendlyNpc = false,
  hideFriendlyPlayer = false,
  keepHealthTarget = true,
  keepHealthDamaged = true,
  targetOutline = false,
  highlightR = 0.96,
  highlightG = 0.68,
  highlightB = 0.04,
  targetZoom = false,
  targetZoomPercent = 25,
  outlineEnemy = false,
  outlineNeutral = false,
  outlineFriendlyNpc = false,
  outlineFriendlyPlayer = false,
  classColorEnemy = true,
  classColorFriendly = true,
  classColorFriendlyName = false,
  showGuild = false,
  hideTotemHealth = true,
  totemIcons = false,
  totemSize = 24,
  hideCritterHealth = true,
  comboPoints = false,
  comboSize = 8,
  raidIcon = true,
  raidIconPos = "LEFT",
  raidIconSize = 16,
  raidIconX = 0,
  raidIconY = 0,
  showDistance = false,
  distancePos = "RIGHT",
  distanceX = 0,
  distanceY = 0,
  frameDistancePos = "LEFT",
  frameDistanceX = 0,
  frameDistanceY = 0,
}
np.cfg = np.DEFAULTS
np.cfgBound = false

-- The saved table once SavedVariables are read (core/config.lua U.db).
-- np.override stands in while the settings preview draws with the values
-- not applied yet (mobile/nameplatepreview.lua).
function np.Config()
  if np.override then return np.override end
  if np.cfgBound then return np.cfg end
  local U = UnrealUI
  if U and U.db and type(U.ModuleConfig) == "function" then
    local ok, settings = pcall(U.ModuleConfig, "nameplates", np.DEFAULTS)
    if ok and type(settings) == "table" then
      np.cfg = settings
      np.cfgBound = true
    end
  end
  return np.cfg
end

function np.Setting(key)
  return np.Config()[key]
end

-- Only Rogues and Druids have combo points. Other classes get no settings
-- rows and draw none, even from a profile that has them on.
function np.HasCombo()
  local fn = Global("UnitClass")
  if type(fn) ~= "function" then return false end
  local ok, _, token = pcall(fn, "player")
  return ok and (token == "ROGUE" or token == "DRUID") or false
end

function np.ComboEnabled(cfg)
  return cfg.comboPoints and np.HasCombo() or false
end

-- Coerced to the default's type, then every plate is laid out and redrawn.
function np.SetSetting(key, value)
  local default = np.DEFAULTS[key]
  if default == nil then return end
  if type(default) == "boolean" then
    value = value and true or false
  elseif type(default) == "number" then
    value = tonumber(value) or default
  elseif type(value) ~= type(default) then
    return
  end
  local cfg = np.Config()
  if not np.cfgBound then return end
  cfg[key] = value
  if key == "showHostile" or key == "showFriendly" then np.ApplyVisibility() end
  if key ~= "enabled" then np.Invalidate() end
end

-- The client's own switches (desktop style.ApplyVisibility). Applied only
-- when changed in the settings, not at login: the Quick Menu's nameplate
-- actions toggle the same thing on mobile.
function np.ApplyVisibility()
  local cfg = np.Config()
  local fn = Global(cfg.showHostile and "ShowNameplates" or "HideNameplates")
  if type(fn) == "function" then pcall(fn) end
  fn = Global(cfg.showFriendly and "ShowFriendNameplates" or "HideFriendNameplates")
  if type(fn) == "function" then pcall(fn) end
end

-- ---------------------------------------------------------------------------
-- Hooks mobile/nameplateparts.lua replaces (no-ops if it did not load)
-- ---------------------------------------------------------------------------
function np.BuildParts(overlay) end
function np.LayoutParts(overlay) end
function np.RefreshParts(overlay, name) end
function np.RefreshTotem(overlay, name) overlay.totemShown = false end
function np.HideHealth(overlay, kind, name, damaged) return false end
function np.HideByType(overlay, kind, name) return false end
function np.IsCritter(name) return false end
function np.CachedFriend(name) return nil end
function np.TickCast() end

-- Name and level, after np.RefreshTotem and the health bar decision (desktop
-- style.RefreshText). hidden: the hideNameLevel option applies to this plate.
function np.RefreshText(overlay, hidden)
  overlay.textHidden = hidden and true or false
  local shown = not overlay.totemShown and not overlay.textHidden
  local showName = shown and np.Config().showName and true or false
  if showName ~= overlay.cache.nameShown then
    overlay.cache.nameShown = showName
    if showName then overlay.name:Show() else overlay.name:Hide() end
  end
  if shown ~= overlay.cache.levelShown then
    overlay.cache.levelShown = shown
    if shown then overlay.level:Show() else overlay.level:Hide() end
  end
end

function np.RefreshColors(overlay, kind, name)
  if kind == overlay.cache.barColor then return end
  overlay.cache.barColor = kind
  local c = np.COLOR[kind]
  overlay.fill:SetVertexColor(c[1], c[2], c[3], 1)
end

-- ---------------------------------------------------------------------------
-- Nine-slice (core/style.lua U.CreateNineSlice / U.LayoutNineSlice)
-- ---------------------------------------------------------------------------
function np.NineSlice(parent, texture, sheet, cell, cuts, layer)
  local xs = { cell[1], cell[1] + cuts.left, cell[3] - cuts.right, cell[3] }
  local ys = { cell[2], cell[2] + cuts.top, cell[4] - cuts.bottom, cell[4] }
  local group = { pieces = {}, cuts = cuts, shown = true }
  local row, col
  for row = 1, 3 do
    for col = 1, 3 do
      local piece = parent:CreateTexture(nil, layer)
      piece:SetTexture(texture)
      piece:SetTexCoord(xs[col] / sheet[1], xs[col + 1] / sheet[1],
                        ys[row] / sheet[2], ys[row + 1] / sheet[2])
      group.pieces[(row - 1) * 3 + col] = piece
    end
  end
  return group
end

function np.ShowSlices(group, shown)
  group.shown = shown
  local i
  for i = 1, 9 do
    local piece = group.pieces[i]
    if shown and not piece.uuiEmpty then piece:Show() else piece:Hide() end
  end
end

function np.TintSlices(group, r, g, b)
  local i
  for i = 1, 9 do group.pieces[i]:SetVertexColor(r, g, b, 1) end
end

-- One point and a size per piece: two-point anchoring failed on desktop.
function np.LayoutSlices(group, frame, scale, width, height, outset)
  local c = group.cuts
  local oL, oT, oR, oB = outset.left, outset.top, outset.right, outset.bottom
  local k = scale
  local across = (c.left - oL) + (c.right - oR)
  if across > 0 and across * k > width then k = width / across end
  local down = (c.top - oT) + (c.bottom - oB)
  if down > 0 and down * k > height then k = height / down end
  local xs = { -oL * k, (c.left - oL) * k,
               width - (c.right - oR) * k, width + oR * k }
  local ys = { -oT * k, (c.top - oT) * k,
               height - (c.bottom - oB) * k, height + oB * k }
  local row, col
  for row = 1, 3 do
    for col = 1, 3 do
      local piece = group.pieces[(row - 1) * 3 + col]
      local w, h = xs[col + 1] - xs[col], ys[row + 1] - ys[row]
      piece:ClearAllPoints()
      piece:SetPoint("TOPLEFT", frame, "TOPLEFT", xs[col], -ys[row])
      piece.uuiEmpty = w < 0.01 or h < 0.01
      if not piece.uuiEmpty then
        piece:SetWidth(w)
        piece:SetHeight(h)
      end
      if piece.uuiEmpty or not group.shown then piece:Hide() else piece:Show() end
    end
  end
end

-- 1-unit edges just outside `frame` (desktop U.CreateBorder), for the flat
-- themes' outlines; one point and a size each (np.LayoutEdges).
function np.Edges(frame, layer)
  local edges = {}
  local i
  for i = 1, 4 do
    local edge = frame:CreateTexture(nil, layer or "OVERLAY")
    edge:SetTexture(np.WHITE)
    edge:Hide()
    edges[i] = edge
  end
  return edges
end

function np.LayoutEdges(edges, frame, width, height)
  if not edges then return end
  local spots = {
    { "TOPLEFT", "TOPLEFT", -1, 1, width + 2, 1 },
    { "TOPLEFT", "BOTTOMLEFT", -1, 0, width + 2, 1 },
    { "TOPLEFT", "TOPLEFT", -1, 0, 1, height },
    { "TOPLEFT", "TOPRIGHT", 0, 0, 1, height },
  }
  local i
  for i = 1, 4 do
    local s, edge = spots[i], edges[i]
    edge:ClearAllPoints()
    edge:SetPoint(s[1], frame, s[2], s[3], s[4])
    edge:SetWidth(s[5])
    edge:SetHeight(s[6])
  end
end

function np.ShowEdges(edges, shown, r, g, b)
  if not edges then return end
  local i
  for i = 1, 4 do
    if shown then
      edges[i]:SetVertexColor(r, g, b, 1)
      edges[i]:Show()
    else
      edges[i]:Hide()
    end
  end
end

-- ---------------------------------------------------------------------------
-- Native plate: classify and mute (desktop ClassifyPlate / MuteNativePlate)
-- ---------------------------------------------------------------------------
function np.Reject(reason)
  np.lastReject = reason
  if np.sweeping then return nil end  -- counted on first sight only
  np.diag.reasons[reason] = (np.diag.reasons[reason] or 0) + 1
  return nil
end

local function IsNumeric(text)
  return type(text) == "string" and tonumber(text) ~= nil
end

function np.Classify(frame)
  np.lastReject = nil
  local name = Call(frame, "GetName")
  if type(name) == "string" then
    if string.find(name, "^UnrealUIMobilePlate%d+$") then
      return np.Reject("own-overlay")
    end
    if string.find(name, "Thumbstick") or
       string.find(name, "^GroupLootFrame%d+$") or
       name == "ShopFrameScanTooltip" then
      return np.Reject("named-frame")
    end
  end
  local ok, regions = pcall(PackRegions, frame)
  if not ok or type(regions) ~= "table" then return np.Reject("no-regions") end

  local parts = { textures = {}, fontstrings = {} }
  local i
  for i = 1, table.getn(regions) do
    local region = regions[i]
    local kind = Call(region, "GetObjectType")
    if kind == "FontString" then
      table.insert(parts.fontstrings, region)
    elseif kind == "Texture" then
      table.insert(parts.textures, region)
      local texture = Call(region, "GetTexture")
      if type(texture) == "string" then
        if string.find(texture, "Nameplate%-Border") then
          parts.border = region
        elseif string.find(texture, "Elite") or string.find(texture, "Rare") then
          parts.levelicon = region
        elseif string.find(texture, "RaidTargetingIcon") then
          parts.raidicon = region
        end
      end
    end
  end

  local kidsOk, kids = pcall(PackChildren, frame)
  if kidsOk and type(kids) == "table" then
    for i = 1, table.getn(kids) do
      local kid = kids[i]
      local valueOk, getValue = pcall(IndexOf, kid, "GetValue")
      local hasValue = valueOk and type(getValue) == "function"
      if hasValue or Call(kid, "GetObjectType") == "StatusBar" then
        if not parts.healthbar then parts.healthbar = kid
        elseif not parts.castbar then parts.castbar = kid end
      end
    end
  end

  local fonts = table.getn(parts.fontstrings)
  if parts.border then
    parts.detector = "border-texture"
  elseif parts.healthbar and fonts >= 1 then
    parts.detector = "healthbar+name"
  elseif fonts >= 2 then
    parts.detector = "name+level-fontstrings"
  else
    return np.Reject("shape tex=" .. table.getn(parts.textures) ..
                     " fs=" .. fonts .. " bar=" .. (parts.healthbar and "y" or "n"))
  end
  np.ResolveText(parts)
  return parts
end

-- The level is whichever fontstring reads as a number; plates are recycled.
function np.ResolveText(parts)
  local a, b = parts.fontstrings[1], parts.fontstrings[2]
  if b and IsNumeric(Read(a, "GetText")) then
    parts.level, parts.name = a, b
  else
    parts.name, parts.level = a, b
  end
end

local function MuteTexture(region)
  if not region then return end
  pcall(region.SetTexture, region, nil)
  pcall(region.SetAlpha, region, 0)
end

-- Alpha alone leaves a native fill drawn (statusbar.native_fill_hide_routes):
-- a transparent fill texture, collapsed, and its own regions muted.
local function MuteBar(bar)
  if not bar then return end
  pcall(bar.SetStatusBarTexture, bar, np.clearTexture)
  pcall(bar.SetAlpha, bar, 0)
  pcall(bar.SetHeight, bar, 0.01)
  pcall(bar.SetWidth, bar, 0.01)
  local ok, regions = pcall(PackRegions, bar)
  if not ok or type(regions) ~= "table" then return end
  local i
  for i = 1, table.getn(regions) do
    if Call(regions[i], "GetObjectType") == "Texture" then MuteTexture(regions[i]) end
  end
end

-- Parked far off screen: the client shows the native level again every frame
-- and drew it despite alpha 0, but keeps our anchor (emulator 2026-12-04).
-- GetText still reads it.
local function MuteFont(fs)
  if not fs then return end
  local _, size, flags = Call(fs, "GetFont")
  pcall(fs.SetFont, fs, np.invisibleFont, tonumber(size) or 12, flags)
  pcall(fs.SetAlpha, fs, 0)
  if pcall(fs.ClearAllPoints, fs) then
    pcall(fs.SetPoint, fs, "TOPRIGHT", UIParent, "BOTTOMLEFT", -2000, -2000)
  end
end

-- Every fontstring of the plate, its child frames and theirs (user report
-- 2026-12-02: a second, native level showed under the bar): the plate's own
-- region list at discovery time missed it. Our overlay is skipped.
local function MuteFonts(frame, overlay, depth)
  local ok, regions = pcall(PackRegions, frame)
  local i
  if ok and type(regions) == "table" then
    for i = 1, table.getn(regions) do
      if Call(regions[i], "GetObjectType") == "FontString" then
        MuteFont(regions[i])
      end
    end
  end
  if depth <= 0 then return end
  local kidsOk, kids = pcall(PackChildren, frame)
  if not kidsOk or type(kids) ~= "table" then return end
  for i = 1, table.getn(kids) do
    if kids[i] ~= overlay then MuteFonts(kids[i], overlay, depth - 1) end
  end
end

-- Not hidden: GetText, the elite icon's IsShown and the raid icon's texture
-- cell stay the only signals.
function np.Mute(parts, plate, overlay)
  MuteFonts(plate, overlay, 2)
  MuteBar(parts.healthbar)
  MuteBar(parts.castbar)
  local i
  for i = 1, table.getn(parts.textures) do
    local region = parts.textures[i]
    if region == parts.raidicon then
      if region then pcall(region.SetAlpha, region, 0) end
    else
      MuteTexture(region)
    end
  end
  for i = 1, table.getn(parts.fontstrings) do
    MuteFont(parts.fontstrings[i])
  end
  local ok, children = pcall(PackChildren, plate)
  if not ok or type(children) ~= "table" then return end
  for i = 1, table.getn(children) do
    local child = children[i]
    if child and child ~= overlay and child ~= parts.healthbar and
       child ~= parts.castbar then
      pcall(child.Hide, child)
      pcall(child.SetAlpha, child, 0)
    end
  end
end

-- The full np.Mute walks every region and child of the plate and sets fonts,
-- anchors and bar textures. Run for each plate on every refresh it kept a
-- phone's game thread busy without a pause. So: in full when the plate shows
-- or changes unit and once per MUTE_PERIOD; in between, only a known part the
-- client brought back (alpha, a bar's size, a texture).
np.MUTE_PERIOD = 1

local function Visible(region)
  return (tonumber(Read(region, "GetAlpha")) or 1) > 0
end

local function BarBack(bar)
  return bar and (Visible(bar) or (tonumber(Read(bar, "GetWidth")) or 0) > 1)
end

function np.KeepMuted(overlay, name)
  local parts, now = overlay.parts, GetTime()
  if overlay.mutedName ~= (name or "") or now >= (overlay.muteAt or 0) then
    overlay.mutedName = name or ""
    overlay.muteAt = now + np.MUTE_PERIOD
    np.Mute(parts, overlay.plate, overlay)
    return
  end
  if BarBack(parts.healthbar) then MuteBar(parts.healthbar) end
  if BarBack(parts.castbar) then MuteBar(parts.castbar) end
  local i
  for i = 1, table.getn(parts.textures) do
    local region = parts.textures[i]
    if region == parts.raidicon then
      if Visible(region) then pcall(region.SetAlpha, region, 0) end
    elseif Visible(region) or Read(region, "GetTexture") then
      MuteTexture(region)
    end
  end
  for i = 1, table.getn(parts.fontstrings) do
    if Visible(parts.fontstrings[i]) then MuteFont(parts.fontstrings[i]) end
  end
end

-- ---------------------------------------------------------------------------
-- Overlay (desktop BuildOverlay / style.Layout)
-- ---------------------------------------------------------------------------
function np.Label(parent, size, justify, layer)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY", "GameFontNormal")
  fs.uuiFontPath = Call(fs, "GetFont")
  np.SetFontSize(fs, size)
  if justify then pcall(fs.SetJustifyH, fs, justify) end
  fs:SetTextColor(1, 1, 1, 1)
  return fs
end

function np.SetFontSize(fs, size)
  if not fs or type(fs.uuiFontPath) ~= "string" then return end
  if fs.uuiFontSize == size then return end
  fs.uuiFontSize = size
  pcall(fs.SetFont, fs, fs.uuiFontPath, size, "OUTLINE")
end

-- The flat texture of this session's theme, or nil for Modern WoW's art.
function np.FlatTexture()
  local style = M.theme and M.theme.Style() or "modern-wow"
  return np.flat[style]
end

-- A child frame of the overlay, kept for np.SetLevel.
function np.Frame(overlay, parent)
  local frame = CreateFrame("Frame", nil, parent or overlay)
  table.insert(overlay.frames, frame)
  return frame
end

-- `preview`: a settings preview role (mobile/nameplatepreview.lua). Its
-- overlay is a plain child of the preview box: no global name, no world
-- strata or scale, and `plate` is that box.
function np.Build(plate, parts, preview)
  local art = np.art
  local flat = np.FlatTexture()
  local overlay
  if preview then
    overlay = CreateFrame("Frame", nil, plate)
    overlay.preview = preview
    overlay.baseScale = 1
  else
    np.count = np.count + 1
    overlay = CreateFrame("Frame", "UnrealUIMobilePlate" .. np.count, plate)
    pcall(overlay.SetFrameStrata, overlay, "BACKGROUND")
    overlay.baseScale = 1
    pcall(function() overlay.baseScale = UIParent:GetScale() or 1 end)
    pcall(overlay.SetScale, overlay, overlay.baseScale)
  end
  overlay.zoom = 1
  overlay.plate = plate
  overlay.parts = parts
  overlay.cache = {}
  overlay.frames = {}
  overlay.flat = flat
  overlay.classic = M.theme and M.theme.Style() == "classic-wow" or false
  overlay.k = overlay.classic and np.classic.scale or (flat and 1 or art.scale)
  -- How far the border art reaches past the bar; np.Layout sets them.
  overlay.overArt, overlay.underArt = 0, 0

  local health = np.Frame(overlay)
  health:SetPoint("BOTTOM", overlay, "BOTTOM", 0, 0)
  overlay.health = health

  -- Fill cropped to the health fraction, not squeezed (desktop CropFill).
  -- Classic: under the border art.
  local fill = health:CreateTexture(nil, overlay.classic and "BORDER" or "ARTWORK")
  fill:SetTexture(flat or art.texture)
  fill:SetPoint("TOPLEFT", health, "TOPLEFT", 0, 0)
  overlay.fill = fill

  if flat then
    local bg = health:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture(np.WHITE)
    bg:SetAllPoints(health)
    local c = np.FLAT_BG
    bg:SetVertexColor(c[1], c[2], c[3], c[4])
    -- No resting outline: the edges are the target / reaction outlines only.
    overlay.edges = np.Edges(health)
    if overlay.classic then
      local c2 = np.classic
      overlay.border = np.NineSlice(health, c2.texture, c2.sheet, c2.cell,
                                    c2.slices, "ARTWORK")
    end
  else
    overlay.frameSlices = np.NineSlice(health, art.texture, art.sheet, art.background,
                                       art.backgroundSlices, "BACKGROUND")
    local sheet = art.selectedSheet
    overlay.selected = np.NineSlice(health, art.selectedTexture, sheet,
                                    { 0, 0, sheet[1], sheet[2] },
                                    art.selectedSlices, "OVERLAY")
    np.ShowSlices(overlay.selected, false)
  end

  local cfg = np.Config()
  overlay.text = np.Label(health, cfg.healthTextSize)
  overlay.name = np.Label(overlay, cfg.nameSize, overlay.classic and "CENTER" or "LEFT")
  if not overlay.classic then
    overlay.name:SetPoint("BOTTOMLEFT", health, "TOPLEFT", 0, 2)
  end
  -- Classic: on a frame above the bar's, or the border box covers it.
  local levelParent = overlay
  if overlay.classic then
    levelParent = np.Frame(overlay)
    levelParent.uuiRaise = 1
    levelParent:SetAllPoints(overlay)
  end
  overlay.level = np.Label(levelParent, cfg.levelSize)
  -- Modern WoW: right of the bar, level with it (user request, 2026-12-04).
  -- Classic: np.Layout centres it in the border's box.
  if overlay.classic then
    overlay.level:SetPoint("CENTER", health, "RIGHT", 0, 0)
  elseif flat then
    overlay.level:SetPoint("BOTTOMRIGHT", health, "TOPRIGHT", 0, 2)
  else
    overlay.level:SetPoint("LEFT", health, "RIGHT", np.LEVEL_GAP, 0)
  end

  local ok, err = pcall(np.BuildParts, overlay)
  if not ok then
    np.diag.failures = np.diag.failures + 1
    np.diag.lastFailure = tostring(err)
  end
  np.Layout(overlay)
  return overlay
end

-- Offsets are in the overlay's own scale, so a zoomed plate divides them back
-- out and stays where the unzoomed one was.
function np.Anchor(overlay)
  local scale = (overlay.baseScale or 1) * (overlay.zoom or 1)
  if overlay.preview then
    -- The bar's bottom centre at the box point the preview chose (box units).
    overlay:ClearAllPoints()
    overlay:SetPoint("BOTTOM", overlay.plate, "BOTTOMLEFT",
                     (overlay.previewX or 0) / scale, (overlay.previewY or 0) / scale)
    return
  end
  local lift = np.LIFT + (np.Config().verticalOffset or 0) +
               (overlay.marked and np.MARKER_LIFT or 0)
  overlay:ClearAllPoints()
  overlay:SetPoint("TOP", overlay.plate, "TOP", 0, lift / (overlay.zoom or 1))
end

-- Modern WoW: the room the level takes right of the bar (desktop
-- style.LevelReach); 0 where the level sits above the bar.
np.LEVEL_GAP = 4
function np.LevelReach(overlay)
  if overlay.classic then
    local c = np.classic
    return math.floor((c.cell[3] - c.window.right) * (overlay.borderScale or 1) + 0.5)
  end
  if overlay.flat then return 0 end
  return np.LEVEL_GAP + math.floor(np.Config().levelSize * 1.8 + 0.5)
end

-- Every size and position the options control: at build and after any change.
function np.Layout(overlay)
  local cfg = np.Config()
  local art = np.art
  local k = overlay.k
  local width = cfg.width * k
  local height = overlay.flat and cfg.healthHeight * k or cfg.artHealthHeight * k
  overlay.width, overlay.height = width, height
  if overlay.border then
    local c = np.classic
    local s = height / (c.window.bottom - c.window.top)
    overlay.borderScale = s
    -- The art's top row is a faint glow, so the name may sit one unit into it.
    overlay.overArt = math.floor((c.window.top - c.cell[2]) * s + 0.5) - 1
    overlay.underArt = math.floor((c.cell[4] - c.window.bottom) * s + 0.5)
  end

  overlay:SetWidth(width)
  overlay:SetHeight(height + cfg.nameSize + 4 + overlay.overArt)
  np.Anchor(overlay)
  local health = overlay.health
  health:SetWidth(width)
  health:SetHeight(height)
  overlay.fill:SetHeight(height)
  overlay.cache.fill = nil

  if overlay.frameSlices then
    local bg, window = art.background, art.backgroundWindow
    np.LayoutSlices(overlay.frameSlices, health,
      art.healthHeight * k / (window.bottom - window.top), width, height, {
        left = window.left,
        top = window.top,
        right = bg[3] - bg[1] - window.right,
        bottom = bg[4] - bg[2] - window.bottom,
      })
  end
  if overlay.selected then
    local sheet, inset = art.selectedSheet, art.selectedInset
    local s = (art.healthHeight + inset.top - inset.bottom) * k / sheet[2]
    np.LayoutSlices(overlay.selected, health, s, width, height, {
      left = -inset.left * k / s,
      top = inset.top * k / s,
      right = inset.right * k / s,
      bottom = -inset.bottom * k / s,
    })
  end
  np.LayoutEdges(overlay.edges, health, width, height)
  if overlay.border then
    local c, s = np.classic, overlay.borderScale
    np.LayoutSlices(overlay.border, health, s, width, height, {
      left = c.window.left - c.cell[1],
      top = c.window.top - c.cell[2],
      right = c.cell[3] - c.window.right,
      bottom = c.cell[4] - c.window.bottom,
    })
    overlay.level:ClearAllPoints()
    overlay.level:SetPoint("CENTER", health, "RIGHT", (c.levelX - c.window.right) * s, 0)
  end

  np.LayoutName(overlay, cfg, width)
  np.SetFontSize(overlay.name, cfg.nameSize)
  np.SetFontSize(overlay.level, cfg.levelSize)
  local text = overlay.text
  np.SetFontSize(text, cfg.healthTextSize)
  text:ClearAllPoints()
  -- Modern WoW: the digits sat low inside the framed bar (desktop style.Layout).
  local lift = overlay.flat and 0 or 1
  if cfg.healthTextPos == "LEFT" then
    text:SetPoint("LEFT", health, "LEFT", 3, lift)
  elseif cfg.healthTextPos == "RIGHT" then
    text:SetPoint("RIGHT", health, "RIGHT", -3, lift)
  else
    text:SetPoint("CENTER", health, "CENTER", 0, lift)
  end

  local ok, err = pcall(np.LayoutParts, overlay)
  if not ok then
    np.diag.failures = np.diag.failures + 1
    np.diag.lastFailure = tostring(err)
  end
  np.SetFill(overlay, overlay.fraction or 1)
end

-- The name's anchor, width and justification from the Name alignment option
-- (desktop style.Layout; user request, 2026-12-15). The Classic border has
-- the level beside it, a flat bar has it above the bar's right end (28 clear).
function np.LayoutName(overlay, cfg, width)
  local name, health = overlay.name, overlay.health
  local align = cfg.nameAlign
  local clear = (overlay.classic or not overlay.flat) and 0 or 28
  local y = overlay.classic and overlay.overArt or 2
  name:ClearAllPoints()
  if align == "CENTER" then
    name:SetWidth(width - clear * 2)
    name:SetPoint("BOTTOM", health, "TOP", 0, y)
  elseif align == "RIGHT" then
    name:SetWidth(width - clear)
    name:SetPoint("BOTTOMRIGHT", health, "TOPRIGHT", -clear, y)
  else
    align = "LEFT"
    name:SetWidth(overlay.classic and width or width - 28)
    name:SetPoint("BOTTOMLEFT", health, "TOPLEFT", 0, y)
  end
  pcall(name.SetJustifyH, name, align)
end

function np.SetFill(overlay, fraction)
  fraction = Clamp(fraction)
  overlay.fraction = fraction
  if fraction == overlay.cache.fill then return end
  overlay.cache.fill = fraction
  if fraction <= 0 then
    overlay.fill:Hide()
    return
  end
  if overlay.flat then
    overlay.fill:SetTexCoord(0, fraction, 0, 1)
  else
    local art = np.art
    local cell, sheet = art.fill, art.sheet
    local u1 = cell[1] / sheet[1]
    local u2 = cell[3] / sheet[1]
    overlay.fill:SetTexCoord(u1, u1 + (u2 - u1) * fraction,
                             cell[2] / sheet[2], cell[4] / sheet[2])
  end
  overlay.fill:SetWidth(overlay.width * fraction)
  overlay.fill:Show()
end

-- Every plate stays in BACKGROUND, under the chat (LOW, mobile/chat.lua; user
-- request 2026-12-01), and at the bottom frame levels, so other BACKGROUND
-- interface such as a quest tracker draws over it (user request 2026-12-02).
-- The target is put one level above the other plates; the overlay's own
-- frames (bar, cast bar, debuffs, combo points) follow it.
function np.SetLevel(overlay, target)
  local level = (overlay.baseLevel or 0) + (target and np.TARGET_LEVEL or 0)
  pcall(overlay.SetFrameLevel, overlay, level)
  local i
  for i = 1, table.getn(overlay.frames) do
    local frame = overlay.frames[i]
    pcall(frame.SetFrameLevel, frame, level + (frame.uuiRaise or 0))
  end
end

-- ---------------------------------------------------------------------------
-- Option helpers (desktop style.*)
-- ---------------------------------------------------------------------------

-- Unit frames' difficulty bands (desktop DifficultyColor; keep in step).
function np.DifficultyColor(level)
  level = tonumber(level)
  if not level or level < 0 then return 1.00, 0.10, 0.10 end
  local native = Global("GetDifficultyColor")
  if type(native) == "function" then
    local ok, c = pcall(native, level)
    if ok and type(c) == "table" and type(c.r) == "number" and
       type(c.g) == "number" and type(c.b) == "number" then
      return c.r, c.g, c.b
    end
  end
  local ok, value = pcall(UnitLevel, "player")
  local playerLevel = ok and tonumber(value) or 1
  local green
  local range = Global("GetQuestGreenRange")
  if type(range) == "function" then
    local ok2, v = pcall(range)
    green = ok2 and tonumber(v) or nil
  end
  if not green or green <= 0 then green = 7 end
  if level <= 0 then return 0.69, 0.69, 0.69 end
  local diff = level - playerLevel
  if diff >= 5 then return 1.00, 0.10, 0.10 end
  if diff >= 3 then return 1.00, 0.50, 0.25 end
  if diff >= -2 then return 1.00, 1.00, 0.00 end
  if -diff <= green then return 0.25, 0.75, 0.25 end
  return 0.50, 0.50, 0.50
end

function np.Number(value)
  value = math.floor(value + 0.5)
  if np.Config().abbrevNumbers then
    if value >= 1000000 then
      return string.format("%.1fm", value / 1000000)
    elseif value >= 1000 then
      return string.format("%.1fk", value / 1000)
    end
  end
  return tostring(value)
end

-- current/total are real hit points when core/unitvitals.lua knows them, nil
-- for players and unknown creatures; perc (0..100) always exists.
function np.HealthText(current, total, perc)
  local format = np.Config().healthFormat
  local pct = string.format("%d%%", math.floor(perc + 0.5))
  if not current or not total then
    if format == "deficit" then
      if perc >= 99.5 then return "" end
      return string.format("-%d%%", math.floor(100 - perc + 0.5))
    end
    return pct
  end
  if format == "percent" then return pct end
  if format == "current" then return np.Number(current) end
  if format == "curperc" then return np.Number(current) .. " (" .. pct .. ")" end
  if format == "deficit" then
    if total - current < 0.5 then return "" end
    return "-" .. np.Number(total - current)
  end
  return np.Number(current) .. " / " .. np.Number(total)
end

-- First character, whole: a byte cut would break a Cyrillic or CJK name.
function np.Initial(word)
  local _, last = string.find(word, "^[\1-\127\192-\255][\128-\191]*")
  return string.sub(word, 1, last or 1) .. ". "
end

np.NAME_LIMIT = 20

-- Shorten the first word, then every word but the last, until the name fits.
function np.ShortName(name)
  if not np.Config().abbrevNames or type(name) ~= "string" or
     string.len(name) <= np.NAME_LIMIT then
    return name
  end
  name = string.gsub(name, "^(%S+) ", np.Initial)
  if string.len(name) > np.NAME_LIMIT then
    name = string.gsub(name, "(%S+) ", np.Initial)
  end
  return name
end

-- Target outline wins over a reaction outline; Modern WoW keeps its white
-- selected frame on the target when neither applies (desktop RefreshOutline).
function np.RefreshOutline(overlay, kind)
  local cfg = np.Config()
  local key, r, g, b = "none", 0, 0, 0
  if overlay.isTarget and cfg.targetOutline then
    key, r, g, b = "target", cfg.highlightR, cfg.highlightG, cfg.highlightB
  elseif np.OUTLINE_KEY[kind] and cfg[np.OUTLINE_KEY[kind]] then
    key = kind
    local c = np.COLOR[kind]
    r, g, b = c[1], c[2], c[3]
  elseif overlay.isTarget and overlay.selected then
    key, r, g, b = "selected", 1, 1, 1
  end
  key = key .. ":" .. r .. ":" .. g .. ":" .. b
  if key == overlay.cache.border then return end
  overlay.cache.border = key
  local shown = string.sub(key, 1, 4) ~= "none"
  if overlay.selected then
    if shown then np.TintSlices(overlay.selected, r, g, b) end
    np.ShowSlices(overlay.selected, shown)
  else
    np.ShowEdges(overlay.edges, shown, r, g, b)
  end
end

-- Target zoom: the whole overlay scales, so text and art stay in proportion.
function np.RefreshZoom(overlay)
  local cfg = np.Config()
  local zoom = 1
  if overlay.isTarget and cfg.targetZoom then
    zoom = 1 + (tonumber(cfg.targetZoomPercent) or 0) / 100
  end
  if zoom == overlay.zoom then return end
  overlay.zoom = zoom
  pcall(overlay.SetScale, overlay, overlay.baseScale * zoom)
  np.Anchor(overlay)
end

-- ---------------------------------------------------------------------------
-- Discovery
-- ---------------------------------------------------------------------------
local function WatchPlate(overlay)
  if overlay.watchIndex then return end
  local index = table.getn(np.watched) + 1
  np.watched[index] = overlay
  overlay.watchIndex = index
end

local function SleepPlate(overlay)
  local index = overlay.watchIndex
  if not index or overlay.pollShow then return end
  local last = table.getn(np.watched)
  local tail = np.watched[last]
  np.watched[index] = tail
  tail.watchIndex = index
  np.watched[last] = nil
  overlay.watchIndex = nil
end

-- A native show can precede the new unit's text. Only queue work here.
local function HookPlateShow(plate, overlay)
  return plate:HookScript("OnShow", function()
    np.diag.shows = np.diag.shows + 1
    overlay.woke = true
    WatchPlate(overlay)
  end)
end

function np.Adopt(frame)
  local parts = np.Classify(frame)
  if not parts then
    if not np.sweeping then np.diag.rejected = np.diag.rejected + 1 end
    return nil
  end
  -- A retry takes only the border signature: an older frame that grew a bar
  -- and text later is more likely FrameXML, and adopting mutes its children.
  if np.sweeping and parts.detector ~= "border-texture" then return nil end
  -- The stock plate stays until its replacement exists.
  local ok, overlay = pcall(np.Build, frame, parts)
  if not ok or not overlay then
    np.diag.failures = np.diag.failures + 1
    np.diag.lastFailure = tostring(overlay)
    return nil
  end
  np.Mute(parts, frame, overlay)
  np.SetLevel(overlay, false)
  np.registry[frame] = overlay
  table.insert(np.order, overlay)
  WatchPlate(overlay)
  local hooked, result = pcall(HookPlateShow, frame, overlay)
  overlay.pollShow = not hooked or result == false
  if overlay.pollShow then np.diag.hookFailures = np.diag.hookFailures + 1 end
  np.diag.plates = np.diag.plates + 1
  np.diag.detector = parts.detector
  if parts.healthbar then np.diag.withHealthBar = np.diag.withHealthBar + 1 end
  return overlay
end

-- New WorldFrame children, a few per tick. A shrinking count rescans. Every
-- SWEEP seconds the children not adopted are walked again: a plate rejected
-- while still empty, or a child replaced at the same count, gets its overlay.
-- Named frames and our own overlays are never plates and are not retried.
function np.Scan()
  local world = Global("WorldFrame")
  local count = tonumber(Call(world, "GetNumChildren"))
  if not count then return end
  np.diag.worldChildren = count
  if count < np.scanned then np.scanned = 0 end
  if count == np.scanned then
    local now = GetTime()
    if not np.firstDone or now < np.nextSweep then return end
    np.nextSweep = now + np.SWEEP
    np.scanned = 0
  end
  if not world then return end
  local ok, kids = pcall(PackChildren, world)
  if not ok or type(kids) ~= "table" then return end
  local last = math.min(count, np.scanned + np.CLASSIFY_PER_TICK)
  local i
  for i = np.scanned + 1, last do
    local child = kids[i]
    if child and not np.registry[child] and not np.final[child] then
      local fresh = i > np.seen
      np.sweeping = not fresh
      local overlay = np.Adopt(child)
      np.sweeping = false
      if not overlay and (np.lastReject == "own-overlay" or
         np.lastReject == "named-frame" or
         type(Call(child, "GetName")) == "string") then
        np.final[child] = true
      end
      local arrivals = np.diag.arrivals
      if (fresh or overlay) and np.firstDone and table.getn(arrivals) < 8 then
        table.insert(arrivals, {
          name = Call(child, "GetName"),
          otype = Call(child, "GetObjectType"),
          adopted = overlay and true or false,
          retried = not fresh or nil,
        })
      end
    end
  end
  if last > np.seen then np.seen = last end
  np.scanned = last
  if last == count then
    np.firstDone = true
    if np.nextSweep == 0 then np.nextSweep = GetTime() + np.SWEEP end
  end
end

-- ---------------------------------------------------------------------------
-- Refresh (desktop RefreshPlate)
-- ---------------------------------------------------------------------------
function np.UnitKind(unit)
  if not Truth(UnitExists, unit) then return nil end
  if Truth(UnitIsPlayer, unit) and not Truth(UnitCanAttack, "player", unit) then
    return "FRIENDLY_UNIT"
  end
  local ok, value = pcall(UnitReaction, unit, "player")
  value = ok and tonumber(value) or nil
  if not value then return nil end
  if value <= 3 then return "ENEMY" end
  if value == 4 then return "NEUTRAL" end
  return "FRIENDLY_NPC"
end

function np.Learn(unit)
  local kind = np.UnitKind(unit)
  if not kind then return end
  local ok, name = pcall(UnitName, unit)
  if ok and type(name) == "string" then
    np.byName[name] = kind
    np.isPlayer[name] = Truth(UnitIsPlayer, unit)
  end
end

-- A name not yet seen live (desktop reaction.FromDatabase): its base reaction
-- from Database/unit_reactions.lua, found through U.unitNames. Every id sharing
-- the name must agree, else nil.
np.LETTER = { H = "ENEMY", N = "NEUTRAL", F = "FRIENDLY_NPC" }
np.fromDb = {}

function np.ReactionLetter(id)
  local value = M.unitReactions.byId[id] or "H"
  if string.len(value) == 1 then return value end
  -- Eight letters, in UnitRace's numeric order.
  if not np.race then
    local ok, _, _, raceId = pcall(UnitRace, "player")
    np.race = ok and tonumber(raceId) or 0
  end
  if np.race < 1 or np.race > 8 then return nil end
  return string.sub(value, np.race, np.race)
end

function np.FromDatabase(name)
  local cached = np.fromDb[name]
  if cached ~= nil then return cached or nil end
  local result = false
  if M.unitNames and M.unitReactions then
    local entry = M.unitNames[name]
    local letter
    if type(entry) == "number" then
      letter = np.ReactionLetter(entry)
    elseif type(entry) == "table" then
      local i
      for i = 1, table.getn(entry) do
        local one = np.ReactionLetter(entry[i])
        if not one or (letter and one ~= letter) then
          letter = nil
          break
        end
        letter = one
      end
    end
    result = letter and np.LETTER[letter] or false
  end
  np.fromDb[name] = result
  return result or nil
end

-- The client tints the plate's fill texture by reaction, and on mobile the
-- tint reads back through GetVertexColor even on our muted fill (MuMu
-- 2026-12-09: friendly NPC 0,1,0, ally player 0,0,1). GetStatusBarColor does
-- not exist (statusbar.getstatusbarcolor_missing). Grey (tapped) or anything
-- else unmapped falls through to the name-based guesses.
function np.BarTint(parts)
  local fill = parts.healthbar and Call(parts.healthbar, "GetStatusBarTexture")
  local r, g, b = Call(fill, "GetVertexColor")
  if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then
    return nil
  end
  return r, g, b
end

function np.BarKind(parts)
  local r, g, b = np.BarTint(parts)
  if not r then return nil end
  if r > 0.8 and g < 0.3 and b < 0.3 then return "ENEMY" end
  if r > 0.8 and g > 0.8 and b < 0.3 then return "NEUTRAL" end
  if r < 0.3 and g > 0.8 and b < 0.3 then return "FRIENDLY_NPC" end
  if r < 0.3 and g < 0.3 and b > 0.8 then return "FRIENDLY_UNIT" end
  return nil
end

-- Health as (value, maximum) above zero; nil without data.
local function ReadHealth(overlay)
  local bar = overlay.parts.healthbar
  if bar then
    local value = tonumber(Read(bar, "GetValue"))
    local low, high = Read(bar, "GetMinMaxValues")
    low, high = tonumber(low) or 0, tonumber(high)
    if value and high and high > low then return value - low, high - low end
  end
  if overlay.isTarget then
    local ok, hp = pcall(UnitHealth, "target")
    local ok2, hpMax = pcall(UnitHealthMax, "target")
    hp, hpMax = ok and tonumber(hp), ok2 and tonumber(hpMax)
    if hp and hpMax and hpMax > 0 then return hp, hpMax end
  end
  return nil
end

function np.Refresh(overlay, hasTarget, targetName)
  local parts, plate, cache = overlay.parts, overlay.plate, overlay.cache
  overlay.woke = nil
  local visible = Read(plate, "IsVisible")
  if not visible then
    SleepPlate(overlay)
  elseif not overlay.watchIndex then
    -- The full pass caught a show without OnShow. Keep watching this plate
    -- every frame from now on, just as when HookScript is unavailable.
    np.diag.missedShows = np.diag.missedShows + 1
    overlay.pollShow = true
    WatchPlate(overlay)
  end
  local alpha = visible and (tonumber(Read(plate, "GetAlpha")) or 1) or 0
  if alpha <= 0 then
    overlay.isTarget = false
    if np.targetOverlay == overlay then np.targetOverlay = nil end
    -- Once: the client pools its plates, so after a town or a raid most of
    -- np.order is hidden.
    if cache.visible ~= false then
      cache.visible = false
      overlay.mutedName = nil
      pcall(np.RefreshParts, overlay, nil)
      overlay:Hide()
    end
    return
  end
  local cfg = np.Config()
  if cache.visible ~= true then
    cache.visible = true
    overlay:Show()
  end

  np.ResolveText(parts)
  local name = Read(parts.name, "GetText")
  np.KeepMuted(overlay, name)
  local levelText = Read(parts.level, "GetText")
  cache.plateName = name

  -- Only the name links the icon to a plate, so namesakes move too.
  local marked = name ~= nil and name == np.marked
  if marked ~= (overlay.marked or false) then
    overlay.marked = marked
    np.Anchor(overlay)
  end

  -- No per-plate unit: the target's plate is the fully opaque one.
  overlay.isTarget = hasTarget and alpha >= 1 and
                     (not targetName or targetName == name) and true or false
  if overlay.isTarget then np.targetOverlay = overlay end

  if name ~= cache.name then
    cache.name = name
    overlay.name:SetText(np.ShortName(name) or "")
  end

  local suffix = ""
  if parts.levelicon and Read(parts.levelicon, "IsShown") then suffix = "+" end
  local level = parts.level and ((levelText or "??") .. suffix) or ""
  if level ~= cache.level then
    cache.level = level
    overlay.level:SetText(level)
  end
  -- Recoloured when the player levels too, not only when the text changes.
  local okLevel, playerLevel = pcall(UnitLevel, "player")
  playerLevel = okLevel and playerLevel or nil
  if level ~= cache.levelColor or playerLevel ~= cache.levelColorFor then
    cache.levelColor, cache.levelColorFor = level, playerLevel
    local r, g, b = np.DifficultyColor(levelText)
    overlay.level:SetTextColor(r, g, b, 1)
  end

  local kind = overlay.isTarget and np.UnitKind("target") or nil
  kind = kind or np.BarKind(parts) or
         (name and (np.byName[name] or np.CachedFriend(name) or
                            np.FromDatabase(name))) or "ENEMY"
  cache.kind = kind
  np.RefreshColors(overlay, kind, name)
  -- Before the health bar, whose visibility depends on it (np.HideHealth).
  np.RefreshTotem(overlay, name)

  local value, maximum = ReadHealth(overlay)
  local hideBar = np.HideHealth(overlay, kind, name, value and value < maximum)
  np.RefreshText(overlay, hideBar and cfg.hideNameLevel and
                          np.HideByType(overlay, kind, name))
  if value and not hideBar then
    if not Read(overlay.health, "IsShown") then overlay.health:Show() end
    np.SetFill(overlay, value / maximum)
    local text = ""
    if cfg.showHealthText then
      local current, total
      local U = UnrealUI
      if U and type(U.UnitVitalsHealth) == "function" then
        local ok, c, t = pcall(U.UnitVitalsHealth,
          overlay.isTarget and "target" or "nameplate", name,
          tonumber(levelText), value, maximum)
        if ok then current, total = c, t end
      end
      text = np.HealthText(current, total, value / maximum * 100)
    end
    if text ~= cache.text then
      cache.text = text
      overlay.text:SetText(text)
    end
  else
    if Read(overlay.health, "IsShown") then overlay.health:Hide() end
    if cache.text ~= "" then
      cache.text = ""
      overlay.text:SetText("")
    end
  end

  local want = 1
  if cfg.fadeOthers and hasTarget and not overlay.isTarget then
    want = tonumber(cfg.otherAlpha) or 1
  end
  -- A critter with its bar hidden draws no plate at all (desktop, user
  -- request 2026-11-26).
  if cfg.hideCritterHealth and not overlay.health:IsShown() and np.IsCritter(name) then
    want = 0
  end
  if want ~= cache.alpha then
    cache.alpha = want
    overlay:SetAlpha(want)
  end

  np.RefreshOutline(overlay, kind)
  np.RefreshZoom(overlay)
  if overlay.isTarget ~= cache.target then
    cache.target = overlay.isTarget
    np.SetLevel(overlay, overlay.isTarget)
  end
  local ok, err = pcall(np.RefreshParts, overlay, name)
  if not ok then
    np.diag.failures = np.diag.failures + 1
    np.diag.lastFailure = tostring(err)
  end
end

function np.Target()
  local hasTarget = Truth(UnitExists, "target")
  local targetName
  if hasTarget then
    local ok, n = pcall(UnitName, "target")
    if ok and type(n) == "string" then targetName = n end
  end
  return hasTarget, targetName
end

-- Name beside the shown interact button, which the icon in the world is for.
function np.InteractName()
  if not Call(Global("InteractFrame"), "IsVisible") then return nil end
  local text = Call(Global("InteractObjectName"), "GetText")
  if type(text) == "string" and text ~= "" then return text end
  return nil
end

function np.RefreshAll()
  np.diag.refreshPasses = np.diag.refreshPasses + 1
  np.Learn("target")
  np.Learn("mouseover")
  local U = UnrealUI
  if U and type(U.PlayerCacheLearn) == "function" then
    pcall(U.PlayerCacheLearn, "target")
    pcall(U.PlayerCacheLearn, "mouseover")
  end
  np.marked = np.InteractName()
  np.targetOverlay = nil
  local hasTarget, targetName = np.Target()
  local i
  for i = 1, table.getn(np.order) do
    local ok, err = pcall(np.Refresh, np.order[i], hasTarget, targetName)
    if not ok then
      np.diag.failures = np.diag.failures + 1
      np.diag.lastFailure = tostring(err)
    end
  end
end

-- An option changed: every plate's draw cache dropped, laid out, redrawn now.
function np.Invalidate()
  local i
  for i = 1, table.getn(np.order) do
    local overlay = np.order[i]
    overlay.cache = {}
    local ok, err = pcall(np.Layout, overlay)
    if not ok then
      np.diag.failures = np.diag.failures + 1
      np.diag.lastFailure = tostring(err)
    end
  end
  if np.running then np.RefreshAll() end
end

-- Walk backwards so SleepPlate can fill a hole with the already-visited tail.
-- An alpha-only fade can reverse without OnShow, so keep watching it.
function np.Watch()
  local hasTarget, targetName
  local i
  for i = table.getn(np.watched), 1, -1 do
    local overlay = np.watched[i]
    local visible = Read(overlay.plate, "IsVisible") and true or false
    local changed = overlay.woke or visible ~= overlay.cache.visible
    if visible and not overlay.cache.visible and not overlay.woke then
      changed = (tonumber(Read(overlay.plate, "GetAlpha")) or 1) > 0
    elseif not changed and visible then
      changed = Read(overlay.parts.name, "GetText") ~= overlay.cache.plateName
    elseif not changed then
      SleepPlate(overlay)
    end
    if changed then
      if hasTarget == nil then hasTarget, targetName = np.Target() end
      pcall(np.Refresh, overlay, hasTarget, targetName)
    end
  end
  pcall(np.TickCast)
end

-- What /uui np reports on desktop, kept in UnrealUIDiagDB.mobileNameplates:
-- discovery counts and the first visible plates as drawn.
-- The native fill tint np.BarKind reads, for the diagnostics.
function np.TintText(parts)
  local r, g, b = np.BarTint(parts)
  if not r then return "none" end
  return string.format("%.2f,%.2f,%.2f", r, g, b)
end

function np.Diagnose()
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  local diag = np.diag
  diag.time = GetTime()
  diag.watched = table.getn(np.watched)
  diag.enabled = np.Config().enabled and true or false
  diag.configBound = np.cfgBound
  diag.theme = np.FlatTexture() and "flat" or "modern-wow"
  local shown = {}
  local i
  for i = 1, table.getn(np.order) do
    local overlay = np.order[i]
    if overlay.cache.visible and table.getn(shown) < 10 then
      table.insert(shown, {
        name = overlay.cache.plateName,
        kind = overlay.cache.kind,
        target = overlay.isTarget and true or false,
        health = overlay.health:IsShown() and true or false,
        text = overlay.cache.text,
        alpha = overlay.cache.alpha,
        tint = np.TintText(overlay.parts),
      })
    end
  end
  diag.shown = shown
  UnrealUIDiagDB.mobileNameplates = diag
end

-- ---------------------------------------------------------------------------
-- Driver
-- ---------------------------------------------------------------------------
-- Waits for the saved options (or CONFIG_WAIT seconds), then runs only when
-- "Use UnrealUI nameplates" is on. A new plate's first frame takes only its
-- font from Lua (desktop OnEnable).
function np.Start()
  np.running = true
  if type(Global("NAMEPLATE_FONT")) == "string" then
    NAMEPLATE_FONT = np.invisibleFont
  end
end

-- mobile/nameplatepreview.lua replaces it.
function np.TickPreview() end

local driver = CreateFrame("Frame", nil, UIParent)
local lastTick, lastDiag, firstTick = 0, 0, nil
driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if not np.running then
    if np.stopped then return end
    firstTick = firstTick or now
    np.Config()
    if not np.cfgBound and now - firstTick < np.CONFIG_WAIT then return end
    if not np.Config().enabled then
      np.stopped = true
      pcall(np.Diagnose)
      return
    end
    np.Start()
  end
  if now - lastTick >= 0.1 then
    lastTick = now
    pcall(np.Scan)
    np.RefreshAll()
  else
    pcall(np.Watch)
  end
  if now - lastDiag >= 30 then
    lastDiag = now
    pcall(np.Diagnose)
  end
end)
