-- unrealUI :: modules/auras.lua
--
-- Buff and debuff icons around the player, target and party unit frames, each
-- with the radial wipe and countdown number the action bar uses, plus the
-- "Unit Frames" settings page that filters what they show.
--
-- Party members use two compact rows beside the frame: debuffs above buffs so
-- the actionable row always has the stable, more prominent position. Raid
-- auras, weapon enchants, and pfUI's whole buff/debuff module framework are not
-- reproduced here. The player frame carries both rows, laid out exactly like
-- the target frame's: buffs against the frame edge, debuffs stacked outside
-- them, so your own auras are readable without having to target yourself.
-- Hovering an icon shows the shared client GameTooltip (SetUnitBuff /
-- SetUnitDebuff), the same native widget xpbar.lua already owns for the rest
-- tooltip -- not a second private tooltip frame.
--
-- ---------------------------------------------------------------------------
-- The measured contract this file is built on
-- ---------------------------------------------------------------------------
--
-- knowledge.json / auras.unitbuff_unitdebuff_contract_unverified (PARTIAL,
-- RUNTIME_MEASURED, probe auras.* v1.10.0): on this client
--
--     UnitDebuff(unit, index) -> texture, count, debuffType
--
-- and nothing else. Three values, measured with a warlock Immolate live on the
-- target: texture="/Game/Interface/Icons/Spell_Fire_Immolation_TEX", count=1,
-- debuffType="Magic". There is no name, no duration, no timeLeft and no caster
-- return on this runtime -- that is true Vanilla 1.12 shape, not the extended
-- tuple pfUI's own code reads, which comes from its separate libdebuff
-- GameTooltip wrapper rather than from raw UnitDebuff. UnitBuff is the same
-- shape minus the dispel type.
--
-- Clients with the UnitAura port (knowledge.json / api.unitaura_unitaura_v1)
-- give the name in the same read, so no tooltip is scanned, and the player's
-- own auras on any unit carry the client's timer. Other players' auras still
-- use the reconstruction below; the 1.12 path remains the fallback.
--
-- Two consequences drive the design:
--
--   * Names come from a tooltip, not from the aura call. knowledge.json /
--     auras.no_native_debuff_expiry_time measured a GameTooltip-template
--     scanner armed with SetUnitDebuff("target", 1) returning TextLeft1
--     "Immolate" and TextRight1 "Magic" against a live DoT, so line 1 is the
--     name and the scan is the only way to get one.
--   * Timers come from one of two places, and which one depends entirely on
--     whose aura it is.
--
-- Timers, native path -- the player's own auras (the player row, and the target
-- row whenever the target is the player). GetPlayerBuff + GetPlayerBuffTimeLeft
-- is a real client-reported remaining time, and it is the only one that exists
-- anywhere on this runtime. See ReadPlayerAura for exactly what the probe
-- measured and what it could not.
--
-- Timers, reconstructed path -- everyone else. auras.no_native_debuff_expiry_time
-- is explicit that a target aura's expiry cannot be read here at all: the
-- tooltip has exactly two lines and carries no time. Its solution text said a
-- target timer "would require reproducing pfUI's whole duration-table +
-- combat-log-timestamp reconstruction ... out of scope unless explicitly
-- requested". It was explicitly requested. core/auradata.lua holds the duration
-- table; this file supplies the start stamp by watching the aura appear.
--
-- What the reconstructed path costs, stated plainly so its readout is not
-- mistaken for a client value:
--
--   * An aura already running when it is first seen -- anything on a mob you
--     have just targeted, or a buff a party member walked into range wearing --
--     gets no timer at all. Its start time is genuinely unknown, and stamping
--     it from the moment it was noticed would read as freshly applied: wrong
--     by up to a full duration, and wrong in the direction with no tell, since
--     a too-long timer just makes the icon vanish with time on the clock. pfUI
--     does stamp it; this does not. See `witnessed` in TrackAura and the slot
--     bookkeeping in RefreshRow for how "seen to land" is decided.
--   * An aura with no entry in the duration table gets no wipe and no number
--     either. The two silences are distinguishable in `/uui aura`, which
--     prints "not seen land" for the first and "none" for the second.
--   * Rank: the caster of another unit's aura is not recoverable, so the
--     duration is read at the highest rank the *player* knows (core/auradata.lua
--     / RANKED). pfUI passes rank as nil and always takes max rank; this is
--     right for the player's own casts and no worse than pfUI otherwise.
--
-- "/uui aura" prints which path each row took and, per aura, whether the name,
-- the table entry or the client time is the thing that came back empty.
--
-- The empty-index shape was measured too: an unused slot returns nil as its
-- first value (with 0 as the second), and the first probe run -- taken with no
-- debuff live -- returned nothing at all across 24 indices, confirming these
-- are read live per call and never latched from the aura event.
--
-- Other compatibility notes that shaped this file:
--
--   * events.json: UNIT_AURA is observed on this client, PLAYER_AURAS_CHANGED
--     was accepted but never seen firing. UNIT_AURA is therefore an
--     accelerator, and the shared polling tick is the mechanism -- the same
--     split modules/unitframes.lua uses for target-of-target.
--   * knowledge.json / scripts.child_onupdate_unreliable: no frame here owns an
--     OnUpdate. Refreshes run on U.RegisterUpdate.
--   * knowledge.json / cooldown.model_swipe_not_rendered (BROKEN): the native
--     Model/CooldownFrameTemplate swipe draws nothing here, which is why the
--     radial is U.CreateRadialWipe from core/style.lua -- the same one-texture
--     wipe the action buttons use, per the request that these icons match them.
--   * Icons accept hover only to populate the shared GameTooltip; they have no
--     click handler. Party icons sit wholly outside the unit button, so the
--     existing targeting/menu surface remains unchanged. The scanner below is
--     never shown and never owns the shared GameTooltip; its
--     create/SetOwner/populate/read sequence is the one the probe measured.
--   * knowledge.json / config.savedvariables_backslash_corruption: only
--     numbers and booleans are persisted. Neither icon paths nor aura names nor
--     timer stamps are stored -- every one of them is re-derived at runtime.

if not UnrealUI then return end -- mobile client: see core/init.lua
local U = UnrealUI
local M = U.media

local A = U.RegisterModule("auras")

-- ---------------------------------------------------------------------------
-- Settings
-- ---------------------------------------------------------------------------
local CONFIG = "auras"

local defaults = {
  -- Where auras are drawn. showOnPlayerFrame and showOnTargetFrame each gate
  -- that frame's two rows as a unit, so switching a display off and back on
  -- keeps whatever buff/debuff choice was made below it; they are also the one
  -- aura switch each frame's contextual mover panel carries
  -- (modules/unitframeconfig.lua). The client's own display near the minimap is
  -- not this module's frames and is stored by modules/buffframe.lua instead.
  showOnPlayerFrame = true,
  playerEnabled     = true,
  playerBuffEnabled = true,
  showOnTargetFrame = true,
  targetEnabled     = true,
  targetBuffEnabled = true,
  -- Target frame debuffs: only the ones the player cast (UnitAura caster).
  targetOnlyMine    = false,
  partyEnabled      = true,
  partyBuffEnabled  = true,
  -- Party aura icons, in percent of their built size (user request,
  -- 2026-10-26). The rows are children of the scaled party mover, so 120 is
  -- 20 % larger than the icon at the current mover scale.
  partyIconSize     = 100,
  showTimers        = true,
  belowFrame        = false,
  -- Mobile keeps its own copy, on by default (user request, 2026-12-03): the
  -- profile is shared with desktop, whose stored `belowFrame` must not decide
  -- it. MobileKey routes every read and write of `belowFrame` there.
  mobileBelowFrame  = true,
  size              = 24,
  perRow            = 8,
  maxIcons          = 16,
  -- Buffs get a tighter cap than debuffs: a raid boss can carry a dozen of
  -- them and they would push the debuffs -- the actionable half -- off screen.
  maxBuffs          = 8,
  spacing           = 2,
  -- Filters, keyed by the dispel school the client reports. "other" covers a
  -- nil debuffType, which is what physical effects (Rend, Sunder Armor,
  -- stuns) come back as. Buffs are unfiltered: the client reports no
  -- classification for them at all.
  showMagic         = true,
  showCurse         = true,
  showPoison        = true,
  showDisease       = true,
  showOther         = true,
}

-- U.ModuleConfig only fills a key in when its stored type differs from the
-- default's, so a numeric default that changes value (size 20 -> 24) never
-- reaches an account that already saved the old one. `size` has no settings-
-- page control, so nothing could have set it on purpose; a stale persisted 20
-- is corrected once and the flag stops this from re-running (and from ever
-- fighting an explicit change, if `size` gets a control later).
local function Config()
  local settings = U.ModuleConfig(CONFIG, defaults)
  if not settings.migratedSize24 then
    settings.migratedSize24 = true
    if settings.size == 20 then settings.size = defaults.size end
  end
  return settings
end

local function MobileKey(key)
  if U.mobile and key == "belowFrame" then return "mobileBelowFrame" end
  return key
end

function U.GetAuraSetting(key)
  key = MobileKey(key)
  local value = Config()[key]
  if value == nil then return defaults[key] end
  return value
end

-- The one write path for these settings. The Auras page and the contextual
-- panels beside the player and target movers (modules/unitframeconfig.lua) all
-- write here, so a value is stored, applied and re-read by the other views in
-- one place.
-- Only keys this module actually owns are accepted; the native display by the
-- minimap belongs to modules/buffframe.lua and has its own accessors.
function U.SetAuraSetting(key, value)
  key = MobileKey(key)
  if defaults[key] == nil then return false end
  Config()[key] = value
  U.ApplyAuras()
  -- The party HoT icons (modules/hots.lua IconSize) and the raid-style party
  -- column (modules/raidframes.lua partyGeo) share this size.
  if key == "partyIconSize" then
    if type(U.ApplyHotIndicators) == "function" then
      pcall(U.ApplyHotIndicators)
    end
    if type(U.ApplyRaidPartyStyle) == "function" then
      pcall(U.ApplyRaidPartyStyle)
    end
  end
  if type(U.RefreshUnitFrameSettingsViews) == "function" then
    U.RefreshUnitFrameSettingsViews()
  end
  return true
end

local PARTY_ICON_LIMITS = { min = 50, max = 200, step = 10 }

function U.AuraPartyIconSizeLimits()
  return PARTY_ICON_LIMITS.min, PARTY_ICON_LIMITS.max, PARTY_ICON_LIMITS.step
end

-- The party rows are the only rows drawn beside a frame (BuildRow `beside`).
local function PartyIconScale(row)
  if not row.beside then return 1 end
  local value = tonumber(U.GetAuraSetting("partyIconSize")) or 100
  if value < PARTY_ICON_LIMITS.min then value = PARTY_ICON_LIMITS.min end
  if value > PARTY_ICON_LIMITS.max then value = PARTY_ICON_LIMITS.max end
  return value / 100
end

-- ---------------------------------------------------------------------------
-- Debuff colours
--
-- The border carries the dispel school, which is the only classification the
-- client actually reports. These are the stock Vanilla DebuffTypeColor values;
-- they are hardcoded rather than read from the global because query_compat.py
-- has no record of DebuffTypeColor existing on this client, and a missing
-- global would leave every icon unbordered.
-- ---------------------------------------------------------------------------
local TYPE_COLOR = {
  Magic   = { 0.20, 0.60, 1.00, 1.00 },
  Curse   = { 0.60, 0.00, 1.00, 1.00 },
  Poison  = { 0.00, 0.60, 0.00, 1.00 },
  Disease = { 0.60, 0.40, 0.00, 1.00 },
}

-- Physical/unclassified effects. Kept distinct from M.color.border so an
-- unfiltered row still reads as "these are debuffs" at a glance.
local OTHER_COLOR = { 0.70, 0.15, 0.15, 1.00 }

-- Buffs carry no dispel school here, so they take the shared chrome outline.
-- That is also what separates the two rows visually: coloured edges are
-- debuffs, neutral edges are buffs.
local BUFF_COLOR = M.color.border

local FILTER_KEY = {
  Magic   = "showMagic",
  Curse   = "showCurse",
  Poison  = "showPoison",
  Disease = "showDisease",
}

local function TypeColor(debuffType)
  return TYPE_COLOR[debuffType] or OTHER_COLOR
end

local function PassesFilter(debuffType)
  local key = FILTER_KEY[debuffType] or "showOther"
  return U.GetAuraSetting(key) and true or false
end

-- Classic's client-art target frame draws its own auras, which this module
-- cannot filter, so the target frame switch is not offered there.
function U.TargetOnlyMineAvailable()
  if type(U.UnitFrameUsesClientArt) ~= "function" then return true end
  return not U.UnitFrameUsesClientArt("target")
end

-- Whether this debuff row is set to draw only the player's own debuffs: the
-- target nameplate and the target frame each have their own switch.
local function WantsOnlyMine(row)
  if not row.harmful or row.beside or row.unit ~= "target" then return false end
  if row.nameplate then
    return type(U.NameplateSetting) == "function" and
           U.NameplateSetting("onlyMyAuras") and true or false
  end
  return U.GetAuraSetting("targetOnlyMine") and true or false
end

-- The nameplate settings preview's placeholder debuffs
-- (U.RefreshNameplateAuraPreview): a stacked physical one and one per common
-- dispel school, so the colours and type filters all show. Literal icon
-- paths, as the /uui npcast preview already draws.
local previewAuras = {
  count = 0,
  list = {
    { texture = "Interface\\Icons\\Ability_Warrior_Sunder", count = 3,
      elapsed = 12, duration = 30 },
    { texture = "Interface\\Icons\\Spell_Shadow_CurseOfSargeras",
      type = "Curse", elapsed = 6, duration = 24, mine = true },
    { texture = "Interface\\Icons\\Spell_Nature_FaerieFire",
      type = "Magic", elapsed = 10, duration = 40 },
    { texture = "Interface\\Icons\\Ability_Hunter_Quickshot",
      type = "Poison", elapsed = 9, duration = 15, mine = true },
  },
}

