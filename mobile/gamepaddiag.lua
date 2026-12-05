-- unrealUI :: mobile/gamepaddiag.lua (temporary: controller API capture)
--
-- Records what the client's gamepad functions return while a controller is
-- used, in UnrealUIDiagDB.mobileGamepad. Read-only: calls no setter.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local pad = M.gamepad
if not pad then return end

local D = { limit = 120, period = 0.5, bindAt = nil }

local FUNCTIONS = {
  "IsGamepadConnected", "IsGamepadActive", "IsGamepadCursorActive",
  "IsGamepadGroundAim", "GetGamepadControllerName", "GetGamepadGlyphStyle",
  "GetGamepadHeldModifiers", "GetGamepadButtons", "GetGamepadLayers",
  "GetGamepadButtonBinding", "GetGamepadButtonDefault",
  "GetGamepadLayerBinding", "GetGamepadBindingForAction",
  "GetGamepadButtonGlyph", "GamepadGlyph_GetText",
}
local CVARS = {
  "gamepadEnable", "gamepadGlyphStyle", "gamepadLegend", "gamepadUICursor",
  "gamepadHoldActions", "gamepadBindings",
}
local EVENTS = {
  "GAMEPAD_CONNECTED", "GAMEPAD_DISCONNECTED", "GAMEPAD_ACTIVE_CHANGED",
  "GAMEPAD_FAMILY_CHANGED",
  "GAMEPAD_BUTTON_PRESSED", "GAMEPAD_BUTTON_RELEASED",
}
-- Names on the client's controller diagram, tried when GetGamepadButtons
-- gives no usable ids.
local IDS = { "A", "B", "X", "Y", "LB", "RB", "LT", "RT", "LS", "RS",
  "BACK", "START", "DU", "DD", "DL", "DR" }
local HUD = { "ActionButton1", "ActionButton8", "ActionButton9",
  "BonusActionButton1", "JumpButton", "NearestTargetButton",
  "LeftThumbstick", "RightThumbstick" }

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Store()
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  if type(UnrealUIDiagDB.mobileGamepad) ~= "table" then
    UnrealUIDiagDB.mobileGamepad = {}
  end
  return UnrealUIDiagDB.mobileGamepad
end

local function Plain(value, depth)
  local kind = type(value)
  if kind == "string" or kind == "number" or kind == "boolean" or kind == "nil" then
    return value
  end
  if kind ~= "table" or depth > 3 then return tostring(value) end
  local out, count = {}, 0
  local k, v
  for k, v in pairs(value) do
    count = count + 1
    if count > 80 then break end
    out[type(k) == "number" and k or tostring(k)] = Plain(v, depth + 1)
  end
  return out
end

-- { ok, first return, second return, ... } or "missing".
local function Try(name, a, b)
  local fn = Global(name)
  if type(fn) ~= "function" then return "missing" end
  local r
  if b ~= nil then r = { pcall(fn, a, b) }
  elseif a ~= nil then r = { pcall(fn, a) }
  else r = { pcall(fn) } end
  return Plain(r, 0)
end

local function Say(text)
  if DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99unrealUI gamepad|r " .. text)
  end
end

local function Append(list, entry)
  table.insert(list, entry)
  while table.getn(list) > D.limit do table.remove(list, 1) end
end

local function Ids(result, into, seen, depth)
  if type(result) == "string" then
    if not seen[result] then
      seen[result] = true
      table.insert(into, result)
    end
  elseif type(result) == "table" and depth < 4 then
    local id = result.id or result.buttonId or result.button
    if type(id) == "string" then
      Ids(id, into, seen, depth + 1)
      return
    end
    local k, v
    for k, v in pairs(result) do Ids(v, into, seen, depth + 1) end
  end
end

local function Rect(name)
  local frame = Global(name)
  if not frame then return "missing" end
  local out = {}
  local methods = { "IsShown", "IsVisible", "GetAlpha", "GetLeft", "GetBottom",
    "GetWidth", "GetEffectiveScale" }
  local i
  for i = 1, table.getn(methods) do
    local ok, v = pcall(function() return frame[methods[i]](frame) end)
    if ok then out[methods[i]] = Plain(v, 0) end
  end
  return out
end

local function Snapshot()
  local snap = { functions = {}, cvars = {}, buttons = {}, layers = {},
    slots = {}, hud = {}, frames = {} }
  local i
  for i = 1, table.getn(FUNCTIONS) do
    snap.functions[FUNCTIONS[i]] = type(Global(FUNCTIONS[i]))
  end
  for i = 1, table.getn(CVARS) do
    snap.cvars[CVARS[i]] = Try("GetCVar", CVARS[i])
  end
  snap.commands = {}
  local okCount, count = pcall(function() return GetNumBindings() end)
  for i = 1, math.min(okCount and tonumber(count) or 0, 400) do
    local okName, command = pcall(function() return (GetBinding(i)) end)
    if okName then table.insert(snap.commands, command) end
  end
  snap.connected = Try("IsGamepadConnected")
  snap.active = Try("IsGamepadActive")
  snap.name = Try("GetGamepadControllerName")
  snap.glyphStyle = Try("GetGamepadGlyphStyle")
  snap.buttonList = Try("GetGamepadButtons")
  snap.layerList = Try("GetGamepadLayers")

  local ids, seen = {}, {}
  if type(snap.buttonList) == "table" and snap.buttonList[1] == true then
    for i = 2, 40 do Ids(snap.buttonList[i], ids, seen, 0) end
  end
  if table.getn(ids) == 0 then ids = IDS end
  local layers, seenLayer = {}, {}
  if type(snap.layerList) == "table" and snap.layerList[1] == true then
    for i = 2, 20 do Ids(snap.layerList[i], layers, seenLayer, 0) end
  end

  local n, l
  for n = 1, math.min(table.getn(ids), 40) do
    local id = ids[n]
    local entry = {
      binding = Try("GetGamepadButtonBinding", id),
      default = Try("GetGamepadButtonDefault", id),
      glyph = Try("GamepadGlyph_GetText", id),
      layers = {},
    }
    for l = 1, math.min(table.getn(layers), 8) do
      entry.layers[layers[l]] = Try("GetGamepadLayerBinding", layers[l], id)
    end
    snap.buttons[id] = entry
  end
  for i = 1, 48 do
    snap.slots[i] = { base = Try("GetGamepadBindingForAction", i) }
    for l = 1, math.min(table.getn(layers), 8) do
      snap.slots[i][layers[l]] = Try("GetGamepadBindingForAction", i, layers[l])
    end
  end
  for i = 1, table.getn(HUD) do snap.hud[HUD[i]] = Rect(HUD[i]) end
  local ok, kids = pcall(function() return { UIParent:GetChildren() } end)
  if ok and kids then
    for i = 1, table.getn(kids) do
      local okName, name = pcall(function() return kids[i]:GetName() end)
      if okName and type(name) == "string" and string.find(name, "[Gg]amepad") then
        snap.frames[name] = Rect(name)
      end
    end
  end
  return snap
