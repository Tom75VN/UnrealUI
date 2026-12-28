-- unrealUI :: mobile/craft.lua
--
-- Mobile client: a fullscreen crafting window for the TradeSkill and Craft
-- (Enchanting, Beast Training) sessions, with the features of the desktop
-- Modern WoW window (modules/professions.lua) in the trainer's mobile design
-- (user request 2026-12-04, screenshot of the client's own window).
-- Header: profession icon, name, one button per profession with a recipe
-- window (to switch) and rank bar. Left: difficulty and reagent
-- filters, the client's subclass and slot filters (TradeSkill only: no such
-- API is documented for Craft), search and the recipe list. Right: the recipe over
-- the profession's art -- requirements, cooldown, description, reagents,
-- item stats, tracking -- and Create All / count / Create.
--
-- Data rules (list, filters, search, tools, stats) are modules/professions.lua's
-- and the colours / art cells repeat M.modernWow.professions; keep in step.
--
-- The client's TradeSkillFrame / CraftFrame stays shown but at alpha 0 and off
-- screen, as the trainer's (trainer.lua TR.Conceal): hiding it would end the
-- session. That the mobile windows are these two frames is inferred; the
-- TradeSkill and Crafting APIs are documented, not runtime-verified on mobile.
--
-- Folding is this window's own and the client's categories are kept expanded:
-- collapsing them shifts every list index and can loop the client
-- (professions.header_selection_toggle_loop_freezes_client).
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local QJ = M.questJournal
local SB = M.spellbook
if not QJ or not QJ.Client or not SB or not M.scroll or not M.professions then return end
local Client = QJ.Client

local CR = {}
M.craft = CR

CR.NAME = "UnrealUIMobileCraft"
CR.INTERVAL = 0.25
CR.MAX_COUNT = 99
CR.ART = "Interface\\AddOns\\unrealUI\\media\\Textures\\modern-wow\\ui\\profession\\"

