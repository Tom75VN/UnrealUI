-- unrealUI :: mobile/chattabs.lua
--
-- Mobile client: chat tabs over ChatFrame1, each showing only the message
-- kinds ticked in its filter, as the desktop chat tabs do (user request
-- 2026-12-11). The mobile client shows one chat window only (mobile/chat.lua),
-- so the tabs are views of ChatFrame1, not the client's other windows.
--
-- ChatFrame1.AddMessage is wrapped: every message is kept with its kind, and
-- passed on only when the open tab shows that kind. Switching tab clears the
-- chat and adds the kept messages of that tab again. The kind comes from the
-- message id, GetChatTypeIndex of its chat type (client documentation,
-- DOCUMENTED_NOT_RUNTIME_VERIFIED), else from the CHAT_MSG_ event being
-- handled; anything else is "system". Counts in UnrealUIDiagDB.mobileChatTabs.
--
-- mobile/chatscroll.lua hooks AddMessage when it loads, before this file, so
-- its line log only sees what the open tab shows.
--
-- The tabs show only while the chat input is open (or a tab's filter window),
-- so the HUD stays clean (user request 2026-12-11). The chat keeps its full
-- height: above it when there is room, else over its top lines.
--
-- Tap a tab to open it, tap the open tab for its filter, "+" adds a tab.
-- "Channels" opens the joined channels: a tab shows all of them, or only those
-- in its `chans` (channel key -> name). A numbered channel's line is kept as
-- "channel:<key>", read from its "[1. General - Zone]" prefix.
-- Renaming is left out: an addon EditBox may not raise the phone keyboard
-- (mobile.editbox_onscreen_keyboard); a tab is named after its filter.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local chat = M.chat
if not chat then return end

local TB = {
  KEEP = 500,         -- messages kept for every tab
  MAX_TABS = 6,
  log = {},           -- ring of kept messages, reused tables
  head = 0,           -- slot of the newest message
  count = 0,
  idKind = nil,       -- message id -> kind, built on first use
  idNumber = {},      -- message id -> channel number, for CHANNEL1..n
  tabs = {},          -- tab buttons, by index
  unread = {},        -- tab index -> true while it holds unseen messages
  cats = {
    { key = "say", types = { "SAY" } },
    { key = "yell", types = { "YELL" } },
    { key = "emote", types = { "EMOTE", "TEXT_EMOTE" } },
    { key = "whisper", types = { "WHISPER", "WHISPER_INFORM", "AFK", "DND",
      "IGNORED" } },
    { key = "party", types = { "PARTY", "PARTY_LEADER" } },
    { key = "raid", types = { "RAID", "RAID_LEADER", "RAID_WARNING",
      "BATTLEGROUND", "BATTLEGROUND_LEADER" } },
    { key = "guild", types = { "GUILD", "OFFICER", "GUILD_ACHIEVEMENT" } },
    { key = "channel", types = { "CHANNEL", "CHANNEL_JOIN", "CHANNEL_LEAVE",
      "CHANNEL_NOTICE", "CHANNEL_NOTICE_USER", "CHANNEL_LIST" } },
    { key = "npc", types = { "MONSTER_SAY", "MONSTER_YELL", "MONSTER_EMOTE",
      "MONSTER_WHISPER", "RAID_BOSS_EMOTE", "RAID_BOSS_WHISPER" } },
    { key = "loot", types = { "LOOT", "MONEY" } },
    { key = "progress", types = { "COMBAT_XP_GAIN", "COMBAT_HONOR_GAIN",
      "COMBAT_FACTION_CHANGE", "SKILL", "ACHIEVEMENT" } },
    { key = "system", types = { "SYSTEM" } },
  },
  typeKind = {},      -- chat type -> kind
  channels = 20,      -- CHANNEL1..n are numbered channels
  defaultChannels = { "general", "trade", "localdefense", "worlddefense", "lookingforgroup" },
  defaultJoined = {}, -- remember joins this session, including channels later left
  defaultJoinUpdate = "mobilechat.defaultchannels",
  gold = { 1.00, 0.82, 0.00 },
  light = { 0.96, 0.92, 0.82 },
  dim = { 0.80, 0.76, 0.66 },
}
chat.tabs = TB

local n0, t0
for n0 = 1, table.getn(TB.cats) do
  for t0 = 1, table.getn(TB.cats[n0].types) do
    TB.typeKind[TB.cats[n0].types[t0]] = TB.cats[n0].key
  end
end

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Call(object, method, a, b, c, d, e)
  local fn = object and object[method]
  if not fn then return false end
  local ok, r1, r2, r3, r4, r5 = pcall(fn, object, a, b, c, d, e)
  if ok then return true, r1, r2, r3, r4, r5 end
  return false
end

-- Saved tabs -----------------------------------------------------------------

-- UnrealUIMobileDB is per character and read only once loaded: before that
-- every message shows, as on the first tab.
function TB.Saved()
  if not TB.loaded then return nil end
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  local db = UnrealUIMobileDB
  if type(db.chat) ~= "table" then db.chat = {} end
  local saved = db.chat
  if type(saved.tabs) ~= "table" or not saved.tabs[1] then
    local all = {}
    local n
    for n = 1, table.getn(TB.cats) do all[TB.cats[n].key] = true end
    saved.tabs = { { cats = all }, { cats = { whisper = true } } }
    saved.tab = 1
  end
  local n
  for n = table.getn(saved.tabs), 1, -1 do
    if type(saved.tabs[n]) ~= "table" then table.remove(saved.tabs, n)
    elseif type(saved.tabs[n].cats) ~= "table" then saved.tabs[n].cats = {} end
  end
  if not saved.tabs[1] then saved.tabs[1] = { cats = {} } end
  local tab = tonumber(saved.tab) or 1
  if tab < 1 or tab > table.getn(saved.tabs) then saved.tab = 1 end
  return saved
end

function TB.Active()
  local saved = TB.Saved()
  return saved and saved.tab or 1, saved
end

function TB.TabShows(tab, kind)
  if tab.cats[kind] then return true end
  if not tab.cats.channel or string.sub(kind or "", 1, 8) ~= "channel:" then
    return false
  end
  local chans = tab.chans
  return (not chans or chans[string.sub(kind, 9)]) and true or false
end

-- True when tab `index` shows `kind`; everything before the tabs are loaded.
function TB.Shows(index, kind)
  if kind == "history" then return true end -- the mark under restored lines
  local saved = TB.Saved()
  if not saved then return true end
  local tab = saved.tabs[index]
  return tab and TB.TabShows(tab, kind) or false
end

-- Numbered channels ------------------------------------------------------------

-- "General - Elwynn Forest" -> "general", "General": the same channel in every
-- zone.
function TB.ChannelKey(name)
  if type(name) ~= "string" then return nil end
  name = string.gsub(name, "%s+%-%s+.*$", "")
  name = string.gsub(name, "^%s+", "")
  name = string.gsub(name, "%s+$", "")
  if name == "" then return nil end
  return string.lower(name), name
end

-- The joined channels, as { id, key, name } in the client's order.
function TB.Joined()
  local list = {}
  if type(GetChannelList) ~= "function" then return list end
  local got = { pcall(GetChannelList) }
  if not got[1] then return list end
  local seen, n = {}, nil
  for n = 2, table.getn(got) - 1 do
    local id, raw = got[n], got[n + 1]
    if tonumber(id) and type(raw) == "string" and not tonumber(raw) then
      local key, name = TB.ChannelKey(raw)
      if key and not seen[key] then
        seen[key] = true
        table.insert(list, { id = tonumber(id), key = key, name = name })
      end
    end
  end
  return list
end

-- Ask in desktop order. The client assigns the actual slash-command numbers.
function TB.JoinDefaults()
  local available = { pcall(EnumerateServerChannels) }
  local names, joined = {}, {}
  local n
  if available[1] then
    for n = 2, table.getn(available) do
      local key = TB.ChannelKey(available[n])
      if key then names[key] = available[n] end
    end
  end
  local list = TB.Joined()
  for n = 1, table.getn(list) do
    if list[n].id > 0 then joined[list[n].key] = true end
  end

  local complete, retry = true, not next(names)
  for n = 1, table.getn(TB.defaultChannels) do
    local key = TB.defaultChannels[n]
    if not TB.defaultJoined[key] then
      if joined[key] then
        TB.defaultJoined[key] = true
      elseif names[key] then
        local ok, id = pcall(JoinChannelByName, names[key])
        id = tonumber(id)
        if ok and id and id > 0 then
          TB.defaultJoined[key] = true
        else
          retry = true
        end
      end
      if not TB.defaultJoined[key] then complete = false end
    end
  end

  TB.defaultJoinAttempts = TB.defaultJoinAttempts + 1
  if complete or not retry or TB.defaultJoinAttempts >= 3 then
    TB.defaultJoinComplete, TB.defaultJoinAttempts = complete, nil
    M.UnregisterUpdate(TB.defaultJoinUpdate)
  end
end

function TB.WaitForDefaultChannels()
  -- The world-entry event can see GetTime() at zero. Start on a rendered frame.
  if GetTime() > 0 then M.RegisterUpdate(TB.defaultJoinUpdate, 5, TB.JoinDefaults) end
end

function TB.StartDefaultJoin()
  if TB.defaultJoinComplete or TB.defaultJoinAttempts then return end
  if type(EnumerateServerChannels) ~= "function" or type(JoinChannelByName) ~= "function"
    or type(GetChannelList) ~= "function" then return end
  TB.defaultJoinAttempts = 0
  M.RegisterUpdate(TB.defaultJoinUpdate, 0, TB.WaitForDefaultChannels)
end

-- A channel line's kind with its channel, else plain "channel".
function TB.ChannelKind(text, id)
  local _, _, name = string.find(text, "%[%d+%.%s*([^%]|]+)%]")
  local number = not name and id and TB.idNumber[id]
  if number then
    local list, n = TB.Joined(), nil
    for n = 1, table.getn(list) do
      if list[n].id == number then name = list[n].name end
    end
  end
  local key = TB.ChannelKey(name)
  if key then return "channel:" .. key end
  return "channel"
end

-- Message kinds ----------------------------------------------------------------

function TB.KindOfType(chatType)
  if type(chatType) ~= "string" then return nil end
  local kind = TB.typeKind[chatType]
  if kind then return kind end
  if string.find(chatType, "^CHANNEL%d") then return "channel" end
  return nil
end

function TB.MapId(chatType)
  local kind = TB.KindOfType(chatType)
  if not kind then return end
  local ok, id = false, nil
  if type(GetChatTypeIndex) == "function" then
    ok, id = pcall(GetChatTypeIndex, chatType)
  end
  if ok and tonumber(id) then TB.idKind[tonumber(id)] = kind end
end

function TB.BuildIds()
  TB.idKind = {}
  local n, t
  for n = 1, table.getn(TB.cats) do
    for t = 1, table.getn(TB.cats[n].types) do TB.MapId(TB.cats[n].types[t]) end
  end
  TB.idNumber = {}
  for n = 1, TB.channels do
    TB.MapId("CHANNEL" .. n)
    if type(GetChatTypeIndex) == "function" then
      local ok, id = pcall(GetChatTypeIndex, "CHANNEL" .. n)
      if ok and tonumber(id) then TB.idNumber[tonumber(id)] = n end
    end
  end
  if type(ChatTypeInfo) == "table" then
    local key, info
    for key, info in pairs(ChatTypeInfo) do
      local kind = TB.KindOfType(key)
      if kind and type(info) == "table" and tonumber(info.id) then
        TB.idKind[tonumber(info.id)] = kind
      end
    end
  end
end

function TB.Count(field)
  if type(UnrealUIDiagDB) ~= "table" then return end
  local diag = UnrealUIDiagDB.mobileChatTabs
  if type(diag) ~= "table" then
    diag = {}
    UnrealUIDiagDB.mobileChatTabs = diag
  end
  diag[field] = (diag[field] or 0) + 1
end

function TB.Kind(id)
  if not TB.idKind then TB.BuildIds() end
  local kind = id and TB.idKind[id]
  if kind then
    TB.Count("byId")
    return kind
  end
  local name = event
  if type(name) == "string" and string.find(name, "^CHAT_MSG_") then
    kind = TB.KindOfType(string.sub(name, 10))
    if kind then
      TB.Count("byEvent")
      return kind
    end
  end
  TB.Count(id and "unknownId" or "untyped")
  return "system"
end

-- Kept messages ----------------------------------------------------------------

function TB.Keep(kind, text, r, g, b, id, hold)
  local slot = math.mod(TB.head, TB.KEEP) + 1
  local entry = TB.log[slot]
  if not entry then
    entry = {}
    TB.log[slot] = entry
  end
  entry.kind, entry.text, entry.r, entry.g, entry.b = kind, text, r, g, b
  entry.id, entry.hold = id, hold
  TB.head = slot
  if TB.count < TB.KEEP then TB.count = TB.count + 1 end
end

-- The kept message `back` places before the newest (0 is the newest).
function TB.Entry(back)
  return TB.log[math.mod(TB.head - 1 - back + TB.KEEP * 2, TB.KEEP) + 1]
end

-- History across /reload (core/chathistory.lua) -----------------------------

function TB.History()
  return UnrealUI and UnrealUI.chatHistory
end

-- Puts the saved lines before this session's in the kept messages. True when
-- there were any, so the chat has to be filled again.
function TB.Restore()
  local H = TB.History()
  if not H or not H.Enabled() then return false end
  local early, back, n, e = {}, nil, nil, nil
  for back = TB.count - 1, 0, -1 do
    e = TB.Entry(back)
    table.insert(early, { kind = e.kind, text = e.text, r = e.r, g = e.g,
      b = e.b, id = e.id, hold = e.hold })
  end
  local saved = H.Lines("mobile")
  local count = table.getn(saved)
  if count > 0 then
    TB.head, TB.count = 0, 0
    for n = 1, count do
      e = saved[n]
      if H.Valid(e) then
        -- Lines saved before the per-channel filter carry no channel yet.
        local kind = e.kind or "system"
        if kind == "channel" then kind = TB.ChannelKind(e.text) end
        TB.Keep(kind, e.text, e.r, e.g, e.b)
      end
    end
    TB.Keep("history", M.L("CHAT_HISTORY_MARK"), 1, 0.82, 0)
    for n = 1, table.getn(early) do
      e = early[n]
      TB.Keep(e.kind, e.text, e.r, e.g, e.b, e.id, e.hold)
    end
  end
  for n = 1, table.getn(early) do
    e = early[n]
    H.Add("mobile", H.MOBILE_KEEP, e.text, e.r, e.g, e.b, e.kind)
  end
  return count > 0
end

function TB.OnMessage(frame, text, r, g, b, id, hold)
  if TB.replaying then return TB.inner(frame, text, r, g, b, id, hold) end
  if type(text) ~= "string" or text == "" then
    return TB.inner(frame, text, r, g, b, id, hold)
  end
  local kind = TB.Kind(id)
  if kind == "channel" then kind = TB.ChannelKind(text, id) end
  TB.Keep(kind, text, r, g, b, id, hold)
  -- Before the tabs are loaded, TB.Restore saves them.
  local H = TB.History()
  if TB.loaded and H then H.Add("mobile", H.MOBILE_KEEP, text, r, g, b, kind) end
  local active, saved = TB.Active()
  if saved then TB.MarkUnread(saved, active, kind) end
  if TB.Shows(active, kind) then
    return TB.inner(frame, text, r, g, b, id, hold)
  end
end

function TB.Wrap()
  local frame = Global("ChatFrame1")
  if TB.wrapped or not frame or type(frame.AddMessage) ~= "function" then return end
  if chat.scroll and chat.scroll.Hook then chat.scroll.Hook() end
  TB.inner = frame.AddMessage
  frame.AddMessage = TB.OnMessage
  TB.wrapped = true
end

-- Clears ChatFrame1 and adds again the kept messages of the open tab, at most
-- as many as the chat keeps.
function TB.Replay()
  local frame = Global("ChatFrame1")
  if not frame or not TB.wrapped then return end
  local active = TB.Active()
  local _, max = Call(frame, "GetMaxLines")
  max = tonumber(max) or 128
  local first, found, back = nil, 0, 0
  while back < TB.count and found < max do
    local entry = TB.Entry(back)
    if entry and TB.Shows(active, entry.kind) then
      found = found + 1
      first = back
    end
    back = back + 1
  end
  local scroll = chat.scroll
  Call(frame, "Clear")
  if scroll then
    scroll.log = {}
    scroll.k, scroll.f = 0, 0
  end
  TB.replaying = true
  if first then
    local above = false -- the history mark needs a line of this tab above it
    for back = first, 0, -1 do
      local e = TB.Entry(back)
      if e and TB.Shows(active, e.kind) and (above or e.kind ~= "history") then
        above = true
        pcall(TB.inner, frame, e.text, e.r, e.g, e.b, e.id, e.hold)
      end
    end
  end
  TB.replaying = nil
  if chat.full then chat.AnchorFull() end
end

-- Unread marks: a tab not open that shows the new message's kind.
function TB.MarkUnread(saved, active, kind)
  local n
  for n = 1, table.getn(saved.tabs) do
    local tab = saved.tabs[n]
    if n ~= active and not TB.unread[n] and TB.TabShows(tab, kind) then
      TB.unread[n] = true
      TB.dirty = true
    end
  end
  if TB.dirty and TB.strip then TB.Paint() end
end

-- The open tab's channel in the input (core/chatchannel.lua) -----------------

TB.channelTypes = { say = "SAY", yell = "YELL", whisper = "WHISPER",
  party = "PARTY", raid = "RAID", guild = "GUILD", channel = "CHANNEL" }

function TB.ChannelTab()
  local active, saved = TB.Active()
  local tab = saved and saved.tabs[active]
  local C = UnrealUI and UnrealUI.chatChannel
  if not tab or not C then return false end
  local key, on
  for key, on in pairs(tab.cats) do
    if on and TB.channelTypes[key] then C.shows[TB.channelTypes[key]] = true end
  end
  -- The first joined channel the tab shows.
  if C.shows.CHANNEL then
    local list, n = TB.Joined(), nil
    for n = 1, table.getn(list) do
      if not tab.chans or tab.chans[list[n].key] then
        C.channel = list[n].id
        break
      end
    end
  end
  return true
end

-- After a tab is picked or filtered with the input open.
function TB.ApplyChannel()
  local C = UnrealUI and UnrealUI.chatChannel
  if C and chat.InputOpen() then C.Apply(true) end
end

-- Tabs -----------------------------------------------------------------------

function TB.CatLabel(key)
  return M.L("CHAT_TAB_KIND_" .. string.upper(key))
end

function TB.Name(index, tab)
  if index == 1 then return M.L("CHAT_TAB_GENERAL") end
  local labels, n = {}, nil
  for n = 1, table.getn(TB.cats) do
    local key = TB.cats[n].key
    if tab.cats[key] and key == "channel" and tab.chans then
      local _, name
      for _, name in pairs(tab.chans) do table.insert(labels, name) end
    elseif tab.cats[key] then
      table.insert(labels, TB.CatLabel(key))
    end
  end
  local count = table.getn(labels)
  if count == 0 then return M.L("CHAT_TAB_NEW") end
  if count == 1 then return labels[1] end
  if count == 2 then return labels[1] .. "/" .. labels[2] end
  return labels[1] .. "/" .. labels[2] .. "+"
end

function TB.Select(index)
  local active, saved = TB.Active()
  if not saved or not saved.tabs[index] then return end
  if index == active then
    TB.OpenFilter(index)
    return
  end
  saved.tab = index
  TB.unread[index] = nil
  TB.CloseFilter()
  TB.Replay()
  TB.Paint()
  TB.ApplyChannel()
end

function TB.AddTab()
  local saved = TB.Saved()
  if not saved or table.getn(saved.tabs) >= TB.MAX_TABS then return end
  table.insert(saved.tabs, { cats = {} })
  saved.tab = table.getn(saved.tabs)
  TB.Replay()
  TB.Layout(true)
  TB.OpenFilter(saved.tab)
end

function TB.RemoveTab(index)
  local active, saved = TB.Active()
  if not saved or index <= 1 or not saved.tabs[index] then return end
  table.remove(saved.tabs, index)
  TB.unread = {}
  if active >= index then saved.tab = math.max(active - 1, 1) end
  TB.CloseFilter()
  TB.Replay()
  TB.Layout(true)
  TB.ApplyChannel()
end

function TB.Changed(index)
  if index == TB.Active() then TB.Replay() end
  TB.PaintFilter()
  TB.Layout(true)
end

function TB.Toggle(index, key)
  local _, saved = TB.Active()
  local tab = saved and saved.tabs[index]
  if not tab then return end
  tab.cats[key] = not tab.cats[key] or nil
  TB.Changed(index)
end

-- One channel of the tab, or every channel when `entry` is nil. `list` is what
-- the channel page shows.
function TB.ToggleChannel(index, entry, list)
  local _, saved = TB.Active()
  local tab = saved and saved.tabs[index]
  if not tab then return end
  local on = tab.cats.channel
  if not entry then
    if on and not tab.chans then tab.cats.channel = nil else tab.cats.channel = true end
    tab.chans = nil
  else
    local chans, n = {}, nil
    if on and tab.chans then
      local key, name
      for key, name in pairs(tab.chans) do chans[key] = name end
    elseif on then
      for n = 1, table.getn(list) do chans[list[n].key] = list[n].name end
    end
    if chans[entry.key] then chans[entry.key] = nil else chans[entry.key] = entry.name end
    local all = true
    for n = 1, table.getn(list) do
      if not chans[list[n].key] then all = false end
    end
    if not next(chans) then
      tab.cats.channel, tab.chans = nil, nil
    else
      tab.cats.channel = true
      if all then tab.chans = nil else tab.chans = chans end
    end
  end
  TB.Changed(index)
end

-- Drawing --------------------------------------------------------------------

-- Reference units: the screen's against a 1500x800 one, as mobile/bags.lua.
function TB.K()
  local _, w = Call(UIParent, "GetWidth")
  local _, h = Call(UIParent, "GetHeight")
  w, h = tonumber(w), tonumber(h)
  if not w or not h or w <= 0 or h <= 0 then return 1 end
  return math.min(w / 1500, h / 800)
end

-- The bronze three-slice art of the mobile windows (mobile/bags.lua families).
function TB.Slices(owner, layer, family, height)
  local bw = M.bags
  local spec = bw and bw.slices and bw.slices[family]
  if not spec then return nil end
  local s = { family = family,
    L = bw.Art(owner, layer, family .. "_L"),
    M = bw.Art(owner, layer, family .. "_M"),
    R = bw.Art(owner, layer, family .. "_R") }
  s.spec = spec
  TB.SizeSlices(s, owner, height)
  s.M:SetPoint("TOPLEFT", s.L, "TOPRIGHT", 0, 0)
  s.M:SetPoint("BOTTOMRIGHT", s.R, "BOTTOMLEFT", 0, 0)
  return s
end

function TB.SizeSlices(s, owner, height)
  local ratio = height / s.spec[3]
  s.L:ClearAllPoints()
  s.L:SetPoint("TOPLEFT", owner, "TOPLEFT", 0, 0)
  s.L:SetPoint("BOTTOMLEFT", owner, "BOTTOMLEFT", 0, 0)
  s.L:SetWidth(s.spec[1] * ratio)
  s.R:ClearAllPoints()
  s.R:SetPoint("TOPRIGHT", owner, "TOPRIGHT", 0, 0)
  s.R:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", 0, 0)
  s.R:SetWidth(s.spec[2] * ratio)
end

function TB.SetSlices(s, family)
  if not s or s.family == family then return end
  local bw = M.bags
  bw.SetArt(s.L, family .. "_L")
  bw.SetArt(s.M, family .. "_M")
  bw.SetArt(s.R, family .. "_R")
  s.family = family
end

function TB.FontPath()
  if TB.fontPath then return TB.fontPath end
  local path = "Fonts\\FRIZQT__.TTF"
  local _, found = Call(Global("GameFontNormal"), "GetFont")
  if type(found) == "string" and found ~= "" then path = found end
  TB.fontPath = path
  return path
end

function TB.Text(parent, size, color, justify)
  local text = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  pcall(text.SetFont, text, TB.FontPath(), size)
  text:SetTextColor(color[1], color[2], color[3])
  text:SetJustifyH(justify or "CENTER")
  text.uuiSize = size
  return text
end

-- Sets the text, smaller when it is wider than `room`.
function TB.Fit(text, value, size, room)
  pcall(text.SetFont, text, TB.FontPath(), size)
  text:SetText(value)
  local _, width = Call(text, "GetStringWidth")
  width = tonumber(width) or 0
  if room > 0 and width > room then
    pcall(text.SetFont, text, TB.FontPath(), math.max(8, math.floor(size * room / width)))
  end
  return math.min(width, room)
end

function TB.Color(text, c)
  text:SetTextColor(c[1], c[2], c[3])
end

-- The strip ------------------------------------------------------------------

-- UIParent units between the chat's top and the strip.
TB.lift = 8

function TB.Room()
  return math.floor(44 * TB.K() + 0.5) + TB.lift
end

function TB.Wanted()
  if chat.InputOpen() then return true end
  local _, shown = Call(TB.panel, "IsShown")
  return shown and shown ~= 0 and true or false
end

function TB.NewTab(index)
  local strip = TB.strip
  local tab = CreateFrame("Button", nil, strip)
  tab:EnableMouse(true)
  tab.face = TB.Slices(tab, "BACKGROUND", "Tab_Normal", 44)
  tab.label = TB.Text(tab, 18, TB.dim, "CENTER")
  tab.label:SetPoint("CENTER", tab, "CENTER", 0, 0)
  tab.dot = tab:CreateTexture(nil, "OVERLAY")
  -- An amber copy of the active cell of the combo-point atlas, centred on a
  -- 64x64 canvas (gem 56 wide) in the addon's gold.
  tab.dot:SetTexture(M.bags.mobileArt .. "chat-unread-gem")
  tab.dot:Hide()
  tab.index = index
  tab:SetScript("OnClick", function()
    if tab.index == 0 then TB.AddTab() else TB.Select(tab.index) end
  end)
  return tab
end

function TB.Strip()
  if TB.strip then return TB.strip end
  local parent = Global("ChatFrame1")
  if not parent or not M.bags or not M.bags.slices then return nil end
  local strip = CreateFrame("Frame", "UnrealUIMobileChat_tabs", parent)
  strip:EnableMouse(false)
  strip.bar = strip:CreateTexture(nil, "BACKGROUND")
  strip.bar:SetTexture("Interface\\Buttons\\WHITE8X8")
  strip.bar:SetVertexColor(0, 0, 0)
  strip.bar:SetAlpha(0.85)
  strip.bar:SetAllPoints(strip)
  strip.bar:Hide()
  TB.strip = strip
  TB.plus = TB.NewTab(0)
  return strip
end

-- Tab states: the open one on the selected art with a gold label, the others
-- dim, with a gold gem while they hold unseen messages.
function TB.Paint()
  TB.dirty = nil
  local active, saved = TB.Active()
  if not saved then return end
  local n
  for n = 1, table.getn(saved.tabs) do
    local tab = TB.tabs[n]
    if tab then
      local open = n == active
      TB.SetSlices(tab.face, open and "Tab_Selected" or "Tab_Normal")
      TB.Color(tab.label, open and TB.gold or (TB.unread[n] and TB.light or TB.dim))
      if TB.unread[n] and not open then tab.dot:Show() else tab.dot:Hide() end
    end
  end
end

-- Keeps a tab over the strip's dark bar: "+" is made before the strip gets its
-- strata and level, and stayed under the bar, all but invisible.
function TB.Raise(button)
  local _, strata = Call(TB.strip, "GetFrameStrata")
  local _, level = Call(TB.strip, "GetFrameLevel")
  if strata then button:SetFrameStrata(strata) end
  button:SetFrameLevel((tonumber(level) or 1) + 1)
end

-- Places the tabs from (x, y) in the strip, in `room` UIParent units, `r` the
-- strip's ratio to UIParent.
function TB.LayTabs(saved, k, room, r, x, y)
  local height = math.floor(44 * k + 0.5)
  local gap, pad = 6 * k, 18 * k
  local size = math.max(10, math.floor(18 * k + 0.5))
  local total = table.getn(saved.tabs)
  local plus = total < TB.MAX_TABS
  local slots = total + (plus and 1 or 0)
  local share = (room - gap * (slots - 1)) / math.max(slots, 1)
  local plusWidth = plus and math.min(height, share) or 0
  if plus then share = (room - plusWidth - gap * total) / math.max(total, 1) end
  local n
  for n = 1, total do
    local tab = TB.tabs[n] or TB.NewTab(n)
    TB.tabs[n] = tab
    local width = TB.Fit(tab.label, TB.Name(n, saved.tabs[n]), size,
      math.max(share - 2 * pad, 10) / r) * r + 2 * pad
    width = math.min(math.max(width, 80 * k), share)
    tab:SetWidth(width / r)
    tab:SetHeight(height / r)
    TB.SizeSlices(tab.face, tab, height / r)
    tab:ClearAllPoints()
    tab:SetPoint("BOTTOMLEFT", TB.strip, "BOTTOMLEFT", x / r, y / r)
    tab.dot:SetWidth(23 * k / r)
    tab.dot:SetHeight(23 * k / r)
    tab.dot:ClearAllPoints()
    tab.dot:SetPoint("CENTER", tab, "TOPRIGHT", -6 * k / r, -6 * k / r)
    TB.Raise(tab)
    tab:Show()
    x = x + width + gap
  end
  for n = total + 1, table.getn(TB.tabs) do TB.tabs[n]:Hide() end
  local p = TB.plus
  if plus then
    p:SetWidth(plusWidth / r)
    p:SetHeight(height / r)
    TB.SizeSlices(p.face, p, height / r)
    TB.Fit(p.label, "+", math.floor(size * 1.3), plusWidth / r)
    TB.Color(p.label, TB.gold)
    TB.Raise(p)
    p:ClearAllPoints()
    p:SetPoint("BOTTOMLEFT", TB.strip, "BOTTOMLEFT", x / r, y / r)
    p:Show()
  else
    p:Hide()
  end
  return height
end

-- What the last layout was made for; compared field by field (no key string
-- on this twice-a-second path).
TB.laid = {}

function TB.Same(full, inside, width, k, count, half)
  local laid = TB.laid
  return laid.shown and laid.full == full and laid.inside == inside and laid.count == count
    and laid.half == half and laid.width and math.abs(laid.width - width) < 0.5
    and laid.k == k
end

-- Over the chat on the HUD; in the full screen chat a dark bar across its top,
-- under the fold and close buttons. Laid out again only when something it
-- depends on changed, as this runs on every chat check.
function TB.Layout(force)
  local frame = Global("ChatFrame1")
  local _, saved = TB.Active()
  local strip = saved and TB.wrapped and TB.Strip()
  if not strip then return end
  if not TB.Wanted() then
    if TB.laid.shown then
      TB.laid.shown = nil
      strip:Hide()
    end
    return
  end
  local rect = chat.Rect(frame)
  if not rect then return end
  local k = TB.K()
  local full = chat.full and true or false
  local half = chat.IsHalf()
  local count = table.getn(saved.tabs)
  local _, uiHeight = Call(UIParent, "GetHeight")
  uiHeight = tonumber(uiHeight) or 0
  local inside = not full and rect.bottom + rect.height + TB.Room() > uiHeight
  if not force and TB.Same(full, inside, rect.width, k, count, half) then
    if TB.dirty then TB.Paint() end
    return
  end
  local laid = TB.laid
  laid.full, laid.inside, laid.width, laid.k = full, inside, rect.width, k
  laid.count, laid.half, laid.shown = count, half, true
  local r = rect.r
  local _, strata = Call(frame, "GetFrameStrata")
  local _, level = Call(frame, "GetFrameLevel")
  if strata then strip:SetFrameStrata(strata) end
  strip:SetFrameLevel((tonumber(level) or 1) + 5)
  strip:ClearAllPoints()
  local height = math.floor(44 * k + 0.5)
  local room, x, y
  if full then
    -- The fold and close buttons: 1.1 * size each, 8 apart and from the edge.
    local size = chat.ButtonSize()
    local barHeight = 1.1 * size + 16
    room = (chat.PanelWidth() or rect.width) - 2.2 * size - 40
    strip:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
    strip:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -chat.FrameGap() / r, 0)
    strip:SetHeight(barHeight / r)
    strip.bar:Show()
    x, y = 8, (barHeight - height) / 2
  else
    room = rect.width
    local lift = inside and -TB.Room() or TB.lift
    strip:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, lift / r)
    strip:SetWidth(rect.width / r)
    strip:SetHeight(height / r)
    strip.bar:Hide()
    x, y = 0, 0
  end
  strip:Show()
  TB.LayTabs(saved, k, math.max(room, 100 * k), r, x, y)
  TB.Paint()
