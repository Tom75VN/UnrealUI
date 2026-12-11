-- unrealUI :: core/profilesend.lua
--
-- Sends the active profile to another player in game (user request,
-- 2026-12-11): the receiver gets a popup and chooses Accept or Decline; on
-- Accept the share string (core/profileshare.lua) arrives in pieces and is
-- imported as a new profile, as a pasted string is.
--
-- Transport: SendAddonMessage (documentation.json global:Communication:
-- SendAddonMessage, DOCUMENTED_NOT_RUNTIME_VERIFIED; CHAT_MSG_ADDON has no
-- capture yet). The client documents no whisper-target argument, so messages
-- go to the PARTY or RAID channel and carry the receiver's name; every other
-- member's UnrealUI drops them. Both players must be in the same group.
--
-- Message (prefix PSend.PREFIX): <kind>:<to>:<id>[:<rest>]
--   O offer   rest = <chunks>:<length>    sender -> receiver
--   A accept                              receiver -> sender
--   N decline rest = "no" | "busy"        receiver -> sender
--   D data    rest = <seq>:<base64 text>  sender -> receiver
-- The share string is base64 only, so ":" never appears inside a piece.
--
-- Spam limits: the sender may offer once per SEND_COOLDOWN (5 min) and runs one
-- transfer at a time; the receiver shows at most OFFER_MAX popups per
-- OFFER_WINDOW from everyone, mutes a declined sender for MUTE_TIME, answers
-- "busy" while a popup or transfer is up, and drops data it did not accept.

if not UnrealUI then return end -- mobile client: see core/init.lua
local U = UnrealUI

local PSend = {
  PREFIX = "UUIP1",
  UPDATE_ID = "uui.profilesend",
  OWNER = "profilesend",
  CHUNK = 200,          -- base64 chars per message (255-byte line limit)
  STEP = 0.25,          -- one piece per step: about 800 chars per second
  MAX_CHUNKS = 400,     -- 80000 chars; a larger string is refused both ways
  OFFER_WAIT = 40,      -- sender gives up on an unanswered offer
  ASK_TIME = 30,        -- the popup closes itself and declines
  DATA_WAIT = 20,       -- receiver drops a transfer with no piece this long
  SEND_COOLDOWN = 300,  -- sender: one share every 5 minutes (user request)
  MUTE_TIME = 300,      -- receiver: a declined sender's offers are ignored
  OFFER_WINDOW = 60,    -- receiver: at most OFFER_MAX popups per window
  OFFER_MAX = 3,
  MUTE_CAP = 50,        -- muted names kept before the list starts over
  out = nil,            -- the transfer this player sends
  inc = nil,            -- the transfer this player receives
  muted = {}, mutedCount = 0,
  offerTimes = {},
  lastSend = nil,
}
U.ProfileSend = PSend

function PSend.Call(name, a)
  local fn = U.G(name)
  if type(fn) ~= "function" then return nil end
  local ok, value = pcall(fn, a)
  if ok then return value end
  return nil
end

function PSend.MyName()
  return PSend.Call("UnitName", "player")
end

function PSend.Same(a, b)
  return type(a) == "string" and type(b) == "string" and
         string.lower(a) == string.lower(b)
end

-- RAID inside a raid, PARTY in a party, nil alone.
function PSend.Channel()
  if (tonumber(PSend.Call("GetNumRaidMembers")) or 0) > 0 then return "RAID" end
  if (tonumber(PSend.Call("GetNumPartyMembers")) or 0) > 0 then return "PARTY" end
  return nil
end

-- The group member's name as the client spells it, or nil.
function PSend.GroupMember(name)
  local raid = tonumber(PSend.Call("GetNumRaidMembers")) or 0
  local i
  if raid > 0 then
    for i = 1, raid do
      local member = PSend.Call("UnitName", "raid" .. i)
      if PSend.Same(member, name) then return member end
    end
    return nil
  end
  for i = 1, 4 do
    local member = PSend.Call("UnitName", "party" .. i)
    if PSend.Same(member, name) then return member end
  end
  return nil
end

function PSend.Post(kind, to, id, rest)
  local send = U.G("SendAddonMessage")
  local channel = PSend.Channel()
  if type(send) ~= "function" or not channel then return false end
  local text = kind .. ":" .. to .. ":" .. id
  if rest then text = text .. ":" .. rest end
  local ok = pcall(send, PSend.PREFIX, text, channel)
  return ok
end

function PSend.Wake()
  if not U.IsUpdateRegistered(PSend.UPDATE_ID) then
    U.RegisterUpdate(PSend.UPDATE_ID, PSend.STEP, PSend.Tick)
  end
end