-- ---------------------------------------------------------------------------
-- API access
--
-- Same defensive shape as modules/unitframes.lua: resolved once by name,
-- pcall'd on every call, and every value coerced. An unexpected return degrades
-- to "no aura here" instead of erroring.
--
-- The resolve is memoised because these calls run across both primary and
-- party rows; an uncached U.G per read is one extra pcall per index per pass.
-- ---------------------------------------------------------------------------
local resolved = {}

local function Fn(name)
  -- "/uui party test" fake party (modules/partytest.lua); nil in normal play.
  local override = U.gOverride
  if override and override[name] then return override[name] end
  local cached = resolved[name]
  if cached == nil then
    local value = U.G(name)
    cached = (type(value) == "function") and value or false
    resolved[name] = cached
  end
  return cached or nil
end

local function Call(name, a, b)
  local fn = Fn(name)
  if not fn then return nil end
  local ok, v1, v2, v3 = pcall(fn, a, b)
  if not ok then return nil end
  return v1, v2, v3
end

local function Now()
  return tonumber(Call("GetTime")) or 0
end

local function ReadDebuff(unit, index)
  local texture, count, debuffType = Call("UnitDebuff", unit, index)
  if type(texture) ~= "string" or texture == "" then return nil end

  return texture, tonumber(count) or 0,
         (type(debuffType) == "string" and debuffType ~= "") and debuffType or nil
end

-- UnitBuff is the same call one classification short: the client reports no
-- dispel school for a helpful aura, so the third value is never read.
local function ReadBuff(unit, index)
  local texture, count = Call("UnitBuff", unit, index)
  if type(texture) ~= "string" or texture == "" then return nil end

  return texture, tonumber(count) or 0, nil
end

-- With the UnitAura port (U.ReadUnitAura) the same slot also carries its name,
-- so no tooltip is armed, plus duration/expirationTime and whether the aura is
-- the player's own. Returns texture, count, debuffType, name, duration,
-- expirationTime, mine; the last four are nil on the 1.12 path. `ready` is
-- U.UnitAuraReady(), passed by a caller that reads a whole row.
local function ReadAura(unit, index, harmful, ready)
  if ready == nil then ready = U.UnitAuraReady() end
  if ready then
    local name, texture, count, debuffType, duration, expires, mine =
      U.ReadUnitAura(unit, index, harmful)
    if not name then return nil end
    return texture, count, harmful and debuffType or nil, name, duration,
           expires, mine
  end
  if harmful then return ReadDebuff(unit, index) end
  return ReadBuff(unit, index)
end

-- ---------------------------------------------------------------------------
-- The player's own auras, read natively
--
-- The one thing auras.no_native_debuff_expiry_time left open. Probe
-- auras.player_getplayerbuff_helpful_timers.v1 / _harmful_ (probeVersion
-- 1.12.0) measured, on this client:
--
--   * GetPlayerBuff, GetPlayerBuffTimeLeft, GetPlayerBuffTexture,
--     GetPlayerBuffDispelType and GetPlayerBuffApplications all exist and are
--     of type "function";
--   * GetPlayerBuff(index, filter) returns two numbers, and an empty slot
--     answers -1 -- captured at every index in both runs, which is what a run
--     with no aura on the player is supposed to look like;
--   * PLAYER_BUFF_START_ID is nil here, so the walk is 0-based. The probe used
--     base -1 with a 1-based loop, which is the same 0..n-1 sequence.
--
-- What the probe could NOT confirm is a live remaining time, because nothing
-- was up on the player when it ran. So this path is BEHAVIOR_PARTIALLY_TESTED:
-- every call is guarded, and a nil or zero time simply produces no timer,
-- exactly as an aura missing from the duration table does.
--
-- It matters because it is the only *client-reported* expiry available
-- anywhere on this runtime. Where it applies -- the player row, and the target
-- row whenever the target is the player -- the countdown is the client's own
-- number rather than a reconstruction.
-- ---------------------------------------------------------------------------
local playerBuffBase = nil

local function PlayerBuffBase()
  if playerBuffBase == nil then
    playerBuffBase = tonumber(U.G("PLAYER_BUFF_START_ID")) or 0
  end
  return playerBuffBase
end

-- Returns the same leading tuple as ReadAura, plus the client's remaining time
-- and the internal buffIndex (0-47), which is what tells two auras apart when
-- they share an icon -- see the native key in RefreshRow.
local function ReadPlayerAura(index, harmful)
  local get = Fn("GetPlayerBuff")
  if not get then return nil end

  local ok, buffIndex = pcall(get, PlayerBuffBase() + index - 1,
                              harmful and "HARMFUL" or "HELPFUL")
  buffIndex = ok and tonumber(buffIndex) or nil
  if not buffIndex or buffIndex <= -1 then return nil end

  local texture = Call("GetPlayerBuffTexture", buffIndex)
  if type(texture) ~= "string" or texture == "" then return nil end

  local dispel = Call("GetPlayerBuffDispelType", buffIndex)
  local timeLeft = tonumber(Call("GetPlayerBuffTimeLeft", buffIndex)) or 0

  return texture,
         tonumber(Call("GetPlayerBuffApplications", buffIndex)) or 0,
         (type(dispel) == "string" and dispel ~= "") and dispel or nil,
         timeLeft > 0 and timeLeft or nil,
         buffIndex
end

-- "player" is the player without asking; a target can be too. UnitIsUnit is
-- documented to match on the token string before any object lookup, so the
-- self-target case costs one call per row per tick.
local function IsPlayerUnit(unit)
  if unit == "player" then return true end

  local fn = Fn("UnitIsUnit")
  if not fn then return false end

  local ok, same = pcall(fn, unit, "player")
  return (ok and same and same ~= 0) and true or false
end

-- ---------------------------------------------------------------------------
-- Name scanner
--
-- The only way to learn what an aura is on this client. A private
-- GameTooltip-template frame is armed with SetUnitBuff/SetUnitDebuff and line 1
-- is read back off its own fontstring global -- exactly the sequence probe
-- auras.target_debuff_tooltip_name.v1 measured, including the single SetOwner
-- with ANCHOR_NONE that the probe set once and reused across four reads.
--
-- It is never shown, never anchored to the cursor and never the shared
-- GameTooltip, so nothing here can disturb the game's own tooltip.
-- ---------------------------------------------------------------------------
local SCANNER_NAME = "UnrealUIAuraScanner"

local scanner = nil
local scannerBuilt = false

local function Scanner()
  if scannerBuilt then return scanner end
  scannerBuilt = true

  scanner = U.CreateScannerTooltip(SCANNER_NAME, UIParent)
  if not scanner then
    U.Debug("aura name scanner unavailable; timers will be inactive")
    return nil
  end
  return scanner
end

local function ScanName(unit, index, harmful)
  local tip = Scanner()
  if not tip then return nil end

  local setter = harmful and tip.SetUnitDebuff or tip.SetUnitBuff
  if type(setter) ~= "function" then return nil end

  -- Armed before and hidden after every read: a shown scanner is drawn at the
  -- screen centre on this client (U.CreateScannerTooltip). Every step between
  -- is pcall'd, so the release below is reached on every path.
  U.ArmScannerTooltip(tip)
  local text = nil
  if pcall(setter, tip, unit, index) then
    -- The probe read this fontstring straight off _G. U.G prefers getglobal,
    -- and nothing has verified the two agree for a region a template created,
    -- so the measured path is tried first and U.G is the fallback.
    local global = SCANNER_NAME .. "TextLeft1"
    local line = nil
    if _G then line = _G[global] end
    if not line then line = U.G(global) end
    if line and type(line.GetText) == "function" then
      local ok, value = pcall(line.GetText, line)
      if ok and type(value) == "string" and value ~= "" then text = value end
    end
  end
  U.ReleaseScannerTooltip(tip)
  return text
end

-- ---------------------------------------------------------------------------
-- Aura tracking
--
-- What the client will not tell us: when an aura started. What it will: whether
-- the aura is there right now. So the start stamp is the first tick that saw
-- it, kept per unit and per aura name.
--
-- The unit key is name plus level, which is pfUI's own key
-- (libdebuff.objects[unit][unitlevel]) and the closest thing to an identity
-- this client offers -- there is no GUID in the Vanilla API shape. Keeping a
-- short history of keys rather than only the current target means switching
-- target and switching back keeps the timers running instead of restarting
-- them.
-- ---------------------------------------------------------------------------
local MAX_UNITS = 16

local units = {}      -- unit key -> { helpful = {}, harmful = {}, touched }
local unitCount = 0
local passCount = 0

local function PruneUnits()
  if unitCount <= MAX_UNITS then return end

  local oldestKey, oldestTouched = nil, nil
  local key, store
  for key, store in pairs(units) do
    if not oldestTouched or store.touched < oldestTouched then
      oldestKey, oldestTouched = key, store.touched
    end
  end

  if oldestKey then
    units[oldestKey] = nil
    unitCount = unitCount - 1
  end
end

local function UnitStore(unit)
  local name = Call("UnitName", unit)
  if type(name) ~= "string" or name == "" then return nil end

  local key = name .. "@" .. (tonumber(Call("UnitLevel", unit)) or 0)
  local store = units[key]
  if not store then
    -- Stamped before PruneUnits runs, not after: the prune compares every
    -- store's stamp and an unstamped one would be a nil in that comparison.
    store = { helpful = {}, harmful = {}, touched = Now() }
    units[key] = store
    unitCount = unitCount + 1
    PruneUnits()
    return units[key], key
  end

  store.touched = Now()
  return store, key
end

-- One aura, seen this pass. Returns the tracked entry, or nil when nothing is
-- known about it -- an unnamed aura, or one the duration table has no answer
-- for, is tracked as present but never gets a timer.
--
-- `key` is the aura name on the reconstructed path and the icon texture on the
-- native one, where no name is needed because the client supplies the time.
-- `timeLeft`, when present, is that client-reported remaining time and takes
-- over completely: the entry is rewritten from it on every scan, so the number
-- cannot drift.
--
-- `witnessed` is the difference between a timer and a guess.
--
-- The reconstruction has two unknowns: how long the aura runs, and when it
-- started. core/auradata.lua answers the first. Nothing answers the second --
-- this client reports no application time and no caster for another unit's
-- aura -- so the stamp is the first tick that saw it, and for an aura that was
-- already running when the row first looked, that stamp is simply wrong. A
-- party member buffed before they walked into range would read a full 30
-- minutes of Fortitude, and it would be wrong in the direction that has no
-- tell: too long, so the icon disappears with time still on the clock.
--
-- So an entry created for an aura that was already there gets no duration at
-- all, which is what RefreshTimer already treats as "draw no timer". It keeps
-- its icon and its stack count; it just does not claim to know an expiry. The
-- caller decides what witnessed means -- see the slot bookkeeping in
-- RefreshRow -- and the two ways an entry can earn a duration later are a
-- stack going up (a reapplication, seen happening) and the aura falling off
-- and coming back.
local function TrackAura(bucket, key, count, pass, timeLeft, witnessed, total)
  if not bucket or not key then return nil end

  local entry = bucket[key]
  local now = Now()

  if timeLeft then
    if not entry then
      entry = { count = count }
      bucket[key] = entry
    end

    -- The client gives remaining, not total, and the wipe needs a total. The
    -- largest remaining ever seen for this entry is that total: exact once the
    -- aura has been watched from its application, and merely "starts full" for
    -- one that was already running when the row first saw it. A refresh pushes
    -- the remaining back up and the total follows it. UnitAura's own duration
    -- (`total`) replaces that estimate when the client gave one.
    local duration = total or entry.duration or 0
    if timeLeft > duration then duration = timeLeft end

    entry.duration = duration
    entry.start = now - (duration - timeLeft)
    entry.count = count
    entry.native = true
    entry.seen = pass
    return entry
  end

  if not entry then
    -- blind: seen, tracked, drawn -- but with no honest start time, so no
    -- duration and therefore no radial and no countdown.
    entry = { start = now, count = count }
    if witnessed then
      entry.duration = U.AuraDuration(key)
    else
      entry.blind = true
    end
    bucket[key] = entry
  elseif count > entry.count then
    -- A stack going up is a reapplication. It is the only refresh signal this
    -- client gives, since neither the aura call nor the tooltip changes when a
    -- DoT is recast at the same stack size.
    --
    -- It is also the one thing that can rescue a blind entry: the stack went up
    -- while the row was watching, so this application's start time is known
    -- even though the first one never was.
    entry.count = count
    entry.start = now
    if entry.blind then
      entry.blind = nil
      entry.duration = U.AuraDuration(key)
    end
  elseif entry.duration and entry.start + entry.duration <= now then
    -- Still here after its duration ran out. Either it was recast (the common
    -- case, and invisible to us) or core/auradata.lua's number is wrong for
    -- this server. Restarting is right in the first case and self-correcting
    -- in neither -- so the timer loops rather than freezing at zero, and a
    -- duration that is wrong shows up as a timer that resets early.
    entry.start = now
    entry.count = count
  else
    entry.count = count
  end

  entry.seen = pass
  return entry
end

-- Anything not seen this pass has fallen off. Dropping it is what makes a
-- re-applied aura start from full instead of resuming a stale stamp.
local function PruneAuras(bucket, pass)
  local name, entry
  for name, entry in pairs(bucket) do
    if entry.seen ~= pass then bucket[name] = nil end
  end
end