end

-- A touch on the tabs or the filter window is not a chat scroll.
function TB.Over(x, y)
  local SC = M.scroll
  if not SC then return false end
  return SC.Over(TB.strip, x, y) or SC.Over(TB.panel, x, y)
end

-- Filter window ----------------------------------------------------------------

TB.panelName = "UnrealUIMobileChat_filter"

function TB.Button(parent, family, height, label, color, onClick)
  local button = CreateFrame("Button", nil, parent)
  button:EnableMouse(true)
  button.face = TB.Slices(button, "BACKGROUND", family, height)
  button.label = TB.Text(button, math.floor(19 * TB.K() + 0.5), color, "CENTER")
  button.label:SetPoint("CENTER", button, "CENTER", 0, 0)
  button.label:SetText(label)
  button:SetScript("OnClick", onClick)
  return button
end

function TB.Panel()
  if TB.panel then return TB.panel end
  if not M.bags or not M.bags.slices or not M.frameBorder then return nil end
  local k = TB.K()
  local panel = CreateFrame("Frame", TB.panelName, UIParent)
  panel:SetFrameStrata(chat.fullStrata)
  panel:SetFrameLevel(100)
  panel:EnableMouse(true)
  local columns, cellHeight, gap, pad = 3, 50 * k, 10 * k, 30 * k
  local width = 660 * k
  local cellWidth = (width - 2 * pad - gap * (columns - 1)) / columns
  local rows = math.ceil(table.getn(TB.cats) / columns)
  local gridTop = pad + 56 * k
  panel.grid = { columns = columns, rows = rows, width = cellWidth, height = cellHeight,
    gap = gap, pad = pad, top = gridTop, k = k }
  local height = gridTop + rows * cellHeight + (rows - 1) * gap + 24 * k + 56 * k + pad
  panel:SetWidth(width)
  panel:SetHeight(height)
  panel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)

  local unit = 0.7 * k
  local border = M.frameBorder
  local inset = border.FILL_INSET * unit
  local fill = M.bags.Art(panel, "BACKGROUND", "Content_Tile")
  fill:SetPoint("TOPLEFT", panel, "TOPLEFT", inset, -inset)
  fill:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -inset, inset)
  border.Lay(border.Build(panel, "ARTWORK"), panel, unit)

  panel.title = TB.Text(panel, math.floor(26 * k + 0.5), TB.gold, "LEFT")
  panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", pad, -pad)
  panel.hint = TB.Text(panel, math.floor(17 * k + 0.5), TB.dim, "LEFT")
  panel.hint:SetPoint("TOPLEFT", panel.title, "BOTTOMLEFT", 0, -6 * k)
  panel.hint:SetText(M.L("CHAT_TAB_FILTER_HINT"))

  local close = CreateFrame("Button", nil, panel)
  close:SetWidth(48 * k)
  close:SetHeight(48 * k)
  close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14 * k, -14 * k)
  local face = close:CreateTexture(nil, "ARTWORK")
  if M.uiArt then M.uiArt.SetClose(face) end
  face:SetAllPoints(close)
  close:SetScript("OnClick", function() TB.CloseFilter() end)
  if M.padClose then M.padClose.Add(close) end

  panel.rows = {}
  panel.chanRows = {}
  local n
  for n = 1, table.getn(TB.cats) do
    local key = TB.cats[n].key
    local row = TB.Cell(panel, n, function()
      if key == "channel" then
        TB.page = "channel"
        TB.PaintFilter()
      else
        TB.Toggle(TB.editing, key)
      end
    end)
    row.key = key
    panel.rows[n] = row
  end

  panel.back = TB.Button(panel, "Button_Dark", 56 * k, M.L("CHAT_TAB_BACK"), TB.light,
    function()
      TB.page = nil
      TB.PaintFilter()
    end)
  panel.back:SetWidth(220 * k)
  panel.back:SetHeight(56 * k)
  panel.back:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", pad, pad)

  panel.delete = TB.Button(panel, "Button_Dark", 56 * k, M.L("CHAT_TAB_DELETE"), TB.light,
    function() TB.RemoveTab(TB.editing) end)
  panel.delete:SetWidth(220 * k)
  panel.delete:SetHeight(56 * k)
  panel.delete:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", pad, pad)
  panel.done = TB.Button(panel, "Button_Gold", 56 * k, M.L("CHAT_TAB_DONE"), TB.light,
    function() TB.CloseFilter() end)
  panel.done:SetWidth(220 * k)
  panel.done:SetHeight(56 * k)
  panel.done:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -pad, pad)
  panel:Hide()
  TB.panel = panel
  return panel
