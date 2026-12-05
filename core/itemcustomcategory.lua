-- unrealUI :: core/itemcustomcategory.lua
--
-- The player's own bag categories (user request, 2026-10-31): the store, the
-- compiled rules, the item tests and the value lists. Split out of
-- modules/bagcustomcategories.lua (2026-12-05) so both clients file items
-- with it: the desktop editor and category view (modules/bagcustomcategories.lua,
-- modules/bagcategoryview.lua) and, on the mobile client, the Categories tab
-- (mobile/bagscategories.lua) and the touch settings rows
-- (mobile/settingsbagcategories.lua).
--
-- It reproduces pandaUI's editor of the same name, itself after Bagshui's
-- category editor (Components/Categories.lua, Categories.Ui.lua,
-- Config/RuleFunctions.lua): a name, a priority, rules and an item list. An
-- item in the list, or one that passes the rules, is filed under the category
-- instead of its built-in one, and the highest priority number is tried first.
--
-- Bagshui types each rule as Lua and compiles it with loadstring. UnrealUI has
-- no safe text box on this client (unreal-ui-design.md, "Text/search input is
-- excluded"; core/searchbox.lua types plain key names only, so no parentheses
-- or quotes), so a rule here is picked from menus -- a test, its value and an
-- optional "not" -- and the rules combine with "all" or "any".
--
-- Stored in its own account-wide SavedVariable rather than the profile:
-- core/config.lua's module sanitizer keeps one level of nesting, and a
-- category (list -> category -> rules -> rule) is three, so it would be dropped
-- on every load. Text never keeps a backslash or a pipe, so no SavedVariables
-- or chat escape can be stored (knowledge.json /
-- config.savedvariables_backslash_corruption).
--
-- Hosted like core/itemcategory.lua: item and container calls go to
-- `UnrealUIMobile or UnrealUI` (mobile/bagscore.lua carries them on mobile);
-- text, globals and events go to UnrealUI, which both clients load.

if not UnrealUI then return end
local U = UnrealUIMobile or UnrealUI
local UI = UnrealUI

local CC = {
  DB_NAME = "UnrealUICategoryDB",
  DB_VERSION = 2,
  MAX_RULES = 8,
  MAX_CATEGORIES = 30,
  MAX_ITEMS = 64,
  MAX_TIP_LINES = 30,
  KEY = "custom",
  SCANNER = "UnrealUICustomCategoryScanner",
  version = 0,
  info = {},     -- item string -> parsed GetItemInfo
  lines = {},    -- bag -> slot -> { link, text = folded tooltip lines }
  ctx = {},
}
U.customCategories = CC