-- ---------------------------------------------------------------------------
-- Icons
-- ---------------------------------------------------------------------------
-- How far to walk on a unit, and why the walk no longer stops early.
--
-- These lists are slot-indexed, not compacted. The client documents index as a
-- slot in a fixed range -- UnitDebuff "index is 1-based. Valid range is 1 ... 16"
-- and UnitBuff "1 ... 32" -- and documents an unused slot answering nil/0(/nil)
-- *at that slot*, which is the shape of a list that can carry holes rather than
-- one that ends at the first gap.
--
-- The previous walk stopped after two consecutive empty slots, on the
-- assumption that indices are contiguous. That assumption was never verified
-- (the probe only ever had one debuff live) and it silently dropped every aura
-- sitting behind a two-slot hole: reported in game as a debuff that
-- intermittently never appeared on the target frame at all, while the debuffs
-- ahead of it showed normally. UnrealPfUI, a working implementation on this
-- same client, scans both lists flat and never breaks on an empty slot
-- (api/unitframes.lua: "for i=1,16" for debuffs, "for i=1,32" for buffs) --
-- WORKING_SOURCE evidence per .claude/rules/unreal-pfui.md, not runtime
-- verification, but it is the only evidence either way and it agrees with the
-- documented slot ranges.
--
-- So the walk is flat now, bounded only by the documented slot count. The cost
-- is the empty slots it no longer skips: one pcall'd read each, at most 16 on a
-- debuff row and 32 on a buff row, which the primary rows pay 5 times a second
-- and the party rows once a second. Nothing else got more expensive -- the
-- tooltip name scan, the icon writes and the timer tick all still run only for
-- slots that actually hold an aura, and the party rows still stop as soon as
-- their six visible slots are full.
local MAX_DEBUFF_SLOTS = 16
local MAX_BUFF_SLOTS = 32

local function ScanLimit(harmful)
  return harmful and MAX_DEBUFF_SLOTS or MAX_BUFF_SLOTS
end

-- Party rows stay inside the member frame's 47-unit vertical footprint and
-- extend to its right, matching the requested at-a-glance layout without
-- covering the unit button. Six 18-unit icons plus the established 2-unit
-- spacing is compact enough to keep all four members readable as one block.
local PARTY_COUNT = 4
local PARTY_SIZE = 18
local PARTY_MAX = 6

-- The player's own row inside the party block. It is the one case where a row's
-- id, the unit token its icons are read from, and the unit-frame it hangs on
-- are three different strings: there is no party token for yourself, so the
-- auras come from "player" while the row rides the party block's player frame
-- (modules/unitframes.lua, U.PartyPlayerFrameId). The other four collapse all
-- three into "partyN".
local PARTY_PLAYER_ROW = "partyPlayer"

-- Gap between a row and whatever it sits against, on either side.
local ROW_GAP = 4

-- Horizontal party block: the depth and width of the two lines under a row, in
-- the row's units, for modules/unitframes.lua. Debuffs take the upper line.
function U.PartyAuraFootprint(anchor)
  local lines = 0
  if U.GetAuraSetting("partyBuffEnabled") then
    lines = 2
  elseif U.GetAuraSetting("partyEnabled") then
    lines = 1
  end
  if lines == 0 then return 0, 0 end
  local layout = anchor and anchor.uuiAuraLayout
  local size = PARTY_SIZE * PartyIconScale({ beside = true }) *
               (tonumber(layout and layout.iconScale) or 1)
  return ROW_GAP + lines * (size + 2), PARTY_MAX * (size + 2) - 2
end

-- Final requested Classic position after the 34 -> 24 -> 20 -> 17 tuning
-- sequence. Applied only to the direct player/target native-health-bar anchor.
local CLASSIC_TOP_OFFSET = 17

-- The countdown re-reads the clock this often. Matches modules/actionbar.lua's
-- CD_TICK so the tenths shown in the last five seconds actually count down;
-- the aura scan itself stays on the slower tick below.
local TIMER_TICK = 0.1
local timerRunning = false
local RefreshTimers

local function WakeTimers()
  if timerRunning then return end
  timerRunning = true
  U.RegisterUpdate("auras.timers", TIMER_TICK, RefreshTimers)
end

local rows = {}       -- row id -> row frame
local rowOrder = {}   -- stable iteration order for the timer tick

-- Work counters; see core/compat.lua's for why counting substitutes for timing
-- on this client.
local statRows, statScans, statApplied, statTextures, statNames = 0, 0, 0, 0, 0

function U.AuraStats()
  return {
    rowRefreshes = statRows,
    auraReads = statScans,
    iconsApplied = statApplied,
    texturesSet = statTextures,
    nameScans = statNames,
    trackedUnits = unitCount,
    -- Not work done, but the ceiling on how many auras can ever show a timer.
    durationTable = U.AuraDurationCount(),
  }
end

-- Aura timers stay smaller than action-bar countdowns so their icon art and
-- stack count remain readable. `large` is the mobile player and target rows:
-- half the icon, because 7-8 cannot be read on a phone (user report,
-- 2026-12-28).
local function TimerFontSize(size, large)
  local value = math.floor(size * (large and 0.5 or 0.25))
  local low, high = large and 10 or 7, large and 14 or 8
  if value < low then value = low end
  if value > high then value = high end
  return value
end

-- Shows the shared client GameTooltip for the aura currently in this icon's
-- slot (row.unit/row.harmful/icon.uuiIndex, kept current by RefreshRow).
--
-- No caster line: probe run targetcast (2026-08-22, behavior.json) measured
-- this client's SetUnitBuff/SetUnitDebuff tooltip at exactly 2 lines (name,
-- static description) with a live Power Word: Shield/Fortitude/Shadow Word:
-- Pain, matching true Vanilla 1.12 -- there is no "Cast By" line to show, on
-- this tooltip or the raw UnitBuff/UnitDebuff return. The only place a caster
-- name appears at all is inside periodic-damage combat-log chat text ("X
-- suffers N damage from your/Name's Spell"), and only for damage-over-time
-- debuffs -- plain buffs and instant debuffs carry no caster text anywhere.
-- Reconstructing that (pfUI libdebuff-style chat parsing) was deliberately
-- not built: partial DoT-only coverage for real parsing fragility, by
-- request.
local function ShowIconTooltip(row, icon)
  local index = icon.uuiIndex
  if not index then return end

  local tooltip = U.G("GameTooltip")
  if not tooltip then return end

  pcall(tooltip.SetOwner, tooltip, icon, "ANCHOR_RIGHT")
  local setter = row.harmful and tooltip.SetUnitDebuff or tooltip.SetUnitBuff
  if type(setter) ~= "function" or not pcall(setter, tooltip, row.unit, index) then
    pcall(tooltip.Hide, tooltip)
    return
  end
  pcall(tooltip.Show, tooltip)
end

local function HideIconTooltip()
  local tooltip = U.G("GameTooltip")
  if tooltip then pcall(tooltip.Hide, tooltip) end
end

local function CreateIcon(row, index)
  local size = U.GetAuraSetting("size")

  local icon = CreateFrame("Frame", "UnrealUIAura" .. row.id .. index, row)
  icon:SetWidth(size)
  icon:SetHeight(size)
  -- Party rows, and the mobile pet row, write no number inside the icon.
  icon.uuiRadialOnly = row.radialOnly
  icon.uuiLargeTimer = U.mobile and not row.nameplate
  icon.nativeAuraChrome = row.nativeAuraChrome
  icon.modernWowAuraChrome = row.modernWowAuraChrome

  -- Classic's native target auras show the icon's full artwork instead of
  -- UnrealUI's cropped texture and flat outline. Debuffs additionally carry
  -- the client's dispel-coloured overlay. Mirror both treatments on the
  -- standalone player and target rows; every non-native frame keeps
  -- UnrealUI's chrome.
  -- The timer remains on the raised inset child below, so the radial wipe
  -- covers the icon artwork without painting over the native border.
  if row.nativeAuraChrome then
    if row.harmful then
      local border = icon:CreateTexture(nil, "OVERLAY")
      border:SetTexture("Interface\\Buttons\\UI-Debuff-Overlays")
      border:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
      border:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
      border:SetTexCoord(0.296875, 0.5703125, 0, 0.515625)
      icon.nativeBorder = border
    end
  elseif not row.modernWowAuraChrome then
    U.CreateBackdrop(icon, {})
  end

  -- scripts.handler_arguments_direct: handlers close over `row`/`icon` instead
  -- of reading `this`, matching modules/actionbar.lua's button tooltip wiring.
  pcall(icon.EnableMouse, icon, true)
  icon:SetScript("OnEnter", function() ShowIconTooltip(row, icon) end)
  icon:SetScript("OnLeave", function() HideIconTooltip() end)

  local texture = icon:CreateTexture(nil, "ARTWORK")
  if row.nativeAuraChrome then
    texture:SetAllPoints(icon)
  elseif row.modernWowAuraChrome then
    texture:SetAllPoints(icon)
    local crop = M.modernWow.nameplateAura.iconCrop
    pcall(texture.SetTexCoord, texture, crop, 1 - crop, crop, 1 - crop)
  else
    texture:SetPoint("TOPLEFT", icon, "TOPLEFT", 1, -1)
    texture:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -1, 1)
    -- Trims the stock icon border the same way modules/actionbar.lua does, so
    -- the UnrealUI outline is the only edge on screen.
    pcall(texture.SetTexCoord, texture, 0.08, 0.92, 0.08, 0.92)
  end
  icon.texture = texture

  -- A raised child inset one unit, so the wipe covers the artwork but never the
  -- outline. It exists for the same reason modules/actionbar.lua's textLayer
  -- does: regions on the icon's own OVERLAY layer would be drawn underneath a
  -- wipe that has to sit above the artwork, and a higher frame level is the
  -- only ordering this client guarantees between the two.
  local overlay = CreateFrame("Frame", nil, icon)
  if row.modernWowAuraChrome then
    overlay:SetAllPoints(icon)
  else
    overlay:SetPoint("TOPLEFT", icon, "TOPLEFT", 1, -1)
    overlay:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -1, 1)
  end
  local levelOk, level = pcall(icon.GetFrameLevel, icon)
  if levelOk and tonumber(level) then
    pcall(overlay.SetFrameLevel, overlay, level + 5)
  end
  icon.overlay = overlay

  -- The same radial the action buttons use. BACKGROUND within the
  -- raised frame keeps the number and the stack count on top of it.
  icon.wipe = U.CreateRadialWipe(overlay, {
    size = row.modernWowAuraChrome and size or size - 2,
  })

  if row.modernWowAuraChrome then
    local art = M.modernWow.nameplateAura
    local cell = art.overlay
    local inset = art.overlayInset
    local chrome = overlay:CreateTexture(nil, "OVERLAY")
    chrome:SetTexture(art.texture)
    chrome:SetTexCoord(cell[1] / art.sheet[1], cell[3] / art.sheet[1],
                       cell[2] / art.sheet[2], cell[4] / art.sheet[2])
    chrome:SetPoint("TOPLEFT", overlay, "TOPLEFT", inset.left, inset.top)
    chrome:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT",
                    inset.right, inset.bottom)
    icon.modernWowChrome = chrome
  end

  icon.timer = U.CreateLabel(overlay, {
    size = TimerFontSize(size, icon.uuiLargeTimer),
    color = M.cooldownText.normal,
    inherits = "GameFontNormal",
  })
  if icon.timer then
    U.SetFont(icon.timer, TimerFontSize(size, icon.uuiLargeTimer), "OUTLINE", "unitframe", true,
              true)
    U.ClearTextShadow(icon.timer)
    -- Nudged down half a unit by request, off the icon's true centre.
    icon.timer:SetPoint("CENTER", overlay, "CENTER", 0, -0.5)
    icon.timer:Hide()
  end

  -- fonts.stretched_justification_ignored: anchored to the one corner it
  -- belongs in rather than stretched across the icon.
  icon.count = U.CreateLabel(overlay, {
    size = M.fontSize.small,
    color = M.color.text,
    inherits = "GameFontNormalSmall",
  })
  if icon.count then
    if row.modernWowAuraChrome then
      icon.count:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", 3, -2)
    else
      icon.count:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", 0, 0)
    end
  end

  icon:Hide()
  row.icons[index] = icon
  return icon
end

-- Anchors `frame` by one point, only when that point differs from the last one
-- given here: a refresh re-derives the same place several times a second, and
-- moving a row makes the client lay out every icon below it again. Rows, icons
-- and sample cells are anchored nowhere else.
local function AnchorAt(frame, point, relative, relativePoint, x, y)
  if frame.uuiAtX == x and frame.uuiAtY == y and
     frame.uuiAtPoint == point and frame.uuiAtFrame == relative and
     frame.uuiAtTo == relativePoint then return end
  frame.uuiAtPoint = nil
  frame:ClearAllPoints()
  frame:SetPoint(point, relative, relativePoint, x, y)
  frame.uuiAtX, frame.uuiAtY = x, y
  frame.uuiAtFrame, frame.uuiAtTo = relative, relativePoint
  frame.uuiAtPoint = point
end

-- Places one icon in the grid. The near row always sits against the frame
-- edge closest to it (top edge when shown above, bottom edge when shown
-- below) and further rows stack away from the frame, so that edge stays put
-- no matter how many auras are up.
local function PlaceIcon(row, icon, slot, size, spacing, perRow, below)
  if row.beside then
    AnchorAt(icon, "LEFT", row, "LEFT", (slot - 1) * (size + spacing), 0)
    return
  end

  local column = math.mod(slot - 1, perRow)
  local line = math.floor((slot - 1) / perRow)

  -- Nameplate rows grow away from the bar, from the chosen corner inward.
  if row.nameplate then
    local corner = row.nameplateCorner or "TOPLEFT"
    local right = corner == "TOPRIGHT" or corner == "BOTTOMRIGHT"
    local bottom = corner == "BOTTOMLEFT" or corner == "BOTTOMRIGHT"
    local x = column * (size + spacing)
    local y = line * (size + spacing)
    if bottom then
      if right then
        AnchorAt(icon, "TOPRIGHT", row, "TOPRIGHT", -x, -y)
      else
        AnchorAt(icon, "TOPLEFT", row, "TOPLEFT", x, -y)
      end
    elseif right then
      AnchorAt(icon, "BOTTOMRIGHT", row, "BOTTOMRIGHT", -x, y)
    else
      AnchorAt(icon, "BOTTOMLEFT", row, "BOTTOMLEFT", x, y)
    end
    return
  end

  if below then
    AnchorAt(icon, "TOPLEFT", row, "TOPLEFT",
             column * (size + spacing), -line * (size + spacing))
  else
    AnchorAt(icon, "BOTTOMLEFT", row, "BOTTOMLEFT",
             column * (size + spacing), line * (size + spacing))
  end
