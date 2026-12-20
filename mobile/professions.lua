-- unrealUI :: mobile/professions.lua
--
-- Mobile client: the Professions launcher (user request 2026-12-01, redrawn
-- to the user's mock-up 2026-12-05), opened by the micro bar's Professions
-- button (quickmicrobar.lua). A centred window in the mobile chrome: header
-- band with the Quick Menu's Professions icon, title and subtitle; a
-- "Primary Professions" and a "Secondary Professions" band; one framed row
-- per profession with its icon, name, rank, skill bar and action buttons
-- (gold: the profession's first castable spell; dark: a second one, such as
-- Find Minerals; never Basic Campfire).
--
-- Drawn with the quest journal's helpers and art (QJ.Client,
-- mobile/questjournalclient.lua) and the Spellbook's framed icon and emblem
-- (mobile/spellbook.lua): design units of a 941-high screen times one scale,
-- no SetScale. Both load after this file, so they are looked up at Build.
--
-- The desktop modules, core/media.lua and locales are off on mobile, so the
-- profession tables, the skill bar's atlas cells (mobile/craft.lua CR.CELLS)
-- and the strings used here are repeated; keep in step.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local pp = {}
M.professions = pp

pp.name = "UnrealUIMobileProfessions"

local ART = "Interface\\AddOns\\unrealUI\\media\\Textures\\modern-wow\\"
local PROF = ART .. "ui\\profession\\"

-- Design units (Client.MOBILE_JOURNAL: 941-high screen).
pp.SPEC = {
  WIDTH = 1240, MARGIN = 24,
  HEADER = 100, TITLE_X = 160, TITLE_SIZE = 46, TITLE_LIMIT = 360,
  DIVIDER_GAP = 14, DIVIDER_WIDTH = 24, DIVIDER_HEIGHT = 72, SUB_SIZE = 24,
  PAD = 22, TOP_GAP = 12, BOTTOM = 22,
  SECTION = 58, SECTION_GAP = 10, SECTION_TEXT_X = 34, SECTION_SIZE = 30,
  CAPTION_SIZE = 22, CAPTION_LIMIT = 420, GROUP_GAP = 4,
  ROW_MAX = 112, ROW_MIN = 80, ROW_GAP = 10,
  ICON_X = 22, ICON_PAD = 16, TEXT_GAP = 24, NAME_SIZE = 33, RANK_SIZE = 25,
  BAR_X = 430, BAR_WIDTH = 400, BAR_HEIGHT = 30, BAR_SIZE = 23, BAR_END_GAP = 34,
  BUTTON_RIGHT = 22, BUTTON_GAP = 14, BUTTON_HEIGHT = 70,
  GOLD_WIDTH = 210, GOLD_SIZE = 32, ALT_WIDTH = 180, ALT_ICON = 44, ALT_SIZE = 21,
  UNLEARN = 26, UNLEARN_TOUCH = 56,
}
-- Texels of the 2048x1024 professions atlas (mobile/craft.lua CR.CELLS).
pp.CELLS = {
  rankBackground = { 611, 1062, 769, 798 },
  rankBorder = { 1359, 1810, 133, 162 },
}
-- The Quick Menu's Professions cell of micro-icons (1024x512, 128 cells,
-- cell 2's normal version at index 4: quickmicrobar.lua).
pp.EMBLEM_ICON = { 512 / 1024, 640 / 1024, 0, 128 / 512 }
pp.EMBLEM_FALLBACK = "Interface\\QuestFrame\\UI-QuestLog-BookIcon"
pp.ranks = { 75, 150, 225, 300 }

pp.NAMES = {
  alchemy = { "Alchemy", "Alchimie", "Алхимия", "炼金术" },
  blacksmithing = { "Blacksmithing", "Forge", "Кузнечное дело", "锻造" },
  enchanting = { "Enchanting", "Enchantement", "Наложение чар", "附魔" },
  engineering = { "Engineering", "Ingénierie", "Инженерное дело", "工程学" },
  herbalism = { "Herbalism", "Herboristerie", "Травничество", "草药学" },
  leatherworking = { "Leatherworking", "Travail du cuir", "Кожевничество",
                     "制皮" },
  mining = { "Mining", "Minage", "Горное дело", "采矿" },
  skinning = { "Skinning", "Dépeçage", "Снятие шкур", "剥皮" },
  tailoring = { "Tailoring", "Couture", "Портняжное дело", "裁缝" },
  cooking = { "Cooking", "Cuisine", "Кулинария", "烹饪" },
  fishing = { "Fishing", "Pêche", "Рыбная ловля", "钓鱼" },
  firstaid = { "First Aid", "Secourisme", "Первая помощь", "急救" },
  poisons = { "Poisons", "Яды", "毒药" },
}
pp.SECONDARY = { poisons = true, cooking = true, fishing = true, firstaid = true }
pp.SPELL_NAMES = {
  cooking = { "Basic Campfire", "Feu de camp basique", "Простой костер",
              "Простой костёр", "基础营火" },
}
pp.ICONS = {
  alchemy = { "trade_alchemy" },
  blacksmithing = { "trade_blacksmithing" },
  enchanting = { "trade_engraving" },
  engineering = { "trade_engineering" },
  herbalism = { "inv_misc_flower_02" },
  leatherworking = { "inv_misc_armorkit_17" },
  mining = { "spell_fire_flameblades", "spell_nature_earthquake" },
  skinning = { "inv_misc_pelt_wolf_01" },
  tailoring = { "trade_tailoring" },
  cooking = { "inv_misc_food_15", "spell_fire_fire" },
  fishing = { "trade_fishing" },
  firstaid = { "spell_holy_sealofsacrifice" },
  poisons = { "trade_brewpoison" },
}
-- The gold button's word (pp.STRINGS key) by profession; "craft" otherwise.
pp.VERBS = { fishing = "fish", cooking = "cook", herbalism = "track" }

