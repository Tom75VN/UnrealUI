-- unrealUI :: modules/chatpresence.lua
--
-- Hides the "has come online" / "has gone offline" chat lines
-- (chat.presence_lines_filtered_by_addmessage). The online sound stays: the
-- client plays it itself, with no Lua call, no event and no per-sound setting,
-- even with the online text blanked (user report 2026-12-08). Tested on
-- Android; desktop not tested.

if not UnrealUI then return end
local U = UnrealUI

local Presence = U.RegisterModule("chatpresence")

local MAX_CHAT_FRAMES = 7

-- Names are multi-byte on some realms: exclude a literal space, not %s.
local patterns = {
  "^%[?[^ :%[%]]+%]? has come online%.$",
  "^%[?[^ :%[%]]+%]? has gone offline%.$",
}

local function Plain(text)
  text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
  text = string.gsub(text, "|r", "")
  text = string.gsub(text, "|H.-|h(.-)|h", "%1")
  return text
end

local function AddClientPattern(global)
  local text = U.G(global)
  if type(text) ~= "string" or not string.find(text, "%s", 1, true) then return end
  text = string.gsub(Plain(text), "([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
  text = string.gsub(text, "%%%%s", "[^ :%%[%%]]+")
  table.insert(patterns, "^" .. text .. "$")
end

local function IsPresenceLine(text)
  if type(text) ~= "string" then return false end
  text = Plain(text)
  local i
  for i = 1, table.getn(patterns) do
    if string.find(text, patterns[i]) then return true end
  end
  return false
end

local function HookChatFrame(chat)
  local original = chat.AddMessage
  if type(original) ~= "function" then return end
  chat.AddMessage = function(self, text, r, g, b, id, hold)
    if IsPresenceLine(text) then return end
    -- Omitted arguments stay omitted rather than becoming explicit nils.
    if r == nil then return original(self, text) end
    if id == nil then return original(self, text, r, g, b) end
    if hold == nil then return original(self, text, r, g, b, id) end
    return original(self, text, r, g, b, id, hold)
  end
end

function Presence:OnEnable()
  AddClientPattern("ERR_FRIEND_ONLINE_SS")
  AddClientPattern("ERR_FRIEND_OFFLINE_S")
  -- Last: AddClientPattern above needs the original text. Blank, the client
  -- drops the online message (its FRIENDJOINGAME sound still plays).
  U.SetG("ERR_FRIEND_ONLINE_SS", "")
  local i
  for i = 1, MAX_CHAT_FRAMES do
    local chat = U.G("ChatFrame" .. i)
    if chat then pcall(HookChatFrame, chat) end
  end
end
