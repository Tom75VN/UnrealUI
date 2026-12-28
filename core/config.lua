-- unrealUI :: core/config.lua
--
-- Defaults, SavedVariables load/validate, and the shared position store used by
-- the mover system.
--
-- knowledge.json / config.savedvariables_backslash_corruption: this client's
-- SavedVariables writer does not escape backslashes safely. A stored path can
-- return with lost separators, and a backslash sequence can come back as a
-- control character. unrealUI's answer is to never persist a path at all:
-- config holds numbers, booleans, short identifiers and anchor names only, and
-- every real media path is rebuilt from core/media.lua at runtime.
--
-- The load path still validates defensively, because a corrupted or
-- hand-edited saved file must not be able to break the addon's bootstrap.

if not UnrealUI then return end -- mobile client: see core/init.lua
local U = UnrealUI

local CONFIG_VERSION = 10
local PROFILE_STORE_VERSION = 1
local MAX_PROFILE_NAME = 64

-- Anchor points are the only persisted strings that are passed to SetPoint.
-- Whitelisting them means a corrupted value is rejected before it reaches the
-- frame API. Other stored strings are short identifiers validated by their
-- owning subsystem (for example core/theme.lua).
local VALID_POINTS = {
  TOP = true, BOTTOM = true, LEFT = true, RIGHT = true, CENTER = true,
  TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true,
}

local defaults = {
  version   = CONFIG_VERSION,
  debug     = false,
  themeStyle = "modern-wow",
  -- Stable media ids only. core/media.lua reconstructs the bundled paths so
  -- the client's unsafe SavedVariables backslash handling never sees them.
  defaultFont = U.media.defaultFontId,
  unitFrameFont = U.media.defaultUnitFrameFontId,
  -- Diagnostic only, set by /uui nosuppress. core/compat.lua's native-frame
  -- suppression is applied once at OnEnable and is irreversible within a
  -- session -- Show is replaced by a no-op whose original is not kept, and
  -- UnregisterAllEvents cannot be undone -- so the only way to measure
  -- unrealUI *without* it is to skip it at load. Persisted because the skip
  -- has to survive the /reload that applies it.
  noSuppress = false,
  -- Diagnostic bisect of the suppression *recipe*, not just on/off. Measured:
  -- the recipe's permanent state costs +2.66ms/frame (142 -> 103fps) and turns
  -- a 9ms target-change peak into 159ms, while its periodic sweep only costs a
  -- further +1.55ms. So the expensive part is what is done to the ~1275 stock
  -- objects, and this picks how much of it to do:
  --   0  nothing (same as noSuppress)
  --   1  Hide() only
  --   2  + SetAlpha(0)
  --   3  + EnableMouse(false) and the Show() neutraliser
  --   4  + UnregisterAllEvents and the periodic/event re-apply  (shipped behaviour)
  -- A number, not a string: knowledge.json / config.savedvariables_backslash
  -- _corruption means only numbers and booleans are safe to persist here.
  suppressLevel = 4,
  -- Diagnostic only, set by /uui perf login: profile the next load once
  -- (modules/performance.lua), cleared as soon as that load reads it.
  perfLoginProfile = false,
  -- Diagnostic coverage ceiling for 3D unit-frame portraits under every theme;
  -- /uui portrait3d keeps the in-between steps for a crash bisect
  -- (knowledge.json / unitframes.portrait_model_crash):
  --   0  off, 2D only
  --   1  player frame only
  --   2  + other player characters
  --   3  + NPCs and pets (default; user-confirmed without a crash 2026-09-14)
  -- A number for the same SavedVariables-safety reason as suppressLevel.
  portrait3d = 3,
  -- Each mover-facing switch owns only its unit-frame family. Party pets
  -- follow the party frames; the pet's portrait visibility follows the player
  -- frame, while its 2D/3D choice is its own (portrait3dPet).
  portraitPlayer = false,
  portraitTarget = false,
  portraitTargetTarget = false,
  portraitParty = false,
  -- Target-of-target frame on or off; off hides it whatever the target does.
  targetTargetEnabled = true,
  portrait3dPlayer = false,
  portrait3dTarget = false,
  portrait3dTargetTarget = false,
  portrait3dParty = false,
  portrait3dPet = false,
  locked    = true,     -- mover mode state; see core/mover.lua
  positions = {},       -- mover id -> { point, relativePoint, x, y }
  modules   = {},       -- module name -> { enabled = true }
}

