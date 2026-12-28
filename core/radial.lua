-- unrealUI :: core/radial.lua
--
-- The radial main menu, both clients: WoW Forever's gamepad wheel
-- (Blizzard_Gamepad/UI/Radials/GamepadRadial.{lua,xml}, build 1.60.1.69913)
-- redrawn on this client. Same wheel, same eight segment slots counted
-- counter-clockwise from east, same three pages, same emote page and
-- Sit / Stand context actions.
--
-- Forever picks a segment with the right stick and releases to confirm. Here
-- a segment is chosen by pointing (mouse hover, a tap) or, with a controller,
-- by the right stick (R.StickDir, fed by mobile/radialpad.lua) and the D-pad
-- (R.StepFocus).
--
-- OPie's interaction options (RADIAL_ROADMAP.md, Phase 1), in the profile:
-- "release" (OPie's Quick mode: let go of Start on the focused segment to
-- use it; controller only, see R.Release), "centre" (the hub shows and repeats the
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
    -- Bottom: the minimap zoom, where Forever has Tracking.
    { "finder", false, false, "guild", "social", false, "minimapzoom", false },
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
  swipeStep = 36,       -- mobile: sideways finger travel that turns a page
  swipeGap = 0.15,      -- a cursor move after this long at rest is a new touch
  swipeJump = 120,      -- and so is a longer jump
  animLength = 0.8,     -- the opening's stretch (1 = the times below as written)
  animTime = 0.95,      -- seconds, the whole opening, before the stretch
  animFrom = 0.85,      -- starting share of the wheel's size
  animSpring = 0.45,    -- seconds the wheel takes to settle
  animFirst = 0.18,     -- when the first segment starts
  animStagger = 0.06,   -- seconds between one segment and the next
  animSegment = 0.3,    -- seconds one segment takes
  animSlide = 34,       -- how far a segment starts from its place, towards the hub
  closeTime = 0.15,     -- seconds the wheel takes to leave
  closeTo = 0.9,        -- share of the wheel's size it shrinks to on the way
  zoom = 1.15,          -- size of the lit segment
  zoomSpeed = 2,        -- size gained or lost per second on the way there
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

-- SitOrStand is the client's documented toggle (sits when standing, stands
-- otherwise; DOCUMENTED_NOT_RUNTIME_VERIFIED). SitStandOrDescendStart is not
-- on this client, so the old call fell through to the SIT emote, which never
-- stands (MuMu 2026-12-11). In water SitOrStand starts a swim descend that
-- the SITORSTAND key stops on key-up; a wheel tap has no key-up, so it is
-- stopped at once. RunBinding is documented as protected and is not used.
function R.Sit()
  local toggle = U.G("SitOrStand")
  if type(toggle) == "function" and pcall(toggle) then
    local descending, stop = U.G("IsSwimDescending"), U.G("DescendStop")
    if type(descending) == "function" and type(stop) == "function" then
      local ok, down = pcall(descending)
      if ok and down then pcall(stop) end
    end
    return
  end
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
-- its stacks counted together. The page draws eight; "Customize" there hides
-- the ones not wanted (OPie's exclude list), kept in config.questHidden.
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
            if okS and use then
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

function R.QuestHidden(id)
  local hidden = R.Option("questHidden")
  return type(hidden) == "table" and hidden[id] == true
end

function R.ToggleQuestHidden(id)
  local config = R.Config()
  if not config or not id then return end
  if type(config.questHidden) ~= "table" then config.questHidden = {} end
  config.questHidden[id] = (not config.questHidden[id]) and true or nil
end

function R.ShowQuestItems()
  local config = R.Config()
  if config then config.questHidden = nil end
  R.Layout()
end

-- The page's items: those not hidden. While customizing, all of them in bag
-- order, so a tap changes one in place; past eight the hidden ones go last.
function R.QuestPage(customizing)
  local all = R.QuestItems()
  if customizing and table.getn(all) <= R.slots then return all end
  local shown, hidden = {}, {}
  local n
  for n = 1, table.getn(all) do
    table.insert(R.QuestHidden(all[n].id) and hidden or shown, all[n])
  end
  if customizing then
    for n = 1, table.getn(hidden) do table.insert(shown, hidden[n]) end
  end
  return shown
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
    questId = item.id, hidden = R.QuestHidden(item.id),
    cooldown = R.makers.item(item.id).cooldown,
    run = function() R.UseQuestItem(item) end,
    tooltip = function() return { { name }, { item.use } } end,
  }
end

function R.QuestItemDefs()
  R.questList = nil
  local list = R.QuestPage(R.customizing)
  local defs = {}
  local n
  for n = 1, table.getn(list) do defs[n] = R.QuestItemDef(list[n]) end
  return defs
end

-- The icon of the first item the page shows, or nil with none to show.
function R.QuestIcon()
  local list = R.QuestItems()
  local n
  for n = 1, table.getn(list) do
    if not R.QuestHidden(list[n].id) then return list[n].texture end
  end
  return nil
end

-- The quest items page straight away: "/uui radial quest" and its HUD icon.
function R.OpenQuest()
  if not R.IsOpen() and not R.Open() then return false end
  local entry = R.QuestItemsEntry()
  if entry.enabled() then
    R.customizing = nil
    entry.run()
  else
    R.Notice(R.Text(entry.disabledText))
  end
  return true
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
      local icon = R.QuestIcon()
      if icon then return icon end
      local first = R.QuestItems()[1]
      return first and first.texture or nil
    end,
    run = function()
      R.OpenSub("questitems")
      -- Everything hidden: open ready to show some again.
      if table.getn(R.QuestPage()) == 0 then R.Customize(true) end
    end,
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

