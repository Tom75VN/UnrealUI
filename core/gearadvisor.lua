-- unrealUI :: core/gearadvisor.lua
--
-- Whether a bag or bank item would improve the player's gear: "upgrade" (a
-- green arrow on the slot), "worse" (a red downward arrow) or nil (not gear
-- the player can wear, or not known yet). Desktop draws it in
-- core/itemslot.lua, the mobile client in mobile/bags.lua; this file draws
-- nothing and loads on both, hosted on UnrealUIMobile there, as
-- core/itemcompare.lua.
--
-- Ported from unrealQuest's Quest/GearAdvisor.lua (user request, 2026-12-11):
-- the same stat weights per spec, the same tooltip-text stat parser and the
-- same rule for the worn item to beat (the weaker ring or trinket, both hands
-- for a two-hander). Stats come from tooltip TEXT because this client has no
-- item-stat API; "Equip:" effects are English patterns, so other locales
-- score base stats, armor and weapon damage only. The talent tree with the
-- most points picks the weights, by its background file name.
--
-- unrealQuest asks the client whether a quest reward is usable; a bag item has
-- no such flag here, so wearability is the required level (GetItemInfo's
-- fourth result, items.getiteminfo_fourth_return_is_required_level), the
-- class's armor and weapon types (GetItemInfo's subtype against the auction
-- subclass names) and any red tooltip line. Red lines are read through
-- FontString:GetTextColor, documented but not runtime verified on a scanner.
--
-- Each item link is scanned once, one per tick, and its parsed stats cached
-- (capped); worn slots are re-read only when their link changes. A change of
-- gear, talents or level calls the listeners so open bag windows redraw.

if not (UnrealUI or UnrealUIMobile) then return end
local U = UnrealUIMobile or UnrealUI

local ga = {}
U.gearAdvisor = ga

local GA = {
  name = "UnrealUIGearAdvisorScanner",
  update = "itemslot.gear-advisor-scan",
  maxLines = 30,
  retryLimit = 3,
  cache = {},
  cacheCount = 0,
  cacheLimit = 4000,
  queued = {},
  queue = {},
  head = 1,
  tail = 0,
  running = false,
  worn = {},
  wornLinks = {},
  listeners = {},
  lineNames = {},
}