-- The mobile client's starting HUD: the author's own phone layout, profile
-- "Totom - Emberveil" (read from the emulator, 2026-12-04). A position stands in wherever the profile holds no
-- mobile one (U.GetPosition), so Reset returns to it; the pinned form keeps it
-- against the same screen edges on any phone. A setting is written once per
-- profile, only over nothing or the stock value, never over a player's choice.
-- Mover ids; target and party are not here, they sit beside the player frame
-- (mobile/unitframes.lua).
local mobileHud = {
  positions = {
    ["unitframes.player"] = { point = "TOPLEFT", relativePoint = "TOPLEFT",
      x = 14, y = -22, pinned = true },
    ["unitframes.pet"] = { point = "BOTTOMLEFT", relativePoint = "BOTTOM",
      x = -263.71, y = 66, pinned = true },
    ["unitframes.targettarget"] = { point = "BOTTOMLEFT",
      relativePoint = "TOP", x = -240.71, y = -86, pinned = true },
    ["castbar.player"] = { point = "CENTER", relativePoint = "BOTTOM",
      x = 0, y = 215.82, pinned = true },
    ["castbar.target"] = { point = "CENTER", relativePoint = "TOP",
      x = -442, y = -163.82, pinned = true },
    ["castbar.pet"] = { point = "TOPRIGHT", relativePoint = "BOTTOM",
      x = -184, y = 97, pinned = true },
    ["swingbar"] = { point = "CENTER", relativePoint = "BOTTOM",
      x = 0, y = 116, pinned = true },
    -- Edit Mode's side panel (core/mover.lua, core/windowdrag.lua).
    ["window.mover.edit"] = { point = "TOPLEFT", relativePoint = "RIGHT",
      x = -359.96, y = 188.91, pinned = true },
  },
  -- Places that stand in for the ones above under Modern WoW only (same phone
  -- layout, read from the emulator, 2026-12-04).
  modernWowPositions = {
    ["unitframes.targettarget"] = { point = "BOTTOMLEFT",
      relativePoint = "TOP", x = -140, y = -236, pinned = true },
  },
  -- module, key, stock value, mobile value
  settings = {
    { "nameplates", "width", 160, 180 },
    { "nameplates", "nameSize", 12, 11 },
    { "nameplates", "auraGap", 24, 16 },
    { "nameplates", "abbrevNames", false, true },
    { "nameplates", "comboPoints", true, false },
    { "mover", "gridSize", 100, 20 },
    { "auras", "playerEnabled", true, false },
    { "auras", "playerBuffEnabled", true, false },
    { "unitframes", "healthTextSize", 0, 16 },
    { "unitframes", "powerTextSize", 0, 16 },
    { "unitframes", "powerTextLeft", "default", "number" },
    { "unitframes", "powerTextRight", "default", "percent" },
  },
}

-- Profiles live account-wide so any character can select them. Only the
-- active profile name is character-scoped (UnrealUIProfileDB in the TOC).
-- UnrealUIDB remains declared account-wide as a read-only migration source
-- for installations that predate profiles; new settings are written only to
-- UnrealUIProfiles.profiles[activeName].
local profiles
local assignments
local characterKey

-- ---------------------------------------------------------------------------
-- Validation
-- ---------------------------------------------------------------------------

-- Rejects any string that could have been mangled by the SavedVariables
-- writer. unrealUI has no legitimate reason to persist one.
local function IsSafeString(value)
  if type(value) ~= "string" then return false end
  if string.find(value, "\\", 1, true) then return false end
  if string.find(value, "%c") then return false end
  return true
end

local function IsSafeProfileName(value)
  if not IsSafeString(value) or value == "" then return false end
  if string.len(value) > MAX_PROFILE_NAME then return false end
  -- Profile names are rendered in labels and chat. Keep colour escapes and
  -- punctuation with UI meaning out of that path while allowing the names,
  -- spaces, hyphens and underscores used by character/realm identifiers.
  if string.find(value, "[^%w%s%-%_]") then return false end
  return true
end

-- A stored language is only ever one of the codes core/locale.lua registered.
-- U.IsValidLanguage is the authority; the IsSafeString check in front of it
-- keeps a mangled value from being compared at all.
local function IsSafeLanguage(value)
  if not IsSafeString(value) then return false end
  if type(U.IsValidLanguage) ~= "function" then return false end
  return U.IsValidLanguage(value) and true or false
end

local function CopyTable(source, seen)
  if type(source) ~= "table" then return source end
  seen = seen or {}
  if seen[source] then return seen[source] end

  local copy = {}
  seen[source] = copy
  local key, value
  for key, value in pairs(source) do
    copy[CopyTable(key, seen)] = CopyTable(value, seen)
  end
  return copy
end

local function IsValidPosition(pos)
  if type(pos) ~= "table" then return false end
  if not VALID_POINTS[pos.point] then return false end
  if pos.relativePoint ~= nil and not VALID_POINTS[pos.relativePoint] then
    return false
  end
  if type(pos.x) ~= "number" or type(pos.y) ~= "number" then return false end
  -- A position far outside any plausible screen is treated as corrupt so the
  -- frame falls back to its default instead of vanishing off-screen.
  if math.abs(pos.x) > 10000 or math.abs(pos.y) > 10000 then return false end
  return true