-- Macro segments (OPie's macro slices): "macro:<name>", by name because a
-- macro's index moves when one is added or deleted. From a plain addon
-- button RunMacro(index) runs a saved macro, /cast lines included
-- (macro.run_macro_index_from_addon_click.macrorun.v1 and
-- macro.run_macro_text_cast_line_from_addon_click.macrorun.v1,
-- BEHAVIOR_VERIFIED out of combat, MuMu 2026-12-11; combat not tested).
R.macroMax = 54       -- account and character macros, scanned for the picker
R.macroIcons = {}     -- name -> last icon seen, so a deleted macro keeps its look

-- index, name, icon, body of the macro called `name`, or nil.
function R.MacroInfo(name)
  local ok, index = R.Call("GetMacroIndexByName", name)
  index = ok and tonumber(index) or nil
  if not index or index < 1 then return nil end
  local okI, found, icon, body = R.Call("GetMacroInfo", index)
  if not okI or found ~= name then return nil end
  return index, found, icon, body
end

function R.RunMacro(name)
  local index, _, _, body = R.MacroInfo(name)
  if not index then return end
  if R.Call("RunMacro", index) then return end
  if type(body) == "string" then R.Call("RunMacroText", body) end
end

function R.makers.macro(name)
  if type(name) ~= "string" or name == "" then return nil end
  local entry = { key = "macro:" .. name, text = name, family = "spellbook",
    disabledText = "RADIAL_NO_MACRO" }
  entry.enabled = function() return R.MacroInfo(name) ~= nil end
  entry.texture = function()
    local _, _, icon = R.MacroInfo(name)
    if type(icon) == "string" and icon ~= "" then R.macroIcons[name] = icon end
    return R.macroIcons[name]
  end
  entry.run = function() R.RunMacro(name) end
  -- The name, then the macro's first lines.
  entry.tooltip = function()
    local rows = { { name } }
    local _, _, _, body = R.MacroInfo(name)
    if type(body) == "string" then
      local line
      for line in (string.gmatch or string.gfind)(body, "[^\n]+") do
        if table.getn(rows) > 3 then break end
        table.insert(rows, { line })
      end
    end
    return rows
  end
  return entry
end

-- A segment's definition by key: the client file's, else a built one.
-- Custom rings (RADIAL_ROADMAP.md, Phase 3): the player's own pages of eight
-- segments. A segment "ring:<id>" opens one, "ring:emotes" the emote page;
-- "ring:new" is the picker's "make one" choice. Stored flat, config.rings[id] =
-- true and config.ringSlots[(id - 1) * 8 + slot] = key: the profile loader
-- keeps only one level of tables in a module's settings (core/config.lua).
R.ringMax = 8

-- No custom rings on the mobile client (user request 2026-12-12): HasRing is
-- false there, so a stored "ring:<id>" segment falls back to the default one.
function R.HasRing(id)
  if U.mobile then return false end
  local config = R.Config()
  local rings = config and config.rings
  return rings ~= nil and rings[tonumber(id) or 0] == true
end

-- A ring has up to R.ringPageMax pages. Page 1 keeps the index above; the
-- others follow all eight rings' first pages (192 entries at most, under the
-- profile loader's cap of 200).
R.ringPageMax = 3
R.ringPage = 1

function R.RingIndex(id, slot, page)
  return (((page or R.ringPage) - 1) * R.ringMax + id - 1) * R.slots + slot
end

function R.RingKey(id, slot, page)
  local config = R.Config()
  local saved = config and config.ringSlots
  return saved and saved[R.RingIndex(id, slot, page)] or nil
end

function R.SetRingKey(id, slot, key, page)
  local config = R.Config()
  if not config then return end
  if type(config.ringSlots) ~= "table" then config.ringSlots = {} end
  config.ringSlots[R.RingIndex(id, slot, page)] = key or nil
end

function R.RingPageFilled(id, page)
  local n
  for n = 1, R.slots do
    if R.RingKey(id, n, page) then return true end
  end
  return false
end

-- The pages the ring shows: those with something; while customizing also the
-- first empty one, so another page can be filled.
function R.RingPages(id, customizing)
  local pages = {}
  local spare = customizing
  local page
  for page = 1, R.ringPageMax do
    if R.RingPageFilled(id, page) then
      table.insert(pages, page)
    elseif spare then
      table.insert(pages, page)
      spare = false
    end
  end
  if table.getn(pages) == 0 then pages[1] = 1 end
  return pages
end

-- The pages of what the wheel shows now, and the one it is on.
function R.PageList()
  local ring = R.SubRing(R.sub)
  if ring then return R.RingPages(ring, R.customizing) end
  if R.sub then return {} end
  return R.Pages()
end

function R.CurrentPage()
  if R.SubRing(R.sub) then return R.ringPage end
  return R.page
end

-- Where the last segment used is remembered for a page (R.PreLight).
function R.LastAtKey()
  if not R.sub then return R.page end
  if R.SubRing(R.sub) and R.ringPage > 1 then return R.sub .. "p" .. R.ringPage end
  return R.sub
end

-- The ring a page name ("ring:2") shows, or nil.
function R.SubRing(name)
  if type(name) ~= "string" then return nil end
  local _, _, id = string.find(name, "^ring:(%d+)$")
  id = tonumber(id)
  if id and R.HasRing(id) then return id end
  return nil
end

-- A ring's own settings, flat as its slots: ringNames, ringWho, ringWhen,
-- ringHud, each [id].
function R.RingValue(field, id)
  local config = R.Config()
  local saved = config and config[field]
  return saved and saved[id] or nil
end

function R.SetRingValue(field, id, value)
  local config = R.Config()
  if not config then return end
  if type(config[field]) ~= "table" then config[field] = {} end
  config[field][id] = value
end

function R.RingName(id)
  return R.RingValue("ringNames", id) or string.format(R.Text("RADIAL_RING_NAME"), id)
end

-- "class:PRIEST" / "char:Name - Realm" for the character now playing, read
-- once: the ring HUD icons ask four times a second.
R.me = {}
function R.Me(kind)
  local value = R.me[kind]
  if not value then
    value = R.ReadMe(kind)
    R.me[kind] = value
  end
  return value
end

function R.ReadMe(kind)
  if kind == "class" then
    local ok, _, token = pcall(U.G("UnitClass"), "player")
    return ok and token and ("class:" .. token) or nil
  end
  local ok, name = pcall(U.G("UnitName"), "player")
  if not ok or not name then return nil end
  local found, realm = pcall(U.G("GetRealmName"))
  return "char:" .. name .. (found and realm and (" - " .. realm) or "")
end

-- Is this ring for this character?
function R.RingForMe(id)
  local who = R.RingValue("ringWho", id)
  if not who then return true end
  local kind = string.find(who, "^class:") and "class" or "char"
  return who == R.Me(kind)
end

-- May its segments be used now ("Usable")?
function R.RingNow(id)
  local when = R.RingValue("ringWhen", id)
  if not when then return true end
  if when == "group" then
    local _, party = R.Call("GetNumPartyMembers")
    local _, raid = R.Call("GetNumRaidMembers")
    return (tonumber(party) or 0) > 0 or (tonumber(raid) or 0) > 0
  end
  local ok, fighting = R.Call("UnitAffectingCombat", "player")
  fighting = ok and Truthy(fighting) or false
  if when == "combat" then return fighting end
  return not fighting
end

function R.RingFilled(id)
  local page
  for page = 1, R.ringPageMax do
    if R.RingPageFilled(id, page) then return true end
  end
  return false
end

function R.NewRing()
  local config = R.Config()
  if U.mobile or not config then return nil end
  if type(config.rings) ~= "table" then config.rings = {} end
  local id
  for id = 1, R.ringMax do
    if not config.rings[id] then
      config.rings[id] = true
      return id
    end
  end
  return nil
end

-- Its segments on the main wheel are emptied with it.
function R.DeleteRing(id)
  local config = R.Config()
  if not config or not R.HasRing(id) then return end
  local key = "ring:" .. id
  local n
  local page
  for page = 1, R.ringPageMax do
    for n = 1, R.slots do R.SetRingKey(id, n, nil, page) end
    if config.lastAt then config.lastAt[key .. "p" .. page] = nil end
  end
  config.rings[id] = nil
  local field
  for _, field in ipairs({ "ringNames", "ringWho", "ringWhen", "ringHud" }) do
    if config[field] then config[field][id] = nil end
  end
  R.dyn[key] = nil
  if config.lastAt then config.lastAt[key] = nil end
  local at, value
  for at, value in pairs(config.slots or {}) do
    if value == key then config.slots[at] = "none" end
  end
end

-- A ring's segment wears its first item or spell icon.
function R.RingTexture(id)
  local page, n
  for page = 1, R.ringPageMax do
    for n = 1, R.slots do
      local key = R.RingKey(id, n, page)
      local entry = key and R.Def(key)
      local texture = entry and R.Field(entry, "texture")
      if texture then return texture end
    end
  end
  return nil
end

function R.makers.ring(arg)
  if arg == "emotes" then
    return { label = "RADIAL_EMOTES", family = "chat", keepOpen = true,
      run = function() R.OpenSub("emotes") end }
  end
  if arg == "new" then
    if U.mobile then return nil end
    return { label = "RADIAL_RING_NEW", family = "minimapsettings", keepOpen = true }
  end
  local id = tonumber(arg)
  if not id or not R.HasRing(id) then return nil end
  return {
    family = "minimapsettings", keepOpen = true,
    -- Another profile may not have this ring: the built entry is cached.
    available = function() return R.HasRing(id) and R.RingForMe(id) end,
    text = function() return R.RingName(id) end,
    texture = function() return R.RingTexture(id) end,
    run = function() R.OpenRing(id) end,
  }
end

function R.RingChoices()
  local keys = { "ring:emotes" }
  local id, count = nil, 0
  for id = 1, R.ringMax do
    if R.HasRing(id) then
      count = count + 1
      if R.RingForMe(id) then table.insert(keys, "ring:" .. id) end
    end
  end
  if count < R.ringMax then table.insert(keys, "ring:new") end
  return keys
end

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

-- The spellbook's names, or nil when it cannot be read.
function R.SpellNames()
  local total = 0
  local _, tabs = R.Call("GetNumSpellTabs")
  local n
  for n = 1, tonumber(tabs) or 0 do
    local ok, _, _, offset, count = R.Call("GetSpellTabInfo", n)
    offset, count = ok and tonumber(offset), ok and tonumber(count)
    if offset and count and offset + count > total then total = offset + count end
  end
  local book = U.G("BOOKTYPE_SPELL") or "spell"
  local names
  for n = 1, total do
    local ok, name = R.Call("GetSpellName", n, book)
    if ok and type(name) == "string" and name ~= "" then
      names = names or {}
      names[name] = true
    end
  end
  return names
end

-- An action slot can also hold an item (food, a potion), which the Items tab
-- offers instead, or a macro, which the Macros tab offers. A slot whose name
-- cannot be read stays.
function R.IsSpellSlot(slot, spells)
  local ok, macro = R.Call("GetActionText", slot)
  if ok and type(macro) == "string" and macro ~= "" then return false end
  local name = R.ActionName(slot)
  if not spells or not name then return true end
  return spells[name] or false
end

-- One slot per spell: the same spell on several bars is listed once.
function R.ActionChoices()
  local list, seen = {}, {}
  local spells = R.SpellNames()
  local slot
  for slot = 1, R.actionMax do
    if R.HasAction(slot) and R.IsSpellSlot(slot, spells) then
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

-- The player's macros, account then character, by name (once each).
function R.MacroChoices()
  local list, seen = {}, {}
  local n
  for n = 1, R.macroMax do
    local ok, name = R.Call("GetMacroInfo", n)
    if ok and type(name) == "string" and name ~= "" and not seen[name] then
      seen[name] = true
      table.insert(list, "macro:" .. name)
    end
  end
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

-- Minimap zoom (user request 2026-12-14): Forever's Tracking menu zooms the
-- minimap with the right stick; here a page of the wheel does, zoom in on top,
-- zoom out below, and the stick's up / down (R.ZoomStick). Minimap:SetZoom /
-- GetZoom / GetZoomLevels: DOCUMENTED_NOT_RUNTIME_VERIFIED.
R.zoomRepeat = 0.15 -- Forever's: a held stick steps this often
R.zoomArt = "Interface\\AddOns\\unrealUI\\media\\Textures\\modern-wow\\minimap\\"

-- The minimap, its zoom index and the highest one; nil without them.
function R.MinimapState()
  local map = U.G("Minimap")
  if not map or type(map.GetZoom) ~= "function"
      or type(map.SetZoom) ~= "function" then return nil end
  local ok, zoom = pcall(map.GetZoom, map)
  zoom = ok and tonumber(zoom)
  if not zoom then return nil end
  local found, levels = pcall(map.GetZoomLevels, map)
  return map, zoom, (found and tonumber(levels) or 6) - 1
end

function R.CanZoomMinimap(step)
  local map, zoom, top = R.MinimapState()
  return map ~= nil and zoom + step >= 0 and zoom + step <= top
end

-- step 1 zooms in, -1 out.
function R.ZoomMinimap(step)
  local map, zoom, top = R.MinimapState()
  if not map then return false end
  local to = zoom + step
  if to < 0 or to > top or not pcall(map.SetZoom, map, to) then return false end
  -- The minimap's own + / - grey out at the ends.
  R.EnableButton("MinimapZoomIn", to < top)
  R.EnableButton("MinimapZoomOut", to > 0)
  R.Refresh()
  return true
end

function R.EnableButton(name, on)
  local button = U.G(name)
  local method = on and "Enable" or "Disable"
  if button and type(button[method]) == "function" then
    pcall(button[method], button)
  end
end

-- The right stick on the zoom page (y is down), past `push`. A push still held
-- from choosing the segment waits for the stick's release.
function R.ZoomStick(y, push)
  if y > -push and y < push then
    R.zoomWait = nil
    return
  end
  if R.zoomWait or R.closeT then return end
  local now = R.Now()
  if R.zoomAt and now - R.zoomAt < R.zoomRepeat then return end
  R.zoomAt = now
  local step = y < 0 and 1 or -1
  R.StickDir(step > 0 and 3 or 7)
  R.ZoomMinimap(step)
end

function R.ZoomStepEntry(step, text, texture)
  return {
    label = text, family = "minimapsettings", keepOpen = true,
    texture = R.zoomArt .. texture,
    disabledText = "RADIAL_ZOOM_LIMIT",
    enabled = function() return R.CanZoomMinimap(step) end,
    run = function() R.ZoomMinimap(step) end,
  }
end

-- The zoom page: top and bottom slots.
R.zoomSlots = {
  [3] = R.ZoomStepEntry(1, "RADIAL_ZOOM_IN", "ZoomIn32"),
  [7] = R.ZoomStepEntry(-1, "RADIAL_ZOOM_OUT", "ZoomOut32"),
}

-- The main page's segment.
function R.MinimapZoomEntry()
  return {
    label = "RADIAL_MINIMAP_ZOOM", family = "minimapsettings",
    keepOpen = true,
    available = function() return R.MinimapState() ~= nil end,
    run = function() R.OpenSub("minimapzoom") end,
  }
end

-- A sub-page's title.
R.subTitle = { emotes = "RADIAL_EMOTES", questitems = "RADIAL_QUEST_ITEMS",
  travel = "RADIAL_TRAVEL", minimapzoom = "RADIAL_MINIMAP_ZOOM" }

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
  if index == "minimapzoom" then
    for n = 1, R.slots do slots[n] = R.zoomSlots[n] end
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
  local ring = R.SubRing(index)
  if ring then
    for n = 1, R.slots do
      local key = R.RingKey(ring, n)
      local entry = key and R.Def(key)
      if entry and R.Available(entry) then
        slots[n] = entry
      elseif R.customizing then
        slots[n] = R.placeholder
      end
    end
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

-- Built once: the HUD icons read the settings four times a second.
R.defaults = { hud = false, release = false, centre = false, atMouse = false,
  scale = 100, tripleTap = false, light = false, labels = true, tips = true,
  questHud = false }

function R.Config()
  if not U.db or not U.ModuleConfig then return nil end
  return U.ModuleConfig("radial", R.defaults)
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
  if (key == "centre" or key == "labels" or key == "tips")
      and R.root and R.IsOpen() then
    R.Refresh()
  end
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
  if key ~= nil and R.openedAt and R.Now() - R.openedAt < R.pressGap then return end
  if key == "ring:new" then
    local id = R.NewRing()
    if not id then
      R.ClosePicker()
      return
    end
    -- Placed like any choice, then opened so it can be filled at once.
    R.Choose("ring:" .. id)
    R.OpenRing(id)
    return
  end
  local ring = R.SubRing(R.sub)
  if ring then
    local was = R.RingKey(ring, slot)
    local e, p
    if key then
      for p = 1, R.ringPageMax do
        for e = 1, R.slots do
          if not (p == R.ringPage and e == slot) and R.RingKey(ring, e, p) == key then
            R.SetRingKey(ring, e, was, p)
          end
        end
      end
    end
    R.SetRingKey(ring, slot, key)
    R.ClosePicker()
    R.Layout()
    return
  end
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
  R.CloseRingOptions()
  R.pickSlot, R.pickAnim, R.pickMove = nil, nil, nil
  if R.pickScroller then R.pickScroller:Stop() end
  if R.picker then
    if R.picker.hints then R.picker.hints.a:Hide() end
    R.picker:Hide()
  end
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

-- Mobile: a filled, outlined box round a choice, so it reads as a button.
-- R.PaintBox recolours it.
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

-- Desktop: the picker wears the Modern WoW art under every theme, as edit
-- mode's windows do (design/modern-wow.md); mobile keeps the Quick Menu's.
-- A choice is a dark bed in the thin metal rim, with a wash for hover and
-- for the segment there now, and the action bar's border round its icon.
R.rim = 12            -- drawn size of the rim's pieces
R.deskInset = 30      -- picker width not used by the cells (inside the frame)
R.fillBoost = 1.22    -- the frame's bed, more opaque over the wheel

function R.RimBox(b)
  local function Wash(layer, r, g, bl, a)
    local t = b:CreateTexture(nil, layer)
    t:SetTexture(R.flat)
    t:SetVertexColor(r, g, bl, a)
    U.ModernWowThinBorderFill(t, b, R.rim)
    return t
  end
  Wash("BACKGROUND", 0.07, 0.06, 0.05, 0.95)
  b.mark = Wash("ARTWORK", R.gold[1], R.gold[2], R.gold[3], 0.16)
  b.mark:Hide()
  U.ModernWowBuildThinBorder(b, R.rim)
  return Wash("ARTWORK", 1, 1, 1, 0.08)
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
    U.ModernWowRedButtonFace(b, R.pickButton, false, true)
  end
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
  b.text:SetText(label)
  b:SetScript("OnEnter", function()
    b.text:SetTextColor(R.white[1], R.white[2], R.white[3])
    if not U.mobile then U.ModernWowPaintRedButton(b, true) end
  end)
  b:SetScript("OnLeave", function()
    b.text:SetTextColor(R.gold[1], R.gold[2], R.gold[3])
    if not U.mobile then U.ModernWowPaintRedButton(b, false) end
  end)
  b:SetScript("OnClick", onClick)
  -- After the scripts above: it adds the pressed face to them.
  if not U.mobile then U.ModernWowRedButtonInput(b, b) end
  return b
end

function R.BuildPicker()
  if R.picker then return R.picker end
  if U.mobile then
    -- More room around the header, a taller tab bar (user request 2026-12-09).
    R.titleTop, R.tabTop, R.tabHeight, R.listGap = 20, 58, 42, 24
  end
  local flat = R.flat
  local p = CreateFrame("Frame", "UnrealUIRadialPicker", R.root)
  p:SetFrameStrata("FULLSCREEN_DIALOG")
  p:SetFrameLevel(R.root:GetFrameLevel() + 30)
  p:SetWidth(R.pickWidth)
  p:SetHeight(200)
  p:EnableMouse(true)
  -- Desktop's metal frame follows the height, so R.OpenPicker draws it.
  if U.mobile then R.PanelFrame(p) end
  local n
  local title = p:CreateFontString(nil, "OVERLAY", U.mobile and "GameFontNormalLarge" or "GameFontNormal")
  title:SetPoint("TOP", p, "TOP", 0, -R.titleTop)
  local head = U.mobile and R.white or R.gold
  title:SetTextColor(head[1], head[2], head[3])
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
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.text:SetText(R.Text(R.pickTabText[tab]))
    b:SetScript("OnEnter", function()
      b.text:SetTextColor(R.white[1], R.white[2], R.white[3])
    end)
    b:SetScript("OnLeave", function() R.PaintTab(b) end)
    b:SetScript("OnClick", function() R.OpenPicker(R.pickSlot, tab, 1) end)
    -- Modern WoW's tab, rounded at the top, on the rule. After the scripts
    -- above: it adds its hover to them.
    if not U.mobile then
      b:SetFrameLevel(p:GetFrameLevel() + 1)
      U.ModernWowDressTab(b, true, true)
    end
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
  -- A rule between the tabs and the list; desktop: Modern WoW's divider,
  -- over the tabs' feet.
  if U.mobile then
    p.rule = p:CreateTexture(nil, "BORDER")
    p.rule:SetTexture(flat)
    p.rule:SetHeight(1)
    p.rule:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -(R.tabTop + R.tabHeight + R.listGap / 2 - 1))
    p.rule:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, -(R.tabTop + R.tabHeight + R.listGap / 2 - 1))
    p.rule:SetVertexColor(R.gold[1], R.gold[2], R.gold[3], 0.35)
  else
    p.rule = U.ModernWowHorizontalBar(p, R.pickWidth - 20, 12)
    p.rule:SetFrameLevel(p:GetFrameLevel() + 3)
    p.rule:SetPoint("CENTER", p, "TOP", 0, -(R.tabTop + 31))
  end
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
  -- A window of its own for the client: its pad cursor walks it, and B or
  -- Escape hides it.
  p:SetScript("OnHide", function()
    -- Still set: hidden by the client, not by R.ClosePicker.
    local open = R.pickSlot
    R.pickSlot, R.pickAnim = nil, nil
    if open and R.IsOpen() then R.Layout() end
  end)
  R.Special("UnrealUIRadialPicker")
  R.picker = p
  return p