-- ---------------------------------------------------------------------------
-- Sender
-- ---------------------------------------------------------------------------

-- name: a party or raid member, typed by the player (user request: no target).
-- Returns ok, message (localized, for the caller to print or show).
function U.SendProfileTo(name)
  local now = GetTime()
  if PSend.out then return false, U.L("PROFILE_SEND_BUSY") end
  if PSend.lastSend and now - PSend.lastSend < PSend.SEND_COOLDOWN then
    return false, U.L("PROFILE_SEND_COOLDOWN",
                      math.ceil((PSend.SEND_COOLDOWN - (now - PSend.lastSend)) / 60))
  end
  if type(name) == "string" then name = string.gsub(name, "%s+", "") end
  if type(name) ~= "string" or name == "" then
    return false, U.L("PROFILE_SEND_NO_NAME")
  end
  if PSend.Same(name, PSend.MyName()) then
    return false, U.L("PROFILE_SEND_SELF")
  end
  local member = PSend.GroupMember(name)
  if not member then return false, U.L("PROFILE_SEND_NOT_GROUP", name) end
  if type(U.G("SendAddonMessage")) ~= "function" then
    return false, U.L("PROFILE_SEND_UNAVAILABLE")
  end

  local text = U.ExportProfileString and U.ExportProfileString()
  if not text then return false, U.L("PROFILE_SHARE_EXPORT_FAILED") end
  local length = string.len(text)
  local chunks = math.ceil(length / PSend.CHUNK)
  if chunks > PSend.MAX_CHUNKS then
    return false, U.L("PROFILE_SEND_TOO_LARGE")
  end

  local id = tostring(math.random(1, 999999))
  if not PSend.Post("O", member, id, chunks .. ":" .. length) then
    return false, U.L("PROFILE_SEND_UNAVAILABLE")
  end
  PSend.out = {
    to = member, id = id, text = text, chunks = chunks, seq = 0,
    at = now, sending = false,
  }
  PSend.lastSend = now
  PSend.Wake()
  return true, U.L("PROFILE_SEND_OFFERED", member)
end

function PSend.SendStep(out)
  out.seq = out.seq + 1
  local first = (out.seq - 1) * PSend.CHUNK + 1
  local piece = string.sub(out.text, first, first + PSend.CHUNK - 1)
  if not PSend.Post("D", out.to, out.id, out.seq .. ":" .. piece) then
    U.Print(U.L("PROFILE_SEND_LOST", out.to))
    PSend.out = nil
    return
  end
  if out.seq >= out.chunks then
    U.Print(U.L("PROFILE_SEND_DONE", out.to))
    PSend.out = nil
  end
end

-- ---------------------------------------------------------------------------
-- Receiver
-- ---------------------------------------------------------------------------

function PSend.Mute(key, now)
  if PSend.mutedCount >= PSend.MUTE_CAP then
    PSend.muted, PSend.mutedCount = {}, 0
  end
  if not PSend.muted[key] then PSend.mutedCount = PSend.mutedCount + 1 end
  PSend.muted[key] = now + PSend.MUTE_TIME
end

-- True when another offer may raise a popup now; counts it if so.
function PSend.TakeOfferSlot(now)
  local times, i = PSend.offerTimes, nil
  for i = table.getn(times), 1, -1 do
    if now - times[i] > PSend.OFFER_WINDOW then table.remove(times, i) end
  end
  if table.getn(times) >= PSend.OFFER_MAX then return false end
  table.insert(times, now)
  return true
end

function PSend.Accept()
  local inc = PSend.inc
  if not inc or inc.accepted then return end
  if not PSend.Post("A", inc.from, inc.id) then
    U.Print(U.L("PROFILE_SEND_FAILED", inc.from))
    PSend.inc = nil
    return
  end
  inc.accepted = true
  inc.at = GetTime()
  U.Print(U.L("PROFILE_SEND_RECEIVING", inc.from))
  PSend.Wake()
end

function PSend.Decline()
  local inc = PSend.inc
  if not inc or inc.accepted then return end
  PSend.Post("N", inc.from, inc.id, "no")
  PSend.Mute(inc.key, GetTime())
  PSend.inc = nil
end

function PSend.Finish(inc)
  PSend.inc = nil
  local text = table.concat(inc.got, "", 1, inc.chunks)
  if string.len(text) ~= inc.length or not U.ImportProfileString then
    U.Print(U.L("PROFILE_SEND_FAILED", inc.from))
    return
  end
  local ok, result = U.ImportProfileString(text)
  if not ok then
    U.Print(U.L("PROFILE_SEND_FAILED", inc.from))
    return
  end
  U.Print(U.L("PROFILE_RELOAD_NOTICE", U.L("PROFILE_SEND_IMPORTED", result, inc.from)))