-- Stat weights per spec, in points of the spec's main stat (unrealQuest's).
local WEIGHTS = {
  WARRIOR_DPS = { STR = 1, AGI = 0.6, STA = 0.5, AP = 0.5, CRIT = 14, HIT = 12,
    MDPS = 4, RDPS = 0.3, ARMOR = 0.02, DEF = 0.2, DODGE = 2, PARRY = 2 },
  WARRIOR_TANK = { STA = 1, AGI = 0.6, STR = 0.5, ARMOR = 0.06, DEF = 1.5,
    DODGE = 14, PARRY = 12, BLOCK = 6, BLOCKVALUE = 0.3, HIT = 4, CRIT = 3,
    AP = 0.15, MDPS = 1.5, RDPS = 0.2, HP5 = 1 },
  PALADIN_DPS = { STR = 1, AGI = 0.5, INT = 0.35, STA = 0.5, SPI = 0.1, AP = 0.5,
    SP = 0.3, SCHOOL_HOLY = 0.3, CRIT = 12, HIT = 10, MDPS = 4, ARMOR = 0.02,
    MP5 = 0.5 },
  PALADIN_TANK = { STA = 1, STR = 0.5, AGI = 0.5, INT = 0.2, ARMOR = 0.06,
    DEF = 1.5, DODGE = 14, PARRY = 12, BLOCK = 6, BLOCKVALUE = 0.4, SP = 0.6,
    SCHOOL_HOLY = 0.6, HIT = 4, MDPS = 1, MP5 = 0.5 },
  PALADIN_HEAL = { HEAL = 1, SP = 1, INT = 0.9, SPI = 0.1, STA = 0.3, MP5 = 1.6,
    SPELLCRIT = 10, ARMOR = 0.01 },
  HUNTER = { AGI = 1, INT = 0.35, STA = 0.5, SPI = 0.1, STR = 0.05, AP = 0.45,
    RAP = 0.45, CRIT = 14, HIT = 14, RDPS = 4, MDPS = 0.4, ARMOR = 0.02,
    MP5 = 0.8 },
  ROGUE = { AGI = 1, STR = 0.5, STA = 0.5, AP = 0.5, CRIT = 14, HIT = 15,
    MDPS = 4, RDPS = 0.3, ARMOR = 0.02, DODGE = 4 },
  PRIEST_HEAL = { HEAL = 1, SP = 1, INT = 0.6, SPI = 0.5, STA = 0.3, MP5 = 1.6,
    SPELLCRIT = 8, RDPS = 0.8, ARMOR = 0.01 },
  PRIEST_DPS = { SP = 1, SCHOOL_SHADOW = 1, INT = 0.4, SPI = 0.3, STA = 0.4,
    SPELLHIT = 10, SPELLCRIT = 6, MP5 = 0.8, RDPS = 1.2, ARMOR = 0.01 },
  SHAMAN_MELEE = { STR = 1, AGI = 0.6, INT = 0.3, STA = 0.5, AP = 0.5, CRIT = 12,
    HIT = 10, MDPS = 4, SP = 0.1, ARMOR = 0.02, MP5 = 0.4 },
  SHAMAN_CASTER = { SP = 1, SCHOOL_NATURE = 0.9, SCHOOL_FIRE = 0.4,
    SCHOOL_FROST = 0.3, INT = 0.45, SPI = 0.1, STA = 0.35, SPELLHIT = 10,
    SPELLCRIT = 10, MP5 = 1, ARMOR = 0.01 },
  SHAMAN_HEAL = { HEAL = 1, SP = 1, INT = 0.7, SPI = 0.2, STA = 0.3, MP5 = 1.8,
    SPELLCRIT = 8, ARMOR = 0.01 },
  MAGE = { SP = 1, SCHOOL_FIRE = 0.8, SCHOOL_FROST = 0.8, SCHOOL_ARCANE = 0.5,
    INT = 0.45, SPI = 0.2, STA = 0.35, SPELLHIT = 12, SPELLCRIT = 10, MP5 = 0.8,
    RDPS = 1.5, ARMOR = 0.01 },
  WARLOCK = { SP = 1, SCHOOL_SHADOW = 0.9, SCHOOL_FIRE = 0.5, INT = 0.35,
    SPI = 0.25, STA = 0.5, SPELLHIT = 12, SPELLCRIT = 6, MP5 = 0.6, RDPS = 1.5,
    ARMOR = 0.01 },
  DRUID_FERAL = { AGI = 1, STR = 1, STA = 0.8, AP = 0.5, CRIT = 12, HIT = 10,
    ARMOR = 0.04, DEF = 0.5, DODGE = 8, INT = 0.15, SPI = 0.05 },
  DRUID_CASTER = { SP = 1, SCHOOL_NATURE = 0.8, SCHOOL_ARCANE = 0.6, INT = 0.45,
    SPI = 0.25, STA = 0.35, SPELLHIT = 10, SPELLCRIT = 10, MP5 = 0.8,
    ARMOR = 0.01 },
  DRUID_HEAL = { HEAL = 1, SP = 1, INT = 0.6, SPI = 0.5, STA = 0.3, MP5 = 1.6,
    SPELLCRIT = 8, ARMOR = 0.01 },
}

