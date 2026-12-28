-- unrealUI :: core/versioncheck.lua
--
-- Tells the player once, in chat and in a window (modules/updatepopup.lua),
-- that a guild or group member runs a newer UnrealUI (user request,
-- 2026-12-25). An addon cannot read a website here, so the versions of other
-- players are the only source. The other Unreal addons share their own copy of
-- this in libs/UnrealSettings/Update.lua (master: unrealMap).
--
-- Transport: SendAddonMessage to GUILD, PARTY or RAID, as core/profilesend.lua
-- (comm.addon_message_group_delivery, BEHAVIOR_PARTIALLY_TESTED).
--
-- Message (prefix V.PREFIX): <kind>:<version>
--   H hello  sent once after a load, and on joining a group
--   R reply  sent by a newer UnrealUI that heard an older hello
-- Only the sender's own version is ever sent, never one heard from others.
--
-- Few messages: each player's reply waits a different time, and is dropped when
-- another one already told that channel. At most one reply per REPLY_GAP.

if not UnrealUI then return end -- mobile client: see core/init.lua
local U = UnrealUI

local V = {
  PREFIX = "UUIV1",
  UPDATE_ID = "uui.versioncheck",
  STEP = 0.25,
  LOGIN_WAIT = 15,    -- after the first frame of a load
  GROUP_WAIT = 3,     -- after joining a party or raid
  REPLY_WAIT = 1,     -- shortest reply delay
  REPLY_SLOTS = 32,   -- reply delays of STEP each, picked from the name
  REPLY_GAP = 20,     -- between two replies on one channel
  MAX_LENGTH = 24,
  CHANNELS = { "GUILD", "PARTY", "RAID" },
  known = { GUILD = true, PARTY = true, RAID = true },
  queue = {},         -- channel -> { kind, wait, at }
  sentAt = {},        -- channel -> time of the last message sent there
  group = nil,        -- the group channel already greeted
  entered = false,
  told = false,       -- one notice per load at most
}
U.VersionCheck = V

function V.Parse(text)
  if type(text) ~= "string" or string.len(text) > 14 then return nil end
  local _, _, major, minor, patch = string.find(text, "^(%d+)%.(%d+)%.(%d+)$")
  if not major then return nil end
  return tonumber(major), tonumber(minor), tonumber(patch)
end

-- 1 when a is newer than b, -1 when older, 0 when equal, nil when unreadable.
function V.Compare(a, b)
  local a1, a2, a3 = V.Parse(a)
  local b1, b2, b3 = V.Parse(b)
  if not a1 or not b1 then return nil end
  if a1 ~= b1 then return a1 > b1 and 1 or -1 end
  if a2 ~= b2 then return a2 > b2 and 1 or -1 end
  if a3 ~= b3 then return a3 > b3 and 1 or -1 end
  return 0
end

-- "/uui party test" shows a party that does not exist.
function V.FakeGroup()
  return U.gOverride ~= nil or (U.FakeParty and U.FakeParty.active) and true or false
end

function V.CanSend(channel)
  if channel == "GUILD" then
    local value = U.ProfileSend.Call("IsInGuild")
    return value ~= nil and value ~= false and value ~= 0
  end
  return U.ProfileSend.Channel() == channel
end

-- A fixed delay per character name: no two clients need to share a random seed.
function V.ReplyWait()
  local name = U.ProfileSend.MyName() or ""
  local sum, i = 0, nil
  for i = 1, string.len(name) do sum = sum + string.byte(name, i) * i end
  return V.REPLY_WAIT + math.mod(sum, V.REPLY_SLOTS) * V.STEP
end

-- A waiting hello also carries the version, so it stands for a reply.
function V.Queue(channel, kind, wait)
  local entry = V.queue[channel]
  if entry and (entry.kind == "H" or kind == "R") then return end
  V.queue[channel] = { kind = kind, wait = wait }
  if not U.IsUpdateRegistered(V.UPDATE_ID) then
    U.RegisterUpdate(V.UPDATE_ID, V.STEP, V.Tick)
  end
end

function V.Send(channel, kind, now)
  local send = U.G("SendAddonMessage")
  if type(send) ~= "function" or not V.CanSend(channel) then return end
  V.sentAt[channel] = now
  pcall(send, V.PREFIX, kind .. ":" .. U.version, channel)
end

-- Registered only while a message waits. Delays start here, never in an event:
-- GetTime() is 0 in the loading events (api.gettime_zero_at_entering_world).
function V.Tick()
  local now = GetTime()
  if not U.ready or now <= 0 or V.FakeGroup() then return end
  local waiting = false
  local i
  for i = 1, table.getn(V.CHANNELS) do
    local channel = V.CHANNELS[i]
    local entry = V.queue[channel]
    if entry then
      if not entry.at then
        entry.at = now + entry.wait
        local last = V.sentAt[channel]
        if entry.kind == "R" and last and entry.at < last + V.REPLY_GAP then
          entry.at = last + V.REPLY_GAP
        end
      end
      if now >= entry.at then
        V.queue[channel] = nil
        V.Send(channel, entry.kind, now)
      else
        waiting = true
      end
    end
  end
  if not waiting then U.UnregisterUpdate(V.UPDATE_ID) end
end

-- Once per newer version, for the whole account. The window waits for a calm
-- moment and remembers the version itself once shown.
function V.Tell(version)
  if V.told or not U.ready or U.NoticedVersion() == version then return end
  V.told = true
  U.Print(U.L("VERSION_OUTDATED", version, U.version))
  local popup = U.GetModule("updatepopup")
  if popup then popup.Announce(version) else U.SetNoticedVersion(version) end
end

function V.OnAddonMessage(event, prefix, message, channel, sender)
  if prefix ~= V.PREFIX then return end
  if type(message) ~= "string" or string.len(message) > V.MAX_LENGTH or
     type(channel) ~= "string" or not V.known[channel] or
     U.ProfileSend.Same(sender, U.ProfileSend.MyName()) then
    return
  end
  local _, _, kind, version = string.find(message, "^([HR]):([%d%.]+)$")
  if not kind then return end
  local order = V.Compare(version, U.version)
  if not order then return end
  if order < 0 then
    if kind == "H" then V.Queue(channel, "R", V.ReplyWait()) end
    return
  end
  -- The channel has just been told at least what this reply would say.
  local entry = V.queue[channel]
  if entry and entry.kind == "R" then V.queue[channel] = nil end
  if order > 0 then V.Tell(version) end
end

-- PARTY_MEMBERS_CHANGED comes about once a second in a group: only a change of
-- channel (joined, left, party made a raid) goes further.
function V.OnRoster()
  if not V.entered or V.FakeGroup() then return end
  local channel = U.ProfileSend.Channel()
  if channel == V.group then return end
  V.group = channel
  if channel then V.Queue(channel, "H", V.GROUP_WAIT) end
end

-- Also fires after every loading screen: one hello per load is enough.
function V.OnEnteringWorld()
  if V.entered then return end
  V.entered = true
  V.Queue("GUILD", "H", V.LOGIN_WAIT)
  V.group = U.ProfileSend.Channel()
  if V.group then V.Queue(V.group, "H", V.LOGIN_WAIT) end
end

U.RegisterEvent("CHAT_MSG_ADDON", V.OnAddonMessage)
U.RegisterEvent("PLAYER_ENTERING_WORLD", V.OnEnteringWorld)
U.RegisterEvent("PARTY_MEMBERS_CHANGED", V.OnRoster)
U.RegisterEvent("RAID_ROSTER_UPDATE", V.OnRoster)