end

-- Whether `frame` (the target-of-target) actually sits right under `anchor`
-- (the target), overlapping it sideways. Only then does the below-frame row
-- clear it; a target-of-target moved elsewhere took the target's auras with
-- it (user report 2026-12-07, mobile Modern: auras under the top-centre
-- target-of-target). Compared in screen space; an unreadable rect says no.
local DOCK_REACH = 40

local function DockedBelow(frame, anchor)
  local ok, fl, fr, ft, fs, al, ar, ab, as = pcall(function()
    return frame:GetLeft(), frame:GetRight(), frame:GetTop(),
           frame:GetEffectiveScale(), anchor:GetLeft(), anchor:GetRight(),
           anchor:GetBottom(), anchor:GetEffectiveScale()
  end)
  if not ok or not tonumber(fl) or not tonumber(fr) or not tonumber(ft) or
     not tonumber(fs) or not tonumber(al) or not tonumber(ar) or
     not tonumber(ab) or not tonumber(as) then
    return false
  end
  local top, bottom = ft * fs, ab * as
  if top > bottom + 2 * as or top < bottom - DOCK_REACH * as then
    return false
  end
  return fl * fs < ar * as and fr * fs > al * as
end

-- Anchors the row itself to the frame edge matching the current position
-- setting, `offset` units further out. Re-run every refresh (AnchorAt writes
-- only a place that changed) so a mid-session setting change takes effect
-- without a reload.
--
-- The offset is how the target's two rows stack: buffs take the edge, debuffs
-- are pushed out past whatever height the buffs ended up needing. Anchoring
-- the debuff row to the buff row instead would leave it reading a stale height
-- on the pass where the buff row is empty and hidden.
local function PositionRow(row, below, offset)
  offset = offset or 0

  -- Nameplate rows ride the plate's health bar at the chosen corner, `auraGap`
  -- units from the bar edge (the build-time offset when the setting is absent).
  if row.nameplate then
    local setting = type(U.NameplateSetting) == "function" and
                    U.NameplateSetting or nil
    local corner = setting and setting("auraPosition") or "TOPLEFT"
    if corner ~= "TOPLEFT" and corner ~= "TOPRIGHT" and
       corner ~= "BOTTOMLEFT" and corner ~= "BOTTOMRIGHT" then
      corner = "TOPLEFT"
    end
    row.nameplateCorner = corner
    local right = corner == "TOPRIGHT" or corner == "BOTTOMRIGHT"
    local gap = setting and tonumber(setting("auraGap")) or nil
    local distance = (gap or row.anchorOffsetY or 0) + offset
    if corner == "BOTTOMLEFT" or corner == "BOTTOMRIGHT" then
      AnchorAt(row, right and "TOPRIGHT" or "TOPLEFT", row.anchor,
               right and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, -distance)
    else
      AnchorAt(row, right and "BOTTOMRIGHT" or "BOTTOMLEFT", row.anchor,
               right and "TOPRIGHT" or "TOPLEFT", 0, distance)
    end
    return
  end

  -- Controlled Classic bisect: attach only the above-frame player/target rows
  -- to the named native health bar. The previous version cleared and rewrote
  -- this point on every aura refresh and also polled the native child for its
  -- width. This version resolves no native object until the point actually
  -- changes, writes it once per stacking offset, and retains only its name.
  if not row.beside and not below then
    local nativeName = row.anchor and row.anchor.uuiAuraTopAnchorName
    local y = ROW_GAP + CLASSIC_TOP_OFFSET + offset
    if type(nativeName) == "string" then
      if row.uuiClassicAnchorName == nativeName and
         row.uuiClassicAnchorY == y then
        return
      end

      local native = U.G(nativeName)
      if native and type(row.SetPoint) == "function" then
        row.uuiAtPoint = nil   -- not placed by AnchorAt
        row:ClearAllPoints()
        local ok = pcall(row.SetPoint, row, "BOTTOMLEFT", native,
                         "TOPLEFT", 0, y)
        if ok then
          row.uuiClassicAnchorName = nativeName
          row.uuiClassicAnchorY = y
          return
        end
      end
    end
  end

  row.uuiClassicAnchorName = nil
  row.uuiClassicAnchorY = nil
  if row.beside and type(U.PartyHorizontal) == "function" and
     U.PartyHorizontal() then
    -- A neighbour stands beside the frame, so the two lines go under it.
    local layout = row.anchor.uuiAuraLayout
    local line = (row.size or PARTY_SIZE) * PartyIconScale(row) *
                 (tonumber(layout and layout.iconScale) or 1) + 2
    AnchorAt(row, "TOPLEFT", row.anchor, "BOTTOMLEFT", 0,
             -(ROW_GAP + (tonumber(row.anchor.uuiAuraBottomOffset) or 0) +
               (row.harmful and 0 or line)))
    return
  end
  if row.beside then
    local rightOffset = tonumber(row.anchor.uuiAuraRightOffset) or 0
    -- The two lines' offsets grow with the icons so they never overlap.
    AnchorAt(row, "LEFT", row.anchor, "RIGHT", ROW_GAP + rightOffset,
             (row.besideY or 0) * PartyIconScale(row))
    return
  end

  if below then
    -- A theme that publishes its own below-frame position wins outright, and
    -- the target-of-target frame is never consulted: a row anchored under that
    -- frame reads as the target-of-target's own auras and drifts away from the
    -- frame the auras actually describe. Whether the target draws auras at all
    -- is the mover panel's showOnTargetFrame switch
    -- (modules/unitframeconfig.lua), never the presence of a
    -- target-of-target.
    --
    -- The below-frame left edge, when the theme publishes one: it carries this
    -- position's own horizontal shift, which the above-frame `left` must not
    -- pick up. A layout with only `left` behaves exactly as before.
    local layout = row.anchor.uuiAuraLayout
    local leftOffset = tonumber(layout and
                                (layout.belowLeft or layout.left)) or 0
    local belowTop = tonumber(layout and layout.belowTop)
    if belowTop then
      AnchorAt(row, "TOPLEFT", row.anchor, "TOPLEFT", leftOffset,
               belowTop - offset)
    else
      -- An undressed theme publishes no position, so `modern` and
      -- `classic-wow` keep the original target-of-target clearance rather than
      -- landing the row on the frame docked at the target's bottom edge. Both
      -- themes are frozen; only the dressed path above changed.
      local anchor = row.belowAnchor
      if not anchor or not anchor:IsShown() or
         not DockedBelow(anchor, row.anchor) then
        anchor = row.anchor
      end
      local bottomOffset = tonumber(anchor.uuiAuraBottomOffset) or 0
      AnchorAt(row, "TOPLEFT", anchor, "BOTTOMLEFT", leftOffset,
               -(ROW_GAP + offset + bottomOffset))
    end
  else
    local topOffset = tonumber(row.anchor.uuiAuraTopOffset) or 0
    -- Rogue and Cat Form druid frames carry the combo strip on the very edge
    -- this row anchors to. modules/unitframes.lua publishes the strip's height
    -- on whichever frame currently holds it, and clears it again when the
    -- strip is hidden, so the row lifts clear of the pips only while they are
    -- actually there.
    local comboOffset = tonumber(row.anchor.uuiAuraComboOffset) or 0
    local leftOffset = tonumber(row.anchor.uuiAuraLayout and
                                row.anchor.uuiAuraLayout.left) or 0
    local y = tonumber(row.anchor.uuiAuraLayout and
                       row.anchor.uuiAuraLayout.top)
    if not y then y = ROW_GAP + topOffset end
    AnchorAt(row, "BOTTOMLEFT", row.anchor, "TOPLEFT", leftOffset,
             y + offset + comboOffset)
  end
end

-- ---------------------------------------------------------------------------
-- Timer readout
--
-- Split from the aura scan the way modules/actionbar.lua splits
-- RefreshCooldownText from UpdateCooldown: this runs at TIMER_TICK and touches
-- no client API beyond the clock, while the scan below runs at the slower tick
-- and does all the reading.
-- ---------------------------------------------------------------------------
local function HideTimerText(icon)
  if icon.timer and icon.uuiTimerShown then
    icon.uuiTimerShown = false
    icon.uuiTimerText = nil
    icon.uuiTimerTier = nil
    icon.timer:SetText("")
    icon.timer:Hide()
  end
end

local function HideTimer(icon)
  U.HideRadialWipe(icon.wipe)
  HideTimerText(icon)
end

-- `enabled` is passed in rather than read here: this runs once per shown icon
-- at TIMER_TICK, and U.ModuleConfig walks the whole defaults table on every
-- read, so the one lookup belongs at the top of the sweep.
local function RefreshTimer(icon, now, enabled)
  local entry = icon.uuiEntry
  if not enabled or not entry or not entry.duration then
    HideTimer(icon)
    return
  end

  local elapsed = now - entry.start
  local remaining = entry.duration - elapsed
  if remaining <= 0 then
    -- The scan tick restamps a still-present aura; until it does, drawing an
    -- empty wipe is better than drawing a negative number.
    HideTimer(icon)
    return
  end

  U.SetRadialWipeProgress(icon.wipe, elapsed / entry.duration)

  -- Compact party icons, and the mobile pet row, use the radial as their only
  -- duration indicator. This keeps the artwork readable while preserving the
  -- useful expiry motion.
  if icon.uuiRadialOnly then
    HideTimerText(icon)
    return true
  end

  if not icon.timer then return true end

  local text, tier = U.FormatTimeShort(remaining)
  if icon.uuiTimerText ~= text then
    icon.uuiTimerText = text
    icon.timer:SetText(text)
  end
  if icon.uuiTimerTier ~= tier then
    icon.uuiTimerTier = tier
    pcall(icon.timer.SetTextColor, icon.timer, M.Unpack(M.color.text))
  end
  if not icon.uuiTimerShown then
    icon.uuiTimerShown = true
    icon.timer:Show()
  end
  return true
end

-- Everything in ApplyIcon is written only when the value it writes actually
-- changed. Recurring refreshes re-derive the same tuple from the client, so
-- without these guards a live aura repeatedly re-issued its own icon path to
-- SetTexture for as long as it was up. On this
-- client an icon path is a UAsset reference ("/Game/Interface/Icons/..._TEX",
-- measured in auras.unitbuff_unitdebuff_contract_unverified), not a loose BLP,
-- so how a repeated set is handled is the renderer's business rather than
-- something this addon can assume is free -- and it never had to ask.
--
-- It matters most on target change: only the icons whose aura genuinely
-- differs from the previous target's now touch a texture at all.
local function ApplyIcon(icon, texture, count, borderColor, size, entry, now, timers)
  statApplied = statApplied + 1
  if icon.uuiSize ~= size then
    icon.uuiSize = size
    icon:SetWidth(size)
    icon:SetHeight(size)
    U.SizeRadialWipe(icon.wipe,
                     icon.modernWowAuraChrome and size or size - 2)
    if icon.timer then
      U.SetFont(icon.timer, TimerFontSize(size, icon.uuiLargeTimer), "OUTLINE", "unitframe", true,
                true)
      U.ClearTextShadow(icon.timer)
    end
  end

  if icon.uuiTexture ~= texture then
    icon.uuiTexture = texture
    statTextures = statTextures + 1
    pcall(icon.texture.SetTexture, icon.texture, texture)
  end

  -- The colour table is the cache key, not the aura type: TypeColor already
  -- collapses every unclassified debuff onto one table and buffs onto another,
  -- so identity is enough and a nil debuffType needs no sentinel of its own.
  if icon.uuiBorder ~= borderColor then
    icon.uuiBorder = borderColor
    if icon.nativeBorder then
      U.SetColor(icon.nativeBorder, M.Unpack(borderColor))
    elseif not icon.nativeAuraChrome and not icon.modernWowAuraChrome then
      U.SetBorderColor(icon, M.Unpack(borderColor))
    end
  end

  -- A stack of 1 is the normal case and the number would just be noise.
  if icon.count then
    local text = (count and count > 1) and tostring(count) or ""
    if icon.uuiCount ~= text then
      icon.uuiCount = text
      icon.count:SetText(text)
      if text == "" then icon.count:Hide() else icon.count:Show() end
    end
  end

  icon.uuiEntry = entry
  if RefreshTimer(icon, now, timers) then WakeTimers() end

  if not icon.uuiShown then
    icon.uuiShown = true
    icon:Show()
  end
end

-- Paired with the guard above: a hidden icon must forget it is shown, or the
-- next aura to land in that slot would be left invisible.
local function HideIcon(icon)
  if not icon.uuiShown then return end
  icon.uuiShown = false
  icon.uuiEntry = nil
  icon.uuiIndex = nil
  HideTimer(icon)
  icon:Hide()
end

