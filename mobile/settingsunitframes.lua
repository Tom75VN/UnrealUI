-- unrealUI :: mobile/settingsunitframes.lua
--
-- Mobile client: the Unit Frames and Party & Raid categories of the touch
-- settings window (mobile/settingswindow.lua), in its own rows rather than
-- the desktop pages (user request, 2026-12-03). Mobile shares the desktop
-- unit, party and raid frames (core/init.lua), so every row reads and writes
-- through the same calls their desktop pages use (modules/unitframes.lua,
-- auras.lua, healpredict.lua, hots.lua, raidframes.lua, core/theme.lua),
-- with the desktop pages' own strings. Keys carry "uf." so they never meet
-- another category's.
--
-- The Colors page's pickers are swatch rows: Default, a few presets and
-- Custom, which opens the addon's own colour dialog (core/widgets.lua
-- U.OpenColorPicker) and applies at once. Left out: the "near the minimap"
-- aura switch (that display is desktop modules/buffframe.lua, off on mobile).
--
-- Adds to UnrealUIMobile.settingsData (mobile/settingsdata.lua); no locals of
-- its own beyond that table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile or not UnrealUI then return end

local SD = UnrealUIMobile.settingsData
if not SD then return end

-- Helpers ----------------------------------------------------------------------------

function SD.UfFn(name)
  local fn = SD.U[name]
  if type(fn) == "function" then return fn end
  return nil
end

-- Calls U[name](a, b); nil when that module is not loaded.
function SD.UfCall(name, a, b)
  local fn = SD.UfFn(name)
  if not fn then return nil end
  local ok, value = pcall(fn, a, b)
  if ok then return value end
  return nil
end

function SD.UfSection(items, key)
  table.insert(items, { kind = "section", text = SD.UL(key) })
end

-- A row reading U[getter](arg) and writing U[setter](arg, value).
function SD.UfRow(kind, key, title, getter, setter, arg, row)
  row = row or {}
  row.kind = kind
  row.key = "uf." .. key
  row.title = SD.UL(title)
  if row.desc then row.desc = SD.UL(row.desc) end
  row.get = function()
    if arg ~= nil then return SD.UfCall(getter, arg) end
    return SD.UfCall(getter)
  end
  row.set = function(value)
    if arg ~= nil then
      SD.UfCall(setter, arg, value)
    else
      SD.UfCall(setter, value)
    end
  end
  return row
end

function SD.UfToggle(items, key, title, getter, setter, arg, desc)
  if not SD.UfFn(getter) or not SD.UfFn(setter) then return end
  local row = SD.UfRow("toggle", key, title, getter, setter, arg, { desc = desc })
  local get = row.get
  row.get = function() return get() and true or false end
  table.insert(items, row)
end

-- choices: { value, locale key or plain text } pairs.
function SD.UfChoice(items, key, title, getter, setter, arg, choices)
  if not SD.UfFn(getter) or not SD.UfFn(setter) then return end
  local options = {}
  local n
  for n = 1, table.getn(choices) do
    table.insert(options, { value = choices[n][1], text = SD.UL(choices[n][2]) })
  end
  table.insert(items, SD.UfRow("choice", key, title, getter, setter, arg,
    { style = "segments", options = options }))
end

function SD.UfStepper(items, key, title, getter, setter, arg, min, max, step, suffix)
  if not SD.UfFn(getter) or not SD.UfFn(setter) then return end
  local row = SD.UfRow("stepper", key, title, getter, setter, arg,
    { min = min, max = max, step = step, suffix = suffix })
  local get = row.get
  row.get = function() return tonumber(get()) or min end
  table.insert(items, row)
end

function SD.UfPlayerClass()
  local ok, _, token = pcall(UnitClass, "player")
  if ok then return token end
  return nil
end