end

-- Fills in anything missing and replaces anything whose type does not match the
-- default. Free-form subtables (positions, modules) are validated by their own
-- rules below rather than against a fixed shape.
local function ApplyDefaults(stored, template)
  if type(stored) ~= "table" then stored = {} end

  local key, value
  for key, value in pairs(template) do
    if type(value) == "table" then
      stored[key] = ApplyDefaults(stored[key], value)
    elseif type(stored[key]) ~= type(value) then
      stored[key] = value
    elseif type(stored[key]) == "string" and not IsSafeString(stored[key]) then
      stored[key] = value
    end
  end

  return stored
end

local function SanitizePositions(positions)
  if type(positions) ~= "table" then return {} end

  local clean = {}
  local id, pos
  for id, pos in pairs(positions) do
    if IsSafeString(id) and IsValidPosition(pos) then
      clean[id] = {
        point = pos.point,
        relativePoint = pos.relativePoint or pos.point,
        x = pos.x,
        y = pos.y,
        pinned = pos.pinned and true or nil,
      }
    else
      U.Debug("dropped invalid stored position: " .. tostring(id))
    end
  end
  return clean
end

local function SanitizeScalar(target, key, value)
  local t = type(value)
  if t == "number" or t == "boolean" then
    target[key] = value
    return true
  elseif t == "string" and IsSafeString(value) then
    target[key] = value
    return true
  end
  return false
end

-- One level of nesting inside a module's settings.
--
-- Module settings used to be scalars only, and every nested table was dropped
-- silently on load. That is what made the Quest Log's remembered tracked-quest
-- titles (questlog.trackedQuests) reset on every /reload: the module wrote them,
-- the writer stored them, and this sanitizer deleted them on the way back in.
--
-- Nested keys are validated, not just values: unlike a module's own scalar keys,
-- which are identifiers written in unrealUI source, these keys are game data
-- (quest titles) and so are exactly the sort of string
-- config.savedvariables_backslash_corruption warns about. Entries are capped so
-- a module cannot grow the saved file without bound, and nesting stops at one
-- level so this stays a set/lookup store rather than an arbitrary object graph.
local MAX_MODULE_TABLE_ENTRIES = 200

local function SanitizeModuleTable(source)
  local clean, count, key, value = {}, 0, nil, nil
  for key, value in pairs(source) do
    if count >= MAX_MODULE_TABLE_ENTRIES then break end
    local keyOk = type(key) == "number" or
                  (type(key) == "string" and IsSafeString(key))
    if keyOk and SanitizeScalar(clean, key, value) then
      count = count + 1
    end
  end
  return clean
end

local function SanitizeModules(modules)
  if type(modules) ~= "table" then return {} end

  local clean = {}
  local name, settings
  for name, settings in pairs(modules) do
    if IsSafeString(name) and type(settings) == "table" then
      local entry, key, value = {}, nil, nil
      for key, value in pairs(settings) do
        if type(value) == "table" then
          entry[key] = SanitizeModuleTable(value)
        else
          SanitizeScalar(entry, key, value)
        end
      end
      clean[name] = entry
    end
  end
  return clean
end