end

-- Cell `n` of the filter grid, with its check mark.
function TB.Cell(panel, n, onClick)
  local g = panel.grid
  local k = g.k
  local row = TB.Button(panel, "Row_Normal", g.height, "", TB.dim, onClick)
  row:SetWidth(g.width)
  row:SetHeight(g.height)
  local column = math.mod(n - 1, g.columns)
  local line = math.floor((n - 1) / g.columns)
  row:SetPoint("TOPLEFT", panel, "TOPLEFT", g.pad + column * (g.width + g.gap),
    -(g.top + line * (g.height + g.gap)))
  row.label:ClearAllPoints()
  row.label:SetPoint("LEFT", row, "LEFT", 16 * k, 0)
  row.check = row:CreateTexture(nil, "OVERLAY")
  row.check:SetTexture(M.uiArt.Path("Status_Green_Check"))
  row.check:SetWidth(24 * k)
  row.check:SetHeight(24 * k)
  row.check:SetPoint("RIGHT", row, "RIGHT", -14 * k, 0)
  return row
end

function TB.PaintCell(panel, row, label, on)
  local k = panel.grid.k
  TB.Fit(row.label, label, math.floor(19 * k + 0.5), panel.grid.width - 58 * k)
  TB.SetSlices(row.face, on and "Row_Selected" or "Row_Normal")
  TB.Color(row.label, on and TB.gold or TB.dim)
  if on then row.check:Show() else row.check:Hide() end
  row:Show()
