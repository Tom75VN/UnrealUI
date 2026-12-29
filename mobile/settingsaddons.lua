-- unrealUI :: mobile/settingsaddons.lua
--
-- Mobile client: UnrealQuest's and unrealMap's options as categories of the
-- touch settings window (mobile/settingswindow.lua), in its own rows rather
-- than their desktop-built pages (user request, 2026-12-04).
--
-- Neither addon is changed. Every row reads and writes what that addon's own
-- page does (unrealQuest Core/Settings.lua, unrealMap Settings.lua), with
-- that addon's own strings (UnrealQuest.L, unrealMapLocale.L), which follow
-- unrealUI's language; only headings and category lines are strings of this
-- addon (mobile/settingslocale.lua). Left out: unrealQuest's keyboard control
-- of the dialogue (no keyboard here). Added: its two Android switches that
-- otherwise need /uq (compact tracker, fullscreen journal).
--
-- A newer option in either addon needs its row added here. An addon whose
-- calls are missing keeps its desktop pages (SD.EXTERNAL, settingsdata.lua).
--
-- Adds to UnrealUIMobile.settingsData (mobile/settingsdata.lua); no locals of
-- its own beyond that table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile or not UnrealUI then return end

local SD = UnrealUIMobile.settingsData
if not SD then return end

-- UnrealQuest ------------------------------------------------------------------------

SD.UQ = {
  MOB_ROWS = 8,
  ZONE_SUGGESTIONS = 6,
  mobs = { name = "", zone = "", page = 1 },
}

function SD.UqModule(name)
  local uq = getglobal("UnrealQuest")
  if type(uq) ~= "table" or type(uq.GetModule) ~= "function" then return nil end
  local ok, module = pcall(uq.GetModule, uq, name)
  if ok then return module end
  return nil
end

function SD.UqReady()
  local uq = getglobal("UnrealQuest")
  if type(uq) ~= "table" or type(uq.L) ~= "function" then return false end
  local config = SD.UqModule("Config")
  return config ~= nil and type(config.Get) == "function" and type(config.Set) == "function"
end

function SD.QL(key, a, b, c, d)
  local ok, text = pcall(UnrealQuest.L, key, a, b, c, d)
  if ok and type(text) == "string" then return text end
  return key
end

function SD.UqGet(key)
  local config = SD.UqModule("Config")
  if not config then return nil end
  return config:Get(key)
end

function SD.UqSet(key, value)
  local config = SD.UqModule("Config")
  if config then config:Set(key, value) end
end

-- Module:method(value), when that addon has it.
function SD.UqLive(name, method, value)
  local module = SD.UqModule(name)
  if module and type(module[method]) == "function" then
    pcall(module[method], module, value)
  end
end

function SD.UqSection(items, text)
  table.insert(items, { kind = "section", text = text })
end

-- An on/off option; `label` and `note` are UnrealQuest locale keys.
function SD.UqToggle(items, key, label, note)
  local row = {
    kind = "toggle", key = "uq." .. key,
    title = SD.QL(label), desc = note and SD.QL(note) or nil,
    get = function() return SD.UqGet(key) and true or false end,
    set = function(value) SD.UqSet(key, value and true or false) end,
  }
  table.insert(items, row)
  return row
end

-- A number; `module`:`method` applies it live, as the addon's slider does.
function SD.UqStepper(items, key, label, min, max, step, module, method)
  table.insert(items, {
    kind = "stepper", key = "uq." .. key, title = SD.QL(label),
    min = min, max = max, step = step,
    get = function() return SD.UqGet(key) end,
    set = function(value)
      SD.UqSet(key, value)
      if module then SD.UqLive(module, method, value) end
    end,
  })
end

-- One of the Android-only switches, through its module's own setter.
function SD.UqMobileToggle(items, key, module, title, desc)
  local target = SD.UqModule(module)
  if not target or type(target.SetEnabled) ~= "function" then return end
  table.insert(items, {
    kind = "toggle", key = "uq." .. key, title = SD.L(title), desc = SD.L(desc),
    get = function() return SD.UqGet(key) ~= false end,
    set = function(value) SD.UqLive(module, "SetEnabled", value and true or false) end,
  })
end