-- ---------------------------------------------------------------------------
-- Refresh
-- ---------------------------------------------------------------------------
local function RowEnabled(row)
  if row.active ~= nil and not row.active then return false end
  -- Classic WoW: the client's own target frame draws the target's auras,
  -- and those can never be hidden safely (modules/unitframes.lua, stock
  -- aura suppression). The target frame's row stands down so each aura
  -- shows once (user report 2026-12-07: auras drawn twice). The settings
  -- preview stands in for the client's auras there, so it keeps its row
  -- (user report 2026-12-07: no auras in the Classic preview).
  if row.unit == "target" and not row.nameplate and not row.preview and
     type(U.UnitFrameUsesClientArt) == "function" and
     U.UnitFrameUsesClientArt("target") then
    return false
  end
  -- The location switch wins over the per-type one, so an off display stays
  -- off whatever the buff/debuff checkboxes under it say.
  if row.master and not U.GetAuraSetting(row.master) then return false end
  if not row.setting then return true end
  return U.GetAuraSetting(row.setting) and true or false
end

local function UnitExists(unit)
  local value = Call("UnitExists", unit)
  return (value and value ~= 0) and true or false
end

-- A party token continues to exist when its character is too far away for the
-- client to provide live unit-object data. The shared U.UnitObjectVisible
-- guard now serves both these aura rows and party-frame colours. Unknown
-- visibility still leaves rows available, matching the previous local guard.

-- The name behind one index, cached against the texture that was in that slot
-- when it was last scanned. Without the cache this would arm and read a tooltip
-- for every aura on every unit five times a second; with it, a steady row scans
-- nothing at all.
local function AuraName(row, index, texture)
  local cached = row.names[index]
  if cached and cached.texture == texture then return cached.name end

  statNames = statNames + 1
  local name = ScanName(row.unit, index, row.harmful)
  row.names[index] = { texture = texture, name = name }
  return name
end

-- The rows' tracking without the drawing, for a caller with its own target
-- debuff icons (mobile/nameplateparts.lua). Fills state.entry[slot] (tracked
-- entry; no duration = no timer) and state.mine[slot]. `state` is the caller's
-- table, kept between calls: "saw it land" is judged against it.
function U.TrackTargetDebuffs(state)
  if not state.slotTex then
    state.slotTex, state.names, state.entry, state.mine = {}, {}, {}, {}
    state.unit, state.harmful = "target", true
  end

  local now = Now()
  local store, storeKey = UnitStore("target")
  local bucket = store and store.harmful
  -- A new unit, or a gap in the calls, breaks continuity (BreakContinuity).
  local continuous = storeKey ~= nil and state.primedKey == storeKey and
                     now - state.at <= 1
  if state.primedKey ~= storeKey then state.names = {} end
  local prevDepth = continuous and state.scanDepth or 0
  state.primedKey, state.at, state.scanDepth = storeKey, now, MAX_DEBUFF_SLOTS

  passCount = passCount + 1
  local pass = passCount
  local ready = U.UnitAuraReady()
  local i
  for i = 1, MAX_DEBUFF_SLOTS do
    local texture, count, _, name, duration, expires, mine =
      ReadAura("target", i, true, ready)
    local witnessed = continuous and i <= prevDepth and
                      state.slotTex[i] ~= texture
    state.slotTex[i] = texture
    local entry = nil
    if texture then
      local timeLeft = nil
      if mine then timeLeft = U.UnitAuraTimeLeft(duration, expires, now) end
      local key
      if name then
        key = mine and (name .. "@player") or name
      else
        key = AuraName(state, i, texture)
      end
      entry = TrackAura(bucket, key, count, pass, timeLeft, witnessed,
                        timeLeft and duration or nil)
    end
    state.entry[i], state.mine[i] = entry, mine
  end
  if bucket then PruneAuras(bucket, pass) end
end

-- Draws one row and returns the height it used, which is what the row stacked
-- outside it is offset by. A hidden row returns 0.
-- Party buff rows sit beside the frame; modules/hots.lua draws the player's own
-- HoTs and Power Word: Shield inside it. Requested: never both.
--
-- Only rows drawn beside a party frame defer, which now includes the player's
-- own row in the party block: modules/hots.lua draws there too, so the aura and
-- the indicator would otherwise both appear. The standalone player and target
-- rows have no indicator to duplicate, so suppressing there would hide an aura
-- outright instead of relocating it -- which is also why the test is `beside`
-- and not the unit token.
local function HotIndicatorOwns(row, texture)
  if row.harmful or not row.beside then return false end
  if type(U.HotIndicatorOwnsTexture) ~= "function" then return false end
  local ok, owned = pcall(U.HotIndicatorOwnsTexture, texture)
  return ok and owned and true or false
end

-- A row that stops scanning stops being able to tell a new aura from an old
-- one, so every path that skips a pass drops the row's continuity and the next
-- successful pass treats what it finds as already-running. Cheaper than it
-- looks: it costs a timer only on auras that were up across the gap.
local function BreakContinuity(row)
  if not row then return end
  row.primedKey = nil
  row.scanDepth = nil
end

-- Resolves the grid once per refresh. A dressed theme may publish a bounded
-- addon-owned layout on the unit frame; modern-wow uses that seam to scale the
-- icons and keep primary rows within the art's bar opening. Other themes have
-- no layout table and therefore retain the existing settings unchanged.
local function RowGeometry(row)
  local size = (row.size or U.GetAuraSetting("size")) * PartyIconScale(row)
  local spacing = row.spacing or U.GetAuraSetting("spacing")
  local perRow = row.perRow or U.GetAuraSetting("perRow")
  local layout = row.anchor and row.anchor.uuiAuraLayout

  if layout then
    local scale = tonumber(layout.iconScale)
    if scale and scale > 0 then size = size * scale end

    local width = not row.beside and tonumber(layout.width) or nil
    if width and width > 0 then
      perRow = math.floor((width + spacing) / (size + spacing))
      if perRow < 1 then perRow = 1 end
    end
  end

  return size, spacing, perRow
end

-- ---------------------------------------------------------------------------
-- Empty-row sample (edit mode only)
--
-- A row with nothing to draw hides itself, so a unit frame placed in Move UI
-- gives no sign of where its auras will appear or which way they will grow --
-- and that is exactly the frame whose spacing the player is trying to judge.
-- While edit mode is showing that frame's anchor, an empty row draws
-- placeholder cells instead of hiding. Nothing here runs while the UI is
-- locked.
--
-- The square is core/moversample.lua's shared primitive; the geometry is this
-- module's, because a row's position, size, spacing and stacking direction
-- come out of PositionRow/PlaceIcon and nothing outside this file can
-- reproduce them. That is why the aura sample is registered as an `apply`
-- rather than as `cells`.
-- ---------------------------------------------------------------------------
local SAMPLE_COUNT = 3

-- Asked of the ROW rather than of its unit token: the party block's player row
-- reads "player" auras but belongs to the party mover, so the token alone would
-- send its sample to the standalone player frame.
local function SampleMoverId(row)
  if not row.beside and (row.unit == "player" or row.unit == "target") then
    return "unitframes." .. row.unit
  end
  -- Every party row rides the one party-block anchor, the same way its frame
  -- does. modules/unitframes.lua already shows empty party shells while the UI
  -- is unlocked, so a sample beside one is standing next to a real rectangle.
  return "unitframes.party"
end

local function SampleWanted(row)
  if row.noSample then return false end
  if type(U.MoverSampleShown) ~= "function" then return false end
  if type(U.CreateMoverSampleCell) ~= "function" then return false end
  return U.MoverSampleShown(SampleMoverId(row)) and true or false
end

local function HideSample(row)
  if not row.sample then return end
  local i
  for i = 1, table.getn(row.sample) do row.sample[i]:Hide() end
end

-- The one place an empty row is taken down, so the caller never has to decide
-- between hiding and sampling. Returns the height the row now occupies, which
-- is what stacks the second row clear of it -- a sampled buff row pushes the
-- debuff row out exactly as a real one does.
local function ShowSample(row, offset)
  if not SampleWanted(row) then
    HideSample(row)
    row:Hide()
    return 0
  end

  local size, spacing, perRow = RowGeometry(row)
  local below = not row.nameplate and not row.beside and
                U.GetAuraSetting("belowFrame")
  local maxIcons = row.maxIcons or
                   U.GetAuraSetting(row.harmful and "maxIcons" or "maxBuffs")

  local count = SAMPLE_COUNT
  if count > maxIcons then count = maxIcons end
  if count > perRow then count = perRow end
  if count < 1 then
    HideSample(row)
    row:Hide()
    return 0
  end

  PositionRow(row, below, offset)

  row.sample = row.sample or {}
  local i
  for i = 1, count do
    local cell = row.sample[i] or U.CreateMoverSampleCell(row)
    if not cell then
      HideSample(row)
      row:Hide()
      return 0
    end
    row.sample[i] = cell
    cell:SetWidth(size)
    cell:SetHeight(size)
    PlaceIcon(row, cell, i, size, spacing, perRow, below)
    cell:Show()
  end
  for i = count + 1, table.getn(row.sample) do row.sample[i]:Hide() end

  local height = size + spacing
  row:SetWidth(count * (size + spacing))
  row:SetHeight(height)
  row:Show()
  return height
end

local function RefreshRow(row, offset)
  statRows = statRows + 1
  if not row then return 0 end
  if U.PerfDisabled and U.PerfDisabled("auras") then
    BreakContinuity(row)
    return 0
  end

  local i
  -- A row switched off by its setting stays off in edit mode too: the sample
  -- is a preview of what will be drawn, and this row will not be.
  if not RowEnabled(row) then
    for i = 1, table.getn(row.icons) do HideIcon(row.icons[i]) end
    HideSample(row)
    row:Hide()
    BreakContinuity(row)
    return 0
  end

  -- Nothing to read: no unit in the slot, or a party unit the client is not
  -- drawing. There is still an anchor to place, so this goes through the
  -- sample path rather than hiding outright.
  if not UnitExists(row.unit) or
     (row.beside and U.UnitObjectVisible(row.unit) == false) then
    for i = 1, table.getn(row.icons) do HideIcon(row.icons[i]) end
    BreakContinuity(row)
    return ShowSample(row, offset)
  end

  local size, spacing, perRow = RowGeometry(row)
  local maxIcons = row.maxIcons or
                   U.GetAuraSetting(row.harmful and "maxIcons" or "maxBuffs")
  local below = row.forceBelow or (not row.nameplate and not row.beside and
                U.GetAuraSetting("belowFrame"))
  local timers = U.GetAuraSetting("showTimers")

  PositionRow(row, below, offset)

  local store, storeKey = UnitStore(row.unit)
  local bucket = store and (row.harmful and store.harmful or store.helpful)
  local now = Now()

  -- ---------------------------------------------------------------------
  -- What lets this row claim it saw an aura land
  --
  -- Three things have to hold, and all three are about the previous pass:
  --
  --   * it looked at the same unit (storeKey). A row that just changed target
  --     has never watched this one.
  --   * it looked at this slot. Party rows stop scanning once their six
  --     visible slots are full (stopAtCap), so anything past that point was
  --     not being watched at all, and an aura that later slides down into view
  --     was not "just applied" -- the row simply had not been looking there.
  --   * this slot held something else. The aura lists here are slot-indexed
  --     rather than compacted, so a slot whose texture changed is a slot
  --     something landed in. Comparing textures rather than trusting "the
  --     bucket had no entry" also covers the pass where the tooltip scan
  --     failed to produce a name and the aura went untracked for a tick.
  --
  -- An aura moving between slots does not create an entry -- the bucket is
  -- keyed by name -- so it neither gains nor loses a timer by moving.
  -- ---------------------------------------------------------------------
  local continuous = (storeKey ~= nil and row.primedKey == storeKey)
  local prevDepth = continuous and row.scanDepth or 0
  local slotTex = row.slotTex
  if not slotTex then
    slotTex = {}
    row.slotTex = slotTex
  end
  row.primedKey = storeKey
  local depth = 0

  -- Resolved once per pass, not per index: which unit this row is pointed at
  -- cannot change halfway through its own scan.
  local native = IsPlayerUnit(row.unit)
  row.native = native

  -- Without UnitAura the caster is unknown, so everything stays drawn. A
  -- self-target reads GetPlayerBuff, which has no caster either.
  local ready = not native and U.UnitAuraReady()
  local onlyMine = ready and WantsOnlyMine(row)

  passCount = passCount + 1
  local pass = passCount

  local shown = 0
  for i = 1, ScanLimit(row.harmful) do
    statScans = statScans + 1
    local texture, count, debuffType, timeLeft, buffIndex
    local name, duration, expires, mine
    if native then
      texture, count, debuffType, timeLeft, buffIndex =
        ReadPlayerAura(i, row.harmful)
    else
      texture, count, debuffType, name, duration, expires, mine =
        ReadAura(row.unit, i, row.harmful, ready)
      -- The player's own aura on another unit carries the client's timer.
      if mine then timeLeft = U.UnitAuraTimeLeft(duration, expires, now) end
    end

    -- Read before the slot memory is overwritten below: this is the question
    -- "was this slot holding something else last time the row looked".
    local witnessed = continuous and i <= prevDepth and slotTex[i] ~= texture
    depth = i
    slotTex[i] = texture

    -- An empty slot is skipped, not an end of list. The drawn row stays
    -- gapless because icons are placed by `shown`, which only advances for an
    -- aura that was actually found.
    if texture then
      -- Tracking runs for every aura on the unit, not only the drawn ones. A
      -- filtered-out debuff that stopped being tracked would be stamped anew
      -- the moment its filter was switched back on, and one past the icon cap
      -- would restart every time the auras ahead of it changed.
      -- The tooltip scan exists only to feed the duration table. On the native
      -- path the client already gave a remaining time, so no tooltip is armed
      -- at all and the aura is keyed by its client slot plus texture.
      --
      -- Texture alone is not an identity: two auras sharing an icon (ranks,
      -- scrolls, food/elixir families) collapsed onto one entry, so both icons
      -- drew whichever timeLeft was read last and the wipe total took the
      -- larger of the two. The texture stays in the key so a slot reused by a
      -- different aura between passes starts a fresh entry.
      -- An own aura gets its own key so another player's copy of the same
      -- spell on this unit keeps its separate, reconstructed entry.
      local key
      if native then
        key = tostring(buffIndex) .. ":" .. texture
      elseif name then
        key = mine and (name .. "@player") or name
      else
        key = AuraName(row, i, texture)
      end
      local entry = TrackAura(bucket, key, count, pass, timeLeft, witnessed,
                              timeLeft and duration or nil)

      if row.harmful and (not PassesFilter(debuffType) or
                          (onlyMine and not mine)) then
        -- Tracked, not drawn.
      elseif HotIndicatorOwns(row, texture) then
        -- Tracked, not drawn: this one is already on the frame as a HoT
        -- indicator. Tracking still runs, so switching the indicator off gives
        -- the icon back with its timer intact rather than restarting it.
      elseif shown < maxIcons then
        shown = shown + 1
        local icon = row.icons[shown] or CreateIcon(row, shown)
        -- The drawn slot (shown) and the native aura index (i) diverge once a
        -- debuff ahead of this one is filtered out by PassesFilter; the
        -- tooltip must key off the real index or it would show the wrong aura.
        icon.uuiIndex = i
        PlaceIcon(row, icon, shown, size, spacing, perRow, below)
        ApplyIcon(icon, texture, count,
                  row.harmful and TypeColor(debuffType) or BUFF_COLOR,
                  size, entry, now, timers)

        -- Party rows never draw beyond their six visible slots. Stop as soon
        -- as those slots are full instead of scanning and tooltip-naming the
        -- rest of the slot range, which cannot affect the display.
        if row.stopAtCap and shown >= maxIcons then break end
      end
    end
  end

  -- How far the row actually looked, for the next pass to compare against. A
  -- pass cut short by stopAtCap records the shallower depth, which is what
  -- keeps a seventh buff sliding into view from being read as a new one.
  row.scanDepth = depth

  if bucket then PruneAuras(bucket, pass) end

  for i = shown + 1, table.getn(row.icons) do HideIcon(row.icons[i]) end

  if shown > 0 then
    local lines = math.floor((shown - 1) / perRow) + 1
    local columns = shown < perRow and shown or perRow
    local height = lines * (size + spacing)
    HideSample(row)
    row:SetWidth(columns * (size + spacing))
    row:SetHeight(height)
    row:Show()
    return height
  end

  return ShowSample(row, offset)