local function PrepareConfig(stored)
  local hasStoredValues = type(stored) == "table" and next(stored) ~= nil
  local storedVersion = type(stored) == "table" and
                        tonumber(stored.version) or 0
  local db = ApplyDefaults(stored, defaults)
  db.positions = SanitizePositions(db.positions)
  db.modules = SanitizeModules(db.modules)

  -- Version 2 introduced bundled-font selection with PT Sans Narrow as the
  -- automatic default. USER_CONFIRMED_INGAME: that made all UnrealUI text
  -- disappear. Force every existing profile back to the inherited native font
  -- once; custom faces remain explicit choices for the focused probe work.
  if storedVersion < 3 then db.defaultFont = U.media.defaultFontId end
  -- Version 3 still selected Homespun automatically for unit/party frames.
  -- Keep those native too until the same probe establishes a safe path.
  if storedVersion < 4 then db.unitFrameFont = U.media.defaultUnitFrameFontId end
  -- Version 4 shipped the cursor-follow tooltip mouse-out delay at 0.7s, which
  -- held the tooltip visibly longer than the fixed-anchor mode does. Align the
  -- default with the range floor once; anyone who prefers a longer hold can
  -- raise the slider again while follow-cursor is on.
  if storedVersion < 5 and type(db.modules) == "table" and
     type(db.modules.tooltip) == "table" then
    db.modules.tooltip.fadeHold = 0.25
  end
  -- Version 6 split the original all-frames 3D portrait switch into the
  -- player, target and party frame families. Preserve the old choice for all
  -- three on the one-time migration instead of silently turning portraits
  -- back on for a profile that had disabled them.
  if hasStoredValues and storedVersion < 6 then
    local enabled = type(db.portrait3d) == "number" and db.portrait3d > 0
    db.portrait3dPlayer = enabled
    db.portrait3dTarget = enabled
    db.portrait3dParty = enabled
  end
  -- Version 7 separated target-of-target from the target family. Its initial
  -- value follows the target switch so the migration does not change what an
  -- existing profile draws.
  if storedVersion < 7 then
    db.portrait3dTargetTarget = db.portrait3dTarget and true or false
  end
  -- Version 8 made portrait visibility independent from the 2D/3D choice in
  -- Modern. Existing profiles start with every family visible, matching what
  -- their old 3D switch displayed; fresh and reset Modern profiles start with
  -- every portrait hidden.
  if hasStoredValues and storedVersion < 8 then
    db.portraitPlayer = true
    db.portraitTarget = true
    db.portraitTargetTarget = true
    db.portraitParty = true
  end
  -- Version 9 makes the visible family switches authoritative. Older profiles
  -- could keep a family checked while the diagnostic coverage ceiling was 0,
  -- making the setting appear broken under every theme.
  if hasStoredValues and storedVersion < 9 and
     (db.portrait3dPlayer or db.portrait3dTarget or
      db.portrait3dTargetTarget or db.portrait3dParty) then
    db.portrait3d = 3
  end
  -- Version 10 split the pet from the player family. It starts on the player
  -- switch so the migration does not change what an existing profile draws.
  if storedVersion < 10 then
    db.portrait3dPet = db.portrait3dPlayer and true or false
  end

  if db.version ~= CONFIG_VERSION then
    U.Debug("config version " .. tostring(db.version) ..
            " -> " .. tostring(CONFIG_VERSION))
    db.version = CONFIG_VERSION
  end
  return db
end

-- A new profile under modern-wow starts with class-coloured health bars off
-- (user request, 2026-10-09): the theme's authored health fill is the look.
-- New profiles are copies of another config, so the copied choice is cleared
-- here rather than relying on the unit-frame module's own default, which a
-- reset profile already gets.
local function ApplyNewProfileThemeDefaults(profile)
  -- A new profile clears the mobile HUD's Quick Menu buttons once too
  -- (U.MobileQuickHudPending); the copied one's mark must not count.
  if type(profile.modules.mobileHud) == "table" then
    profile.modules.mobileHud.quickCleared = nil
  end
  -- Classic WoW on mobile: a new profile starts with player and target where
  -- the game puts them, level with each other (user request 2026-12-04), not
  -- on the copied profile's own places.
  if profile.themeStyle == "classic-wow" and type(profile.positions) == "table" then
    profile.positions[U.MOBILE_POSITION_PREFIX .. "unitframes.player"] = nil
    profile.positions[U.MOBILE_POSITION_PREFIX .. "unitframes.target"] = nil
  end
  if profile.themeStyle ~= "modern-wow" then return end
  -- Likewise on mobile, target of target starts on the theme's own default
  -- place, not on the copied one (user request 2026-12-04).
  if type(profile.positions) == "table" then
    profile.positions[U.MOBILE_POSITION_PREFIX .. "unitframes.targettarget"] = nil
  end
  if type(profile.modules.unitframes) ~= "table" then
    profile.modules.unitframes = {}
  end
  profile.modules.unitframes.classHealthColors = false
end

local function CharacterProfileName()
  -- UnitName/GetRealmName are documented by this client and used by the
  -- installed UnrealPfUI build. Keep the calls protected because LoadConfig
  -- can also be reached by the bootstrap fallback before PLAYER_LOGIN.
  local name, realm
  if type(UnitName) == "function" then
    local ok, value = pcall(UnitName, "player")
    if ok and type(value) == "string" and value ~= "" then name = value end
  end
  if type(GetRealmName) == "function" then
    local ok, value = pcall(GetRealmName)
    if ok and type(value) == "string" and value ~= "" then realm = value end
  end

  local candidate
  if name and realm then
    candidate = name .. " - " .. realm
  elseif name then
    candidate = name
  else
    candidate = "Character Profile"
  end
  if IsSafeProfileName(candidate) then return candidate end
  return "Character Profile"
end

local function SortedProfileNames(exclude)
  local names, name = {}, nil
  if type(profiles) ~= "table" then return names end
  for name in pairs(profiles) do
    if name ~= exclude then table.insert(names, name) end
  end
  table.sort(names)
  return names
end

