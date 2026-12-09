-- unrealUI :: core/radial.lua
--
-- The radial main menu, both clients: WoW Forever's gamepad wheel
-- (Blizzard_Gamepad/UI/Radials/GamepadRadial.{lua,xml}, build 1.60.1.69913)
-- redrawn on this client. Same wheel, same eight segment slots counted
-- counter-clockwise from east, same three pages, same emote page and
-- Sit / Stand context actions.
--
-- Forever picks a segment with the right stick and releases to confirm. This
-- client gives addons no stick input, so a segment is chosen by pointing
-- (mouse hover, a tap) or, with a controller, by the D-pad (R.Handle).
--
-- OPie's interaction options (RADIAL_ROADMAP.md, Phase 1), in the profile:
-- "release" (OPie's Quick mode: let go of Start, or of the HUD icon held
-- down, on a segment to use it), "centre" (the hub shows and repeats the
-- last segment used), "atMouse" (desktop) and "scale". OPie's key-only mode
-- (keys 1-8) is left out: a keyboard Frame here gets OnKeyDown only and does
-- not stop the key's own binding (scripts.keyboard_frame_only_keydown_arg1,
-- scripts.keyboard_frame_does_not_block_jump), so 1 would also cast action 1.
--
-- The engine owns drawing and input only. What a segment opens is a
-- definition set by the client's own file: modules/radialmenu.lua (desktop)
-- and mobile/radial.lua. A segment whose definition is missing or reports it
-- is unavailable is not drawn, and a page with none is skipped, so the wheel
-- never offers what this client does not have (Forever's store, legacy,
-- collections, calendar, clock, buffs and tracking segments have no
-- equivalent here). Guild opens the Social window's Guild tab, greyed out
-- outside a guild.
--
-- Texture.SetRotation does not exist on this client, so the wedges are
-- pre-turned in media/Textures/forever-wow/radial/radial-segments.tga
-- (tools/make_radial_art.py).
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUI then return end

local U = UnrealUI
local art = U.RadialArt
if not art then return end

local R = {
  U = U,
  art = art,
  -- Forever's frame (400 x 590) and what hangs on it, in its own pixels.
  width = 560, height = 590, -- Forever's frame is 400 wide; the disc needs 540
  discY = 10,           -- the disc's centre above the frame's
  radius = 150,         -- segment centre from the disc's centre
  iconRadius = 150,     -- mid-wedge, with the label under or over it
  iconBox = 52,         -- longest side of an icon, as drawn
  hit = 100,            -- side of a segment's button
  centre = 96,          -- side of the centre (back) button
  wedge = 256,
  top = 345, bottom = 380, -- extent above / below the frame's centre
  slots = 8,
  step = 45,
  -- Label offsets from the icon, as the client's own ring menu draws its
  -- labels: centred under the icon, and above it on the three upper segments.
  labelWidth = 100,
  labelAt = {
    { 0, -38 }, { 0, 42 }, { 0, 42 }, { 0, 42 },
    { 0, -38 }, { 0, -38 }, { 0, -38 }, { 0, -38 },
  },
  -- Forever's pages (GamepadRadialMixin:InitializeRadialData), keys of
  -- R.defs; false is an empty slot. Left, centre, right.
  layout = {
    { "finder", false, false, "guild", "social", false, false, false },
    { "bags", "professions", "character", "talents", "quests", "chat", "menu",
      "spellbook" },
    { "map", "travel", "questitems", false, "pvp", false, false, false },
  },
  default = 2,
  -- The emote page's defaults are the first eight (Forever's); the rest can be
  -- chosen in Customize (vanilla emote tokens, strings RADIAL_<TOKEN>).
  emoteKeys = { "DANCE", "POINT", "WAVE", "KNEEL", "TRAIN", "CHICKEN", "ANGRY",
    "CHEER", "LAUGH", "CRY", "BOW", "SALUTE", "FLEX", "KISS", "CLAP", "THANK",
    "SLEEP", "ROAR" },
  gold = { 1, 0.82, 0 },
  red = { 1, 0.1, 0.1 },  -- Forever's disabled-segment message
  noticeTime = 2.5,       -- seconds that message replaces the title
  white = { 1, 1, 1 },
  grey = { 0.5, 0.5, 0.5 },
  dim = 0.45,
  -- Opening: the dim screen fades, the wheel springs out of a smaller size,
  -- then the title, each segment (sliding out from the hub, growing and
  -- fading, one after another), the page dots and the bottom plate appear.
  swipeStep = 36,       -- mobile: finger travel on the page dots that turns a page
  swipeTime = 1.2,      -- seconds a swipe is followed after the touch or a turn
  animLength = 0.8,     -- the opening's stretch (1 = the times below as written)
  animTime = 0.95,      -- seconds, the whole opening, before the stretch
  animFrom = 0.85,      -- starting share of the wheel's size
  animSpring = 0.45,    -- seconds the wheel takes to settle
  animFirst = 0.18,     -- when the first segment starts
  animStagger = 0.06,   -- seconds between one segment and the next
  animSegment = 0.3,    -- seconds one segment takes
  animSlide = 34,       -- how far a segment starts from its place, towards the hub
  fill = 0.9,           -- share of the screen height the wheel may take
  period = 0.25,
  elapsed = 0,
  defs = {},            -- key -> definition (set by the client's file)
  seg = {},             -- the eight segments' frames
  items = {},           -- what each slot shows now
  page = 2,
  sub = nil,            -- the emote page while it is shown
}
U.Radial = R

-- Helpers -------------------------------------------------------------------

function R.Text(key)
  local M = UnrealUIMobile
  if U.mobile and M and type(M.L) == "function" then return M.L(key) end
  return U.L(key)
end

local function Truthy(value)
  return value and value ~= 0 and true or false
end

-- ok-checked call; false when it raises.
local function Try(fn)
  if type(fn) ~= "function" then return false end
  local ok, a = pcall(fn)
  if ok then return true, a end
  return false
end

function R.Coords(sheet, x, y, w, h)
  return x / sheet.w, (x + w) / sheet.w, y / sheet.h, (y + h) / sheet.h
end

function R.CellCoords(sheet, index)
  local col = math.mod(index, sheet.cols)
  local row = math.floor(index / sheet.cols)
  return R.Coords(sheet, col * sheet.cell, row * sheet.cell, sheet.cell, sheet.cell)
end

-- Families the Quick Menu also has an icon for draw that icon (user request:
-- same icons as the Quick Menu). Cells of mobile/quickmicrobar.lua's sheet
-- (normal, then dark at +1); the others keep Forever's own icon.
R.microSheet = { file = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\micro-icons",
  w = 1024, h = 512, cell = 128, cols = 8, extent = 120 } -- solid pixels span 106; larger = drawn smaller, clear of the label
R.microCells = { character = 0, spellbook = 1, professions = 2, talents = 3,
  quests = 4, social = 5, groupfinder = 6, worldmap = 7, bags = 8, gamemenu = 9 }

-- Sets `icon`'s texture, size and cell for a family; `box` is the longest side.
function R.PaintFamily(icon, family, box, open)
  local micro = R.microCells[family]
  local sheet, index, extent
  if micro then
    sheet, index, extent = R.microSheet, micro * 2, R.microSheet.extent
    icon:SetTexture(sheet.file)
  else
    local info = art.families[family] or art.families.bags
    sheet, index, extent = art.icons, info[1], info[2]
    icon:SetTexture(art.path .. sheet.file)
  end
  local size = box * sheet.cell / extent
  icon:SetWidth(size)
  icon:SetHeight(size)
  icon:SetTexCoord(R.CellCoords(sheet, index + (open and 1 or 0)))
end

function R.Angle(slot)
  return math.rad((slot - 1) * R.step)
end

function R.Sheet(frame, texture, sheet, rect)
  texture:SetTexture(art.path .. sheet.file)
  if rect then
    texture:SetTexCoord(R.Coords(sheet, rect[1], rect[2], rect[3], rect[4]))
  end
  return texture
end

-- Definitions ---------------------------------------------------------------

-- A definition: label (string key), family (art.families), run(), and
-- optionally available(), enabled(), open() -> window shown.
function R.Define(defs)
  R.defs = defs or {}
end

function R.Emote(token)
  return function()
    local fn = U.G("DoEmote")
    if type(fn) == "function" then pcall(fn, token) end
  end
end

-- Neither call has a compat record on this client (RunBinding is documented
-- as protected, so it is not used): the toggle is tried, then the emote.
function R.Sit()
  local toggle = U.G("SitStandOrDescendStart")
  if type(toggle) == "function" and pcall(toggle) then return end
  local emote = U.G("DoEmote")
  if type(emote) == "function" then pcall(emote, "SIT") end
end

-- The emote page's definitions by token, built once.
function R.EmoteDefs()
  if R.emotes then return R.emotes end
  local list = {}
  local n
  for n = 1, table.getn(R.emoteKeys) do
    local token = R.emoteKeys[n]
    list[token] = { label = "RADIAL_" .. token, family = "chat", run = R.Emote(token) }
  end
  R.emotes = list
  return list
end

-- Quest items (OPie's "Quest Items" ring) ----------------------------------

-- A bag item of the Quest class with a Use effect, as OPie's Classic rule
-- (Bundle/QuestItems.lua IsQuestItem: GetItemSpell and class Questitem),
-- minus the ids it leaves out (Classic Juju buffs and the like). The class
-- comes from core/itemcategory.lua (bundled item data first); GetItemSpell,
-- UseContainerItem from an addon button (also in combat):
-- items.addon_item_use_questitem_v2, BEHAVIOR_VERIFIED. One segment per item,
-- its stacks counted together, at most eight.
R.questExclude = { [8526] = true, [12460] = true, [12451] = true, [12450] = true,
  [12455] = true, [12457] = true, [12458] = true, [12459] = true }
R.questScanAge = 1 -- seconds a scan is reused (the wheel refreshes every 0.25)

function R.Now()
  local now = U.G("GetTime")
  local ok, t = pcall(now)
  return ok and tonumber(t) or 0
end

function R.QuestCategory(bag, slot)
  local M = UnrealUIMobile
  local owner = (M and type(M.ItemCategoryForSlot) == "function") and M or U
  if type(owner.ItemCategoryForSlot) ~= "function" then return nil end
  local ok, key = pcall(owner.ItemCategoryForSlot, bag, slot)
  return ok and key or nil
end

function R.QuestItems()
  local now = R.Now()
  if R.questList and now - (R.questTime or 0) < R.questScanAge then return R.questList end
  local list, byId = {}, {}
  local slots, link = U.G("GetContainerNumSlots"), U.G("GetContainerItemLink")
  local info, spell = U.G("GetContainerItemInfo"), U.G("GetItemSpell")
  if type(slots) == "function" and type(link) == "function" and type(spell) == "function" then
    local bag, slot
    for bag = 0, 4 do
      local okN, count = pcall(slots, bag)
      for slot = 1, okN and tonumber(count) or 0 do
        local okL, itemLink = pcall(link, bag, slot)
        local _, _, id = string.find(okL and itemLink or "", "item:(%d+)")
        id = tonumber(id)
        if id and not R.questExclude[id] then
          local okI, texture, stack = false, nil, nil
          if type(info) == "function" then okI, texture, stack = pcall(info, bag, slot) end
          stack = okI and tonumber(stack) or 1
          local item = byId[id]
          if item then
            item.count = item.count + stack
          elseif R.QuestCategory(bag, slot) == "quest" then
            local okS, use = pcall(spell, id)
            if okS and use and table.getn(list) < R.slots then
              item = { id = id, bag = bag, slot = slot, link = itemLink,
                texture = okI and texture or nil, count = stack, use = use }
              byId[id] = item
              table.insert(list, item)
            end
          end
        end
      end
    end
  end
  R.questList, R.questTime = list, now
  return list
end

-- The item's slot now: where it was, else wherever it moved to.
function R.UseQuestItem(item)
  local link = U.G("GetContainerItemLink")
  local use = U.G("UseContainerItem")
  if type(use) ~= "function" or type(link) ~= "function" then return end
  local ok, now = pcall(link, item.bag, item.slot)
  if not (ok and now == item.link) then
    R.questList = nil
    local n
    local list = R.QuestItems()
    for n = 1, table.getn(list) do
      if list[n].id == item.id then item = list[n] end
    end
  end
  local clear = U.G("ClearCursor")
  if type(clear) == "function" then pcall(clear) end
  pcall(use, item.bag, item.slot)
end

-- One quest item's segment; its key lets the hub repeat it (R.Remember).
function R.QuestItemDef(item)
  local getInfo = U.G("GetItemInfo")
  local name
  if type(getInfo) == "function" then
    local ok, value = pcall(getInfo, item.link)
    if ok then name = value end
  end
  if not name then
    local _, _, inLink = string.find(item.link or "", "%[(.-)%]")
    name = inLink or "?"
  end
  return {
    text = name, texture = item.texture, count = item.count, family = "quests",
    key = "item:" .. item.id,
    run = function() R.UseQuestItem(item) end,
    tooltip = function() return { { name }, { item.use } } end,
  }
end

function R.QuestItemDefs()
  R.questList = nil
  local list = R.QuestItems()
  local defs = {}
  local n
  for n = 1, table.getn(list) do defs[n] = R.QuestItemDef(list[n]) end
  return defs
end

-- The main page's segment: opens the quest items page, greyed out (with a
-- reason) when there is none; drawn with the first item's own icon.
function R.QuestItemsEntry()
  return {
    label = "RADIAL_QUEST_ITEMS", family = "quests",
    disabledText = "RADIAL_NO_QUEST_ITEMS",
    keepOpen = true,
    enabled = function() return table.getn(R.QuestItems()) > 0 end,
    texture = function()
      local first = R.QuestItems()[1]
      return first and first.texture or nil
    end,
    run = function() R.OpenSub("questitems") end,
  }