end

-- Buffs take the frame edge and debuffs stack outside them, the same way in
-- both positions: shown above the frame the buffs are the bottom line and a
-- debuff coming in moves up past them; shown below the frame the buffs are the
-- first line and the debuffs sit under them. Requested layout.
--
-- The trade is that the debuff row now shifts by a line whenever a buff comes
-- or goes -- the near row is the stable one, and it is the buffs. The empty
-- case falls out of the same offset: a row with nothing to draw hides itself
-- and returns 0 height, so a debuff row with no buffs under/over it takes the
-- frame edge instead of leaving a gap where the buff line would have been.
--
-- The player frame is stacked the same way as the target frame so the two read
-- identically; both halves of the player pair come from the native
-- GetPlayerBuff path, so their timers are the client's own number either way.
local function RefreshPlayer()
  local used = RefreshRow(rows.playerBuff, 0)
  RefreshRow(rows.player, used > 0 and used + ROW_GAP or 0)
end

local function RefreshTarget()
  local used = RefreshRow(rows.targetBuff, 0)
  RefreshRow(rows.target, used > 0 and used + ROW_GAP or 0)
end

-- Built on mobile only (A:OnEnable).
local function RefreshPet()
  if rows.petBuff then RefreshRow(rows.petBuff, 0) end
end

local function RefreshPrimary()
  RefreshPlayer()
  RefreshTarget()
  RefreshPet()
end

local function RefreshPartyUnit(token, clearNames)
  local debuffs = rows[token]
  local buffs = rows[token .. "Buff"]

  if clearNames then
    if debuffs then debuffs.names = {} end
    if buffs then buffs.names = {} end
  end

  RefreshRow(debuffs, 0)
  RefreshRow(buffs, 0)
end

-- A member's pet row draws auras only while its frame is on screen AND
-- modern-wow has dressed it: the dressed row is tall enough for the two
-- beside-the-frame lines, the flat 16-unit pet row is not, and a pet row the
-- Party Frames option hides is not worth a scan. Otherwise its rows are hidden.
local function PetAurasShown(token)
  local row = rows[token]
  local frame = row and row.anchor
  if frame and frame.uuiModernWow and not frame.uuiDisabled then return true end
  if row then row:Hide() end
  if rows[token .. "Buff"] then rows[token .. "Buff"]:Hide() end
  return false
end

local PARTY_TOKENS, PET_TOKENS = {}, {}
do
  local i
  for i = 1, PARTY_COUNT do
    PARTY_TOKENS[i], PET_TOKENS[i] = "party" .. i, "partypet" .. i
  end
end

local function RefreshPartyMember(index, clearNames)
  RefreshPartyUnit(PARTY_TOKENS[index], clearNames)
  if PetAurasShown(PET_TOKENS[index]) then
    RefreshPartyUnit(PET_TOKENS[index], clearNames)
  end
end

-- The party half of this module, gated separately from "auras": core/perf.lua
-- bisects the work that scales with the roster, and the player/target rows do
-- not.
local function RefreshParty(clearNames)
  if U.PerfDisabled and U.PerfDisabled("partyaura") then return end

  RefreshPartyUnit(PARTY_PLAYER_ROW, clearNames)

  local i
  for i = 1, PARTY_COUNT do RefreshPartyMember(i, clearNames) end
end

-- The timed fallback: one member per call, the player's row first, so the
-- whole block is still read once a second but never within one frame.
local partyStep = 0
local function RefreshPartyStep()
  if U.PerfDisabled and U.PerfDisabled("partyaura") then return end
  partyStep = math.mod(partyStep, PARTY_COUNT + 1) + 1
  if partyStep == 1 then
    RefreshPartyUnit(PARTY_PLAYER_ROW, false)
  else
    RefreshPartyMember(partyStep - 1, false)
  end
end

local function RefreshAll()
  RefreshPrimary()
  RefreshParty(false)
end

-- Only the unit the event carries, when it carries a usable token.
local function RefreshUnitToken(token)
  if token == "target" then
    RefreshTarget()
  elseif token == "pet" then
    RefreshPet()
  elseif token == "player" then
    RefreshPlayer()
    -- The same auras are drawn twice from one token now: once on the standalone
    -- player frame and once on the player's row in the party block.
    RefreshPartyUnit(PARTY_PLAYER_ROW, false)
  elseif type(token) == "string" and rows[token] and rows[token].beside then
    if not string.find(token, "^partypet") or PetAurasShown(token) then
      RefreshPartyUnit(token, false)
    end
  else
    -- UNIT_AURA may carry a token for which this module has no row
    -- (target-of-target, raid). Do not turn that into an eleven-row rescan,
    -- and a raid's burst of them into one refresh per frame.
    U.DeferOnce("auras.primary", RefreshPrimary)
  end
end

-- The fast half: clock only, over the icons that are already on screen.
RefreshTimers = function()
  if U.PerfDisabled and U.PerfDisabled("auras") then return end

  local now = Now()
  local timers = U.GetAuraSetting("showTimers")
  local active = false
  local r, i
  for r = 1, table.getn(rowOrder) do
    local row = rowOrder[r]
    for i = 1, table.getn(row.icons) do
      local icon = row.icons[i]
      if icon.uuiShown and RefreshTimer(icon, now, timers) then active = true end
    end
  end
  if not active then
    timerRunning = false
    U.UnregisterUpdate("auras.timers")
  end
end

-- Called by the settings page after any option changes: geometry, filters and
-- the timer toggle all take effect on the next refresh, so this is just an
-- immediate one.
function U.ApplyAuras()
  RefreshAll()
  -- Modern WoW combo points mirror this module's above/below setting: they
  -- occupy the matching aura origin on the opposite edge of the selected
  -- player or target frame. Re-apply after any aura setting changes so the
  -- swap is immediate and the circles follow a saved aura-size change too.
  if type(U.ApplyComboPointAnchor) == "function" and
     type(U.GetComboPointAnchor) == "function" then
    U.ApplyComboPointAnchor(U.GetComboPointAnchor())
  end
end

-- ---------------------------------------------------------------------------
-- Diagnostics
--
-- A missing timer is always one of exactly three things: the scanner gave no
-- name, the duration table has no entry for that name, or the client reported
-- no remaining time. "/uui aura" says which, per row and per index, from the
-- live state -- no reload, no probe run, no guessing between them.
-- ---------------------------------------------------------------------------
-- Icon paths come with forward slashes or backslashes depending on the API,
-- so the leaf is all a dump line needs. It also keeps backslashes out of
-- SavedVariables (config.savedvariables_backslash_corruption).
local function ShortTexture(texture)
  if type(texture) ~= "string" then return "-" end
  local tail = string.gsub(texture, "^.*[\\/]", "")
  if tail == "" then return texture end
  return tail
end

-- Where a row actually sits, and what native art shares that space. Only
-- meaningful under Classic, where the client's own unit frame is drawn over the
-- anchor: it reports the two layers side by side, so "the icons are behind the
-- native frame" can be confirmed or ruled out from one report instead of a
-- probe run. rowLevel > nativeLevel on a shared strata means the row is on top;
-- differing strata means the strata decides and the level is irrelevant.
local function LayerLine(row)
  local native = row.anchor and row.anchor.classicNativeFrame
  if not native then return nil end

  local function Read(object, method)
    local fn = object[method]
    if type(fn) ~= "function" then return "?" end
    local ok, value = pcall(fn, object)
    if not ok or value == nil then return "?" end
    return tostring(value)
  end

  return string.format("    layer: row %s/%s  native %s/%s",
                       Read(row, "GetFrameStrata"), Read(row, "GetFrameLevel"),
                       Read(native, "GetFrameStrata"),
                       Read(native, "GetFrameLevel"))
end

-- Written to SavedVariables (UnrealUIDiagDB.aura) rather than chat: one line
-- per row and aura floods the chat frame. Rows whose unit does not exist are
-- only counted. Chat gets a single summary line.
function U.AuraDebugDump()
  local lines = {}
  local auras, missing = 0, 0
  local function Line(text)
    text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
    text = string.gsub(text, "|r", "")
    table.insert(lines, text)
  end

  Line("aura dump - duration table holds " .. U.AuraDurationCount() ..
       " entries  (theme " .. tostring(U.GetActiveThemeStyle()) ..
       ", below frame " .. tostring(U.GetAuraSetting("belowFrame")) ..
       ", UnitAura " .. tostring(U.UnitAuraReady()) ..
       ", nameScans since load " .. statNames .. ")")

  local r
  for r = 1, table.getn(rowOrder) do
    local row = rowOrder[r]
    local native = IsPlayerUnit(row.unit)
    local exists = UnitExists(row.unit)
    local via = "tooltip name + duration table"
    if native then
      via = "GetPlayerBuff (client time)"
    elseif U.UnitAuraReady() then
      via = "UnitAura name; own=client time, others=duration table"
    end

    if not exists then
      missing = missing + 1
    else
      Line(string.format("%s %s on %s - enabled=%s via %s",
                         row.id, row.harmful and "debuffs" or "buffs", row.unit,
                         tostring(RowEnabled(row)), via))
    end

    local layer = exists and LayerLine(row) or nil
    if layer then Line(layer) end

    -- The row's own tracked entries, so the dump reports what is actually
    -- drawn rather than only what the duration table would answer. An aura the
    -- row never saw land carries no duration at all, and that is the
    -- difference between "no entry in the table" and "no honest start time" --
    -- the two reasons a timer can be missing, which used to look identical.
    local dumpStore = exists and UnitStore(row.unit) or nil
    local dumpBucket = dumpStore and
                       (row.harmful and dumpStore.harmful or dumpStore.helpful)

    if exists then
      local i
      -- Walks every slot the display path walks, so a hole in the list reads
      -- the same here as it draws on the frame.
      for i = 1, ScanLimit(row.harmful) do
        local texture, count, debuffType, timeLeft, buffIndex
        local name, duration, expires, mine
        if native then
          texture, count, debuffType, timeLeft, buffIndex =
            ReadPlayerAura(i, row.harmful)
        else
          texture, count, debuffType, name, duration, expires, mine =
            ReadAura(row.unit, i, row.harmful)
          if mine then timeLeft = U.UnitAuraTimeLeft(duration, expires, Now()) end
        end

        if texture then
          if not native and not name then
            name = ScanName(row.unit, i, row.harmful)
          end

          -- Same key RefreshRow tracks under.
          local dumpKey = name
          if native then
            dumpKey = tostring(buffIndex) .. ":" .. texture
          elseif mine and name then
            dumpKey = name .. "@player"
          end
          local tracked = dumpBucket and dumpBucket[dumpKey] or nil

          local seconds = timeLeft
          if not seconds and name then seconds = U.AuraDuration(name) end

          -- The rank the reconstructed duration was picked at, when the name is
          -- one the player's own spellbook has. This is what answers "why does
          -- this Rend read 21 seconds when mine lasts 9" -- see RANKED in
          -- core/auradata.lua. No rank= at all means none was resolved, and
          -- the spell's max-rank duration is what the row is showing.
          local rank = nil
          if name and not native and type(U.SpellRankByName) == "function" then
            rank = U.SpellRankByName(name)
          end

          auras = auras + 1
          Line(string.format("  %d %s name=%s stacks=%s type=%s mine=%s %s=%s%s",
                             i, ShortTexture(texture), tostring(name or "-"),
                             tostring(count or 0), tostring(debuffType or "-"),
                             native and "player" or tostring(mine and true or false),
                             (native or timeLeft) and "timeLeft" or "duration",
                             (tracked and tracked.blind) and "not seen land"
                               or (seconds and string.format("%.1f", seconds)
                                           or "none"),
                             rank and (" rank=" .. rank) or ""))
        end
      end
    end
  end

  if missing > 0 then Line(missing .. " rows skipped: unit does not exist") end
  if type(U.SaveDiagnostic) == "function" then
    U.SaveDiagnostic("aura", lines)
    U.Print("aura dump: " .. auras .. " auras, UnitAura " ..
            tostring(U.UnitAuraReady()) .. ", nameScans " .. statNames ..
            "; saved on /reload to " .. U.SavedVariablesHint())
  else
    local i
    for i = 1, table.getn(lines) do U.Print(lines[i]) end
  end