end

R.pickTabs = { "menus", "items", "actions", "macros", "forms", "rings" }
if U.mobile then R.pickTabs = { "menus", "items", "actions", "macros", "forms" } end
-- Tab strip: shared tab tokens where the media layer has them (M.tab).
R.tabTop, R.tabGap = 36, 3
R.titleTop, R.listGap = 14, 14  -- title from the top; tabs to the list
R.tabHeight = U.media and U.media.tab and U.media.tab.height or 29
R.tabPad = U.media and U.media.tab and U.media.tab.padding or 10
R.tabFill = U.media and U.media.tab and U.media.tab.background or { 0.03, 0.03, 0.03, 0.82 }
R.tabEdge = { 0.4, 0.4, 0.4, 1 }
R.tabActive = U.media and U.media.color and U.media.color.accent or R.gold

-- Mobile: the Quick Menu's tab colours, white on the gold, grey off it.
R.pillCap = 108 / 366   -- each pointed end's share of the gold art (qa.tabCap)
R.tabIdleMobile = { 0.62, 0.6, 0.55, 1 }

function R.PaintTab(b)
  local c
  if U.mobile then
    c = b.active and R.white or R.tabIdleMobile
  else
    local token = U.media.modernWow.tab
    b.uuiTabActive = b.active  -- the art follows at its next SetWidth
    c = b.active and token.activeTextColor or token.inactiveTextColor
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
    w = (ok and tonumber(w) or 60) + U.media.modernWow.tab.padding * 2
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

-- Scrolls the list so a controller's cursor on `node` has that row whole and
-- the next ones peeking: a row out of view is hidden, and cannot be stepped to.
function R.PickFollow(node)
  local p = R.picker
  if not p or not p.body or not node then return end
  local n
  for n = 1, R.pickCount or 0 do
    if p.cells[n] == node then
      local h = R.pickCell[2]
      local row = node.row or 0
      local low = (row + 1.25) * h - R.PickView()
      local high = (row - 0.25) * h
      local at = R.pickOffset or 0
      if at < low then R.PickScrollTo(low) elseif at > high then R.PickScrollTo(high) end
      return
    end
  end
end

-- LB / RB in the picker: the tab before or after the shown one.
function R.PickTurn(step)
  if not R.pickTab then return end
  local tabs, at, n = {}, 1, nil
  for n = 1, table.getn(R.pickTabs) do
    local tab = R.pickTabs[n]
    if (tab ~= "forms" or R.FormCount() > 0)
        and (tab ~= "rings" or not R.SubRing(R.sub)) then
      table.insert(tabs, tab)
      if tab == R.pickTab then at = table.getn(tabs) end
    end
  end
  local count = table.getn(tabs)
  at = math.mod(at - 1 + step + count, count) + 1
  R.OpenPicker(R.pickSlot, tabs[at], 1)
  R.pickMove = true
end

-- A controller's glyphs on the picker: B on Cancel, LB / RB on the ends of the
-- tab strip, and A on the button its cursor is on (R.PickHint).
R.pickGlyph = 57   -- wheel units: the minimum glyph (unreal-ui.md)