-- Class token -> spec with no talent points, and the talent background name
-- fragments that pick another (unrealQuest's).
local SPECS = {
  WARRIOR = { default = "WARRIOR_DPS", trees = { { "Protection", "WARRIOR_TANK" } } },
  PALADIN = { default = "PALADIN_DPS", trees = { { "Holy", "PALADIN_HEAL" },
    { "Protection", "PALADIN_TANK" } } },
  HUNTER = { default = "HUNTER", trees = {} },
  ROGUE = { default = "ROGUE", trees = {} },
  PRIEST = { default = "PRIEST_HEAL", trees = { { "Shadow", "PRIEST_DPS" } } },
  SHAMAN = { default = "SHAMAN_MELEE", trees = { { "Elemental", "SHAMAN_CASTER" },
    { "Restoration", "SHAMAN_HEAL" } } },
  MAGE = { default = "MAGE", trees = {} },
  WARLOCK = { default = "WARLOCK", trees = {} },
  DRUID = { default = "DRUID_CASTER", trees = { { "Feral", "DRUID_FERAL" },
    { "Restoration", "DRUID_HEAL" } } },
}

-- GetItemInfo's INVTYPE_* token -> slot group. Shirts, tabards, bags and
-- ammo are not gear here.
local GROUPS = {
  INVTYPE_HEAD = "HEAD", INVTYPE_NECK = "NECK", INVTYPE_SHOULDER = "SHOULDER",
  INVTYPE_CLOAK = "BACK", INVTYPE_CHEST = "CHEST", INVTYPE_ROBE = "CHEST",
  INVTYPE_WRIST = "WRIST", INVTYPE_HAND = "HANDS", INVTYPE_WAIST = "WAIST",
  INVTYPE_LEGS = "LEGS", INVTYPE_FEET = "FEET", INVTYPE_FINGER = "FINGER",
  INVTYPE_TRINKET = "TRINKET", INVTYPE_WEAPON = "ONEHAND",
  INVTYPE_WEAPONMAINHAND = "ONEHAND", INVTYPE_2HWEAPON = "TWOHAND",
  INVTYPE_WEAPONOFFHAND = "OFFHAND", INVTYPE_SHIELD = "OFFHAND",
  INVTYPE_HOLDABLE = "OFFHAND", INVTYPE_RANGED = "RANGED",
  INVTYPE_RANGEDRIGHT = "RANGED", INVTYPE_THROWN = "RANGED",
  INVTYPE_RELIC = "RANGED",
}

local GROUP_SLOTS = {
  HEAD = { "HeadSlot" }, NECK = { "NeckSlot" }, SHOULDER = { "ShoulderSlot" },
  BACK = { "BackSlot" }, CHEST = { "ChestSlot" }, WRIST = { "WristSlot" },
  HANDS = { "HandsSlot" }, WAIST = { "WaistSlot" }, LEGS = { "LegsSlot" },
  FEET = { "FeetSlot" }, FINGER = { "Finger0Slot", "Finger1Slot" },
  TRINKET = { "Trinket0Slot", "Trinket1Slot" }, ONEHAND = { "MainHandSlot" },
  TWOHAND = { "MainHandSlot" }, OFFHAND = { "SecondaryHandSlot" },
  RANGED = { "RangedSlot" },
}

local GEAR_SLOTS = {
  "HeadSlot", "NeckSlot", "ShoulderSlot", "BackSlot", "ChestSlot", "WristSlot",
  "HandsSlot", "WaistSlot", "LegsSlot", "FeetSlot", "Finger0Slot", "Finger1Slot",
  "Trinket0Slot", "Trinket1Slot", "MainHandSlot", "SecondaryHandSlot", "RangedSlot",
}

-- Auction subclass order (GetAuctionItemSubClasses(1) weapons, (2) armor),
-- with the English names as the fallback when the client gives none.
local WEAPON_NAMES = {
  "One-Handed Axes", "Two-Handed Axes", "Bows", "Guns", "One-Handed Maces",
  "Two-Handed Maces", "Polearms", "One-Handed Swords", "Two-Handed Swords",
  "Staves", "Fist Weapons", "Miscellaneous", "Daggers", "Thrown", "Crossbows",
  "Wands", "Fishing Pole",
}
local ARMOR_NAMES = {
  "Miscellaneous", "Cloth", "Leather", "Mail", "Plate", "Shields", "Librams",
  "Idols", "Totems",
}

-- Subclass indexes each class can wear or wield; [index] = minimum level for
-- the armor a class only learns at 40.
local PROFICIENCY = {
  WARRIOR = { weapon = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 17 },
              armor = { 1, 2, 3, 4, 5, 6 }, level = { [5] = 40 } },
  PALADIN = { weapon = { 1, 2, 5, 6, 7, 8, 9, 12, 17 },
              armor = { 1, 2, 3, 4, 5, 6, 7 }, level = { [5] = 40 } },
  HUNTER = { weapon = { 1, 2, 3, 4, 7, 8, 9, 10, 11, 12, 13, 14, 15, 17 },
             armor = { 1, 2, 3, 4 }, level = { [4] = 40 } },
  ROGUE = { weapon = { 3, 4, 5, 8, 11, 12, 13, 14, 15, 17 }, armor = { 1, 2, 3 } },
  PRIEST = { weapon = { 5, 10, 12, 13, 16, 17 }, armor = { 1, 2 } },
  SHAMAN = { weapon = { 1, 2, 5, 6, 10, 11, 12, 13, 17 },
             armor = { 1, 2, 3, 4, 6, 9 }, level = { [4] = 40 } },
  MAGE = { weapon = { 8, 10, 12, 13, 16, 17 }, armor = { 1, 2 } },
  WARLOCK = { weapon = { 8, 10, 12, 13, 16, 17 }, armor = { 1, 2 } },
  DRUID = { weapon = { 5, 6, 10, 11, 12, 13, 17 }, armor = { 1, 2, 3, 8 } },
}