end

-- The channel page: "All channels", the joined ones, then any the tab still
-- names but the character has left.
function TB.PaintChannels(panel, tab)
  local list = TB.Joined()
  if tab.chans then
    local seen, n, key, name = {}, nil, nil, nil
    for n = 1, table.getn(list) do seen[list[n].key] = true end
    for key, name in pairs(tab.chans) do
      if not seen[key] then table.insert(list, { key = key, name = name }) end
    end
  end
  panel.channels = list
  local cells = panel.grid.columns * panel.grid.rows
  local shown = math.min(table.getn(list) + 1, cells)
  local n
  for n = 1, shown do
    local row = panel.chanRows[n]
    if not row then
      local slot = n - 1
      row = TB.Cell(panel, n, function()
        TB.ToggleChannel(TB.editing, slot > 0 and panel.channels[slot] or nil,
          panel.channels)
      end)
      panel.chanRows[n] = row
    end
    local entry = n > 1 and list[n - 1]
    local on = tab.cats.channel
    if entry then
      on = on and (not tab.chans or tab.chans[entry.key])
    else
      on = on and not tab.chans
    end
    TB.PaintCell(panel, row, entry and entry.name or M.L("CHAT_TAB_CHANNEL_ALL"),
      on and true or false)
  end
  for n = shown + 1, table.getn(panel.chanRows) do panel.chanRows[n]:Hide() end