function R.PickGlyphs()
  local p = R.picker
  if not p or not U.mobile then return end
  local pad = R.Pad()
  R.ContextLabel(p.cancel, pad and "B" or nil, R.Text("RADIAL_CANCEL"))
  local h = p.hints
  if not pad then
    if h then h:Hide() end
    return
  end
  if not h then
    -- A frame of its own, above the pad cursor's glow (padglow.lua: TOOLTIP,
    -- its button's level + 6; the tabs' is the picker's + 26).
    h = CreateFrame("Frame", nil, p)
    h:SetAllPoints(p)
    h:SetFrameStrata("TOOLTIP")
    h:SetFrameLevel(p:GetFrameLevel() + 40)
    local key
    for _, key in ipairs({ "lb", "rb", "a" }) do
      local t = h:CreateTexture(nil, "OVERLAY")
      t:SetWidth(R.pickGlyph)
      t:SetHeight(R.pickGlyph)
      t:Hide()
      h[key] = t
    end
    p.hints = h
  end
  local first, last, n
  for n = 1, table.getn(p.tabs) do
    if Truthy(p.tabs[n]:IsShown()) then first, last = first or p.tabs[n], p.tabs[n] end
  end
  if first then
    h.lb:ClearAllPoints()
    h.lb:SetPoint("CENTER", first, "LEFT", 0, 0)
    R.PadGlyph(h.lb, "LB")
    h.lb:Show()
    h.rb:ClearAllPoints()
    h.rb:SetPoint("CENTER", last, "RIGHT", 0, 0)
    R.PadGlyph(h.rb, "RB")
    h.rb:Show()
  else
    h.lb:Hide()
    h.rb:Hide()
  end
  h:Show()
end

function R.PickHint(node)
  local p = R.picker
  local h = p and p.hints
  if not h then return end
  -- From the corner: left of it, more on a tab, clear of RB; up there too, off
  -- the tab's label.
  local x, y, n = nil, -6, nil
  if node == p.cancel then x = -6 end
  for n = 1, table.getn(p.tabs) do
    if p.tabs[n] == node then x, y = -20, 2 end
  end
  for n = 1, table.getn(p.cells) do
    if p.cells[n] == node then x = -10 end
  end
  if not x or not Truthy(node:IsShown()) then
    h.a:Hide()
    return
  end
  h.a:ClearAllPoints()
  h.a:SetPoint("CENTER", node, "TOPRIGHT", x, y)
  R.PadGlyph(h.a, "A")
  h.a:Show()
end

-- Where the list starts under the header.
function R.ListTop(tabs)
  return tabs and (R.tabTop + R.tabHeight + R.listGap) or 40
end

R.pickTabText = { menus = "RADIAL_TAB_MENUS", items = "RADIAL_TAB_ITEMS",
  actions = "RADIAL_TAB_ACTIONS", macros = "RADIAL_TAB_MACROS", forms = "RADIAL_TAB_FORMS",
  rings = "RADIAL_TAB_RINGS" }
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
  if string.find(key, "^macro:") then return "macros" end
  if not U.mobile and string.find(key, "^ring:") then return "rings" end
  return "menus"
end

function R.Choices(tab)
  if tab == "items" then return R.ItemChoices() end
  if tab == "actions" then return R.ActionChoices() end
  if tab == "forms" then return R.FormChoices() end
  if tab == "macros" then return R.MacroChoices() end
  if tab == "rings" then return R.RingChoices() end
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
  local hot
  if U.mobile then
    b.box = R.Box(b)
    hot = b:CreateTexture(nil, "ARTWORK")
    hot:SetAllPoints(b)
    hot:SetTexture(R.flat)
    hot:SetVertexColor(1, 1, 1, 0.08)
  else
    hot = R.RimBox(b)
  end
  hot:Hide()
  b.hot = hot
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOP", b, "TOP", 0, U.mobile and -5 or -9)
  b.icon:SetTexture(art.path .. art.icons.file)
  if not U.mobile then
    b.ring = b:CreateTexture(nil, "OVERLAY")
    b.ring:SetTexture(U.media.modernWow.texture.actionButtonBorder)
    b.ring:SetPoint("CENTER", b.icon, "CENTER", 0, 0)
    b.ring:SetWidth(44)
    b.ring:SetHeight(44)
    b.ring:Hide()
  end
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
  -- A controller's cursor starts on the current choice (mobile/radialpad.lua).
  if not R.pickSlot then R.openedAt, R.pickMove = R.Now(), true end
  R.pickCurrent = nil
  R.Tip(nil) -- a segment's tooltip would stay over the list
  R.pickSlot = slot
  local emotes = R.sub == "emotes"
  local ring = R.SubRing(R.sub)
  local current
  if emotes then
    current = R.EmoteKeyAt(slot)
  elseif ring then
    current = R.RingKey(ring, slot) or false
  else
    current = R.KeyAt(R.page, slot)
  end
  local tabs = not emotes
  if tabs then
    tab = tab or R.TabOf(current)
    if tab == "forms" and R.FormCount() == 0 then tab = "menus" end
    if tab == "rings" and ring then tab = "menus" end -- no rings inside rings
  else
    tab = nil
  end
  R.pickTab = tab
  local page_arg = page
  local pool = emotes and R.emoteKeys or R.Choices(tab)
  local list = { false }
  local n
  for n = 1, table.getn(pool) do table.insert(list, pool[n]) end
  -- Three columns, so item and spell names have room (two lines); four for
  -- the short emote names.
  local cols = emotes and 4 or 3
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
  local w, h = math.floor((R.pickWidth - (U.mobile and 10 or R.deskInset)) / cols),
    R.pickCell[2]
  local left = (R.pickWidth - cols * w) / 2 + (U.mobile and 2 or 3)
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
    local def
    if key then
      if emotes then def = R.EmoteDefs()[key] else def = R.Def(key) end
    end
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
    if on then currentRow, R.pickCurrent = row, b end
    local color = on and R.white or R.gold
    b.text:SetTextColor(color[1], color[2], color[3])
    if U.mobile then
      R.PaintBox(b.box, R.tabFill, on and R.tabActive or R.tabEdge)
    else
      if on then b.mark:Show() else b.mark:Hide() end
      -- The border goes round real icons, not the families' glyphs.
      if def and type(R.Field(def, "texture")) == "string" then
        b.ring:Show()
      else
        b.ring:Hide()
      end
    end
    b.hot:Hide()
    b:Show()
  end
  R.pickCurrent = R.pickCurrent or p.cells[1]
  for n = shown + 1, table.getn(p.cells) do p.cells[n]:Hide() end
  local shownTabs = {}
  for n = 1, table.getn(p.tabs) do
    local b = p.tabs[n]
    local mine = R.pickTabs[n]
    if tabs and (mine ~= "forms" or R.FormCount() > 0)
        and (mine ~= "rings" or not ring) then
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
  if not U.mobile then
    U.ModernWowMetalFrame(p, R.pickWidth, p:GetHeight(), true)
    U.ModernWowMetalFrameFill(p, R.fillBoost)
  end
  R.PickGlyphs()
  R.PlacePicker(p)
  p:Show()
end

-- Ring options: name, who it is for, when it is usable, its HUD icon, delete.
R.whoOrder = { "all", "class", "char" }
R.whoText = { all = "RADIAL_FOR_ALL", class = "RADIAL_FOR_CLASS", char = "RADIAL_FOR_CHAR" }
R.whenOrder = { "always", "combat", "nocombat", "group" }
R.whenText = { always = "RADIAL_WHEN_ALWAYS", combat = "RADIAL_WHEN_COMBAT",
  nocombat = "RADIAL_WHEN_NOCOMBAT", group = "RADIAL_WHEN_GROUP" }
R.nameMax = 14

function R.After(order, value)
  local n
  for n = 1, table.getn(order) do
    if order[n] == value then return order[math.mod(n, table.getn(order)) + 1] end
  end
  return order[1]
end

function R.WhoKind(id)
  local who = R.RingValue("ringWho", id)
  if not who then return "all" end
  return string.find(who, "^class:") and "class" or "char"
end

-- The typed name; an empty one goes back to "Ring N".
function R.SaveRingName()
  local panel = R.ringPanel
  if not panel or not panel.edit or not panel.id then return end
  local ok, text = pcall(panel.edit.GetText, panel.edit)
  pcall(panel.edit.ClearFocus, panel.edit)
  if not ok or not text then return end
  -- The saved file cannot hold a backslash; "|" starts a colour code.
  text = string.gsub(text, "[%c|\\]", "")
  text = string.gsub(text, "^%s*(.-)%s*$", "%1")
  if text == "" or text == string.format(R.Text("RADIAL_RING_NAME"), panel.id) then text = nil end
  R.SetRingValue("ringNames", panel.id, text)
end

function R.PaintRingOptions()
  local panel = R.ringPanel
  if not panel or not panel.id then return end
  local id = panel.id
  panel.title:SetText(R.Text("RADIAL_RING_OPTIONS"))
  panel.who.text:SetText(string.format(R.Text("RADIAL_RING_FOR"), R.Text(R.whoText[R.WhoKind(id)])))
  local when = R.RingValue("ringWhen", id) or "always"
  panel.when.text:SetText(string.format(R.Text("RADIAL_RING_USABLE"), R.Text(R.whenText[when])))
  local hud = R.RingValue("ringHud", id) and "RADIAL_ON" or "RADIAL_OFF"
  panel.hud.text:SetText(string.format(R.Text("RADIAL_RING_HUD"), R.Text(hud)))
  panel.delete.text:SetText(R.Text(R.confirmDelete and "RADIAL_RING_CONFIRM" or "RADIAL_RING_DELETE"))
end

-- A panel button's press, unless it is the one that opened the panel.
function R.RingPress(what)
  local panel = R.ringPanel
  local id = panel and panel.id
  if not id or (R.openedAt and R.Now() - R.openedAt < R.pressGap) then return end
  if what ~= "delete" then R.confirmDelete = nil end
  if what == "who" then
    local kind = R.After(R.whoOrder, R.WhoKind(id))
    local who
    if kind ~= "all" then who = R.Me(kind) end
    R.SetRingValue("ringWho", id, who)
  elseif what == "when" then
    local when = R.After(R.whenOrder, R.RingValue("ringWhen", id) or "always")
    if when == "always" then when = nil end
    R.SetRingValue("ringWhen", id, when)
  elseif what == "hud" then
    local on = true
    if R.RingValue("ringHud", id) then on = nil end
    R.SetRingValue("ringHud", id, on)
    if R.hud then R.hud.Refresh() end
  elseif what == "delete" then
    if not R.confirmDelete then
      -- A second press deletes: the ring cannot be brought back.
      R.confirmDelete = true
    else
      panel.id = nil
      R.DeleteRing(id)
      R.sub, R.parent, R.customizing, R.focus = nil, nil, nil, nil
      R.ClosePicker()
      R.Layout()
      if R.hud then R.hud.Refresh() end
      return
    end
  else
    R.ClosePicker()
    R.Layout()
    return
  end
  R.PaintRingOptions()
