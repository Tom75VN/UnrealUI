-- unrealUI :: core/chatchannel.lua
--
-- Default chat channel per chat tab, both clients: the chat input opens on the
-- channel of the open tab. A tab showing several takes the first usable one of
-- C.order; a tab showing Say among others is a general one and keeps the
-- channel the player chose. A reply or a whisper link is never overridden.
--
-- The input's fields (chatType, stickyType, channelTarget, tellTarget) are the
-- 1.12 ones, not runtime-verified on this client: what each pick saw is kept in
-- UnrealUIDiagDB.chatChannel.
--
-- The tab is read by modules/chat.lua's stock tabs here (C.DesktopTab) and by
-- mobile/chattabs.lua on mobile.

if not UnrealUI then return end
local U = UnrealUI

local C = {
  -- Highest first. SAY is not here: see C.Pick.
  order = { "RAID", "PARTY", "GUILD", "OFFICER", "YELL", "CHANNEL", "WHISPER" },
  shows = {},     -- chat types the open tab shows, refilled at every pick
  channel = nil,  -- id of that tab's first channel
  source = nil,   -- fills the two above; false while the tab is unknown
  applied = nil,  -- channel this file made sticky
  own = nil,      -- the player's sticky channel from before that
  ownTarget = nil,
  whisper = nil,  -- true while a whisper set here is in the input
}
U.chatChannel = C

local function Count(name)
  local fn = U.G(name)
  if not fn then return 0 end
  local ok, value = pcall(fn)
  return ok and tonumber(value) or 0
end

function C.Get(box, field)
  local value = box[field]
  if value == nil and box.GetAttribute then
    local ok, attribute = pcall(box.GetAttribute, box, field)
    if ok then value = attribute end
  end
  return value
end

function C.Set(box, field, value)
  box[field] = value
  if box.SetAttribute then pcall(box.SetAttribute, box, field, value) end
end

function C.UpdateHeader(box)
  local update = U.G("ChatEdit_UpdateHeader")
  if update then pcall(update, box) end
end

-- False when `kind` cannot be sent to now, else its target (true when it
-- needs none).
function C.Target(kind, box)
  if kind == "RAID" then return Count("GetNumRaidMembers") > 0 end
  if kind == "PARTY" then return Count("GetNumPartyMembers") > 0 end
  if kind == "GUILD" or kind == "OFFICER" then return Count("IsInGuild") > 0 end
  if kind == "CHANNEL" then return C.channel or false end
  if kind == "WHISPER" then
    local last = U.G("ChatEdit_GetLastTellTarget")
    if not last then return false end
    local ok, name = pcall(last, box)
    if ok and type(name) == "string" and name ~= "" then return name end
    return false
  end
  return true
end

-- The open tab's channel and its target; nil leaves the player's own.
function C.Pick(box)
  local shows = C.shows
  local n
  if shows.SAY then
    for n = 1, table.getn(C.order) do
      if C.order[n] ~= "YELL" and shows[C.order[n]] then return nil end
    end
    return "SAY"
  end
  for n = 1, table.getn(C.order) do
    local kind = C.order[n]
    if shows[kind] then
      local target = C.Target(kind, box)
      if target then return kind, target end
    end
  end
  -- Out of a party, Party drops below everything else rather than out.
  if shows.PARTY then return "PARTY" end
  return nil
end

function C.Note(box, kind)
  if type(UnrealUIDiagDB) ~= "table" then return end
  local diag = UnrealUIDiagDB.chatChannel
  if type(diag) ~= "table" then
    diag = {}
    UnrealUIDiagDB.chatChannel = diag
  end
  local shown, key = "", nil
  for key in pairs(C.shows) do shown = shown .. key .. " " end
  diag.shows, diag.pick = shown, kind or "own"
  diag.chatType = tostring(C.Get(box, "chatType"))
  diag.stickyType = tostring(C.Get(box, "stickyType"))
end