local function SeedMobileHud(db)
  if not U.mobile then return end
  if type(db.modules.mobileHud) ~= "table" then db.modules.mobileHud = {} end
  if db.modules.mobileHud.seeded then return end

  local i
  for i = 1, table.getn(mobileHud.settings) do
    local entry = mobileHud.settings[i]
    local module, key = entry[1], entry[2]
    if type(db.modules[module]) ~= "table" then db.modules[module] = {} end
    local value = db.modules[module][key]
    if value == nil or value == entry[3] then db.modules[module][key] = entry[4] end
  end
  -- Without this mark core/mover.lua takes the grid size for one from the old
  -- stepped grid and resets it.
  if db.modules.mover.gridMagnetic ~= true then
    db.modules.mover.gridSize, db.modules.mover.gridMagnetic = 20, true
  end
  db.modules.mobileHud.seeded = true
end

local function SetActiveProfile(name)
  if type(profiles) ~= "table" or not IsSafeProfileName(name) or
     type(profiles[name]) ~= "table" then
    return false
  end
  UnrealUIProfileDB.active = name
  if type(assignments) == "table" and IsSafeProfileName(characterKey) then
    assignments[characterKey] = name
  end
  U.profileDB = UnrealUIProfileDB
  SeedMobileHud(profiles[name])
  U.db = profiles[name]
  return true
end

-- ---------------------------------------------------------------------------
-- Load
-- ---------------------------------------------------------------------------
function U.LoadConfig()
  if type(UnrealUIDB) ~= "table" then UnrealUIDB = {} end
  if type(UnrealUIProfiles) ~= "table" then UnrealUIProfiles = {} end
  if type(UnrealUIProfileDB) ~= "table" then UnrealUIProfileDB = {} end

  local storedProfiles = UnrealUIProfiles.profiles
  if type(storedProfiles) ~= "table" then storedProfiles = {} end
  local storedAssignments = UnrealUIProfiles.assignments
  if type(storedAssignments) ~= "table" then storedAssignments = {} end

  profiles = {}
  local name, stored
  for name, stored in pairs(storedProfiles) do
    if IsSafeProfileName(name) and type(stored) == "table" then
      profiles[name] = PrepareConfig(CopyTable(stored))
    end
  end

  assignments = {}
  local assignedProfile
  for name, assignedProfile in pairs(storedAssignments) do
    if IsSafeProfileName(name) and IsSafeProfileName(assignedProfile) and
       type(profiles[assignedProfile]) == "table" then
      assignments[name] = assignedProfile
    end
  end

  characterKey = CharacterProfileName()
  local active = UnrealUIProfileDB.active
  -- The assignment wins: it follows a rename made on another character. Not for
  -- the placeholder key, which several characters could share.
  if characterKey ~= "Character Profile" and assignments[characterKey] then
    active = assignments[characterKey]
  end
  if not IsSafeProfileName(active) or type(profiles[active]) ~= "table" then
    active = characterKey
    if type(profiles[active]) ~= "table" then
      -- Each character receives an independent copy of the old shared config
      -- on first load. The old UnrealUIDB is kept untouched as a migration
      -- backup and is no longer the live settings table.
      profiles[active] = PrepareConfig(CopyTable(UnrealUIDB))
      -- A new character always starts on the default theme (user request,
      -- 2026-09-28). The legacy UnrealUIDB predates modern-wow and still
      -- stores "modern", so copying it made every new character Modern.
      profiles[active].themeStyle = defaults.themeStyle
      ApplyNewProfileThemeDefaults(profiles[active])
    end
  end

  -- The language is account-wide, not part of a profile: switching profile is
  -- a layout decision and must not change what language the interface is in.
  -- It therefore has to survive this wholesale rebuild of the store.
  local storedLanguage = UnrealUIProfiles.language
  -- Same for the support popup's "Don't show again" (modules/supportpopup.lua).
  local storedSupportDismissed = UnrealUIProfiles.supportPopupDismissed == true
  local storedLikeTurn, storedLikeAt = U.SupportPopupTurn()
  -- And for the newer version already announced (core/versioncheck.lua).
  local storedNoticedVersion = U.NoticedVersion()

  UnrealUIProfiles = {
    version = PROFILE_STORE_VERSION,
    profiles = profiles,
    assignments = assignments,
    language = IsSafeLanguage(storedLanguage) and storedLanguage or nil,
    supportPopupDismissed = storedSupportDismissed or nil,
    supportPopupTurn = storedLikeTurn,
    supportPopupAt = storedLikeAt,
    noticedVersion = storedNoticedVersion,
  }
  SetActiveProfile(active)
  return U.db
end

-- ---------------------------------------------------------------------------
-- Language
--
-- core/locale.lua owns the lookup; this owns where the choice is kept. Only
-- the four-letter code is persisted, and it is checked against the registered
-- languages on the way in and on the way out, so a corrupted or hand-edited
-- value falls back to English instead of reaching a lookup as a bad key
-- (knowledge.json / config.savedvariables_backslash_corruption).
-- ---------------------------------------------------------------------------
function U.StoredLanguage()
  if type(UnrealUIProfiles) ~= "table" then return nil end
  local code = UnrealUIProfiles.language
  if IsSafeLanguage(code) then return code end
  return nil