function SD.UqImportItems(items)
  local importer = SD.UqModule("CompletedQuestImport")
  if not importer or type(importer.Press) ~= "function" then return end
  SD.UqSection(items, SD.QL("SETTINGS_HEADING_COMPLETED_QUESTS"))
  local ok, status = pcall(importer.DescribeShort, importer)
  local enabledOk, enabled = pcall(importer.IsButtonEnabled, importer)
  local desc = SD.QL("SETTINGS_COMPLETED_DESCRIPTION")
  if ok and type(status) == "string" then desc = desc .. "\n" .. status end
  table.insert(items, {
    kind = "action", title = SD.QL("COMPLETED_BUTTON_IMPORT"), desc = desc,
    button = SD.L("SET_UQ_IMPORT"), enabled = enabledOk and enabled and true or false,
    run = function() importer:Press() end,
  })
  SD.UqToggle(items, "completedQuestAutoImport", "SETTINGS_COMPLETED_AUTO_IMPORT")
end

function SD.UqItems()
  local items = {}

  SD.UqSection(items, SD.L("SET_UQ_TRACKER"))
  SD.UqMobileToggle(items, "trackerMobileCompact", "MobileTracker",
    "SET_UQ_COMPACT", "SET_UQ_COMPACT_HINT")
  SD.UqToggle(items, "trackerCurrentZoneOnly", "SETTINGS_TRACKER_CURRENT_ZONE")
  if SD.UqGet("trackerNearestFirst") ~= nil then
    SD.UqToggle(items, "trackerNearestFirst", "SETTINGS_TRACKER_NEAREST_FIRST")
  end
  SD.UqToggle(items, "trackerHideUnstartedQuests", "SETTINGS_TRACKER_HIDE_UNSTARTED")
  SD.UqToggle(items, "trackerProgressBar", "SETTINGS_TRACKER_PROGRESS_BAR")
  -- The mobile tracker has its own opacity; an older UnrealQuest had one for both.
  if SD.UqGet("trackerMobileOpacity") ~= nil then
    SD.UqStepper(items, "trackerMobileOpacity", "SETTINGS_TRACKER_OPACITY", 0, 100, 5,
      "MobileTracker", "ApplyBackgroundOpacity")
  else
    SD.UqStepper(items, "trackerBackgroundOpacity", "SETTINGS_TRACKER_OPACITY", 0, 100, 5,
      "TrackerFrame", "ApplyBackgroundOpacity")
  end

  SD.UqSection(items, SD.L("SET_UQ_RARE"))
  SD.UqToggle(items, "rareAlertRares", "SETTINGS_RARE_ALERT_RARES")
  SD.UqToggle(items, "rareAlertElites", "SETTINGS_RARE_ALERT_ELITES")
  SD.UqToggle(items, "rareAlertBosses", "SETTINGS_RARE_ALERT_BOSSES")
  SD.UqStepper(items, "rareAlertRange", "SETTINGS_RARE_ALERT_RANGE", 20, 500, 10)

  SD.UqSection(items, SD.QL("SETTINGS_HEADING_WORLD_MAP"))
  local areas = SD.UqToggle(items, "mapObjectiveAreas", "SETTINGS_MAP_STYLE_AREAS")
  areas.desc = SD.L("SET_UQ_AREAS_HINT")
  local dots = SD.UqToggle(items, "mapObjectiveDots", "SETTINGS_MAP_STYLE_DOTS")
  dots.desc = SD.L("SET_UQ_DOTS_HINT")
  SD.UqToggle(items, "mapShowAllAreas", "SETTINGS_MAP_SHOW_ALL_AREAS").needs = areas
  SD.UqToggle(items, "mapClusterTooltips", "SETTINGS_MAP_CLUSTER", "SETTINGS_MAP_CLUSTER_NOTE")
  SD.UqToggle(items, "mapHideMarkersOnMove", "SETTINGS_MAP_HIDE_ON_MOVE")
  SD.UqToggle(items, "showLowLevelQuests", "SETTINGS_LOW_LEVEL_QUESTS")
  SD.UqToggle(items, "hideUnlearnedProfessionQuests", "SETTINGS_HIDE_PROFESSION_QUESTS")
  SD.UqStepper(items, "mapObjectiveDotScale", "SETTINGS_MAP_DOT_SIZE", 50, 150, 5,
    "WorldMapPins", "ApplyObjectiveDotSize")

  SD.UqSection(items, SD.UL("SETTINGS_PAGE_MINIMAP"))
  SD.UqToggle(items, "minimapPinsClampEdge", "SETTINGS_MINIMAP_CLAMP", "SETTINGS_MINIMAP_CLAMP_NOTE")
  SD.UqToggle(items, "minimapPinsBelowArrow", "SETTINGS_MINIMAP_ARROW_TOP")
  SD.UqToggle(items, "minimapFollowArrow", "SETTINGS_MINIMAP_FOLLOW_ARROW")
  SD.UqStepper(items, "minimapObjectiveDotScale", "SETTINGS_MINIMAP_DOT_SIZE", 50, 150, 5,
    "MinimapPins", "ApplyObjectiveDotSize")

  SD.UqSection(items, SD.L("SET_UQ_MARKERS"))
  SD.UqToggle(items, "navigatorEnabled", "SETTINGS_NAVIGATOR")
  SD.UqToggle(items, "mobNavigatorEnabled", "SETTINGS_MOB_NAVIGATOR")
  SD.UqToggle(items, "nameplateQuestIcon", "SETTINGS_NAMEPLATE_QUEST_ICON")
  SD.UqToggle(items, "targetQuestIcon", "SETTINGS_TARGET_QUEST_ICON")

  SD.UqSection(items, SD.L("SET_UQ_QUESTS"))
  SD.UqToggle(items, "translateQuestTitles", "SETTINGS_TRANSLATE_QUEST_TITLES")
  SD.UqToggle(items, "tooltipRespawnTimers", "SETTINGS_TOOLTIP_RESPAWN")
  SD.UqToggle(items, "questLogRewards", "SETTINGS_QUESTLOG_REWARDS")
  SD.UqToggle(items, "questRewardItemColors", "SETTINGS_REWARD_QUALITY_COLORS")
  SD.UqToggle(items, "questRewardGearAdvisor", "SETTINGS_REWARD_GEAR_ADVISOR")
  SD.UqToggle(items, "announceObjectivesParty", "SETTINGS_ANNOUNCE_PARTY")
  SD.UqToggle(items, "announceCompletedQuestsOnly", "SETTINGS_ANNOUNCE_COMPLETE_ONLY")

  SD.UqImportItems(items)
  return items
