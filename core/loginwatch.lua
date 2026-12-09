-- unrealUI :: core/loginwatch.lua
--
-- Always-on login freeze recorder (user request 2026-12-09).
--
-- Some logins (Totom, Stormwind, desktop and MuMu) run at ~1 fps for ~30 s.
-- One capture (MuMu, UnrealRuntimeProbe maplogincpu) showed 150 ms frames
-- from the first second, then frames doubling 1.3 -> 2.2 -> 4.4 -> 8.8 -> 18 s,
-- then 60 fps; six other logins were clean, so it cannot be reproduced on
-- demand. This file watches every login instead and keeps only the ones that
-- froze, with what is needed to tell client work from addon Lua:
--
--   * every frame >= LONG_MS: its length, the Lua heap at its end, and how
--     many Lua instruction samples ran inside it, split by addon. A long frame
--     with ~0 samples is client C work (loading, rendering, GC is not counted);
--     one with hundreds is Lua, and the split names the addon.
--   * uptime = GetTime at the first frame, zone, heap trend. GetTime's origin
--     is not the client start: MuMu read 5153 s about 8 minutes after a fresh
--     game launch (2026-12-09), so compare it between logins of one session
--     only.
--
-- Sampling is a count hook every HOOK_EVERY Lua instructions (one getinfo per
-- sample, ~35 a second at login: no measurable cost), only for WINDOW seconds.
-- It replaces the client's own call hook ("external hook",
-- knowledge.json / lua.client_external_call_hook) and puts it back through
-- SetupHook at the end, as modules/performance.lua does. A Lua hook someone
-- else installed (a probe) is never replaced: frames are still recorded.
--
-- Output, UnrealUIDiagDB (SavedVariables, written on logout / reload):
--   loginLast     summary of the latest login, kept or not (proves it ran),
--                 with its character and long-frame list: a short hitch
--                 (LONG_MS..FREEZE_MS) shows here even when nothing is kept
--   loginFreezes  the last KEEP logins whose frames >= FREEZE_MS add up to
--                 KEEP_SLOW_SECONDS or more, with the long-frame list
--
-- LONG_MS was 250 until a felt "small freeze" (Balou, MuMu, 2026-12-09)
-- logged worst 182 ms and no long frame; 150 catches such hitches.
--
-- One top-level local (LW) besides U. SavedVariables load after this file
-- runs, so data is attached to UnrealUIDiagDB only when the window closes.

local U = UnrealUI

local LW = {
  WINDOW = 90,
  LONG_MS = 150,
  FREEZE_MS = 1000,
  KEEP_SLOW_SECONDS = 4,
  KEEP = 5,
  MAX_LONG = 60,
  TOP_ADDONS = 3,
  HOOK_EVERY = 100000,
  frameSamples = 0,
  frameOwners = {},
  owner = {},
  state = nil,
  done = false,
}

function LW.Heap()
  if type(gcinfo) ~= "function" then return nil end
  local ok, kb = pcall(gcinfo)
  if ok then return kb end
  return nil
end