pp.STRINGS = {
  enUS = {
    title = "Professions",
    subtitle = "Tap a profession to craft.",
    primary = "Primary Professions", secondary = "Secondary Professions",
    primaryCaption = "Crafting & Gathering Professions",
    secondaryCaption = "Gathering & Utility Professions",
    first = "First Profession", second = "Second Profession",
    missing = "Visit a trainer to learn a profession.",
    notLearned = "Not learned", fishing = "Fishing", cooking = "Cooking",
    firstaid = "First Aid",
    ranks = { "Apprentice", "Journeyman", "Expert", "Artisan" },
    craft = "Craft", fish = "Fish", cook = "Cook", track = "Track",
    unlearn = "Unlearn", cancel = "Cancel",
    confirm = "Unlearn %s?\nAll skill and known recipes will be lost.",
  },
  frFR = {
    title = "Metiers",
    subtitle = "Touchez un metier pour fabriquer.",
    primary = "Metiers principaux", secondary = "Metiers secondaires",
    primaryCaption = "Metiers d'artisanat et de recolte",
    secondaryCaption = "Metiers de recolte et utilitaires",
    first = "Premier metier", second = "Second metier",
    missing = "Voyez un maitre pour apprendre un metier.",
    notLearned = "Non appris", fishing = "Peche", cooking = "Cuisine",
    firstaid = "Secourisme",
    ranks = { "Apprenti", "Compagnon", "Expert", "Artisan" },
    craft = "Fabriquer", fish = "Pecher", cook = "Cuisiner", track = "Detecter",
    unlearn = "Desapprendre", cancel = "Annuler",
    confirm = "Desapprendre %s ?\nToute la competence et les recettes connues seront perdues.",
  },
  ruRU = {
    title = "Профессии",
    subtitle = "Выберите профессию для крафта.",
    primary = "Основные профессии", secondary = "Второстепенные профессии",
    primaryCaption = "Ремесло и собирательство",
    secondaryCaption = "Собирательство и вспомогательные",
    first = "Первая профессия", second = "Вторая профессия",
    missing = "Посетите учителя, чтобы изучить профессию.",
    notLearned = "Не изучено", fishing = "Рыбная ловля", cooking = "Кулинария",
    firstaid = "Первая помощь",
    ranks = { "Ученик", "Подмастерье", "Умелец", "Мастеровой" },
    craft = "Создать", fish = "Рыбачить", cook = "Готовить", track = "Искать",
    unlearn = "Забыть", cancel = "Отмена",
    confirm = "Забыть профессию %s?\nВесь навык и известные рецепты будут потеряны.",
  },
  zhCN = {
    title = "专业",
    subtitle = "点击专业即可制造。",
    primary = "主要专业", secondary = "辅助专业",
    primaryCaption = "制造与采集专业", secondaryCaption = "采集与辅助专业",
    first = "第一专业", second = "第二专业",
    missing = "拜访训练师来学习一项专业。",
    notLearned = "未学习", fishing = "钓鱼", cooking = "烹饪",
    firstaid = "急救",
    ranks = { "学徒", "熟练工", "专家", "工匠" },
    craft = "制造", fish = "钓鱼", cook = "烹饪", track = "追踪",
    unlearn = "遗忘", cancel = "取消",
    confirm = "遗忘%s？\n所有技能等级和已知配方都将丢失。",
  },
}

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

-- pcall on a client global; ok followed by its results.
local function Call(name, a, b, c)
  local fn = Global(name)
  if type(fn) ~= "function" then return false end
  return pcall(fn, a, b, c)
end

local function SetShown(region, shown)
  if not region then return end
  if shown then region:Show() else region:Hide() end
end

-- ---------------------------------------------------------------------------
-- Data (modules/spellbookprofessions.lua: prof.Scan, prof.FindSpells)
-- ---------------------------------------------------------------------------
function pp.BookType()
  local book = Global("BOOKTYPE_SPELL")
  if type(book) ~= "string" or book == "" then book = "spell" end
  return book
end

function pp.Lookup()
  if pp.lookup then return pp.lookup end
  local lookup = {}
  local key, names
  for key, names in pairs(pp.NAMES) do
    local i
    for i = 1, table.getn(names) do lookup[names[i]] = key end
  end
  pp.lookup = lookup
  return lookup
