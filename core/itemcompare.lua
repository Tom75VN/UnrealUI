-- unrealUI :: core/itemcompare.lua
--
-- The parts of item comparison that draw nothing: which worn slots an item
-- competes with, and the stat change of swapping it in. Desktop draws it with
-- the ShoppingTooltips (core/itemslot.lua, modules/tooltip.lua); the mobile
-- client, where those files are off, with mobile/compare.lua, hosting this file
-- on UnrealUIMobile.

if not (UnrealUI or UnrealUIMobile) then return end
local U = UnrealUIMobile or UnrealUI

local compare = {}
U.compare = compare

-- GetItemInfo's documented eighth result is its INVTYPE_* token. Each token
-- maps to its documented paper-doll slot name, which GetInventorySlotInfo
-- resolves for this client. Rings and trinkets intentionally return both
-- candidates so the two native shopping tooltips can show both worn items.
local COMPARE_SLOTS = {
  INVTYPE_HEAD = { "HeadSlot" },
  INVTYPE_NECK = { "NeckSlot" },
  INVTYPE_SHOULDER = { "ShoulderSlot" },
  INVTYPE_BODY = { "ShirtSlot" },
  INVTYPE_CHEST = { "ChestSlot" },
  INVTYPE_ROBE = { "ChestSlot" },
  INVTYPE_WAIST = { "WaistSlot" },
  INVTYPE_LEGS = { "LegsSlot" },
  INVTYPE_FEET = { "FeetSlot" },
  INVTYPE_WRIST = { "WristSlot" },
  INVTYPE_HAND = { "HandsSlot" },
  INVTYPE_FINGER = { "Finger0Slot", "Finger1Slot" },
  INVTYPE_TRINKET = { "Trinket0Slot", "Trinket1Slot" },
  INVTYPE_CLOAK = { "BackSlot" },
  INVTYPE_WEAPON = { "MainHandSlot" },
  INVTYPE_2HWEAPON = { "MainHandSlot" },
  INVTYPE_WEAPONMAINHAND = { "MainHandSlot" },
  INVTYPE_WEAPONOFFHAND = { "SecondaryHandSlot" },
  INVTYPE_SHIELD = { "SecondaryHandSlot" },
  INVTYPE_HOLDABLE = { "SecondaryHandSlot" },
  INVTYPE_RANGED = { "RangedSlot" },
  INVTYPE_RANGEDRIGHT = { "RangedSlot" },
  INVTYPE_THROWN = { "RangedSlot" },
  INVTYPE_RELIC = { "RangedSlot" },
  INVTYPE_TABARD = { "TabardSlot" },
  INVTYPE_AMMO = { "AmmoSlot" },
}