end

SD.UQ.THEMES = {
  { "minimal", "SETTINGS_DIALOGUE_THEME_MINIMAL" },
  { "parchment", "SETTINGS_DIALOGUE_THEME_PARCHMENT" },
  { "alliance", "SETTINGS_DIALOGUE_THEME_ALLIANCE" },
  { "horde", "SETTINGS_DIALOGUE_THEME_HORDE" },
  { "alliance-light", "SETTINGS_DIALOGUE_THEME_ALLIANCE_LIGHT" },
  { "horde-light", "SETTINGS_DIALOGUE_THEME_HORDE_LIGHT" },
}

function SD.UqDialogueItems()
  local items = {}
  SD.UqSection(items, SD.QL("SETTINGS_TAB_DIALOGUE"))
  SD.UqToggle(items, "immersiveDialogue", "SETTINGS_IMMERSIVE_DIALOGUE")
  SD.UqToggle(items, "immersiveDialogueAllNpcs", "SETTINGS_IMMERSIVE_DIALOGUE_ALL_NPCS")
  SD.UqToggle(items, "dialogueHideInterface", "SETTINGS_DIALOGUE_HIDE_INTERFACE")
  SD.UqToggle(items, "dialogueAutoQuest", "SETTINGS_DIALOGUE_AUTO_QUEST",
    "SETTINGS_DIALOGUE_AUTO_QUEST_NOTE")
  local options = {}
  local n
  for n = 1, table.getn(SD.UQ.THEMES) do
    table.insert(options, { value = SD.UQ.THEMES[n][1], text = SD.QL(SD.UQ.THEMES[n][2]) })
  end
  table.insert(items, {
    kind = "choice", style = "segments", columns = 3, key = "uq.dialogueTheme",
    title = SD.QL("SETTINGS_DIALOGUE_THEME"), options = options,
    get = function() return SD.UqGet("dialogueTheme") end,
    set = function(value) SD.UqSet("dialogueTheme", value) end,
  })
  return items
end

-- Mob tracking: search and tracking act at once, nothing is staged ------------------