SD.UF_HEALTH_TEXT = {
  { "hidden", "UF_HEALTH_TEXT_HIDDEN" }, { "percent", "UF_HEALTH_TEXT_PERCENT" },
  { "number", "UF_HEALTH_TEXT_VALUE" },
}
SD.UF_POWER_TEXT = {
  { "default", "UF_POWER_TEXT_DEFAULT" }, { "hidden", "UF_HEALTH_TEXT_HIDDEN" },
  { "percent", "UF_HEALTH_TEXT_PERCENT" }, { "number", "UF_POWER_TEXT_VALUE" },
}
-- The desktop list runs 6 to 16; the touch row keeps the readable sizes.
SD.UF_TEXT_SIZE = {
  { 0, "UF_POWER_TEXT_DEFAULT" }, { 8, "8" }, { 10, "10" }, { 12, "12" },
  { 14, "14" }, { 16, "16" },
}
SD.UF_PORTRAITS = {
  { "player", "UF_PORTRAIT_PLAYER", "UF_PORTRAIT_3D_PLAYER" },
  { "target", "UF_PORTRAIT_TARGET", "UF_PORTRAIT_3D_TARGET" },
  { "targettarget", "UF_PORTRAIT_TARGET_TARGET", "UF_PORTRAIT_3D_TARGET_TARGET" },
  { "party", "UF_PORTRAIT_PARTY", "UF_PORTRAIT_3D_PARTY" },
  { "pet", nil, "UF_PORTRAIT_3D_PET" },
}
-- Classic WoW's Modern WoW overrides that reach mobile (mobile/theme.lua).
SD.UF_CLASSIC_MODULES = {
  { "unitframes", "CLASSIC_MODULE_UNIT_FRAMES" },
  { "partyframes", "CLASSIC_MODULE_PARTY_FRAMES" },
}

-- Unit Frames ------------------------------------------------------------------------