end

function R.BuildRingOptions()
  if R.ringPanel then return R.ringPanel end
  local p = CreateFrame("Frame", "UnrealUIRadialRingOptions", R.root)
  p:SetFrameStrata("FULLSCREEN_DIALOG")
  p:SetFrameLevel(R.root:GetFrameLevel() + 30)
  p:SetWidth(R.pickWidth)
  p:SetHeight(330)
  p:EnableMouse(true)
  if U.mobile then R.PanelFrame(p) end
  p.title = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  p.title:SetPoint("TOP", p, "TOP", 0, -20)

  -- A plain frame: a button here was a second stop for the pad cursor over
  -- the edit box (MuMu 2026-12-11).
  local field = CreateFrame("Frame", nil, p)
  field:SetWidth(260)
  field:SetHeight(R.pickButton)
  field:SetPoint("TOP", p, "TOP", 0, -52)
  R.PaintBox(R.Box(field), R.tabFill, R.tabEdge)
  local ok, edit = pcall(CreateFrame, "EditBox", "UnrealUIRadialRingName", field)
  if ok and edit then
    edit:SetWidth(240)
    edit:SetHeight(16)
    edit:SetPoint("CENTER", field, "CENTER", 0, 0)
    local font = U.G("GameFontHighlight")
    if font then pcall(edit.SetFontObject, edit, font) end
    pcall(edit.SetTextColor, edit, 1, 1, 1)
    pcall(edit.SetJustifyH, edit, "CENTER")
    pcall(edit.SetAutoFocus, edit, false)
    pcall(edit.SetMaxLetters, edit, R.nameMax)
    edit:SetScript("OnEnterPressed", function() R.SaveRingName() end)
    edit:SetScript("OnEscapePressed", function() pcall(edit.ClearFocus, edit) end)
    -- A tap anywhere on the box.
    pcall(edit.SetHitRectInsets, edit, -10, -10, -7, -7)
    edit.uuiPadArt = field
    p.edit = edit
  end

  local function Row(what, y)
    local b = R.BoxButton(p, 260, "", function() R.RingPress(what) end)
    b:SetPoint("TOP", p, "TOP", 0, y)
    p[what] = b
  end
  Row("who", -96)
  Row("when", -134)
  Row("hud", -172)
  Row("delete", -222)
  Row("done", -272)
  p.done.text:SetText(R.Text("RADIAL_DONE"))
  p:Hide()
  p:SetScript("OnHide", function()
    local open = p.id
    if open then R.SaveRingName() end
    p.id, R.confirmDelete = nil, nil
    if open and R.IsOpen() then R.Layout() end
  end)
  R.Special("UnrealUIRadialRingOptions")
  R.ringPanel = p
  return p
end

function R.OpenRingOptions()
  local id = R.SubRing(R.sub)
  if not id then return end
  R.ClosePicker()
  local p = R.BuildRingOptions()
  p.id = id
  R.openedAt = R.Now()
  if p.edit then pcall(p.edit.SetText, p.edit, R.RingName(id)) end
  R.PaintRingOptions()
  if not U.mobile then
    U.ModernWowMetalFrame(p, R.pickWidth, p:GetHeight(), true)
    U.ModernWowMetalFrameFill(p, R.fillBoost)
  end
  R.PlacePicker(p)
  p:Show()
end

function R.CloseRingOptions()
  local p = R.ringPanel
  if not p or not p:IsShown() then return end
  if p.id then R.SaveRingName() end
  p.id, R.confirmDelete = nil, nil
  p:Hide()
end

function R.RingOptionsShown()
  return R.ringPanel and R.ringPanel:IsShown() and true or false
end