end

-- Appends spellbook tab `tab`'s spells to `list`.
function pp.TabSpells(list, tab)
  local ok, _, _, offset, count = Call("GetSpellTabInfo", tab)
  offset, count = tonumber(offset), tonumber(count)
  if not ok or not offset or not count then return list end
  local book = pp.BookType()
  local slot
  for slot = offset + 1, offset + count do
    local nameOk, name, rank = Call("GetSpellName", slot, book)
    if nameOk and type(name) == "string" then
      local iconOk, icon = Call("GetSpellTexture", slot, book)
      table.insert(list, {
        slot = slot, name = name,
        rank = type(rank) == "string" and rank or "",
        icon = iconOk and type(icon) == "string" and string.lower(icon) or "",
      })
    end
  end
  return list
end

function pp.GeneralSpells()
  return pp.TabSpells({}, 1)
end

function pp.AllSpells()
  local list = {}
  local ok, tabs = Call("GetNumSpellTabs")
  tabs = ok and tonumber(tabs) or 1
  local tab
  for tab = 1, tabs do pp.TabSpells(list, tab) end
  return list
end

function pp.FindSpells(entry, spells)
  -- Poisons is a Rogue class skill: its spell is past the General tab.
  if entry.key == "poisons" then spells = pp.AllSpells() end
  local found, seen = {}, {}
  local function Add(spell)
    if spell and not seen[spell.name] and table.getn(found) < 2 then
      table.insert(found, spell)
      seen[spell.name] = true
    end
  end
  local i, n
  local byName
  for i = 1, table.getn(spells) do
    if spells[i].name == entry.name then byName = spells[i] end
  end
  Add(byName)
  local names = pp.SPELL_NAMES[entry.key] or {}
  for n = 1, table.getn(names) do
    for i = 1, table.getn(spells) do
      if spells[i].name == names[n] then Add(spells[i]) end
    end
  end
  local icons = pp.ICONS[entry.key]
  for n = 1, table.getn(icons) do
    local match
    local length = string.len(icons[n])
    for i = 1, table.getn(spells) do
      local spell = spells[i]
      if not seen[spell.name] and string.sub(spell.icon, -length) == icons[n] then
        match = spell
      end
    end
    Add(match)
  end
  return found
end

-- Entries by row (1-2 primary, then Poisons, Fishing, Cooking, First Aid);
-- an unlearned row is absent.
function pp.Scan()
  local lookup = pp.Lookup()
  local primary, secondary = {}, {}
  local ok, count = Call("GetNumSkillLines")
  count = ok and tonumber(count) or 0
  local i
  for i = 1, count do
    local lineOk, name, header, _, rank, _, modifier, maxRank =
      Call("GetSkillLineInfo", i)
    if header == 0 then header = nil end
    local key = lineOk and not header and type(name) == "string" and lookup[name]
    if key then
      local entry = {
        key = key, name = name, rank = tonumber(rank) or 0,
        modifier = tonumber(modifier) or 0, maxRank = tonumber(maxRank) or 0,
      }
      if pp.SECONDARY[key] then
        secondary[key] = entry
      elseif table.getn(primary) < 2 then
        table.insert(primary, entry)
      end
    end
  end
  local list = { primary[1], primary[2], secondary.poisons, secondary.fishing,
                 secondary.cooking, secondary.firstaid }
  local spells = pp.GeneralSpells()
  for i = 1, 6 do
    if list[i] then list[i].spells = pp.FindSpells(list[i], spells) end
  end
  return list
end

-- ---------------------------------------------------------------------------
-- Drawing helpers (mobile/craft.lua CR.*)
-- ---------------------------------------------------------------------------
function pp.S(value)
  return value * (pp.s or 1)
end

function pp.Color(name)
  return pp.Client.MOBILE_JOURNAL.COLOR[name]
end

function pp.Paint(object, color)
  if object and color then pp.Client.SetMapDrawerColor(object, color) end
end

-- TOPLEFT of `object` at design (x, y) from `owner`'s top-left.
function pp.At(object, x, y, width, height, owner)
  if not object then return end
  pp.Client.PlaceMapDrawerObject(object, "TOPLEFT", owner or pp.frame, "TOPLEFT",
    pp.S(x), -pp.S(y))
  if width or height then
    pp.Client.SetObjectSize(object, width and pp.S(width) or nil,
      height and pp.S(height) or nil)
  end
end

function pp.Pin(object, point, relative, relativePoint, x, y)
  if object and relative then
    pp.Client.PlaceMapDrawerObject(object, point, relative, relativePoint,
      pp.S(x or 0), pp.S(y or 0))
  end
end

function pp.Cover(object, target, inset)
  if not object or not target then return end
  local d = pp.S(inset or 0)
  pp.Client.PlaceMapDrawerObject(object, "TOPLEFT", target, "TOPLEFT", d, -d)
  pp.Client.PlaceMapDrawerObject(object, "BOTTOMRIGHT", target, "BOTTOMRIGHT", -d, d, true)