function SD.UnitFrameItems()
  local U = SD.U
  local items = {}

  -- Edit Mode (core/mover.lua): the frames are dragged on screen, so the
  -- window closes first, as the desktop Edit Mode button does.
  if SD.UfFn("UnlockUI") then
    table.insert(items, {
      kind = "action", title = SD.UL("GAMEMENU_EDIT_MODE"), desc = SD.L("SET_EDIT_MODE_HINT"),
      button = SD.L("SET_OPEN"),
      run = function()
        if type(U.CloseSettings) == "function" then pcall(U.CloseSettings) end
        U.UnlockUI()
      end,
    })
  end

  if SD.UfCall("UnitFrameStyleSelectable") then
    local styles = SD.UfCall("GetUnitFrameStyles") or {}
    local choices = {}
    local n
    for n = 1, table.getn(styles) do
      if styles[n].available then
        table.insert(choices, { styles[n].id, styles[n].label or styles[n].id })
      end
    end
    SD.UfSection(items, "UF_STYLE_HEADER")
    SD.UfChoice(items, "style", "UF_STYLE_HEADER", "GetUnitFrameStyle",
                "SetUnitFrameStyle", nil, choices)
    if items[table.getn(items)].kind == "choice" then
      items[table.getn(items)].reload = true
    end
  end

  if U.GetActiveThemeStyle and U.GetActiveThemeStyle() == "classic-wow" then
    SD.UfSection(items, "CLASSIC_MODULES_PAGE")
    local n
    for n = 1, table.getn(SD.UF_CLASSIC_MODULES) do
      local entry = SD.UF_CLASSIC_MODULES[n]
      SD.UfToggle(items, "classic." .. entry[1], entry[2], "GetClassicModernModule",
                  "SetClassicModernModule", entry[1])
      items[table.getn(items)].reload = true
    end
  end

  SD.UfSection(items, "UF_HEALTH_TEXT_HEADER")
  SD.UfChoice(items, "healthLeft", "UF_HEALTH_TEXT_LEFT", "GetUnitFrameHealthTextSetting",
              "SetUnitFrameHealthTextSetting", "left", SD.UF_HEALTH_TEXT)
  SD.UfChoice(items, "healthRight", "UF_HEALTH_TEXT_RIGHT", "GetUnitFrameHealthTextSetting",
              "SetUnitFrameHealthTextSetting", "right", SD.UF_HEALTH_TEXT)

  SD.UfSection(items, "UF_POWER_TEXT_HEADER")
  SD.UfChoice(items, "powerLeft", "UF_HEALTH_TEXT_LEFT", "GetUnitFramePowerTextSetting",
              "SetUnitFramePowerTextSetting", "left", SD.UF_POWER_TEXT)
  SD.UfChoice(items, "powerRight", "UF_HEALTH_TEXT_RIGHT", "GetUnitFramePowerTextSetting",
              "SetUnitFramePowerTextSetting", "right", SD.UF_POWER_TEXT)

  SD.UfSection(items, "UF_TEXT_SIZE_HEADER")
  SD.UfChoice(items, "sizeHealth", "UF_TEXT_SIZE_HEALTH", "GetUnitFrameTextSize",
              "SetUnitFrameTextSize", "health", SD.UF_TEXT_SIZE)
  SD.UfChoice(items, "sizePower", "UF_TEXT_SIZE_POWER", "GetUnitFrameTextSize",
              "SetUnitFrameTextSize", "power", SD.UF_TEXT_SIZE)
  -- No "only on mouseover" row: there is no mouseover on mobile.
  SD.UfToggle(items, "abbrev", "UF_ABBREV_NUMBERS", "GetUnitFrameAbbreviateNumbers",
              "SetUnitFrameAbbreviateNumbers")

  SD.UfSection(items, "UF_TARGET_TARGET_HEADER")
  SD.UfToggle(items, "targetTarget", "UF_TARGET_TARGET_ENABLED", "GetTargetTargetEnabled",
              "SetTargetTargetEnabled")

  SD.UfSection(items, "UF_PORTRAIT_HEADER")
  local square = SD.UfCall("UnitFramePortraitTogglesShown")
  local n
  for n = 1, table.getn(SD.UF_PORTRAITS) do
    local entry = SD.UF_PORTRAITS[n]
    if square and entry[2] then
      SD.UfToggle(items, "portrait." .. entry[1], entry[2], "GetPortraitEnabled",
                  "SetPortraitEnabled", entry[1])
    end
  end
  for n = 1, table.getn(SD.UF_PORTRAITS) do
    local entry = SD.UF_PORTRAITS[n]
    SD.UfToggle(items, "portrait3d." .. entry[1], entry[3], "GetPortrait3D",
                "SetPortrait3D", entry[1],
                n == table.getn(SD.UF_PORTRAITS) and "UF_PORTRAIT_3D_HINT" or nil)
  end

  SD.UfSection(items, "UF_EXACT_VITALS_HEADER")
  SD.UfToggle(items, "exactVitals", "UF_EXACT_VITALS", "GetExactVitals", "SetExactVitals",
              nil, "UF_EXACT_VITALS_HINT")

  SD.UfSection(items, "UF_POWER_TICK_HEADER")
  SD.UfToggle(items, "manaTick", "UF_MANA_TICK", "GetUnitFramePowerTick",
              "SetUnitFramePowerTick", "manaTick")
  SD.UfToggle(items, "energyTick", "UF_ENERGY_TICK", "GetUnitFramePowerTick",
              "SetUnitFramePowerTick", "energyTick")
  SD.UfToggle(items, "tickAtFull", "UF_TICK_AT_FULL", "GetUnitFramePowerTick",
              "SetUnitFramePowerTick", "tickAtFull")

  -- Desktop splits this between the Rogue class page and the shared page
  -- (Druids); mobile has no class page, so both get it here.
  local class = SD.UfPlayerClass()
  if class == "DRUID" or class == "ROGUE" then
    SD.UfSection(items, "UF_COMBO_POINTS_HEADER")
    SD.UfChoice(items, "combo", "UF_COMBO_POINTS_HEADER", "GetComboPointAnchor",
                "SetComboPointAnchor", nil, {
                  { "player", "UF_COMBO_POINTS_PLAYER_FRAME" },
                  { "target", "UF_COMBO_POINTS_TARGET_FRAME" },
                })
  end

  SD.UfSection(items, "HEALPREDICT_HEADER")
  SD.UfToggle(items, "heal", "HEALPREDICT_ENABLED", "GetHealPredictSetting",
              "SetHealPredictSetting", "enabled", "HEALPREDICT_HINT")

  SD.AuraItems(items)

  SD.UfSection(items, "UF_COLORS_HEADER")
  SD.UfToggle(items, "customColors", "UF_CUSTOM_BAR_COLORS", "GetUnitFrameColorToggle",
              "SetUnitFrameColorToggle", "customColors")
  SD.UfToggle(items, "classColors", "UF_CLASS_COLORS", "GetUnitFrameColorToggle",
              "SetUnitFrameColorToggle", "classHealthColors")
  SD.ColorItems(items)
  if SD.UfCall("ModernWowTargetRingAvailable") then
    SD.UfToggle(items, "ring", "UF_TARGET_RING_LEVEL", "ModernWowTargetRingColor",
                "ModernWowSetTargetRingColor", nil, "UF_TARGET_RING_LEVEL_HINT")
  end
  return items