end

-- ---------------------------------------------------------------------------
-- Build
-- ---------------------------------------------------------------------------
-- Classic draws the client's own unit frame over this row's anchor, so the row
-- shares its screen area with native art that UnrealUI does not own. The anchor
-- is deliberately on the LOW strata (modules/unitframes.lua) so UnrealUI's
-- frames stay under interface windows, and a row left at the anchor's own frame
-- level can be covered by the native frame that sits on top of it.
--
-- The raise is level-only, and only when the two are already on the same
-- strata. That is the case it can fix; it is also the only case where changing
-- anything is safe. Matching the native frame's strata instead would be the
-- complete fix, but it can push a row onto MEDIUM, where UnrealUI's own bag
-- window lives -- trading a Classic-only aura bug for aura icons drawn over the
-- bags for everyone. Do not make that trade without a measurement: what the
-- native frame's strata actually is here has never been read, and /uui aura
-- now prints it precisely so one report can settle it.
local function RaiseAboveNativeFrame(row, anchor)
  local native = anchor and anchor.classicNativeFrame
  if not native then return end

  local rowOk, rowStrata = pcall(row.GetFrameStrata, row)
  local nativeOk, nativeStrata = pcall(native.GetFrameStrata, native)
  if not rowOk or not nativeOk or rowStrata ~= nativeStrata then return end

  local levelOk, level = pcall(native.GetFrameLevel, native)
  if not levelOk or not tonumber(level) then return end
  pcall(row.SetFrameLevel, row, level + 10)
end

local function BuildRow(id, unit, harmful, setting, options)
  -- The frame the row hangs on is normally the unit's own, but a row may name
  -- another: the party block's player row reads "player" and hangs on the party
  -- frame that shows the player.
  local frameId = (options and options.frameId) or unit
  local anchor = (options and options.anchor) or U.GetUnitFrame(frameId)
  if not anchor then
    U.Debug("no unit frame to anchor auras to: " .. id)
    return nil
  end

  -- A plain container that rides its anchor rather than owning a mover.
  -- Only the child icons accept hover, for their native aura tooltip.
  local parent = (options and options.parent) or anchor
  local row = CreateFrame("Frame", "UnrealUIAuraRow" .. id, parent)
  row.anchor = anchor
  if unit == "target" then row.belowAnchor = U.GetUnitFrame("targettarget") end
  RaiseAboveNativeFrame(row, anchor)
  row:SetWidth(1)
  row:SetHeight(1)

  row.id = id
  row.unit = unit
  row.harmful = harmful
  row.setting = setting
  if options then
    row.beside = options.beside
    row.besideY = options.besideY
    row.size = options.size
    row.spacing = options.spacing
    row.perRow = options.perRow
    row.maxIcons = options.maxIcons
    row.stopAtCap = options.stopAtCap
    row.radialOnly = options.radialOnly
    row.master = options.master
    row.nameplate = options.nameplate
    row.anchorOffsetY = options.anchorOffsetY
    row.noSample = options.noSample
    row.forceBelow = options.forceBelow
    row.modernWowAuraChrome = options.modernWowAuraChrome
    row.nativeAuraChrome = options.nativeAuraChrome and
                           anchor.classicNativeFrame and true or false
  end
  PositionRow(row, U.GetAuraSetting("belowFrame"), 0)
  row.icons = {}
  row.names = {}
  row:Hide()

  -- An unregistered row (the nameplate settings preview) is never scanned by
  -- RefreshAll; its owner draws it.
  if options and options.unregistered then return row end
  rows[id] = row
  table.insert(rowOrder, row)
  return row
end

-- preview: an unregistered row drawn from placeholder debuffs by
-- U.RefreshNameplateAuraPreview (the nameplate settings preview).
function U.CreateNameplateAuraRows(anchor, parent, id, offsetY, preview)
  if not anchor then return nil end

  local modernWow = U.GetActiveThemeStyle() == "modern-wow"
  local art = modernWow and M.modernWow.nameplateAura or nil
  local size = art and art.size or 18
  local options = {
    anchor = anchor,
    parent = parent or anchor,
    nameplate = true,
    anchorOffsetY = (tonumber(offsetY) or 0) - size,
    noSample = true,
    modernWowAuraChrome = modernWow,
    size = size,
    spacing = art and art.spacing or 2,
    perRow = 8,
    maxIcons = 8,
    stopAtCap = true,
    unregistered = preview and true or nil,
  }

  local prefix = "nameplate" .. tostring(id)
  if preview then
    previewAuras.count = previewAuras.count + 1
    prefix = "nameplatepreview" .. previewAuras.count
  end
  local debuffs = BuildRow(prefix, "target", true, nil, options)
  if not debuffs then return nil end
  debuffs.active = false
  return { debuffs = debuffs }
end

function U.RefreshNameplateAuraRows(pair, active)
  if not pair then return end
  pair.debuffs.active = active and true or false
  RefreshRow(pair.debuffs, 0)
end

-- The settings preview's debuffs: the live row's placement, geometry, chrome,
-- dispel colours, type filters and timer display, fed placeholder auras
-- frozen part-way through. Returns the row's width and height (0, 0 hidden).
function U.RefreshNameplateAuraPreview(pair, active)
  local row = pair and pair.debuffs
  if not row then return 0, 0 end
  local i
  if not active then
    for i = 1, table.getn(row.icons) do HideIcon(row.icons[i]) end
    row:Hide()
    return 0, 0
  end

  local size, spacing, perRow = RowGeometry(row)
  local timers = U.GetAuraSetting("showTimers")
  local now = Now()
  PositionRow(row, false, 0)

  local onlyMine = WantsOnlyMine(row)
  local shown = 0
  for i = 1, table.getn(previewAuras.list) do
    local aura = previewAuras.list[i]
    if PassesFilter(aura.type) and (aura.mine or not onlyMine) then
      shown = shown + 1
      local icon = row.icons[shown] or CreateIcon(row, shown)
      -- No tooltip: there is no real aura behind the icon.
      pcall(icon.EnableMouse, icon, false)
      icon.uuiIndex = nil
      PlaceIcon(row, icon, shown, size, spacing, perRow, false)
      ApplyIcon(icon, aura.texture, aura.count, TypeColor(aura.type), size,
                { start = now - aura.elapsed, duration = aura.duration },
                now, timers)
    end
  end
  for i = shown + 1, table.getn(row.icons) do HideIcon(row.icons[i]) end

  if shown == 0 then
    row:Hide()
    return 0, 0
  end
  local lines = math.floor((shown - 1) / perRow) + 1
  local columns = shown < perRow and shown or perRow
  local width, height = columns * (size + spacing), lines * (size + spacing)
  row:SetWidth(width)
  row:SetHeight(height)
  row:Show()
  return width, height
end

-- ---------------------------------------------------------------------------
-- Unit frame settings preview (mobile touch settings, user request
-- 2026-12-04): the player and target preview frames
-- (modules/unitframes.lua U.DrawUnitFramePreview) carry the live rows'
-- placement, stacking, geometry, chrome, switches, filters and timers, fed
-- placeholder auras frozen part-way through. Unregistered rows: no scan,
-- event or edit-mode sample reaches them.
-- ---------------------------------------------------------------------------
previewAuras.units = {
  player = {
    buffs = {
      { texture = "Interface\\Icons\\Spell_Holy_WordFortitude", elapsed = 300, duration = 1800 },
      { texture = "Interface\\Icons\\Spell_Nature_Regeneration", elapsed = 600, duration = 1800 },
      { texture = "Interface\\Icons\\Spell_Holy_MagicalSentry", elapsed = 120, duration = 1800 },
    },
    debuffs = {
      { texture = "Interface\\Icons\\Spell_Shadow_ShadowWordPain", type = "Magic",
        elapsed = 6, duration = 18 },
    },
  },
  target = {
    buffs = {
      { texture = "Interface\\Icons\\Ability_Warrior_BattleShout", elapsed = 40, duration = 120 },
    },
    debuffs = previewAuras.list,
  },
}

-- Two rows on `frame`, as A:OnEnable builds them for the live frame of the
-- same id ("player" or "target").
function U.CreateUnitFrameAuraPreview(frame, id)
  if not frame or not previewAuras.units[id] then return nil end
  previewAuras.count = previewAuras.count + 1
  local prefix = "ufpreview" .. previewAuras.count
  local master = id == "player" and "showOnPlayerFrame" or "showOnTargetFrame"
  local pair = {
    id = id,
    buffs = BuildRow(prefix .. "Buff", id, false, id .. "BuffEnabled",
                     { anchor = frame, master = master, noSample = true,
                       unregistered = true }),
    debuffs = BuildRow(prefix, id, true, id .. "Enabled",
                       { anchor = frame, master = master, noSample = true,
                         unregistered = true }),
  }
  if not pair.buffs or not pair.debuffs then return nil end
  -- BuildRow points a target row's below-frame fallback at the live
  -- target-of-target; the preview has none.
  pair.buffs.belowAnchor, pair.debuffs.belowAnchor = nil, nil
  pair.buffs.preview, pair.debuffs.preview = true, true
  return pair
end

-- One row drawn from placeholders, stacked `offset` out; returns its height.
function U.RefreshUnitFrameAuraPreviewRow(row, list, offset)
  local i
  if not RowEnabled(row) then
    for i = 1, table.getn(row.icons) do HideIcon(row.icons[i]) end
    row:Hide()
    return 0
  end
  local size, spacing, perRow = RowGeometry(row)
  local maxIcons = row.maxIcons or
                   U.GetAuraSetting(row.harmful and "maxIcons" or "maxBuffs")
  local below = U.GetAuraSetting("belowFrame")
  local timers = U.GetAuraSetting("showTimers")
  local now = Now()
  PositionRow(row, below, offset)

  local onlyMine = WantsOnlyMine(row)
  local shown = 0
  for i = 1, table.getn(list) do
    local aura = list[i]
    if shown < maxIcons and (not row.harmful or PassesFilter(aura.type)) and
       (aura.mine or not onlyMine) then
      shown = shown + 1
      local icon = row.icons[shown] or CreateIcon(row, shown)
      -- No tooltip: there is no real aura behind the icon.
      pcall(icon.EnableMouse, icon, false)
      icon.uuiIndex = nil
      PlaceIcon(row, icon, shown, size, spacing, perRow, below)
      ApplyIcon(icon, aura.texture, aura.count,
                row.harmful and TypeColor(aura.type) or BUFF_COLOR, size,
                { start = now - aura.elapsed, duration = aura.duration },
                now, timers)
    end
  end
  for i = shown + 1, table.getn(row.icons) do HideIcon(row.icons[i]) end
  if shown == 0 then
    row:Hide()
    return 0
  end
  local lines = math.floor((shown - 1) / perRow) + 1
  local columns = shown < perRow and shown or perRow
  local height = lines * (size + spacing)
  row:SetWidth(columns * (size + spacing))
  row:SetHeight(height)
  row:Show()
  return height
end

-- Buffs on the frame edge, debuffs outside them (RefreshPlayer).
function U.RefreshUnitFrameAuraPreview(pair)
  if not pair then return end
  local auras = previewAuras.units[pair.id]
  local used = U.RefreshUnitFrameAuraPreviewRow(pair.buffs, auras.buffs, 0)
  U.RefreshUnitFrameAuraPreviewRow(pair.debuffs, auras.debuffs,
                                   used > 0 and used + ROW_GAP or 0)
end

function U.HideUnitFrameAuraPreview(pair)
  if not pair then return end
  local rows = { pair.buffs, pair.debuffs }
  local n, i
  for n = 1, 2 do
    for i = 1, table.getn(rows[n].icons) do HideIcon(rows[n].icons[i]) end
    rows[n]:Hide()
  end
end

-- ---------------------------------------------------------------------------
-- Settings page
--
-- The "Auras" sub-page of the Unit Frames group, which modules/unitframes.lua
-- registers. It is not a config framework: the checkboxes read and write the
-- module's own settings table directly, the same way
-- modules/actionbarconfig.lua does.
--
-- Icon size/per-row/max-icons/spacing are deliberately not exposed here --
-- there is no user-facing control for them, only the fixed defaults above.
--
-- The page owns its whole content frame now, so every offset below is measured
-- from its own top rather than from a block another module stacked above it.
-- ---------------------------------------------------------------------------
local PAGE_WIDTH = U.SETTINGS_PAGE_WIDTH
local FILTER_COLUMN_X = math.floor(PAGE_WIDTH / 3)

-- Two columns keep the toggles to five compact rows and leave the colour
-- controls inside the fixed-height settings panel.
local TOGGLE_COLUMN_X = U.SETTINGS_COLUMN_X

-- The client's own display is modules/buffframe.lua's frames, not this
-- module's rows, so this toggle reads and writes through that module rather
-- than through the aura config table. If that module found no native frames to
-- own, the checkbox reads as on and does nothing, which is what an interface
-- with no such display looks like.
local function NativeShown()
  if type(U.GetNativeAuraFrameShown) ~= "function" then return true end
  local ok, value = pcall(U.GetNativeAuraFrameShown)
  if not ok then return true end
  return value and true or false