-- Design units (Client.MOBILE_JOURNAL: 941-high screen).
CR.SPEC = {
  LEFT_SHARE = 0.46,
  RANK_WIDTH = 520, RANK_HEIGHT = 28, RANK_SIZE = 25, RANK_MIN = 240,
  RANK_SWITCH = 340, TITLE_MIN_SIZE = 30, -- with the switcher in the header
  -- Header switcher: a slot, its icon (the open profession's is larger) and
  -- the frames and halo as multiples of the icon.
  PROF_SIZE = 60, PROF_GAP = 28, PROF_SEP = 38, PROF_ICON = 56, PROF_CURRENT = 66,
  PROF_RIM = 1.09, PROF_GOLD = 1.26, PROF_GLOW = 1.75, PROF_LINE = 84, PROF_LINE_WIDTH = 16,
  CHIP_TOP = 132, CHIP_HEIGHT = 62, CHIP_INSET = 20, CHIP_GAP = 12, CHIP_SIZE = 27,
  HAVE_WEIGHT = 1.6, CHIP_PAD = 20, CHIP_MIN_SIZE = 18,
  FILTER_TOP = 222, FILTER_HEIGHT = 52, FILTER_GAP = 12, FILTER_INSET = 28, FILTER_SIZE = 24,
  SUBCLASS_SHARE = 0.37, SLOT_SHARE = 0.31, DROP_TEXT_X = 18, DROP_ARROW = 28,
  MENU_ROW = 54, MENU_PAD = 14, MENU_GAP = 6, MENU_WIDTH = 320, MENU_CHECK = 30,
  SECTION_X = 8, FILTER_BAND_TOP = 202, FILTER_BAND_HEIGHT = 92,
  LIST_BAND_TOP = 310, LIST_BAND_BOTTOM = 8, BAND_FADE = 160,
  GRID_TOP = 326, GRID_LEFT = 24, GRID_RIGHT = 62, GRID_BOTTOM = 26, SCROLL_RIGHT = 26,
  ROW_HEIGHT = 76, ROW_GAP = 8, ROW_ICON_PAD = 10, ROW_SIZE = 28, ROW_TEXT_GAP = 14,
  HEADER_HEIGHT = 58, HEADER_ICON = 32, HEADER_ICON_X = 18, HEADER_TEXT_X = 62, HEADER_SIZE = 28,
  GLYPH_WIDTH = 22, GLYPH_HEIGHT = 26, CHECK = 30,
  CARD_TOP = 132, CARD_INSET = 18, PAGE_PAD = 12, PAD = 22,
  ICON = 112, NAME_SIZE = 40, LINE_SIZE = 26, BODY_SIZE = 26, LINE_GAP = 8,
  SECTION_GAP = 18, HEADING_SIZE = 32,
  TRACK_WIDTH = 330, TRACK_HEIGHT = 56, TRACK_BOX = 40, TRACK_SIZE = 25,
  REAGENT_HEIGHT = 72, REAGENT_ICON = 58, REAGENT_GAP_X = 16, REAGENT_GAP_Y = 12,
  REAGENT_SIZE = 25, MAX_REAGENTS = 8,
  STAT_SIZE = 25, STAT_GAP = 4, STAT_PAD = 18, MAX_STATS = 30,
  ACTION_HEIGHT = 84, ACTION_BOTTOM = 20, ACTION_SIZE = 32, ACTION_GAP = 12,
  STEP_WIDTH = 78, COUNT_WIDTH = 90, COUNT_SIZE = 36,
  PROGRESS_HEIGHT = 24, PROGRESS_GAP = 13, PROGRESS_SIZE = 23,
  POINTS_SIZE = 28, EMPTY_SIZE = 30,
  BANNER_WIDTH = 760, BANNER_HEIGHT = 96, BANNER_TOP = 90,
}

-- Texels of the 2048x1024 professions atlas.
CR.CELLS = {
  rankBackground = { 611, 1062, 769, 798 },
  rankBorder = { 1359, 1810, 133, 162 },
  skillEasy = { 524, 537, 55, 70 },
  skillMedium = { 604, 617, 55, 70 },
  skillOptimal = { 539, 552, 55, 70 },
}
-- The painted part of each 1024x1024 background.
CR.ART_RECT = { 1, 1, 676, 549 }

CR.DIFFICULTY = {
  optimal = { 1.00, 0.50, 0.25 },
  medium = { 1.00, 1.00, 0.00 },
  easy = { 0.25, 0.75, 0.25 },
  trivial = { 0.55, 0.55, 0.55 },
}
CR.GLYPH = { optimal = "skillOptimal", medium = "skillMedium", easy = "skillEasy" }
CR.FILTERS = {
  { kind = "optimal", key = "showOptimal", label = "MOBILE_CRAFT_ORANGE" },
  { kind = "medium", key = "showMedium", label = "MOBILE_CRAFT_YELLOW" },
  { kind = "easy", key = "showEasy", label = "MOBILE_CRAFT_GREEN" },
  { kind = "trivial", key = "showTrivial", label = "MOBILE_CRAFT_GRAY" },
}
-- The client's own list filters: index 0 is "all", else one entry of `list`.
CR.DROPS = {
  { key = "subclass", list = "GetTradeSkillSubClasses", get = "GetTradeSkillSubClassFilter",
    set = "SetTradeSkillSubClassFilter", global = "ALL_SUBCLASSES",
    label = "MOBILE_CRAFT_ALL_SUBCLASSES", share = "SUBCLASS_SHARE" },
  { key = "slot", list = "GetTradeSkillInvSlots", get = "GetTradeSkillInvSlotFilter",
    set = "SetTradeSkillInvSlotFilter", global = "ALL_INVENTORY_SLOTS",
    label = "MOBILE_CRAFT_ALL_SLOTS", share = "SLOT_SHARE" },
}
-- Professions that have a recipe window (Mining's is Smelting).
CR.SWITCHABLE = {
  alchemy = true, blacksmithing = true, enchanting = true, engineering = true,
  leatherworking = true, tailoring = true, mining = true, cooking = true,
  firstaid = true, poisons = true,
}
CR.SMELTING_ICON = "spell_fire_flameblades"
-- Case as on disk: the Android client matches addon paths case-sensitively.
CR.SWITCH_ART = {
  glow = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\craft\\uui-mobilecraft-prof-glow",
  divider = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\craft\\uui-mobilecraft-prof-divider",
  rim = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\character\\equipment-slot-border",
}
CR.BACKGROUNDS = {
  alchemy = "background-art-alchemy", blacksmithing = "background-art-blacksmithing",
  cooking = "background-art-cooking", enchanting = "background-art-enchanting",
  engineering = "background-art-engineering", leatherworking = "background-art-leatherworking",
  mining = "background-art-mining", tailoring = "background-art-tailoring",
  poisons = "background-art-alchemy",
}
CR.FILLS = {
  alchemy = "fx-alchemy", blacksmithing = "fx-blacksmithing", cooking = "fx-cooking",
  enchanting = "fx-enchanting", engineering = "fx-engineering",
  leatherworking = "fx-leatherworking", mining = "fx-mining", tailoring = "fx-tailoring",
  poisons = "fx-alchemy", beasttraining = "fx-skinning",
}

CR.KINDS = {
  trade = {
    host = "TradeSkillFrame", close = "CloseTradeSkill",
    count = "GetNumTradeSkills", selected = "GetTradeSkillSelectionIndex",
    select = "SelectTradeSkill", expand = "ExpandTradeSkillSubClass",
    icon = "GetTradeSkillIcon", numReagents = "GetTradeSkillNumReagents",
    reagent = "GetTradeSkillReagentInfo", tools = "GetTradeSkillTools",
    cooldown = "GetTradeSkillCooldown", link = "GetTradeSkillItemLink",
    made = "GetTradeSkillNumMade", tipRecipe = "SetTradeSkillItem",
    tipReagent = "SetTradeSkillItem", create = "DoTradeSkill",
    setSelection = "TradeSkillFrame_SetSelection", repeatable = true,
  },
  craft = {
    host = "CraftFrame", close = "CloseCraft",
    count = "GetNumCrafts", selected = "GetCraftSelectionIndex",
    select = "SelectCraft", expand = "ExpandCraftSkillLine",
    icon = "GetCraftIcon", numReagents = "GetCraftNumReagents",
    reagent = "GetCraftReagentInfo", tools = "GetCraftSpellFocus",
    description = "GetCraftDescription", link = "GetCraftItemLink",
    tipRecipe = "SetCraftSpell", tipReagent = "SetCraftItem", create = "DoCraft",
    setSelection = "CraftFrame_SetSelection", repeatable = false,
  },
}

CR.built = false
CR.buildFailed = false
CR.shown = false
CR.kind = nil        -- "trade" or "craft"
CR.selected = nil    -- key (name, subtext) of the picked recipe
CR.collapsed = {}    -- category name -> true
CR.searchText = ""
CR.count = 1
CR.dirty = false
CR.guarded = {}

-- Helpers -------------------------------------------------------------------------

function CR.L(key, a)
  local text = M.L(key)
  if a ~= nil then
    local ok, value = pcall(string.format, text, a)
    if ok then text = value end
  end
  return text
end

-- The client function's results, nothing when it is missing or fails.
function CR.Read(name, a, b)
  local fn = M.G(name)
  if type(fn) ~= "function" then return nil end
  local ok, r1, r2, r3, r4, r5, r6, r7, r8
  if b ~= nil then
    ok, r1, r2, r3, r4, r5, r6, r7, r8 = pcall(fn, a, b)
  elseif a ~= nil then
    ok, r1, r2, r3, r4, r5, r6, r7, r8 = pcall(fn, a)
  else
    ok, r1, r2, r3, r4, r5, r6, r7, r8 = pcall(fn)
  end
  if ok then return r1, r2, r3, r4, r5, r6, r7, r8 end
  return nil
end

function CR.Truthy(value)
  return value ~= nil and value ~= false and value ~= 0
end

function CR.S(value)
  return value * (CR.s or 1)
end

function CR.Color(name)
  return Client.MOBILE_JOURNAL.COLOR[name]
end

function CR.Paint(object, color)
  if object and color then Client.SetMapDrawerColor(object, color) end
end

function CR.Show(object, shown)
  if shown then Client.ShowObject(object) else Client.HideObject(object) end
end

-- TOPLEFT of `object` at design (x, y) from `owner`'s (the root's) top-left.
function CR.At(object, x, y, width, height, owner)
  if not object then return end
  Client.PlaceMapDrawerObject(object, "TOPLEFT", owner or CR.root, "TOPLEFT", CR.S(x), -CR.S(y))
  if width or height then
    Client.SetObjectSize(object, width and CR.S(width) or nil, height and CR.S(height) or nil)
  end
end

function CR.Pin(object, point, relative, relativePoint, x, y)
  if object and relative then
    Client.PlaceMapDrawerObject(object, point, relative, relativePoint,
      CR.S(x or 0), CR.S(y or 0))
  end
end

function CR.Cover(object, target, inset)
  if not object or not target then return end
  local d = CR.S(inset or 0)
  Client.PlaceMapDrawerObject(object, "TOPLEFT", target, "TOPLEFT", d, -d)
  Client.PlaceMapDrawerObject(object, "BOTTOMRIGHT", target, "BOTTOMRIGHT", -d, d, true)
end

-- The bar art's painted frame is rows 3..22 of its 29: the texture overhangs
-- `bar` so that the frame is exactly the bar, around the fill and the text.
function CR.CoverBar(texture, bar, height)
  if not texture or not bar then return end
  Client.PlaceMapDrawerObject(texture, "TOPLEFT", bar, "TOPLEFT", 0, CR.S(height * 3 / 19))
  Client.PlaceMapDrawerObject(texture, "BOTTOMRIGHT", bar, "BOTTOMRIGHT",
    0, -CR.S(height * 7 / 19), true)
end

function CR.Label(owner, template)
  return Client.AddMobileJournalLabel(owner, template or "GameFontHighlight")
end

function CR.Fit(label, text, size, limit, color)
  if not label then return 0 end
  Client.SizeMobileJournalLabel(label, CR.S(size))
  local width = Client.FitMobileJournalLabel(label, text, CR.S(limit))
  CR.Paint(label, color)
  return width / (CR.s or 1)
end

function CR.Wrap(label, text, size, width, color)
  if not label then return 0 end
  Client.SizeMobileJournalLabel(label, CR.S(size))
  local height = Client.WrapMobileJournalLabel(label, text, CR.S(width))
  CR.Paint(label, color)
  return height / (CR.s or 1)
end

function CR.Texture(owner, layer, path)
  if not owner then return nil end
  local ok, texture = pcall(owner.CreateTexture, owner, nil, layer or "ARTWORK")
  if not ok or not texture then return nil end
  if path then pcall(texture.SetTexture, texture, path) end
  return texture
end

function CR.Cell(owner, layer, name)
  local texture = CR.Texture(owner, layer, CR.ART .. "professions")
  CR.SetCell(texture, name)
  return texture
end

function CR.SetCell(texture, name)
  local c = CR.CELLS[name]
  if texture and c then
    pcall(texture.SetTexCoord, texture, c[1] / 2048, c[2] / 2048, c[3] / 1024, c[4] / 1024)
  end
end

function CR.Button(name, parent)
  return Client.CreateMapDrawerButton(CR.NAME .. name, parent, nil, function(button)
    local ok, err = pcall(CR.OnTap, CR, button)
    if not ok then M.Print("crafting: " .. tostring(err)) end
  end)
end

function CR.FacedButton(name, parent, family, action)
  local button = CR.Button(name, parent)
  if button then
    button.uuiAction = action
    button.slices = Client.BuildMobileJournalSlices(button, "BORDER", family)
    button.label = CR.Label(button, "GameFontNormal")
  end
  return button
end

function CR.LayFaced(button, x, y, width, height, text, size, color, owner)
  if not button then return end
  CR.At(button, x, y, width, height, owner)
  Client.PlaceMobileJournalSlices(button.slices, button, CR.S(height))
  CR.Fit(button.label, text, size, width - 20, color)
  CR.Pin(button.label, "CENTER", button, "CENTER", 0, 0)
end

function CR.Tint(button, enabled)
  if not button then return end
  local tint = enabled and { 1, 1, 1 } or { 0.55, 0.55, 0.55 }
  CR.Paint(button.slices.L, tint)
  CR.Paint(button.slices.M, tint)
  CR.Paint(button.slices.R, tint)
end

function CR.Fold(text)
  return string.lower(type(text) == "string" and text or "")
end

-- Saved filters and tracked recipes (UnrealUIMobileDB is per character).
function CR.Store()
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  if type(UnrealUIMobileDB.crafting) ~= "table" then
    UnrealUIMobileDB.crafting = {
      showOptimal = true, showMedium = true, showEasy = true, showTrivial = true,
      allReagents = false,
    }
  end
  return UnrealUIMobileDB.crafting
end

-- Data -----------------------------------------------------------------------------

function CR.Spec()
  return CR.KINDS[CR.kind or "trade"]
end

-- Name, type, count craftable, expanded, subtext, training points, raw type.
function CR.Info(index)
  if CR.kind == "trade" then
    local name, kind, available, expanded = CR.Read("GetTradeSkillInfo", index)
    if type(name) ~= "string" then return nil end
    return name, kind, tonumber(available) or 0, expanded, nil, 0, kind
  end
  local name, sub, kind, available, expanded, points = CR.Read("GetCraftInfo", index)
  if type(name) ~= "string" then return nil end
  local raw = kind
  if kind == "used" then
    kind = "trivial"
  elseif kind == "none" then
    kind = "easy"
  end
  if sub == "" then sub = nil end
  return name, kind, tonumber(available) or 0, expanded, sub, tonumber(points) or 0, raw
end

-- Profession name, rank and maximum rank of the open session.
function CR.Line()
  local unknown = M.G("UNKNOWN")
  local name, rank, maxRank
  if CR.kind == "trade" then
    name, rank, maxRank = CR.Read("GetTradeSkillLine")
  else
    name, rank, maxRank = CR.Read("GetCraftDisplaySkillLine")
    if type(name) ~= "string" or name == "" or name == unknown then
      local craft = CR.Read("GetCraftName")
      if type(craft) == "string" and craft ~= unknown then name = craft end
    end
  end
  if type(name) ~= "string" or name == unknown then name = "" end
  return name, tonumber(rank) or 0, tonumber(maxRank) or 0
end

-- Art key, portrait icon.
function CR.Profession(name)
  local pp = M.professions
  local key = pp.Lookup()[name]
  local icon = key and pp.ICONS[key] and ("Interface\\Icons\\" .. pp.ICONS[key][1])
  if not key and CR.kind == "craft" then
    return "beasttraining", "Interface\\Icons\\Ability_Hunter_BeastCall02"
  end
  return key, icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- The spell that opens a profession's window: not Basic Campfire, not a
-- passive, and for Mining only Smelting.
function CR.OpeningSpell(entry)
  local pp = M.professions
  local skip = pp.SPELL_NAMES[entry.key] or {}
  local i, n
  for i = 1, table.getn(entry.spells or {}) do
    local spell = entry.spells[i]
    local usable = entry.key ~= "mining"
      or string.sub(spell.icon, -string.len(CR.SMELTING_ICON)) == CR.SMELTING_ICON
    for n = 1, table.getn(skip) do
      if spell.name == skip[n] then usable = false end
    end
    if usable and not CR.Truthy((CR.Read("IsSpellPassive", spell.slot, pp.BookType()))) then
      return spell
    end
  end
  return nil
end

-- The player's professions that can be switched to, as the Professions page
-- orders them.
function CR.Switches()
  local pp = M.professions
  local out = {}
  local ok, list = pcall(pp.Scan)
  if not ok or type(list) ~= "table" then return out end
  local i
  for i = 1, 6 do
    local entry = list[i]
    if entry and CR.SWITCHABLE[entry.key] then
      local spell = CR.OpeningSpell(entry)
      if spell then
        table.insert(out, { key = entry.key, name = entry.name, spell = spell })
      end
    end
  end
  return out
end

-- Opening the other profession is casting its spell; its SHOW event does the rest.
function CR.CastProfession(entry)
  local pp = M.professions
  local spell = entry.spell
  local book = pp.BookType()
  -- The slot can have moved since the header was drawn.
  if CR.Read("GetSpellName", spell.slot, book) ~= spell.name then return end
  M.CallGlobal("CastSpell", spell.slot, book)
end

function CR.Reagents(index)
  local list = {}
  local spec = CR.Spec()
  local count = tonumber((CR.Read(spec.numReagents, index))) or 0
  local i
  for i = 1, count do
    local name, icon, need, have = CR.Read(spec.reagent, index, i)
    if type(name) == "string" and name ~= "" then
      table.insert(list, { slot = i, name = name, icon = icon,
        need = tonumber(need) or 0, have = tonumber(have) or 0 })
    end
  end
  return list
end

function CR.Matches(recipe, query)
  if query == "" then return true end
  if string.find(CR.Fold(recipe.name), query, 1, true) then return true end
  local reagents = CR.Reagents(recipe.index)
  local i
  for i = 1, table.getn(reagents) do
    if string.find(CR.Fold(reagents[i].name), query, 1, true) then return true end
  end
  return false
end

-- A Craft entry whose raw difficulty is "none" (Beast Training) has neither a
-- difficulty nor a reagent count, so no filter applies to it.
function CR.Passes(config, recipe)
  if recipe.raw == "none" then return true end
  local i
  for i = 1, table.getn(CR.FILTERS) do
    local filter = CR.FILTERS[i]
    if recipe.kind == filter.kind and not config[filter.key] then return false end
  end
  if config.allReagents and recipe.available <= 0 then return false end
  return true
end

-- The client's list as categories with their recipes. A collapsed client
-- category reports no recipes, so all are expanded and the list read again.
function CR.ReadLines()
  local spec = CR.Spec()
  local lines, line = {}, nil
  local count = tonumber((CR.Read(spec.count))) or 0
  local folded = false
  local index
  for index = 1, count do
    local name, kind, available, expanded, sub, points, raw = CR.Info(index)
    if name then
      if kind == "header" then
        if not CR.Truthy(expanded) then folded = true end
        line = { name = name, recipes = {} }
        table.insert(lines, line)
      else
        if not line then
          line = { name = "", recipes = {} }
          table.insert(lines, line)
        end
        table.insert(line.recipes, { index = index, name = name, sub = sub,
          kind = kind, raw = raw, available = available, points = points,
          key = name .. "\001" .. (sub or "") })
      end
    end
  end
  return lines, folded
end

-- Tools as the desktop window lists them: a tool not carried is red.
function CR.Tools(index)
  local n1, h1, n2, h2, n3, h3, n4, h4 = CR.Read(CR.Spec().tools, index)
  local list = { { n1, h1 }, { n2, h2 }, { n3, h3 }, { n4, h4 } }
  local text
  local i
  for i = 1, 4 do
    local name = list[i][1]
    if type(name) == "string" and name ~= "" then
      if not CR.Truthy(list[i][2]) then name = "|cffff2020" .. name .. "|r" end
      text = text and (text .. ", " .. name) or name
    end
  end
  return text
end

-- The tools a recipe needs that are not carried (Enchanting's rod), as one
-- string, or nil. Craft windows only: a Tradeskill's tool check stays the
-- client's.
function CR.MissingTools(index)
  local n1, h1, n2, h2, n3, h3, n4, h4 = CR.Read(CR.Spec().tools, index)
  local list = { { n1, h1 }, { n2, h2 }, { n3, h3 }, { n4, h4 } }
  local text
  local i
  for i = 1, 4 do
    local name = list[i][1]
    if type(name) == "string" and name ~= "" and not CR.Truthy(list[i][2]) then
      text = text and (text .. ", " .. name) or name
    end
  end
  return text
end

function CR.LinkColor(link)
  if type(link) ~= "string" then return nil end
  local _, _, r, g, b = string.find(link, "|c%x%x(%x%x)(%x%x)(%x%x)")
  if not r then return nil end
  return { tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255 }
end

-- Client list filters ----------------------------------------------------------------

function CR.FiltersAvailable(drop)
  return CR.kind == "trade" and type(M.G(drop.list)) == "function"
    and type(M.G(drop.get)) == "function" and type(M.G(drop.set)) == "function"
end

-- The entries, "all" first (index 0), and the picked index.
function CR.FilterEntries(drop)
  local all = M.G(drop.global)
  if type(all) ~= "string" or all == "" then all = CR.L(drop.label) end
  local entries = { { index = 0, text = all } }
  local fn = M.G(drop.list)
  local names = type(fn) == "function" and { pcall(fn) } or {}
  local picked = 0
  local every = CR.Truthy((CR.Read(drop.get, 0)))
  local i = 2
  while names[1] and type(names[i]) == "string" do
    local index = i - 1
    table.insert(entries, { index = index, text = names[i] })
    if not every and picked == 0 and CR.Truthy((CR.Read(drop.get, index))) then
      picked = index
    end
    i = i + 1
  end
  return entries, picked
end

-- (index, 1, 1) shows that entry only, as the client's own dropdown does.
function CR.SetClientFilter(drop, index)
  local fn = M.G(drop.set)
  if type(fn) == "function" then pcall(fn, index, 1, 1) end
end

-- A recipe opened from the tracker must not be filtered out of the list.
function CR.ResetClientFilters()
  local i
  for i = 1, table.getn(CR.DROPS) do
    local drop = CR.DROPS[i]
    if CR.FiltersAvailable(drop) and not CR.Truthy((CR.Read(drop.get, 0))) then
      CR.SetClientFilter(drop, 0)
    end
  end
end

-- Tooltip lines ---------------------------------------------------------------------

function CR.Scanner()
  if CR.tip == nil then CR.tip = M.CreateScannerTooltip(CR.NAME .. "Scan") or false end
  return CR.tip or nil
end

function CR.RegionColor(region)
  local ok, r, g, b = pcall(region.GetTextColor, region)
  if ok and tonumber(r) and tonumber(g) and tonumber(b) then return { r, g, b } end
  return { 1, 1, 1 }
end

function CR.ReadTip(tip, method, index)
  if not pcall(tip[method], tip, index) then return nil end
  local ok, count = pcall(tip.NumLines, tip)
  count = ok and tonumber(count) or 0
  local lines = {}
  local i
  for i = 1, math.min(count, CR.SPEC.MAX_STATS + 1) do
    local left = M.G(CR.NAME .. "ScanTextLeft" .. i)
    local right = M.G(CR.NAME .. "ScanTextRight" .. i)
    local text = M.TooltipRegionText(left)
    local other = M.GearTypeText(M.TooltipRegionText(right))
    if text or other then
      local line = { text = text or "", color = left and CR.RegionColor(left) }
      if other then line.right, line.rightColor = other, CR.RegionColor(right) end
      table.insert(lines, line)
    end
  end
  return UnrealUI.itemSets.Extend(tip, lines)
end

function CR.TipLines(index)
  local tip = CR.Scanner()
  local method = CR.Spec().tipRecipe
  if not tip or type(tip[method]) ~= "function" then return nil end
  return M.ScanWithTooltip(tip, function(t) return CR.ReadTip(t, method, index) end)
end

-- DURABILITY_TEMPLATE as an anchored pattern, as on desktop.
function CR.DurabilityPattern()
  local template = M.G("DURABILITY_TEMPLATE")
  if type(template) ~= "string" or template == "" then return nil end
  local p = string.gsub(template, "%%%d*%$?d", "\001")
  p = string.gsub(p, "([%^%$%(%)%.%[%]%*%+%-%?%%])", "%%%1")
  p = string.gsub(p, "\001", function() return "%d+" end)
  return "^" .. p .. "$"
end

-- The product tooltip's lines after its name, for gear with durability only.
function CR.StatLines(index)
  local spec = CR.Spec()
  if CR.kind ~= "trade" or index <= 0 then return nil end
  local link = CR.Read(spec.link, index)
  if type(link) ~= "string" then return nil end
  local _, _, _, _, _, _, _, equip = CR.Read("GetItemInfo", link)
  if type(equip) ~= "string" or equip == "" or equip == "INVTYPE_BAG"
      or equip == "INVTYPE_QUIVER" or equip == "INVTYPE_AMMO" then
    return nil
  end
  local lines = CR.TipLines(index)
  if not lines or table.getn(lines) < 2 then return nil end
  table.remove(lines, 1)
  local pattern = CR.DurabilityPattern()
  if not pattern then return lines end
  local i
  for i = 1, table.getn(lines) do
    if string.find(lines[i].text, pattern) then return lines end
  end
  return nil
end

-- The client's own tooltip --------------------------------------------------------

function CR.HideTip()
  CR.tipOwner = nil
  local compare = M.compare and M.compare.panel
  if compare then compare.Hide() end
  local tip = M.G("GameTooltip")
  if not tip then return end
  -- A plain Hide does not always take a mobile tooltip off screen
  -- (mobile.tooltip_tap_hide_needs_reset).
  pcall(tip.Hide, tip)
  pcall(tip.ClearLines, tip)
  pcall(tip.SetOwner, tip, UIParent, "ANCHOR_NONE")
  pcall(tip.Hide, tip)
end

-- A second tap on the same icon closes its tooltip.
function CR.ToggleTip(owner, key, reagent)
  local same = CR.tipOwner == key
  CR.HideTip()
  if same then return end
  local recipe = CR.recipe
  local tip = M.G("GameTooltip")
  if not recipe or not tip then return end
  local spec = CR.Spec()
  local method = reagent and spec.tipReagent or spec.tipRecipe
  if type(tip[method]) ~= "function" then return end
  pcall(tip.SetOwner, tip, owner, "ANCHOR_LEFT")
  if reagent then
    pcall(tip[method], tip, recipe.index, reagent)
  else
    pcall(tip[method], tip, recipe.index)
  end
  pcall(tip.Show, tip)
  CR.tipOwner = key
  if not reagent and M.compare and M.compare.panel then
    local link = CR.Read(spec.link, recipe.index)
    local lines = type(link) == "string" and CR.TipLines(recipe.index)
    if lines then pcall(M.compare.panel.Show, tip, link, lines, false) end
  end
end

-- Building ---------------------------------------------------------------------------

function CR:BuildRankBar(root)
  local bar = Client.CreateMobileJournalPanel(CR.NAME .. "Rank", root, 2)
  if not bar then return end
  self.rankBar = bar
  self.rankTrack = CR.Cell(bar, "BACKGROUND", "rankBackground")
  self.rankFill = CR.Texture(bar, "ARTWORK")
  self.rankBorder = CR.Cell(bar, "OVERLAY", "rankBorder")
  local text = Client.CreateMobileJournalPanel(CR.NAME .. "RankText", bar, 1)
  self.rankText = CR.Label(text or bar)
end

function CR:BuildList(left)
  self.list = M.scroll.NewList({
    owner = left,
    scale = function() return CR.s or 1 end,
    create = function(kind, n, body)
      if kind == "header" then return CR:CreateHeader(n, body) end
      return CR:CreateRow(n, body)
    end,
    draw = function(row, item)
      if item.kind == "header" then CR:DrawHeaderRow(row, item) else CR:DrawRow(row, item) end
    end,
    moved = function() CR:DrawScrollbars() end,
  })
  self.emptyList = CR.Label(left)
  self.bar = self:BuildScrollParts(left)
  self:BuildArrows(self.bar, "list")
end

-- The Spellbook's scrollbar layout (SB.LayScrollbar) over this window's own
-- parts: SB:BuildScrollbar names and wires its arrows for the Spellbook.
function CR:BuildArrows(bar, which)
  local parent = which == "list" and self.left or self.card
  local pieces = { { "up", "Scroll_Up", -1 }, { "down", "Scroll_Down", 1 } }
  local i
  for i = 1, 2 do
    local piece = pieces[i]
    local button = CR.Button(which .. piece[1], parent)
    if button then
      -- The controller never focuses a scrollbar (windowpad.lua).
      button.uuiPadSkip = true
      button.uuiAction = "arrow"
      button.uuiSubject = { which = which, step = piece[3] }
      button.art = Client.AddMobileJournalArt(button, "ARTWORK", piece[2])
      CR.Cover(button.art, button)
    end
    bar[piece[1]] = button
  end
end

function CR:BuildScrollParts(owner)
  local art = Client.AddMobileJournalArt
  return {
    trackTop = art(owner, "BORDER", "Scroll_TrackTop"),
    track = art(owner, "BORDER", "Scroll_TrackMiddle"),
    trackBottom = art(owner, "BORDER", "Scroll_TrackBottom"),
    thumbTop = art(owner, "ARTWORK", "Scroll_ThumbTop"),
    thumb = art(owner, "ARTWORK", "Scroll_ThumbMiddle"),
    thumbBottom = art(owner, "OVERLAY", "Scroll_ThumbBottom"),
  }
end

function CR:BuildPage()
  local card = self.card
  self.page = M.scroll.NewList({
    owner = card,
    scale = function() return CR.s or 1 end,
    moved = function() CR:DrawScrollbars() end,
  })
  local body = self.page.body

  local icon = CR.Button("Product", body)
  self.productButton = icon
  if icon then
    icon.uuiAction = "product"
    self.productIcon = SB:FramedIcon(icon)
    local over = Client.CreateMobileJournalPanel(CR.NAME .. "Made", icon, 2)
    self.made = CR.Label(over or icon, "NumberFontNormal")
  end
  self.recipeName = CR.Label(body, "GameFontNormalLarge")
  self.requires = CR.Label(body)
  self.cooldown = CR.Label(body)
  self.description = CR.Label(body)
  self.reagentTitle = CR.Label(body, "GameFontNormalLarge")

  local track = CR.Button("Track", body)
  self.track = track
  if track then
    track.uuiAction = "track"
    track.slices = Client.BuildMobileJournalSlices(track, "BORDER", "Tab_Normal")
    track.check = Client.AddMobileJournalArt(track, "OVERLAY", "Status_Green_Check")
    track.label = CR.Label(track)
  end

  self.reagents = {}
  local i
  for i = 1, CR.SPEC.MAX_REAGENTS do
    local button = CR.Button("Reagent" .. i, body)
    if button then
      button.uuiAction = "reagent"
      button.framed = SB:FramedIcon(button)
      button.name = CR.Label(button)
      button.amount = CR.Label(button)
      self.reagents[i] = button
    end
  end

  self.statDivider = Client.AddMobileJournalArt(body, "ARTWORK", "Description_Divider")
  self.statLines = {}
end

function CR:Build()
  local root = Client.CreateMobileJournal(CR.NAME)
  if not root then return false end
  self.root = root
  local art = Client.AddMobileJournalArt

  self.fill = art(root, "BACKGROUND", "List_Tile")
  CR.Cover(self.fill, root)
  self.header = art(root, "ARTWORK", "Header_Background")
  local e = SB.EMBLEM
  self.emblem = CR.Texture(root, "OVERLAY", SB.ART.emblem)
  if self.emblem then
    pcall(self.emblem.SetTexCoord, self.emblem, 0, e.box[1] / e.canvas[1], 0, e.box[2] / e.canvas[2])
  end
  local face = Client.CreateMobileJournalPanel(CR.NAME .. "Emblem", root, 2)
  if face then
    self.face = face
    self.faceDisc = CR.Texture(face, "BACKGROUND", SB.ART.disc)
    self.portrait = CR.Texture(face, "ARTWORK")
  end
  self.title = CR.Label(root, "GameFontNormalLarge")
  self.profButtons = {}
  self.profRules = {}
  local r
  for r = 1, 2 do
    self.profRules[r] = CR.Texture(root, "OVERLAY", CR.SWITCH_ART.divider)
  end
  self:BuildRankBar(root)
  self.close = CR.Button("Close", root)
  if self.close then
    self.close.uuiAction = "close"
    self.close.art = art(self.close, "ARTWORK", "Close")
    CR.Cover(self.close.art, self.close)
  end

  local left = Client.CreateMobileJournalPanel(CR.NAME .. "List", root, 1)
  local right = Client.CreateMobileJournalPanel(CR.NAME .. "Detail", root, 1)
  if not left or not right then return false end
  self.left, self.right = left, right
  self.leftFrame = Client.BuildMobileJournalFrame(left, "BORDER", "List_Tile")
  self.filterBand = Client.CreateMobileJournalPanel(CR.NAME .. "FilterBand", left, 0)
  self.filterBandFrame = Client.BuildMobileJournalFrame(left, "ARTWORK")
  self.listBand = Client.CreateMobileJournalPanel(CR.NAME .. "ListBand", left, 0)
  self.listBandFrame = Client.BuildMobileJournalFrame(left, "ARTWORK")
  self.rightFrame = Client.BuildMobileJournalFrame(right, "BORDER", "List_Tile")

  self.chips = {}
  local n
  for n = 1, table.getn(CR.FILTERS) do
    local chip = CR.FacedButton("Chip" .. n, left, "Tab_Normal", "filter")
    if chip then chip.uuiSubject = CR.FILTERS[n].key end
    self.chips[n] = chip
  end
  self.haveButton = CR.FacedButton("Have", left, "Tab_Normal", "filter")
  if self.haveButton then self.haveButton.uuiSubject = "allReagents" end
  self.drops = {}
  for n = 1, table.getn(CR.DROPS) do
    local button = CR.FacedButton("Drop" .. n, left, "Tab_Normal", "menu")
    if button then
      button.uuiSubject = CR.DROPS[n]
      button.arrow = CR.Texture(button, "ARTWORK", SB.ART.dropdownArrow)
    end
    self.drops[n] = button
  end
  self.searchHolder = Client.CreateMobileJournalPanel(CR.NAME .. "SearchField", left, 1)
  if self.searchHolder then
    self.searchSlices = Client.BuildMobileJournalSlices(self.searchHolder, "BORDER", "Field")
    self.searchGlass = art(self.searchHolder, "ARTWORK", "Field_Glass")
    self.searchHint = CR.Label(self.searchHolder)
    self.searchBox = Client.CreateMobileJournalSearchBox(self.searchHolder, CR.NAME .. "SearchBox")
  end
  self:BuildList(left)

  -- Recipe card: the profession art under a scrolled page.
  local card = Client.CreateMobileJournalPanel(CR.NAME .. "Card", right, 1)
  if not card then return false end
  self.card = card
  self.art = CR.Texture(card, "BACKGROUND")
  self.cardFrame = Client.BuildMobileJournalFrame(card, "BORDER")
  self:BuildPage()
  self.pageBar = self:BuildScrollParts(card)
  -- Above the page, which is a child of the card too.
  local over = Client.CreateMobileJournalPanel(CR.NAME .. "Over", card, 5)
  self.emptyDetail = CR.Label(over or card)
  self:BuildArrows(self.pageBar, "page")

  self.progress = Client.CreateMobileJournalPanel(CR.NAME .. "Progress", right, 2)
  if self.progress then
    self.progressTrack = CR.Cell(self.progress, "BACKGROUND", "rankBackground")
    self.progressFill = CR.Texture(self.progress, "ARTWORK")
    self.progressBorder = CR.Cell(self.progress, "OVERLAY", "rankBorder")
    local text = Client.CreateMobileJournalPanel(CR.NAME .. "ProgressText", self.progress, 1)
    self.progressText = CR.Label(text or self.progress)
  end

  self.createAll = CR.FacedButton("CreateAll", right, "Button_Dark", "createall")
  self.minus = CR.FacedButton("Minus", right, "Button_Dark", "minus")
  self.plus = CR.FacedButton("Plus", right, "Button_Dark", "plus")
  self.countText = CR.Label(right, "GameFontNormalLarge")
  self.points = CR.Label(right)
  self.createButton = CR.FacedButton("Create", right, "Button_Gold", "create")
  if self.createButton then Client.ClearMobileJournalLabelShadow(self.createButton.label) end
  -- Enchanting: the item the enchant goes on (CR:DrawTarget).
  self.itemButton = CR.FacedButton("Item", right, "Button_Dark", "item")
  self.itemIcon = CR.Texture(self.itemButton, "ARTWORK")
  self.pickWorn = CR.FacedButton("PickWorn", right, "Button_Dark", "pickworn")
  self.pickBag = CR.FacedButton("PickBag", right, "Button_Dark", "pickbag")

  self:BuildMenu()
  self:BuildBanner()
  return true
end

-- The dropdowns' list, over a catcher that closes it on an outside tap.
function CR:BuildMenu()
  local catcher = CR.Button("Catcher", self.root)
  local panel = Client.CreateMobileJournalPanel(CR.NAME .. "Menu", self.root, 40)
  if not catcher or not panel then return end
  catcher.uuiAction = "menuclose"
  Client.RaiseMobileJournalObject(catcher, self.root, 30)
  pcall(panel.EnableMouse, panel, true)
  self.catcher, self.menu = catcher, panel
  panel.uuiPadModal = function() self:CloseMenu() end
  self.menuFrame = Client.BuildMobileJournalFrame(panel, "BORDER", "List_Tile")
  self.menuRows = {}
  Client.HideObject(catcher)
  Client.HideObject(panel)
end

function CR:CloseMenu()
  self.menuKey = nil
  if self.catcher then Client.HideObject(self.catcher) end
  if self.menu then Client.HideObject(self.menu) end
end

function CR:MenuRow(n)
  local row = self.menuRows[n]
  if row then return row end
  row = CR.Button("MenuRow" .. n, self.menu)
  if not row then return nil end
  row.uuiAction = "menupick"
  row.check = Client.AddMobileJournalArt(row, "OVERLAY", "Status_Green_Check")
  row.label = CR.Label(row)
  self.menuRows[n] = row
  return row
end

-- Under its dropdown, in as many columns as the screen's height asks for.
function CR:OpenMenu(button)
  if not self.menu or not button then return end
  local spec, journal = CR.SPEC, Client.MOBILE_JOURNAL
  local drop = button.uuiSubject
  local entries, picked = CR.FilterEntries(drop)
  local count = table.getn(entries)
  local y = spec.FILTER_TOP + spec.FILTER_HEIGHT + spec.MENU_GAP
  local fits = math.max(1, math.floor((self.H - y - journal.PANEL_BOTTOM - spec.MENU_PAD * 2)
    / spec.MENU_ROW))
  local columns = math.ceil(count / fits)
  local rows = math.ceil(count / columns)
  local width = spec.MENU_WIDTH * columns + spec.MENU_PAD * 2
  local height = spec.MENU_ROW * rows + spec.MENU_PAD * 2
  local x = math.max(journal.MARGIN, math.min(button.uuiX or 0, self.W - journal.MARGIN - width))

  self.menuKey = drop.key
  CR.Cover(self.catcher, self.root)
  CR.At(self.menu, x, y, width, height)
  Client.LayMobileJournalFrame(self.menuFrame, self.menu, CR.S(journal.FRAME_UNIT))
  local n
  for n = 1, math.max(count, table.getn(self.menuRows)) do
    local entry = entries[n]
    local row = entry and self:MenuRow(n) or self.menuRows[n]
    if row and entry then
      local column = math.floor((n - 1) / rows)
      CR.At(row, spec.MENU_PAD + column * spec.MENU_WIDTH,
        spec.MENU_PAD + (n - 1 - column * rows) * spec.MENU_ROW,
        spec.MENU_WIDTH, spec.MENU_ROW, self.menu)
      row.uuiSubject = { drop = drop, index = entry.index }
      local on = entry.index == picked
      if on then
        CR.Pin(row.check, "LEFT", row, "LEFT", 8, 0)
        Client.SetObjectSize(row.check, CR.S(spec.MENU_CHECK), CR.S(spec.MENU_CHECK * 46 / 53))
      end
      CR.Show(row.check, on)
      CR.Fit(row.label, entry.text, spec.FILTER_SIZE + 2, spec.MENU_WIDTH - spec.MENU_CHECK - 30,
        CR.Color(on and "tabSelected" or "cream"))
      CR.Pin(row.label, "LEFT", row, "LEFT", spec.MENU_CHECK + 20, 0)
    end
    if row then CR.Show(row, entry ~= nil) end
  end
  Client.ShowObject(self.catcher)
  Client.ShowObject(self.menu)
end

-- Shown instead of the window while an enchant waits for its item.
function CR:BuildBanner()
  local ok, banner = pcall(CreateFrame, "Frame", CR.NAME .. "Target", UIParent)
  if not ok or not banner then return end
  self.banner = banner
  pcall(banner.SetFrameStrata, banner, "FULLSCREEN_DIALOG")
  pcall(banner.EnableMouse, banner, true)
  Client.HideObject(banner)
  self.bannerFrame = Client.BuildMobileJournalFrame(banner, "BORDER", "List_Tile")
  self.bannerText = CR.Label(banner)
  self.bannerCancel = CR.FacedButton("TargetCancel", banner, "Button_Dark", "stoptarget")
end

-- Layout -----------------------------------------------------------------------------

function CR:LayoutLeft(spec, journal)
  local W, H = self.W, self.H
  local unit = CR.S(journal.FRAME_UNIT)
  local panelHeight = H - journal.PANEL_TOP - journal.PANEL_BOTTOM
  local leftWidth = math.floor((W - journal.MARGIN * 2 - journal.GUTTER) * spec.LEFT_SHARE)
  self.leftWidth = leftWidth
  CR.At(self.left, journal.MARGIN, journal.PANEL_TOP, leftWidth, panelHeight)
  Client.LayMobileJournalFrame(self.leftFrame, self.left, unit)
  local bandX, bandWidth = journal.MARGIN + spec.SECTION_X, leftWidth - spec.SECTION_X * 2
  CR.At(self.filterBand, bandX, spec.FILTER_BAND_TOP, bandWidth, spec.FILTER_BAND_HEIGHT)
  Client.LayMobileJournalFrame(self.filterBandFrame, self.filterBand, unit)
  local listBottom = H - journal.PANEL_BOTTOM - spec.LIST_BAND_BOTTOM
  CR.At(self.listBand, bandX, spec.LIST_BAND_TOP, bandWidth, listBottom - spec.LIST_BAND_TOP)
  Client.LayMobileJournalFrame(self.listBandFrame, self.listBand, unit)
  SB:FadeBand(self.listBandFrame, CR.S(spec.BAND_FADE))

  self.searchX = nil -- laid again by DrawFilters

  local gridLeft = journal.MARGIN + spec.GRID_LEFT
  local gridWidth = leftWidth - spec.GRID_LEFT - spec.GRID_RIGHT
  local gridBottom = H - journal.PANEL_BOTTOM - spec.GRID_BOTTOM
  self.gridWidth = gridWidth
  self.rowLayout = (self.rowLayout or 0) + 1
  self.list:Lay(gridLeft, spec.GRID_TOP, gridWidth, gridBottom - spec.GRID_TOP, self.root)
  CR.Pin(self.emptyList, "TOP", self.left, "TOP", 0, -(spec.GRID_TOP - journal.PANEL_TOP + 40))
  self.gridTop, self.gridBottom = spec.GRID_TOP, gridBottom
  self.scrollX = journal.MARGIN + leftWidth - spec.SCROLL_RIGHT - journal.SCROLL_WIDTH
end

function CR:LaySearch(x, searchWidth)
  self.searchWidth = searchWidth
  if self.searchX == x or not self.searchHolder then return end
  local spec, journal = CR.SPEC, Client.MOBILE_JOURNAL
  self.searchX = x
  local field = journal.FIELD_HEIGHT
  CR.At(self.searchHolder, x, spec.FILTER_TOP + (spec.FILTER_HEIGHT - field) / 2, searchWidth, field)
  Client.PlaceMobileJournalSlices(self.searchSlices, self.searchHolder, CR.S(field))
  CR.Pin(self.searchGlass, "LEFT", self.searchHolder, "LEFT", journal.FIELD_GLASS_X, 0)
  Client.SetObjectSize(self.searchGlass, CR.S(journal.FIELD_GLASS), CR.S(journal.FIELD_GLASS))
  CR.Pin(self.searchHint, "LEFT", self.searchHolder, "LEFT", journal.FIELD_TEXT_X + 2, 0)
  if self.searchBox then
    local top = Client.GetMobileJournalSearchTop(field, journal.SEARCH_TEXT_SIZE)
    CR.Pin(self.searchBox, "BOTTOMLEFT", self.searchHolder, "BOTTOMLEFT", journal.FIELD_TEXT_X, 0)
    Client.SetObjectSize(self.searchBox, CR.S(searchWidth - journal.FIELD_TEXT_X - 12),
      CR.S(field - top))
    Client.SizeMobileJournalSearchBox(self.searchBox, CR.S(journal.SEARCH_TEXT_SIZE))
  end
end

function CR:LayoutRight(spec, journal)
  local W, H = self.W, self.H
  local unit = CR.S(journal.FRAME_UNIT)
  local rightX = journal.MARGIN + self.leftWidth + journal.GUTTER
  local rightWidth = W - rightX - journal.MARGIN
  CR.At(self.right, rightX, journal.PANEL_TOP, rightWidth, H - journal.PANEL_TOP - journal.PANEL_BOTTOM)
  Client.LayMobileJournalFrame(self.rightFrame, self.right, unit)

  local innerX = rightX + spec.CARD_INSET
  local innerWidth = rightWidth - spec.CARD_INSET * 2
  self.innerX, self.innerWidth = innerX, innerWidth
  local buttonTop = H - journal.PANEL_BOTTOM - spec.ACTION_BOTTOM - spec.ACTION_HEIGHT
  self.buttonTop = buttonTop
  local progressTop = buttonTop - spec.PROGRESS_GAP - spec.PROGRESS_HEIGHT
  local cardHeight = progressTop - spec.PROGRESS_GAP - spec.CARD_TOP
  self.cardHeight = cardHeight

  CR.At(self.card, innerX, spec.CARD_TOP, innerWidth, cardHeight)
  CR.Cover(self.art, self.card, 6)
  Client.LayMobileJournalFrame(self.cardFrame, self.card, unit)
  self:CropArt(innerWidth - 12, cardHeight - 12)
  self.pageWidth = innerWidth - spec.PAGE_PAD * 2 - 34
  self.page:Lay(spec.PAGE_PAD, spec.PAGE_PAD, self.pageWidth, cardHeight - spec.PAGE_PAD * 2, self.card)
  CR.Pin(self.emptyDetail, "CENTER", self.card, "CENTER", 0, 0)

  CR.At(self.progress, innerX + 20, progressTop, innerWidth - 40, spec.PROGRESS_HEIGHT)
  CR.CoverBar(self.progressTrack, self.progress, spec.PROGRESS_HEIGHT)
  CR.CoverBar(self.progressBorder, self.progress, spec.PROGRESS_HEIGHT)
  CR.Pin(self.progressFill, "LEFT", self.progress, "LEFT", 6, 0)
  CR.Pin(self.progressText, "CENTER", self.progress, "CENTER", 0, 0)
end

-- The art cropped to the card's aspect, keeping its right edge (the emblem).
function CR:CropArt(width, height)
  if not self.art or width <= 0 or height <= 0 then return end
  local rect = CR.ART_RECT
  local left, top, right, bottom = rect[1], rect[2], rect[3], rect[4]
  local sw, sh = right - left, bottom - top
  if sw / sh > width / height then
    left = right - sh * width / height
  else
    bottom = top + sw * height / width
  end
  pcall(self.art.SetTexCoord, self.art, left / 1024, right / 1024, top / 1024, bottom / 1024)
  CR.Paint(self.art, { 0.75, 0.75, 0.75 })
end

function CR:Layout()
  local spec, journal = CR.SPEC, Client.MOBILE_JOURNAL
  CR.At(self.header, 0, 0, self.W, journal.HEADER_HEIGHT)
  local e = SB.EMBLEM
  CR.At(self.emblem, journal.EMBLEM_X, journal.EMBLEM_Y, e.box[1], e.box[2])
  local size = 76
  CR.At(self.face, journal.EMBLEM_X + e.centre[1] - size / 2,
    journal.EMBLEM_Y + e.centre[2] - size / 2, size, size)
  CR.Cover(self.faceDisc, self.face, -8)
  CR.Cover(self.portrait, self.face, 8)
  CR.At(self.close, self.W - journal.CLOSE_RIGHT - journal.CLOSE_WIDTH, journal.CLOSE_TOP,
    journal.CLOSE_WIDTH, journal.CLOSE_HEIGHT)
  CR.CoverBar(self.rankTrack, self.rankBar, spec.RANK_HEIGHT)
  CR.CoverBar(self.rankBorder, self.rankBar, spec.RANK_HEIGHT)
  CR.Pin(self.rankFill, "LEFT", self.rankBar, "LEFT", 6, 0)
  CR.Pin(self.rankText, "CENTER", self.rankBar, "CENTER", 0, 0)
  self:LayoutLeft(spec, journal)
  self:LayoutRight(spec, journal)
  if self.banner then
    Client.PlaceMapDrawerObject(self.banner, "TOP", UIParent, "TOP", 0, -CR.S(spec.BANNER_TOP))
    Client.SetObjectSize(self.banner, CR.S(spec.BANNER_WIDTH), CR.S(spec.BANNER_HEIGHT))
    Client.LayMobileJournalFrame(self.bannerFrame, self.banner, CR.S(journal.FRAME_UNIT))
  end
end

function CR:UpdateScale()
  local s, W, H = Client.GetMobileJournalScale()
  if not s then
    s, W, H = self.s or 1, self.W or 1672, self.H or Client.MOBILE_JOURNAL.DESIGN_HEIGHT
  end
  if self.s and math.abs(s - self.s) < 0.0001 and math.abs(W - self.W) < 0.5
      and math.abs(H - (self.H or 0)) < 0.5 then return end
  self.s, self.W, self.H = s, W, H
  self:Layout()
end

-- Drawing ----------------------------------------------------------------------------

function CR:FillBar(fill, share, width, height)
  if not fill then return end
  CR.Show(fill, share > 0)
  if share <= 0 then return end
  Client.SetObjectSize(fill, CR.S((width - 12) * share), CR.S(height - 2))
  pcall(fill.SetTexCoord, fill, 0, share, 0, 1)
end

function CR:ProfessionButton(n)
  local button = self.profButtons[n]
  if button then return button end
  button = CR.Button("Prof" .. n, self.root)
  if not button then return nil end
  button.uuiAction = "profession"
  button.glow = CR.Texture(button, "BACKGROUND", CR.SWITCH_ART.glow)
  button.icon = CR.Texture(button, "ARTWORK")
  button.rim = CR.Texture(button, "OVERLAY", CR.SWITCH_ART.rim)
  button.gold = CR.Texture(button, "OVERLAY", SB.ART.iconBorder)
  self.profButtons[n] = button
  return button
end

-- `object` as a square of `size` centred on its switcher button.
function CR.Centre(object, button, size)
  if not object then return end
  CR.Pin(object, "CENTER", button, "CENTER", 0, 0)
  Client.SetObjectSize(object, CR.S(size), CR.S(size))
end

-- The open profession is larger, in a gold frame with a halo; the others are
-- dimmed in a thin rim.
function CR:DrawSwitch(button, entry, current)
  local spec = CR.SPEC
  local size = current and spec.PROF_CURRENT or spec.PROF_ICON
  -- The scanned path is lower-cased for matching: draw the client's own.
  Client.SetMobileJournalIcon(button.icon,
    CR.Read("GetSpellTexture", entry.spell.slot, M.professions.BookType()))
  CR.Paint(button.icon, current and { 1, 1, 1 } or { 0.68, 0.68, 0.68 })
  CR.Centre(button.icon, button, size)
  CR.Centre(button.rim, button, size * spec.PROF_RIM)
  CR.Centre(button.gold, button, size * spec.PROF_GOLD)
  CR.Centre(button.glow, button, size * spec.PROF_GLOW)
  CR.Show(button.rim, not current)
  CR.Show(button.gold, current)
  CR.Show(button.glow, current)
end

-- Title, one button per profession between two rules centred in the header,
-- and the rank bar against the right. Returns the rank bar's width.
function CR:DrawSwitches(name, key)
  local spec, journal = CR.SPEC, Client.MOBILE_JOURNAL
  local list = CR.Switches()
  local count = table.getn(list)
  local middle = journal.HEADER_HEIGHT / 2
  local right = self.W - journal.CLOSE_RIGHT - journal.CLOSE_WIDTH - 40
  local icons = count * spec.PROF_SIZE + math.max(0, count - 1) * spec.PROF_GAP
  local span = icons + spec.PROF_SEP * 2 -- from rule to rule
  local first = (self.W - span) / 2
  local last = first + span
  local width, limit = spec.RANK_WIDTH, nil
  if count > 0 then
    width = math.min(spec.RANK_SWITCH, right - last - spec.PROF_SEP)
    limit = first - spec.PROF_SEP - journal.TITLE_X
  end
  local barX = right - width
  limit = limit or barX - journal.TITLE_X - 30
  if count > 0 then
    local x = first + spec.PROF_SEP
    local n
    local rules = { first, last }
    for n = 1, 2 do
      CR.At(self.profRules[n], rules[n] - spec.PROF_LINE_WIDTH / 2, middle - spec.PROF_LINE / 2,
        spec.PROF_LINE_WIDTH, spec.PROF_LINE)
    end
    for n = 1, count do
      local entry = list[n]
      local button = self:ProfessionButton(n)
      if button then
        local current = entry.name == name or (key ~= nil and entry.key == key)
        CR.At(button, x, middle - spec.PROF_SIZE / 2, spec.PROF_SIZE, spec.PROF_SIZE)
        self:DrawSwitch(button, entry, current)
        button.uuiSubject = entry
        CR.Show(button, true)
      end
      x = x + spec.PROF_SIZE + spec.PROF_GAP
    end
  end
  local n
  for n = count + 1, table.getn(self.profButtons) do CR.Show(self.profButtons[n], false) end
  CR.Show(self.profRules[1], count > 0)
  CR.Show(self.profRules[2], count > 0)

  -- A long name shrinks rather than being cut.
  local size = journal.TITLE_SIZE
  local natural = CR.Fit(self.title, name, size, 2000)
  if natural > limit * 0.93 then
    size = math.max(spec.TITLE_MIN_SIZE, math.floor(size * limit * 0.93 / natural))
  end
  CR.Fit(self.title, name, size, limit, CR.Color("cream"))
  CR.Pin(self.title, "LEFT", self.root, "TOPLEFT", journal.TITLE_X, -middle)
  CR.At(self.rankBar, barX, (journal.HEADER_HEIGHT - spec.RANK_HEIGHT) / 2,
    width, spec.RANK_HEIGHT)
  return width
end

function CR:DrawHeader()
  local spec, journal = CR.SPEC, Client.MOBILE_JOURNAL
  local name, rank, maxRank = CR.Line()
  self.lineName = name
  local key, icon = CR.Profession(name)
  local barWidth = self:DrawSwitches(name, key)
  Client.SetMobileJournalIcon(self.portrait, icon)

  local background = CR.ART .. (CR.BACKGROUNDS[key or ""] or "background-art")
  if self.art and self.artPath ~= background then
    self.artPath = background
    pcall(self.art.SetTexture, self.art, background)
  end
  local fill = CR.ART .. (CR.FILLS[key or ""] or "fx-alchemy")
  if self.fillPath ~= fill then
    self.fillPath = fill
    if self.rankFill then pcall(self.rankFill.SetTexture, self.rankFill, fill) end
    if self.progressFill then pcall(self.progressFill.SetTexture, self.progressFill, fill) end
  end
  CR.Show(self.rankBar, maxRank > 0)
  if maxRank > 0 then
    self:FillBar(self.rankFill, math.min(1, math.max(0, rank / maxRank)),
      barWidth, spec.RANK_HEIGHT)
    CR.Fit(self.rankText, rank .. "/" .. maxRank, spec.RANK_SIZE, 200, { 1, 1, 1 })
  end
end

-- A chip whose label shrinks, rather than being cut, to fit its width.
function CR.LayChip(button, x, width, text, on, color)
  if not button then return end
  local spec = CR.SPEC
  Client.SetMobileJournalSlicesFamily(button.slices, on and "Tab_Selected" or "Tab_Normal")
  local size = spec.CHIP_SIZE
  local natural = CR.Fit(button.label, text, size, 1000)
  local room = (width - spec.CHIP_PAD) * 0.93
  if natural > room then
    size = math.max(spec.CHIP_MIN_SIZE, math.floor(size * room / natural))
  end
  CR.LayFaced(button, x, spec.CHIP_TOP, width, spec.CHIP_HEIGHT, text, size,
    on and color or CR.Color("muted"))
end

-- The difficulty chips and "Have reagents" in one row.
function CR:DrawChips()
  local spec = CR.SPEC
  local config = CR.Store()
  local count = table.getn(CR.FILTERS)
  local x = Client.MOBILE_JOURNAL.MARGIN + spec.CHIP_INSET
  local width = (self.leftWidth - spec.CHIP_INSET * 2 - spec.CHIP_GAP * count)
    / (count + spec.HAVE_WEIGHT)
  local n
  for n = 1, count do
    local filter = CR.FILTERS[n]
    CR.LayChip(self.chips[n], x, width, CR.L(filter.label), config[filter.key] and true or false,
      CR.DIFFICULTY[filter.kind])
    x = x + width + spec.CHIP_GAP
  end
  CR.LayChip(self.haveButton, x, width * spec.HAVE_WEIGHT, CR.L("MOBILE_CRAFT_HAVE_MATS"),
    config.allReagents and true or false, CR.Color("tabSelected"))
end

-- The client's subclass and slot dropdowns, then search in what is left.
function CR:DrawDrops()
  local spec = CR.SPEC
  local x = Client.MOBILE_JOURNAL.MARGIN + spec.FILTER_INSET
  local usable = self.leftWidth - spec.FILTER_INSET * 2
  local rest = usable
  local n
  for n = 1, table.getn(CR.DROPS) do
    local drop, button = CR.DROPS[n], self.drops[n]
    if button then
      local shown = CR.FiltersAvailable(drop)
      CR.Show(button, shown)
      if shown then
        local width = math.floor(usable * spec[drop.share])
        local entries, picked = CR.FilterEntries(drop)
        local text = entries[1].text
        local i
        for i = 2, table.getn(entries) do
          if entries[i].index == picked then text = entries[i].text end
        end
        button.uuiX = x
        CR.At(button, x, spec.FILTER_TOP, width, spec.FILTER_HEIGHT)
        Client.PlaceMobileJournalSlices(button.slices, button, CR.S(spec.FILTER_HEIGHT))
        CR.Fit(button.label, text, spec.FILTER_SIZE,
          width - spec.DROP_TEXT_X - spec.DROP_ARROW - 20, CR.Color(picked > 0 and "tabSelected" or "tab"))
        CR.Pin(button.label, "LEFT", button, "LEFT", spec.DROP_TEXT_X, 0)
        CR.Pin(button.arrow, "RIGHT", button, "RIGHT", -12, 0)
        Client.SetObjectSize(button.arrow, CR.S(spec.DROP_ARROW), CR.S(spec.DROP_ARROW))
        x = x + width + spec.FILTER_GAP
        rest = rest - width - spec.FILTER_GAP
      end
    end
  end
  self:LaySearch(x, rest)
end

function CR:DrawFilters()
  local journal = Client.MOBILE_JOURNAL
  self:DrawChips()
  self:DrawDrops()
  if self.searchHint then
    CR.Fit(self.searchHint, CR.L("MOBILE_CRAFT_SEARCH_HINT"), journal.SEARCH_TEXT_SIZE,
      self.searchWidth - 70, CR.Color("muted"))
    CR.Show(self.searchHint, self.searchText == "")
  end
end

-- The filtered categories; a search lists matches from folded ones too.
function CR:Filter(lines)
  local config = CR.Store()
  local query = CR.Fold(self.searchText)
  local out = {}
  local l, n
  for l = 1, table.getn(lines) do
    local matches = {}
    for n = 1, table.getn(lines[l].recipes) do
      local recipe = lines[l].recipes[n]
      if CR.Passes(config, recipe) and CR.Matches(recipe, query) then
        table.insert(matches, recipe)
      end
    end
    if table.getn(matches) > 0 then
      table.insert(out, { name = lines[l].name, recipes = matches })
    end
  end
  return out
end

-- The picked recipe among the shown ones, else the first shown one.
function CR:Resolve(shown)
  local first
  local l, n
  for l = 1, table.getn(shown) do
    for n = 1, table.getn(shown[l].recipes) do
      local recipe = shown[l].recipes[n]
      if self.pending and recipe.name == self.pending then
        self.pending = nil
        self.selected = recipe.key
        self.collapsed[shown[l].name] = nil
        self.reveal = true
        self.count = 1
      end
      if recipe.key == self.selected then return recipe end
      first = first or recipe
    end
  end
  self.selected = first and first.key or nil
  self.count = 1
  return first
end

function CR:DrawList(shown)
  local spec = CR.SPEC
  local searching = self.searchText ~= ""
  local items, selectedItem = {}, nil
  local top = 0
  local l, n
  for l = 1, table.getn(shown) do
    local line = shown[l]
    local folded = not searching and line.name ~= "" and self.collapsed[line.name] and true or false
    if line.name ~= "" then
      table.insert(items, { kind = "header", top = top, height = spec.HEADER_HEIGHT,
        name = line.name, folded = folded })
      top = top + spec.HEADER_HEIGHT + spec.ROW_GAP
    end
    if not folded then
      for n = 1, table.getn(line.recipes) do
        local item = { kind = "row", top = top, height = spec.ROW_HEIGHT, recipe = line.recipes[n] }
        table.insert(items, item)
        if item.recipe.key == self.selected then selectedItem = item end
        top = top + spec.ROW_HEIGHT + spec.ROW_GAP
      end
    end
  end
  self.list:Set(items)
  if self.reveal and selectedItem then
    self.reveal = false
    self.list:Reveal(selectedItem.top, selectedItem.height)
  end
  if table.getn(items) == 0 then
    CR.Wrap(self.emptyList, CR.L("MOBILE_CRAFT_EMPTY"), spec.EMPTY_SIZE,
      self.leftWidth - 80, CR.Color("muted"))
    Client.ShowObject(self.emptyList)
  else
    Client.HideObject(self.emptyList)
  end
end

function CR:CreateHeader(n, body)
  local row = CR.Button("Header" .. n, body)
  if not row then return nil end
  row.uuiAction = "fold"
  row.slices = Client.BuildMobileJournalSlices(row, "BORDER", "Section")
  row.mark = Client.AddMobileJournalArt(row, "ARTWORK", "Fold_Minus")
  row.name = CR.Label(row, "GameFontNormalLarge")
  return row
end

function CR:DrawHeaderRow(row, item)
  local spec = CR.SPEC
  CR.At(row, 0, item.top, self.gridWidth, spec.HEADER_HEIGHT, self.list.body)
  Client.PlaceMobileJournalSlices(row.slices, row, CR.S(spec.HEADER_HEIGHT))
  Client.SetMobileJournalArt(row.mark, item.folded and "Fold_Plus" or "Fold_Minus")
  CR.Pin(row.mark, "LEFT", row, "LEFT", spec.HEADER_ICON_X, 0)
  Client.SetObjectSize(row.mark, CR.S(spec.HEADER_ICON), CR.S(spec.HEADER_ICON))
  CR.Fit(row.name, item.name, spec.HEADER_SIZE, self.gridWidth - spec.HEADER_TEXT_X - 24,
    CR.Color("heading"))
  CR.Pin(row.name, "LEFT", row, "LEFT", spec.HEADER_TEXT_X, 1)
  row.uuiSubject = item.name
end

function CR:CreateRow(n, body)
  local row = CR.Button("Row" .. n, body)
  if not row then return nil end
  row.uuiAction = "recipe"
  row.slices = Client.BuildMobileJournalSlices(row, "BORDER", "Row_Normal")
  row.framed = SB:FramedIcon(row)
  row.glyph = CR.Cell(row, "ARTWORK", "skillEasy")
  row.name = CR.Label(row)
  row.amount = CR.Label(row)
  row.check = Client.AddMobileJournalArt(row, "OVERLAY", "Status_Green_Check")
  return row
end

function CR:DrawRow(row, item)
  local spec = CR.SPEC
  local recipe = item.recipe
  local width, height = self.gridWidth, spec.ROW_HEIGHT
  CR.At(row, 0, item.top, width, height, self.list.body)
  local selected = self.selected == recipe.key
  Client.SetMobileJournalSlicesFamily(row.slices, selected and "Row_Selected" or "Row_Normal")
  Client.PlaceMobileJournalSlices(row.slices, row, CR.S(height))
  local icon = height - spec.ROW_ICON_PAD * 2
  SB:PlaceFramedIcon(row.framed, row, spec.ROW_ICON_PAD + 2, spec.ROW_ICON_PAD, icon, self.s)
  Client.SetMobileJournalIcon(row.framed.icon, CR.Read(CR.Spec().icon, recipe.index))

  local color = CR.DIFFICULTY[recipe.kind] or CR.DIFFICULTY.trivial
  local x = spec.ROW_ICON_PAD + 2 + icon + spec.ROW_TEXT_GAP
  local glyph = CR.GLYPH[recipe.kind]
  if glyph then
    CR.SetCell(row.glyph, glyph)
    CR.Pin(row.glyph, "LEFT", row, "LEFT", x, 0)
    Client.SetObjectSize(row.glyph, CR.S(spec.GLYPH_WIDTH), CR.S(spec.GLYPH_HEIGHT))
  end
  CR.Show(row.glyph, glyph ~= nil)
  x = x + spec.GLYPH_WIDTH + 8

  local right = 20
  local tracked = M.craftTracker and M.craftTracker.IsTracked(recipe.name)
  if tracked then
    CR.Pin(row.check, "RIGHT", row, "RIGHT", -right, 0)
    Client.SetObjectSize(row.check, CR.S(spec.CHECK), CR.S(spec.CHECK * 46 / 53))
    right = right + spec.CHECK + 10
  end
  CR.Show(row.check, tracked and true or false)

  local amount = recipe.available > 0 and ("[" .. recipe.available .. "]") or ""
  local amountWidth = 0
  if amount ~= "" then
    amountWidth = CR.Fit(row.amount, amount, spec.ROW_SIZE, 120, color) + 8
  end
  CR.Show(row.amount, amount ~= "")
  local name = recipe.name
  if recipe.sub then name = name .. " (" .. recipe.sub .. ")" end
  local drawn = CR.Fit(row.name, name, spec.ROW_SIZE, width - x - right - amountWidth,
    selected and { 1, 1, 1 } or color)
  CR.Pin(row.name, "LEFT", row, "LEFT", x, 0)
  CR.Pin(row.amount, "LEFT", row, "LEFT", x + drawn + 8, 0)
  row.uuiSubject = recipe
end

function CR:DrawScrollbars()
  local journal = Client.MOBILE_JOURNAL
  SB.LayScrollbar(self.bar, self.list, self.root, self.s or 1, self.scrollX,
    self.gridTop, self.gridBottom)
  local parts = self.pageBar
  local shown = self.page.max > 0 and self.recipe ~= nil
  local names = { "trackTop", "track", "trackBottom", "thumbTop", "thumb", "thumbBottom",
    "up", "down" }
  local n
  for n = 1, table.getn(names) do CR.Show(parts[names[n]], shown) end
  if shown then
    SB.LayScrollbar(parts, self.page, self.card, self.s or 1,
      self.innerWidth - journal.SCROLL_WIDTH - 16, 12, self.cardHeight - 12)
  end
end

function CR:StatLine(i)
  local line = self.statLines[i]
  if not line then
    line = { left = CR.Label(self.page.body), right = CR.Label(self.page.body) }
    self.statLines[i] = line
  end
  return line
end

function CR:ClearPage()
  local parts = { self.productButton, self.recipeName, self.requires, self.cooldown,
    self.description, self.reagentTitle, self.track, self.statDivider }
  local n
  for n = 1, table.getn(parts) do CR.Show(parts[n], false) end
  for n = 1, CR.SPEC.MAX_REAGENTS do CR.Show(self.reagents[n], false) end
  for n = 1, table.getn(self.statLines) do
    CR.Show(self.statLines[n].left, false)
    CR.Show(self.statLines[n].right, false)
  end
end

-- The recipe page, top to bottom. Returns whether it can be made now.
function CR:DrawPage(recipe)
  local spec = CR.SPEC
  self:ClearPage()
  CR.Show(self.emptyDetail, recipe == nil)
  if not recipe then
    CR.Fit(self.emptyDetail, CR.L("MOBILE_CRAFT_EMPTY"), spec.EMPTY_SIZE,
      self.innerWidth - 40, CR.Color("muted"))
    self.page:Set({}, 1, 0)
    return false
  end

  local kind, body, index = CR.Spec(), self.page.body, recipe.index
  local width = self.pageWidth - spec.PAD * 2
  local function Place(object, x, y)
    CR.At(object, x, y, nil, nil, body)
    CR.Show(object, true)
  end

  -- Icon with the amount made.
  local button = self.productButton
  if button then
    CR.At(button, spec.PAD, spec.PAD, spec.ICON, spec.ICON, body)
    CR.Show(button, true)
    SB:PlaceFramedIcon(self.productIcon, button, 0, 0, spec.ICON, self.s)
    Client.SetMobileJournalIcon(self.productIcon.icon,
      CR.Read(kind.icon, index) or "Interface\\Icons\\INV_Misc_QuestionMark")
    local made = ""
    if kind.made then
      local low, high = CR.Read(kind.made, index)
      low, high = tonumber(low) or 1, tonumber(high) or 1
      if high > 1 then made = low == high and tostring(low) or (low .. "-" .. high) end
    end
    CR.Fit(self.made, made, spec.LINE_SIZE, spec.ICON - 10, { 1, 1, 1 })
    CR.Pin(self.made, "BOTTOMRIGHT", button, "BOTTOMRIGHT", -6, 6)
    CR.Show(self.made, made ~= "")
  end

  -- Name in the product's quality colour, requirements and cooldown beside it.
  local textX = spec.PAD + spec.ICON + 24
  local textWidth = self.pageWidth - textX - spec.PAD
  local name = recipe.name
  if recipe.sub then name = name .. " (" .. recipe.sub .. ")" end
  local link = kind.link and CR.Read(kind.link, index)
  local nameColor = CR.LinkColor(link) or CR.Color("heading")
  Place(self.recipeName, textX, spec.PAD)
  local y = spec.PAD + math.max(spec.NAME_SIZE,
    CR.Wrap(self.recipeName, name, spec.NAME_SIZE, textWidth, nameColor)) + spec.LINE_GAP
  local tools = CR.Tools(index)
  if tools then
    Place(self.requires, textX, y)
    y = y + math.max(spec.LINE_SIZE, CR.Wrap(self.requires,
      "|cffffd100" .. CR.L("MOBILE_CRAFT_REQUIRES") .. "|r " .. tools,
      spec.LINE_SIZE, textWidth, { 1, 1, 1 })) + spec.LINE_GAP
  end
  local seconds = kind.cooldown and tonumber((CR.Read(kind.cooldown, index)))
  if seconds and seconds > 0 then
    local time = CR.Read("SecondsToTime", seconds)
    if type(time) ~= "string" then time = math.ceil(seconds) .. "s" end
    Place(self.cooldown, textX, y)
    y = y + math.max(spec.LINE_SIZE, CR.Wrap(self.cooldown,
      CR.L("MOBILE_CRAFT_COOLDOWN", time), spec.LINE_SIZE, textWidth, { 1, 0.13, 0.13 }))
      + spec.LINE_GAP
  end
  y = math.max(y, spec.PAD + spec.ICON) + spec.SECTION_GAP

  local text = kind.description and CR.Read(kind.description, index)
  if type(text) == "string" and text ~= "" then
    Place(self.description, spec.PAD, y)
    y = y + CR.Wrap(self.description, text, spec.BODY_SIZE, width, { 1, 1, 1 })
      + spec.SECTION_GAP
  end

  -- Reagent heading, with "Track this recipe" on its right.
  local reagents = CR.Reagents(index)
  local count = math.min(table.getn(reagents), spec.MAX_REAGENTS)
  local tracker = M.craftTracker
  local rowHeight = spec.TRACK_HEIGHT
  if count > 0 then
    Place(self.reagentTitle, spec.PAD, y + (rowHeight - spec.HEADING_SIZE) / 2)
    CR.Fit(self.reagentTitle, CR.L("MOBILE_CRAFT_REAGENTS"), spec.HEADING_SIZE,
      width - spec.TRACK_WIDTH - 16, CR.Color("heading"))
  end
  local track = self.track
  if track and tracker then
    local on = tracker.IsTracked(recipe.name)
    Client.SetMobileJournalSlicesFamily(track.slices, on and "Tab_Selected" or "Tab_Normal")
    CR.At(track, self.pageWidth - spec.PAD - spec.TRACK_WIDTH, y,
      spec.TRACK_WIDTH, spec.TRACK_HEIGHT, body)
    Client.PlaceMobileJournalSlices(track.slices, track, CR.S(spec.TRACK_HEIGHT))
    CR.Pin(track.check, "CENTER", track, "LEFT", 14 + spec.TRACK_BOX / 2, 0)
    Client.SetObjectSize(track.check, CR.S(spec.TRACK_BOX), CR.S(spec.TRACK_BOX * 46 / 53))
    CR.Show(track.check, on)
    CR.Fit(track.label, CR.L("MOBILE_CRAFT_TRACK"), spec.TRACK_SIZE,
      spec.TRACK_WIDTH - spec.TRACK_BOX - 36, on and CR.Color("tabSelected") or CR.Color("muted"))
    CR.Pin(track.label, "LEFT", track, "LEFT", spec.TRACK_BOX + 24, 1)
    CR.Show(track, true)
  end
  y = y + rowHeight + spec.REAGENT_GAP_Y

  -- Two columns, left to right then down.
  local creatable = recipe.raw ~= "used"
  -- The client refuses a cast without the tool and says so nowhere in view.
  self.missingTools = not CR.Spec().repeatable and CR.MissingTools(recipe.index) or nil
  if self.missingTools then creatable = false end
  local column = (width - spec.REAGENT_GAP_X) / 2
  local i
  for i = 1, count do
    local reagent, slot = reagents[i], self.reagents[i]
    local enough = reagent.have >= reagent.need
    if not enough then creatable = false end
    if slot then
      local row = math.floor((i - 1) / 2)
      CR.At(slot, spec.PAD + ((i - 1) % 2) * (column + spec.REAGENT_GAP_X),
        y + row * (spec.REAGENT_HEIGHT + spec.REAGENT_GAP_Y), column, spec.REAGENT_HEIGHT, body)
      SB:PlaceFramedIcon(slot.framed, slot, 4, (spec.REAGENT_HEIGHT - spec.REAGENT_ICON) / 2,
        spec.REAGENT_ICON, self.s)
      Client.SetMobileJournalIcon(slot.framed.icon,
        type(reagent.icon) == "string" and reagent.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
      CR.Paint(slot.framed.icon, enough and { 1, 1, 1 } or { 0.45, 0.45, 0.45 })
      local x = spec.REAGENT_ICON + 20
      local color = enough and { 1, 1, 1 } or CR.Color("failed")
      CR.Fit(slot.name, reagent.name, spec.REAGENT_SIZE, column - x - 4, color)
      CR.Pin(slot.name, "BOTTOMLEFT", slot, "LEFT", x, 1)
      CR.Fit(slot.amount, reagent.have .. "/" .. reagent.need, spec.REAGENT_SIZE,
        column - x - 4, color)
      CR.Pin(slot.amount, "TOPLEFT", slot, "LEFT", x, -3)
      slot.uuiSubject = reagent.slot
      CR.Show(slot, true)
    end
  end
  if count > 0 then
    y = y + math.ceil(count / 2) * (spec.REAGENT_HEIGHT + spec.REAGENT_GAP_Y)
  end

  -- Item stats of an equippable product, in the tooltip's own colours.
  local stats = CR.StatLines(index)
  if stats then
    CR.At(self.statDivider, spec.PAD, y + spec.LINE_GAP, width, 9, body)
    CR.Show(self.statDivider, true)
    y = y + spec.STAT_PAD + 9
    for i = 1, table.getn(stats) do
      local data, line = stats[i], self:StatLine(i)
      local rightWidth = 0
      if data.right then
        rightWidth = CR.Fit(line.right, data.right, spec.STAT_SIZE, width / 2, data.rightColor) + 12
        CR.At(line.right, spec.PAD + width - rightWidth + 12, y, nil, nil, body)
        CR.Show(line.right, true)
      end
      Place(line.left, spec.PAD, y)
      local height = CR.Wrap(line.left, data.text, spec.STAT_SIZE, width - rightWidth,
        data.color or { 1, 1, 1 })
      y = y + math.max(spec.STAT_SIZE, height) + spec.STAT_GAP
    end
  end

  -- A new recipe starts at the top.
  if self.pageKey ~= recipe.key then
    self.pageKey = recipe.key
    self.page:Reset()
  end
  self.page:Set({}, 1, y + spec.PAD)
  return creatable
end

function CR:DrawActions(recipe, creatable)
  local spec = CR.SPEC
  local x, y, width = self.innerX, self.buttonTop, self.innerWidth
  local height, gap = spec.ACTION_HEIGHT, spec.ACTION_GAP
  local repeatable = CR.Spec().repeatable
  local can = recipe ~= nil and creatable and true or false
  self.canCreate = can

  CR.Show(self.createAll, repeatable)
  CR.Show(self.minus, repeatable)
  CR.Show(self.plus, repeatable)
  CR.Show(self.countText, repeatable)
  CR.Show(self.points, not repeatable)
  if repeatable then
    CR.Show(self.itemButton, false)
    CR.Show(self.itemIcon, false)
    CR.Show(self.pickWorn, false)
    CR.Show(self.pickBag, false)
  end

  if repeatable then
    local remaining = tonumber((CR.Read("GetTradeskillRepeatCount")))
    if remaining and remaining > 1 then self.count = remaining end
    self.count = math.max(1, math.min(CR.MAX_COUNT, self.count or 1))
    local fixed = spec.STEP_WIDTH * 2 + spec.COUNT_WIDTH + gap * 4
    local wide = (width - fixed) / 2
    CR.LayFaced(self.createAll, x, y, wide, height, CR.L("MOBILE_CRAFT_CREATE_ALL"),
      spec.ACTION_SIZE, can and CR.Color("cream") or CR.Color("muted"))
    local at = x + wide + gap
    CR.LayFaced(self.minus, at, y, spec.STEP_WIDTH, height, "-", spec.COUNT_SIZE,
      self.count > 1 and CR.Color("cream") or CR.Color("muted"))
    at = at + spec.STEP_WIDTH + gap
    CR.Fit(self.countText, tostring(self.count), spec.COUNT_SIZE, spec.COUNT_WIDTH, CR.Color("cream"))
    CR.Pin(self.countText, "CENTER", self.root, "TOPLEFT", at + spec.COUNT_WIDTH / 2, -(y + height / 2))
    at = at + spec.COUNT_WIDTH + gap
    CR.LayFaced(self.plus, at, y, spec.STEP_WIDTH, height, "+", spec.COUNT_SIZE,
      self.count < CR.MAX_COUNT and CR.Color("cream") or CR.Color("muted"))
    at = at + spec.STEP_WIDTH + gap
    CR.LayFaced(self.createButton, at, y, wide, height, CR.L("MOBILE_CRAFT_CREATE"),
      spec.ACTION_SIZE, CR.Color("dark"))
    CR.Tint(self.createAll, can)
  else
    local verb = CR.Read("GetCraftButtonToken")
    verb = type(verb) == "string" and M.G(verb)
    if type(verb) ~= "string" then verb = CR.L("MOBILE_CRAFT_CREATE") end
    local points = recipe and recipe.points or 0
    local half = width / 2
    local text, color = points > 0 and CR.L("MOBILE_CRAFT_POINTS", points) or "", CR.Color("heading")
    -- Why a greyed button did nothing (CR:Explain).
    local note = self.notice
    if note and GetTime() < note.till then text, color = note.text, { 1, 0.35, 0.3 } end
    CR.Fit(self.points, text, spec.POINTS_SIZE, half - 20, color)
    CR.Pin(self.points, "LEFT", self.root, "TOPLEFT", x + 8, -(y + height / 2))
    CR.LayFaced(self.createButton, x + half, y, half, height, verb, spec.ACTION_SIZE, CR.Color("dark"))
    self:DrawTarget(x, y, half, height)
  end
  CR.Tint(self.createButton, can)
  -- Plainly off while something is missing; a tap still says what (CR:Explain).
  if self.createButton then
    pcall(self.createButton.SetAlpha, self.createButton, can and 1 or 0.5)
  end
end

-- The running cast; a repeat queue shows how many are left.
function CR:DrawProgress()
  local spec = CR.SPEC
  local cast = self.cast
  local now = GetTime()
  -- After a stop signal the client's own query says whether this cast ended.
  if cast and (now > cast.start + cast.duration + 0.5
      or cast.stopped and not CR.Read("UnitCastingInfo", "player")) then
    self.cast, cast = nil, nil
  end
  CR.Show(self.progress, cast ~= nil)
  if not cast then return end
  local width = self.innerWidth - 40
  self:FillBar(self.progressFill, math.min(1, (now - cast.start) / cast.duration),
    width, spec.PROGRESS_HEIGHT)
  local text = cast.name
  local remaining = tonumber((CR.Read("GetTradeskillRepeatCount")))
  if remaining and remaining > 1 then text = text .. " (" .. remaining .. ")" end
  CR.Fit(self.progressText, text, spec.PROGRESS_SIZE, width - 40, { 1, 1, 1 })
end

function CR:Refresh()
  if not self.shown or not self.root or self.targeting then return end
  self.refreshedAt = GetTime()
  self.dirty = false
  self:UpdateScale()
  self:DrawHeader()
  if self.pending then CR.ResetClientFilters() end
  local lines, folded = CR.ReadLines()
  if folded and not self.expanding then
    -- Once per refresh: the update this raises reads the list again.
    self.expanding = true
    CR.Read(CR.Spec().expand, 0)
    lines = CR.ReadLines()
  end
  self.expanding = false
  self.lines = lines
  local shown = self:Filter(lines)
  local recipe = self:Resolve(shown)
  self.recipe = recipe
  if recipe and tonumber((CR.Read(CR.Spec().selected))) ~= recipe.index then
    CR.Read(CR.Spec().select, recipe.index)
  end
  self:DrawFilters()
  self:DrawList(shown)
  local creatable = self:DrawPage(recipe)
  self:DrawActions(recipe, creatable)
  self:DrawScrollbars()
  self:DrawProgress()
end

-- Actions ----------------------------------------------------------------------------

-- The list is read again first: a stale index could make another item.
function CR:Create(all)
  local lines = CR.ReadLines()
  local l, n
  local recipe
  for l = 1, table.getn(lines) do
    for n = 1, table.getn(lines[l].recipes) do
      if lines[l].recipes[n].key == self.selected then recipe = lines[l].recipes[n] end
    end
  end
  if recipe and not self.canCreate then
    self:Explain(recipe)
    return
  end
  if not recipe or not self.canCreate then return end
  local spec = CR.Spec()
  CR.Read(spec.select, recipe.index)
  if spec.repeatable then
    if all then self.count = math.max(1, math.min(CR.MAX_COUNT, recipe.available)) end
    CR.Read(spec.create, recipe.index, self.count)
  else
    CR.Read(spec.create, recipe.index)
  end
end

-- The Enchanting of the player and the spell that opens its window, or nil
-- (kept two seconds: the bag panel asks on every redraw).
function CR.EnchantEntry()
  local pp = M.professions
  if not pp then return nil end
  local now = GetTime()
  if CR.enchantAt and now - CR.enchantAt < 2 then return CR.enchantCache or nil end
  CR.enchantAt, CR.enchantCache = now, false
  local ok, list = pcall(pp.Scan)
  if not ok or type(list) ~= "table" then return nil end
  local i
  for i = 1, 6 do
    local entry = list[i]
    if entry and entry.key == "enchanting" then
      local spell = CR.OpeningSpell(entry)
      if spell then
        CR.enchantCache = { key = entry.key, name = entry.name, spell = spell }
        break
      end
    end
  end
  return CR.enchantCache or nil
end

-- Whether the open Craft window is Enchanting (not Beast Training).
function CR:IsEnchanting()
  local pp = M.professions
  return self.kind == "craft" and pp and pp.Lookup()[self.openName or ""] == "enchanting"
end

-- The link and icon of the item `t` (self.target) stands for, or nil once it
-- left its place.
function CR.TargetInfo(t)
  if t.kind == "worn" then
    local link = CR.Read("GetInventoryItemLink", "player", t.slot)
    if type(link) ~= "string" or link == "" then return nil end
    return link, CR.Read("GetInventoryItemTexture", "player", t.slot)
  end
  if t.kind == "trade" then
    -- The other trader's item (trade.lua).
    local link = CR.Read("GetTradeTargetItemLink", t.slot)
    if type(link) ~= "string" or link ~= t.link then return nil end
    local _, texture = CR.Read("GetTradeTargetItemInfo", t.slot)
    return link, texture
  end
  local link = M.ContainerSlotLink(t.bag, t.slot)
  if not link or link ~= t.link then return nil end
  return link, (M.ContainerSlotInfo(t.bag, t.slot))
end

-- Choosing the item: the window steps aside while the Character window or the
-- bags take a tap on it (characteritem.lua CI.StartLink); the session stays open.
function CR:PickTarget(kind)
  local CI = M.characterItems
  if not CI or not CI.StartLink then return end
  self:Close()
  CI.StartLink(kind, function(target, part) CR.Return(target, part) end,
               function() CR.Return(nil, nil) end)
end

-- The window comes back, on the item (and its slot's enchants) when one was chosen.
function CR.Return(target, part)
  local english = GetLocale and GetLocale() == "enUS"
  CR.hint = { target = target, at = GetTime(),
              search = part and english and ("Enchant " .. part) or "" }
  if CR.NativeShown("craft") then
    CR:Open("craft")
    return
  end
  local entry = CR.EnchantEntry()
  if entry then CR.CastProfession(entry) end
end

-- Draws the item to enchant (Enchanting only) in the action row's left half:
-- the linked item, which a tap unlinks, or the two ways to choose one.
function CR:DrawTarget(x, y, half, height)
  local spec = CR.SPEC
  local buttons = { self.itemButton, self.pickWorn, self.pickBag }
  local i
  local note = self.notice
  if not self:IsEnchanting() or (note and GetTime() < note.till) then
    for i = 1, 3 do CR.Show(buttons[i], false) end
    CR.Show(self.itemIcon, false)
    return
  end
  local width = half - spec.ACTION_GAP
  local link, texture
  if self.target then
    link, texture = CR.TargetInfo(self.target)
    if not link then self.target = nil end
  end
  if link then
    local name = string.gsub(link, "|H.-|h%[(.-)%]|h", "%1")
    name = string.gsub(name, "|c%x%x%x%x%x%x%x%x", "")
    local color = CR.LinkColor(link) or CR.Color("cream")
    CR.Show(self.pickWorn, false)
    CR.Show(self.pickBag, false)
    CR.Show(self.itemButton, true)
    CR.LayFaced(self.itemButton, x, y, width, height, name, 26, color)
    CR.Fit(self.itemButton.label, name, 26, width - height - 16, color)
    CR.Pin(self.itemButton.label, "LEFT", self.itemButton, "LEFT", height, 0)
    if self.itemIcon then
      pcall(self.itemIcon.SetTexture, self.itemIcon, texture)
      pcall(self.itemIcon.SetTexCoord, self.itemIcon, 0.06, 0.94, 0.06, 0.94)
      CR.At(self.itemIcon, 12, 12, height - 24, height - 24, self.itemButton)
      CR.Show(self.itemIcon, true)
    end
    return
  end
  CR.Show(self.itemButton, false)
  CR.Show(self.itemIcon, false)
  local each = (width - spec.ACTION_GAP) / 2
  CR.Show(self.pickWorn, true)
  CR.Show(self.pickBag, true)
  CR.LayFaced(self.pickWorn, x, y, each, height, CR.L("MOBILE_CRAFT_PICK_WORN"), 26, CR.Color("cream"))
  CR.LayFaced(self.pickBag, x + each + spec.ACTION_GAP, y, each, height,
    CR.L("MOBILE_CRAFT_PICK_BAG"), 26, CR.Color("cream"))
end

-- A tap on the greyed Create button says what is missing, beside the button
-- (the client's error line lies behind this window). Craft windows only: a
-- Tradeskill's button has no room for it.
function CR:Explain(recipe)
  if CR.Spec().repeatable then return end
  local text
  if self.missingTools then
    text = CR.L("MOBILE_CRAFT_REQUIRES") .. " " .. self.missingTools
  elseif recipe.raw ~= "used" then
    text = CR.L("MOBILE_CRAFT_NEED_REAGENTS")
  end
  if not text then return end
  self.notice = { text = text, till = GetTime() + 4 }
  self.dirty = true
end

function CR:ToggleTrack()
  local recipe, tracker = self.recipe, M.craftTracker
  if not recipe or not tracker then return end
  if tracker.IsTracked(recipe.name) then
    tracker.Set(recipe.name, nil)
  else
    tracker.Set(recipe.name, CR.Reagents(recipe.index), self.lineName, self.kind)
  end
end

function CR:OnTap(button)
  local action = button and button.uuiAction
  if not action then return end
  if action == "stoptarget" then
    CR.Read("SpellStopTargeting")
    return
  end
  if not self.shown then return end
  local subject = button.uuiSubject
  if action == "product" or action == "reagent" then
    if self.page:TapBlocked() then return end
    CR.ToggleTip(button, action .. tostring(subject), action == "reagent" and subject or nil)
    return
  end
  CR.HideTip()
  if action == "menu" then
    local open = self.menuKey == subject.key
    self:CloseMenu()
    if not open then self:OpenMenu(button) end
    return
  end
  self:CloseMenu()
  if action == "menupick" then
    CR.SetClientFilter(subject.drop, subject.index)
    self.collapsed = {}
    self.list:Reset()
    self.reveal = true
  elseif action == "profession" then
    if subject.name ~= self.lineName then CR.CastProfession(subject) end
  elseif action == "close" then
    self:Dismiss()
    return
  elseif action == "filter" then
    local config = CR.Store()
    config[subject] = not config[subject]
    self.list:Reset()
    self.reveal = true
  elseif action == "fold" then
    if self.list:TapBlocked() or self.searchText ~= "" then return end
    self.collapsed[subject] = not self.collapsed[subject] or nil
  elseif action == "arrow" then
    local view = subject.which == "list" and self.list or self.page
    view:Glide(subject.step * (CR.SPEC.ROW_HEIGHT + CR.SPEC.ROW_GAP))
    return
  elseif action == "recipe" then
    if self.list:TapBlocked() then return end
    if self.selected ~= subject.key then self.count = 1 end
    self.selected = subject.key
  elseif action == "track" then
    if self.page:TapBlocked() then return end
    self:ToggleTrack()
  elseif action == "minus" then
    self.count = math.max(1, (self.count or 1) - 1)
  elseif action == "plus" then
    self.count = math.min(CR.MAX_COUNT, (self.count or 1) + 1)
  elseif action == "create" then
    self:Create(false)
  elseif action == "createall" then
    self:Create(true)
  elseif action == "item" then
    self.target = nil
  elseif action == "pickworn" or action == "pickbag" then
    self:PickTarget(action == "pickworn" and "worn" or "bag")
    return
  end
  self:Refresh()
end

-- The client's window ------------------------------------------------------------------

function CR.ReadPoints(frame)
  local points = {}
  local ok, count = pcall(frame.GetNumPoints, frame)
  local i
  for i = 1, ok and tonumber(count) or 1 do
    local got, point, rel, relPoint, x, y = pcall(frame.GetPoint, frame, i)
    if got and point then table.insert(points, { point, rel, relPoint, x, y }) end
  end
  return points
end

-- Asked again each tick: the client may load and lay out its window after the
-- show event.
function CR.Conceal(kind, concealed)
  local spec = CR.KINDS[kind]
  local frame = spec and M.G(spec.host)
  if not frame or type(frame.SetAlpha) ~= "function" then return end
  CR.native = CR.native or {}
  local state = CR.native[kind]
  if concealed then
    if not state then
      local ok, alpha = pcall(frame.GetAlpha, frame)
      state = { alpha = ok and tonumber(alpha) or 1, points = CR.ReadPoints(frame) }
      CR.native[kind] = state
    end
    pcall(frame.SetAlpha, frame, 0)
    frame.uuiScreenGuardOff = true -- core/screenguard.lua leaves it off screen
    local ok, left = pcall(frame.GetLeft, frame)
    if ok and tonumber(left) and left >= (tonumber(UIParent:GetWidth()) or 0) then return end
    pcall(frame.ClearAllPoints, frame)
    pcall(frame.SetPoint, frame, "TOPLEFT", UIParent, "TOPRIGHT", 1000, 0)
  elseif state then
    CR.native[kind] = nil
    frame.uuiScreenGuardOff = nil
    pcall(frame.SetAlpha, frame, state.alpha)
    if table.getn(state.points) == 0 then return end
    pcall(frame.ClearAllPoints, frame)
    local i
    for i = 1, table.getn(state.points) do
      local p = state.points[i]
      pcall(frame.SetPoint, frame, p[1], p[2] or UIParent, p[3], p[4], p[5])
    end
  end
end

-- The stock SetSelection toggles a header it is handed, which can loop
-- (modules/professions.lua, U.ProfessionsGuardHeaderSelection).
function CR.Guard(kind)
  local name = CR.KINDS[kind].setSelection
  if CR.guarded[name] then return end
  local original = M.G(name)
  if type(original) ~= "function" or type(setglobal) ~= "function" then return end
  setglobal(name, function(id, a2, a3)
    local header
    if kind == "trade" then
      local _, entry = CR.Read("GetTradeSkillInfo", id)
      header = entry == "header"
    else
      local _, _, entry = CR.Read("GetCraftInfo", id)
      header = entry == "header"
    end
    if header then return end
    return original(id, a2, a3)
  end)
  CR.guarded[name] = true
end

function CR.NativeShown(kind)
  local frame = M.G(CR.KINDS[kind].host)
  if not frame or type(frame.IsShown) ~= "function" then return nil end
  local ok, shown = pcall(frame.IsShown, frame)
  return ok and shown and true or false
end

-- Open and close ---------------------------------------------------------------------

function CR:EnsureBuilt()
  if self.built then return true end
  if self.buildFailed then return false end
  local ok, built = pcall(self.Build, self)
  if not ok or not built then
    self.buildFailed = true
    self.failure = not ok and tostring(built) or nil
    if self.root then Client.HideObject(self.root) end
    return false
  end
  self.built = true
  return true
end

function CR:Open(kind)
  if not self:EnsureBuilt() then return false end
  local previous = self.shown and self.kind or nil
  if not previous and self.kind and self.kind ~= kind then CR.Conceal(self.kind, false) end
  self.kind = kind
  -- Opened, or switched to another profession while open.
  local name = CR.Line()
  local fresh = previous ~= kind or name ~= self.openName
  if fresh then
    self.openName = name
    self.shown = true
    self.selected, self.cast, self.targeting, self.pageKey = nil, nil, nil, nil
    self.nativeSeen, self.traded = nil, nil
    self.openedAt = GetTime()
    self.count = 1
    self.reveal = true
    self.collapsed = {}
    CR.Store().allReagents = false -- "Have reagents" starts unticked
    self:CloseMenu()
    self.list:Reset()
    self.list.scroller:Stop()
    if self.searchBox then Client.ResetMobileJournalSearch(self.searchBox) end
    self.searchText = ""
    -- An item's Enchant button (characteritem.lua, bagsdetail.lua) or the
    -- item picked here (CR:PickTarget) names the item and the words that list
    -- its enchants: the list opens filtered, and every enchant created here
    -- goes on that item without asking.
    self.target = nil
    local hint = CR.hint
    CR.hint = nil
    if hint and kind == "craft" and GetTime() - (hint.at or 0) < 5 then
      self.target = hint.target
      if hint.search and hint.search ~= "" and self.searchBox then
        pcall(self.searchBox.SetText, self.searchBox, hint.search)
      end
    end
    Client.HideObject(self.banner)
    Client.ShowObject(self.root)
    Client.RaiseMobileJournal(self.root)
  end
  CR.Guard(kind)
  -- A TradeSkill and a Craft session are separate: end the one switched from.
  if previous and previous ~= kind then CR.Leave(previous) end
  if fresh then CR.ResetClientFilters() end
  CR.Conceal(kind, true)
  local ok, err = pcall(self.Refresh, self)
  if not ok then
    self.failure = tostring(err)
    return false
  end
  return true
end

function CR:Close()
  if not self.shown then return end
  self.shown, self.targeting, self.cast, self.pending = false, nil, nil, nil
  self.target = nil
  CR.HideTip()
  self:CloseMenu()
  if self.searchBox then Client.ResetMobileJournalSearch(self.searchBox) end
  self.searchText = ""
  Client.HideObject(self.banner)
  Client.HideObject(self.root)
end

-- Ends the session: the client's frame is hidden (its OnHide closes the
-- session) and the API asked too, as CloseCraft raises no event.
function CR:Dismiss()
  local kind = self.kind
  self:Close()
  if kind then CR.Leave(kind) end
end

function CR.Leave(kind)
  local frame = M.G(CR.KINDS[kind].host)
  if frame and CR.NativeShown(kind) then CR.Read("HideUIPanel", frame) end
  CR.Read(CR.KINDS[kind].close)
  CR.Conceal(kind, false)
end

-- An enchant waits for its item: the window steps aside so it can be tapped.
function CR:SetTargeting(on)
  if (self.targeting and true or false) == on then return end
  self.targeting = on or nil
  CR.Show(self.root, not on)
  if on then
    CR.HideTip()
    self.picked = nil
    self:TargetBanner()
  else
    CR.Show(self.banner, false)
    if self.traded then
      self:Dismiss()
      return
    end
    local kind = self.kind
    if CR.NativeShown(kind) == false and self.nativeSeen then
      -- The session ended while the player was choosing the item.
      self:Close()
      CR.Conceal(kind, false)
      return
    end
    self.openedAt = GetTime()
    Client.RaiseMobileJournal(self.root)
    self.dirty = true
  end
end

-- The Character window asks which worn item takes the enchant
-- (characterpick.lua; user request 2026-12-09). This banner stays for what
-- the picker does not cover: it did not start, or was given up while the
-- spell still waits (an item in a bag is tapped in the bag).
function CR:TargetBanner()
  local picker = M.gearPicker
  local waiting = CR.Truthy((CR.Read("SpellIsTargeting")))
  -- An item is linked: the enchant goes on it, as a tap on it would. An item
  -- that left its place falls through to the picker.
  local target = self.target
  if waiting and target and not self.picked then
    local link = CR.TargetInfo(target)
    if link and not CR.Truthy((CR.Read("CursorHasItem"))) then
      self.picked = true
      if target.kind == "trade" then
        -- Cast when both accept: back to the trade window afterwards.
        self.traded = true
        CR.Read("ClickTargetTradeButton", target.slot)
      elseif target.kind == "worn" then
        CR.Read("PickupInventoryItem", target.slot)
      else
        M.PickupContainerSlot(target.bag, target.slot)
      end
      if picker then picker.DropRefused() end
      return
    end
  end
  if waiting and picker and not self.picked then
    self.picked = true
    local recipe = self.recipe
    picker.Start({
      texture = recipe and CR.Read(CR.Spec().icon, recipe.index) or nil,
      name = recipe and recipe.name or "",
      title = CR.L("MOBILE_CRAFT_TARGET"),
    })
  end
  if not self.banner then return end
  local show = waiting and not (picker and picker.Active())
  if show == (self.banner:IsShown() and true or false) then return end
  CR.Show(self.banner, show)
  if not show then return end
  local spec = CR.SPEC
  CR.Fit(self.bannerText, CR.L("MOBILE_CRAFT_TARGET"), spec.LINE_SIZE + 4,
    spec.BANNER_WIDTH - 280, CR.Color("cream"))
  CR.Pin(self.bannerText, "LEFT", self.banner, "LEFT", 30, 0)
  CR.LayFaced(self.bannerCancel, spec.BANNER_WIDTH - 232, 15, 210, spec.BANNER_HEIGHT - 30,
    CR.L("MOBILE_CRAFT_CANCEL"), spec.LINE_SIZE + 2, CR.Color("cream"), self.banner)
end

function CR:Tick()
  if self.searchBox then
    local text = Client.GetMobileJournalSearchText(self.searchBox)
    if text ~= self.searchText then
      self.searchText = text
      self.list:Reset()
      self.dirty = true
    end
  end
  if self.dirty or GetTime() - (self.refreshedAt or 0) >= 1 then self:Refresh() end
end

function CR:Update()
  local targeting = CR.Truthy((CR.Read("SpellIsTargeting")))
    or CR.Truthy((CR.Read("StaticPopup_Visible", "REPLACE_ENCHANT")))
  if self.kind == "craft" then
    self:SetTargeting(targeting)
    if not self.shown then return end
    if self.targeting then self:TargetBanner() end
  end
  CR.Conceal(self.kind, true)
  if self.targeting then return end
  -- The client closed its own window (it walked away, or another panel opened).
  local native = CR.NativeShown(self.kind)
  if native then
    self.nativeSeen = true
  elseif native == false and self.nativeSeen and GetTime() - (self.openedAt or 0) > 1 then
    local kind = self.kind
    self:Close()
    CR.Conceal(kind, false)
    return
  end
  -- A drag over the open menu must not scroll what is under it.
  if not self.menuKey then
    self.list:Step()
    self.page:Step()
  end
  if self.cast then self:DrawProgress() end
  local now = GetTime()
  if now - (self.ticked or 0) < CR.INTERVAL then return end
  self.ticked = now
  self:Tick()
end

CR.driver = CreateFrame("Frame")
do
  local events = { "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_CLOSE",
    "CRAFT_SHOW", "CRAFT_UPDATE", "CRAFT_CLOSE", "BAG_UPDATE", "SKILL_LINES_CHANGED",
    "SPELLCAST_START", "SPELLCAST_STOP", "SPELLCAST_FAILED", "SPELLCAST_INTERRUPTED",
    "SPELLCAST_DELAYED" }
  local i
  for i = 1, table.getn(events) do pcall(CR.driver.RegisterEvent, CR.driver, events[i]) end
end

function CR.OnEvent(name, a1, a2)
  if name == "TRADE_SKILL_SHOW" or name == "CRAFT_SHOW" then
    local kind = name == "CRAFT_SHOW" and "craft" or "trade"
    local ok, opened = pcall(CR.Open, CR, kind)
    if not ok or not opened then
      -- The client's own window takes over: the session stays open.
      pcall(CR.Close, CR)
      CR.Conceal(kind, false)
      M.Print("crafting: " .. tostring(not ok and opened or CR.failure))
    end
  elseif name == "TRADE_SKILL_CLOSE" or name == "CRAFT_CLOSE" then
    local kind = name == "CRAFT_CLOSE" and "craft" or "trade"
    if CR.kind == kind then CR:Close() end
    CR.Conceal(kind, false)
  elseif not CR.shown then
    return
  elseif name == "SPELLCAST_START" then
    local duration = tonumber(a2)
    if type(a1) == "string" and duration and duration > 0 then
      CR.cast = { name = a1, start = GetTime(), duration = duration / 1000 }
      CR:DrawProgress()
    end
  elseif name == "SPELLCAST_DELAYED" then
    if CR.cast then CR.cast.start = CR.cast.start + (tonumber(a1) or 0) / 1000 end
  elseif name == "SPELLCAST_STOP" or name == "SPELLCAST_FAILED" then
    -- They name no spell: a refused second press raises them too, while the
    -- craft goes on. The query still holds a finished cast during the event,
    -- so the next frame's DrawProgress decides.
    if CR.cast then CR.cast.stopped = true end
    CR.dirty = true
  elseif name == "SPELLCAST_INTERRUPTED" then
    CR.cast = nil
    CR.dirty = true
    CR:DrawProgress()
  else
    CR.dirty = true
  end
end

CR.driver:SetScript("OnEvent", function(_, name, a1, a2)
  name = name or event
  if a1 == nil then a1, a2 = arg1, arg2 end
  local ok, err = pcall(CR.OnEvent, name, a1, a2)
  if not ok then M.Print("crafting: " .. tostring(err)) end
end)
CR.driver:SetScript("OnUpdate", function()
  if not CR.shown then return end
  local ok, err = pcall(CR.Update, CR)
  if not ok and CR.failure ~= tostring(err) then
    CR.failure = tostring(err)
    M.Print("crafting: " .. CR.failure)
  end
end)