end

function TB.PaintFilter()
  local panel = TB.panel
  local _, saved = TB.Active()
  local tab = saved and TB.editing and saved.tabs[TB.editing]
  if not panel or not tab then return end
  local page = TB.page == "channel"
  local n
  if page then
    panel.title:SetText(TB.CatLabel("channel"))
    panel.hint:SetText(M.L("CHAT_TAB_CHANNEL_HINT"))
    for n = 1, table.getn(panel.rows) do panel.rows[n]:Hide() end
    TB.PaintChannels(panel, tab)
    panel.back:Show()
  else
    panel.title:SetText(TB.Name(TB.editing, tab))
    panel.hint:SetText(M.L("CHAT_TAB_FILTER_HINT"))
    for n = 1, table.getn(panel.chanRows) do panel.chanRows[n]:Hide() end
    for n = 1, table.getn(panel.rows) do
      local row = panel.rows[n]
      TB.PaintCell(panel, row, TB.CatLabel(row.key), tab.cats[row.key] and true or false)
    end
    panel.back:Hide()
  end
  if not page and TB.editing > 1 then panel.delete:Show() else panel.delete:Hide() end
end

function TB.OpenFilter(index)
  local panel = TB.Panel()
  if not panel then return end
  TB.editing = index
  TB.page = nil
  TB.PaintFilter()
  panel:Show()