-- Base-stat lines: client format global, English fallback, stat key.
local STAT_FORMATS = {
  { "ITEM_MOD_STRENGTH", "%c%d Strength", "STR" },
  { "ITEM_MOD_AGILITY", "%c%d Agility", "AGI" },
  { "ITEM_MOD_STAMINA", "%c%d Stamina", "STA" },
  { "ITEM_MOD_INTELLECT", "%c%d Intellect", "INT" },
  { "ITEM_MOD_SPIRIT", "%c%d Spirit", "SPI" },
  { "ARMOR_TEMPLATE", "%d Armor", "ARMOR" },
  { "SHIELD_BLOCK_TEMPLATE", "%d Block", "BLOCKVALUE" },
  { "DPS_TEMPLATE", "(%.1f damage per second)", "WDPS" },
}

-- "Equip:" effects, after the prefix is removed. English only.
local EQUIP_PATTERNS = {
  { "^Increases damage and healing done by magical spells and effects by up to (%d+)", "SP" },
  { "^Increases healing done by spells and effects by up to (%d+)", "HEAL" },
  { "^Improves your chance to hit with spells by (%d+)%%", "SPELLHIT" },
  { "^Improves your chance to get a critical strike with spells by (%d+)%%", "SPELLCRIT" },
  { "^Improves your chance to hit by (%d+)%%", "HIT" },
  { "^Improves your chance to get a critical strike by (%d+)%%", "CRIT" },
  { "^%+(%d+) ranged Attack Power%.?$", "RAP" },
  { "^%+(%d+) Attack Power%.?$", "AP" },
  { "^Restores (%d+) mana per 5 sec", "MP5" },
  { "^Restores (%d+) health per 5 sec", "HP5" },
  { "^Increased Defense %+(%d+)", "DEF" },
  { "^Increases your chance to dodge an attack by (%d+)%%", "DODGE" },
  { "^Increases your chance to parry an attack by (%d+)%%", "PARRY" },
  { "^Increases your chance to block attacks with a shield by (%d+)%%", "BLOCK" },
  { "^Increases the block value of your shield by (%d+)", "BLOCKVALUE" },
}
local SCHOOL_PATTERN = "^Increases damage done by (%a+) spells and effects by up to (%d+)"