-- Desktop strings (locales/*.lua), which load on both clients.
function CC.T(key, a, b)
  if type(UI.L) ~= "function" then return key end
  return UI.L(key, a, b)
end


CC.kinds = {
  { id = "name",      label = "CUSTOMCAT_RULE_NAME",      value = "text" },
  { id = "nameexact", label = "CUSTOMCAT_RULE_NAMEEXACT", value = "text" },
  { id = "id",        label = "CUSTOMCAT_RULE_ID",        value = "number" },
  { id = "type",      label = "CUSTOMCAT_RULE_TYPE",      value = "type" },
  { id = "subtype",   label = "CUSTOMCAT_RULE_SUBTYPE",   value = "subtype" },
  { id = "quality",   label = "CUSTOMCAT_RULE_QUALITY",   value = "quality" },
  { id = "equip",     label = "CUSTOMCAT_RULE_EQUIP",     value = "equip" },
  { id = "minlevel",  label = "CUSTOMCAT_RULE_MINLEVEL",  value = "number" },
  { id = "stacks",    label = "CUSTOMCAT_RULE_STACKS" },
  { id = "soulbound", label = "CUSTOMCAT_RULE_SOULBOUND", scan = true },
  { id = "boe",       label = "CUSTOMCAT_RULE_BOE",       scan = true },
  { id = "tooltip",   label = "CUSTOMCAT_RULE_TOOLTIP",   value = "text", scan = true },
  { id = "bag",       label = "CUSTOMCAT_RULE_BAG",       value = "bag" },
  { id = "class",     label = "CUSTOMCAT_RULE_CLASS",     value = "class" },
  { id = "builtin",   label = "CUSTOMCAT_RULE_BUILTIN",   value = "builtin" },
}
CC.kindById = {}
do
  local i
  for i = 1, table.getn(CC.kinds) do CC.kindById[CC.kinds[i].id] = CC.kinds[i] end
end

-- Used only when GetAuctionItemClasses answers with nothing.
CC.FALLBACK_TYPES = {
  "Weapon", "Armor", "Container", "Consumable", "Trade Goods", "Projectile",
  "Quiver", "Recipe", "Reagent", "Miscellaneous", "Quest", "Key",
}

CC.EQUIP = {
  "INVTYPE_HEAD", "INVTYPE_NECK", "INVTYPE_SHOULDER", "INVTYPE_CLOAK",
  "INVTYPE_CHEST", "INVTYPE_BODY", "INVTYPE_TABARD", "INVTYPE_WRIST",
  "INVTYPE_HAND", "INVTYPE_WAIST", "INVTYPE_LEGS", "INVTYPE_FEET",
  "INVTYPE_FINGER", "INVTYPE_TRINKET", "INVTYPE_WEAPON", "INVTYPE_2HWEAPON",
  "INVTYPE_WEAPONMAINHAND", "INVTYPE_WEAPONOFFHAND", "INVTYPE_SHIELD",
  "INVTYPE_HOLDABLE", "INVTYPE_RANGED", "INVTYPE_THROWN", "INVTYPE_RELIC",
  "INVTYPE_AMMO", "INVTYPE_BAG",
}
-- Slots whose client label repeats another one's.
CC.EQUIP_ALIAS = { INVTYPE_ROBE = "INVTYPE_CHEST", INVTYPE_RANGEDRIGHT = "INVTYPE_RANGED" }

CC.CLASSES = {
  "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE",
  "WARLOCK", "DRUID",
}

CC.BAGS = { 0, 1, 2, 3, 4, -1, 5, 6, 7, 8, 9, 10 }

-- ---------------------------------------------------------------------------
-- Store
-- ---------------------------------------------------------------------------

function CC.CleanText(text)
  text = string.gsub(tostring(text or ""), "[\\|]", "")
  return string.sub(text, 1, 40)
end

-- The first build of this feature kept only names, with assignments in a
-- separate item -> category map. Those become each category's item list.
function CC.Migrate(db)
  if type(db.items) ~= "table" then return end
  local itemId, categoryId
  for itemId, categoryId in pairs(db.items) do
    local i
    for i = 1, table.getn(db.list) do
      local cat = db.list[i]
      if type(cat) == "table" and cat.id == categoryId and tonumber(itemId) then
        if type(cat.items) ~= "table" then cat.items = {} end
        table.insert(cat.items, tonumber(itemId))
      end
    end
  end
  db.items = nil
end

-- Read once per bag slot during a layout, so the ready table is returned.
function CC.Store()
  if CC.store then return CC.store end
  local db = UI.G(CC.DB_NAME)
  if type(db) ~= "table" then
    UI.SetG(CC.DB_NAME, {})
    db = UI.G(CC.DB_NAME)
    -- A rejected global write leaves a session-only table: categories stop
    -- surviving a reload, but they still work this session.
    if type(db) ~= "table" then db = {} end
  end
  if type(db.list) ~= "table" then db.list = {} end
  db.nextId = math.max(1, math.floor(tonumber(db.nextId) or 1))
  CC.Migrate(db)
  db.version = CC.DB_VERSION
  CC.store = db
  return db
end

function CC.Fold(text)
  if type(text) ~= "string" then return "" end
  if type(UI.SearchFold) == "function" then return UI.SearchFold(text) end
  return string.lower(text)
end

-- Repairs one stored category in place; false drops it.
function CC.Normalise(cat)
  if type(cat) ~= "table" or type(cat.id) ~= "number" then return false end
  cat.name = type(cat.name) == "string" and CC.CleanText(cat.name) or ""
  cat.priority = math.max(1, math.min(100, math.floor(tonumber(cat.priority) or 50)))
  if cat.mode ~= "any" then cat.mode = "all" end
  if type(cat.rules) ~= "table" then cat.rules = {} end
  if type(cat.items) ~= "table" then cat.items = {} end

  local rules, items, seen = {}, {}, {}
  local i
  for i = 1, table.getn(cat.rules) do
    local rule = cat.rules[i]
    if type(rule) == "table" and CC.kindById[rule.kind] and
       table.getn(rules) < CC.MAX_RULES then
      rule.text = type(rule.text) == "string" and CC.CleanText(rule.text) or ""
      if type(rule.value) == "string" then rule.value = CC.CleanText(rule.value) end
      if type(rule.value2) == "string" then rule.value2 = CC.CleanText(rule.value2) end
      rule.negate = rule.negate and true or false
      table.insert(rules, rule)
    end
  end
  for i = 1, table.getn(cat.items) do
    local id = tonumber(cat.items[i])
    if id and id > 0 and not seen[id] and table.getn(items) < CC.MAX_ITEMS then
      seen[id] = true
      table.insert(items, id)
    end
  end
  cat.rules = rules
  cat.items = items
  return true
end

function CC.Find(id)
  local list = CC.Store().list
  local i
  for i = 1, table.getn(list) do
    if type(list[i]) == "table" and list[i].id == id then return list[i], i end
  end
  return nil
end

function CC.DisplayName(cat)
  if cat.name ~= "" then return cat.name end
  return CC.T("CUSTOMCAT_DEFAULT_NAME", cat.id)
end

-- Every edit ends here: the compiled list is rebuilt on its next read and the
-- category views redraw.
function CC.Changed()
  CC.version = CC.version + 1
  if type(UI.RefreshBagCategoryViews) == "function" then UI.RefreshBagCategoryViews() end
  -- The mobile bag and bank windows (mobile/bagscategories.lua).
  if type(CC.OnChanged) == "function" then pcall(CC.OnChanged) end
end

-- ---------------------------------------------------------------------------
-- Compiled rules
-- ---------------------------------------------------------------------------

-- A text or number rule with nothing in it is left out, so a fresh rule never
-- catches every item.
function CC.Prepare(rule)
  local kind = CC.kindById[rule.kind]
  local p = { kind = rule.kind, negate = rule.negate, test = CC.test[rule.kind],
              scan = kind.scan }
  if kind.value == "text" then
    p.needle = CC.Fold(rule.text)
    if p.needle == "" then return nil end
  elseif kind.value == "number" then
    p.number = tonumber(rule.text)
    if not p.number then return nil end
  elseif kind.value then
    if rule.value == nil or rule.value == "" then return nil end
    p.value = rule.value
    -- Item type names and class tokens compare case-blind; equip tokens and
    -- built-in keys are compared as stored.
    if type(rule.value) == "string" and (kind.value == "type" or
       kind.value == "subtype" or kind.value == "class") then
      p.value = string.lower(rule.value)
    end
    p.number = tonumber(rule.value)
    if kind.value == "subtype" then
      if type(rule.value2) ~= "string" or rule.value2 == "" then return nil end
      p.value2 = string.lower(rule.value2)
    end
  end
  return p
end

function CC.Compiled()
  local store = CC.Store()
  if CC.compiled and CC.compiledVersion == CC.version then
    return CC.compiled
  end

  local list, byKey, seen = {}, {}, {}
  local i, k
  for i = 1, table.getn(store.list) do
    local cat = store.list[i]
    if CC.Normalise(cat) and not seen[cat.id] then
      seen[cat.id] = true
      local entry = { key = CC.KEY .. cat.id, cat = cat, items = {}, rules = {},
                      any = cat.mode == "any" }
      for k = 1, table.getn(cat.items) do entry.items[cat.items[k]] = true end
      for k = 1, table.getn(cat.rules) do
        local p = CC.Prepare(cat.rules[k])
        if p then table.insert(entry.rules, p) end
      end
      table.insert(list, entry)
      byKey[entry.key] = entry
    end
  end
  table.sort(list, function(a, b)
    if a.cat.priority ~= b.cat.priority then return a.cat.priority > b.cat.priority end
    return a.cat.id < b.cat.id
  end)

  CC.compiled = list
  CC.byKey = byKey
  CC.compiledVersion = CC.version
  return list
end

-- ---------------------------------------------------------------------------
-- Item facts
-- ---------------------------------------------------------------------------

-- GetItemInfo's tuple on this client: name, link, quality, minLevel, type,
-- subType, stackCount, equipLoc, texture (documentation.json /
-- global:Item:GetItemInfo, DOCUMENTED_NOT_RUNTIME_VERIFIED). It is handed the
-- link as core/itemcategory.lua hands it, and cached by the item string inside
-- it. A cache miss is not stored, so the next layout tries again.
function CC.Info(link)
  if type(link) ~= "string" then return nil end
  local _, _, key = string.find(link, "(item:[%-%d:]+)")
  key = key or link
  local info = CC.info[key]
  if info then return info end
  local ok, name, _, quality, minLevel, itemType, subType, stack, equipLoc,
        texture = pcall(GetItemInfo, link)
  if not ok or type(name) ~= "string" then return nil end
  equipLoc = type(equipLoc) == "string" and equipLoc or ""
  info = {
    fold = CC.Fold(name),
    quality = tonumber(quality),
    minLevel = tonumber(minLevel) or 0,
    typeName = type(itemType) == "string" and itemType or "",
    subTypeName = type(subType) == "string" and subType or "",
    stack = tonumber(stack) or 1,
    equip = CC.EQUIP_ALIAS[equipLoc] or equipLoc,
    texture = texture,
    name = name,
  }
  info.type = string.lower(info.typeName)
  info.subType = string.lower(info.subTypeName)
  CC.info[key] = info
  return info
end

-- The shared scanner helpers (core/compat.lua) arm and hide the tooltip; the
-- same SetBagItem read modules/characterflyout.lua already does. The bank's
-- main slots are inventory slots (BankButtonIDToInvSlotID, as core/compat.lua
-- maps them for pickups).
function CC.ReadLines(tip, bag, slot)
  local okSet
  if bag == -1 then
    local okSlot, invSlot = pcall(BankButtonIDToInvSlotID, slot)
    okSet = okSlot and invSlot and pcall(tip.SetInventoryItem, tip, "player", invSlot)
  else
    okSet = pcall(tip.SetBagItem, tip, bag, slot)
  end
  if not okSet then return {} end
  local countOk, count = pcall(tip.NumLines, tip)
  count = math.min(countOk and tonumber(count) or 0, CC.MAX_TIP_LINES)
  local out = {}
  local i
  for i = 1, count do
    local text = U.TooltipRegionText(UI.G(CC.SCANNER .. "TextLeft" .. i))
    if text then table.insert(out, CC.Fold(text)) end
  end
  return out
end

-- Folded tooltip lines of the slot being tested. Cached per slot until that
-- bag changes.
function CC.Lines(ctx)
  if ctx.lines then return ctx.lines end
  ctx.lines = {}
  if not ctx.scan then return ctx.lines end
  local bagCache = CC.lines[ctx.bag]
  if not bagCache then
    bagCache = {}
    CC.lines[ctx.bag] = bagCache
  end
  local cached = bagCache[ctx.slot]
  if cached and cached.link == ctx.link then
    ctx.lines = cached.text
    return ctx.lines
  end
  -- Mobile: no parent, so mobile/bagscore.lua hangs it under its hidden holder.
  if not CC.scanner then
    CC.scanner = U.CreateScannerTooltip(CC.SCANNER, (not UI.mobile) and UIParent or nil)
  end
  local text = U.ScanWithTooltip(CC.scanner, CC.ReadLines, ctx.bag, ctx.slot)
  if type(text) ~= "table" then text = {} end
  bagCache[ctx.slot] = { link = ctx.link, text = text }
  ctx.lines = text
  return text
end

function CC.TooltipHas(ctx, needle)
  if not needle or needle == "" then return false end
  local lines = CC.Lines(ctx)
  local i
  for i = 1, table.getn(lines) do
    if string.find(lines[i], needle, 1, true) then return true end
  end
  return false
end

function CC.PlayerClass()
  if not CC.playerClass then
    local ok, _, token = pcall(UnitClass, "player")
    if ok and type(token) == "string" then CC.playerClass = token end
  end
  return CC.playerClass
end

CC.test = {}
function CC.test.name(p, ctx) return string.find(ctx.info.fold, p.needle, 1, true) ~= nil end
function CC.test.nameexact(p, ctx) return ctx.info.fold == p.needle end
function CC.test.id(p, ctx) return ctx.id == p.number end
function CC.test.type(p, ctx) return ctx.info.type == p.value end
function CC.test.subtype(p, ctx)
  return ctx.info.type == p.value and ctx.info.subType == p.value2
end
function CC.test.quality(p, ctx) return ctx.info.quality == p.number end
function CC.test.equip(p, ctx) return ctx.info.equip == p.value end
function CC.test.minlevel(p, ctx) return ctx.info.minLevel >= p.number end
function CC.test.stacks(p, ctx) return ctx.info.stack > 1 end
function CC.test.soulbound(p, ctx)
  return CC.TooltipHas(ctx, CC.Fold(UI.G("ITEM_SOULBOUND") or "Soulbound"))
end
function CC.test.boe(p, ctx)
  return CC.TooltipHas(ctx, CC.Fold(UI.G("ITEM_BIND_ON_EQUIP") or "Binds when equipped"))
end
function CC.test.tooltip(p, ctx) return CC.TooltipHas(ctx, p.needle) end
function CC.test.bag(p, ctx) return ctx.bag == p.number end
function CC.test.class(p, ctx)
  local token = CC.PlayerClass()
  return token ~= nil and string.lower(token) == p.value
end
function CC.test.builtin(p, ctx)
  if not ctx.builtin then
    if ctx.scan then
      ctx.builtin = U.ItemCategoryForSlot(ctx.bag, ctx.slot)
    else
      ctx.builtin = U.ItemCategoryFromLink(ctx.link)
    end
  end
  return ctx.builtin == p.value
end

function CC.Matches(entry, ctx)
  if ctx.id and entry.items[ctx.id] then return true end
  local n = table.getn(entry.rules)
  if n == 0 or not ctx.info then return false end
  local i
  for i = 1, n do
    local p = entry.rules[i]
    local ok, hit = pcall(p.test, p, ctx)
    hit = (ok and hit) and true or false
    if p.negate then hit = not hit end
    if entry.any then
      if hit then return true end
    elseif not hit then
      return false
    end
  end
  return not entry.any
end

-- ---------------------------------------------------------------------------
-- Public surface (modules/bagcategoryview.lua, core/itemcategory.lua)
-- ---------------------------------------------------------------------------

function U.HasCustomCategories()
  return table.getn(CC.Compiled()) > 0
end

-- The category key for one item, or nil. `scan` says the slot is live, so its
-- tooltip can be read.
function U.CustomItemCategory(link, bag, slot, scan)
  if type(link) ~= "string" then return nil end
  local list = CC.Compiled()
  if table.getn(list) == 0 then return nil end
  local ctx = CC.ctx
  ctx.link = link
  ctx.bag = bag
  ctx.slot = slot
  ctx.scan = (scan and bag and slot) and true or false
  ctx.info = CC.Info(link)
  ctx.id = U.ItemLinkId(link)
  ctx.builtin = nil
  ctx.lines = nil
  local i
  for i = 1, table.getn(list) do
    if CC.Matches(list[i], ctx) then return list[i].key end
  end
  return nil
end

function U.CustomCategoryOrder()
  local list = CC.Compiled()
  local keys = {}
  local i
  for i = 1, table.getn(list) do keys[i] = list[i].key end
  return keys
end

function U.CustomCategoryLabel(key)
  if type(key) ~= "string" or string.sub(key, 1, 6) ~= CC.KEY then return nil end
  CC.Compiled()
  local entry = CC.byKey and CC.byKey[key]
  if not entry then return nil end
  return CC.DisplayName(entry.cat)
end

-- ---------------------------------------------------------------------------
-- Value lists for the editor's menus
-- ---------------------------------------------------------------------------

function CC.Packed(fn, a1)
  if type(fn) ~= "function" then return {} end
  local packed = { pcall(fn, a1) }
  local out = {}
  if not packed[1] then return out end
  local i
  for i = 2, table.getn(packed) do
    if type(packed[i]) == "string" and packed[i] ~= "" then table.insert(out, packed[i]) end
  end
  return out
end

-- Calls add(typeName, subTypeName) for every item in the carried bags, so a
-- type the auction list lacks (Quest, Key) can still be picked.
function CC.EachCarriedType(add)
  local bag, slot
  for bag = 0, 4 do
    for slot = 1, U.ContainerSlotCount(bag) do
      local link = U.ContainerSlotLink(bag, slot)
      local info = link and CC.Info(link)
      if info and info.typeName ~= "" then add(info.typeName, info.subTypeName) end
    end
  end
end

function CC.AddUnique(list, seen, text)
  if type(text) ~= "string" or text == "" then return end
  local key = string.lower(text)
  if seen[key] then return end
  seen[key] = true
  table.insert(list, { text = text, value = text })
end

function CC.TypeItems(current)
  local list, seen = {}, {}
  local classes = CC.Packed(UI.G("GetAuctionItemClasses"))
  if table.getn(classes) == 0 then classes = CC.FALLBACK_TYPES end
  local i
  for i = 1, table.getn(classes) do CC.AddUnique(list, seen, classes[i]) end
  CC.EachCarriedType(function(typeName) CC.AddUnique(list, seen, typeName) end)
  CC.AddUnique(list, seen, current)
  return list
end

function CC.SubtypeItems(typeName, current)
  local list, seen = {}, {}
  if type(typeName) == "string" and typeName ~= "" then
    local lowered = string.lower(typeName)
    local classes = CC.Packed(UI.G("GetAuctionItemClasses"))
    local i
    for i = 1, table.getn(classes) do
      if string.lower(classes[i]) == lowered then
        local subs = CC.Packed(UI.G("GetAuctionItemSubClasses"), i)
        local k
        for k = 1, table.getn(subs) do CC.AddUnique(list, seen, subs[k]) end
      end
    end
    CC.EachCarriedType(function(t, sub)
      if string.lower(t) == lowered then CC.AddUnique(list, seen, sub) end
    end)
  end
  CC.AddUnique(list, seen, current)
  return list
end

function CC.ValueItems(kind)
  local list = {}
  local i
  if kind == "quality" then
    for i = 0, 6 do table.insert(list, { text = CC.T("LOOT_QUALITY_" .. i), value = i }) end
  elseif kind == "equip" then
    for i = 1, table.getn(CC.EQUIP) do
      local token = CC.EQUIP[i]
      local label = UI.G(token)
      if type(label) ~= "string" or label == "" then label = token end
      table.insert(list, { text = label, value = token })
    end
  elseif kind == "bag" then
    for i = 1, table.getn(CC.BAGS) do
      local bag = CC.BAGS[i]
      local text
      if bag == 0 then
        text = CC.T("CUSTOMCAT_BAG_BACKPACK")
      elseif bag == -1 then
        text = CC.T("CUSTOMCAT_BAG_BANK")
      elseif bag <= 4 then
        text = CC.T("CUSTOMCAT_BAG_N", bag)
      else
        text = CC.T("CUSTOMCAT_BAG_BANKBAG", bag - 4)
      end
      table.insert(list, { text = text, value = bag })
    end
  elseif kind == "class" then
    for i = 1, table.getn(CC.CLASSES) do
      table.insert(list, { text = CC.T("CUSTOMCAT_CLASS_" .. CC.CLASSES[i]),
                           value = CC.CLASSES[i] })
    end
  elseif kind == "builtin" then
    local order = U.ItemCategoryOrder()
    for i = 1, table.getn(order) do
      if order[i] ~= U.ItemCategoryFavorite() then
        table.insert(list, { text = U.ItemCategoryLabel(order[i]), value = order[i] })
      end
    end
  end
  return list
end

function CC.DefaultRule(kindId)
  local rule = { kind = kindId, text = "", negate = false }
  local kind = CC.kindById[kindId]
  if kind.value == "type" or kind.value == "subtype" then
    local types = CC.TypeItems()
    rule.value = types[1] and types[1].value or nil
    if kind.value == "subtype" then
      local subs = CC.SubtypeItems(rule.value)
      rule.value2 = subs[1] and subs[1].value or nil
    end
  elseif kind.value and kind.value ~= "text" and kind.value ~= "number" then
    local items = CC.ValueItems(kind.value)
    rule.value = items[1] and items[1].value or nil
    if kind.value == "class" then rule.value = CC.PlayerClass() or rule.value end
  end
  return rule
end
function CC.NextId(store)
  local id = math.max(1, math.floor(tonumber(store.nextId) or 1))
  while CC.Find(id) do id = id + 1 end
  store.nextId = id + 1
  return id
end

-- ---------------------------------------------------------------------------
-- Store edits shared by both editors
-- ---------------------------------------------------------------------------

function CC.CanCreate()
  return table.getn(CC.Store().list) < CC.MAX_CATEGORIES
end

-- A new category, or a copy of `source`; its id, or nil when the list is full.
function CC.Create(source)
  local store = CC.Store()
  if table.getn(store.list) >= CC.MAX_CATEGORIES then return nil end
  local id = CC.NextId(store)
  local cat = { id = id, name = "", priority = 50, mode = "all", rules = {}, items = {} }
  if source then
    cat.priority, cat.mode = source.priority, source.mode
    cat.name = CC.CleanText(CC.T("CUSTOMCAT_COPY_NAME", CC.DisplayName(source)))
    local i
    for i = 1, table.getn(source.rules) do
      local r = source.rules[i]
      table.insert(cat.rules, { kind = r.kind, value = r.value, value2 = r.value2,
                                text = r.text, negate = r.negate })
    end
    for i = 1, table.getn(source.items) do cat.items[i] = source.items[i] end
  else
    cat.name = CC.CleanText(CC.T("CUSTOMCAT_DEFAULT_NAME", id))
  end
  table.insert(store.list, cat)
  CC.Changed()
  return id
end

function CC.Remove(id)
  local _, index = CC.Find(id)
  if not index then return end
  table.remove(CC.Store().list, index)
  CC.Changed()
end

-- Adds an item id to `cat`'s list once; false when it is not added.
function CC.AddItemTo(cat, id)
  id = tonumber(id)
  if not cat or not id or id <= 0 then return false end
  local i
  for i = 1, table.getn(cat.items) do
    if cat.items[i] == id then return false end
  end
  if table.getn(cat.items) >= CC.MAX_ITEMS then return false end
  table.insert(cat.items, id)
  return true
end

-- A changed bag can hold a different item, or the same one newly bound.
if type(UI.RegisterEvent) == "function" then
  UI.RegisterEvent("BAG_UPDATE", function(_, bag)
    bag = tonumber(bag)
    if bag then CC.lines[bag] = nil end
  end)
  UI.RegisterEvent("PLAYERBANKSLOTS_CHANGED", function()
    CC.lines[-1] = nil
  end)
end
