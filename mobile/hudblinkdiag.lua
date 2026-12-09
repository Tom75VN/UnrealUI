-- unrealUI :: mobile/hudblinkdiag.lua (temporary: HUD blinking after a quest turn-in)
--
-- User report 2026-12-09: after a quest turn-in the movement stick, an action
-- bar and a HUD shortcut kept blinking until the game menu was opened. This
-- records, every frame, only what changed in the mobile HUD's own state and in
-- the client frames it follows, into UnrealUIDiagDB.hudBlink. Read-only.
--
-- Started by unrealQuest's /uq hudtest (through U.HudBlinkTest.Start), or alone
-- with /uui hudtest [seconds|stop]. unrealQuest's half (its SavedVariables,
-- section hudBlinkTest) has the dialogue state and who called Show/Hide.

if not UnrealUIMobile or not UnrealUI then return end

local U, M = UnrealUI, UnrealUIMobile

local T = { limit = 1500, active = false, id = "mobilehudblink" }
U.HudBlinkTest = T

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Ask(object, method)
  if not object then return false, nil end
  local fn = object[method]
  if type(fn) ~= "function" then return false, nil end
  local ok, value = pcall(fn, object)
  if not ok then return false, nil end
  return true, value
end

local function On(value)
  return value and value ~= 0 and true or false
end

-- "-" missing, "0" hidden, "h" shown under a hidden parent, "a" visible at
-- alpha 0, "v" visible.
local function State(frame)
  if type(frame) == "string" then frame = Global(frame) end
  if not frame then return "-" end
  local _, shown = Ask(frame, "IsShown")
  if not On(shown) then return "0" end
  local _, visible = Ask(frame, "IsVisible")
  if not On(visible) then return "h" end
  local _, alpha = Ask(frame, "GetAlpha")
  if type(alpha) == "number" and alpha < 0.05 then return "a" end
  return "v"
end

-- "Parent:1>Grandparent:0>..." up to eight levels (1 shown, 0 hidden).
local function Chain(name)
  local frame = Global(name)
  if not frame then return "-" end
  local parts, depth = {}, 0
  while depth < 8 do
    local _, parent = Ask(frame, "GetParent")
    if not parent then break end
    local _, label = Ask(parent, "GetName")
    if type(label) ~= "string" or label == "" then label = "?" end
    local _, shown = Ask(parent, "IsShown")
    table.insert(parts, label .. ":" .. (On(shown) and "1" or "0"))
    frame = parent
    depth = depth + 1
  end
  if table.getn(parts) == 0 then return "root" end
  return table.concat(parts, ">")
end

local function Flag(value)
  return value and "1" or "0"
end

local function Try(fn)
  if type(fn) ~= "function" then return "?" end
  local ok, value = pcall(fn)
  if not ok then return "err" end
  return Flag(value)
end

local function DialogFlag(dialog, method)
  if type(dialog[method]) ~= "function" then return "?" end
  local ok, value = pcall(dialog[method], dialog)
  if not ok then return "err" end
  return Flag(value)
end

-- Key -> one string; a line is written whenever a key's string changes.
function T.Snapshot()
  local snap = {}
  local stick = M.moveStick
  if stick then
    snap.stick = "native=" .. State(stick.native) .. " art=" .. State(stick.art)
      .. " suppressed=" .. Flag(stick.suppressed) .. " moving=" .. Flag(stick.moving)
      .. " editing=" .. Flag(stick.editing)
  else
    snap.stick = "none"
  end
  local arc = M.hudArc
  if arc then
    snap.arc = "art=" .. State("UnrealUIMobileHudArc") .. " replaced=" .. Try(arc.Replaced)
      .. " free=" .. Try(arc.Free) .. " reshowing=" .. Flag(arc.reshowing)
  end
  snap.native = "AB1=" .. State("ActionButton1") .. " BAB1=" .. State("BonusActionButton1")
    .. " MMB=" .. State("MainMenuBar") .. " jump=" .. State("JumpButton")
    .. " target=" .. State("NearestTargetButton") .. " RS=" .. State("RightThumbstick")
  snap.chainAB1 = Chain("ActionButton1")
  snap.chainStick = Chain("LeftThumbstick")
  snap.chat = "full=" .. Flag(M.chat and M.chat.full)
  local qa = M.quickActions
  snap.quick = "open=" .. (qa and Try(qa.IsOpen) or "?")
    .. " anchor=" .. State("UnrealUIMobileQuickMenuAnchor")
    .. " menu=" .. State("UnrealUIMobileQuickMenu")
  local dialogs = M.dialog and M.dialog.all
  if type(dialogs) == "table" then
    local parts, i = {}, nil
    for i = 1, table.getn(dialogs) do
      local d = dialogs[i]
      local name = d.spec and d.spec.name or tostring(i)
      table.insert(parts, name .. "(shown=" .. DialogFlag(d, "Shown")
        .. " replaced=" .. DialogFlag(d, "Replaced") .. " native=" .. DialogFlag(d, "NativeShown")
        .. " failed=" .. Flag(d.failed) .. ")")
    end
    snap.dialogs = table.concat(parts, " ")
  end
  snap.windows = "menu=" .. State("GameMenuFrame") .. " quest=" .. State("QuestFrame")
    .. " gossip=" .. State("GossipFrame") .. " uq=" .. State("UnrealQuestDialogueFrame")
  return snap
end

local function Store()
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  return UnrealUIDiagDB
end

function T.Write(key, value)
  T.count = T.count + 1
  if T.count > T.limit then
    T.dropped = T.dropped + 1
    return
  end
  local text = string.format("%.3f %s %s", GetTime() - T.startedAt, key, tostring(value))
  table.insert(T.record.lines, (string.gsub(text, "\\", "/")))
end

function T.Sample()
  if not T.active then return end
  if GetTime() >= T.untilAt then
    T.Stop("time")
    return
  end
  local ok, snap = pcall(T.Snapshot)
  if not ok then
    T.Write("error", snap)
    T.Stop("error")
    return
  end
  local key, value
  for key, value in pairs(snap) do
    local last = T.last[key]
    if value ~= last then
      if last then T.flips[key] = (T.flips[key] or 0) + 1 end
      T.last[key] = value
      T.Write(key, value)
    end
  end
end

function T.Start(seconds)
  if T.active then T.Stop("restart") end
  seconds = tonumber(seconds) or 120
  if seconds < 10 then seconds = 10 elseif seconds > 600 then seconds = 600 end
  T.startedAt = GetTime()
  T.untilAt = T.startedAt + seconds
  T.count, T.dropped = 0, 0
  T.last, T.flips = {}, {}
  T.record = { lines = {}, seconds = seconds,
    savedAt = U.DiagnosticStamp and U.DiagnosticStamp() or "?" }
  Store().hudBlink = T.record
  T.active = true
  T.Sample()
  M.RegisterUpdate(T.id, 0, T.Sample)
  return true
end

function T.Stop(reason)
  if not T.active then return false end
  T.active = false
  M.UnregisterUpdate(T.id)
  local flips, key, count = {}, nil, nil
  for key, count in pairs(T.flips) do table.insert(flips, key .. "=" .. count) end
  table.sort(flips)
  T.record.summary = "reason=" .. tostring(reason) .. " lines=" .. T.count
    .. " dropped=" .. T.dropped .. " flips: " .. table.concat(flips, " ")
  T.record.stoppedAt = U.DiagnosticStamp and U.DiagnosticStamp() or "?"
  return true
end