local function G(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function GlobalString(name)
  local value = G(name)
  if type(value) == "string" and value ~= "" then return value end
  return nil
end

-- ---------------------------------------------------------------------------
-- Parser (unrealQuest's)
-- ---------------------------------------------------------------------------

-- A client format string ("%c%d Stamina") as an anchored Lua pattern.
local function FormatPattern(format)
  local out = "^"
  local position = 1
  local length = string.len(format)
  while position <= length do
    local char = string.sub(format, position, position)
    if char == "%" then
      local _, finish, spec = string.find(format, "^%%[%d%.%$]*([cdsf%%])", position)
      if not finish then return nil end
      if spec == "d" then
        out = out .. "(%d+)"
      elseif spec == "c" then
        out = out .. "([%+%-])"
      elseif spec == "f" then
        out = out .. "([%d%.]+)"
      elseif spec == "s" then
        out = out .. "(.-)"
      else
        out = out .. "%%"
      end
      position = finish + 1
    else
      if string.find(char, "[%(%)%.%[%]%*%+%-%?%^%$]") then out = out .. "%" end
      out = out .. char
      position = position + 1
    end
  end
  return out .. "$"
end

local parser

local function Parser()
  if parser then return parser end
  parser = { stats = {} }
  local i
  for i = 1, table.getn(STAT_FORMATS) do
    local entry = STAT_FORMATS[i]
    local format = GlobalString(entry[1]) or entry[2]
    local pattern = FormatPattern(format)
    if pattern then
      table.insert(parser.stats, { pattern = pattern, key = entry[3],
        signed = string.find(format, "%%c") ~= nil })
    end
  end
  parser.equip = GlobalString("ITEM_SPELL_TRIGGER_ONEQUIP") or "Equip:"
  return parser
end

local function Clean(text)
  if type(text) ~= "string" then return nil end
  text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
  text = string.gsub(text, "|r", "")
  text = string.gsub(text, "^%s+", "")
  text = string.gsub(text, "%s+$", "")
  if text == "" then return nil end
  return text
end

local function Add(stats, key, value)
  stats[key] = (stats[key] or 0) + value
end

local function ParseStatLine(text, stats)
  local rules = Parser()
  local i
  for i = 1, table.getn(rules.stats) do
    local rule = rules.stats[i]
    local _, _, first, second = string.find(text, rule.pattern)
    if first then
      if rule.signed then
        local value = tonumber(second) or 0
        if first == "-" then value = -value end
        Add(stats, rule.key, value)
      else
        Add(stats, rule.key, tonumber(first) or 0)
      end
      return
    end
  end

  local prefix = rules.equip
  if string.sub(text, 1, string.len(prefix)) ~= prefix then return end
  text = string.gsub(string.sub(text, string.len(prefix) + 1), "^%s+", "")
  local _, _, school, amount = string.find(text, SCHOOL_PATTERN)
  if school then
    Add(stats, "SCHOOL_" .. string.upper(school), tonumber(amount) or 0)
    return
  end
  for i = 1, table.getn(EQUIP_PATTERNS) do
    local _, _, value = string.find(text, EQUIP_PATTERNS[i][1])
    if value then
      Add(stats, EQUIP_PATTERNS[i][2], tonumber(value) or 0)
      return
    end
  end
end

local function Score(stats, weights)
  local score = 0
  local key, value
  for key, value in pairs(stats) do
    local weight = weights[key]
    if weight then score = score + weight * value end
  end
  return score
end

-- Unusable requirement lines are drawn red (1, 0.125, 0.125).
local function IsRed(region)
  if not region or type(region.GetTextColor) ~= "function" then return false end
  local ok, r, g, b = pcall(region.GetTextColor, region)
  return ok and tonumber(r) and tonumber(g) and tonumber(b) and
         r > 0.9 and g < 0.3 and b < 0.3 or false
end

local function LineName(side, row)
  local names = GA.lineNames[side]
  if not names then
    names = {}
    GA.lineNames[side] = names
  end
  if not names[row] then names[row] = GA.name .. "Text" .. side .. row end
  return names[row]
end

-- The armed scanner's rows -> { stats, red } or nil when it holds no item yet.
local function ReadScanner(tip)
  local countOk, count = pcall(tip.NumLines, tip)
  count = countOk and tonumber(count) or 0
  if count < 2 then return nil end
  if count > GA.maxLines then count = GA.maxLines end
  local item = { stats = {}, red = false }
  local row
  for row = 2, count do
    local left = U.G(LineName("Left", row))
    local text = Clean(U.TooltipRegionText(left))
    if text then
      if IsRed(left) then item.red = true end
      ParseStatLine(text, item.stats)
    end
    local right = U.G(LineName("Right", row))
    if U.TooltipRegionText(right) and IsRed(right) then item.red = true end
  end
  return item
end

local function ReadBagItem(tip, bag, slot)
  local okSet
  if bag == -1 then
    local okSlot, invSlot = pcall(G("BankButtonIDToInvSlotID"), slot)
    okSet = okSlot and invSlot and
            pcall(tip.SetInventoryItem, tip, "player", invSlot)
  else
    okSet = pcall(tip.SetBagItem, tip, bag, slot)
  end
  if not okSet then return nil end
  return ReadScanner(tip)
end

local function ReadWornItem(tip, slotId)
  if not pcall(tip.SetInventoryItem, tip, "player", slotId) then return nil end
  return ReadScanner(tip)
end

local function Scanner()
  if GA.scanner == nil then
    GA.scanner = U.CreateScannerTooltip(GA.name, UIParent) or false
  end
  return GA.scanner or nil
end

-- ---------------------------------------------------------------------------
-- Item facts
-- ---------------------------------------------------------------------------

local function ItemInfo(link)
  local fn = G("GetItemInfo")
  if type(fn) ~= "function" then return nil end
  local ok, _, _, _, minLevel, _, subType, _, equipLoc = pcall(fn, link)
  if not ok or type(equipLoc) ~= "string" then
    local _, _, id = string.find(link, "item:(%d+)")
    if id then
      ok, _, _, _, minLevel, _, subType, _, equipLoc = pcall(fn, tonumber(id))
    end
  end
  if not ok or type(equipLoc) ~= "string" then return nil end
  return tonumber(minLevel) or 0, subType, equipLoc
end

local function ClassToken()
  local fn = G("UnitClass")
  if type(fn) ~= "function" then return nil end
  local ok, _, token = pcall(fn, "player")
  return ok and token or nil
end

-- name -> { kind, index } for weapon and armor subclasses.
local function SubclassNames()
  if GA.subclasses then return GA.subclasses end
  local names = {}
  local function Fill(kind, list, class)
    local i
    for i = 1, table.getn(list) do names[list[i]] = { kind = kind, index = i } end
    local fn = G("GetAuctionItemSubClasses")
    if type(fn) ~= "function" then return end
    local result = { pcall(fn, class) }
    if not result[1] then return end
    for i = 2, table.getn(result) do
      if type(result[i]) == "string" and result[i] ~= "" and i - 1 <= table.getn(list) then
        names[result[i]] = { kind = kind, index = i - 1 }
      end
    end
  end
  Fill("weapon", WEAPON_NAMES, 1)
  Fill("armor", ARMOR_NAMES, 2)
  GA.subclasses = names
  return names
end

-- Whether the class can wear this subtype at this level. An unknown subtype
-- is allowed: only a known name rules an item out.
local function Proficient(subType, level)
  if type(subType) ~= "string" then return true end
  local entry = SubclassNames()[subType]
  local class = PROFICIENCY[ClassToken() or ""]
  if not entry or not class then return true end
  local list = class[entry.kind]
  local i
  for i = 1, table.getn(list) do
    if list[i] == entry.index then
      local needed = entry.kind == "armor" and class.level and class.level[entry.index]
      return not needed or level >= needed
    end
  end
  return false
end

local function PlayerLevel()
  local fn = G("UnitLevel")
  local ok, level = false, nil
  if type(fn) == "function" then ok, level = pcall(fn, "player") end
  return ok and tonumber(level) or 1
end

-- ---------------------------------------------------------------------------
-- Spec and worn items
-- ---------------------------------------------------------------------------

local function ResolveSpec()
  local class = SPECS[ClassToken() or ""]
  if not class then return nil end
  local best
  local count = 3
  local fn = G("GetNumTalentTabs")
  if type(fn) == "function" then
    local ok, n = pcall(fn)
    if ok and tonumber(n) then count = tonumber(n) end
  end
  local info = G("GetTalentTabInfo")
  local i
  for i = 1, math.min(count, 5) do
    if type(info) == "function" then
      local ok, _, _, points, background = pcall(info, i)
      points = ok and tonumber(points) or 0
      if ok and type(background) == "string" and points > 0 and
         (not best or points > best.points) then
        best = { points = points, background = background }
      end
    end
  end
  if best then
    for i = 1, table.getn(class.trees) do
      if string.find(best.background, class.trees[i][1], 1, true) then
        return class.trees[i][2]
      end
    end
  end
  return class.default
end

local function Weights()
  if GA.spec == nil then GA.spec = ResolveSpec() or false end
  return GA.spec and WEIGHTS[GA.spec] or nil
end

local function SlotId(slotName)
  GA.slotIds = GA.slotIds or {}
  if GA.slotIds[slotName] == nil then
    local fn = G("GetInventorySlotInfo")
    local ok, id = false, nil
    if type(fn) == "function" then ok, id = pcall(fn, slotName) end
    GA.slotIds[slotName] = ok and tonumber(id) or false
  end
  return GA.slotIds[slotName] or nil
end

local function WornLink(slotName)
  local id = SlotId(slotName)
  local fn = G("GetInventoryItemLink")
  if not id or type(fn) ~= "function" then return nil end
  local ok, link = pcall(fn, "player", id)
  if ok and type(link) == "string" and link ~= "" then return link end
  return false
end

-- Weapon damage counts as melee or ranged by the slot it goes to.
local function SplitWeaponDps(stats, group)
  if not stats.WDPS then return end
  if group == "RANGED" then
    stats.RDPS = stats.WDPS
  else
    stats.MDPS = stats.WDPS
  end
end

-- One worn slot as { group, stats, weapon }, read once per item worn there;
-- an empty slot has no stats. nil when it cannot be read.
local function Worn(slotName)
  local entry = GA.worn[slotName]
  if entry then return entry end
  local link = WornLink(slotName)
  if link == nil then return nil end
  if link == false then
    entry = { stats = {} }
  else
    local tip = Scanner()
    local item = tip and U.ScanWithTooltip(tip, ReadWornItem, SlotId(slotName))
    if not item then return nil end
    local _, _, equipLoc = ItemInfo(link)
    local group = equipLoc and GROUPS[equipLoc]
    entry = { group = group, stats = item.stats,
              weapon = (item.stats.WDPS or 0) > 0 }
    SplitWeaponDps(item.stats, group)
  end
  GA.worn[slotName] = entry
  GA.wornLinks[slotName] = link
  return entry
end

-- The score an item of `group` has to beat, or nil when it cannot be known
-- (unrealQuest's EquippedScore).
local function WornScore(group, weights)
  local slots = GROUP_SLOTS[group]
  if not slots then return nil end
  if group == "TWOHAND" or group == "OFFHAND" or group == "ONEHAND" then
    local main, off = Worn("MainHandSlot"), Worn("SecondaryHandSlot")
    if not main or not off then return nil end
    local mainScore, offScore = Score(main.stats, weights), Score(off.stats, weights)
    if group == "TWOHAND" then return mainScore + offScore end
    if group == "OFFHAND" then
      if main.group == "TWOHAND" then return mainScore end
      return offScore
    end
    if off.weapon and offScore < mainScore then return offScore end
    return mainScore
  end
  local lowest
  local i
  for i = 1, table.getn(slots) do
    local entry = Worn(slots[i])
    if not entry then return nil end
    local score = Score(entry.stats, weights)
    if not lowest or score < lowest then lowest = score end
  end
  return lowest
end

-- ---------------------------------------------------------------------------
-- Change tracking
-- ---------------------------------------------------------------------------

local function Notify()
  local i
  for i = 1, table.getn(GA.listeners) do pcall(GA.listeners[i]) end
end

-- Drops worn slots whose item changed; notifies when any did.
local function CheckWorn()
  local changed = false
  local i
  for i = 1, table.getn(GEAR_SLOTS) do
    local slotName = GEAR_SLOTS[i]
    if GA.worn[slotName] and WornLink(slotName) ~= GA.wornLinks[slotName] then
      GA.worn[slotName] = nil
      GA.wornLinks[slotName] = nil
      changed = true
    end
  end
  if changed then Notify() end
end

local function SpecChanged()
  local spec = ResolveSpec() or false
  if spec ~= GA.spec then
    GA.spec = spec
    Notify()
  end
end

local function LevelChanged()
  Notify()
end

local function InventoryChanged(_, unit)
  if unit == nil or unit == "player" then CheckWorn() end
end

local function RegisterEvents()
  if GA.events then return end
  GA.events = true
  local host = UnrealUI
  if not host or type(host.RegisterEvent) ~= "function" then return end
  host.RegisterEvent("UNIT_INVENTORY_CHANGED", InventoryChanged)
  host.RegisterEvent("CHARACTER_POINTS_CHANGED", SpecChanged)
  host.RegisterEvent("PLAYER_LEVEL_UP", LevelChanged)
end

-- fn() runs when every verdict may have changed (gear, talents, level).
function ga.OnChanged(fn)
  if type(fn) ~= "function" then return end
  RegisterEvents()
  table.insert(GA.listeners, fn)
end

-- ---------------------------------------------------------------------------
-- Verdict
-- ---------------------------------------------------------------------------

-- "upgrade", "worse" or nil for an item whose scan is cached.
local function Judge(item)
  if not item then return nil end
  local weights = Weights()
  if not weights or item.red then return nil end
  local level = PlayerLevel()
  if item.minLevel > level or not Proficient(item.subType, level) then return nil end
  local worn = WornScore(item.group, weights)
  if worn == nil then return nil end
  return Score(item.stats, weights) > worn and "upgrade" or "worse"
end

-- Whether `link` is gear worth a scan: false for anything else.
local function IsGear(link)
  local _, _, equipLoc = ItemInfo(link)
  return equipLoc and GROUPS[equipLoc] and true or false
end

local function Remember(link, item)
  if GA.cache[link] == nil then
    if GA.cacheCount >= GA.cacheLimit then GA.cache, GA.cacheCount = {}, 0 end
    GA.cacheCount = GA.cacheCount + 1
  end
  GA.cache[link] = item
end

local function Apply(button, verdict)
  local apply = button.uuiGearApply
  if apply then pcall(apply, button, verdict) end
end

local function StopScan()
  if not GA.running then return end
  GA.running = false
  U.UnregisterUpdate(GA.update)
end

local function ProcessScan()
  if GA.head > GA.tail then
    GA.head, GA.tail = 1, 0
    StopScan()
    return
  end

  local entry = GA.queue[GA.head]
  GA.queue[GA.head] = nil
  GA.head = GA.head + 1
  if not entry then return end
  GA.queued[entry.link] = nil

  local source
  local button
  for button in pairs(entry.buttons) do
    if button.uuiGearLink == entry.link and
       U.ContainerSlotLink(button.uuiGearBag, button.uuiGearSlot) == entry.link then
      source = button
      break
    end
  end

  local item
  if source then
    local tip = Scanner()
    item = tip and U.ScanWithTooltip(tip, ReadBagItem, source.uuiGearBag,
                                     source.uuiGearSlot)
  end

  if item then
    local minLevel, subType, equipLoc = ItemInfo(entry.link)
    item.group = equipLoc and GROUPS[equipLoc]
    item.minLevel = minLevel or 0
    item.subType = subType
    SplitWeaponDps(item.stats, item.group)
    Remember(entry.link, item.group and item or false)
  elseif source and (entry.attempts or 0) + 1 < GA.retryLimit then
    entry.attempts = (entry.attempts or 0) + 1
    GA.tail = GA.tail + 1
    GA.queue[GA.tail] = entry
    GA.queued[entry.link] = entry
  end

  local verdict = item and item.group and Judge(item) or nil
  for button in pairs(entry.buttons) do
    if button.uuiGearLink == entry.link then Apply(button, verdict) end
  end

  if GA.head > GA.tail then
    GA.head, GA.tail = 1, 0
    StopScan()
  end
end

-- Asks for the verdict of the item at (bag, slot) on `button`. apply(button,
-- verdict) runs now when the item is known, else once its scan is done, and
-- again whenever the caller asks after an OnChanged call.
function ga.Request(button, bag, slot, link, apply)
  if not button then return end
  button.uuiGearBag = bag
  button.uuiGearSlot = slot
  button.uuiGearLink = link
  button.uuiGearApply = apply

  if type(link) ~= "string" or link == "" then
    Apply(button, nil)
    return
  end

  local cached = GA.cache[link]
  if cached == nil and not IsGear(link) then
    Remember(link, false)
    cached = false
  end
  if cached ~= nil then
    Apply(button, cached and Judge(cached) or nil)
    return
  end

  Apply(button, nil)
  RegisterEvents()
  local entry = GA.queued[link]
  if entry then
    entry.buttons[button] = true
    return
  end

  entry = { link = link, buttons = {} }
  entry.buttons[button] = true
  GA.tail = GA.tail + 1
  GA.queue[GA.tail] = entry
  GA.queued[link] = entry

  if not GA.running then
    GA.running = true
    U.RegisterUpdate(GA.update, 0, ProcessScan)
  end
end