end

PSend.handlers = {}

PSend.handlers.O = function(sender, id, rest, now)
  local _, _, chunks, length = string.find(rest, "^(%d+):(%d+)$")
  chunks, length = tonumber(chunks), tonumber(length)
  if not chunks or not length or chunks < 1 or chunks > PSend.MAX_CHUNKS or
     length > chunks * PSend.CHUNK or length <= (chunks - 1) * PSend.CHUNK then
    return
  end
  local key = string.lower(sender)
  local mutedUntil = PSend.muted[key]
  if mutedUntil and now < mutedUntil then return end
  if not PSend.TakeOfferSlot(now) then return end
  if PSend.inc or PSend.out or U.IsConfirmShown() then
    PSend.Post("N", sender, id, "busy")
    return
  end
  PSend.inc = {
    from = sender, key = key, id = id, chunks = chunks, length = length,
    got = {}, count = 0, at = now, accepted = false,
  }
  U.ShowConfirm({
    owner = PSend.OWNER,
    text = U.L("PROFILE_SEND_ASK", sender),
    detail = U.L("PROFILE_SEND_ASK_DETAIL"),
    acceptText = U.L("COMMON_ACCEPT"),
    cancelText = U.L("PROFILE_SEND_DECLINE"),
    onAccept = PSend.Accept,
    onCancel = PSend.Decline,
  })
  PSend.Wake()
end

PSend.handlers.A = function(sender, id)
  local out = PSend.out
  if not out or out.sending or out.id ~= id or not PSend.Same(sender, out.to) then
    return
  end
  out.sending = true
  U.Print(U.L("PROFILE_SEND_ACCEPTED", out.to))
end

PSend.handlers.N = function(sender, id, rest)
  local out = PSend.out
  if not out or out.sending or out.id ~= id or not PSend.Same(sender, out.to) then
    return
  end
  U.Print(U.L(rest == "busy" and "PROFILE_SEND_REFUSED_BUSY" or
              "PROFILE_SEND_DECLINED", out.to))
  -- "busy" showed the receiver no popup, so it does not use the 5 minutes.
  if rest == "busy" then PSend.lastSend = nil end
  PSend.out = nil
end

PSend.handlers.D = function(sender, id, rest, now)
  local inc = PSend.inc
  if not inc or not inc.accepted or inc.id ~= id or inc.key ~= string.lower(sender) then
    return
  end
  local _, _, seq, piece = string.find(rest, "^(%d+):([%w%+/]+)$")
  seq = tonumber(seq)
  if not seq or seq < 1 or seq > inc.chunks or
     string.len(piece) > PSend.CHUNK then
    return
  end
  inc.at = now
  if inc.got[seq] then return end
  inc.got[seq] = piece
  inc.count = inc.count + 1
  if inc.count >= inc.chunks then PSend.Finish(inc) end
end

function PSend.OnAddonMessage(event, prefix, message, channel, sender)
  if prefix ~= PSend.PREFIX then return end
  if type(message) ~= "string" or type(sender) ~= "string" or
     string.len(message) > 255 then
    return
  end
  local me = PSend.MyName()
  if not me or PSend.Same(sender, me) then return end
  local _, _, kind, to, id, rest =
    string.find(message, "^(%u):([^:]+):(%d+):?(.*)$")
  if not kind or not PSend.Same(to, me) then return end
  local handler = PSend.handlers[kind]
  if handler then handler(sender, id, rest or "", GetTime()) end
end

-- ---------------------------------------------------------------------------
-- Timeouts and the send pace; registered only while a transfer is open.
-- ---------------------------------------------------------------------------

function PSend.Tick()
  local now = GetTime()
  local out = PSend.out
  if out then
    if out.sending then
      PSend.SendStep(out)
    elseif now - out.at > PSend.OFFER_WAIT then
      U.Print(U.L("PROFILE_SEND_NO_ANSWER", out.to))
      PSend.out = nil
    end
  end

  local inc = PSend.inc
  if inc then
    if not inc.accepted then
      if now - inc.at > PSend.ASK_TIME then
        U.HideConfirm(PSend.OWNER)
        PSend.Decline()
      end
    elseif now - inc.at > PSend.DATA_WAIT then
      U.Print(U.L("PROFILE_SEND_FAILED", inc.from))
      PSend.inc = nil
    end
  end

  if not PSend.out and not PSend.inc then
    U.UnregisterUpdate(PSend.UPDATE_ID)
  end
end

U.RegisterEvent("CHAT_MSG_ADDON", PSend.OnAddonMessage)
