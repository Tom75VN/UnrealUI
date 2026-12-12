-- unrealUI :: core/init.lua
--
-- Namespace, module registry, event dispatch and the shared OnUpdate driver.
--
-- This file must stay dependency-free: it is the first entry in the .toc and
-- every other core file assumes UnrealUI already exists when it loads.

-- Mobile client: the desktop addon is re-enabled one file at a time (user
-- request, 2026-12-02). UnrealUI exists with U.mobile = true, and every
-- desktop file not yet adapted opens with
--   if not UnrealUI or UnrealUI.mobile then return end
-- so it stays off. Files on the plain `if not UnrealUI` guard run on both
-- clients; today that is the settings window (modules\settings.lua,
-- gamesettings, gamesettingslist), the game menu (modules\gamemenu.lua), the
-- low-health warning (modules\screenalerts.lua), the swing bar
-- (modules\swingbar.lua, with autoattack.lua's state reads), the Character
-- stat readout (modules\characterstats.lua) and the core
-- layers they draw with. Every theme also shares the desktop unit, party and
-- raid frames with their auras, castbars, heal prediction, HoT icons, exact
-- creature vitals,
-- edit mode (mover panels and samples), the /uui commands and the party
-- tests; Modern WoW's other desktop theme surfaces stay off on mobile. To
-- turn another desktop file on for mobile, switch its guard back.
-- Sibling addons (unrealMap, unrealQuest) see the host and register their
-- settings pages in its window, as on desktop.
-- Features written for mobile live in mobile\ and run only when
-- UnrealUIMobile exists. The item data and bag engines (Database\item_sort.lua,
-- core\pricedata, itemsortdata, itemcategory, itemsort, itemstack) and the
-- creature name and reaction tables (Database\unit_names*, unit_reactions) are
-- hosted by UnrealUIMobile there (`UnrealUIMobile or UnrealUI`).
-- IsAndroidClient: api.isandroidclient_mobile_check (BEHAVIOR_VERIFIED).
local isMobile = false
if type(IsAndroidClient) == "function" then
  local ok, mobile = pcall(IsAndroidClient)
  if ok and mobile and mobile ~= 0 then
    UnrealUIMobile = {}
    isMobile = true
  end
end

UnrealUI = {}
local U = UnrealUI
U.mobile = isMobile

U.name      = "unrealUI"
U.version   = "0.16.1"
U.modules   = {}       -- name -> module table
U.moduleOrder = {}     -- load/enable order, registration order
U.ready     = false    -- set once PLAYER_LOGIN work has run
-- Rollback switch: true restores the previous settle/loading process.
U.startupSettleEnabled = false

-- ---------------------------------------------------------------------------
-- Globals access
--
-- Vanilla exposes getglobal(); newer Lua exposes _G. Resolve once instead of
-- assuming either is present in this runtime.
-- ---------------------------------------------------------------------------
local _getglobal = getglobal
if not _getglobal then
  _getglobal = function(name)
    if _G then return _G[name] end
    return nil
  end
end

-- The thread's globals table, read directly: U.G runs in nearly every refresh,
-- and type() is a Lua wrapper on this client (lua.type_is_client_lua_wrapper),
-- so neither a type() check nor a pcall'd getglobal belongs on that path.
-- Indexing honours the same metamethods getglobal does.
local globalsTable
if getfenv then
  local ok, env = pcall(getfenv, 0)
  if ok and env then globalsTable = env end
end
if not globalsTable and _G then globalsTable = _G end

-- U.gOverride is nil in normal play. "/uui party test" (modules/partytest.lua)
-- sets it to a name -> function table so UnrealUI's own reads see a fake
-- party; other addons and the client never see it.
function U.G(name)
  if name == nil then return nil end
  local override = U.gOverride
  if override and override[name] then return override[name] end
  if globalsTable then return globalsTable[name] end
  if type(name) ~= "string" then return nil end
  local ok, value = pcall(_getglobal, name)
  if ok then return value end
  return nil
end

-- Writing a global has the same ambiguity: `_G` is optional here, so the write
-- goes through setglobal when the client provides it. Callers that depend on
-- the write landing must read it back with U.G rather than trust the pcall,
-- which only reports that the call itself did not error.
local _setglobal = setglobal
if not _setglobal then
  _setglobal = function(name, value)
    if _G then _G[name] = value end
  end
end

function U.SetG(name, value)
  if type(name) ~= "string" then return false end
  return pcall(_setglobal, name, value)
end

-- ---------------------------------------------------------------------------
-- Output / debug
-- ---------------------------------------------------------------------------
local function Output(text)
  local frame = U.G("DEFAULT_CHAT_FRAME")
  if frame and frame.AddMessage then
    pcall(frame.AddMessage, frame, text)
  end
end

-- Every chat line carries the same brand prefix: "Unreal" white, "UI" accent.
local CHAT_PREFIX = "|cffffffffUnreal |cfff5ae0aUI|r"

function U.Print(msg)
  Output(CHAT_PREFIX .. " |cffb3b3b3: " .. tostring(msg) .. "|r")
end

function U.PrintLoaded(msg)
  Output(CHAT_PREFIX .. " |cffb3b3b3: " .. tostring(msg) .. "|r")
end

function U.Error(msg)
  Output(CHAT_PREFIX .. " |cffff5555error|r: " .. tostring(msg))
end

-- Debug output is opt-in and survives config not being loaded yet.
function U.Debug(msg)
  if not U.db or not U.db.debug then return end
  Output(CHAT_PREFIX .. " |cff888888debug|r: " .. tostring(msg))
end

-- ---------------------------------------------------------------------------
-- Module registry
--
-- Modules are plain tables with optional OnInit (ADDON_LOADED, config ready)
-- and OnEnable (PLAYER_LOGIN, world objects ready) methods. Keeping the two
-- phases apart means a module never has to guess whether SavedVariables or the
-- stock UI already exist.
-- ---------------------------------------------------------------------------
function U.RegisterModule(name, module)
  if type(name) ~= "string" then
    U.Error("RegisterModule requires a name")
    return nil
  end
  if U.modules[name] then
    U.Error("module already registered: " .. name)
    return U.modules[name]
  end

  module = module or {}
  module.moduleName = name
  U.modules[name] = module
  table.insert(U.moduleOrder, name)
  return module
end

function U.GetModule(name)
  return U.modules[name]
end

local function RunModulePhase(phase)
  local i
  for i = 1, table.getn(U.moduleOrder) do
    local name = U.moduleOrder[i]
    local module = U.modules[name]
    if module and type(module[phase]) == "function" then
      local ok, err = pcall(module[phase], module)
      if not ok then
        U.Error(name .. "." .. phase .. ": " .. tostring(err))
      else
        U.Debug(name .. "." .. phase .. " ok")
      end
    end
  end
end

-- ---------------------------------------------------------------------------
-- Event dispatch
--
-- knowledge.json / scripts.handler_arguments_direct: this client does not
-- consistently populate the legacy `this` / `event` / `arg1` globals, and may
-- instead pass handler arguments directly. The shape is not guaranteed, so
-- resolve all three observed forms rather than committing to one:
--
--   handler(event, a1, ...)        -- direct, event first
--   handler(self, event, a1, ...)  -- direct, self first
--   handler()                      -- legacy globals
--
-- Every unrealUI event consumer goes through here so the ambiguity is handled
-- once instead of in each module.
-- ---------------------------------------------------------------------------
local listeners = {}   -- event -> array of callbacks
local dispatcher = CreateFrame("Frame", "UnrealUIDispatcher", UIParent)

-- Records which handler shape actually arrived, so /uui debug can report the
-- measured behaviour instead of restating the assumption.
U.handlerShape = "unknown"

local function ResolveEvent(a, b)
  if type(a) == "string" then
    return a, 1
  end
  if type(b) == "string" then
    return b, 2
  end
  return U.G("event"), 0
end

dispatcher:SetScript("OnEvent", function(a, b, c, d, e, f, g, h, i, j)
  -- This client's documented shape (self, event, ...) is recognised by
  -- identity, without the two type() calls ResolveEvent makes.
  local event, shape
  if a == dispatcher and b ~= nil then
    event, shape = b, 2
  else
    event, shape = ResolveEvent(a, b)
  end
  if not event then return end

  local a1, a2, a3, a4, a5, a6, a7, a8
  if shape == 1 then
    U.handlerShape = "direct-event-first"
    a1, a2, a3, a4, a5, a6, a7, a8 = b, c, d, e, f, g, h, i
  elseif shape == 2 then
    U.handlerShape = "direct-self-first"
    a1, a2, a3, a4, a5, a6, a7, a8 = c, d, e, f, g, h, i, j
  else
    U.handlerShape = "legacy-globals"
    a1, a2, a3, a4 = U.G("arg1"), U.G("arg2"), U.G("arg3"), U.G("arg4")
    a5, a6, a7, a8 = U.G("arg5"), U.G("arg6"), U.G("arg7"), U.G("arg8")
  end

  -- core/perf.lua's frame-time recorder. Off by default: one boolean read per
  -- dispatched event when nobody is measuring.
  if U.perfActive then U.PerfEvent(event, a1) end

  local list = listeners[event]
  if not list then return end

  -- A handler is allowed to unregister itself, which shrinks `list` while this
  -- loop is still running against the length it started with.
  local n
  for n = 1, table.getn(list) do
    local callback = list[n]
    if callback then
      local ok, err = pcall(callback, event, a1, a2, a3, a4, a5, a6, a7, a8)
      if not ok then
        U.Error(event .. " handler: " .. tostring(err))
      end
    end
  end
end)

-- Registering an event only proves the client accepted the call, never that the
-- event fires or carries the expected arguments. Consumers must tolerate both.
function U.RegisterEvent(event, callback)
  if type(event) ~= "string" or type(callback) ~= "function" then return end

  if not listeners[event] then
    listeners[event] = {}
    local ok, err = pcall(dispatcher.RegisterEvent, dispatcher, event)
    if not ok then
      listeners[event] = nil
      U.Error("RegisterEvent(" .. event .. "): " .. tostring(err))
      return
    end
  end

  table.insert(listeners[event], callback)
end

-- Runs UnrealUI's own handlers for `event` as if the client had raised it.
-- Test previews only ("/uui party test"); the client is not involved.
function U.FireListeners(event, a1, a2)
  local list = listeners[event]
  if not list then return end
  local n
  for n = 1, table.getn(list) do
    local callback = list[n]
    if callback then
      local ok, err = pcall(callback, event, a1, a2)
      if not ok then U.Error(event .. " handler: " .. tostring(err)) end
    end
  end
end

function U.UnregisterEvent(event, callback)
  local list = listeners[event]
  if not list then return end

  local n
  for n = table.getn(list), 1, -1 do
    if list[n] == callback then table.remove(list, n) end
  end

  if table.getn(list) == 0 then
    listeners[event] = nil
    pcall(dispatcher.UnregisterEvent, dispatcher, event)
  end
end

-- ---------------------------------------------------------------------------
-- Action-press notification
--
-- Not a client event: this client fires SPELLCAST_STOP with no arguments at all
-- and SPELLCAST_START only for a spell that has a cast time, so an instant
-- spell's identity exists nowhere except in the action slot that was pressed.
-- modules/actionbar.lua calls U.NotifyActionUsed with that slot just before it
-- hands the press to UseAction, and every listener registered here is told.
--
-- It lives in the event layer rather than in one module because more than one
-- feature reconstructs the player's own cast from it -- modules/hots.lua stamps
-- a heal over time, modules/healpredict.lua opens an incoming-heal prediction --
-- and neither may own a global the other one needs.
-- ---------------------------------------------------------------------------
local actionListeners = {}

function U.RegisterActionUsed(callback)
  if type(callback) ~= "function" then return end
  table.insert(actionListeners, callback)
end

-- Every listener is called even when an earlier one errors: one module's bad
-- state must not silence another's cast tracking.
function U.NotifyActionUsed(slot)
  local n
  for n = 1, table.getn(actionListeners) do
    local ok, err = pcall(actionListeners[n], slot)
    if not ok then
      U.Error("action-used handler: " .. tostring(err))
    end
  end
end

-- ---------------------------------------------------------------------------
-- Shared OnUpdate driver
--
-- knowledge.json / scripts.child_onupdate_unreliable: freshly created child
-- frames do not reliably receive OnUpdate ticks. unrealUI therefore runs one
-- driver, created with the addon at load time, and gives modules throttled
-- callbacks on it instead of each module attaching its own OnUpdate to a frame
-- it just built. Modules must still initialise visible state synchronously and
-- treat OnUpdate purely as a refresh path.
-- ---------------------------------------------------------------------------
-- Two lists: interval-0 updaters run on every rendered frame, timed ones only
-- once their due time passes. The timed list is walked only when its earliest
-- deadline is reached, so a permanent every-frame consumer no longer drags
-- every 0.1-2s timer through the per-frame path (the single walk was 11% of
-- all idle Lua, perf.addon_instruction_share_sampling). byId makes the
-- frequent unregister of an absent id a single lookup.
local frameUpdaters = {}
local timedUpdaters = {}
local updaterById = {}
U.ticks = 0

-- knowledge.json / scripts.onupdate_elapsed_only_via_arg1: this client passes
-- NO arguments to an OnUpdate handler at all -- a focused probe measured
-- a=nil, b=nil on 804 of 804 consecutive ticks, with the frame delta available
-- only through the legacy global arg1. arg1 is also the shared event-argument
-- global that every OnEvent dispatch overwrites, so resolving elapsed from it
-- couples every throttled refresh in the addon to whatever the last event left
-- behind. A non-numeric arg1 (any CHAT_MSG_* payload is a string) resolves to
-- 0, and because the accumulator only ever advances by that value, a run of
-- those stalls every interval > 0 updater indefinitely -- the action bar range
-- tint, the cooldown countdown and the slot sweep all freeze while interval 0
-- updaters keep running. A stale numeric arg1 is just as wrong in the other
-- direction (ACTIONBAR_SLOT_CHANGED delivered 12 in a probe run).
--
-- GetTime is the client's own monotonic clock (api.json / core.time.v1) and is
-- already what the cooldown maths in modules/actionbar.lua is measured against;
-- the same probe read it 804 times across 6.007s and its deltas summed to the
-- wall time exactly. The driver therefore derives elapsed from successive
-- GetTime readings and does not consult arg1 at all. The argument and arg1
-- paths are kept only as fallbacks for a client that supplies them while
-- lacking GetTime.
local _GetTime = GetTime
local lastTickAt
local clockVerified = false

local getTimeIsFunction = type(_GetTime) == "function"

local function ResolveElapsed(a, b)
  if getTimeIsFunction then
    local ok, now = true, nil
    if clockVerified then
      now = _GetTime()
    else
      ok, now = pcall(_GetTime)
      if ok and type(now) == "number" then clockVerified = true
      else ok = false end
    end
    if ok and now then
      local delta = 0
      if lastTickAt then delta = now - lastTickAt end
      lastTickAt = now
      -- The clock restarts across a reload and the client can hitch, so a
      -- backwards step contributes nothing and a long stall is capped rather
      -- than dumped into every accumulator at once.
      if delta < 0 then delta = 0 end
      if delta > 1 then delta = 1 end
      return delta
    end
  end
  if type(a) == "number" then return a end
  if type(b) == "number" then return b end
  local legacy = U.G("arg1")
  if type(legacy) == "number" then return legacy end
  return 0
end

-- The driver still receives every rendered frame because active animations
-- can request interval 0, but normal HUD timers are much slower. Keep one
-- monotonic scheduler clock and remember the earliest due timed callback so a
-- high-FPS client does not walk every registered 0.1-2s timer on all the
-- intervening frames. Each timed entry stores its absolute due time, so a new
-- registration never inherits time that elapsed before it existed.
local schedulerClock = 0
local nextUpdateAt = nil

-- Recorder brackets (core/perf.lua) only while /uui perf is running. Two
-- things are measured by bracketing the call: which updaters ran inside this
-- frame -- there is no intra-frame profiler here, but the delta the NEXT tick
-- reports describes this frame, so core/perf.lua credits whatever fired in it
-- -- and how much Lua heap each one leaves behind, which is the thing a
-- periodic collection pause is made of.
local function RunUpdater(entry)
  local perf = U.perfActive
  if perf and U.PerfUpdater then U.PerfUpdater(entry.id) end
  local ok, err = pcall(entry.callback, entry.interval)
  if perf and U.PerfUpdaterEnd then U.PerfUpdaterEnd() end
  if not ok then
    U.Error("updater " .. tostring(entry.id) .. ": " .. tostring(err))
  end
end

dispatcher:SetScript("OnUpdate", function(a, b)
  local elapsed = ResolveElapsed(a, b)
  local tick = U.ticks + 1
  U.ticks = tick
  local clock = schedulerClock + elapsed
  schedulerClock = clock

  -- This delta is the only frame-time measurement this client can produce
  -- (debugprofilestop is a documented no-op here), so the recorder reads it
  -- before any updater has had a chance to add to the next one.
  if U.perfActive then U.PerfTick(elapsed) end

  -- A callback may unregister itself or another entry, so entries can
  -- disappear mid-loop. Check the current slot after a callback: if that
  -- entry removed itself, the item shifted into its place is still visited
  -- rather than being skipped for this pass. An updater registered by another
  -- updater starts on the next driver frame; event registrations made between
  -- frames remain eligible immediately on the next frame.
  local list = frameUpdaters
  local n = 1
  local entry = list[1]
  while entry do
    if entry.registeredTick < tick then RunUpdater(entry) end
    if list[n] == entry then n = n + 1 end
    entry = list[n]
  end

  if nextUpdateAt == nil or clock < nextUpdateAt then return end

  list = timedUpdaters
  n = 1
  entry = list[1]
  while entry do
    if entry.registeredTick < tick and clock >= entry.dueAt then
      -- Carry the overshoot instead of restarting from now. Restarting locked
      -- the equal-interval consumers together: unitframes.refresh,
      -- auras.refresh and actionbar.state are all 0.2s and were all
      -- registered inside the same OnEnable frame, so they crossed the
      -- threshold on the same tick and stayed in phase for the rest of the
      -- session. Advancing by the interval keeps the offsets RegisterUpdate
      -- assigns below. After a load stall the deadline can be several
      -- intervals behind; firing once and dropping the backlog is right for
      -- every consumer here -- they all recompute current state rather than
      -- integrate -- and it stops a hitch being followed by a catch-up burst.
      local interval = entry.interval
      local dueAt = entry.dueAt + interval
      if dueAt <= clock then dueAt = clock + interval end
      entry.dueAt = dueAt
      RunUpdater(entry)
    end
    if list[n] == entry then n = n + 1 end
    entry = list[n]
  end

  -- Recompute only after a due pass. Registration can add a sooner deadline
  -- directly; unregistration may leave one harmless early wake, at which point
  -- this pass corrects it. With no timed callbacks the driver avoids timer
  -- work altogether until the next registration.
  local nextAt = nil
  for n = 1, table.getn(list) do
    local dueAt = list[n].dueAt
    if nextAt == nil or dueAt < nextAt then nextAt = dueAt end
  end
  nextUpdateAt = nextAt
end)

-- Spreads registrations across their own interval so two consumers asking for
-- the same rate do not land on the same render tick. The multiplier is the
-- fractional golden ratio, which is the standard low-discrepancy choice: any
-- number of registrations stays about as evenly spread as it can be, without
-- needing to know how many there will be. Deterministic, so the layout is the
-- same every session and a measurement stays reproducible.
local registrationCount = 0

local function NextPhase(interval)
  registrationCount = registrationCount + 1
  if interval <= 0 then return 0 end
  return interval * math.mod(registrationCount * 0.6180339887, 1)
end

-- interval is a throttle in seconds; 0 means every tick.
function U.RegisterUpdate(id, interval, callback)
  if type(callback) ~= "function" then return end
  U.UnregisterUpdate(id)
  interval = tonumber(interval) or 0
  if interval < 0 then interval = 0 end
  local phase = NextPhase(interval)
  local entry = {
    id = id,
    interval = interval,
    registeredTick = U.ticks,
    callback = callback,
  }
  if id ~= nil then updaterById[id] = entry end

  if interval <= 0 then
    entry.list = frameUpdaters
    table.insert(frameUpdaters, entry)
    return
  end

  -- Starting part-way through the interval both offsets the first fire and,
  -- because the timed pass advances by the interval rather than restarting,
  -- keeps that offset for every fire after it.
  local dueAt = schedulerClock + (interval - phase)
  entry.dueAt = dueAt
  entry.list = timedUpdaters
  table.insert(timedUpdaters, entry)
  if nextUpdateAt == nil or dueAt < nextUpdateAt then
    nextUpdateAt = dueAt
  end
end

function U.UnregisterUpdate(id)
  if id == nil then return end
  local entry = updaterById[id]
  if not entry then return end
  updaterById[id] = nil
  local list = entry.list
  local n
  for n = table.getn(list), 1, -1 do
    if list[n] == entry then
      table.remove(list, n)
      return
    end
  end
end

-- True while `id` is registered; lets a caller skip a redundant re-register.
function U.IsUpdateRegistered(id)
  return id ~= nil and updaterById[id] ~= nil
end

-- Runs `fn` once on the next shared-driver tick instead of inline, and drops
-- itself again. Post-hooked native handlers run unrealUI's callback
-- synchronously, inside a native call chain that has not necessarily finished
-- mutating the objects the callback reads or touches. Two separate cases need
-- that gap: USER_CONFIRMED_INGAME, the client crashed natively when Remove
-- Friend re-styled the row list from inside FriendsList_Update; and a native
-- handler that updates its own widget state after its script returns is still
-- reporting the pre-click state to an inline hook. A later call with the same
-- id replaces the pending one rather than queueing a second.
--
-- Event storms (UNIT_AURA, roster) call this many times a frame: a pending id
-- only has its function swapped, and each id's runner is built once, so a
-- repeated call allocates nothing.
U.deferredFns = {}
U.deferRunners = {}

function U.DeferOnce(id, fn)
  if type(fn) ~= "function" then return end
  -- No id: a key of its own, so it still runs once and drops itself.
  if id == nil then id = {} end
  U.deferredFns[id] = fn
  local entry = updaterById[id]
  if entry and entry.deferred then return end
  local runner = U.deferRunners[id]
  if not runner then
    runner = function()
      U.UnregisterUpdate(id)
      local pending = U.deferredFns[id]
      U.deferredFns[id] = nil
      if type(id) == "table" then U.deferRunners[id] = nil end
      if not pending then return end
      local ok, err = pcall(pending)
      if not ok then U.Error("deferred " .. tostring(id) .. ": " .. tostring(err)) end
    end
    U.deferRunners[id] = runner
  end
  U.RegisterUpdate(id, 0, runner)
  entry = updaterById[id]
  if entry then entry.deferred = true end
end

-- ---------------------------------------------------------------------------
-- Bootstrap
--
-- ADDON_LOADED, PLAYER_LOGIN and PLAYER_ENTERING_WORLD are all only
-- EXISTENCE_ONLY in the compact evidence (events.json) -- RegisterEvent was
-- accepted, but none of them appear in the observed-event set, so none can be
-- treated as a guaranteed trigger on this client.
--
-- Both phases are therefore idempotent and reachable from any of the events or
-- from the shared OnUpdate driver. Whichever arrives first wins; the rest are
-- no-ops. `initialised` guards the config load specifically, because running it
-- twice would re-validate a table modules already hold references into.
-- ---------------------------------------------------------------------------
local initialised = false

local function Initialise()
  if initialised then return end
  initialised = true

  U.LoadConfig()       -- core/config.lua
  -- modules/performance.lua; one load, armed by /uui perf login.
  if type(U.StartLoginProfile) == "function" then U.StartLoginProfile() end
  -- core/locale.lua; must precede every module-owned UI creation, because a
  -- label is translated once when it is built and never re-read afterwards.
  U.LoadLanguage()
  U.LoadThemeStyle()   -- core/theme.lua; must precede module-owned UI creation
  -- core/unitframestyle.lua; resolves which unit-frame style this session
  -- draws, so a module that branches on it does so before it builds a frame.
  U.LoadUnitFrameStyle()
  RunModulePhase("OnInit")
  U.Debug("config loaded, modules initialised")
end

local function Enable()
  Initialise()
  if U.ready then return end
  U.ready = true

  if U.startupSettleEnabled and type(U.ShowStartupLoading) == "function" then
    U.ShowStartupLoading()
  end
  RunModulePhase("OnEnable")
  -- Test path matching PandaUI: suppress after every module has registered
  -- its stock widgets, in this same bootstrap pass.
  if not U.startupSettleEnabled and
     type(U.ReapplyNativeSuppression) == "function" then
    U.ReapplyNativeSuppression()
  end
  U.Debug("modules enabled (handler shape: " .. U.handlerShape .. ")")
  U.PrintLoaded(U.L("BOOT_LOADED", U.version))
end

-- Folder-name casing is not worth trusting; compare case-insensitively.
U.RegisterEvent("ADDON_LOADED", function(event, addon)
  if type(addon) == "string" and string.lower(addon) == "unrealui" then
    Initialise()
  end
end)

U.RegisterEvent("PLAYER_LOGIN", Enable)
U.RegisterEvent("PLAYER_ENTERING_WORLD", Enable)

U.RegisterUpdate("core.bootstrap-fallback", 1, function()
  Enable()
  U.UnregisterUpdate("core.bootstrap-fallback")
end)
