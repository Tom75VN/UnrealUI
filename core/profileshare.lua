-- unrealUI :: core/profileshare.lua
--
-- Profile sharing (user request, 2026-12-08): the active profile becomes one
-- text string a player can copy and give to another, who pastes it to get a
-- new profile with the same HUD settings. The settings pages (desktop
-- modules/settings.lua, mobile mobile/settingsdata.lua) only show a field and
-- two buttons; storing the import is core/config.lua's U.ImportProfile.
--
-- String: "UUI1" + 4-char checksum + payload, all in the base64 alphabet so
-- no character has a meaning to the client's text renderer ("|" escapes).
-- Payload: the profile serialized, LZW-compressed, packed 6 bits per char.
-- Lua 5.0 here: no `%`, no `#`, no bit library; arithmetic only.

if not UnrealUI then return end -- mobile client: see core/init.lua
local U = UnrealUI

local PS = {
  PREFIX = "UUI1",
  ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/",
  MAX_INPUT = 200000,
  MAX_DEPTH = 8,
  MAX_ENTRIES = 50000,
  -- Character data, not HUD settings: left out of a shared string.
  SKIP = {
    crafttracker = { professions = true, recipes = true, reagents = true },
    questlog = { trackedQuests = true },
    healpredict = { amounts = true },
  },
}
U.ProfileShare = PS

-- The desktop settings page hides the share field and buttons: addons have no
-- clipboard route there (knowledge ui.system_clipboard_unavailable), so a
-- string cannot leave the game. Set true once the client adds copy to
-- clipboard (ROADMAP.md). Mobile shows them (user request, 2026-12-10): the
-- phone keyboard copies a field's text (mobile/settingsdata.lua).
U.PROFILE_SHARE_SHOWN = false

PS.CHAR, PS.VALUE = {}, {}
do
  local i
  for i = 1, 64 do
    local c = string.sub(PS.ALPHABET, i, i)
    PS.CHAR[i - 1] = c
    PS.VALUE[c] = i - 1
  end
end

local function Mod(a, b)
  return a - math.floor(a / b) * b
end

-- Same rule as core/config.lua's IsSafeString: nothing the SavedVariables
-- writer could mangle gets in.
local function SafeString(value)
  return type(value) == "string" and not string.find(value, "\\", 1, true) and
         not string.find(value, "%c")
end

local function FiniteNumber(value)
  return type(value) == "number" and value == value and
         value ~= 1 / 0 and value ~= -1 / 0
end

-- ---------------------------------------------------------------------------
-- Serialize: { ... } tables, s<len>:<bytes>, n<number>;, t, f
-- ---------------------------------------------------------------------------

local function KeyOrder(a, b)
  local ta, tb = type(a), type(b)
  if ta ~= tb then return ta < tb end
  return a < b
end

function PS.Write(out, value, depth)
  local t = type(value)
  if t == "table" then
    if depth > PS.MAX_DEPTH then return false end
    local keys, key = {}, nil
    for key in pairs(value) do
      if (type(key) == "string" and SafeString(key)) or FiniteNumber(key) then
        table.insert(keys, key)
      end
    end
    table.sort(keys, KeyOrder)
    table.insert(out, "{")
    local i
    for i = 1, table.getn(keys) do
      key = keys[i]
      local mark = table.getn(out)
      if not (PS.Write(out, key, depth + 1) and
              PS.Write(out, value[key], depth + 1)) then
        while table.getn(out) > mark do table.remove(out) end
      end
    end
    table.insert(out, "}")
    return true
  elseif t == "string" then
    if not SafeString(value) then return false end
    table.insert(out, "s" .. string.len(value) .. ":" .. value)
  elseif t == "number" then
    if not FiniteNumber(value) then return false end
    local text = tostring(value)
    if tonumber(text) ~= value then text = string.format("%.17g", value) end
    table.insert(out, "n" .. text .. ";")
  elseif t == "boolean" then
    table.insert(out, value and "t" or "f")
  else
    return false
  end
  return true
end

-- Returns value, next position; nil on anything malformed.
function PS.Read(text, pos, depth, state)
  local c = string.sub(text, pos, pos)
  if c == "{" then
    if depth > PS.MAX_DEPTH then return nil end
    local result = {}
    pos = pos + 1
    while string.sub(text, pos, pos) ~= "}" do
      state.entries = state.entries + 1
      if state.entries > PS.MAX_ENTRIES then return nil end
      local key, value
      key, pos = PS.Read(text, pos, depth + 1, state)
      if key == nil or type(key) == "table" or type(key) == "boolean" then
        return nil
      end
      value, pos = PS.Read(text, pos, depth + 1, state)
      if value == nil then return nil end
      result[key] = value
    end
    return result, pos + 1
  elseif c == "s" then
    local _, stop, size = string.find(text, "^(%d+):", pos + 1)
    if not stop then return nil end
    size = tonumber(size)
    local value = string.sub(text, stop + 1, stop + size)
    if string.len(value) ~= size or not SafeString(value) then return nil end
    return value, stop + size + 1
  elseif c == "n" then
    local stop = string.find(text, ";", pos + 1, true)
    if not stop then return nil end
    local value = tonumber(string.sub(text, pos + 1, stop - 1))
    if not FiniteNumber(value) then return nil end
    return value, stop + 1
  elseif c == "t" then
    return true, pos + 1
  elseif c == "f" then
    return false, pos + 1
  end
  return nil