-- "Name (level 10)", as the addon's own list.
function SD.UqMobName(record)
  if type(record.level) == "string" and record.level ~= "" then
    return record.name .. " " .. SD.QL("NPC_DETAIL_LEVEL", record.level)
  end
  return record.name
end

-- The zone filtered by, else the player's, else the one with the most spawns
-- (unrealQuest Core/Settings.lua MobZoneName).
function SD.UqMobZone(database, unitId, filter, playerArea)
  local zones = database:GetUnitZones(unitId)
  local total = table.getn(zones)
  if total == 0 then return nil end
  local n
  if filter then
    for n = 1, total do
      if filter[zones[n].areaId] then return zones[n].name end
    end
  end
  for n = 1, total do
    if zones[n].areaId == playerArea then return zones[n].name end
  end
  return zones[1].name
end

-- The matches of the typed name and zone; searched again only when they change.
function SD.UqMatches(database)
  local state = SD.UQ.mobs
  local key = state.name .. "\n" .. state.zone
  if state.key ~= key or not state.matches then
    state.matches = database:SearchMobsByName(state.name, state.zone) or {}
    state.key = key
  end
  return state.matches
end

function SD.UqMobInput(items, field, label)
  local state = SD.UQ.mobs
  table.insert(items, {
    kind = "input", key = "uqm." .. field, title = SD.QL(label), hint = SD.L("SET_UQ_TYPE_HINT"),
    get = function() return state[field] end,
    set = function(text)
      state[field] = text
      state.page = 1
    end,
  })
end

function SD.UqZoneSuggestions(items, database)
  local state = SD.UQ.mobs
  if state.zone == "" then return end
  local entries = database:SuggestMobZones(state.zone, SD.UQ.ZONE_SUGGESTIONS) or {}
  local count = table.getn(entries)
  if count == 0 then return end
  -- A name already typed in full needs no completing.
  if count == 1 and string.lower(entries[1]) == string.lower(state.zone) then return end
  local options = {}
  local n
  for n = 1, count do
    local zone = entries[n]
    table.insert(options, {
      value = zone, text = zone,
      run = function()
        state.zone = zone
        state.page = 1
      end,
    })
  end
  table.insert(items, {
    kind = "choice", style = "segments", columns = 3,
    title = SD.L("SET_UQ_ZONES"), options = options,
    get = function() return state.zone end,
  })
end

function SD.UqMobItems()
  local items = {}
  local database, pins = SD.UqModule("Database"), SD.UqModule("NpcPins")
  if not database or not pins then return items end
  local state = SD.UQ.mobs
  local context = SD.UqModule("MapContext")
  local playerArea = context and context:GetCurrentZoneView() or false

  local trackedId = pins:GetTrackedMobId()
  local tracked = trackedId and database:GetMobSearchRecord(trackedId)
  if tracked then
    local zone = SD.UqMobZone(database, trackedId, nil, playerArea)
    table.insert(items, {
      kind = "action",
      title = zone and SD.QL("SETTINGS_MOB_TRACKED_ROW_ZONE", SD.UqMobName(tracked), zone)
        or SD.QL("SETTINGS_MOB_TRACKED_ROW", SD.UqMobName(tracked)),
      button = SD.QL("QUESTLOG_BUTTON_UNTRACK"), danger = true,
      run = function() pins:SetMobTracked(trackedId, false) end,
    })
  end

  SD.UqSection(items, SD.QL("SETTINGS_MOB_HEADING"))
  SD.UqMobInput(items, "name", "SETTINGS_MOB_NAME_SEARCH")
  SD.UqMobInput(items, "zone", "SETTINGS_MOB_ZONE_SEARCH")
  SD.UqZoneSuggestions(items, database)

  local matches = SD.UqMatches(database)
  local total = table.getn(matches)
  local rows = SD.UQ.MOB_ROWS
  local pages = math.max(1, math.ceil(total / rows))
  state.page = math.max(1, math.min(state.page, pages))
  SD.UqSection(items, SD.QL("SETTINGS_MOB_RESULTS", tostring(total), tostring(state.page),
    tostring(pages), tostring(pins:GetTrackedMobCount())))

  local filter = database:MatchMobZones(state.zone)
  local first = (state.page - 1) * rows
  local n
  for n = 1, rows do
    local record = matches[first + n]
    if record then
      local unitId = record.unitId
      local isTracked = pins:IsMobTracked(unitId)
      table.insert(items, {
        kind = "action", title = SD.UqMobName(record),
        desc = SD.UqMobZone(database, unitId, filter, playerArea),
        button = SD.QL(isTracked and "QUESTLOG_BUTTON_UNTRACK" or "QUESTLOG_BUTTON_TRACK"),
        run = function() pins:SetMobTracked(unitId, not pins:IsMobTracked(unitId)) end,
      })
    end
  end

  if pages > 1 then
    table.insert(items, {
      kind = "pager", immediate = true,
      title = SD.L("SET_UQ_PAGE", tostring(state.page), tostring(pages)),
      min = 1, max = pages, step = 1,
      get = function() return state.page end,
      set = function(value) state.page = value end,
    })
  end
  return items