end

-- Bar colours (modules/unitframes.lua U.UnitFrameColorKeys): one swatch row
-- each. Presets are staged like any choice; Custom acts at once.
SD.UF_SWATCHES = {
  { 0.85, 0.20, 0.20 }, { 0.25, 0.80, 0.30 }, { 0.25, 0.50, 1.00 }, { 1.00, 0.82, 0.10 },
}

function SD.UfSameColor(color, c)
  if type(color) ~= "table" or not color.r then return false end
  return math.abs(color.r - c[1]) < 0.01 and math.abs(color.g - c[2]) < 0.01 and
         math.abs(color.b - c[3]) < 0.01
end

function SD.ColorItems(items)
  local U = SD.U
  local keysFn = SD.UfFn("UnitFrameColorKeys")
  if not keysFn or not SD.UfFn("GetUnitFrameColor") or not SD.UfFn("SetUnitFrameColor") or
     not SD.UfFn("OpenColorPicker") then
    return
  end
  local keys = keysFn() or {}
  local n
  for n = 1, table.getn(keys) do
    local prefix, label = keys[n].key, keys[n].labelKey
    local default = U.GetUnitFrameColor(prefix, true)
    local current = U.GetUnitFrameColor(prefix) or default
    if default and current then
      local base = { default.r, default.g, default.b }
      local options = {
        { value = "default", text = SD.UL("UF_POWER_TEXT_DEFAULT"), swatch = base },
      }
      local i
      for i = 1, table.getn(SD.UF_SWATCHES) do
        table.insert(options, { value = i, text = "", swatch = SD.UF_SWATCHES[i] })
      end
      table.insert(options, {
        value = "custom", text = SD.L("SET_CUSTOM"),
        swatch = { current.r, current.g, current.b },
        run = function()
          U.OpenColorPicker({
            value = U.GetUnitFrameColor(prefix) or default,
            text = SD.UL(label),
            onChange = function(color)
              U.SetUnitFrameColor(prefix, color)
              local window = SD.M.settingsWindow
              if window then window.dirty = true end
            end,
          })
        end,
      })
      table.insert(items, {
        kind = "choice", style = "segments", key = "uf.color." .. prefix,
        title = SD.UL(label), options = options,
        desc = n == 1 and SD.L("SET_UF_COLOR_HINT") or nil,
        get = function()
          local c = U.GetUnitFrameColor(prefix)
          if SD.UfSameColor(c, base) then return "default" end
          local s
          for s = 1, table.getn(SD.UF_SWATCHES) do
            if SD.UfSameColor(c, SD.UF_SWATCHES[s]) then return s end
          end
          return "custom"
        end,
        set = function(value)
          local c = value == "default" and base or SD.UF_SWATCHES[value]
          if c then U.SetUnitFrameColor(prefix, { r = c[1], g = c[2], b = c[3] }) end
        end,
      })
    end
  end
end

-- The Auras page (modules/auras.lua), appended to Unit Frames.
function SD.AuraItems(items)
  local rows = SD.UfFn("AuraSettingsRows")
  if not rows then return end
  local toggles, filters = rows()
  SD.UfSection(items, "AURAS_HEADER")
  local n
  for n = 1, table.getn(toggles or {}) do
    local spec = toggles[n]
    -- spec.get/set: the desktop-only display by the minimap.
    if not spec.get and (not spec.available or spec.available()) then
      SD.UfToggle(items, "aura." .. spec.key, spec.textKey, "GetAuraSetting",
                  "SetAuraSetting", spec.key)
    end
  end
  SD.UfSection(items, "AURAS_DISPEL_HEADER")
  for n = 1, table.getn(filters or {}) do
    local spec = filters[n]
    SD.UfToggle(items, "aura." .. spec.key, spec.textKey, "GetAuraSetting",
                "SetAuraSetting", spec.key)
  end
end

-- Party & Raid -----------------------------------------------------------------------