end

function U.StoreLanguage(code)
  if not IsSafeLanguage(code) then return false end
  if type(UnrealUIProfiles) ~= "table" then UnrealUIProfiles = {} end
  UnrealUIProfiles.language = code
  return true
end

-- ---------------------------------------------------------------------------
-- Support popup
--
-- "Don't show again" on the login like-reminder (modules/supportpopup.lua).
-- Account-wide like the language: one tick covers every character.
-- ---------------------------------------------------------------------------
function U.SupportPopupDismissed()
  return type(UnrealUIProfiles) == "table" and
         UnrealUIProfiles.supportPopupDismissed == true
end

function U.SetSupportPopupDismissed(value)
  if type(UnrealUIProfiles) ~= "table" then UnrealUIProfiles = {} end
  UnrealUIProfiles.supportPopupDismissed = value and true or nil
end

-- The number and the time of its last showing, nil before the first one: the
-- Unreal addons take turns, one a login.
function U.SupportPopupTurn()
  if type(UnrealUIProfiles) ~= "table" then return nil, nil end
  return tonumber(UnrealUIProfiles.supportPopupTurn),
         tonumber(UnrealUIProfiles.supportPopupAt)
end

function U.SetSupportPopupTurn(turn, at)
  if type(UnrealUIProfiles) ~= "table" then UnrealUIProfiles = {} end
  UnrealUIProfiles.supportPopupTurn = turn
  UnrealUIProfiles.supportPopupAt = at
end

-- The newer UnrealUI version the chat already announced
-- (core/versioncheck.lua), account-wide: one notice per version.
function U.NoticedVersion()
  if type(UnrealUIProfiles) ~= "table" then return nil end
  local version = UnrealUIProfiles.noticedVersion
  if type(version) == "string" and string.find(version, "^%d+%.%d+%.%d+$") then
    return version
  end
  return nil
end

function U.SetNoticedVersion(version)
  if type(UnrealUIProfiles) ~= "table" then UnrealUIProfiles = {} end
  UnrealUIProfiles.noticedVersion = version
end

-- The Unreal Warfront and Homefront windows (modules/warfrontpromo.lua), one
-- count for all, per character:
-- counts one login and returns whether the window is due. A load less than
-- `gap` seconds after the last counted one is a /reload or a quick relog
-- (PLAYER_LOGOUT writes are lost on reload, so neither can be told apart).
-- `now` 0: no clock, every load counts. Written at once, so a reload keeps it.
function U.WarfrontPromoLogin(now, gap)
  if type(UnrealUIProfileDB) ~= "table" then UnrealUIProfileDB = {} end
  local db = UnrealUIProfileDB
  local wait = tonumber(db.warfrontPromoWait) or 0
  if wait > 0 and (now == 0 or now - (tonumber(db.warfrontPromoAt) or 0) >= gap) then
    wait = wait - 1
    db.warfrontPromoWait = wait
    db.warfrontPromoAt = now
  end
  return wait <= 0
end

-- A window showed: `every` logins before one shows again.
function U.WarfrontPromoShown(now, every)
  if type(UnrealUIProfileDB) ~= "table" then UnrealUIProfileDB = {} end
  UnrealUIProfileDB.warfrontPromoWait = every
  UnrealUIProfileDB.warfrontPromoAt = now
end

-- ---------------------------------------------------------------------------
-- Shared profiles
-- ---------------------------------------------------------------------------

-- Mobile: nothing from the Quick Menu starts on the HUD; mobile/quickhud.lua
-- clears it once. Every profile that exists then is done with it, so only a new
-- or reset one clears again.
function U.MobileQuickHudPending()
  if not U.mobile or not U.db then return false end
  local hud = U.db.modules.mobileHud
  return not (type(hud) == "table" and hud.quickCleared)
end

function U.SetMobileQuickHudCleared()
  local name, profile
  for name, profile in pairs(profiles or {}) do
    if type(profile.modules.mobileHud) ~= "table" then
      profile.modules.mobileHud = {}
    end
    profile.modules.mobileHud.quickCleared = true
  end
end

function U.GetCurrentProfileName()
  return U.profileDB and U.profileDB.active or ""
end

function U.GetProfileNames(excludeCurrent)
  return SortedProfileNames(excludeCurrent and U.GetCurrentProfileName() or nil)
end

function U.GetDeletableProfileNames()
  local names, result = SortedProfileNames(U.GetCurrentProfileName()), {}
  local i, key, used
  for i = 1, table.getn(names) do
    used = false
    for key in pairs(assignments or {}) do
      if assignments[key] == names[i] then used = true end
    end
    if not used then table.insert(result, names[i]) end
  end
  return result
end