end

local function Capture(reason)
  local ok, snap = pcall(Snapshot)
  local store = Store()
  if not ok then
    store.error = tostring(snap)
    return
  end
  snap.reason = reason
  -- Silent: the gamepad bar rebinds L3 / R3 on page changes.
  store[pad.IsOn() and "on" or "off"] = snap
end

-- What GetGamepadHeldModifiers returns, kept each time it changes. Read every
-- frame while a pad is on: plain returns are compared without building text.
local lastHeld
local raw = {}
local function Flat(value)
  if type(value) ~= "table" then return tostring(value) end
  local parts = {}
  local k, v
  for k, v in pairs(value) do
    table.insert(parts, tostring(k) .. "=" .. Flat(v))
  end
  table.sort(parts)
  return "{" .. table.concat(parts, ",") .. "}"
end

local function CaptureHeld(now)
  local held, cursor = Global("GetGamepadHeldModifiers"), Global("IsGamepadCursorActive")
  local okH, h1, h2, okC, c1
  if type(held) == "function" then okH, h1, h2 = pcall(held) end
  if type(cursor) == "function" then okC, c1 = pcall(cursor) end
  if type(h1) ~= "table" and type(h2) ~= "table" and type(c1) ~= "table"
    and okH == raw[1] and h1 == raw[2] and h2 == raw[3]
    and okC == raw[4] and c1 == raw[5] then
    return
  end
  raw[1], raw[2], raw[3], raw[4], raw[5] = okH, h1, h2, okC, c1
  local text = Flat(Try("GetGamepadHeldModifiers")) ..
    " cursor=" .. Flat(Try("IsGamepadCursorActive"))
  if text == lastHeld then return end
  lastHeld = text
  local store = Store()
  store.held = store.held or {}
  Append(store.held, { now, text })
end

-- What the pad bar holds and draws, kept each time it changes.
local lastBar, lastHold, lastShown
local function CaptureBar(now)
  local bar = M.gamepadBar
  if not bar then return end
  if bar.hold == lastHold and bar.shown == lastShown then return end
  lastHold, lastShown = bar.hold, bar.shown
  local text = "hold=" .. tostring(bar.hold) .. " shown=" .. tostring(bar.shown)
    .. " combo=" .. tostring(bar.combo)
  if text == lastBar then return end
  lastBar = text
  local store = Store()
  store.bar = store.bar or {}
  Append(store.bar, { now, text })
end

local driver = CreateFrame("Frame", nil, UIParent)
local last, previous = 0, nil
local i
for i = 1, table.getn(EVENTS) do
  pcall(driver.RegisterEvent, driver, EVENTS[i])
end

driver:SetScript("OnEvent", function(self, ev, a1, a2, a3)
  local store = Store()
  store.events = store.events or {}
  Append(store.events, { GetTime(), tostring(ev), Plain(a1, 0), Plain(a2, 0), Plain(a3, 0) })
  -- The snapshot walks every binding and frame (a visible hitch): only on
  -- connect, disconnect or a new controller family, never on the input
  -- source flipping between touch and pad.
  if ev == "GAMEPAD_CONNECTED" or ev == "GAMEPAD_DISCONNECTED"
    or ev == "GAMEPAD_FAMILY_CHANGED" then
    D.bindAt = GetTime() + 1
  end
end)

driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if not D.bindAt and not D.started then
    D.started = true
    D.bindAt = now + 5
  end
  if D.bindAt and now >= D.bindAt then
    D.bindAt = nil
    Capture("snapshot")
  end
  -- Per frame only with a controller in use: touch-only play pays nothing.
  if pad.IsOn() then
    CaptureHeld(now)
    CaptureBar(now)
  end
  if now - last < D.period then return end
  last = now
  local state = "connected=" .. tostring(pad.Connected()) ..
    " active=" .. tostring(pad.Active()) .. " on=" .. tostring(pad.IsOn())
  if state ~= previous then
    previous = state
    local store = Store()
    store.states = store.states or {}
    Append(store.states, { now, state })
    -- Chat line and snapshot only when connection or setting changed.
    local plug = tostring(pad.Connected()) .. tostring(pad.IsOn())
    if plug ~= D.plug then
      D.plug = plug
      Say(state)
      D.bindAt = now + 1
    end
  end
end)