end

-- unrealMap ----------------------------------------------------------------------------

SD.UM = {
  INSTALLED = { 0.36, 0.84, 0.28 },
  -- Display name and description per launcher pack (unrealMap Settings.lua
  -- PACK_INFO); a pack missing here is listed by its folder name.
  PACKS = {
    unrealMap_World = { "PACK_WORLD_NAME", "PACK_WORLD_NOTE" },
    unrealMap_World_zhCN = { "PACK_CHINESE_NAME", "PACK_CHINESE_NOTE" },
    unrealMap_Unexplored = { "PACK_UNEXPLORED_NAME", "PACK_UNEXPLORED_NOTE" },
    unrealMap_Instances = { "PACK_INSTANCES_NAME", "PACK_INSTANCES_NOTE" },
  },
}

function SD.UmReady()
  local map, locale = getglobal("unrealMap"), getglobal("unrealMapLocale")
  return type(map) == "table" and type(map.SetFogRevealEnabled) == "function" and
         type(locale) == "table" and type(locale.L) == "function"
end

function SD.ML(key, a, b)
  local ok, text = pcall(unrealMapLocale.L, key, a, b)
  if ok and type(text) == "string" then return text end
  return key
end

function SD.UmSaved()
  if type(unrealMapDB) ~= "table" then unrealMapDB = {} end
  return unrealMapDB
end

-- unrealMap.<name>(pack), or nil.
function SD.UmPack(name, pack)
  local fn = unrealMap[name]
  if type(fn) ~= "function" then return nil end
  local ok, value = pcall(fn, pack)
  if ok then return value end
  return nil
end

function SD.UmPackRow(pack)
  local info = SD.UM.PACKS[pack]
  local installed = SD.UmPack("IsPackInstalled", pack)
  local disabled = installed and SD.UmPack("IsPackDisabled", pack)
  local title = info and SD.ML(info[1]) or pack
  local version = installed and SD.UmPack("GetPackVersion", pack)
  if version then title = title .. "  " .. SD.ML("PACK_VERSION", version) end
  -- An unrealMap older than its pack switch: the state alone.
  if installed and type(unrealMap.SetPackEnabled) == "function" then
    return {
      kind = "toggle", key = "um.pack." .. pack, title = title, desc = info and SD.ML(info[2]) or nil,
      get = function() return not SD.UmPack("IsPackDisabled", pack) end,
      set = function(value) unrealMap.SetPackEnabled(pack, value and true or false) end,
    }
  end
  local status = disabled and "PACK_DISABLED" or (installed and "PACK_INSTALLED" or "PACK_NOT_INSTALLED")
  return {
    kind = "info", title = title, desc = info and SD.ML(info[2]) or nil,
    status = SD.ML(status), color = (installed and not disabled) and SD.UM.INSTALLED or nil,
  }
end