end

-- The bar art's painted frame is rows 3..22 of its 29 (mobile/craft.lua).
function pp.CoverBar(texture, bar, height)
  if not texture or not bar then return end
  pp.Client.PlaceMapDrawerObject(texture, "TOPLEFT", bar, "TOPLEFT", 0, pp.S(height * 3 / 19))
  pp.Client.PlaceMapDrawerObject(texture, "BOTTOMRIGHT", bar, "BOTTOMRIGHT",
    0, -pp.S(height * 7 / 19), true)
end

function pp.Label(owner, template)
  return pp.Client.AddMobileJournalLabel(owner, template or "GameFontHighlight")
end

function pp.Fit(label, text, size, limit, color)
  if not label then return 0 end
  pp.Client.SizeMobileJournalLabel(label, pp.S(size))
  local width = pp.Client.FitMobileJournalLabel(label, text, pp.S(limit))
  pp.Paint(label, color)
  return width / (pp.s or 1)
end

function pp.Wrap(label, text, size, width, color)
  if not label then return 0 end
  pp.Client.SizeMobileJournalLabel(label, pp.S(size))
  local height = pp.Client.WrapMobileJournalLabel(label, text, pp.S(width))
  pp.Paint(label, color)
  return height / (pp.s or 1)
end

function pp.Texture(owner, layer, path)
  if not owner then return nil end
  local ok, texture = pcall(owner.CreateTexture, owner, nil, layer or "ARTWORK")
  if not ok or not texture then return nil end
  if path then pcall(texture.SetTexture, texture, path) end
  return texture
end

function pp.Cell(owner, layer, name)
  local texture = pp.Texture(owner, layer, PROF .. "professions")
  local c = pp.CELLS[name]
  if texture and c then
    pcall(texture.SetTexCoord, texture, c[1] / 2048, c[2] / 2048, c[3] / 1024, c[4] / 1024)
  end
  return texture
end

function pp.Button(parent, onClick)
  return pp.Client.CreateMapDrawerButton(nil, parent, nil, function(button)
    local ok, err = pcall(onClick, button)
    if not ok and M.Print then M.Print("professions: " .. tostring(err)) end
  end)
end

function pp.FacedButton(parent, family, onClick)
  local button = pp.Button(parent, onClick)
  if button then
    button.slices = pp.Client.BuildMobileJournalSlices(button, "BORDER", family)
    button.label = pp.Label(button, "GameFontNormal")
  end
  return button
end

