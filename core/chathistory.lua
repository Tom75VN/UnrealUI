-- unrealUI :: core/chathistory.lua
--
-- Chat history kept across /reload and relog: the store, both clients. The
-- client can only write chat to a log file (LoggingChat), which an addon cannot
-- read back, so the lines shown are kept in a SavedVariable of our own and added
-- to the chat again at login. Written as each line arrives: /reload does not
-- keep what PLAYER_LOGOUT writes
-- (savedvariables.reload_skips_player_logout_writes).
--
-- modules/chathistory.lua records and restores on desktop, mobile/chattabs.lua
-- on mobile (it needs each line's kind for the tabs).

if not UnrealUI then return end
local U = UnrealUI

local H = {
  KEEP = 100,        -- lines per desktop chat window
  MOBILE_KEEP = 200, -- lines for all the mobile tabs together
  MAX_TEXT = 1000,   -- bytes; a longer line (an addon dump) is not saved
}
U.chatHistory = H

-- UnrealUIChatHistoryDB is per character. Read it only once SavedVariables are
-- loaded, and through here each time: clearing replaces the table.
function H.DB()
  if type(UnrealUIChatHistoryDB) ~= "table" then UnrealUIChatHistoryDB = {} end
  return UnrealUIChatHistoryDB
end

function H.Enabled()
  return H.DB().off ~= true
end

function H.SetEnabled(on)
  H.DB().off = (not on) and true or nil
end

-- The saved lines of one window, oldest first.
function H.Lines(key)
  local db = H.DB()
  if type(db[key]) ~= "table" then db[key] = {} end
  return db[key]
end

function H.Add(key, keep, text, r, g, b, kind)
  if not H.Enabled() or string.len(text) > H.MAX_TEXT then return end
  local list = H.Lines(key)
  local entry
  while table.getn(list) >= keep do entry = table.remove(list, 1) end
  if type(entry) ~= "table" then entry = {} end
  entry.text, entry.r, entry.g, entry.b, entry.kind = text, r, g, b, kind
  table.insert(list, entry)
end

function H.Valid(entry)
  return type(entry) == "table" and type(entry.text) == "string"
end

-- Forgets the saved lines and empties the chat (H.OnClear, per client).
function U.ClearChatHistory()
  UnrealUIChatHistoryDB = { off = H.DB().off }
  if H.OnClear then H.OnClear() end
end