function SD.UmItems()
  local items = {}
  table.insert(items, { kind = "section", text = SD.ML("SETTINGS_HEADING_WORLD_MAP") })
  -- An unrealMap older than its seamless map: neither the lock nor the row.
  -- `immediate`: a staged choice would leave the two rows the seamless map locks
  -- unchanged until Apply.
  local seamless = type(unrealMap.SetSeamlessEnabled) == "function"
  local locked = seamless and unrealMap.GetSeamlessEnabled()
  table.insert(items, {
    kind = "toggle", key = "um.revealFog", immediate = true, enabled = not locked,
    title = SD.ML("SETTINGS_REVEAL_FOG"),
    desc = SD.ML(locked and "SETTINGS_SEAMLESS_LOCKED" or "SETTINGS_REVEAL_FOG_NOTE"),
    get = function() return locked or SD.UmSaved().revealFog ~= false end,
    set = function(value) unrealMap.SetFogRevealEnabled(value and true or false) end,
  })
  if seamless then
    local available = unrealMap.IsSeamlessAvailable() and true or false
    table.insert(items, {
      kind = "toggle", key = "um.seamless", immediate = true, enabled = available,
      title = SD.ML("SETTINGS_SEAMLESS"),
      desc = available and SD.ML("SETTINGS_SEAMLESS_NOTE") or
        SD.ML("SETTINGS_SEAMLESS_PACK", SD.ML("PACK_WORLD_NAME"), SD.ML("PACK_CHINESE_NAME")),
      get = function() return unrealMap.GetSeamlessEnabled() and true or false end,
      set = function(value) unrealMap.SetSeamlessEnabled(value and true or false) end,
    })
  end
  table.insert(items, {
    kind = "toggle", key = "um.hideMarkersOnMove", immediate = true, enabled = not locked,
    title = SD.ML("SETTINGS_HIDE_MARKERS_ON_MOVE"),
    desc = SD.ML(locked and "SETTINGS_SEAMLESS_LOCKED" or "SETTINGS_HIDE_MARKERS_ON_MOVE_NOTE"),
    get = function() return locked or SD.UmSaved().hideMarkersOnMove == true end,
    set = function(value) SD.UmSaved().hideMarkersOnMove = value and true or false end,
  })

  local packs = type(unrealMap.GetPacks) == "function" and unrealMap.GetPacks() or {}
  local total = table.getn(packs)
  if total == 0 then return items end
  local rows, installed = {}, 0
  local n
  for n = 1, total do
    if SD.UmPack("IsPackInstalled", packs[n]) then installed = installed + 1 end
    table.insert(rows, SD.UmPackRow(packs[n]))
  end
  table.insert(items, { kind = "section", text = SD.ML("SETTINGS_HEADING_PACKS") })
  table.insert(items, {
    kind = "info", title = SD.ML("SETTINGS_PACKS_COUNT", tostring(installed), tostring(total)),
    desc = SD.ML("SETTINGS_PACKS_NOTE"),
  })
  for n = 1, total do table.insert(items, rows[n]) end
  return items
end

-- Categories ---------------------------------------------------------------------------

-- The native categories standing for a sibling's pages (`scope`); nil when
-- that addon's calls are missing, and its desktop pages are listed instead.
function SD.AddonCategories(scope, icon)
  if scope == "unrealquest" and SD.UqReady() then
    -- One menu entry; the sections are pages picked in its band.
    return {
      { id = "uq", label = SD.UL("GAMESETTINGS_UNREALQUEST"), icon = icon,
        pages = {
          { id = "uqGeneral", label = SD.QL("SETTINGS_TAB_GENERAL"), Items = SD.UqItems },
          { id = "uqDialogue", label = SD.QL("SETTINGS_TAB_DIALOGUE"), Items = SD.UqDialogueItems },
          -- `live`: nothing staged, so Apply never builds its search.
          { id = "uqMobs", label = SD.QL("SETTINGS_TAB_MOB_TRACKING"), Items = SD.UqMobItems,
            live = true },
        } },
    }
  end
  if scope == "unrealmap" and SD.UmReady() then
    return {
      { id = "um", label = SD.UL("GAMESETTINGS_UNREALMAP"), sub = SD.L("SET_CAT_UM_SUB"),
        icon = icon, Items = SD.UmItems },
    }
  end
  return nil
end

-- The ids their /uq config, /umap and minimap buttons open.
do
  local pages = {
    ["unrealquest"] = "uq", ["unrealquest.general"] = "uqGeneral",
    ["unrealquest.import"] = "uqGeneral",
    ["unrealquest.dialogue"] = "uqDialogue", ["unrealquest.mobs"] = "uqMobs",
    ["unrealmap"] = "um", ["unrealmap.general"] = "um", ["unrealmap.packs"] = "um",
  }
  local id, category
  for id, category in pairs(pages) do SD.PAGE_CATEGORY[id] = category end
end