end

-- Action segments (OPie's item, action and shapeshift slices) ---------------
--
-- A segment key with a colon is built here, not by the client's file:
-- "item:<id>" a bag item, "action:<slot>" an action bar slot, "form:<n>" a
-- stance or form. Their fields are functions read on every refresh, so an
-- item used up, a slot changed or a form taken shows at once.
--
-- Client evidence: UseContainerItem from an addon button, also in combat
-- (items.addon_item_use_questitem_v2, BEHAVIOR_VERIFIED); UseAction on slots
-- 1-72 (actionbars.addon_place_autoshot_empty_slot), the only route to a
-- spell (CastSpellByName is protected); CastShapeshiftForm is documented
-- "Not protected" (modules/stancebar.lua, mobile/petbar.lua use it). Item
-- cooldowns: GetContainerItemCooldown returns (0, 0, 1) off cooldown
-- (items.item_spell_cooldown_getters_questitem_v1); on cooldown, and the
-- action / form cooldown getters, are documented only.

R.actionMax = 72
R.bagAge = 1          -- seconds a bag scan is reused
R.makers = {}
R.dyn = {}            -- key -> built definition
R.itemNames, R.itemTextures = {}, {}

-- A client global, called with exactly the arguments given: ok, then its
-- returns; false when it is missing or raises.
function R.Call(name, a, b)
  local fn = U.G(name)
  if type(fn) ~= "function" then return false end
  if b ~= nil then return pcall(fn, a, b) end
  if a ~= nil then return pcall(fn, a) end
  return pcall(fn)
end

-- A field that may be a function (dynamic segments) or a value.
function R.Field(entry, name)
  local value = entry and entry[name]
  if type(value) == "function" then
    local ok, result = pcall(value)
    if ok then return result end
    return nil
  end
  return value
end

function R.Label(entry)
  local text = R.Field(entry, "text")
  if type(text) == "string" then return text end
  return entry.label and R.Text(entry.label) or ""
end

-- Every item in the bags by id (first stack's place, stacks counted), and
-- their ids in bag order.
function R.BagIndex()
  local now = R.Now()
  if R.bags and now - (R.bagsTime or 0) < R.bagAge then return R.bags end
  local index = { byId = {}, order = {} }
  local bag, slot
  for bag = 0, 4 do
    local okN, count = R.Call("GetContainerNumSlots", bag)
    for slot = 1, okN and tonumber(count) or 0 do
      local okL, link = R.Call("GetContainerItemLink", bag, slot)
      local _, _, id = string.find(okL and type(link) == "string" and link or "", "item:(%d+)")
      id = tonumber(id)
      if id then
        local okI, texture, stack = R.Call("GetContainerItemInfo", bag, slot)
        stack = okI and tonumber(stack) or 1
        local info = index.byId[id]
        if info then
          info.count = info.count + stack
        else
          index.byId[id] = { id = id, bag = bag, slot = slot, link = link,
            texture = okI and texture or nil, count = stack }
          table.insert(index.order, id)
        end
      end
    end
  end
  R.bags, R.bagsTime = index, now
  return index
end

function R.UseItem(id)
  R.bags = nil
  local info = R.BagIndex().byId[id]
  if not info then return end
  R.Call("ClearCursor")
  R.Call("UseContainerItem", info.bag, info.slot)
end

-- Name and icon, remembered so a segment whose item is used up still shows
-- what it was (greyed out).
function R.ItemLook(id)
  local info = R.BagIndex().byId[id]
  if info and info.texture then R.itemTextures[id] = info.texture end
  if not R.itemNames[id] then
    local ok, name = R.Call("GetItemInfo", id)
    if not (ok and type(name) == "string" and name ~= "") then
      local _, _, inLink = string.find(info and info.link or "", "%[(.-)%]")
      name = inLink
    end
    R.itemNames[id] = name
  end
  return R.itemNames[id], R.itemTextures[id]
end

function R.makers.item(arg)
  local id = tonumber(arg)
  if not id then return nil end
  local entry = { key = "item:" .. id, family = "bags", disabledText = "RADIAL_NO_ITEM" }
  local function Info() return R.BagIndex().byId[id] end
  entry.texture = function()
    local _, texture = R.ItemLook(id)
    return texture
  end
  entry.text = function() return R.ItemLook(id) or "?" end
  entry.count = function()
    local info = Info()
    return info and info.count or 0
  end
  entry.enabled = function() return Info() ~= nil end
  entry.cooldown = function()
    local info = Info()
    if not info then return nil end
    local ok, start, duration = R.Call("GetContainerItemCooldown", info.bag, info.slot)
    if ok then return start, duration end
    return nil
  end
  entry.run = function() R.UseItem(id) end
  entry.tooltip = function()
    local rows = { { R.ItemLook(id) or "?" } }
    local ok, use = R.Call("GetItemSpell", id)
    if ok and type(use) == "string" then table.insert(rows, { use }) end
    return rows
  end
  return entry
end

-- The slot's spell or item name (U.ActionSlotSpellName, tooltip line 1), a
-- macro's name, cached until the slot's icon changes.
R.actionNames = {}
function R.ActionName(slot)
  local ok, texture = R.Call("GetActionTexture", slot)
  texture = ok and texture or nil
  local cache = R.actionNames[slot]
  if cache and cache.texture == texture then return cache.name end
  local name
  if type(U.ActionSlotSpellName) == "function" then
    local okN, value = pcall(U.ActionSlotSpellName, slot)
    if okN and type(value) == "string" and value ~= "" then name = value end
  end
  if not name then
    local okT, text = R.Call("GetActionText", slot)
    if okT and type(text) == "string" and text ~= "" then name = text end
  end
  R.actionNames[slot] = { texture = texture, name = name }
  return name
end

function R.HasAction(slot)
  local ok, has = R.Call("HasAction", slot)
  return ok and Truthy(has)
end

function R.makers.action(arg)
  local slot = tonumber(arg)
  if not slot or slot < 1 or slot > R.actionMax then return nil end
  local entry = { key = "action:" .. slot, family = "spellbook",
    disabledText = "RADIAL_EMPTY_SLOT" }
  entry.enabled = function() return R.HasAction(slot) end
  entry.texture = function()
    if not R.HasAction(slot) then return nil end
    local ok, texture = R.Call("GetActionTexture", slot)
    return ok and texture or nil
  end
  entry.text = function()
    return R.ActionName(slot) or string.format(R.Text("RADIAL_ACTION_SLOT"), slot)
  end
  entry.count = function()
    local ok, consumable = R.Call("IsConsumableAction", slot)
    if not (ok and Truthy(consumable)) then return nil end
    local okC, count = R.Call("GetActionCount", slot)
    return okC and tonumber(count) or nil
  end
  entry.cooldown = function()
    local ok, start, duration = R.Call("GetActionCooldown", slot)
    if ok then return start, duration end
    return nil
  end
  entry.run = function() R.Call("UseAction", slot) end
  entry.tooltip = function() return { { entry.text() } } end
  return entry
end

function R.FormCount()
  local ok, count = R.Call("GetNumShapeshiftForms")
  return ok and tonumber(count) or 0
end

function R.makers.form(arg)
  local index = tonumber(arg)
  if not index or index < 1 then return nil end
  local entry = { key = "form:" .. index, family = "spellbook" }
  local function Info()
    local ok, texture, name, active, castable = R.Call("GetShapeshiftFormInfo", index)
    if ok and texture then return texture, name, active, castable end
    return nil
  end
  entry.available = function() return R.FormCount() >= index end
  entry.texture = function() return (Info()) end
  entry.text = function()
    local _, name = Info()
    return name or "?"
  end
  entry.open = function()
    local _, _, active = Info()
    return Truthy(active)
  end
  entry.enabled = function()
    local texture, _, _, castable = Info()
    return texture ~= nil and (castable == nil or Truthy(castable))
  end
  entry.cooldown = function()
    local ok, start, duration = R.Call("GetShapeshiftFormCooldown", index)
    if ok then return start, duration end
    return nil
  end
  entry.run = function() R.Call("CastShapeshiftForm", index) end
  entry.tooltip = function() return { { entry.text() } } end
  return entry
end

-- A segment's definition by key: the client file's, else a built one.
function R.Def(key)
  if type(key) ~= "string" then return nil end
  if R.defs[key] then return R.defs[key] end
  if R.dyn[key] then return R.dyn[key] end
  local _, _, kind, arg = string.find(key, "^(%a+):(.+)$")
  local make = kind and R.makers[kind]
  if not make then return nil end
  local ok, entry = pcall(make, arg)
  if not ok or not entry then return nil end
  R.dyn[key] = entry
  return entry
end

-- Picker lists: usable bag items (a Use effect, GetItemSpell), filled action
-- slots, and the class's forms.
function R.ItemChoices()
  R.bags = nil
  local index = R.BagIndex()
  local list = {}
  local n
  for n = 1, table.getn(index.order) do
    local id = index.order[n]
    local ok, use = R.Call("GetItemSpell", id)
    if ok and use then table.insert(list, "item:" .. id) end
  end
  return list
end

-- One slot per spell: the same spell on several bars is listed once.
function R.ActionChoices()
  local list, seen = {}, {}
  local slot
  for slot = 1, R.actionMax do
    if R.HasAction(slot) then
      local ok, texture = R.Call("GetActionTexture", slot)
      local id = (R.ActionName(slot) or "?") .. "|" .. tostring(ok and texture or "")
      if not seen[id] then
        seen[id] = true
        table.insert(list, "action:" .. slot)
      end
    end
  end
  return list
end

function R.FormChoices()
  local list = {}
  local n
  for n = 1, R.FormCount() do table.insert(list, "form:" .. n) end
  return list
end

-- Travel (OPie's Hearthstones and Travel ring) --------------------------------
--
-- Travel items in the bags (Hearthstone, the two engineering transporters),
-- then action slots whose icon is a teleport, portal or Astral Recall: icon
-- paths are the same in every language, spell names are not.
R.travelItems = { 6948, 18984, 18986 }
R.travelArt = { "teleport", "portal", "astralrecal" }

function R.TravelKeys()
  local now = R.Now()
  if R.travel and now - (R.travelTime or 0) < R.bagAge then return R.travel end
  local keys, seen = {}, {}
  local index = R.BagIndex()
  local n, slot
  for n = 1, table.getn(R.travelItems) do
    if index.byId[R.travelItems[n]] then table.insert(keys, "item:" .. R.travelItems[n]) end
  end
  for slot = 1, R.actionMax do
    if table.getn(keys) >= R.slots then break end
    local ok, texture = R.Call("GetActionTexture", slot)
    texture = ok and type(texture) == "string" and string.lower(texture) or nil
    if texture and not seen[texture] then
      for n = 1, table.getn(R.travelArt) do
        if string.find(texture, R.travelArt[n], 1, true) then
          seen[texture] = true
          table.insert(keys, "action:" .. slot)
          break
        end
      end
    end
  end
  R.travel, R.travelTime = keys, now
  return keys
end

-- The main page's segment: opens the travel page, greyed out (with a reason)
-- when there is nothing to travel with; drawn with the first one's icon.
function R.TravelEntry()
  return {
    label = "RADIAL_TRAVEL", family = "worldmap",
    disabledText = "RADIAL_NO_TRAVEL",
    keepOpen = true,
    enabled = function() return table.getn(R.TravelKeys()) > 0 end,
    texture = function() return R.Field(R.Def(R.TravelKeys()[1]), "texture") end,
    run = function() R.OpenSub("travel") end,
  }
end

-- A sub-page's title.
R.subTitle = { emotes = "RADIAL_EMOTES", questitems = "RADIAL_QUEST_ITEMS",
  travel = "RADIAL_TRAVEL" }

function R.Available(entry)
  if not entry then return false end
  if entry.available == nil then return true end
  local ok, value = Try(entry.available)
  return ok and Truthy(value)
end

function R.Enabled(entry)
  if entry.enabled == nil then return true end
  local ok, value = Try(entry.enabled)
  return not ok or Truthy(value)
end

function R.IsOpenEntry(entry)
  if entry.open == nil then return false end
  local ok, value = Try(entry.open)
  return ok and Truthy(value)
end

-- The page's slots: the definition or nil, eight long.
function R.Slots(index)
  local slots = {}
  local n
  if index == "emotes" then
    local list = R.EmoteDefs()
    for n = 1, R.slots do
      local key = R.EmoteKeyAt(n)
      slots[n] = key and list[key] or (R.customizing and R.placeholder) or nil
    end
    return slots
  end
  if index == "questitems" then
    local list = R.QuestItemDefs()
    for n = 1, R.slots do slots[n] = list[n] end
    return slots
  end
  if index == "travel" then
    R.travel = nil
    local keys = R.TravelKeys()
    for n = 1, R.slots do slots[n] = R.Def(keys[n]) end
    return slots
  end
  if not R.layout[index] then return slots end
  for n = 1, R.slots do
    local key = R.KeyAt(index, n)
    local entry = key and R.Def(key)
    if entry and R.Available(entry) then
      slots[n] = entry
    elseif R.customizing then
      slots[n] = R.placeholder
    end
  end
  return slots
end

-- Page numbers that have something to show.
function R.Pages()
  local pages = {}
  local n, s
  for n = 1, table.getn(R.layout) do
    local slots = R.Slots(n)
    for s = 1, R.slots do
      if slots[s] then
        table.insert(pages, n)
        break
      end
    end
  end
  return pages
end

-- Customizing ---------------------------------------------------------------

-- Which segment sits in which slot is the player's (user request 2026-12-09):
-- the profile keeps a key per slot, counted page by page; "none" is an empty
-- slot, and a slot never set keeps Forever's own layout above.
R.placeholder = { label = "RADIAL_EMPTY", placeholder = true }
R.pickWidth = 400
R.pickCell = { 100, 92 }

function R.Config()
  if not U.db or type(U.ModuleConfig) ~= "function" then return nil end
  return U.ModuleConfig("radial", { hud = false, release = false, centre = false,
    atMouse = false, scale = 100 })
end

-- Interaction options ---------------------------------------------------------

-- Wheel size, percent of the size that fits the screen (R.fill).
R.scaleMin, R.scaleMax, R.scaleStep = 50, 100, 5

function R.Option(key)
  local config = R.Config()
  if not config then return nil end
  return config[key]
end

function R.SetOption(key, value)
  local config = R.Config()
  if not config then return end
  config[key] = value
  if key == "centre" and R.root and R.IsOpen() then R.Refresh() end
end

function R.UserScale()
  local value = tonumber(R.Option("scale")) or R.scaleMax
  if value < R.scaleMin then value = R.scaleMin elseif value > R.scaleMax then value = R.scaleMax end
  return value / 100
end

function R.Stored(page, slot)
  local config = R.Config()
  local saved = config and config.slots
  if type(saved) ~= "table" then return nil end
  return saved[(page - 1) * R.slots + slot]
end

-- The key shown in that slot: the player's, else Forever's; false when empty.
function R.KeyAt(page, slot)
  local custom = R.Stored(page, slot)
  if custom == "none" then return false end
  if type(custom) == "string" and R.Def(custom) then return custom end
  local keys = R.layout[page]
  return keys and keys[slot] or false
end

-- The emote page's slots: a token each, "none" for an empty one.
function R.EmoteKeyAt(slot)
  local config = R.Config()
  local saved = config and config.emotes
  local custom = type(saved) == "table" and saved[slot] or nil
  if custom == "none" then return false end
  if type(custom) == "string" and R.EmoteDefs()[custom] then return custom end
  return R.emoteKeys[slot] or false
end

function R.SetEmote(slot, key)
  local config = R.Config()
  if not config then return end
  if type(config.emotes) ~= "table" then config.emotes = {} end
  config.emotes[slot] = key or "none"
end

function R.SetKey(page, slot, key)
  local config = R.Config()
  if not config then return end
  if type(config.slots) ~= "table" then config.slots = {} end
  config.slots[(page - 1) * R.slots + slot] = key or "none"
end

-- scope "slots" or "emotes", or both when none is given.
function R.Reset(scope)
  local config = R.Config()
  if config then
    if scope ~= "emotes" then config.slots = nil end
    if scope ~= "slots" then config.emotes = nil end
  end
  R.ClosePicker()
  if R.root then R.Layout() end
end

-- Every segment this client can open: Forever's own order first.
function R.Pool()
  local list, seen = {}, {}
  local p, s, key, def
  for p = 1, table.getn(R.layout) do
    for s = 1, R.slots do
      key = R.layout[p][s]
      def = key and R.defs[key]
      if def and not seen[key] and R.Available(def) then
        seen[key] = true
        table.insert(list, key)
      end
    end
  end
  local extra = {}
  for key, def in pairs(R.defs) do
    if not seen[key] and R.Available(def) then table.insert(extra, key) end
  end
  table.sort(extra)
  for p = 1, table.getn(extra) do table.insert(list, extra[p]) end
  return list
end

-- Puts `key` (false: nothing) in the slot being changed. A segment already
-- elsewhere trades places with it, so none is ever drawn twice.
function R.Choose(key)
  local page, slot = R.page, R.pickSlot
  if not slot then return end
  if R.sub then
    local old = R.EmoteKeyAt(slot)
    local e
    if key then
      for e = 1, R.slots do
        if e ~= slot and R.EmoteKeyAt(e) == key then R.SetEmote(e, old) end
      end
    end
    R.SetEmote(slot, key)
    R.ClosePicker()
    R.Layout()
    return
  end
  local old = R.KeyAt(page, slot)
  local p, s
  if key then
    for p = 1, table.getn(R.layout) do
      for s = 1, R.slots do
        if not (p == page and s == slot) and R.KeyAt(p, s) == key then
          R.SetKey(p, s, old)
        end
      end
    end
  end
  R.SetKey(page, slot, key)
  R.ClosePicker()
  R.Layout()
end

function R.ClosePicker()
  R.pickSlot, R.pickAnim = nil, nil
  if R.pickScroller then R.pickScroller:Stop() end
  if R.picker then R.picker:Hide() end
end

-- Mobile: the Quick Menu's panel (gold frame with corner ornaments), as nine
-- pieces: corners keep their size, the edges and the middle stretch.
function R.PanelFrame(p)
  local bs = string.char(92)
  local path = "Interface" .. bs .. "AddOns" .. bs .. "unrealUI" .. bs .. "media" .. bs
    .. "Textures" .. bs .. "Mobile" .. bs .. "quick-drawer-list-panel"
  local xs, ys, c = { 0, 96, 416, 512 }, { 0, 96, 928, 1024 }, 44
  -- Per column / row: from which side of the panel, and how far in.
  local left  = { { "LEFT", 0 }, { "LEFT", c }, { "RIGHT", -c } }
  local right = { { "LEFT", c }, { "RIGHT", -c }, { "RIGHT", 0 } }
  local top   = { { "TOP", 0 }, { "TOP", -c }, { "BOTTOM", c } }
  local bottom = { { "TOP", -c }, { "BOTTOM", c }, { "BOTTOM", 0 } }
  local i, j
  for i = 1, 3 do
    for j = 1, 3 do
      local t = p:CreateTexture(nil, "BACKGROUND")
      t:SetTexture(path)
      t:SetTexCoord(xs[i] / 512, xs[i + 1] / 512, ys[j] / 1024, ys[j + 1] / 1024)
      t:SetPoint("TOPLEFT", p, top[j][1] .. left[i][1], left[i][2], top[j][2])
      t:SetPoint("BOTTOMRIGHT", p, bottom[j][1] .. right[i][1], right[i][2], bottom[j][2])
    end
  end
end

R.flat = "Interface" .. string.char(92) .. "Buttons" .. string.char(92) .. "WHITE8X8"
-- The mobile client's own art (the Quick Menu's), used instead of the flat
-- desktop look there (user request 2026-12-09).
R.mobileArt = "Interface" .. string.char(92) .. "AddOns" .. string.char(92) .. "unrealUI"
  .. string.char(92) .. "media" .. string.char(92) .. "Textures" .. string.char(92)
  .. "Mobile" .. string.char(92)

-- A filled, outlined box on `b` (tabs, choices, pager, Cancel): the shared
-- tab look (design/core.md), so every tappable thing in the picker reads as
-- a button. R.PaintBox recolours it.
function R.Box(b)
  local box = { edges = {} }
  box.fill = b:CreateTexture(nil, "BACKGROUND")
  box.fill:SetAllPoints(b)
  box.fill:SetTexture(R.flat)
  local sides = { { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
    { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }
  local e
  for e = 1, 4 do
    local line = b:CreateTexture(nil, "BORDER")
    line:SetTexture(R.flat)
    line:SetPoint(sides[e][1], b, sides[e][1], 0, 0)
    line:SetPoint(sides[e][2], b, sides[e][2], 0, 0)
    if e <= 2 then line:SetHeight(1) else line:SetWidth(1) end
    box.edges[e] = line
  end
  R.PaintBox(box, R.tabFill, R.tabEdge)
  return box
end

function R.PaintBox(box, fill, edge)
  box.fill:SetVertexColor(fill[1], fill[2], fill[3], fill[4] or 1)
  local e
  for e = 1, 4 do box.edges[e]:SetVertexColor(edge[1], edge[2], edge[3], edge[4] or 1) end
end

-- A boxed text button (pager arrows, Cancel).
function R.BoxButton(p, width, label, onClick)
  local b = CreateFrame("Button", nil, p)
  b:SetWidth(width)
  b:SetHeight(R.pickButton)
  b:RegisterForClicks("LeftButtonUp")
  if U.mobile then
    -- The Quick Menu's button art, as the Done / Reset buttons under the wheel.
    R.ContextPlate(b, width, R.pickButton)
  else
    b.box = R.Box(b)
  end
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
  b.text:SetText(label)
  b:SetScript("OnEnter", function() b.text:SetTextColor(R.white[1], R.white[2], R.white[3]) end)
  b:SetScript("OnLeave", function() b.text:SetTextColor(R.gold[1], R.gold[2], R.gold[3]) end)
  b:SetScript("OnClick", onClick)
  return b
end

function R.BuildPicker()
  if R.picker then return R.picker end
  if U.mobile then
    -- More room around the header, a taller tab bar (user request 2026-12-09).
    R.titleTop, R.tabTop, R.tabHeight, R.listGap = 20, 58, 42, 24
  end
  local flat = R.flat
  local p = CreateFrame("Frame", nil, R.root)
  p:SetFrameStrata("FULLSCREEN_DIALOG")
  p:SetFrameLevel(R.root:GetFrameLevel() + 30)
  p:SetWidth(R.pickWidth)
  p:SetHeight(200)
  p:EnableMouse(true)
  local bg = p:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(p)
  bg:SetTexture(flat)
  bg:SetVertexColor(0.04, 0.04, 0.05, 0.96)
  if U.mobile then
    bg:Hide()
    R.PanelFrame(p)
  end
  local edges = {
    { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
    { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" },
  }
  local n
  for n = 1, U.mobile and 0 or 4 do
    local e = p:CreateTexture(nil, "BORDER")
    e:SetTexture(flat)
    e:SetVertexColor(R.gold[1] * 0.6, R.gold[2] * 0.6, 0.1, 1)
    e:SetPoint(edges[n][1], p, edges[n][1], 0, 0)
    e:SetPoint(edges[n][2], p, edges[n][2], 0, 0)
    if n <= 2 then e:SetHeight(1) else e:SetWidth(1) end
  end
  local title = p:CreateFontString(nil, "OVERLAY", U.mobile and "GameFontNormalLarge" or "GameFontNormal")
  title:SetPoint("TOP", p, "TOP", 0, -R.titleTop)
  title:SetTextColor(R.white[1], R.white[2], R.white[3])
  p.title = title
  p.cells = {}
  -- What kind of segment the list shows (main pages only): a strip of tabs
  -- in the shared tab style (design/core.md, M.tab): each one a filled,
  -- outlined button sized to its label; the chosen one's label in accent,
  -- the others dim grey, any hovered one white. Placed by R.PlaceTabs.
  p.tabs = {}
  for n = 1, table.getn(R.pickTabs) do
    local tab = R.pickTabs[n]
    local b = CreateFrame("Button", nil, p)
    b:SetHeight(R.tabHeight)
    b:RegisterForClicks("LeftButtonUp")
    if not U.mobile then b.box = R.Box(b) end
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.text:SetText(R.Text(R.pickTabText[tab]))
    b:SetScript("OnEnter", function()
      b.text:SetTextColor(R.white[1], R.white[2], R.white[3])
    end)
    b:SetScript("OnLeave", function() R.PaintTab(b) end)
    b:SetScript("OnClick", function() R.OpenPicker(R.pickSlot, tab, 1) end)
    p.tabs[n] = b
  end
  -- Mobile: the Quick Menu's tab bar, its track and the gold under the
  -- chosen tab (mobile/quickactions.lua, qa.BuildTab), placed by R.PlaceTabs.
  if U.mobile then
    p.track = p:CreateTexture(nil, "BORDER")
    p.track:SetTexture(R.mobileArt .. "quick-drawer-tab")
    p.pill = {}
    local cuts = { { 0, R.pillCap }, { R.pillCap, 1 - R.pillCap }, { 1 - R.pillCap, 1 } }
    for n = 1, 3 do
      local t = p:CreateTexture(nil, "ARTWORK")
      t:SetTexture(R.mobileArt .. "quick-drawer-tab-selected-third")
      t:SetTexCoord(cuts[n][1], cuts[n][2], 0, 1)
      p.pill[n] = t
    end
  end
  -- A rule between the tabs and the list.
  p.rule = p:CreateTexture(nil, "BORDER")
  p.rule:SetTexture(flat)
  p.rule:SetHeight(1)
  p.rule:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -(R.tabTop + R.tabHeight + R.listGap / 2 - 1))
  p.rule:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, -(R.tabTop + R.tabHeight + R.listGap / 2 - 1))
  p.rule:SetVertexColor(R.gold[1], R.gold[2], R.gold[3], 0.35)
  -- Pages of a long list, above Cancel.
  p.pager = {}
  for n = 1, 2 do
    local step = n == 1 and -1 or 1
    local b = R.BoxButton(p, 56, n == 1 and "<" or ">", function()
      R.OpenPicker(R.pickSlot, R.pickTab, (R.pickPage or 1) + step)
    end)
    b:SetPoint("BOTTOM", p, "BOTTOM", step * 70, R.pickPad + R.pickButton + 8)
    p.pager[n] = b
  end
  p.pageText = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  p.pageText:SetPoint("CENTER", p.pager[1], "CENTER", 70, 0)
  -- Leaves the list without changing the segment.
  p.cancel = R.BoxButton(p, 150, R.Text("RADIAL_CANCEL"), function() R.ClosePicker() end)
  p.cancel:SetPoint("BOTTOM", p, "BOTTOM", 0, R.pickPad)
  if U.mobile then
    -- Mobile: one list that scrolls with the finger (mobile/scroll.lua), no
    -- pages. The clip is a ScrollFrame whose own offset stays 0; the inner
    -- `body` is re-anchored (R.PickScrollTo). The clip may not stop taps, so
    -- tabs and Cancel sit above the rows and rows out of view are hidden.
    p.clip = CreateFrame("ScrollFrame", nil, p)
    p.child = CreateFrame("Frame", nil, p.clip)
    p.clip:SetScrollChild(p.child)
    p.body = CreateFrame("Frame", nil, p.child)
    local over = p:GetFrameLevel() + 20
    p.cancel:SetFrameLevel(over)
    for n = 1, table.getn(p.tabs) do p.tabs[n]:SetFrameLevel(over) end
    p:SetScript("OnUpdate", R.StepPicker)
  end
  p:Hide()
  R.picker = p
  return p
end

R.pickTabs = { "menus", "items", "actions", "forms" }
-- Tab strip: shared tab tokens where the media layer has them (M.tab).
R.tabTop, R.tabGap = 36, 3
R.titleTop, R.listGap = 14, 14  -- title from the top; tabs to the list
R.tabHeight = U.media and U.media.tab and U.media.tab.height or 29
R.tabPad = U.media and U.media.tab and U.media.tab.padding or 10
R.tabFill = U.media and U.media.tab and U.media.tab.background or { 0.03, 0.03, 0.03, 0.82 }
R.tabEdge = { 0.4, 0.4, 0.4, 1 }
R.tabActive = U.media and U.media.color and U.media.color.accent or R.gold
R.tabIdle = U.media and U.media.tab and U.media.tab.inactiveTextColor or { 0.6, 0.6, 0.6, 0.9 }

-- Mobile: the Quick Menu's tab colours, white on the gold, grey off it.
R.pillCap = 108 / 366   -- each pointed end's share of the gold art (qa.tabCap)
R.tabIdleMobile = { 0.62, 0.6, 0.55, 1 }

function R.PaintTab(b)
  local c
  if U.mobile then
    c = b.active and R.white or R.tabIdleMobile
  else
    c = b.active and R.tabActive or R.tabIdle
  end
  b.text:SetTextColor(c[1], c[2], c[3], c[4] or 1)
end

-- The shown tabs, each sized to its label, centred as one row. Mobile: all
-- as wide as the longest, on the Quick Menu's track, the gold under the
-- chosen one.
function R.PlaceTabs(p, shown)
  if U.mobile and p.track then return R.PlaceTabsMobile(p, shown) end
  local widths, total = {}, 0
  local n
  for n = 1, table.getn(shown) do
    local ok, w = pcall(shown[n].text.GetStringWidth, shown[n].text)
    w = (ok and tonumber(w) or 60) + R.tabPad * 2
    widths[n] = w
    total = total + w + (n > 1 and R.tabGap or 0)
  end
  local x = (R.pickWidth - total) / 2
  for n = 1, table.getn(shown) do
    local b = shown[n]
    b:SetWidth(widths[n])
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", p, "TOPLEFT", x, -R.tabTop)
    x = x + widths[n] + R.tabGap
  end
end
function R.PlaceTabsMobile(p, shown)
  local count = table.getn(shown)
  local n
  if count == 0 then
    p.track:Hide()
    for n = 1, 3 do p.pill[n]:Hide() end
    R.pickAnim, p.pillLeft = nil, nil
    return
  end
  local widest = 0
  for n = 1, count do
    local ok, w = pcall(shown[n].text.GetStringWidth, shown[n].text)
    w = ok and tonumber(w) or 60
    if w > widest then widest = w end
  end
  local each = widest + R.tabPad * 3
  if each * count > R.pickWidth - 28 then each = (R.pickWidth - 28) / count end
  local x = (R.pickWidth - each * count) / 2
  local y = -R.tabTop
  p.track:ClearAllPoints()
  p.track:SetPoint("TOPLEFT", p, "TOPLEFT", x - 6, y - 2)
  p.track:SetWidth(each * count + 12)
  p.track:SetHeight(R.tabHeight - 2)
  p.track:Show()
  p.tabShown, p.tabEach = shown, each
  local active
  for n = 1, count do
    local b = shown[n]
    b:SetWidth(each)
    b.tabX = x + (n - 1) * each
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", p, "TOPLEFT", b.tabX, y)
    if b.active then active = n end
  end
  if not active then
    for n = 1, 3 do p.pill[n]:Hide() end
    R.pickAnim, p.pillLeft = nil, nil
    return
  end
  for n = 1, 3 do p.pill[n]:Show() end
  local toLeft = x + (active - 1) * each - 2
  local toRight = toLeft + each + 4
  -- Slides as the Quick Menu's gold (qa.SetTab) when the picker is drawn.
  if p:IsShown() and p.pillLeft and math.abs(p.pillLeft - toLeft) > 0.5 then
    R.pickAnim = { left = p.pillLeft, right = p.pillRight, toLeft = toLeft,
      toRight = toRight, start = GetTime() }
  else
    R.pickAnim = nil
    R.PlacePill(p, toLeft, toRight)
  end
end

-- The gold between `left` and `right`: stretched (and a little thinner) on
-- the way, three slices keeping the pointed ends; each label whitens as the
-- gold passes under it (mobile/quickactions.lua, qa.PlaceTab).
R.pillTime, R.pillSquash = 0.24, 4

function R.PlacePill(p, left, right)
  p.pillLeft, p.pillRight = left, right
  local each = p.tabEach or 1
  local w = right - left
  local stretch = math.min(1, math.max(0, (w - each - 4) / each))
  local squash = stretch * R.pillSquash
  local full = R.tabHeight + 4
  local h = full - squash
  local cap = full * 54 / 80
  local y = -R.tabTop + 2 - squash / 2
  local pill = p.pill
  local n
  for n = 1, 3 do
    pill[n]:ClearAllPoints()
    pill[n]:SetHeight(h)
  end
  pill[1]:SetPoint("TOPLEFT", p, "TOPLEFT", left, y)
  pill[1]:SetWidth(cap)
  pill[3]:SetPoint("TOPLEFT", p, "TOPLEFT", left + w - cap, y)
  pill[3]:SetWidth(cap)
  pill[2]:SetPoint("TOPLEFT", p, "TOPLEFT", left + cap, y)
  pill[2]:SetWidth(math.max(1, w - 2 * cap))
  local centre = (left + right) / 2
  local grey, white = R.tabIdleMobile, R.white
  local shown = p.tabShown or {}
  for n = 1, table.getn(shown) do
    local b = shown[n]
    local near = 1 - math.abs(centre - b.tabX - each / 2) / each
    near = math.min(1, math.max(0, near))
    b.text:SetTextColor(grey[1] + (white[1] - grey[1]) * near,
      grey[2] + (white[2] - grey[2]) * near,
      grey[3] + (white[3] - grey[3]) * near)
  end
end

-- Ease-out for the front edge, a later ease-in-out for the back one
-- (qa.StepTab). GetTime-based: the client passes no reliable elapsed.
function R.StepPill()
  local a, p = R.pickAnim, R.picker
  if not a or not p then return end
  local t0 = (GetTime() - a.start) / R.pillTime
  if t0 >= 1 then
    R.pickAnim = nil
    R.PlacePill(p, a.toLeft, a.toRight)
    return
  end
  local q = 1 - math.min(1, t0 / 0.7)
  local lead = 1 - q * q * q
  local t = math.max(0, (t0 - 0.15) / 0.85)
  local trail = 4 * t * t * t
  if t >= 0.5 then
    local r = 2 - 2 * t
    trail = 1 - r * r * r / 2
  end
  local kl, kr = lead, trail
  if a.toLeft >= a.left then kl, kr = trail, lead end
  R.PlacePill(p, a.left + (a.toLeft - a.left) * kl, a.right + (a.toRight - a.right) * kr)
end

-- Mobile picker, every frame while drawn: the gold's slide and the list's
-- finger scrolling.
function R.StepPicker()
  pcall(R.StepPill)
  local p = R.picker
  if not p or not p.clip then return end
  if not R.pickScroller then
    local SC = UnrealUIMobile and UnrealUIMobile.scroll
    if not SC then return end
    R.pickScroller = SC.New({
      over = function(x, y) return SC.Over(p.clip, x, y) end,
      pixels = function() return p.clip:GetEffectiveScale() end,
      get = function() return R.pickOffset or 0 end,
      set = R.PickScrollTo,
    })
  end
  pcall(R.pickScroller.Step, R.pickScroller)
end

R.pickViewRows = 3.5  -- mobile list height in rows: the half row shows it scrolls

function R.PickView()
  return R.pickViewRows * R.pickCell[2]
end

-- `offset` in picker units, kept inside the list; rows out of view hidden.
function R.PickScrollTo(offset)
  local p = R.picker
  if not p or not p.body then return end
  local view, h = R.PickView(), R.pickCell[2]
  local range = math.max(0, (R.pickContent or 0) - view)
  R.pickOffset = math.max(0, math.min(range, tonumber(offset) or 0))
  p.body:ClearAllPoints()
  p.body:SetPoint("TOPLEFT", p.child, "TOPLEFT", 0, R.pickOffset)
  local n
  for n = 1, R.pickCount or 0 do
    local b = p.cells[n]
    local y = (b.row or 0) * h - R.pickOffset
    if y + h <= 0 or y >= view then b:Hide() else b:Show() end
  end
end

-- Where the list starts under the header.
function R.ListTop(tabs)
  return tabs and (R.tabTop + R.tabHeight + R.listGap) or 40
end

R.pickTabText = { menus = "RADIAL_TAB_MENUS", items = "RADIAL_TAB_ITEMS",
  actions = "RADIAL_TAB_ACTIONS", forms = "RADIAL_TAB_FORMS" }
R.pickRows = 4        -- rows per page (12 a page with three columns)
R.pickTop = 250       -- picker top above the disc's centre (desktop)
R.pickButton = 30     -- pager and Cancel height
R.pickPad = 14        -- Cancel above the picker's bottom
-- Mobile: the picker drawn large and centred on the screen, its height
-- `pickFill` of the screen (fingers, not a pointer).
R.pickFill = 0.9

-- The picker's height for `rows` rows, from the top of the list down.
function R.PickerHeight(top, rows, paged)
  return top + rows * R.pickCell[2] + 6 + (paged and (R.pickButton + 8) or 0)
    + R.pickButton + R.pickPad
end

-- Desktop: over the wheel, its top under the page dots. Mobile: centred on
-- the screen and scaled so its full height fills R.pickFill of it.
function R.PlacePicker(p)
  p:ClearAllPoints()
  if not U.mobile then
    p:SetScale(1)
    p:SetPoint("TOP", R.root, "CENTER", 0, R.discY + R.pickTop)
    return
  end
  local h = tonumber(UIParent:GetHeight()) or 768
  local w = tonumber(UIParent:GetWidth()) or 1024
  local root = R.baseScale or tonumber(R.root:GetScale()) or 1
  if root <= 0 then root = 1 end
  local full = R.PickerHeight(R.ListTop(true), R.pickViewRows, false)
  local scale = h * R.pickFill / (full * root)
  local wide = w * 0.95 / (R.pickWidth * root)
  if scale > wide then scale = wide end
  if scale < 1 then scale = 1 end
  p:SetScale(scale)
  p:SetPoint("TOP", UIParent, "TOP", 0, -h * (1 - R.pickFill) / 2 / (root * scale))
end

-- The tab a key belongs to.
function R.TabOf(key)
  if type(key) ~= "string" then return "menus" end
  if string.find(key, "^item:") then return "items" end
  if string.find(key, "^action:") then return "actions" end
  if string.find(key, "^form:") then return "forms" end
  return "menus"
end

function R.Choices(tab)
  if tab == "items" then return R.ItemChoices() end
  if tab == "actions" then return R.ActionChoices() end
  if tab == "forms" then return R.FormChoices() end
  return R.Pool()
end

-- A picker cell's icon: the segment's own texture, else its family's.
function R.PaintPickIcon(b, def)
  local texture = R.Field(def, "texture")
  if type(texture) == "string" then
    b.icon:SetTexture(texture)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.icon:SetWidth(34)
    b.icon:SetHeight(34)
  else
    R.PaintFamily(b.icon, def.family, 38)
  end
end

function R.PickerCell(n)
  local p = R.picker
  if p.cells[n] then return p.cells[n] end
  local b = CreateFrame("Button", nil, p.body or p)
  b:SetWidth(R.pickCell[1] - 6)
  b:SetHeight(R.pickCell[2] - 6)
  b:RegisterForClicks("LeftButtonUp")
  -- Each choice is a button of its own (user request 2026-12-09).
  b.box = R.Box(b)
  local hot = b:CreateTexture(nil, "ARTWORK")
  hot:SetAllPoints(b)
  hot:SetTexture(R.flat)
  hot:SetVertexColor(1, 1, 1, 0.08)
  hot:Hide()
  b.hot = hot
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOP", b, "TOP", 0, -5)
  b.icon:SetTexture(art.path .. art.icons.file)
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  b.text:SetWidth(R.pickCell[1] - 12)
  b.text:SetHeight(42)
  b.text:SetPoint("BOTTOM", b, "BOTTOM", 0, 2)
  b.text:SetJustifyH("CENTER")
  b.text:SetJustifyV("MIDDLE")
  b:SetScript("OnEnter", function() hot:Show() end)
  b:SetScript("OnLeave", function() hot:Hide() end)
  b:SetScript("OnClick", function()
    -- A tap ending a drag or catching a glide only stops the list.
    if R.pickScroller and R.pickScroller:TapBlocked() then return end
    R.Choose(b.key)
  end)
  p.cells[n] = b
  return b
end

-- The list of what can go in the slot, the current one in white. On the
-- main pages, tabs choose menus, bag items, action bar slots or forms; the
-- long lists come in pages.
function R.OpenPicker(slot, tab, page)
  if not slot then return end
  local p = R.BuildPicker()
  R.pickSlot = slot
  local current = R.sub and R.EmoteKeyAt(slot) or R.KeyAt(R.page, slot)
  local tabs = not R.sub
  if tabs then
    tab = tab or R.TabOf(current)
    if tab == "forms" and R.FormCount() == 0 then tab = "menus" end
  else
    tab = nil
  end
  R.pickTab = tab
  local page_arg = page
  local pool = R.sub and R.emoteKeys or R.Choices(tab)
  local list = { false }
  local n
  for n = 1, table.getn(pool) do table.insert(list, pool[n]) end
  -- Three columns, so item and spell names have room (two lines); four for
  -- the short emote names.
  local cols = R.sub and 4 or 3
  local scrolls = p.body and true or false
  local perPage = scrolls and table.getn(list)
    or (tabs and cols * R.pickRows or table.getn(list))
  local pages = math.max(1, math.ceil(table.getn(list) / perPage))
  page = tonumber(page)
  if not page then
    -- The page that holds the current key.
    page = 1
    for n = 1, table.getn(list) do
      if list[n] == current then page = math.floor((n - 1) / perPage) + 1 end
    end
  end
  if page < 1 then page = pages elseif page > pages then page = 1 end
  R.pickPage = page
  local first = (page - 1) * perPage + 1
  local last = math.min(table.getn(list), first + perPage - 1)
  local top = R.ListTop(tabs)
  local currentRow = 0
  local w, h = math.floor((R.pickWidth - 10) / cols), R.pickCell[2]
  local left = (R.pickWidth - cols * w) / 2 + 2
  local shown = 0
  for n = first, last do
    local key = list[n]
    shown = shown + 1
    local b = R.PickerCell(shown)
    b.key = key
    b:SetWidth(w - 6)
    b.text:SetWidth(w - 12)
    local col, row = math.mod(shown - 1, cols), math.floor((shown - 1) / cols)
    b:ClearAllPoints()
    b.row = row
    if scrolls then
      b:SetPoint("TOPLEFT", p.body, "TOPLEFT", left + col * w, -row * h)
    else
      b:SetPoint("TOPLEFT", p, "TOPLEFT", left + col * w, -top - row * h)
    end
    local def = key and (R.sub and R.EmoteDefs()[key] or R.Def(key))
    if def then
      R.PaintPickIcon(b, def)
      b.icon:Show()
      b.text:SetText(R.Label(def))
    else
      b.icon:Hide()
      b.text:SetText(R.Text("RADIAL_EMPTY"))
    end
    -- The segment there now: white name, accent outline.
    local on = key == current or (not key and not current)
    if on then currentRow = row end
    local color = on and R.white or R.gold
    b.text:SetTextColor(color[1], color[2], color[3])
    R.PaintBox(b.box, R.tabFill, on and R.tabActive or R.tabEdge)
    b.hot:Hide()
    b:Show()
  end
  for n = shown + 1, table.getn(p.cells) do p.cells[n]:Hide() end
  local shownTabs = {}
  for n = 1, table.getn(p.tabs) do
    local b = p.tabs[n]
    local mine = R.pickTabs[n]
    if tabs and (mine ~= "forms" or R.FormCount() > 0) then
      b.active = mine == tab
      R.PaintTab(b)
      b:Show()
      table.insert(shownTabs, b)
    else
      b:Hide()
    end
  end
  R.PlaceTabs(p, shownTabs)
  if tabs then p.rule:Show() else p.rule:Hide() end
  local paged = pages > 1
  for n = 1, 2 do
    if paged then p.pager[n]:Show() else p.pager[n]:Hide() end
  end
  if paged then
    p.pageText:SetText(page .. " / " .. pages)
    p.pageText:Show()
  else
    p.pageText:Hide()
  end
  local rows = math.max(1, math.ceil(shown / cols))
  if scrolls then
    local view = R.PickView()
    p.clip:ClearAllPoints()
    p.clip:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -top)
    p.clip:SetWidth(R.pickWidth)
    p.clip:SetHeight(view)
    p.child:SetWidth(R.pickWidth)
    p.child:SetHeight(view)
    p.body:SetWidth(R.pickWidth)
    p.body:SetHeight(math.max(view, rows * h))
    R.pickCount, R.pickContent = shown, rows * h
    if R.pickScroller then R.pickScroller:Stop() end
    -- Opening: the current segment's row in view; a new tab: the top.
    local offset = 0
    if not tonumber(page_arg) then offset = currentRow * h - (view - h) / 2 end
    R.PickScrollTo(offset)
    p:SetHeight(R.PickerHeight(top, R.pickViewRows, false))
  else
    p:SetHeight(R.PickerHeight(top, rows, paged))
  end
  p.title:SetText(R.Text("RADIAL_PICK"))
  R.PlacePicker(p)
  p:Show()
end

-- The wheel itself, with a "+" on every free slot of all three pages.
function R.Customize(keepSub)
  if not R.IsOpen() and not R.Open() then return false end
  if not keepSub then R.sub = nil end
  R.focus, R.hover = nil, nil
  R.customizing = true
  R.ClosePicker()
  R.Layout()
  return true
end

function R.EndCustomize()
  R.customizing = nil
  R.ClosePicker()
  R.Layout()
end

-- Building ------------------------------------------------------------------

function R.Segment(slot)
  local angle = R.Angle(slot)
  local cx, cy = R.radius * math.cos(angle), R.radius * math.sin(angle)
  local root = R.root
  local seg = {}

  local btn = CreateFrame("Button", nil, root)
  btn:SetWidth(R.hit)
  btn:SetHeight(R.hit)
  btn:SetPoint("CENTER", root, "CENTER", cx, cy + R.discY)
  btn:EnableMouse(true)
  btn:RegisterForClicks("LeftButtonUp")
  btn:SetScript("OnEnter", function() R.SetHover(slot) end)
  btn:SetScript("OnLeave", function()
    if R.hover == slot then R.SetHover(nil) end
  end)
  btn:SetScript("OnClick", function() R.Trigger(slot) end)
  seg.btn = btn

  local icon = btn:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("CENTER", btn, "CENTER", -(R.radius - R.iconRadius) * math.cos(angle),
    -(R.radius - R.iconRadius) * math.sin(angle))
  icon:SetTexture(art.path .. art.icons.file)
  seg.icon = icon

  -- An item's stack count, at the icon's corner.
  local count = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  count:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -1, 2)
  count:Hide()
  seg.count = count

  -- Cooldown: a radial wipe over the icon and the time left (R.PaintCooldown).
  local cd = CreateFrame("Frame", nil, btn)
  cd:SetWidth(R.itemBox)
  cd:SetHeight(R.itemBox)
  cd:SetPoint("CENTER", icon, "CENTER", 0, 0)
  local cdText = cd:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  cdText:SetPoint("CENTER", cd, "CENTER", 0, 0)
  cdText:Hide()
  seg.cd, seg.cdText = cd, cdText

  local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  label:SetWidth(R.labelWidth)
  label:SetHeight(40)
  label:SetPoint("CENTER", icon, "CENTER", R.labelAt[slot][1], R.labelAt[slot][2])
  label:SetJustifyH("CENTER")
  label:SetJustifyV("MIDDLE")
  seg.label = label

  local off = root:CreateTexture(nil, "BORDER")
  off:SetWidth(R.wedge)
  off:SetHeight(R.wedge)
  off:SetPoint("CENTER", root, "CENTER", cx, cy + R.discY)
  off:SetTexture(art.path .. art.segments.file)
  off:SetTexCoord(R.CellCoords(art.segments, R.slots + slot - 1))
  off:Hide()
  seg.off = off

  seg.x, seg.y = cx, cy
  R.seg[slot] = seg
end

function R.Build()
  if R.root then return true end

  local dim = CreateFrame("Button", nil, UIParent)
  dim:SetFrameStrata("FULLSCREEN_DIALOG")
  dim:SetAllPoints(UIParent)
  dim:EnableMouse(true)
  dim:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  local shade = dim:CreateTexture(nil, "BACKGROUND")
  shade:SetAllPoints(dim)
  shade:SetTexture("Interface\\Buttons\\WHITE8X8")
  shade:SetVertexColor(0, 0, 0, R.dim)
  dim:SetScript("OnClick", function() R.Close() end)
  dim:Hide()
  R.shade = dim

  -- The wheel hangs on an unscaled point (R.Place), so the opening's scale
  -- spring never moves its centre, wherever it opens.
  local anchor = CreateFrame("Frame", nil, UIParent)
  anchor:SetWidth(1)
  anchor:SetHeight(1)
  anchor:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  R.anchor = anchor

  local root = CreateFrame("Frame", "UnrealUIRadial", UIParent)
  root:SetFrameStrata("FULLSCREEN_DIALOG")
  root:SetWidth(R.width)
  root:SetHeight(R.height)
  root:SetPoint("CENTER", anchor, "CENTER", 0, 0)
  root:EnableMouse(true)
  root:EnableMouseWheel(true)
  root:Hide()
  R.root = root

  local wheel = art.wheel
  local disc = root:CreateTexture(nil, "BACKGROUND")
  disc:SetWidth(wheel.rects.disc[3])
  disc:SetHeight(wheel.rects.disc[4])
  disc:SetPoint("CENTER", root, "CENTER", 0, R.discY)
  R.Sheet(root, disc, wheel, wheel.rects.disc)

  R.disc = disc

  R.light = root:CreateTexture(nil, "BORDER")
  R.light:SetWidth(R.wedge)
  R.light:SetHeight(R.wedge)
  R.light:SetTexture(art.path .. art.segments.file)
  R.light:Hide()

  local header = root:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  header:SetPoint("BOTTOM", root, "TOP", 0, 25)
  header:SetTextColor(R.white[1], R.white[2], R.white[3])
  R.header = header

  local plate = root:CreateTexture(nil, "BORDER")
  plate:SetWidth(wheel.rects.top[3])
  plate:SetHeight(wheel.rects.top[4])
  plate:SetPoint("TOP", header, "BOTTOM", 0, 4)
  R.Sheet(root, plate, wheel, wheel.rects.top)
  R.plate = plate

  R.dots = {}
  local n
  for n = 1, 3 do
    local dot = root:CreateTexture(nil, "OVERLAY")
    dot:SetWidth(15)
    dot:SetHeight(15)
    dot:SetTexture(art.path .. wheel.file)
    R.dots[n] = dot
  end

  if U.mobile then R.BuildSwipe(root, header) end

  R.turn = {}
  for n = 1, 2 do
    local dir = n == 1 and -1 or 1
    local b = CreateFrame("Button", nil, root)
    b:SetWidth(44)
    b:SetHeight(30)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", function() R.Turn(dir) end)
    if U.mobile then b:EnableMouse(false) end
    local text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.text = text
    R.turn[n] = b
  end

  local context = root:CreateTexture(nil, "BORDER")
  context:SetWidth(wheel.rects.bottom[3])
  context:SetHeight(wheel.rects.bottom[4])
  context:SetPoint("CENTER", root, "BOTTOM", 0, -10)
  R.Sheet(root, context, wheel, wheel.rects.bottom)
  R.contextArt = context

  R.context = {}
  for n = 1, 3 do
    local b = CreateFrame("Button", nil, root)
    b:SetWidth(240)
    b:SetHeight(36)
    b:SetPoint("CENTER", context, "CENTER", 0, 40 - (n - 1) * 40)
    b:RegisterForClicks("LeftButtonUp")
    local text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.text = text
    local which = n
    b:SetScript("OnClick", function() R.Context(which) end)
    b:SetScript("OnEnter", function()
      text:SetTextColor(R.white[1], R.white[2], R.white[3])
    end)
    b:SetScript("OnLeave", function()
      text:SetTextColor(R.gold[1], R.gold[2], R.gold[3])
    end)
    if U.mobile then R.ContextPlate(b) end
    R.context[n] = b
  end

  for n = 1, R.slots do R.Segment(n) end

  -- Over the segments' middle: a tap there goes back, as the right stick's
  -- press cancels in Forever; with the "centre" option it repeats the last
  -- segment used, drawn there (OPie's CenterAction).
  local mid = CreateFrame("Button", nil, root)
  mid:SetWidth(R.centre)
  mid:SetHeight(R.centre)
  mid:SetPoint("CENTER", root, "CENTER", 0, R.discY)
  mid:RegisterForClicks("LeftButtonUp")
  mid:SetScript("OnClick", function() R.Hub() end)
  local hubIcon = mid:CreateTexture(nil, "ARTWORK")
  hubIcon:SetPoint("CENTER", mid, "CENTER", 0, 0)
  hubIcon:Hide()
  R.hub = { btn = mid, icon = hubIcon }

  -- Runs only while the wheel is shown (a child of the hidden root is idle).
  local mover = CreateFrame("Frame", nil, root)
  mover:SetScript("OnUpdate", function(a, b)
    if R.pressing then R.PressMove() end
    local dt = tonumber(b) or tonumber(arg1) or 0
    R.cdElapsed = (R.cdElapsed or 0) + dt
    if R.cdElapsed >= R.cdPeriod then
      R.cdElapsed = 0
      local n
      for n = 1, R.slots do
        if R.seg[n].cdShown or R.seg[n].cdStart then R.PaintCooldown(R.seg[n]) end
      end
    end
    if not R.animT then return end
    if dt > 0.05 then dt = 0.05 end
    R.animT = R.animT + dt
    if not R.AnimStep(R.animT) then R.animT = nil end
  end)

  root:SetScript("OnShow", function() R.shade:Show() end)
  root:SetScript("OnHide", function()
    R.shade:Hide()
    R.sub, R.hover, R.focus, R.notice = nil, nil, nil, nil
    R.customizing, R.animT, R.pressing = nil, nil, nil
    R.ClosePicker()
    R.Tip(nil)
    if R.onClose then pcall(R.onClose) end
  end)
  root:SetScript("OnMouseWheel", function(a, b)
    local delta = tonumber(b) or tonumber(arg1) or 0
    if delta > 0 then R.Turn(-1) elseif delta < 0 then R.Turn(1) end
  end)
  root:SetScript("OnUpdate", function(a, b)
    R.elapsed = R.elapsed + (tonumber(b) or tonumber(arg1) or 0)
    if R.elapsed < R.period then return end
    local step = R.elapsed
    R.elapsed = 0
    if R.notice then
      R.noticeLeft = R.noticeLeft - step
      if R.noticeLeft <= 0 then
        R.notice = nil
        R.PaintHeader()
      end
    end
    R.Refresh()
  end)

  local special = U.G("UISpecialFrames")
  if type(special) == "table" then table.insert(special, "UnrealUIRadial") end
  return true
end

-- Swiping the page dots (mobile) -----------------------------------------------

-- A moving touch sends no mouse event to any frame: the finger is read from
-- the cursor, which follows it (.claude-shared/mobile-client.md).
function R.CursorX()
  local get = U.G("GetCursorPosition")
  if type(get) ~= "function" then return nil end
  local ok, x = pcall(get)
  x = ok and tonumber(x) or nil
  if not x then return nil end
  local scale = tonumber(UIParent:GetEffectiveScale()) or 1
  if scale <= 0 then scale = 1 end
  return x / scale
end

-- One touch on the strip under the title does one thing: a swipe left shows
-- the next page, right the previous (once, until the finger lifts); a tap on
-- its left half goes back, on its right half forward. The arrows and the dots
-- take no touch of their own here, or a swipe over them would turn twice.
function R.BuildSwipe(root, header)
  local zone = CreateFrame("Button", nil, root)
  zone:SetWidth(300)
  zone:SetHeight(60)
  zone:SetPoint("TOP", header, "BOTTOM", 0, -2)
  zone:EnableMouse(true)
  zone:RegisterForClicks("LeftButtonUp")
  zone:SetScript("OnMouseDown", function()
    -- The origin is read on the next frame: the cursor may not have reached
    -- the finger yet.
    R.swipeX, R.swipeArmed, R.swiped = nil, true, false
    R.swipeLeft = R.swipeTime
  end)
  zone:SetScript("OnMouseUp", function() R.swipeArmed = false end)
  zone:SetScript("OnHide", function() R.swipeArmed, R.swipeX = false, nil end)
  zone:SetScript("OnClick", function()
    R.swipeArmed = false
    if R.swiped then
      R.swiped = false
      return
    end
    -- A tap: left of the strip's middle goes back, right of it forward.
    local x = R.CursorX()
    local centre = zone:GetCenter()
    local scale = tonumber(zone:GetEffectiveScale()) or 1
    local ui = tonumber(UIParent:GetEffectiveScale()) or 1
    centre = tonumber(centre)
    if not x or not centre or ui <= 0 then return end
    R.Turn(x < centre * scale / ui and -1 or 1)
  end)
  zone:SetScript("OnUpdate", function(a, b)
    if not R.swipeArmed then return end
    R.swipeLeft = R.swipeLeft - (tonumber(b) or tonumber(arg1) or 0)
    if R.swipeLeft <= 0 then
      R.swipeArmed = false
      return
    end
    local x = R.CursorX()
    if not x then return end
    if not R.swipeX then
      R.swipeX = x
      return
    end
    local dx = x - R.swipeX
    if dx <= -R.swipeStep or dx >= R.swipeStep then
      R.swiped, R.swipeArmed = true, false
      R.Turn(dx < 0 and 1 or -1)
    end
  end)
  zone:Hide()
  R.swipe = zone
end

-- Mobile: a context action is drawn on the Quick Menu's button plate (a 2:1
-- art with round corners), cut in three so the ends keep their shape when it
-- is stretched wide; the pressed state is the gold plate.
function R.ContextPlate(b, width, height)
  local path = R.mobileArt .. "quick-drawer-button"
  local cap = 0.13      -- share of the art's width kept as each end
  height = height or 30
  local capWidth = height * 2 * cap * 256 / 256 -- the art is twice as wide as tall
  local parts = {}
  local n
  for n = 1, 3 do
    local t = b:CreateTexture(nil, "BACKGROUND")
    t:SetHeight(height)
    t:SetTexture(path)
    parts[n] = t
  end
  parts[1]:SetWidth(capWidth)
  parts[1]:SetPoint("LEFT", b, "LEFT", 0, 0)
  parts[1]:SetTexCoord(0, cap, 0, 1)
  parts[3]:SetWidth(capWidth)
  parts[3]:SetPoint("RIGHT", b, "RIGHT", 0, 0)
  parts[3]:SetTexCoord(1 - cap, 1, 0, 1)
  parts[2]:SetPoint("LEFT", parts[1], "RIGHT", 0, 0)
  parts[2]:SetPoint("RIGHT", parts[3], "LEFT", 0, 0)
  parts[2]:SetTexCoord(cap, 1 - cap, 0, 1)
  local function Paint(selected)
    for n = 1, 3 do parts[n]:SetTexture(selected and (path .. "-selected") or path) end
  end
  b:SetHeight(height)
  b:SetWidth(width or 230)
  b:SetScript("OnMouseDown", function() Paint(true) end)
  b:SetScript("OnMouseUp", function() Paint(false) end)
  b:SetScript("OnHide", function() Paint(false) end)
end

-- Opening animation -----------------------------------------------------------

local function Clamp01(v)
  if v < 0 then return 0 elseif v > 1 then return 1 end
  return v
end

-- 0..1 of a move that starts at `start` and takes `dur` seconds.
local function Phase(t, start, dur)
  return Clamp01((t - start) / dur)
end

local function OutCubic(k)
  return 1 - (1 - k) ^ 3
end

-- Overshoots a little, then settles.
local function OutBack(k)
  local c1 = 1.70158
  return 1 + (c1 + 1) * (k - 1) ^ 3 + c1 * (k - 1) ^ 2
end

-- Everything that fades in alone, with when it starts and how long it takes.
function R.AnimParts()
  if R.animParts then return R.animParts end
  local list = {
    { R.disc, 0.05, 0.3 },
    { R.header, 0.12, 0.3 },
    { R.plate, 0.12, 0.3 },
    { R.contextArt, 0.6, 0.3 },
    { R.context[1], 0.66, 0.25 },
    { R.context[2], 0.72, 0.25 },
    { R.context[3], 0.78, 0.25 },
    { R.turn[1], 0.55, 0.25 },
    { R.turn[2], 0.55, 0.25 },
  }
  local n
  for n = 1, table.getn(R.dots) do table.insert(list, { R.dots[n], 0.5 + n * 0.04, 0.25 }) end
  R.animParts = list
  return list
end

-- A segment at rest is centred on its place; scaled, its offset is divided by
-- its own scale so the centre stays where it was.
function R.AnimSegment(slot, k)
  local seg = R.seg[slot]
  local scale = 0.35 + 0.65 * OutBack(k)
  if scale < 0.05 then scale = 0.05 end
  seg.btn:SetScale(scale)
  seg.btn:SetAlpha(OutCubic(k))
  seg.btn:ClearAllPoints()
  seg.btn:SetPoint("CENTER", R.root, "CENTER", seg.x / scale, (seg.y + R.discY) / scale)
  -- Slides out from the hub as it grows.
  local pull = (1 - OutCubic(k)) * R.animSlide + (R.radius - R.iconRadius)
  local angle = R.Angle(slot)
  seg.icon:ClearAllPoints()
  seg.icon:SetPoint("CENTER", seg.btn, "CENTER", -pull * math.cos(angle) / scale,
    -pull * math.sin(angle) / scale)
end

-- The wheel's look `t` seconds after it opened; true while it is still moving.
function R.AnimStep(t)
  local root = R.root
  t = t / R.animLength
  local done = t >= R.animTime
  local n
  if done then t = R.animTime end
  root:SetAlpha(1)
  root:SetScale((R.baseScale or 1) *
    (R.animFrom + (1 - R.animFrom) * OutBack(Phase(t, 0, R.animSpring))))
  R.shade:SetAlpha(Phase(t, 0, 0.25))
  local parts = R.AnimParts()
  for n = 1, table.getn(parts) do
    local part = parts[n]
    if part[1] then part[1]:SetAlpha(done and 1 or OutCubic(Phase(t, part[2], part[3]))) end
  end
  for n = 1, R.slots do
    R.AnimSegment(n, done and 1 or Phase(t, R.animFirst + (n - 1) * R.animStagger, R.animSegment))
  end
  return not done
end

function R.AnimStart()
  R.animT = 0
  R.AnimStep(0)
end

-- State ---------------------------------------------------------------------

-- A controller drives the wheel: its focus shows and button hints appear.
-- The client's file points this at its own detection.
function R.Pad()
  return false
end

function R.IsOpen()
  return R.root and Truthy(R.root:IsShown()) or false
end

function R.Scale()
  local screen = tonumber(UIParent:GetHeight()) or 768
  local scale = screen * R.fill / (R.top + R.bottom) * R.UserScale()
  if scale < 0.4 then scale = 0.4 elseif scale > 2.5 then scale = 2.5 end
  R.baseScale = scale
  R.root:SetScale(scale)
end

function R.Within(value, low, high)
  if low > high then return (low + high) / 2 end
  if value < low then return low elseif value > high then return high end
  return value
end

-- Where the disc's centre goes, in UIParent units: under the pointer with
-- "atMouse" (desktop), kept whole on the screen; nil for the screen centre.
function R.MousePoint()
  if U.mobile or not R.Option("atMouse") then return nil end
  local get = U.G("GetCursorPosition")
  if type(get) ~= "function" then return nil end
  local ok, x, y = pcall(get)
  x, y = ok and tonumber(x), ok and tonumber(y)
  local okS, ui = pcall(UIParent.GetEffectiveScale, UIParent)
  ui = okS and tonumber(ui)
  local w, h = tonumber(UIParent:GetWidth()), tonumber(UIParent:GetHeight())
  if not x or not y or not ui or ui <= 0 or not w or not h then return nil end
  local scale = R.baseScale or 1
  x = R.Within(x / ui, R.width / 2 * scale, w - R.width / 2 * scale)
  y = R.Within(y / ui - R.discY * scale, R.bottom * scale, h - R.top * scale)
  return x, y
end

function R.Place()
  local anchor = R.anchor
  if not anchor then return end
  anchor:ClearAllPoints()
  local x, y = R.MousePoint()
  if x then
    anchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
  else
    anchor:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
end

function R.Layout()
  local slots = R.Slots(R.sub or R.page)
  R.items = slots
  R.PaintHeader()
  R.Refresh()
end

-- The title, or for a moment the reason a greyed-out segment did nothing.
-- Forever writes that reason to UIErrorsFrame; here the wheel's dim screen
-- and header sit over it, so the header carries it instead.
function R.PaintHeader()
  if not R.header then return end
  local color = R.notice and R.red or R.white
  local title = R.customizing and "RADIAL_CUSTOMIZE"
    or (R.sub and R.subTitle[R.sub] or "RADIAL_TITLE")
  R.header:SetText(R.notice or R.Text(title))
  R.header:SetTextColor(color[1], color[2], color[3])
end

function R.Notice(text)
  R.notice = text
  R.noticeLeft = R.noticeTime
  R.PaintHeader()
end

-- A segment's tooltip (entry.tooltip() -> U.ShowInfoTooltip rows) while it
-- is lit: under the pointer, or the controller's focus. Forever shows its
-- Game Menu segment's performance tooltip the same way.
function R.Tip(slot)
  local entry = slot and R.items[slot]
  local lines
  if entry and type(entry.tooltip) == "function" then
    local ok, value = pcall(entry.tooltip)
    if ok and type(value) == "table" and table.getn(value) > 0 then lines = value end
  end
  if lines and type(U.ShowInfoTooltip) == "function"
      and pcall(U.ShowInfoTooltip, R.seg[slot].btn, lines) then
    R.tipShown = true
    return
  end
  if R.tipShown then
    R.tipShown = nil
    if type(U.HideInfoTooltip) == "function" then pcall(U.HideInfoTooltip) end
  end
end

-- Rows for the Game Menu segment's tooltip: latency and frame rate, as
-- Forever's segment shows the performance bar's. GetNetStats (three values
-- here, latency last, 0 before any update) and GetFramerate:
-- DOCUMENTED_NOT_RUNTIME_VERIFIED; a reader that fails leaves its row out.
function R.PerfLines()
  local lines = { { R.Text("RADIAL_MENU") } }
  local net = U.G("GetNetStats")
  if type(net) == "function" then
    local ok, _, _, latency = pcall(net)
    latency = ok and tonumber(latency) or 0
    if latency > 0 then
      table.insert(lines, { R.Text("RADIAL_LATENCY"),
        right = string.format(R.Text("RADIAL_MS"), math.floor(latency + 0.5)) })
    end
  end
  local rate = U.G("GetFramerate")
  if type(rate) == "function" then
    local ok, fps = pcall(rate)
    fps = ok and tonumber(fps) or 0
    if fps > 0 then
      table.insert(lines, { R.Text("RADIAL_FRAMERATE"),
        right = string.format("%d", math.floor(fps + 0.5)) })
    end
  end
  return lines
end

function R.PlaceDots()
  local pages = R.Pages()
  local count = table.getn(pages)
  local show = count > 1 and not R.sub
  if R.swipe then
    if show then R.swipe:Show() else R.swipe:Hide() end
  end
  local n
  local wheel = art.wheel
  for n = 1, 3 do
    local dot = R.dots[n]
    local page = pages[n]
    if show and page then
      local on = page == R.page
      local rect = on and wheel.rects.dotOn or wheel.rects.dotOff
      dot:SetTexCoord(R.Coords(wheel, rect[1], rect[2], rect[3], rect[4]))
      dot:ClearAllPoints()
      dot:SetPoint("TOP", R.header, "BOTTOM", (n - (count + 1) / 2) * 20, -24)
      dot:Show()
    else
      dot:Hide()
    end
  end
  local pad = R.Pad()
  for n = 1, 2 do
    local b = R.turn[n]
    if show then
      b:ClearAllPoints()
      b:SetPoint("CENTER", R.header, "BOTTOM", (n == 1 and -1 or 1) * (count * 10 + 32), -31)
      b.text:SetText(pad and (n == 1 and "LB" or "RB") or (n == 1 and "<" or ">"))
      b:Show()
    else
      b:Hide()
    end
  end
end

function R.PaintContext()
  local pad = R.Pad()
  local top, middle, last = R.context[1], R.context[2], R.context[3]
  if R.customizing then
    top.text:SetText(R.Text("RADIAL_DONE"))
    middle.text:SetText(R.Text("RADIAL_RESET"))
    middle:Show()
    last:Hide()
  elseif R.sub then
    top.text:SetText((pad and "B  " or "") .. R.Text("RADIAL_TITLE"))
    middle.text:SetText(R.Text("RADIAL_CUSTOMIZE_BUTTON"))
    -- The quest items page shows what the bags hold: nothing to customize.
    if pad or R.sub ~= "emotes" then middle:Hide() else middle:Show() end
    last:Hide()
  else
    top.text:SetText((pad and "Y  " or "") .. R.Text("RADIAL_EMOTES"))
    middle.text:SetText((pad and "X  " or "") .. R.Text("RADIAL_SIT"))
    middle:Show()
    -- Pointing only: a controller has no way to choose a segment to change.
    last.text:SetText(R.Text("RADIAL_CUSTOMIZE_BUTTON"))
    if pad then last:Hide() else last:Show() end
  end
  top.text:SetTextColor(R.gold[1], R.gold[2], R.gold[3])
  middle.text:SetTextColor(R.gold[1], R.gold[2], R.gold[3])
  last.text:SetTextColor(R.gold[1], R.gold[2], R.gold[3])
end

-- A segment's icon: an item's own texture (entry.texture, a path or a
-- function giving one), else its family's cell on the radial icon sheet.
R.itemBox = 40
function R.PaintIcon(seg, entry, open)
  local texture = entry.texture
  if type(texture) == "function" then
    local ok, value = pcall(texture)
    texture = ok and value or nil
  end
  if texture then
    seg.icon:SetTexture(texture)
    seg.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    seg.icon:SetWidth(R.itemBox)
    seg.icon:SetHeight(R.itemBox)
    return
  end
  R.PaintFamily(seg.icon, entry.family, R.iconBox, open)
end

-- Draws every slot from R.items and its entry's state.
function R.Refresh()
  if not R.root then return end
  local slot
  for slot = 1, R.slots do
    local seg, entry = R.seg[slot], R.items[slot]
    seg.count:Hide()
    if entry and entry.placeholder then
      seg.icon:Hide()
      seg.label:SetText(R.Text(entry.label))
      seg.label:SetTextColor(R.grey[1], R.grey[2], R.grey[3])
      seg.off:Hide()
      seg.btn:Show()
      seg.enabled = true
    elseif entry then
      local open = not R.customizing and R.IsOpenEntry(entry)
      local enabled = R.customizing or R.Enabled(entry)
      seg.icon:Show()
      R.PaintIcon(seg, entry, open)
      local tint = enabled and R.white or R.grey
      seg.icon:SetVertexColor(tint[1], tint[2], tint[3])
      seg.label:SetText(R.Label(entry))
      local count = tonumber(R.Field(entry, "count"))
      if count and count > 1 then
        seg.count:SetText(count)
        seg.count:Show()
      else
        seg.count:Hide()
      end
      if R.customizing then
        seg.cdStart, seg.cdDur = nil, nil
      else
        seg.cdStart, seg.cdDur = R.Cooldown(entry)
      end
      -- An icon of its own cannot turn "down": an active form's name is white.
      local color = enabled and (open and entry.texture and R.white or R.gold) or R.grey
      seg.label:SetTextColor(color[1], color[2], color[3])
      if enabled then seg.off:Hide() else seg.off:Show() end
      seg.btn:Show()
      seg.enabled = enabled
    else
      seg.btn:Hide()
      seg.off:Hide()
      seg.cdStart, seg.cdDur = nil, nil
    end
    R.PaintCooldown(seg)
  end
  R.PaintHub()
  R.PlaceDots()
  R.PaintContext()
  R.Light()
end

-- (start, duration) of a segment's cooldown, or nil; the global cooldown
-- (1.5 s and under) is left out, as the pad bar does.
R.cdPeriod = 0.05
function R.Cooldown(entry)
  if type(entry.cooldown) ~= "function" then return nil end
  local ok, start, duration = pcall(entry.cooldown)
  start, duration = ok and tonumber(start), ok and tonumber(duration)
  if not start or not duration or start <= 0 or duration <= 1.5 then return nil end
  return start, duration
end

function R.PaintCooldown(seg)
  local left = seg.cdStart and type(U.CooldownRemaining) == "function"
    and U.CooldownRemaining(seg.cdStart, seg.cdDur)
  if not left or left <= 0 then
    if seg.cdShown then
      if seg.wipe then U.HideRadialWipe(seg.wipe) end
      seg.cdText:Hide()
      seg.cdShown = nil
    end
    if left then seg.cdStart, seg.cdDur = nil, nil end
    return
  end
  if not seg.wipe and type(U.CreateRadialWipe) == "function" then
    seg.wipe = U.CreateRadialWipe(seg.cd, { size = R.itemBox })
  end
  if seg.wipe then U.SetRadialWipeProgress(seg.wipe, (seg.cdDur - left) / seg.cdDur) end
  if type(U.FormatTimeShort) == "function" then
    seg.cdText:SetText((U.FormatTimeShort(left)))
    seg.cdText:Show()
  end
  seg.cdShown = true
end

-- The hub's icon: the last segment used, on the main pages only (on a
-- sub-page and while customizing the hub goes back).
function R.PaintHub()
  local hub = R.hub
  if not hub then return end
  local entry = not R.sub and not R.customizing and R.LastEntry() or nil
  R.hubEntry = entry
  if not entry then
    hub.icon:Hide()
    return
  end
  R.PaintIcon(hub, entry, false)
  local tint = R.Enabled(entry) and R.white or R.grey
  hub.icon:SetVertexColor(tint[1], tint[2], tint[3])
  hub.icon:Show()
end

-- The wedge under the pointer, or the controller's focus.
function R.Light()
  local slot = R.Pad() and R.focus or R.hover or R.focus
  local seg = slot and R.seg[slot]
  if not seg or not R.items[slot] then
    R.light:Hide()
    R.Tip(nil)
    return
  end
  R.light:ClearAllPoints()
  R.light:SetPoint("CENTER", R.root, "CENTER", seg.x, seg.y + R.discY)
  R.light:SetTexCoord(R.CellCoords(art.segments, slot - 1))
  local tint = seg.enabled and R.white or R.grey
  R.light:SetVertexColor(tint[1], tint[2], tint[3])
  R.light:Show()
  R.Tip(slot)
end

function R.SetHover(slot)
  R.hover = slot
  if R.root then R.Light() end
end

-- Actions -------------------------------------------------------------------

function R.Trigger(slot)
  local entry = R.items[slot]
  if not entry then return end
  if R.customizing then
    R.OpenPicker(slot)
    return
  end
  if R.Enabled(entry) then R.Remember(slot, entry) end
  R.Run(entry)
end

function R.Run(entry)
  if not R.Enabled(entry) then
    -- Forever's disabledMsg: why nothing happened; the wheel stays open.
    R.Notice(R.Text(entry.disabledText or "RADIAL_UNAVAILABLE"))
    return
  end
  -- A segment that opens another page of the wheel keeps it open.
  if entry.keepOpen then
    if type(entry.run) == "function" then pcall(entry.run) end
    return
  end
  -- Close first: the window the entry opens must not sit under the wheel.
  R.Close()
  if type(entry.run) == "function" then pcall(entry.run) end
end

-- The last segment used, for the hub: "seg:<key>" (a main page segment, or
-- an item / action / form one from any page) or "emote:<token>".
-- A segment that only opens a page is not kept.
function R.Remember(slot, entry)
  local config = R.Config()
  if not config or entry.keepOpen then return end
  local key
  if R.sub == "emotes" then
    key = R.EmoteKeyAt(slot)
    key = key and ("emote:" .. key)
  elseif entry.key then
    key = "seg:" .. entry.key
  elseif not R.sub then
    key = R.KeyAt(R.page, slot)
    key = key and ("seg:" .. key)
  end
  if key then config.last = key end
end

-- The remembered segment's definition, when the option is on and it can
-- still be shown here.
function R.LastEntry()
  if not R.Option("centre") then return nil end
  local last = R.Option("last")
  if type(last) ~= "string" then return nil end
  local _, _, kind, key = string.find(last, "^(%a+):(.+)$")
  if kind == "seg" then
    local entry = R.Def(key)
    if entry and not entry.keepOpen and R.Available(entry) then return entry end
  elseif kind == "emote" then
    return R.EmoteDefs()[key]
  end
  return nil
end

-- The hub: the last segment used (option "centre", main pages), else back.
function R.Hub()
  local entry = not R.sub and not R.customizing and R.pickSlot == nil and R.LastEntry()
  if entry then
    R.Run(entry)
  else
    R.Back()
  end
end

-- OPie's "Quick" mode (option "release"): Start let go after the hold that
-- opened the wheel (mobile/gamepadbar.lua) uses the focused segment; with
-- none focused the wheel stays open for a normal choice.
function R.Release()
  if not R.IsOpen() or not R.Option("release") or R.customizing then return false end
  if not R.focus or not R.items[R.focus] then return false end
  R.Trigger(R.focus)
  return true
end

-- The same with the pointer: the HUD icon (core/radialhud.lua) held down
-- opens the wheel, the segment under the pointer lights while it moves, and
-- letting go there uses it. The press stays with the icon, so the segment is
-- found from the cursor (api.getcursorposition_usable_for_hit_testing).
function R.PressStart()
  if not R.IsOpen() and not R.Open() then return false end
  R.pressing = true
  return true
end

function R.SlotAtCursor()
  local root = R.root
  if not root then return nil end
  local get = U.G("GetCursorPosition")
  if type(get) ~= "function" then return nil end
  local ok, x, y = pcall(get)
  x, y = ok and tonumber(x), ok and tonumber(y)
  local okS, scale = pcall(root.GetEffectiveScale, root)
  local okC, cx, cy = pcall(root.GetCenter, root)
  scale, cx, cy = okS and tonumber(scale), okC and tonumber(cx), okC and tonumber(cy)
  if not x or not y or not scale or scale <= 0 or not cx or not cy then return nil end
  local dx, dy = x / scale - cx, y / scale - cy - R.discY
  local dist = math.sqrt(dx * dx + dy * dy)
  if dist < R.centre / 2 or dist > R.radius + R.hit / 2 then return nil end
  local deg = math.mod(math.deg(math.atan2(dy, dx)) + R.step / 2 + 360, 360)
  local slot = math.floor(deg / R.step) + 1
  local entry = R.items[slot]
  if not entry or entry.placeholder then return nil end
  return slot
end

function R.PressMove()
  local slot = R.SlotAtCursor()
  if slot ~= R.hover then R.SetHover(slot) end
end

-- true when the release used a segment.
function R.PressEnd()
  if not R.pressing then return false end
  R.pressing = nil
  if not R.IsOpen() or not R.Option("release") or R.customizing then return false end
  local slot = R.SlotAtCursor()
  if not slot then return false end
  R.Trigger(slot)
  return true
end

-- A page of the wheel's own ("emotes", "questitems"); B or the hub goes back.
function R.OpenSub(name)
  R.sub = name
  R.focus, R.hover = nil, nil
  R.ClosePicker()
  R.Layout()
end

function R.OpenEmotes()
  R.OpenSub("emotes")
end

-- The two context actions under the wheel (top: emotes, bottom: sit).
function R.Context(which)
  if R.customizing then
    if which == 1 then R.EndCustomize() else R.Reset(R.sub and "emotes" or "slots") end
  elseif R.sub then
    if which ~= 2 then
      R.Back()
    elseif R.sub == "emotes" then
      R.Customize(true)
    end
  elseif which == 1 then
    R.OpenEmotes()
  elseif which == 3 then
    R.Customize()
  else
    R.Close()
    R.Sit()
  end
end

function R.Back()
  if R.pickSlot then
    R.ClosePicker()
  elseif R.customizing then
    R.EndCustomize()
  elseif R.sub then
    R.sub, R.focus = nil, nil
    R.Layout()
  else
    R.Close()
  end
end

function R.Turn(step)
  if R.sub then return end
  R.ClosePicker()
  local pages = R.Pages()
  local count = table.getn(pages)
  if count < 2 then return end
  local at, n = 1, nil
  for n = 1, count do
    if pages[n] == R.page then at = n end
  end
  at = at + step
  if at < 1 then at = count elseif at > count then at = 1 end
  R.page = pages[at]
  R.focus = nil
  R.Layout()
end

-- The wheel replaces the Game Menu, as Forever's does on show.
function R.CloseGameMenu()
  local menu = U.G("GameMenuFrame")
  if not menu or type(menu.IsShown) ~= "function" then return end
  local ok, shown = pcall(menu.IsShown, menu)
  if not ok or not Truthy(shown) then return end
  local hide = U.G("HideUIPanel")
  if type(hide) == "function" and pcall(hide, menu) then return end
  pcall(menu.Hide, menu)
end

function R.Open()
  if R.failed then return false end
  local ok, err = pcall(R.Build)
  if not ok then
    R.failed = true
    U.Error("radial: " .. tostring(err))
    return false
  end
  R.customizing = nil
  R.ClosePicker()
  local pages = R.Pages()
  if table.getn(pages) == 0 and R.Config() and R.Config().slots then
    -- Every segment taken off: the wheel would never open again.
    R.Reset("slots")
    pages = R.Pages()
  end
  if table.getn(pages) == 0 then return false end
  R.page = pages[1]
  local n
  for n = 1, table.getn(pages) do
    if pages[n] == R.default then R.page = R.default end
  end
  R.sub, R.hover, R.focus, R.notice = nil, nil, nil, nil
  R.CloseGameMenu()
  R.Scale()
  R.Place()
  R.Layout()
  R.AnimStart()
  R.root:Show()
  if R.onOpen then pcall(R.onOpen) end
  return true
end

function R.Close()
  if R.root and R.IsOpen() then R.root:Hide() end
end

function R.Toggle()
  if R.IsOpen() then R.Close() else R.Open() end
end

-- Controller ----------------------------------------------------------------

-- The D-pad moves the focus to the neighbour in that direction.
R.dirs = { DU = { 0, 1 }, DD = { 0, -1 }, DL = { -1, 0 }, DR = { 1, 0 } }

function R.Move(id)
  local dir = R.dirs[id]
  if not dir then return end
  local best, bestScore
  local n
  local from = R.focus and R.seg[R.focus]
  for n = 1, R.slots do
    local seg = R.seg[n]
    if R.items[n] and n ~= R.focus then
      local score
      if from then
        local dx, dy = seg.x - from.x, seg.y - from.y
        local dist = math.sqrt(dx * dx + dy * dy)
        local along = (dx * dir[1] + dy * dir[2]) / dist
        if along >= 0.5 then score = along * 1000 - dist end
      else
        score = (seg.x * dir[1] + seg.y * dir[2]) / R.radius * 1000
      end
      if score and (not bestScore or score > bestScore) then
        best, bestScore = n, score
      end
    end
  end
  if best then
    R.focus = best
    R.Light()
  end
end

-- A pad button while the wheel is open; true when the wheel took it.
function R.Handle(id, down)
  if not R.IsOpen() then return false end
  if id == "START" then return false end
  if not down then return true end
  if id == "A" then
    if R.focus then R.Trigger(R.focus) end
  elseif id == "B" then
    R.Back()
  elseif id == "LB" then
    R.Turn(-1)
  elseif id == "RB" then
    R.Turn(1)
  elseif id == "Y" then
    if not R.sub then R.OpenEmotes() end
  elseif id == "X" then
    if not R.sub then R.Context(2) end
  else
    R.Move(id)
  end
  return true
end