-- A framed square icon (the Spellbook's gold border), or a plain one.
function pp.Icon(owner)
  local SB = M.spellbook
  if SB and SB.FramedIcon then return SB:FramedIcon(owner) end
  return { icon = pp.Texture(owner, "ARTWORK") }
end

function pp.PlaceIcon(framed, owner, x, y, size)
  local SB = M.spellbook
  if SB and SB.PlaceFramedIcon and framed.border then
    SB:PlaceFramedIcon(framed, owner, x, y, size, pp.s)
  else
    pp.At(framed.icon, x, y, size, size, owner)
  end
end

function pp.SetIcon(framed, path, learned)
  pp.Client.SetMobileJournalIcon(framed.icon, path)
  if framed.icon then pcall(framed.icon.SetDesaturated, framed.icon, not learned) end
  local shade = learned and { 1, 1, 1 } or { 0.55, 0.55, 0.55 }
  pp.Paint(framed.icon, shade)
end

-- ---------------------------------------------------------------------------
-- Building
-- ---------------------------------------------------------------------------
function pp.BuildHeader(frame)
  local Client = pp.Client
  pp.header = Client.AddMobileJournalArt(frame, "BORDER", "Header_Background")
  local SB = M.spellbook
  local e = SB and SB.EMBLEM
  if e then
    pp.emblem = pp.Texture(frame, "OVERLAY", SB.ART.emblem)
    if pp.emblem then
      pcall(pp.emblem.SetTexCoord, pp.emblem, 0, e.box[1] / e.canvas[1], 0, e.box[2] / e.canvas[2])
    end
  end
  local holder = Client.CreateMobileJournalPanel(nil, frame, 3)
  if holder then
    local c = pp.EMBLEM_ICON
    pp.emblemIcon = pp.Texture(holder, "OVERLAY",
      e and SB.ART.microIcons or pp.EMBLEM_FALLBACK)
    if pp.emblemIcon and e then
      pcall(pp.emblemIcon.SetTexCoord, pp.emblemIcon, c[1], c[2], c[3], c[4])
    end
  end
  pp.title = pp.Label(frame, "GameFontNormalLarge")
  pp.divider = Client.AddMobileJournalArt(frame, "ARTWORK", "Header_Separator")
  pp.subtitle = pp.Label(frame)
  pp.close = pp.Button(frame, function() pp.Close() end)
  if pp.close then
    if M.padClose then M.padClose.Add(pp.close) end
    Client.RaiseMobileJournalObject(pp.close, frame, 4)
    pp.close.art = pp.Texture(pp.close, "ARTWORK")
    if pp.close.art then M.uiArt.SetClose(pp.close.art) end -- mobile/uiart.lua
  end
end

function pp.BuildSection(frame)
  local band = pp.Client.CreateMobileJournalPanel(nil, frame, 1)
  if not band then return nil end
  band.slices = pp.Client.BuildMobileJournalSlices(band, "BORDER", "Section")
  band.title = pp.Label(band, "GameFontNormalLarge")
  band.caption = pp.Label(band)
  return band
end

function pp.BuildRow(frame, index)
  local Client = pp.Client
  local row = Client.CreateMobileJournalPanel(nil, frame, 1)
  if not row then error("row " .. index) end
  row.index = index
  row.primary = index <= 2
  row.border = Client.BuildMobileJournalFrame(row, "BORDER", "Content_Tile")
  row.framed = pp.Icon(row)
  row.name = pp.Label(row, "GameFontNormalLarge")
  row.rank = pp.Label(row)

  local bar = Client.CreateMobileJournalPanel(nil, row, 1)
  row.bar = bar
  if bar then
    bar.track = pp.Cell(bar, "BACKGROUND", "rankBackground")
    bar.fill = pp.Texture(bar, "ARTWORK", PROF .. "professions-progress-fill")
    bar.border = pp.Cell(bar, "OVERLAY", "rankBorder")
    local over = Client.CreateMobileJournalPanel(nil, bar, 1)
    bar.text = pp.Label(over or bar)
  end

  if row.primary then
    row.unlearn = pp.Button(row, function() pp.ConfirmUnlearn(row) end)
    if row.unlearn then
      row.unlearn.icon = pp.Texture(row.unlearn, "ARTWORK",
        "Interface\\Buttons\\UI-GroupLoot-Pass-Up")
    end
  end

  row.gold = pp.FacedButton(row, "Button_Gold", function(b) pp.Cast(b) end)
  if row.gold then Client.ClearMobileJournalLabelShadow(row.gold.label) end
  row.alt = pp.FacedButton(row, "Button_Dark", function(b) pp.Cast(b) end)
  if row.alt then row.alt.framed = pp.Icon(row.alt) end
  return row
end

function pp.Build()
  local QJ = M.questJournal
  if not QJ or not QJ.Client or not M.uiArt then
    error("the quest journal's helpers did not load")
  end
  pp.Client = QJ.Client
  local Client = pp.Client
  local locale = type(GetLocale) == "function" and GetLocale() or "enUS"
  pp.L = pp.STRINGS[locale] or pp.STRINGS.enUS

  local frame = CreateFrame("Frame", pp.name, UIParent)
  pp.frame = frame
  frame:Hide()
  -- At HIGH the client's own HUD buttons draw over it (Client.CreateMobileJournal).
  frame:SetFrameStrata("FULLSCREEN_DIALOG")
  if frame.SetToplevel then pcall(frame.SetToplevel, frame, true) end
  frame:EnableMouse(true)
  -- The rim over the header band, which runs under it as the fill does.
  pp.border = Client.BuildMobileJournalFrame(frame, "ARTWORK", "List_Tile")
  pp.BuildHeader(frame)
  pp.sections = { pp.BuildSection(frame), pp.BuildSection(frame) }
  pp.rows = {}
  local i
  for i = 1, 6 do pp.rows[i] = pp.BuildRow(frame, i) end
  -- Poisons (3) is class-specific: its row is left out when missing.
  pp.missing = { [1] = pp.L.first, [2] = pp.L.second, [4] = pp.L.fishing,
                 [5] = pp.L.cooking, [6] = pp.L.firstaid }

  local events = { "SKILL_LINES_CHANGED", "SPELLS_CHANGED", "TRADE_SKILL_SHOW",
                   "CRAFT_SHOW" }
  for i = 1, table.getn(events) do
    pcall(frame.RegisterEvent, frame, events[i])
  end
  frame:SetScript("OnEvent", function()
    if not frame:IsShown() then return end
    if event == "TRADE_SKILL_SHOW" or event == "CRAFT_SHOW" then
      -- The recipe window opens over it.
      pp.Close()
    else
      pp.Fill()
    end
  end)
  frame:SetScript("OnHide", function()
    if pp.confirmName then Call("StaticPopup_Hide", pp.POPUP) end
  end)
  local special = Global("UISpecialFrames")
  if type(special) == "table" then table.insert(special, pp.name) end
  pp.built = true
end

-- ---------------------------------------------------------------------------
-- Layout
-- ---------------------------------------------------------------------------
function pp.UpdateScale()
  local s, _, H = pp.Client.GetMobileJournalScale()
  pp.s = s or pp.s or 1
  pp.screenHeight = H or pp.screenHeight or pp.Client.MOBILE_JOURNAL.DESIGN_HEIGHT
end

function pp.LayHeader(W)
  local spec, journal = pp.SPEC, pp.Client.MOBILE_JOURNAL
  local inset = UnrealUIMobile.frameBorder.FILL_INSET * journal.FRAME_UNIT
  pp.At(pp.header, inset, inset, W - inset * 2, spec.HEADER - inset)
  local SB = M.spellbook
  local e = SB and SB.EMBLEM
  local middle = spec.HEADER / 2
  if e then
    pp.At(pp.emblem, journal.EMBLEM_X, journal.EMBLEM_Y, e.box[1], e.box[2])
    pp.At(pp.emblemIcon, journal.EMBLEM_X + e.centre[1] - e.iconSize / 2,
      journal.EMBLEM_Y + e.centre[2] - e.iconSize / 2, e.iconSize, e.iconSize)
  else
    pp.At(pp.emblemIcon, 24, middle - 36, 72, 72)
  end
  local closeX = W - journal.CLOSE_RIGHT - journal.CLOSE_WIDTH
  pp.At(pp.close, closeX, journal.CLOSE_TOP, journal.CLOSE_WIDTH, journal.CLOSE_HEIGHT)
  pp.Cover(pp.close and pp.close.art, pp.close)

  local titleWidth = pp.Fit(pp.title, pp.L.title, spec.TITLE_SIZE, spec.TITLE_LIMIT,
    pp.Color("cream"))
  pp.Pin(pp.title, "LEFT", pp.frame, "TOPLEFT", spec.TITLE_X, -middle)
  local dividerX = spec.TITLE_X + titleWidth + spec.DIVIDER_GAP
  pp.At(pp.divider, dividerX, middle - spec.DIVIDER_HEIGHT / 2, spec.DIVIDER_WIDTH,
    spec.DIVIDER_HEIGHT)
  local subX = dividerX + spec.DIVIDER_WIDTH + spec.DIVIDER_GAP
  pp.Fit(pp.subtitle, pp.L.subtitle, spec.SUB_SIZE, closeX - 20 - subX,
    pp.Color("section"))
  pp.Pin(pp.subtitle, "LEFT", pp.frame, "TOPLEFT", subX, -middle)
end

function pp.LaySection(band, y, W, title, caption)
  if not band then return end
  local spec = pp.SPEC
  pp.At(band, spec.PAD, y, W - spec.PAD * 2, spec.SECTION)
  pp.Client.PlaceMobileJournalSlices(band.slices, band, pp.S(spec.SECTION))
  pp.Fit(band.title, title, spec.SECTION_SIZE, (W - spec.PAD * 2) / 2, pp.Color("heading"))
  pp.Pin(band.title, "LEFT", band, "LEFT", spec.SECTION_TEXT_X, 0)
  pp.Fit(band.caption, caption, spec.CAPTION_SIZE, spec.CAPTION_LIMIT, pp.Color("muted"))
  pp.Pin(band.caption, "RIGHT", band, "RIGHT", -spec.SECTION_TEXT_X, 0)
end

function pp.LayFaced(button, x, y, width, height, owner)
  pp.At(button, x, y, width, height, owner)
  pp.Client.PlaceMobileJournalSlices(button.slices, button, pp.S(height))
end

-- `row` at (x, y), `w` x `h`, drawn for `entry` (nil: not learned).
function pp.LayRow(row, x, y, w, h, entry)
  local spec, Client = pp.SPEC, pp.Client
  local learned = entry and true or false
  pp.At(row, x, y, w, h)
  Client.LayMobileJournalFrame(row.border, row, pp.S(Client.MOBILE_JOURNAL.FRAME_UNIT))

  local size = h - spec.ICON_PAD * 2
  pp.PlaceIcon(row.framed, row, spec.ICON_X, spec.ICON_PAD, size)
  local path = "Interface\\Icons\\INV_Scroll_04"
  if learned then
    local spell = entry.spells[1]
    path = spell and spell.icon ~= "" and spell.icon or
           "Interface\\Icons\\" .. pp.ICONS[entry.key][1]
  elseif not row.primary then
    path = "Interface\\Icons\\" .. pp.ICONS[pp.ROW_KEYS[row.index]][1]
  end
  pp.SetIcon(row.framed, path, learned)

  -- Buttons from the right: gold, then the dark one beside it.
  local castable = {}
  local i
  if learned then
    for i = 1, table.getn(entry.spells) do
      local spell = entry.spells[i]
      local ok, passive = Call("IsSpellPassive", spell.slot, pp.BookType())
      -- Basic Campfire gets no button: it does nothing from one on mobile, and
      -- the client has no way to put it on the action bar (user, 2026-12-05).
      local campfire
      local names = pp.SPELL_NAMES[entry.key] or {}
      local n
      for n = 1, table.getn(names) do
        if spell.name == names[n] then campfire = true end
      end
      if not campfire and not (ok and passive and passive ~= 0) then
        table.insert(castable, spell)
      end
    end
  end
  -- `right`: where the next button ends; `left`: the leftmost button's edge.
  local right = w - spec.BUTTON_RIGHT
  local left = right
  local buttonY = (h - spec.BUTTON_HEIGHT) / 2
  local gold, alt = row.gold, row.alt
  local goldSpell, altSpell = castable[1], castable[2]
  if gold then
    gold.spell = goldSpell
    SetShown(gold, goldSpell and true or false)
    if goldSpell then
      right = right - spec.GOLD_WIDTH
      pp.LayFaced(gold, right, buttonY, spec.GOLD_WIDTH, spec.BUTTON_HEIGHT, row)
      local verb = pp.L[pp.VERBS[entry.key] or "craft"]
      pp.Fit(gold.label, verb, spec.GOLD_SIZE, spec.GOLD_WIDTH - 30, pp.Color("dark"))
      pp.Pin(gold.label, "CENTER", gold, "CENTER", 0, 0)
      left = right
      right = right - spec.BUTTON_GAP
    end
  end
  if alt then
    alt.spell = altSpell
    SetShown(alt, altSpell and true or false)
    if altSpell then
      right = right - spec.ALT_WIDTH
      pp.LayFaced(alt, right, buttonY, spec.ALT_WIDTH, spec.BUTTON_HEIGHT, row)
      local pad = (spec.BUTTON_HEIGHT - spec.ALT_ICON) / 2
      pp.PlaceIcon(alt.framed, alt, pad + 4, pad, spec.ALT_ICON)
      pp.Client.SetMobileJournalIcon(alt.framed.icon, altSpell.icon)
      local textX = pad + 4 + spec.ALT_ICON + 10
      pp.Wrap(alt.label, altSpell.name, spec.ALT_SIZE, spec.ALT_WIDTH - textX - 12,
        pp.Color("cream"))
      pp.Pin(alt.label, "LEFT", alt, "LEFT", textX, 0)
      left = right
      right = right - spec.BUTTON_GAP
    end
  end

  -- Name and rank, then the bar up to the buttons (and the unlearn mark).
  local textX = spec.ICON_X + size + spec.TEXT_GAP
  local limit = (learned and spec.BAR_X - 20 or left - 20) - textX
  local nameColor = learned and pp.Color("heading") or pp.Color("muted")
  local name, rank
  if learned then
    name, rank = entry.name, pp.RankTitle(entry.maxRank)
  else
    name = pp.missing[row.index] or ""
    rank = row.primary and pp.L.missing or pp.L.notLearned
  end
  pp.Fit(row.name, name, spec.NAME_SIZE, limit, nameColor)
  pp.Pin(row.name, "BOTTOMLEFT", row, "TOPLEFT", textX, -h / 2 + 2)
  pp.Fit(row.rank, rank, spec.RANK_SIZE, limit,
    learned and pp.Color("cream") or pp.Color("muted"))
  pp.Pin(row.rank, "TOPLEFT", row, "TOPLEFT", textX, -h / 2 - 4)

  local bar = row.bar
  SetShown(bar, learned)
  SetShown(row.unlearn, learned)
  if not learned or not bar then return end
  -- The unlearn mark's touch area sits between the bar and the buttons; its
  -- glyph is centred in it, so the area's padding is the gap.
  local barEnd = left - spec.BAR_END_GAP
  if row.unlearn then
    local touch = spec.UNLEARN_TOUCH
    local unlearnX = left - spec.BUTTON_GAP - touch
    pp.At(row.unlearn, unlearnX, (h - touch) / 2, touch, touch, row)
    pp.Cover(row.unlearn.icon, row.unlearn, (touch - spec.UNLEARN) / 2)
    pp.Paint(row.unlearn.icon, { 0.85, 0.85, 0.85 })
    barEnd = unlearnX + (touch - spec.UNLEARN) / 2 - spec.BUTTON_GAP
  end
  local width = math.min(spec.BAR_WIDTH, barEnd - spec.BAR_X)
  local height = spec.BAR_HEIGHT
  pp.At(bar, spec.BAR_X, (h - height) / 2, width, height, row)
  pp.CoverBar(bar.track, bar, height)
  pp.CoverBar(bar.border, bar, height)
  local share = entry.maxRank > 0 and
    math.min(math.max(entry.rank / entry.maxRank, 0), 1) or 0
  SetShown(bar.fill, share > 0)
  if share > 0 and bar.fill then
    pp.Pin(bar.fill, "LEFT", bar, "LEFT", 6, 0)
    Client.SetObjectSize(bar.fill, pp.S((width - 12) * share), pp.S(height - 2))
    pcall(bar.fill.SetTexCoord, bar.fill, 0, share, 0, 1)
  end
  local value = entry.rank .. "/" .. entry.maxRank
  if entry.modifier > 0 then
    value = entry.rank .. " (+" .. entry.modifier .. ")/" .. entry.maxRank
  end
  pp.Fit(bar.text, value, spec.BAR_SIZE, width - 20, { 1, 1, 1 })
  pp.Pin(bar.text, "CENTER", bar, "CENTER", 0, 0)
end

-- ---------------------------------------------------------------------------
-- Content
-- ---------------------------------------------------------------------------
pp.ROW_KEYS = { nil, nil, "poisons", "fishing", "cooking", "firstaid" }

function pp.RankTitle(maxRank)
  local title = pp.L.ranks[1]
  local i
  for i = 1, table.getn(pp.ranks) do
    if maxRank >= pp.ranks[i] then title = pp.L.ranks[i] end
  end
  return title
end

-- Rows shown: both primary slots, Poisons when learned, the other three.
function pp.Fill()
  pp.UpdateScale()
  local list = pp.Scan()
  local spec = pp.SPEC
  local shown, count = {}, 0
  local i
  for i = 1, 6 do
    shown[i] = i ~= 3 or list[3] ~= nil
    if shown[i] then count = count + 1 end
    SetShown(pp.rows[i], shown[i])
  end

  local fixed = spec.HEADER + spec.TOP_GAP + (spec.SECTION + spec.SECTION_GAP) * 2
                + spec.GROUP_GAP + spec.BOTTOM - spec.ROW_GAP
  local room = pp.screenHeight - spec.MARGIN * 2 - fixed
  local rowH = math.floor(room / count) - spec.ROW_GAP
  rowH = math.max(spec.ROW_MIN, math.min(spec.ROW_MAX, rowH))

  local W = spec.WIDTH
  local rowW = W - spec.PAD * 2
  local y = spec.HEADER + spec.TOP_GAP
  pp.LaySection(pp.sections[1], y, W, pp.L.primary, pp.L.primaryCaption)
  y = y + spec.SECTION + spec.SECTION_GAP
  for i = 1, 6 do
    if i == 3 then
      y = y + spec.GROUP_GAP
      pp.LaySection(pp.sections[2], y, W, pp.L.secondary, pp.L.secondaryCaption)
      y = y + spec.SECTION + spec.SECTION_GAP
    end
    if shown[i] then
      pp.rows[i].entry = list[i]
      pp.LayRow(pp.rows[i], spec.PAD, y, rowW, rowH, list[i])
      y = y + rowH + spec.ROW_GAP
    end
  end
  local H = y - spec.ROW_GAP + spec.BOTTOM

  local frame = pp.frame
  frame:ClearAllPoints()
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  frame:SetWidth(pp.S(W))
  frame:SetHeight(pp.S(H))
  pp.Client.LayMobileJournalFrame(pp.border, frame,
    pp.S(pp.Client.MOBILE_JOURNAL.FRAME_UNIT))
  pp.LayHeader(W)
end

function pp.Cast(button)
  local spell = button.spell
  if not spell then return end
  local book = pp.BookType()
  -- The slot can have moved since the page was filled.
  local ok, name = Call("GetSpellName", spell.slot, book)
  if not ok or name ~= spell.name then
    pp.Fill()
    return
  end
  -- Documented as no longer refusing add-on callers
  -- (.claude-shared/emberveil-lua-api.md, "Behaviour changes").
  Call("CastSpell", spell.slot, book)
end

-- ---------------------------------------------------------------------------
-- Unlearn
-- ---------------------------------------------------------------------------
pp.POPUP = "UNREALUI_MOBILE_UNLEARN"

-- The skill-line index is looked up by name on accept: collapsing a Skills
-- header since the page was filled shifts every index.
function pp.Unlearn()
  local name = pp.confirmName
  pp.confirmName = nil
  if not name then return end
  local ok, count = Call("GetNumSkillLines")
  count = ok and tonumber(count) or 0
  local i
  for i = 1, count do
    local lineOk, line, header = Call("GetSkillLineInfo", i)
    if lineOk and (not header or header == 0) and line == name then
      Call("AbandonSkill", i)
      pp.Fill()
      return
    end
  end
end

function pp.ConfirmUnlearn(row)
  local dialogs = Global("StaticPopupDialogs")
  if not row.entry or type(dialogs) ~= "table" then return end
  if not dialogs[pp.POPUP] then
    dialogs[pp.POPUP] = {
      text = pp.L.confirm,
      button1 = pp.L.unlearn,
      button2 = pp.L.cancel,
      OnAccept = function() pp.Unlearn() end,
      OnCancel = function() pp.confirmName = nil end,
      timeout = 0, whileDead = 1, hideOnEscape = 1, showAlert = 1,
    }
  end
  Call("StaticPopup_Hide", pp.POPUP)
  pp.confirmName = row.entry.name
  Call("StaticPopup_Show", pp.POPUP, row.entry.name)
end

-- ---------------------------------------------------------------------------
-- Open / close
-- ---------------------------------------------------------------------------
function pp.Close()
  local frame = pp.frame
  if frame and frame:IsShown() then frame:Hide() end
end

function pp.Open()
  if not pp.built then pp.Build() end
  pp.frame:Show()
  pp.Fill()
  pp.Client.RaiseMobileJournal(pp.frame)
end

-- False when the page could not be shown.
function pp.Toggle()
  if pp.failed then return false end
  if pp.frame and pp.frame:IsShown() then
    pp.Close()
    return true
  end
  local ok, err = pcall(pp.Open)
  if not ok then
    pp.failed = true
    if pp.frame then pp.frame:Hide() end
    local chat = Global("DEFAULT_CHAT_FRAME")
    if chat then chat:AddMessage("unrealUI professions: " .. tostring(err)) end
    return false
  end
  return true
end