-- The wheel itself, with a "+" on every free slot of all three pages.
function R.Customize(keepSub)
  if not R.IsOpen() and not R.Open() then return false end
  if not keepSub then R.sub, R.parent = nil, nil end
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
  btn:SetScript("OnClick", function()
    if not R.Swiped() then R.Trigger(slot) end
  end)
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
  -- No width or height: R.FitLabel breaks the lines itself.
  label:SetPoint("CENTER", icon, "CENTER", R.labelAt[slot][1], R.labelAt[slot][2])
  label:SetJustifyH("CENTER")
  label:SetJustifyV("MIDDLE")
  label.uuiIcon, label.uuiX, label.uuiY = icon, R.labelAt[slot][1], R.labelAt[slot][2]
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
  seg.zoom, seg.zoomTo = 1, 1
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
  dim:SetScript("OnClick", function()
    if not R.Swiped() then R.Close() end
  end)
  dim:Hide()
  R.shade = dim
  R.shadeTexture = shade -- R.Layout clears it on the minimap zoom page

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

  if U.mobile then
    R.BuildSwipe(root, header)
  else
    -- Desktop: a dot is clicked to show its page (R.PlaceDots places these).
    R.dotButtons = {}
    for n = 1, 3 do
      local index = n
      local b = CreateFrame("Button", nil, root)
      b:SetWidth(20)
      b:SetHeight(20)
      b:RegisterForClicks("LeftButtonUp")
      b:SetScript("OnClick", function() R.GoPage(R.PageList()[index]) end)
      b:Hide()
      R.dotButtons[n] = b
    end
  end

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
    b:SetScript("OnClick", function()
      if not R.Swiped() then R.Context(which) end
    end)
    b:SetScript("OnEnter", function()
      text:SetTextColor(R.white[1], R.white[2], R.white[3])
    end)
    b:SetScript("OnLeave", function()
      text:SetTextColor(R.gold[1], R.gold[2], R.gold[3])
    end)
    if U.mobile then R.ContextPlate(b) end
    R.context[n] = b
  end
  R.BuildLegend(root, context)

  for n = 1, R.slots do R.Segment(n) end

  -- Over the segments' middle: a tap there goes back, as the right stick's
  -- press cancels in Forever; with the "centre" option it repeats the last
  -- segment used, drawn there (OPie's CenterAction).
  local mid = CreateFrame("Button", nil, root)
  mid:SetWidth(R.centre)
  mid:SetHeight(R.centre)
  mid:SetPoint("CENTER", root, "CENTER", 0, R.discY)
  mid:RegisterForClicks("LeftButtonUp")
  mid:SetScript("OnClick", function()
    if not R.Swiped() then R.Hub() end
  end)
  local hubIcon = mid:CreateTexture(nil, "ARTWORK")
  hubIcon:SetPoint("CENTER", mid, "CENTER", 0, 0)
  hubIcon:Hide()
  -- The remembered segment's cooldown, drawn as a segment's (R.PaintCooldown).
  local hubCd = CreateFrame("Frame", nil, mid)
  hubCd:SetWidth(R.itemBox)
  hubCd:SetHeight(R.itemBox)
  hubCd:SetPoint("CENTER", hubIcon, "CENTER", 0, 0)
  local hubCdText = hubCd:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  hubCdText:SetPoint("CENTER", hubCd, "CENTER", 0, 0)
  hubCdText:Hide()
  R.hub = { btn = mid, icon = hubIcon, cd = hubCd, cdText = hubCdText }

  -- Runs only while the wheel is shown (a child of the hidden root is idle).
  local mover = CreateFrame("Frame", nil, root)
  mover:SetScript("OnUpdate", function()
    -- Off the clock: arg1 holds the last event's argument on some frames
    -- (scripts.onupdate_elapsed_only_via_arg1).
    local now = GetTime()
    local dt = now - (R.moverAt or now)
    R.moverAt = now
    R.cdElapsed = (R.cdElapsed or 0) + dt
    if R.cdElapsed >= R.cdPeriod then
      R.cdElapsed = 0
      local n
      for n = 1, R.slots do
        if R.seg[n].cdShown or R.seg[n].cdStart then R.PaintCooldown(R.seg[n]) end
      end
      local hub = R.hub
      if hub.cdShown or hub.cdStart then R.PaintCooldown(hub) end
    end
    if dt > 0.05 then dt = 0.05 end
    if R.closeT then
      R.CloseStep(dt)
      return
    end
    if R.zooming then R.ZoomStep(dt) end
    if not R.animT then return end
    R.animT = R.animT + dt
    if not R.AnimStep(R.animT) then R.animT = nil end
  end)

  root:SetScript("OnShow", function()
    R.moverAt, R.rootAt = nil, nil
    R.shade:Show()
  end)
  root:SetScript("OnHide", function()
    R.shade:Hide()
    R.sub, R.parent, R.hover, R.focus, R.notice = nil, nil, nil, nil, nil
    R.customizing, R.animT, R.closeT, R.zooming = nil, nil, nil, nil
    R.ClosePicker()
    R.Tip(nil)
    if R.onClose then pcall(R.onClose) end
  end)
  root:SetScript("OnMouseWheel", function(a, b)
    -- The client's pad cursor scrolls with the right stick's up / down
    -- (MuMu 2026-12-13): that stick points at segments (mobile/radialpad.lua),
    -- LB / RB turn the page.
    if R.Pad() then return end
    local delta = tonumber(b) or tonumber(arg1) or 0
    if delta > 0 then R.Turn(-1) elseif delta < 0 then R.Turn(1) end
  end)
  root:SetScript("OnUpdate", function()
    local now = GetTime()
    R.elapsed = R.elapsed + (now - (R.rootAt or now))
    R.rootAt = now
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

  R.EscapeCloses(true)
  return true
end

-- A window Escape (and a controller's B) hides.
function R.Special(name)
  local special = U.G("UISpecialFrames")
  if type(special) == "table" then table.insert(special, name) end
end

-- Escape closes the wheel (UISpecialFrames). It stays on that list with a
-- controller too: the client's pad cursor runs only over such a window, and
-- without it the left stick walked the character and never reached the wheel
-- (user 2026-12-12). The client's B also closes that list's windows (MuMu
-- 2026-12-11) while the wheel's B means "back one level" (R.Handle): the
-- mobile client keeps the client's B off the open wheel (mobile/radialpad.lua).
function R.EscapeCloses(on)
  local special = U.G("UISpecialFrames")
  if type(special) ~= "table" then return end
  local n
  for n = table.getn(special), 1, -1 do
    if special[n] == "UnrealUIRadial" then table.remove(special, n) end
  end
  if on then table.insert(special, "UnrealUIRadial") end
end

-- Swiping to another page (mobile) ---------------------------------------------

-- A moving touch sends no mouse event to any frame: the finger is read from
-- the cursor, which follows it (.claude-shared/mobile-client.md), so a swipe
-- works from anywhere on screen.
function R.CursorPos()
  local get = U.G("GetCursorPosition")
  if type(get) ~= "function" then return nil end
  local ok, x, y = pcall(get)
  x, y = ok and tonumber(x), ok and tonumber(y)
  if not x or not y then return nil end
  local scale = tonumber(UIParent:GetEffectiveScale()) or 1
  if scale <= 0 then scale = 1 end
  return x / scale, y / scale
end

R.swipeState = {}

-- true for the click a swipe's release may send, which must not close the
-- wheel or use a segment: the cursor is still where the swipe left it (a tap
-- elsewhere moves it first).
function R.Swiped()
  local s = R.swipeState
  if not s.done then return false end
  local x, y = R.CursorPos()
  if x ~= s.x or y ~= s.y then return false end
  s.done = false
  return true
end

-- Every frame while there is a page to turn to: one turn per touch, left for
-- the next page, right for the previous.
function R.SwipeStep()
  local s = R.swipeState
  local x, y = R.CursorPos()
  if not x or (x == s.x and y == s.y) then return end
  local now = GetTime()
  local jump = s.x and (x - s.x) * (x - s.x) + (y - s.y) * (y - s.y) or 0
  local fresh = not s.movedAt or now - s.movedAt >= R.swipeGap
    or jump > R.swipeJump * R.swipeJump
  s.x, s.y, s.movedAt = x, y, now
  if fresh then
    s.fromX, s.fromY, s.done = x, y, false
    return
  end
  if s.done or (R.picker and R.picker:IsShown()) then return end
  local dx, dy = x - s.fromX, y - s.fromY
  if math.abs(dx) >= R.swipeStep and math.abs(dx) > math.abs(dy) then
    s.done = true
    R.Turn(dx < 0 and 1 or -1)
  end
end

-- The strip under the title takes taps: its left half goes back, its right
-- half forward. The arrows and the dots take no touch of their own.
function R.BuildSwipe(root, header)
  local zone = CreateFrame("Button", nil, root)
  zone:SetWidth(300)
  zone:SetHeight(60)
  zone:SetPoint("TOP", header, "BOTTOM", 0, -2)
  zone:EnableMouse(true)
  zone:RegisterForClicks("LeftButtonUp")
  zone:SetScript("OnShow", function()
    local s = R.swipeState
    s.x, s.y = R.CursorPos()
    s.movedAt, s.done = nil, false
  end)
  zone:SetScript("OnClick", function()
    if R.Swiped() then return end
    local x = R.CursorPos()
    local centre = zone:GetCenter()
    local scale = tonumber(zone:GetEffectiveScale()) or 1
    local ui = tonumber(UIParent:GetEffectiveScale()) or 1
    centre = tonumber(centre)
    if not x or not centre or ui <= 0 then return end
    R.Turn(x < centre * scale / ui and -1 or 1)
  end)
  zone:SetScript("OnUpdate", function() R.SwipeStep() end)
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
    { R.legend, 0.66, 0.25 },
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
  seg.k = k
  local scale = (0.35 + 0.65 * OutBack(k)) * seg.zoom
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
  local n
  -- Sizes start over; a pre-lit segment (R.PreLight) still grows.
  for n = 1, R.slots do R.seg[n].zoom = 1 end
  R.zooming = true
  R.animT = 0
  R.AnimStep(0)
end

-- The lit segment grows, the others come back to size (OPie's MIScale).
function R.Zoom(lit)
  local n
  for n = 1, R.slots do
    local seg = R.seg[n]
    local to = n == lit and R.zoom or 1
    if seg.zoomTo ~= to then
      seg.zoomTo = to
      R.zooming = true
    end
  end
end

function R.ZoomStep(dt)
  local moving
  local n
  for n = 1, R.slots do
    local seg = R.seg[n]
    local zoom, to = seg.zoom, seg.zoomTo
    if zoom ~= to then
      local step = dt * R.zoomSpeed
      if zoom < to then
        zoom = zoom + step
        if zoom > to then zoom = to end
      else
        zoom = zoom - step
        if zoom < to then zoom = to end
      end
      seg.zoom = zoom
      R.AnimSegment(n, seg.k or 1)
      if zoom ~= to then moving = true end
    end
  end
  R.zooming = moving
end

-- Closing: the wheel shrinks a little and fades with the dim screen, then
-- hides. The window a segment opened is already up under it.
function R.CloseStep(dt)
  R.closeT = R.closeT + dt
  local k = Clamp01(R.closeT / R.closeTime)
  if k >= 1 then
    R.closeT = nil
    R.root:Hide()
    return
  end
  local left = 1 - OutCubic(k)
  R.root:SetAlpha(left)
  R.shade:SetAlpha(left)
  R.root:SetScale((R.baseScale or 1) * (R.closeTo + (1 - R.closeTo) * left))
end

-- State ---------------------------------------------------------------------

-- A controller drives the wheel: its focus shows and button hints appear.
-- The client's file points this at its own detection.
function R.Pad()
  return false
end

-- Draws pad button `id` on a texture; the client's file that has the pad
-- sets it, so it is only called while R.Pad() is true.
function R.PadGlyph() end

R.glyphSize, R.glyphGap = 57, 4

-- Controller buttons are always shown as their glyph, never named in text
-- (.claude/rules/unreal-ui.md). Puts `id`'s glyph on `b`; nil hides it.
function R.Glyph(b, id, point, to, toPoint, x)
  local glyph = b.glyph
  if not id then
    if glyph then glyph:Hide() end
    return
  end
  if not glyph then
    glyph = b:CreateTexture(nil, "OVERLAY")
    glyph:SetWidth(R.glyphSize)
    glyph:SetHeight(R.glyphSize)
    b.glyph = glyph
  end
  glyph:ClearAllPoints()
  glyph:SetPoint(point, to, toPoint, x, 0)
  R.PadGlyph(glyph, id)
  glyph:Show()
end

-- A context row: its label, with the glyph of the button that runs it on the
-- left and the pair centred.
function R.ContextLabel(b, id, label)
  b.text:ClearAllPoints()
  b.text:SetPoint("CENTER", b, "CENTER",
    id and (R.glyphSize + R.glyphGap) / 2 or 0, 0)
  b.text:SetText(label)
  R.Glyph(b, id, "RIGHT", b.text, "LEFT", -R.glyphGap)
end

-- A wheel on its way out takes no more input and counts as closed.
function R.IsOpen()
  return R.root and not R.closeT and Truthy(R.root:IsShown()) or false
end

-- The scale at which the whole wheel takes R.fill of the screen's height.
function R.FitScale()
  local screen = tonumber(UIParent:GetHeight()) or 768
  return screen * R.fill / (R.top + R.bottom)
end

function R.Scale()
  local scale = R.FitScale() * R.UserScale()
  if scale < 0.4 then scale = 0.4 elseif scale > 2.5 then scale = 2.5 end
  R.baseScale = scale
  R.root:SetScale(scale)
  R.LabelFont()
end

function R.Within(value, low, high)
  if low > high then return (low + high) / 2 end
  if value < low then return low elseif value > high then return high end
  return value
end

-- Where the disc's centre goes, in UIParent units: under the pointer with
-- "atMouse" (desktop), kept whole on the screen; nil for the screen centre.
function R.MousePoint()
  -- With a controller the mouse rests anywhere: the wheel keeps its place.
  if U.mobile or R.Pad() or not R.Option("atMouse") then return nil end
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
  -- Mobile: where the player dragged it (mobile/radial.lua).
  if not x and R.SavedPoint then x, y = R.SavedPoint() end
  if x then
    anchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
  else
    anchor:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
end

function R.Layout()
  -- Done customizing on a ring page left empty: back to one that is shown.
  local ring = R.SubRing(R.sub)
  if ring and not R.customizing and not R.RingPageFilled(ring, R.ringPage) then
    R.ringPage = R.RingPages(ring)[1]
  end
  local slots = R.Slots(R.sub or R.page)
  R.items = slots
  R.confirmDelete = nil
  -- No dimming while zooming: the minimap has to be seen.
  if R.shadeTexture then
    R.shadeTexture:SetVertexColor(0, 0, 0, R.sub == "minimapzoom" and 0 or R.dim)
  end
  R.PaintHeader()
  R.Refresh()
  if not R.focus then R.PreLight() end
end

-- The title, or for a moment the reason a greyed-out segment did nothing.
-- Forever writes that reason to UIErrorsFrame; here the wheel's dim screen
-- and header sit over it, so the header carries it instead.
function R.PaintHeader()
  if not R.header then return end
  local color = R.notice and R.red or R.white
  local title = R.customizing
    and (R.sub == "questitems" and "RADIAL_QUEST_HIDE"
      or (R.Pad() and "RADIAL_CUSTOMIZE_PAD" or "RADIAL_CUSTOMIZE"))
    or (R.sub and R.subTitle[R.sub] or "RADIAL_TITLE")
  local ring = R.SubRing(R.sub)
  R.header:SetText(R.notice or (ring and R.RingName(ring)) or R.Text(title))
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
  -- Never over the picker: the wheel's light can be painted again under it.
  local entry = slot and not R.pickSlot and R.items[slot]
  local lines
  if entry and type(entry.tooltip) == "function" and R.Option("tips") then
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
  local pages = R.PageList()
  local count = table.getn(pages)
  local show = count > 1
  if R.swipe then
    if show then R.swipe:Show() else R.swipe:Hide() end
  end
  local n
  local wheel = art.wheel
  for n = 1, 3 do
    local dot = R.dots[n]
    local page = pages[n]
    local button = R.dotButtons and R.dotButtons[n]
    if button then
      if show and page then
        button:ClearAllPoints()
        button:SetPoint("CENTER", R.header, "BOTTOM", (n - (count + 1) / 2) * 20, -31)
        button:Show()
      else
        button:Hide()
      end
    end
    if show and page then
      local on = page == R.CurrentPage()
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
      b.text:SetText(pad and "" or (n == 1 and "<" or ">"))
      R.Glyph(b, pad and (n == 1 and "LB" or "RB") or nil,
        "CENTER", b, "CENTER", 0)
      b:Show()
    else
      b:Hide()
    end
  end
end

R.plateMid, R.padRowGap = 1, 42

function R.PaintContext()
  local pad = R.Pad()
  local top, middle, last = R.context[1], R.context[2], R.context[3]
  local b, x, y, back
  if pad then b, x, y, back = "B", "X", "Y", "BACK" end
  -- The plate's dark band is 124 high, centred R.plateMid above the art's
  -- centre (user 2026-12-13: 50 apart, the rows overran it). A pad's rows sit
  -- R.padRowGap apart, their glyphs' circles just clear; three of them (the
  -- main wheel) about the band's centre, two (a page, Customize) either side.
  local three = pad and not R.sub and not R.customizing
  local mid, step = R.plateMid, pad and R.padRowGap or 40
  local first, second, third = mid + step, mid, mid - step
  if pad and not three then first, second = mid + step / 2, mid - step / 2 end
  top:ClearAllPoints()
  top:SetPoint("CENTER", R.contextArt, "CENTER", 0, first)
  middle:ClearAllPoints()
  middle:SetPoint("CENTER", R.contextArt, "CENTER", 0, second)
  last:ClearAllPoints()
  last:SetPoint("CENTER", R.contextArt, "CENTER", 0, third)
  if R.customizing then
    R.ContextLabel(top, b, R.Text("RADIAL_DONE"))
    if R.SubRing(R.sub) then
      R.ContextLabel(middle, x, R.Text("RADIAL_RING_OPTIONS"))
    elseif R.sub == "questitems" then
      R.ContextLabel(middle, x, R.Text("RADIAL_QUEST_SHOW_ALL"))
    else
      R.ContextLabel(middle, x, R.Text("RADIAL_RESET"))
    end
    middle:Show()
    -- Mobile: its place and size, in edit mode. Pointing only: edit mode drags.
    if R.OpenLayout and not pad and not R.sub then
      R.ContextLabel(last, nil, R.Text("RADIAL_MOVE_SIZE"))
      last:Show()
    else
      last:Hide()
    end
  elseif R.sub then
    local ring = R.SubRing(R.parent)
    R.ContextLabel(top, b, ring and R.RingName(ring) or R.Text("RADIAL_TITLE"))
    local mine = R.SubRing(R.sub)
    R.ContextLabel(middle, x, R.Text("RADIAL_CUSTOMIZE_BUTTON"))
    -- On the quest items page it hides and shows them.
    if mine or R.sub == "questitems" or R.sub == "emotes" then
      middle:Show()
    else
      middle:Hide()
    end
    last:Hide()
  else
    R.ContextLabel(top, y, R.Text("RADIAL_EMOTES"))
    R.ContextLabel(middle, x, R.Text("RADIAL_SIT"))
    middle:Show()
    R.ContextLabel(last, back, R.Text("RADIAL_CUSTOMIZE_BUTTON"))
    last:Show()
  end
  top.text:SetTextColor(R.gold[1], R.gold[2], R.gold[3])
  middle.text:SetTextColor(R.gold[1], R.gold[2], R.gold[3])
  last.text:SetTextColor(R.gold[1], R.gold[2], R.gold[3])
  R.PaintLegend()
end

-- Pad legend on the bottom plate's two ends (user request 2026-12-13): the
-- right stick picks (its 4-way glyph: the left-right and up-down ones on one
-- spot), D-pad left / right step. Each glyph is a texture beside its text
-- (.claude/rules/unreal-ui.md). No mouse: the pad cursor stays on its
-- hub (mobile/radial.lua).
R.legendGlyph, R.legendGap, R.legendX = R.glyphSize, 4, 200
-- The stick's art leaves more room around its circle: drawn larger (size).
R.legendPick = { { "RSH", "RSV", size = 64 } }
R.legendStep = { { "DL" }, { "DR" } }
R.legendZoom = { { "RSV", size = 64 } } -- the zoom page, instead of pick

-- `layout`: one list of glyph ids per place, drawn stacked there.
function R.LegendItem(parent, layout)
  local item = { glyphs = {}, layout = layout }
  local n, k
  for n = 1, table.getn(layout) do
    item.glyphs[n] = {}
    for k = 1, table.getn(layout[n]) do
      local t = parent:CreateTexture(nil, "OVERLAY")
      t:SetWidth(layout[n].size or R.legendGlyph)
      t:SetHeight(layout[n].size or R.legendGlyph)
      item.glyphs[n][k] = t
    end
  end
  item.text = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  item.text:SetTextColor(R.gold[1], R.gold[2], R.gold[3])
  return item
end

function R.BuildLegend(root, plate)
  local legend = CreateFrame("Frame", nil, root)
  legend:SetAllPoints(plate)
  legend:Hide()
  legend.pick = R.LegendItem(legend, R.legendPick)
  legend.step = R.LegendItem(legend, R.legendStep)
  legend.zoom = R.LegendItem(legend, R.legendZoom)
  R.legend = legend
end

function R.ShowLegend(item, on)
  local method = on and "Show" or "Hide"
  item.text[method](item.text)
  local n, k
  for n = 1, table.getn(item.glyphs) do
    for k = 1, table.getn(item.glyphs[n]) do
      local t = item.glyphs[n][k]
      t[method](t)
    end
  end
end

-- Glyphs then text, the pair centred on `x` from the plate's centre.
function R.PlaceLegend(item, x, label)
  local text, glyphs, layout = item.text, item.glyphs, item.layout
  local count = table.getn(glyphs)
  text:SetText(label)
  local width = count * R.legendGlyph + R.legendGap
    + (tonumber(text:GetStringWidth()) or 0)
  local left = x - width / 2
  local n, k
  for n = 1, count do
    for k = 1, table.getn(glyphs[n]) do
      local t = glyphs[n][k]
      t:ClearAllPoints()
      t:SetPoint("CENTER", R.legend, "CENTER", left + (n - 0.5) * R.legendGlyph,
        R.plateMid)
      R.PadGlyph(t, layout[n][k])
    end
  end
  text:ClearAllPoints()
  text:SetPoint("LEFT", R.legend, "CENTER", left + count * R.legendGlyph + R.legendGap,
    R.plateMid)
end


function R.PaintLegend()
  local legend = R.legend
  if not legend then return end
  if not R.Pad() then
    legend:Hide()
    return
  end
  local zoom = R.sub == "minimapzoom"
  R.ShowLegend(legend.pick, not zoom)
  R.ShowLegend(legend.zoom, zoom)
  if zoom then
    R.PlaceLegend(legend.zoom, -R.legendX, R.Text("RADIAL_LEGEND_ZOOM"))
  else
    R.PlaceLegend(legend.pick, -R.legendX, R.Text("RADIAL_LEGEND_PICK"))
  end
  R.PlaceLegend(legend.step, R.legendX, R.Text("RADIAL_LEGEND_STEP"))
  legend:Show()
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
  if not R.root or R.closeT then return end
  -- Customizing and an empty slot keep their names: they have nothing else.
  local names = R.customizing or R.Option("labels")
  local ring = R.SubRing(R.sub)
  local sleeping = ring and not R.RingNow(ring) or false
  local slot
  for slot = 1, R.slots do
    local seg, entry = R.seg[slot], R.items[slot]
    seg.count:Hide()
    if entry and entry.placeholder then
      seg.icon:Hide()
      R.FitLabel(seg.label, R.Text(entry.label))
      seg.label:SetTextColor(R.grey[1], R.grey[2], R.grey[3])
      seg.off:Hide()
      seg.btn:Show()
      seg.enabled = true
    elseif entry then
      local open = not R.customizing and R.IsOpenEntry(entry)
      local enabled
      if R.customizing then
        enabled = not entry.hidden
      else
        enabled = not sleeping and R.Enabled(entry)
      end
      seg.icon:Show()
      R.PaintIcon(seg, entry, open)
      local tint = enabled and R.white or R.grey
      seg.icon:SetVertexColor(tint[1], tint[2], tint[3])
      R.FitLabel(seg.label, names and R.Label(entry) or "")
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

-- A label breaks only between words, with its own line breaks. The client's
-- wrapping broke inside a word ("Hearthston/e") and cut a second line to
-- "Game M..." (MuMu 2026-12-11), so the label has no width of its own. Lines
-- are measured on R.measure: GetStringWidth is clamped to a set width on this
-- client (widgets.fontstring_stringwidth_clamped_by_setwidth).
function R.TextWidth(text)
  local m = R.measure
  if not m then
    m = R.root:CreateFontString(nil, "BACKGROUND", R.labelFonts[R.labelSize or "normal"])
    m:SetPoint("CENTER", R.root, "CENTER", 0, 0)
    m:SetAlpha(0)
    R.measure = m
  end
  m:SetText(text)
  local ok, w = pcall(m.GetStringWidth, m)
  return ok and tonumber(w) or 0
end

function R.FitLabel(label, text)
  text = text or ""
  -- R.Refresh runs on a timer while the wheel is open: measure on change only.
  if label.uuiFitText == text and label.uuiFitSize == R.labelSize then return end
  label.uuiFitText, label.uuiFitSize = text, R.labelSize
  local width = R.labelWidth * (R.labelGrow or 1)
  local lines, line, word
  for word in (string.gmatch or string.gfind)(text, "%S+") do
    local longer = line and (line .. " " .. word)
    if not line then
      line = word
    elseif R.TextWidth(longer) > width then
      lines = lines and (lines .. "\n" .. line) or line
      line = word
    else
      line = longer
    end
  end
  if lines then line = lines .. "\n" .. line end
  label:SetText(line or "")
  -- Two large lines under an icon would touch it: move them down.
  local drop = lines and label.uuiY < 0 and R.labelDrops[R.labelSize or "normal"] or 0
  label:SetPoint("CENTER", label.uuiIcon, "CENTER", label.uuiX, label.uuiY - drop)
end

-- Small wheels ("Wheel size" under R.labelSmall) draw their labels in a
-- larger font, so the text stays readable when the whole wheel shrinks
-- (labels were hard to read at 50 % on a phone, MuMu 2026-12-11).
R.labelSmall = 0.75
R.labelFonts = { normal = "GameFontNormalSmall", small = "GameFontNormalLarge" }
R.labelGrows = { normal = 1, small = 1.4 }
R.labelDrops = { normal = 6, small = 8 }

function R.LabelFont()
  local size = R.UserScale() < R.labelSmall and "small" or "normal"
  if R.labelSize == size then return end
  R.labelSize, R.labelGrow = size, R.labelGrows[size]
  local font = U.G(R.labelFonts[size])
  if not font then return end
  if R.measure then pcall(R.measure.SetFontObject, R.measure, font) end
  local n
  for n = 1, R.slots do
    local label = R.seg[n] and R.seg[n].label
    if label then pcall(label.SetFontObject, label, font) end
  end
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
    hub.cdStart, hub.cdDur = nil, nil
    R.PaintCooldown(hub)
    return
  end
  R.PaintIcon(hub, entry, false)
  local tint = R.Enabled(entry) and R.white or R.grey
  hub.icon:SetVertexColor(tint[1], tint[2], tint[3])
  hub.icon:Show()
  hub.cdStart, hub.cdDur = R.Cooldown(entry)
  R.PaintCooldown(hub)
end

-- The wedge under the pointer, or the controller's focus.
function R.Light()
  if R.closeT then return end
  local slot = R.Pad() and R.focus or R.hover or R.focus
  local seg = slot and R.seg[slot]
  if not seg or not R.items[slot] then
    R.light:Hide()
    R.Zoom(nil)
    R.Tip(nil)
    return
  end
  R.Zoom(slot)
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

-- One A press on a pad reaches the wheel twice in the same frame: R.Handle,
-- then the client cursor's own click on a segment (MuMu 2026-12-11). So a page
-- that has just opened takes no press for R.pressGap seconds.
R.pressGap = 0.2

function R.Trigger(slot)
  if R.closeT then return end
  if R.openedAt and R.Now() - R.openedAt < R.pressGap then return end
  local entry = R.items[slot]
  if not entry then return end
  if R.customizing then
    if R.sub == "questitems" then
      R.ToggleQuestHidden(entry.questId)
      R.openedAt = R.Now() -- one pad press can arrive twice (R.pressGap)
      R.Layout()
    else
      R.OpenPicker(slot)
    end
    return
  end
  local ring = R.SubRing(R.sub)
  if ring and not R.RingNow(ring) then
    R.Notice(R.Text("RADIAL_RING_NOT_NOW"))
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
  if not config then return end
  if type(config.lastAt) ~= "table" then config.lastAt = {} end
  config.lastAt[R.LastAtKey()] = slot -- R.PreLight
  if entry.keepOpen then return end
  local ring = R.SubRing(R.sub)
  local key
  if R.sub == "emotes" then
    key = R.EmoteKeyAt(slot)
    key = key and ("emote:" .. key)
  elseif entry.key then
    key = "seg:" .. entry.key
  elseif not R.sub then
    key = R.KeyAt(R.page, slot)
    key = key and ("seg:" .. key)
  elseif ring and R.RingKey(ring, slot) then
    key = "seg:" .. R.RingKey(ring, slot)
  end
  if key then config.last = key end
end

-- Option "light": a page opens with the segment last used there already lit.
-- Not on the quest item and travel pages, whose slots change with the bags.
function R.PreLight()
  R.moved = nil
  if not R.Option("light") or R.customizing then return end
  if R.sub == "questitems" or R.sub == "travel" then return end
  local lastAt = R.Option("lastAt")
  local slot = lastAt and lastAt[R.LastAtKey()]
  if slot and R.items[slot] then
    R.focus = slot
    R.Light()
  end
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
  if R.closeT then return end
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
-- Controller only. A touch hold on the HUD icon sends press and release
-- together ~0.44 s in and nothing when the finger lifts (MuMu 2026-12-01,
-- 2026-12-10), so a "let go on a segment" by touch cannot be seen; the HUD
-- icon's pointer version was taken out (RADIAL_ROADMAP.md, 2026-12-11).
function R.Release()
  if not R.IsOpen() or not R.Option("release") or R.customizing then return false end
  -- The stick has zoomed already: letting go must not step once more.
  if R.sub == "minimapzoom" then return false end
  if not R.moved or not R.focus or not R.items[R.focus] then return false end
  R.Trigger(R.focus)
  return true
end

-- A page of the wheel's own ("emotes", "questitems"); B or the hub goes back.
function R.OpenSub(name)
  R.parent = R.SubRing(R.sub) and R.sub or nil
  R.openedAt = R.Now()
  R.sub = name
  R.zoomWait = true -- R.ZoomStick
  -- A ring opens on its first page with something; coming back keeps the page.
  local ring = R.SubRing(name)
  if ring then R.ringPage = R.RingPages(ring)[1] end
  R.focus, R.hover = nil, nil
  R.ClosePicker()
  R.Layout()
end

function R.OpenEmotes()
  R.OpenSub("emotes")
end

-- An empty ring opens ready to fill.
function R.OpenRing(id)
  if not R.HasRing(id) or not R.RingForMe(id) then return false end
  R.OpenSub("ring:" .. id)
  if not R.customizing and not R.RingFilled(id) then
    R.customizing = true
    R.Layout()
  end
  return true
end

-- The two context actions under the wheel (top: emotes, bottom: sit).
function R.Context(which)
  if R.closeT then return end
  if R.customizing then
    if which == 1 then
      R.EndCustomize()
    elseif which == 3 then
      if R.OpenLayout and not R.sub then R.OpenLayout() end
    elseif R.SubRing(R.sub) then
      R.OpenRingOptions()
    elseif R.sub == "questitems" then
      R.ShowQuestItems()
    else
      R.Reset(R.sub and "emotes" or "slots")
    end
  elseif R.sub then
    if which ~= 2 then
      R.Back()
    elseif R.sub == "emotes" or R.sub == "questitems" or R.SubRing(R.sub) then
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
  if R.pickSlot or R.RingOptionsShown() then
    R.ClosePicker()
  elseif R.customizing then
    R.EndCustomize()
  elseif R.sub then
    -- A page opened from a ring goes back to that ring.
    R.sub, R.parent, R.focus = R.parent, nil, nil
    R.Layout()
  else
    R.Close()
  end
end

function R.Turn(step)
  if R.closeT then return end
  local pages = R.PageList()
  local count = table.getn(pages)
  if count < 2 then return end
  R.ClosePicker()
  local at, n = 1, nil
  for n = 1, count do
    if pages[n] == R.CurrentPage() then at = n end
  end
  at = at + step
  if at < 1 then at = count elseif at > count then at = 1 end
  R.GoPage(pages[at])
end

function R.GoPage(page)
  if R.closeT or not page or page == R.CurrentPage() then return end
  if R.SubRing(R.sub) then
    R.ringPage = page
  elseif R.sub then
    return
  else
    R.page = page
  end
  R.ClosePicker()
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
  R.customizing, R.closeT = nil, nil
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
  R.sub, R.parent, R.hover, R.focus, R.notice = nil, nil, nil, nil, nil
  R.CloseGameMenu()
  R.EscapeCloses(true)
  R.Scale()
  R.Place()
  R.Layout()
  R.AnimStart()
  R.root:Show()
  if R.onOpen then pcall(R.onOpen) end
  return true
end

function R.Close()
  if not R.IsOpen() then return end
  -- Out of Escape's list at once: a segment's window (the Game Menu) closes
  -- every window on that list before it opens.
  R.EscapeCloses(false)
  R.ClosePicker()
  R.Tip(nil)
  R.animT = nil
  R.closeT = 0
end

function R.Toggle()
  if R.IsOpen() then R.Close() else R.Open() end
end

-- Controller ----------------------------------------------------------------

-- The right stick picks the segment it points at, as Forever's stick does
-- (GamepadRadial ProcessInput: the 45 degree sector of the stick's angle).
-- The mobile client reads the stick through its pad cursor
-- (mobile/radialpad.lua) and hands the slot that way here; the left stick picks
-- nothing (user 2026-12-13). An empty slot lights
-- nothing; the focus stays for A (or Start's release).
function R.StickDir(slot)
  if not R.IsOpen() or R.closeT then return end
  if not R.items[slot] then slot = nil end
  if slot == R.focus then return end
  if slot then R.moved = true end
  R.focus = slot
  R.Light()
end

-- D-pad right / left: the focus one segment clockwise (-1) or
-- counter-clockwise (1), skipping empty slots; with none, the top one first.
-- A sure step after the stick's rough pick (user request 2026-12-13).
function R.StepFocus(sense)
  local slot, n = R.focus, nil
  for n = 1, R.slots do
    if slot then
      slot = math.mod(slot - 1 + sense + R.slots, R.slots) + 1
    else
      slot = 3
    end
    if R.items[slot] then
      R.StickDir(slot)
      return
    end
  end
end

-- A pad button while the wheel is open; true when the wheel took it.
function R.Handle(id, down)
  if not R.IsOpen() then return false end
  if id == "START" then return false end
  if not down then return true end
  -- The picker is the client's pad cursor's: it moves and presses. B is taken
  -- here, the client's kept off the wheel (mobile/radialpad.lua); LB / RB turn
  -- its tabs.
  if R.pickSlot then
    if id == "B" then
      R.padBackAt = GetTime()
      R.ClosePicker()
      R.Layout()
    elseif id == "LB" then
      R.PickTurn(-1)
    elseif id == "RB" then
      R.PickTurn(1)
    end
    return true
  end
  -- The ring options are the cursor's too, and its B hides them (their
  -- OnHide). Closing them here first made that B open the Game Menu (MuMu
  -- 2026-12-11).
  if R.RingOptionsShown() then return true end
  if id == "DR" then
    R.StepFocus(-1)
  elseif id == "DL" then
    R.StepFocus(1)
  elseif id == "A" then
    if R.focus then R.Trigger(R.focus) end
  elseif id == "B" then
    R.padBackAt = GetTime() -- the client's own B follows (mobile/radialpad.lua)
    R.Back()
  elseif id == "LB" then
    R.Turn(-1)
  elseif id == "RB" then
    R.Turn(1)
  elseif id == "Y" then
    if not R.sub then R.OpenEmotes() end
  elseif id == "X" then
    R.Context(2) -- sit, a page's Customize, or Reset while customizing
  elseif id == "BACK" then
    if not R.sub and not R.customizing then R.Context(3) end
  end
  return true
end