-- The characters assigned to a profile, "Name - Realm", sorted.
function U.GetProfileUsers(name)
  local users, key = {}, nil
  for key in pairs(assignments or {}) do
    if assignments[key] == name then table.insert(users, key) end
  end
  table.sort(users)
  return users
end

function U.SelectProfile(name)
  return SetActiveProfile(name)
end

function U.CopyProfile(sourceName)
  local current = U.GetCurrentProfileName()
  if not IsSafeProfileName(current) or type(profiles[sourceName]) ~= "table" then
    return false
  end
  profiles[current] = PrepareConfig(CopyTable(profiles[sourceName]))
  return SetActiveProfile(current)
end

function U.ResetCurrentProfile()
  local current = U.GetCurrentProfileName()
  if not IsSafeProfileName(current) then return false end
  profiles[current] = PrepareConfig({})
  return SetActiveProfile(current)
end

function U.DeleteProfile(name)
  if not IsSafeProfileName(name) or name == U.GetCurrentProfileName() then
    return false
  end
  if type(profiles[name]) ~= "table" then return false end
  local key
  for key in pairs(assignments or {}) do
    if assignments[key] == name then return false end
  end
  profiles[name] = nil
  return true
end

-- Other characters' per-character files still hold the old name until they log
-- in; U.LoadConfig follows the account-wide assignment, which is moved here.
function U.RenameProfile(oldName, newName)
  if not IsSafeProfileName(oldName) or type(profiles[oldName]) ~= "table" or
     not IsSafeProfileName(newName) then
    return false, "invalid"
  end
  if type(profiles[newName]) == "table" then return false, "exists" end
  profiles[newName], profiles[oldName] = profiles[oldName], nil
  local key
  for key in pairs(assignments or {}) do
    if assignments[key] == oldName then assignments[key] = newName end
  end
  if UnrealUIProfileDB.active == oldName then UnrealUIProfileDB.active = newName end
  return true
end

function U.CreateProfile(name)
  if not IsSafeProfileName(name) then return false, "invalid" end
  if type(profiles[name]) == "table" then return false, "exists" end
  local profile = PrepareConfig(CopyTable(U.db or {}))
  profile.portraitPlayer = false
  profile.portraitTarget = false
  profile.portraitTargetTarget = false
  profile.portraitParty = false
  ApplyNewProfileThemeDefaults(profile)
  profiles[name] = profile
  SetActiveProfile(name)
  return true
end

-- A profile shared by another player (core/profileshare.lua): untrusted data,
-- so it goes through PrepareConfig like every stored profile, and it is kept
-- exactly as shared (no new-profile theme defaults). Returns ok, name.
function U.ImportProfile(data, baseName)
  if type(profiles) ~= "table" or type(data) ~= "table" then return false end
  if not IsSafeProfileName(baseName) then baseName = "Shared Profile" end
  local name, index = baseName, 2
  while type(profiles[name]) == "table" do
    if index >= 100 then return false end
    local suffix = " " .. tostring(index)
    name = string.sub(baseName, 1, MAX_PROFILE_NAME - string.len(suffix)) .. suffix
    index = index + 1
  end
  profiles[name] = PrepareConfig(CopyTable(data))
  SetActiveProfile(name)
  return true, name
end

function U.NextProfileName()
  local base = U.GetCurrentProfileName()
  if not IsSafeProfileName(base) then base = "New Profile" end
  base = base .. " Copy"
  if type(profiles[base]) ~= "table" and string.len(base) <= MAX_PROFILE_NAME then
    return base
  end

  local index = 2
  while index < 100 do
    local suffix = " " .. tostring(index)
    local shortBase = string.sub(base, 1, MAX_PROFILE_NAME - string.len(suffix))
    local candidate = shortBase .. suffix
    if type(profiles[candidate]) ~= "table" then return candidate end
    index = index + 1
  end
  return nil
end

-- ---------------------------------------------------------------------------
-- Module settings
-- ---------------------------------------------------------------------------

-- name -> the settings table last confirmed to be a table, so a repeat call
-- skips that type() check. Weak values: a replaced profile's tables go away.
local knownModuleTables = setmetatable({}, { __mode = "v" })
-- name -> the defaults table that settings table was last checked against. The
-- types cannot change under a pair already checked, so a repeat call from a
-- refresh path only fills what is missing.
local checkedDefaults = setmetatable({}, { __mode = "v" })
-- name -> the driver tick (U.ticks) that pair was last filled in. Refresh
-- paths ask once per key, up to a dozen times a frame: one fill a frame does.
local filledTick = {}