-- The worn items `link` would compete with: a list of { slot = inventory slot
-- id, link = worn item's link }, empty slots left out.
function compare.Worn(link)
  local worn = {}
  if type(link) ~= "string" then return worn end

  -- By item id when the link carries one, as mobile/bagsdetail.lua reads it.
  local _, _, id = string.find(link, "item:(%d+)")
  local infoOk, _, _, _, _, _, _, _, equipLoc = pcall(GetItemInfo, link)
  if (not infoOk or type(equipLoc) ~= "string") and id then
    infoOk, _, _, _, _, _, _, _, equipLoc = pcall(GetItemInfo, tonumber(id))
  end
  if not infoOk or type(equipLoc) ~= "string" then return worn end

  local slots = COMPARE_SLOTS[equipLoc]
  local inventoryLink = U.G("GetInventoryItemLink")
  local inventorySlotInfo = U.G("GetInventorySlotInfo")
  if not slots or type(inventoryLink) ~= "function" or
     type(inventorySlotInfo) ~= "function" then return worn end

  local i
  for i = 1, table.getn(slots) do
    local slotOk, inventorySlot = pcall(inventorySlotInfo, slots[i])
    local hasItem, wornLink = false, nil
    if slotOk and inventorySlot then
      hasItem, wornLink = pcall(inventoryLink, "player", inventorySlot)
    end
    if hasItem and wornLink then
      table.insert(worn, { slot = inventorySlot, link = wornLink })
    end
  end
  return worn
end

-- ---------------------------------------------------------------------------
-- Comparison stat scraping
--
-- Both items' stat lines are read straight off their tooltip texts, so
-- no item database and no table of localized stat names is involved. Only the
-- equipped item's tooltip is written to: the hovered item's own lines are left
-- exactly as the client drew them, so nothing on the new item is recoloured.
--
-- A line is reduced to a locale-independent key by replacing every number in it
-- with a marker and dropping whitespace and case: "+10 Stamina" becomes
-- "+#stamina" carrying the value 10, and the worn item's "+7 Stamina" produces
-- the same key carrying 7. Keys present on both items are compared by value; a
-- key only one side carries counts as that side's full amount.
--
-- Numbered rows that are not stats (durability, level requirements, weapon
-- speed, charges) are skipped. Their templates come from the client's own
-- global strings, so the exclusion follows the game locale instead of a list of
-- English words. No compact evidence names these globals on this client, so
-- every candidate spelling is listed and a missing one is simply skipped; the
-- structural "# / #" rule below is the durability backstop that does not depend
-- on a global existing at all.
-- ---------------------------------------------------------------------------

local COMPARE_IGNORE_GLOBALS = {
  "DURABILITY_TEMPLATE",
  "ITEM_MIN_LEVEL",
  "ITEM_REQ_LEVEL",
  "ITEM_MIN_SKILL",
  "ITEM_REQ_SKILL",
  "ITEM_LEVEL",
  "ITEM_SPELL_CHARGES",
  "SPEED",
}

local compareIgnore

local function StripEscapes(text)
  text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
  text = string.gsub(text, "|r", "")
  return text
end

-- "+10 Stamina" -> "+#stamina", 10. Returns nil for a line carrying no number,
-- which is every flavour, binding, class and slot row.
local function StatLineKey(text)
  if type(text) ~= "string" or text == "" then return nil end
  text = StripEscapes(text)

  local key, total, pos = "", nil, 1
  while true do
    local first, last = string.find(text, "%-?%d+%.?%d*", pos)
    if not first then break end
    key = key .. string.sub(text, pos, first - 1) .. "#"
    total = (total or 0) + (tonumber(string.sub(text, first, last)) or 0)
    pos = last + 1
  end
  if not total then return nil end

  key = string.gsub(key .. string.sub(text, pos), "%s", "")
  if key == "" then return nil end
  return string.lower(key), total
end

-- The ignore templates go through the same normalisation, with their format
-- specifiers standing in for the numbers: "Durability %d / %d" becomes
-- "durability#/#", which is exactly the key "Durability 55 / 55" produces.
local function CompareIgnoreKeys()
  if compareIgnore then return compareIgnore end

  compareIgnore = {}
  local i
  for i = 1, table.getn(COMPARE_IGNORE_GLOBALS) do
    local template = U.G(COMPARE_IGNORE_GLOBALS[i])
    if type(template) == "string" and template ~= "" then
      local key = string.gsub(template, "%%%d?%$?[%-%d%.]*[dsfg]", "#")
      key = string.lower(string.gsub(key, "%s", ""))
      if key ~= "" then table.insert(compareIgnore, key) end
    end
  end
  return compareIgnore
end

local function IsIgnoredStatKey(key)
  -- A pair of numbers around a slash is a durability-style readout, never a
  -- stat. This holds in every locale and without any global string, so it stays
  -- correct even where the template lookup above finds nothing.
  if string.find(key, "#/#", 1, true) then return true end

  local keys = CompareIgnoreKeys()
  local i
  for i = 1, table.getn(keys) do
    if string.find(key, keys[i], 1, true) == 1 then return true end
  end
  return false
end

-- Capitalises each word without touching the rest of it, so a line written in
-- sentence case reads as a stat name ("damage per second" -> "Damage Per
-- Second") while one the client already capitalised keeps its own spelling
-- ("PvE Power"). Only ASCII letters are matched, which is what string.upper
-- can raise here; any other script is left exactly as the client wrote it.
local function TitleCaseWords(text)
  -- Left alone beyond ASCII: a byte-wise upper would split an accented word.
  if string.find(text, "[\128-\255]") then return text end
  local result = string.gsub(text, "(%a)([%w']*)", function(first, rest)
    return string.upper(first) .. rest
  end)
  return result
end

-- Full-width punctuation as a Chinese client writes it, in its ASCII form, so
-- the shapes below read it.
local WIDE_PUNCTUATION = {
  { "\239\188\154", ":" }, { "\239\188\136", "(" }, { "\239\188\137", ")" },
  { "\227\128\130", "." }, { "\239\188\140", "," },
}
-- The Chinese counter word between a value and its stat name ("50" .. it .. "armor").
local CJK_POINTS = "\231\130\185"

local function Narrow(text)
  local i
  for i = 1, table.getn(WIDE_PUNCTUATION) do
    text = string.gsub(text, WIDE_PUNCTUATION[i][1], WIDE_PUNCTUATION[i][2])
  end
  return text
end

local function WithoutPoints(text)
  if string.sub(text, 1, string.len(CJK_POINTS)) == CJK_POINTS then
    return string.sub(text, string.len(CJK_POINTS) + 1)
  end
  return text
end

-- Turns one populated tooltip line into the stat name a change row can be
-- labelled with, or nil for a line whose shape does not name a stat. This
-- client's item tooltips carry a stat in three shapes:
--
--   "+27 Stamina", "1767 Armor"            -- value first, name after
--   "(38.1 damage per second)"             -- the same, inside parentheses
--   "Equip: Increases spell power by 61."  -- a sentence, value last
--
-- The third is trimmed structurally rather than against a word list, because
-- the text is in the *client's* locale, which is not the addon's selected
-- language and may not be a language this file could list words for: the
-- leading token goes because a trigger line always opens with a verb, and a
-- trailing token of one or two characters goes because that is the connector
-- in front of the number ("by", "de", "um") and no stat name is that short.
--
-- Anything that does not fit is left unlabelled and simply never becomes a
-- change row -- a proc line ("Chance on hit: Blasts your target for 40 Fire
-- damage.") carries its number mid-sentence and drops out here, as do the
-- numbered rows that are not stats at all ("Item Level 69", "ID 247109"),
-- whose number does not lead and whose line has no trigger prefix.
local function CompareStatLabel(text)
  if type(text) ~= "string" or text == "" then return nil end

  local body = string.gsub(Narrow(StripEscapes(text)), "^%s+", "")
  body = string.gsub(body, "%s+$", "")

  -- "Armor: 50": the name stands before the colon.
  local _, _, headed = string.find(body, "^([^:%d]-)%s*:%s*[+-]?%d+%.?%d*$")

  local trigger
  local _, _, prefixed = string.find(body, "^[^:%d]-:%s*(.+)$")
  if prefixed and not headed then
    body = prefixed
    trigger = true
  end

  local _, _, inner = string.find(body, "^%((.+)%)$")
  if inner then body = inner end

  local label = headed
  if label then
    -- Done.
  elseif trigger then
    local _, _, sentence = string.find(body, "^(.-)%s+[+-]?%d+%.?%d*[%s%p]*$")
    if sentence then
      label = string.gsub(sentence, "^%S+%s+", "")
      label = string.gsub(label, "%s+%S%S?$", "")
    else
      -- Chinese: no spaces, and the counter word may follow the value.
      local _, _, whole, rest = string.find(body, "^(.-)%s*[+-]?%d+%.?%d*(.*)$")
      if whole and string.find(whole, "[\128-\255]") then
        rest = string.gsub(WithoutPoints(rest), "^[%s%.%%]+", "")
        if rest == "" then label = whole end
      end
    end
  else
    local _, _, named = string.find(body, "^[+-]?%d+%.?%d*%s+(.+)$")
    if not named then
      -- Chinese: the name touches the value.
      local _, _, joined = string.find(body, "^[+-]?%d+%.?%d*([\128-\255].*)$")
      named = joined
    end
    -- "(damage per second 7.5)" with the value last, as Chinese writes it.
    if not named and inner then
      local _, _, before = string.find(body, "^(.-)%s*%d+%.?%d*$")
      if before and string.find(before, "[\128-\255]") then named = before end
    end
    label = named and WithoutPoints(named)
  end

  if type(label) ~= "string" then return nil end
  label = string.gsub(label, "^[%s%p]+", "")
  label = string.gsub(label, "[%s%p]+$", "")

  -- A leftover digit means the line was a range or a second value rather than
  -- one stat ("94 - 134 Damage"), and a label with no letter names nothing.
  if label == "" or string.find(label, "%d") then return nil end
  -- A letter in any script: "%a" alone dropped every Chinese and Russian name,
  -- and with them the whole summary (player report 2026-12-11).
  local wide = string.find(label, "[\128-\255]")
  if not wide and not string.find(label, "%a") then return nil end
  -- Bytes: a Chinese or Russian character takes two or three.
  if string.len(label) > (wide and 150 or 48) then return nil end
  return TitleCaseWords(label)
end

-- One item's tooltip texts, left then right per line, as a stat map and the
-- keys' order and readable names.
function compare.StatMap(texts)
  local map, info = {}, { order = {}, labels = {} }
  local index
  for index = 1, table.getn(texts) do
    local text = texts[index]
    -- The set block (core/itemsets.lua) ends the item's own stats.
    local sets = UnrealUI and UnrealUI.itemSets
    if sets and sets.headers[text] then break end
    local key, value = StatLineKey(text)
    if key and not IsIgnoredStatKey(key) then
      if map[key] == nil then
        table.insert(info.order, key)
        info.labels[key] = CompareStatLabel(text)
      end
      map[key] = (map[key] or 0) + value
    end
  end
  return map, info
end

-- Long enough for a full set of secondary stats, short enough that a novelty
-- item cannot push the block past the frame's own line pool.
local COMPARE_SUMMARY_MAX_ROWS = 12

-- "-38.1", "+1767". A fractional delta keeps one decimal, which is what a
-- damage-per-second row carries; everything else reads as a whole number.
local function FormatCompareDelta(value)
  local size = math.abs(value)
  size = math.floor(size * 10 + 0.5) / 10

  local text
  if size == math.floor(size) then
    text = string.format("%d", size)
  else
    text = string.format("%.1f", size)
  end
  return ((value > 0) and "+" or "-") .. text
end

-- The change rows { text, gain } of swapping the worn item for the hovered one:
-- the hovered item's own stat order first, then whatever the worn item carries
-- that the hovered one does not. Both arguments are tooltip texts.
function compare.Changes(hoveredTexts, wornTexts)
  local hovered, hoveredInfo = compare.StatMap(hoveredTexts)
  local worn, wornInfo = compare.StatMap(wornTexts)

  local sources = { hoveredInfo, wornInfo }
  local rows, seen = {}, {}
  local sourceIndex, index
  for sourceIndex = 1, table.getn(sources) do
    local order = sources[sourceIndex].order
    for index = 1, table.getn(order) do
      local key = order[index]
      if not seen[key] then
        seen[key] = true

        -- Both sides produce the same label for a shared key; either may be
        -- the one that resolved it, since only one side may carry the line.
        local label = hoveredInfo.labels[key] or wornInfo.labels[key]
        local delta = (hovered[key] or 0) - (worn[key] or 0)
        if label and delta ~= 0 and
           table.getn(rows) < COMPARE_SUMMARY_MAX_ROWS then
          table.insert(rows, {
            text = FormatCompareDelta(delta) .. " " .. label,
            gain = delta > 0,
          })
        end
      end
    end
  end
  return rows
end