-- "@Interface\AddOns\unrealQuest\x.lua" -> "unrealQuest"; anything else
-- (FrameXML, the client's "_g" chunk) is the client's Lua.
function LW.Owner(source)
  local name = LW.owner[source]
  if name then return name end
  local _, _, addon = string.find(source, "AddOns[/\\]([^/\\]+)[/\\]")
  name = addon or "client"
  LW.owner[source] = name
  return name
end

-- Must never raise.
function LW.Hook()
  local info = debug.getinfo(2, "S")
  local name = info and info.source and LW.Owner(info.source) or "?"
  LW.frameSamples = LW.frameSamples + 1
  LW.frameOwners[name] = (LW.frameOwners[name] or 0) + 1
end

function LW.HasDebug()
  return type(debug) == "table" and type(debug.sethook) == "function" and
         type(debug.gethook) == "function" and type(debug.getinfo) == "function"
end

function LW.StartHook(st)
  if not LW.HasDebug() then
    st.hook = "none"
    return
  end
  local ok, existing = pcall(debug.gethook)
  if ok and type(existing) == "function" then
    st.hook = "busy"
    return
  end
  st.clientHook = ok and existing == "external hook"
  if pcall(debug.sethook, LW.Hook, "", LW.HOOK_EVERY) then
    st.hook = "on"
  else
    st.hook = "failed"
  end
end

function LW.StopHook(st)
  if st.hook ~= "on" or not LW.HasDebug() then return end
  local ok, existing = pcall(debug.gethook)
  if not (ok and existing == LW.Hook) then
    st.hook = "lost"
    return
  end
  pcall(debug.sethook)
  if st.clientHook then
    local setup = U and U.G and U.G("SetupHook")
    if type(setup) == "function" then pcall(setup) end
  end
end

function LW.TopOwners()
  local list = {}
  local name, n
  for name, n in pairs(LW.frameOwners) do table.insert(list, { name, n }) end
  table.sort(list, function(a, b) return a[2] > b[2] end)
  local out = {}
  local i
  for i = 1, math.min(LW.TOP_ADDONS, table.getn(list)) do
    table.insert(out, list[i][1] .. "=" .. list[i][2])
  end
  return table.concat(out, " ")
end

function LW.ResetFrame()
  if LW.frameSamples == 0 then return end
  LW.frameSamples = 0
  local name
  for name in pairs(LW.frameOwners) do LW.frameOwners[name] = nil end
end

function LW.Begin(now)
  local st = {
    startedAt = now, last = now, frames = 0,
    slowSeconds = 0, worstMs = 0, long = {},
    heapStartKb = LW.Heap(), heapMaxKb = nil, heapMinKb = nil,
  }
  LW.state = st
  LW.StartHook(st)
  LW.ResetFrame()
end

function LW.Zone()
  if type(GetRealZoneText) ~= "function" then return nil end
  local ok, zone = pcall(GetRealZoneText)
  if ok then return zone end
  return nil
end

function LW.Character()
  if type(UnitName) ~= "function" then return nil end
  local ok, name = pcall(UnitName, "player")
  if ok then return name end
  return nil
end

function LW.Platform()
  if type(IsAndroidClient) ~= "function" then return "desktop" end
  local ok, android = pcall(IsAndroidClient)
  if ok and android then return "android" end
  return "desktop"
end

function LW.Finish(reason)
  local st = LW.state
  if not st or LW.done then return end
  LW.done = true
  LW.state = nil
  LW.StopHook(st)
  LW.ResetFrame()
  if LW.driver then LW.driver:SetScript("OnUpdate", nil) end

  local stamp = U and U.DiagnosticStamp and U.DiagnosticStamp() or "?"
  local summary = {
    at = stamp,
    reason = reason,
    character = LW.Character(),
    platform = LW.Platform(),
    zone = LW.Zone(),
    uptime = math.floor(st.startedAt + 0.5),
    seconds = math.floor((st.last - st.startedAt) * 10 + 0.5) / 10,
    frames = st.frames,
    slowSeconds = math.floor(st.slowSeconds * 10 + 0.5) / 10,
    worstMs = st.worstMs,
    longFrames = table.getn(st.long),
    heapStartKb = st.heapStartKb,
    heapMinKb = st.heapMinKb,
    heapMaxKb = st.heapMaxKb,
    heapEndKb = LW.Heap(),
    hook = st.hook,
    long = st.long,
  }
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  UnrealUIDiagDB.loginLast = summary
  if st.slowSeconds < LW.KEEP_SLOW_SECONDS then return end

  local kept = UnrealUIDiagDB.loginFreezes
  if type(kept) ~= "table" then
    kept = {}
    UnrealUIDiagDB.loginFreezes = kept
  end
  table.insert(kept, summary)
  while table.getn(kept) > LW.KEEP do table.remove(kept, 1) end
end

function LW.OnUpdate()
  local now = GetTime()
  local st = LW.state
  if not st then
    -- GetTime reads 0 while loading; the first real frame opens the window.
    if LW.done or not now or now <= 0 then return end
    LW.Begin(now)
    return
  end
  local ms = math.floor((now - st.last) * 1000 + 0.5)
  st.last = now
  st.frames = st.frames + 1
  if ms > st.worstMs then st.worstMs = ms end
  if ms >= LW.LONG_MS then
    local heap = LW.Heap()
    if heap then
      if not st.heapMaxKb or heap > st.heapMaxKb then st.heapMaxKb = heap end
      if not st.heapMinKb or heap < st.heapMinKb then st.heapMinKb = heap end
    end
    if ms >= LW.FREEZE_MS then st.slowSeconds = st.slowSeconds + ms / 1000 end
    if table.getn(st.long) < LW.MAX_LONG then
      table.insert(st.long, {
        t = math.floor((now - st.startedAt) * 10 + 0.5) / 10,
        ms = ms,
        heapKb = heap,
        lua = LW.frameSamples,
        by = LW.TopOwners(),
      })
    end
  end
  LW.ResetFrame()
  if now - st.startedAt >= LW.WINDOW then LW.Finish("window") end
end

-- No parent: keeps ticking while a full-screen map hides UIParent.
LW.driver = CreateFrame("Frame")
LW.driver:SetScript("OnUpdate", LW.OnUpdate)
LW.driver:RegisterEvent("PLAYER_LOGOUT")
LW.driver:SetScript("OnEvent", function()
  LW.Finish("logout")
end)

U.LoginWatch = LW