end

-- ---------------------------------------------------------------------------
-- LZW over bytes. The k-th code is written in as many bits as the largest
-- code that can exist then (254 + k), which the reader knows too.
-- ---------------------------------------------------------------------------

function PS.Compress(text)
  local out, dict, nextCode = {}, {}, 256
  local buffer, bits, width, limit, count = 0, 0, 8, 256, 0
  local i

  local function Emit(code)
    count = count + 1
    while 254 + count >= limit do
      width, limit = width + 1, limit * 2
    end
    buffer = buffer * 2 ^ width + code
    bits = bits + width
    while bits >= 6 do
      local div = 2 ^ (bits - 6)
      local sextet = math.floor(buffer / div)
      table.insert(out, PS.CHAR[sextet])
      buffer = buffer - sextet * div
      bits = bits - 6
    end
  end

  for i = 0, 255 do dict[string.char(i)] = i end
  local w = ""
  for i = 1, string.len(text) do
    local c = string.sub(text, i, i)
    local wc = w .. c
    if dict[wc] then
      w = wc
    else
      Emit(dict[w])
      dict[wc] = nextCode
      nextCode = nextCode + 1
      w = c
    end
  end
  if w ~= "" then Emit(dict[w]) end
  if bits > 0 then table.insert(out, PS.CHAR[buffer * 2 ^ (6 - bits)]) end
  return table.concat(out)
end

function PS.Decompress(packed)
  local dict, nextCode = {}, 256
  local buffer, bits, width, limit, count = 0, 0, 8, 256, 0
  local out, prev, pos, size = {}, nil, 1, string.len(packed)
  local i
  for i = 0, 255 do dict[i] = string.char(i) end

  while true do
    while 254 + count + 1 >= limit do
      width, limit = width + 1, limit * 2
    end
    while bits < width and pos <= size do
      local value = PS.VALUE[string.sub(packed, pos, pos)]
      if not value then return nil end
      buffer, bits, pos = buffer * 64 + value, bits + 6, pos + 1
    end
    if bits < width then break end
    local div = 2 ^ (bits - width)
    local code = math.floor(buffer / div)
    buffer, bits = buffer - code * div, bits - width
    count = count + 1

    local entry = dict[code]
    if not entry then
      if prev and code == nextCode then
        entry = prev .. string.sub(prev, 1, 1)
      else
        return nil
      end
    end
    table.insert(out, entry)
    if prev then
      dict[nextCode] = prev .. string.sub(entry, 1, 1)
      nextCode = nextCode + 1
    end
    prev = entry
  end
  if not prev then return nil end
  return table.concat(out)
end

-- 24-bit rolling hash as 4 alphabet chars: a cut or mistyped string is
-- refused instead of half-imported.
function PS.Checksum(text)
  local hash, i = 0, nil
  for i = 1, string.len(text) do
    hash = Mod(hash * 31 + string.byte(text, i), 16777216)
  end
  local result, n = "", nil
  for n = 1, 4 do
    result = PS.CHAR[Mod(hash, 64)] .. result
    hash = math.floor(hash / 64)
  end
  return result
end

-- ---------------------------------------------------------------------------
-- Public
-- ---------------------------------------------------------------------------

-- The profile without PS.SKIP; shallow copies, U.db itself is not touched.
function PS.Shareable(db)
  local copy, key, value = {}, nil, nil
  for key, value in pairs(db) do copy[key] = value end
  if type(db.modules) ~= "table" then return copy end
  copy.modules = {}
  for key, value in pairs(db.modules) do
    local skip = PS.SKIP[key]
    if skip and type(value) == "table" then
      local entry, k, v = {}, nil, nil
      for k, v in pairs(value) do
        if not skip[k] then entry[k] = v end
      end
      value = entry
    end
    copy.modules[key] = value
  end
  return copy
end

-- The active profile as a share string, or nil.
function U.ExportProfileString()
  if type(U.db) ~= "table" then return nil end
  local out = {}
  if not PS.Write(out, PS.Shareable(U.db), 1) then return nil end
  local text = table.concat(out)
  return PS.PREFIX .. PS.Checksum(text) .. PS.Compress(text)
end

-- Decodes a pasted string into a new profile and selects it.
-- Returns ok, name or false, reason ("empty" | "invalid").
function U.ImportProfileString(input)
  if type(input) ~= "string" then return false, "empty" end
  local text = string.gsub(input, "%s+", "")
  if text == "" then return false, "empty" end
  if string.len(text) > PS.MAX_INPUT then return false, "invalid" end
  if string.sub(text, 1, 4) ~= PS.PREFIX then return false, "invalid" end

  local checksum = string.sub(text, 5, 8)
  local ok, raw = pcall(PS.Decompress, string.sub(text, 9))
  if not ok or not raw or PS.Checksum(raw) ~= checksum then
    return false, "invalid"
  end
  local data, stop
  ok, data, stop = pcall(PS.Read, raw, 1, 1, { entries = 0 })
  if not ok or type(data) ~= "table" or stop ~= string.len(raw) + 1 or
     type(data.modules) ~= "table" then
    return false, "invalid"
  end
  if type(U.ImportProfile) ~= "function" then return false, "invalid" end
  local created, name = U.ImportProfile(data, "Shared Profile")
  if not created then return false, "invalid" end
  return true, name
end