end

local function SetNativeShown(value)
  if type(U.SetNativeAuraFrameShown) ~= "function" then return end
  pcall(U.SetNativeAuraFrameShown, value)
end

-- The page reads "where" first and "what" after: a location switch stands above
-- the pair of buff/debuff checkboxes it gates, so turning a display off leaves
-- the choice under it intact. Row 0 pairs the player frame's switch with the
-- client's own row by the minimap, which is the only toggle here that is not
-- one of this module's rows. The target's switch has no such partner and stands
-- alone above its own pair.
local TOGGLES = {
  { key = "showOnPlayerFrame", textKey = "AURAS_ON_PLAYER_FRAME", column = 0, row = 0 },
  { key = "nativeShown",       textKey = "AURAS_NEAR_MINIMAP",    column = 1, row = 0,
    get = NativeShown, set = SetNativeShown },
  { key = "playerEnabled",     textKey = "AURAS_PLAYER_DEBUFFS",  column = 0, row = 1 },
  { key = "playerBuffEnabled", textKey = "AURAS_PLAYER_BUFFS",    column = 1, row = 1 },
  { key = "showOnTargetFrame", textKey = "AURAS_ON_TARGET_FRAME", column = 0, row = 2 },
  { key = "targetOnlyMine",    textKey = "AURAS_TARGET_ONLY_MINE", column = 1, row = 2,
    available = U.TargetOnlyMineAvailable },
  { key = "targetEnabled",     textKey = "AURAS_TARGET_DEBUFFS",  column = 0, row = 3 },
  { key = "targetBuffEnabled", textKey = "AURAS_TARGET_BUFFS",    column = 1, row = 3 },
  { key = "partyEnabled",      textKey = "AURAS_PARTY_DEBUFFS",   column = 0, row = 4 },
  { key = "partyBuffEnabled",  textKey = "AURAS_PARTY_BUFFS",     column = 1, row = 4 },
  { key = "showTimers",        textKey = "AURAS_SHOW_TIMERS",     column = 0, row = 5 },
  { key = "belowFrame",        textKey = "AURAS_BELOW_FRAME",     column = 1, row = 5 },
}

-- A toggle either lives in this module's config table or, for the native
-- display, behind the two accessors above.
local function ToggleValue(spec)
  if spec.get then return spec.get() end
  return U.GetAuraSetting(spec.key) and true or false
end

local function SetToggleValue(spec, value)
  if spec.set then
    spec.set(value)
    return
  end
  U.SetAuraSetting(spec.key, value)
end

-- Three per row rather than two: the toggle grid above needed one more line
-- and the dispel labels are short enough to give it back here, so the hint and
-- the colour section below keep the offsets they already had.
local FILTERS = {
  { key = "showMagic",   textKey = "AURAS_MAGIC",   column = 0, row = 0 },
  { key = "showCurse",   textKey = "AURAS_CURSE",   column = 1, row = 0 },
  { key = "showPoison",  textKey = "AURAS_POISON",  column = 2, row = 0 },
  { key = "showDisease", textKey = "AURAS_DISEASE", column = 0, row = 1 },
  { key = "showOther",   textKey = "AURAS_OTHER",   column = 1, row = 1 },
}

-- The Auras page's rows, for the mobile settings window
-- (mobile/settingsunitframes.lua), which draws them as its own rows.
function U.AuraSettingsRows()
  return TOGGLES, FILTERS
end

local function BuildSettingsPage(parent)
  local widgets = {}
  local controls = {}

  local header = U.CreateSectionHeader(parent, {
    text = U.L("AURAS_HEADER"),
    width = PAGE_WIDTH,
    y = -4,
  })
  table.insert(widgets, header)

  local i
  for i = 1, table.getn(TOGGLES) do
    local spec = TOGGLES[i]
    if not spec.available or spec.available() then
      local check = U.CreateCheckbox(parent, {
        name = "UnrealUIAuraToggle" .. spec.key,
        text = U.L(spec.textKey),
        textWidth = TOGGLE_COLUMN_X - 26,
        value = ToggleValue(spec),
        onChange = function(value) SetToggleValue(spec, value) end,
      })
      check.SetPoint("TOPLEFT", parent, "TOPLEFT",
                     spec.column * TOGGLE_COLUMN_X,
                     -34 - spec.row * 26)
      controls[spec.key] = check
      table.insert(widgets, check)
    end
  end

  -- One row below where this header used to sit: the toggle grid above grew a
  -- row when the target frame got its own location switch.
  local filterHeader = U.CreateSectionHeader(parent, {
    text = U.L("AURAS_DISPEL_HEADER"),
    width = PAGE_WIDTH,
    y = -186,
  })
  table.insert(widgets, filterHeader)

  for i = 1, table.getn(FILTERS) do
    local spec = FILTERS[i]
    local check = U.CreateCheckbox(parent, {
      name = "UnrealUIAuraFilter" .. spec.key,
      text = U.L(spec.textKey),
      textWidth = FILTER_COLUMN_X - 26,
      value = U.GetAuraSetting(spec.key),
      onChange = function(value)
        U.SetAuraSetting(spec.key, value)
      end,
    })
    check.SetPoint("TOPLEFT", parent, "TOPLEFT",
                   spec.column * FILTER_COLUMN_X,
                   -216 - spec.row * 26)
    controls[spec.key] = check
    table.insert(widgets, check)
  end

  -- States plainly where the timers come from, so a missing one reads as a gap
  -- in the duration table rather than as a bug, and a wrong one is not mistaken
  -- for a value the client handed over.
  local hint = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small,
    color = M.color.textDim,
    inherits = "GameFontNormalSmall",
    justify = "LEFT",
    width = PAGE_WIDTH,
  })
  if hint then
    -- Anchor under the left-most control of the final filter row so the block
    -- starts at the page's left edge instead of under whichever column happens
    -- to hold the last checkbox.
    local anchorKey = FILTERS[1].key
    local f
    for f = 1, table.getn(FILTERS) do
      if FILTERS[f].column == 0 then anchorKey = FILTERS[f].key end
    end
    U.AnchorSettingsDescription(hint, controls[anchorKey].box)
    hint:SetText(U.L("AURAS_HINT"))
    table.insert(widgets, hint)
  end

  local function RefreshAuraControls()
    local n
    for n = 1, table.getn(TOGGLES) do
      local spec = TOGGLES[n]
      if controls[spec.key] then
        controls[spec.key].SetValue(ToggleValue(spec))
      end
    end
    for n = 1, table.getn(FILTERS) do
      local spec = FILTERS[n]
      if controls[spec.key] then
        controls[spec.key].SetValue(U.GetAuraSetting(spec.key))
      end
    end
  end

  return widgets, RefreshAuraControls
end

-- ---------------------------------------------------------------------------
-- Module
-- ---------------------------------------------------------------------------
function A:OnInit()
  if type(U.RegisterSettingsTab) ~= "function" then return end

  -- Registered into the group modules/unitframes.lua created, and explicitly
  -- after its Party Frames page so the order reads General, Party Frames,
  -- Auras, Colors whatever order the modules initialise in.
  local group = U.UnitFrameSettingsGroup or "unitframes"
  U.RegisterSettingsTab(group .. ".auras", U.L("UF_TAB_AURAS"),
                        BuildSettingsPage,
                        { parent = group, after = group .. ".party" })
end

function A:OnEnable()
  BuildRow("player", "player", true, "playerEnabled",
           { master = "showOnPlayerFrame", nativeAuraChrome = true })
  BuildRow("playerBuff", "player", false, "playerBuffEnabled",
           { master = "showOnPlayerFrame", nativeAuraChrome = true })
  BuildRow("target", "target", true, "targetEnabled",
           { master = "showOnTargetFrame", nativeAuraChrome = true })
  BuildRow("targetBuff", "target", false, "targetBuffEnabled",
           { master = "showOnTargetFrame", nativeAuraChrome = true })

  -- Mobile: the pet frame's buffs, always under its power bar whatever the
  -- above/below setting says (user request 2026-12-09). Six 18-unit icons fit
  -- the 120-unit frame; a dressed theme's uuiAuraLayout resizes and rewraps.
  if U.mobile then
    BuildRow("petBuff", "pet", false, nil,
             { size = 18, perRow = 6, forceBelow = true, noSample = true,
               nativeAuraChrome = true, radialOnly = true })
  end

  -- One shape for all five rows in the block, so the player's row is identical
  -- to the four beside it apart from where it reads and what it hangs on.
  local function PartyOptions(harmful, frameId)
    return {
      beside = true, besideY = harmful and 10 or -10,
      size = PARTY_SIZE, spacing = 2,
      perRow = PARTY_MAX, maxIcons = PARTY_MAX, stopAtCap = true,
      radialOnly = true, frameId = frameId,
    }
  end

  local playerFrameId = type(U.PartyPlayerFrameId) == "function" and
                        U.PartyPlayerFrameId() or nil
  if playerFrameId then
    BuildRow(PARTY_PLAYER_ROW, "player", true, "partyEnabled",
             PartyOptions(true, playerFrameId))
    BuildRow(PARTY_PLAYER_ROW .. "Buff", "player", false, "partyBuffEnabled",
             PartyOptions(false, playerFrameId))
  end

  local i
  for i = 1, PARTY_COUNT do
    local unit = "party" .. i
    BuildRow(unit, unit, true, "partyEnabled", {
      beside = true, besideY = 10, size = PARTY_SIZE, spacing = 2,
      perRow = PARTY_MAX, maxIcons = PARTY_MAX, stopAtCap = true,
      radialOnly = true,
    })
    BuildRow(unit .. "Buff", unit, false, "partyBuffEnabled", {
      beside = true, besideY = -10, size = PARTY_SIZE, spacing = 2,
      perRow = PARTY_MAX, maxIcons = PARTY_MAX, stopAtCap = true,
      radialOnly = true,
    })

    -- The member's pet row, same shape and same Party debuff/buff switches.
    -- Built for every theme but drawn only where PetAurasShown allows.
    -- Lifted on the pet row, by request: the top (debuff) line 2 units, the
    -- bottom (buff) line 6.
    local pet = "partypet" .. i
    local petDebuffs, petBuffs = PartyOptions(true), PartyOptions(false)
    petDebuffs.besideY = petDebuffs.besideY + 2
    -- Icons 15 units, by request (a member's are PARTY_SIZE). RowGeometry
    -- still applies a dressed theme's iconScale on top of this.
    petDebuffs.size = 15
    petBuffs.size = 15
    petBuffs.besideY = petBuffs.besideY + 6
    BuildRow(pet, pet, true, "partyEnabled", petDebuffs)
    BuildRow(pet .. "Buff", pet, false, "partyBuffEnabled", petBuffs)
  end

  if table.getn(rowOrder) == 0 then
    U.Error("aura rows could not be anchored; unit frames are unavailable")
    return
  end

  -- Edit mode tells this module when a unit frame's anchor is on screen; the
  -- rows themselves are drawn by RefreshRow above, which reads the same state
  -- back through U.MoverSampleShown. The callback only makes the change
  -- immediate rather than waiting for the 0.2s refresh.
  if type(U.RegisterMoverSample) == "function" then
    local sampleMovers = {
      "unitframes.player", "unitframes.target", "unitframes.party",
    }
    for i = 1, table.getn(sampleMovers) do
      U.RegisterMoverSample(sampleMovers[i], { apply = function() RefreshAll() end })
    end
  end

  -- UNIT_AURA is the one aura event observed firing on this client
  -- (events.json); PLAYER_AURAS_CHANGED registered but was never seen, so it is
  -- registered as a free accelerator rather than relied on.
  U.RegisterEvent("UNIT_AURA", function(event, unit) RefreshUnitToken(unit) end)
  U.RegisterEvent("PLAYER_AURAS_CHANGED", function()
    RefreshPlayer()
  end)
  -- round 3: deferred one driver tick, same reasoning as
  -- core/compat.lua's target-group sweep -- this used to scan the whole debuff
  -- slot range and lay out icon geometry synchronously inside the same frame
  -- the client re-shows the native TargetFrame in.
  U.RegisterEvent("PLAYER_TARGET_CHANGED", function()
    U.DeferOnce("auras.target-refresh", function()
      -- A new target is a new set of indices, so every cached name is stale.
      if rows.target then rows.target.names = {} end
      if rows.targetBuff then rows.targetBuff.names = {} end
      RefreshTarget()
    end)
  end)
  U.RegisterEvent("PLAYER_ENTERING_WORLD", function() RefreshAll() end)

  -- Party roster events are accelerators on this client, just as they are in
  -- modules/unitframes.lua. Clear the per-slot tooltip-name cache when a
  -- different character may now occupy that token.
  local groupEvents = {
    "PARTY_MEMBERS_CHANGED", "PARTY_LEADER_CHANGED", "RAID_ROSTER_UPDATE",
  }
  for i = 1, table.getn(groupEvents) do
    U.RegisterEvent(groupEvents[i], function()
      U.DeferOnce("auras.party-roster-refresh", function()
        RefreshParty(true)
      end)
    end)
  end

  -- The primary-row mechanism, not an optimisation: with no duration return
  -- there is nothing to expire an icon locally, so an aura that falls off is
  -- only noticed by re-reading. 0.2s matches the unit frame tick; party rows
  -- use their token event plus the slower fallback below.
  U.RegisterUpdate("auras.refresh", 0.2, function() RefreshPrimary() end)
  -- UNIT_AURA normally gives an immediate, token-specific party refresh. A
  -- slower fallback is still required because the compact evidence has only
  -- captured the event for "target", not for party tokens, and party roster
  -- events are accepted but unobserved on this client.
  U.RegisterUpdate("auras.party-refresh", 1.0 / (PARTY_COUNT + 1),
                   RefreshPartyStep)

  RefreshAll()
end
