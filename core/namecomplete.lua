-- unrealUI :: core/namecomplete.lua
--
-- Name suggestions for the Send Mail "To" field, both clients (user request
-- 2026-12-20). The list is drawn by modules/mailcomplete.lua (desktop) and
-- mobile/mail.lua (mobile); this file owns the names and the matching.
--
-- Sources, in the order suggested: earlier recipients, the player's other
-- characters (once each has logged in), friends, guild. GetFriendInfo and
-- GetGuildRosterInfo are documented, not runtime-verified.
--
-- Saved in UnrealUIMailDB["realm faction"], outside the profiles so that a
-- shared profile never carries anyone's names.

if not UnrealUI then return end
local U = UnrealUI

local NC = {
  MAX = 6,      -- suggestions shown
  RECENT = 30,  -- recipients kept
}
U.nameComplete = NC

function NC.Call(name, arg)
  local fn = U.G(name)
  if type(fn) ~= "function" then return nil end
  local ok, value
  -- An omitted argument stays omitted: GetFriendInfo(1, nil) is not
  -- GetFriendInfo(1) (api.client_globals_explicit_trailing_nil).
  if arg == nil then ok, value = pcall(fn) else ok, value = pcall(fn, arg) end
  if ok then return value end
  return nil
end

function NC.Name(name, arg)
  local value = NC.Call(name, arg)
  if type(value) == "string" and value ~= "" and value ~= "Unknown" then return value end
  return nil
end

function NC.Fold(text)
  return U.SearchFold and U.SearchFold(text) or string.lower(text)
end

-- This realm and faction's names, nil until the player's are known.
function NC.Book()
  if NC.book then return NC.book end
  local realm = NC.Name("GetRealmName")
  local faction = NC.Name("UnitFactionGroup", "player")
  if not realm or not faction then return nil end
  local db = U.G("UnrealUIMailDB")
  if type(db) ~= "table" then
    U.SetG("UnrealUIMailDB", {})
    db = U.G("UnrealUIMailDB")
    if type(db) ~= "table" then return nil end
  end
  local key = realm .. " " .. faction
  local book = db[key]
  if type(book) ~= "table" then
    book = {}
    db[key] = book
  end
  if type(book.recent) ~= "table" then book.recent = {} end
  if type(book.own) ~= "table" then book.own = {} end
  NC.book = book
  return book
end

-- A letter left for `name`: it is suggested first from now on.
function NC.Remember(name)
  local book = NC.Book()
  if not book or type(name) ~= "string" then return end
  name = string.gsub(string.gsub(name, "^%s+", ""), "%s+$", "")
  if name == "" then return end
  local fold = NC.Fold(name)
  local i
  for i = table.getn(book.recent), 1, -1 do
    if NC.Fold(book.recent[i]) == fold then table.remove(book.recent, i) end
  end
  table.insert(book.recent, 1, name)
  while table.getn(book.recent) > NC.RECENT do table.remove(book.recent) end
end

-- Every known name once, best source first; the player's own name left out.
function NC.Names()
  local names, seen = {}, {}
  local me = NC.Name("UnitName", "player")
  if me then seen[NC.Fold(me)] = true end
  local function Add(name)
    if type(name) ~= "string" or name == "" or name == "Unknown" then return end
    local fold = NC.Fold(name)
    if seen[fold] then return end
    seen[fold] = true
    table.insert(names, name)
  end
  local function AddSorted(list)
    table.sort(list)
    local n
    for n = 1, table.getn(list) do Add(list[n]) end
  end

  local book = NC.Book()
  local i
  if book then
    for i = 1, table.getn(book.recent) do Add(book.recent[i]) end
    local own, name = {}, nil
    for name in pairs(book.own) do table.insert(own, name) end
    AddSorted(own)
  end

  local friends = {}
  for i = 1, tonumber(NC.Call("GetNumFriends")) or 0 do
    local name = NC.Name("GetFriendInfo", i)
    if name then table.insert(friends, name) end
  end
  AddSorted(friends)

  local guild = {}
  for i = 1, tonumber(NC.Call("GetNumGuildMembers")) or 0 do
    local name = NC.Name("GetGuildRosterInfo", i)
    if name then table.insert(guild, name) end
  end
  AddSorted(guild)
  return names
end

-- The names starting with `text`, `text` itself left out.
function NC.Find(text)
  local found = {}
  if type(text) ~= "string" or text == "" then return found end
  local typed = NC.Fold(text)
  local length = string.len(typed)
  local names = NC.Names()
  local i
  for i = 1, table.getn(names) do
    local fold = NC.Fold(names[i])
    if fold ~= typed and string.sub(fold, 1, length) == typed and
       table.getn(found) < NC.MAX then
      table.insert(found, names[i])
    end
  end
  return found
end

-- One field's suggestions. `list` is what to show.
function NC.NewState()
  return { list = {} }
end

-- Follows the field's text; true when `list` changed.
function NC.Step(state, text)
  if text == state.text then return false end
  state.text = text
  state.list = NC.Find(text)
  return true
end

-- Hides the list until the text changes again (a name picked, a reply's
-- prefilled name, the player moved to another field).
function NC.Dismiss(state, text)
  state.text = text
  state.list = {}
end

local function LearnSelf()
  local book, me = NC.Book(), NC.Name("UnitName", "player")
  if book and me then book.own[me] = true end
end

U.RegisterEvent("PLAYER_ENTERING_WORLD", LearnSelf)