function SD.PartyRaidItems()
  local items = {}

  SD.UfSection(items, "UF_PARTY_HEADER")
  SD.UfToggle(items, "partyPlayer", "UF_PARTY_PLAYER", "GetUnitFramePartySetting",
              "SetUnitFramePartySetting", "partyPlayer")
  SD.UfToggle(items, "partyPets", "UF_PARTY_PETS", "GetUnitFramePartySetting",
              "SetUnitFramePartySetting", "partyPets")
  SD.UfToggle(items, "partyHorizontal", "UF_PARTY_HORIZONTAL", "GetUnitFramePartySetting",
              "SetUnitFramePartySetting", "partyHorizontal")
  if SD.UfCall("PartyRaidStyleAvailable") then
    SD.UfToggle(items, "partyRaidStyle", "UF_PARTY_RAID_STYLE", "GetUnitFramePartySetting",
                "SetUnitFramePartySetting", "partyRaidStyle")
    if SD.UfCall("PartyRaidStyleNeedsReload") then items[table.getn(items)].reload = true end
  end
  local limits = SD.UfFn("AuraPartyIconSizeLimits")
  if limits then
    local min, max, step = limits()
    SD.UfStepper(items, "partyIconSize", "UF_PARTY_ICON_SIZE", "GetAuraSetting",
                 "SetAuraSetting", "partyIconSize", min, max, step, "%")
  end

  if SD.UfFn("GetHotSetting") then
    SD.UfSection(items, "HOTS_HEADER")
    SD.UfToggle(items, "hots", "HOTS_ENABLED", "GetHotSetting", "SetHotSetting", "enabled")
    local corners = SD.UfCall("HotCorners") or {}
    local choices = {}
    local n
    for n = 1, table.getn(corners) do
      table.insert(choices, { corners[n].value, corners[n].textKey })
    end
    SD.UfChoice(items, "hotCorner", "HOTS_CORNER", "GetHotSetting", "SetHotSetting",
                "corner", choices)
    local hotLimits = SD.UfFn("HotLimits")
    if hotLimits then
      local min, max, step = hotLimits("spacing")
      SD.UfStepper(items, "hotSpacing", "HOTS_SPACING", "GetHotSetting", "SetHotSetting",
                   "spacing", min, max, step)
    end
  end

  SD.RaidItems(items)
  return items
end

-- The Raid Frames page (modules/raidframesettings.lua): checks are switches,
-- a note the description of the row above it, dropdowns segments, sliders
-- steppers.
function SD.RaidItems(items)
  local rows = SD.UfFn("RaidFrameSettingsRows")
  if not rows then return end
  local page, itemText = rows()
  local listFor = {
    auraOrganization = SD.UfFn("RaidFrameOrganizations"),
    dispelIndicator = SD.UfFn("RaidFrameDispelIndicators"),
  }
  SD.UfSection(items, "SETTINGS_PAGE_RAID")
  local last
  local n
  for n = 1, table.getn(page or {}) do
    local spec = page[n]
    local count = table.getn(items)
    if spec.type == "header" then
      SD.UfSection(items, spec.text)
    elseif spec.type == "check" then
      SD.UfToggle(items, "raid." .. spec.key, spec.text, "GetRaidFrameSetting",
                  "SetRaidFrameSetting", spec.key)
    elseif spec.type == "note" and last then
      last.desc = SD.UL(spec.text)
    elseif spec.type == "dropdown" and listFor[spec.key] then
      local list = listFor[spec.key]() or {}
      local choices = {}
      local i
      for i = 1, table.getn(list) do
        table.insert(choices, { list[i], itemText[list[i]] or tostring(list[i]) })
      end
      SD.UfChoice(items, "raid." .. spec.key, spec.text, "GetRaidFrameSetting",
                  "SetRaidFrameSetting", spec.key, choices)
    elseif spec.type == "slider" then
      local limit = SD.UfCall("RaidFrameLimits", spec.key)
      if limit then
        SD.UfStepper(items, "raid." .. spec.key, spec.text, "GetRaidFrameSetting",
                     "SetRaidFrameSetting", spec.key, limit.min, limit.max, limit.step)
      end
    end
    if spec.type ~= "note" then
      last = table.getn(items) > count and items[table.getn(items)] or nil
    end
  end