-- Returns the module's settings table, creating it from the supplied defaults
-- on first use. Modules own their own defaults so core does not accumulate a
-- central schema for every feature. Every caller passes a table or nothing.
function U.ModuleConfig(name, moduleDefaults)
  if not U.db then return moduleDefaults or {} end

  local settings = U.db.modules[name]
  if settings == nil or (settings ~= knownModuleTables[name] and
                         type(settings) ~= "table") then
    settings = {}
    U.db.modules[name] = settings
  end
  local checked = moduleDefaults and knownModuleTables[name] == settings and
                  checkedDefaults[name] == moduleDefaults
  local tick = U.ticks
  if checked then
    -- Tick 0 is the load, where settings are still being migrated.
    if filledTick[name] == tick and tick ~= 0 then return settings end
    filledTick[name] = tick
    local key, value
    for key, value in pairs(moduleDefaults) do
      if settings[key] == nil then settings[key] = value end
    end
  elseif moduleDefaults then
    knownModuleTables[name] = settings
    checkedDefaults[name] = moduleDefaults
    -- Called from refresh paths; type() is a Lua wrapper here
    -- (lua.type_is_client_lua_wrapper), so a value equal to its default
    -- skips both type() calls. Same result: equal values share a type.
    local key, value
    for key, value in pairs(moduleDefaults) do
      local current = settings[key]
      if current ~= value and
         (current == nil or type(current) ~= type(value)) then
        settings[key] = value
      end
    end
  else
    knownModuleTables[name] = settings
  end

  return settings
end

-- ---------------------------------------------------------------------------
-- Position store
--
-- Positions are always relative to UIParent, so nothing here has to persist a
-- frame reference or a generated frame name.
--
-- The mobile client keeps its own placements under a "mobile." prefix: a
-- desktop position, made for a desktop screen and HUD, must not move a mobile
-- frame, and a mobile one must not move the desktop frame (the profile is
-- shared, mobile/theme.lua). Mover ids never start with that prefix.
-- ---------------------------------------------------------------------------
U.MOBILE_POSITION_PREFIX = "mobile."

local function PositionKey(id)
  if U.mobile then return U.MOBILE_POSITION_PREFIX .. id end
  return id
end

function U.SavePosition(id, point, relativePoint, x, y)
  if not U.db or not IsSafeString(id) then return false end

  local pos = {
    point = point,
    relativePoint = relativePoint or point,
    x = U.Round(x),
    y = U.Round(y),
  }

  if not IsValidPosition(pos) then
    U.Debug("refused to save invalid position for " .. tostring(id))
    return false
  end

  U.db.positions[PositionKey(id)] = pos
  return true
end

-- Stores a position already expressed against its screen reference
-- (U.PinStoredPosition, core/screenguard.lua). Kept to hundredths: an offset
-- from the screen's centre or far edge is rarely whole, and rounding it would
-- move the frame off the grid line it was dropped on.
function U.SavePinnedPosition(id, point, relativePoint, x, y)
  if not U.db or not IsSafeString(id) then return false end
  local pos = {
    point = point,
    relativePoint = relativePoint,
    x = U.Round((tonumber(x) or 0) * 100) / 100,
    y = U.Round((tonumber(y) or 0) * 100) / 100,
    pinned = true,
  }
  if not IsValidPosition(pos) then return false end
  U.db.positions[PositionKey(id)] = pos
  return true
end

function U.ClearPosition(id)
  if not U.db or type(id) ~= "string" then return end
  U.db.positions[PositionKey(id)] = nil
end

-- On mobile an unmoved mover answers with the starting HUD's place, if any.
function U.GetPosition(id)
  if not U.db or type(id) ~= "string" then return nil end
  local position = U.db.positions[PositionKey(id)]
  -- Classic WoW's own player frame stays where the client puts it, level with
  -- the target. A saved copy of the starting HUD's place (profiles made from
  -- the author's layout carry one) counts as unmoved: it stood the player
  -- higher than the target (user screenshots 2026-12-04).
  if U.mobile and id == "unitframes.player" and U.UnitFrameUsesClientArt and
     U.UnitFrameUsesClientArt("player") then
    local hud = mobileHud.positions[id]
    if position == nil or
       (position.point == hud.point and
        position.relativePoint == hud.relativePoint and
        math.abs((tonumber(position.x) or 0) - hud.x) < 0.01 and
        math.abs((tonumber(position.y) or 0) - hud.y) < 0.01) then
      return nil
    end
  end
  if position == nil and U.mobile then
    if U.db.themeStyle == "modern-wow" and mobileHud.modernWowPositions[id] then
      return mobileHud.modernWowPositions[id]
    end
    return mobileHud.positions[id]
  end
  return position
end

-- Each client clears only its own placements.
function U.ClearAllPositions()
  if not U.db then return end
  local prefix = U.MOBILE_POSITION_PREFIX
  local kept = {}
  local id, pos
  for id, pos in pairs(U.db.positions) do
    local mobileKey = string.sub(id, 1, string.len(prefix)) == prefix
    if (U.mobile and not mobileKey) or (not U.mobile and mobileKey) then
      kept[id] = pos
    end
  end
  U.db.positions = kept
end