end

function TB.CloseFilter()
  local edited = TB.editing
  TB.editing = nil
  if TB.panel then TB.panel:Hide() end
  TB.Layout()
  if edited then TB.ApplyChannel() end
end

-- Hooks into mobile/chat.lua -------------------------------------------------

-- After every placement on the HUD, after the full screen chat lays out its
-- buttons, and once it closes.
TB.place = chat.Place
function chat.Place()
  TB.place()
  TB.Layout()
end

TB.showButtons = chat.ShowButtons
function chat.ShowButtons(inputBottom)
  TB.showButtons(inputBottom)
  TB.Layout()
end

-- At once when the input opens or closes, not at the next check.
TB.onInput = chat.OnInput
function chat.OnInput(closed)
  TB.onInput(closed)
  TB.Layout()
end

TB.shrink = chat.Shrink
function chat.Shrink()
  local was = chat.full
  TB.shrink()
  if was then TB.Layout() end
end

TB.Wrap()

if TB.History() then
  TB.History().OnClear = function()
    TB.head, TB.count = 0, 0
    TB.unread = {}
    TB.Replay()
    if TB.strip then TB.Paint() end
  end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("VARIABLES_LOADED")
loader:RegisterEvent("PLAYER_ENTERING_WORLD")
pcall(loader.RegisterEvent, loader, "ZONE_CHANGED_NEW_AREA")
loader:SetScript("OnEvent", function()
  if event == "ZONE_CHANGED_NEW_AREA" then
    -- Trade may first become available after entering a city.
    TB.StartDefaultJoin()
    return
  end
  if event == "PLAYER_ENTERING_WORLD" then TB.StartDefaultJoin() end
  TB.Wrap()
  if TB.loaded then return end
  TB.loaded = true
  if UnrealUI and UnrealUI.chatChannel then
    UnrealUI.chatChannel.Hook(TB.ChannelTab)
  end
  local restored = TB.Restore()
  local active = TB.Active()
  if restored or active ~= 1 then TB.Replay() end
  TB.Layout(true)
end)