end

-- Unit Frames preview ----------------------------------------------------------------

-- The live player and target preview in the window's footer, left of Cancel
-- (modules/unitframes.lua U.DrawUnitFramePreview), as the Nameplates page
-- has. The staged rows it shows before Apply are the cheap ones that only
-- repaint: each is written through its own setter for the one paint and
-- written back straight after, in the same frame, so the live frames never
-- draw the staged value. Reload rows and anything that rebuilds are left out.
SD.UF_PREVIEW_KEYS = {
  ["uf.healthLeft"] = true, ["uf.healthRight"] = true,
  ["uf.powerLeft"] = true, ["uf.powerRight"] = true,
  ["uf.sizeHealth"] = true, ["uf.sizePower"] = true, ["uf.abbrev"] = true,
  ["uf.customColors"] = true, ["uf.classColors"] = true,
  ["uf.portrait.player"] = true, ["uf.portrait.target"] = true,
}

-- The aura rows (on/off switches, position, type filters) only repaint too.
function SD.UfPreviewKey(key)
  return SD.UF_PREVIEW_KEYS[key] or string.find(key, "^uf%.aura%.") ~= nil
end

-- A colour row's get answers a swatch, not the colour: keep the colour.
function SD.UfPreviewSave(item)
  local _, _, prefix = string.find(item.key, "^uf%.color%.(.+)$")
  if prefix then
    local color = SD.UfCall("GetUnitFrameColor", prefix)
    if not color then return nil end
    return function() SD.UfCall("SetUnitFrameColor", prefix, color) end
  end
  if not SD.UfPreviewKey(item.key) then return nil end
  local ok, old = pcall(item.get)
  if not ok or old == nil then return nil end
  return function() pcall(item.set, old) end
end

-- What the preview shows: its size and each previewed row's staged and
-- saved value. The window redraws every few seconds and on every tap; an
-- unchanged preview is left as it is rather than restaged and repainted.
function SD.UfPreviewSignature(host, width, height, pending, items)
  -- The host's layer too: the frames are lifted onto it when drawn.
  local strataOk, strata = pcall(host.GetFrameStrata, host)
  local levelOk, level = pcall(host.GetFrameLevel, host)
  local parts = { tostring(width), tostring(height), tostring(strataOk and strata),
                  tostring(levelOk and level) }
  local n
  for n = 1, table.getn(items or {}) do
    local item = items[n]
    if item.key then
      local staged = pending[item.key]
      local _, _, prefix = string.find(item.key, "^uf%.color%.(.+)$")
      local saved
      if prefix then
        local c = SD.UfCall("GetUnitFrameColor", prefix)
        saved = c and (c.r .. "," .. c.g .. "," .. c.b) or ""
      elseif SD.UfPreviewKey(item.key) and item.get then
        local ok, value = pcall(item.get)
        saved = ok and tostring(value) or ""
      end
      if saved then
        table.insert(parts, item.key .. "=" .. tostring(staged and staged.value) .. "/" .. saved)
      end
    end
  end
  return table.concat(parts, ";")
end

-- Returns true when the preview is drawn.
function SD.UfDrawPreview(host, width, height, pending, items)
  local draw = SD.UfFn("DrawUnitFramePreview")
  if not draw then return false end
  local signature = SD.UfPreviewSignature(host, width, height, pending, items)
  -- Left as drawn only while it really is on screen.
  if host.uuiUfSignature == signature and SD.UfCall("UnitFramePreviewShown", host) then
    return true
  end
  host.uuiUfSignature = nil
  local restore = {}
  local n
  for n = 1, table.getn(items or {}) do
    local item = items[n]
    local staged = item.key and pending[item.key]
    if staged and not item.reload and item.set then
      local undo = SD.UfPreviewSave(item)
      if undo and pcall(item.set, staged.value) then table.insert(restore, undo) end
    end
  end
  local ok, drawn = pcall(draw, host, width, height)
  for n = table.getn(restore), 1, -1 do restore[n]() end
  if ok and drawn then
    host.uuiUfSignature = signature
    return true
  end
  return false
end

function SD.UfHidePreview(host)
  host.uuiUfSignature = nil
  SD.UfCall("HideUnitFramePreview", host)
end