-- `force`: a tab was picked while the input is open, which wins over whatever
-- the input holds.
function C.Apply(force)
  local box = U.G("ChatFrameEditBox")
  if not box or not C.source then return end
  local key
  for key in pairs(C.shows) do C.shows[key] = nil end
  C.channel = nil
  if not C.source() then return end

  local current = C.Get(box, "chatType")
  local sticky = C.Get(box, "stickyType")
  -- A reply or a whisper link has chosen already.
  if not force then
    if current and sticky and current ~= sticky then return end
    if not sticky and current == "WHISPER" then return end
  end

  local kind, target = C.Pick(box)
  C.Note(box, kind)
  if kind then
    if kind ~= "WHISPER" then
      if sticky ~= C.applied then
        C.own, C.ownTarget = sticky, C.Get(box, "channelTarget")
      end
      C.applied = kind
    end
  elseif C.applied and sticky == C.applied then
    kind, target = C.own or "SAY", C.ownTarget
    C.applied = nil
  else
    C.applied = nil
    if not force or not sticky then return end
    kind = sticky
  end

  if kind == "CHANNEL" and target then C.Set(box, "channelTarget", target) end
  if kind == "WHISPER" and target then C.Set(box, "tellTarget", target) end
  C.whisper = kind == "WHISPER" and target and true or nil
  C.Set(box, "chatType", kind)
  if kind ~= "WHISPER" then C.Set(box, "stickyType", kind) end
  C.UpdateHeader(box)
end

function C.OnShow()
  C.Apply()
end

-- A whisper set here does not outlive the input: a touch close hides it
-- without the Escape handler that would reset it.
function C.OnHide()
  local box = U.G("ChatFrameEditBox")
  if not C.whisper or not box then return end
  C.whisper = nil
  local sticky = C.Get(box, "stickyType")
  if sticky and C.Get(box, "chatType") == "WHISPER" then
    C.Set(box, "chatType", sticky)
  end
end

function C.Hook(source)
  C.source = source
  local box = U.G("ChatFrameEditBox")
  if C.hooked or not box or type(box.HookScript) ~= "function" then return end
  C.hooked = true
  pcall(box.HookScript, box, "OnShow", C.OnShow)
  pcall(box.HookScript, box, "OnHide", C.OnHide)
end

-- Desktop: the stock chat windows -------------------------------------------

C.WINDOWS = 7

-- The docked window in front.
function C.DesktopIndex()
  local frame = U.G("SELECTED_DOCK_FRAME")
  if frame and frame.GetID then
    local ok, id = pcall(frame.GetID, frame)
    if ok and tonumber(id) and id > 0 then return id end
  end
  local info = U.G("GetChatWindowInfo")
  local n
  for n = C.WINDOWS, 2, -1 do
    frame = U.G("ChatFrame" .. n)
    if info and frame and frame.IsVisible then
      local shown, visible = pcall(frame.IsVisible, frame)
      local ok, _, _, _, _, _, _, _, _, docked = pcall(info, n)
      if shown and visible and visible ~= 0 and ok and docked then return n end
    end
  end
  return 1
end

function C.DesktopTab()
  local index = C.DesktopIndex()
  local messages = U.G("GetChatWindowMessages")
  local channels = U.G("GetChatWindowChannels")
  local lookup = U.G("GetChannelName")
  if not messages then return false end
  local groups = { pcall(messages, index) }
  if not groups[1] then return false end
  local n
  for n = 2, table.getn(groups) do
    if type(groups[n]) == "string" then
      C.shows[string.upper(groups[n])] = true
    end
  end
  if channels and lookup then
    local ok, name = pcall(channels, index)
    if ok and name then
      local found, id = pcall(lookup, name)
      if found and tonumber(id) and tonumber(id) > 0 then
        C.shows.CHANNEL, C.channel = true, tonumber(id)
      end
    end
  end
  return true
end

function C.OnTabClick()
  local box = U.G("ChatFrameEditBox")
  if not box or not box.IsVisible then return end
  local ok, visible = pcall(box.IsVisible, box)
  if ok and visible and visible ~= 0 then C.Apply(true) end
end

function C.HookDesktop()
  C.Hook(C.DesktopTab)
  if C.tabsHooked then return end
  C.tabsHooked = true
  local n
  for n = 1, C.WINDOWS do
    local tab = U.G("ChatFrame" .. n .. "Tab")
    if tab and type(tab.HookScript) == "function" then
      pcall(tab.HookScript, tab, "OnClick", C.OnTabClick)
    end
  end
end
