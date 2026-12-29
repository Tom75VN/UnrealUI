-- unrealUI :: mobile/character.lua
--
-- Mobile client: a fullscreen Character window in the quest journal's frame
-- (user mock-up 2026-12-02), opened by the micro bar's Character button
-- (quickmicrobar.lua).
--
--   Header: portrait in the journal's emblem ring, name, "Level n Race
--   Class", faction crest at the centre, Transmogrify and Close at the right.
--   Left:   five tabs, all pages of this window. Reputation, Skills and
--           Honor are drawn by mobile/characterpages.lua (CH.PAGES); a tab
--           whose page did not build opens the client's own Character
--           window on that page instead.
--   Character page: the paper doll (four slot columns, the weapon row, the
--           model, turned by dragging it) and the Quick View stat panel.
--   Stats page: the desktop stats panel's readout (modules/characterstats.lua)
--           in three columns, each scrolled by finger; tapping a row shows
--           the breakdown the desktop shows on hover.
--
-- Inspecting a player draws this window on that unit (CH.unit; takeover, item
-- panel and honor data: mobile/inspect.lua, CH.inspect).
--
-- Drawn with the quest journal's helpers and art (QJ.Client,
-- mobile/questjournalclient.lua), as mobile/spellbook.lua: same design units
-- (941-high screen times one scale, no SetScale), frame, header, tabs and
-- buttons.
--
-- Art not delivered yet (user, 2026-12-02) is listed in CH.NEW; until its
-- key is set in CH.READY a stand-in from the existing art is drawn.
--
-- Client calls: the 1.12 stat getters measured by modules/characterstats.lua
-- (character.stat_api_1_12_return_shapes); GetInventorySlotInfo,
-- GetInventoryItemQuality, SetPortraitTexture and PlayerModel:SetUnit are
-- documented here, used by the desktop Character window, not yet
-- runtime-verified on mobile. Model:SetRotation is the desktop drag's call
-- (core/stockui.lua, WORKING_SOURCE). SetModelScale (characterstatspanel.lua's
-- path) showed no visible effect on mobile (user screenshots, 2026-12-03);
-- the character is sized by its holder frame instead (CH.SPEC.MODEL_SIZE).
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local QJ = M.questJournal
if not QJ or not QJ.Client then return end

local CH = {
  Client = QJ.Client,
  NAME = "UnrealUIMobileCharacter",
  TEXTURES = "Interface\\AddOns\\unrealUI\\media\\Textures\\",
  WHITE = "Interface\\Buttons\\WHITE8X8",
  REFRESH_INTERVAL = 0.25,
  -- The unit the window shows: the player, or the inspected player.
  unit = "player",
}
M.character = CH

CH.MOBILE = CH.TEXTURES .. "Mobile\\"
CH.ART = {
  emblem = CH.MOBILE .. "spellbook-header-emblem",
  diamond = CH.MOBILE .. "quick-drawer-diamond",
  alliance = CH.MOBILE .. "quick-drawer-alliance",
  horde = CH.MOBILE .. "quick-drawer-horde",
  microIcons = CH.MOBILE .. "micro-icons",
  divider = CH.MOBILE .. "quick-drawer-divider",
  -- Equipment slot: gold rounded rim (user art, 2026-12-03), a neutral copy
  -- tinted by item quality, and the dark fill inside the rim. Both rims have
  -- 70% opacity baked in (user, 2026-12-03): texture SetAlpha darkens here.
  rim = CH.MOBILE .. "character\\equipment-slot-border",
  rimQuality = CH.MOBILE .. "character\\equipment-slot-border-quality",
  slotFill = CH.MOBILE .. "character\\equipment-slot-fill",
  raceBackground = CH.MOBILE .. "character\\mobile-character-scene-",
}

CH.RACE_ART = {
  Human = "human", Dwarf = "dwarf", Gnome = "gnome", NightElf = "night-elf",
  Orc = "orc", Tauren = "tauren", Troll = "troll", Scourge = "undead", Undead = "undead",
}

-- Horizontal nudge of the 3D character per race token (design units, minus
-- = left): the client centres each race's render differently. Measured on
-- user screenshots 2026-12-03 (Undead sat right, Human centred); races not
-- listed stay at 0 until checked.
CH.MODEL_X = { Scourge = -16, Undead = -16 }

-- Opacity of a race's scene behind the character (default 1): the Tauren
-- scene was too contrasted, -15% then -15% more; Night Elf -20% (user,
-- 2026-12-03).
CH.SCENE_ALPHA = { Tauren = 0.70, NightElf = 0.80 }

-- Art still to come (file names under media/Textures/Mobile); CH.READY[key]
-- = true once the file is in place.
CH.NEW = {
  crestAlliance = "character-crest-alliance", -- gold medallion, header centre
  crestHorde = "character-crest-horde",
  tabCharacter = "character-tab-character",   -- gold flat tab icons
  tabStats = "character-tab-stats",
  tabReputation = "character-tab-reputation",
  tabSkills = "character-tab-skills",
  tabHonor = "character-tab-honor",
  ammoArrow = "character-ammo-arrow",
}
CH.READY = {
  -- tools/make_mobile_character_tab_icons.py (user art, 2026-12-03)
  tabCharacter = true, tabStats = true, tabReputation = true, tabSkills = true, tabHonor = true,
}

function CH.NewArt(key)
  if CH.READY[key] and CH.NEW[key] then return CH.MOBILE .. CH.NEW[key] end
  return nil
end

-- Header emblem (mobile/spellbook.lua SB.EMBLEM): canvas, art box and ring
-- centre in texels, drawn 1 texel = 1 design unit; the portrait's side.
CH.EMBLEM = { canvas = { 256, 128 }, box = { 141, 112 }, centre = { 74, 54.5 }, portrait = 92 }

-- micro-icons (1024x512, 128 cells, normal version at index cell * 2;
-- quickmicrobar.lua): stand-in tab icons.
CH.MICRO = { columns = 8, cell = 128, width = 1024, height = 512 }
CH.MICRO_CELL = { character = 0, skills = 2 }

-- Design units (Client.MOBILE_JOURNAL: 941-high screen).
CH.SPEC = {
  NAME_X = 160, NAME_Y = 32, NAME_SIZE = 42,
  SUB_Y = 72, SUB_SIZE = 28, DIAMOND = 26, DIAMOND_GAP = 8,
  CREST = 92, CREST_Y = 4, CREST_STANDIN = 62,
  TAB_X = 30, TAB_WIDTH = 262, TAB_TOP = 134, TAB_HEIGHT = 72, TAB_GAP = 20,
  TAB_ICON = 42, TAB_ICON_X = 20, TAB_TEXT_X = 76, TAB_SIZE = 31,
  CONTENT_GAP = 18,
  -- Character page, from the content frame's top-left.
  DOLL_X = 26, DOLL_GAP = 22, QUICK_SHARE = 0.42, QUICK_RIGHT = 22,
  SLOT = 84, SLOT_GAP = 12, SLOT_TOP = 26, SLOT_STEP = 106, SLOT_INSET = 4,
  RESIST = 54,
  MODEL_TOP = 14, MODEL_BOTTOM = 434,
  -- User screenshots 2026-12-03: SetModelScale 2.1 -> 3.4 changed nothing
  -- visible; the render is fitted to the holder's width and centred in it,
  -- its height MODEL_RENDER x that width. MODEL_SIZE enlarges the holder
  -- (and so the character) past the alcove; MODEL_FEET is the design y of
  -- the feet, on the scene's floor slab (user request: no floating).
  MODEL_SCALE = 3.4, MODEL_FOOT_PADDING = 0.14,
  MODEL_SIZE = 1.66, MODEL_RENDER = 0.71, MODEL_FEET = 430,
  -- Most the holder's width may be of its height (about 0.56 on 16:9).
  MODEL_MAX_ASPECT = 0.58,
  WEAPON_TOP = 458, WEAPON_GAP = 22, AMMO_SIZE = 22,
  -- Header button, TRANSMOG_GAP left of Close.
  TRANSMOG_WIDTH = 300, TRANSMOG_HEIGHT = 68, TRANSMOG_SIZE = 30, TRANSMOG_GAP = 20,
  PAD_GLYPH = 66,             -- controller glyph on those two buttons
  -- Full-height doll (CH:DollScale): the most its heights stretch and its
  -- slots grow, and the least share of its alcove's width the slots leave.
  DOLL_MAX_STRETCH = 1.8, DOLL_MAX_GROW = 1.3, DOLL_MIN_ALCOVE = 0.75,
  QUICK_TOP = 20, QUICK_HEIGHT = 560,
  QUICK_TITLE_X = 28, QUICK_TITLE_Y = 46, QUICK_TITLE_SIZE = 44,
  QUICK_RULE_Y = 88, QUICK_RULE = 24, QUICK_ROWS_Y = 116, QUICK_ROW = 58,
  QUICK_ROW_X = 14, QUICK_TEXT_X = 16, QUICK_ROW_SIZE = 28, QUICK_BOTTOM = 28,
  QUICK_LEVEL_GAP = 14,
  -- Stats page.
  STATS_TOP = 22, STATS_X = 22, STATS_GAP = 20, STATS_COLUMNS = 3,
  SECTION_TOP = 22, SECTION_SIZE = 34, SECTION_RULE = 20, SECTION_ROWS = 82,
  STAT_ROW = 48, STAT_SIZE = 27, STAT_X = 26, SECTION_GAP = 26,
  SECTION_ICON = 48,
  -- A Stats column's clip, in from its frame's top and bottom.
  CLIP_INSET = 10,
  -- A Stats column's scrollbar: its right and end margins, the room its rows
  -- leave for it, and the strip the column's tap button leaves to its arrows.
  STAT_BAR_RIGHT = 18, STAT_BAR_PAD = 22, STAT_BAR_GUTTER = 28, STAT_BAR_TAP = 50,
}

CH.COLOR = {
  gold = { 0.98, 0.78, 0.36 },
  label = { 0.95, 0.80, 0.50 },
  value = { 0.96, 0.94, 0.88 },
  up = { 0.40, 0.95, 0.35 },
  down = { 1, 0.35, 0.30 },
  stripe = { 1, 1, 1, 0.045 },
  crest = { 0.90, 0.70, 0.34 },
  emptySlot = { 0.55, 0.55, 0.55 },
}

-- Paper doll: slot names (GetInventorySlotInfo), by column top to bottom.
CH.SLOTS = {
  left1 = { "HeadSlot", "NeckSlot", "ShoulderSlot", "BackSlot" },
  left2 = { "ChestSlot", "ShirtSlot", "TabardSlot", "WristSlot" },
  right1 = { "HandsSlot", "WaistSlot", "LegsSlot", "FeetSlot" },
  right2 = { "Finger0Slot", "Finger1Slot", "Trinket0Slot", "Trinket1Slot" },
  weapons = { "MainHandSlot", "SecondaryHandSlot", "RangedSlot", "AmmoSlot" },
}

-- Tabs: key, label, art key, micro-icons stand-in, the client's Character
-- page it opens (nil: a page of this window).
CH.TABS = {
  { key = "character", art = "tabCharacter", micro = "character" },
  { key = "stats", art = "tabStats" },
  -- Only while the client would show its own Pet tab (HasPetUI); drawn by
  -- mobile/characterpet.lua. Icon: the pet's portrait until gold art exists.
  { key = "pet", portrait = "pet", native = "PetPaperDollFrame", needsPet = true },
  { key = "reputation", art = "tabReputation", native = "ReputationFrame" },
  { key = "skills", art = "tabSkills", micro = "skills", native = "SkillFrame" },
  { key = "honor", art = "tabHonor", native = "HonorFrame" },
}

-- Drag rotation (desktop U.EnableStockModelDrag: radians per unscaled pixel);
-- a cursor move after TOUCH_GAP starts a new touch.
CH.ROTATE_SPEED = 0.01
CH.TOUCH_GAP = 0.2

CH.built = false
CH.buildFailed = false
CH.shown = false
CH.page = "character"
CH.rotation = 0
CH.dirty = false
CH.opens = 0
CH.errors = 0
-- Pages drawn by other files, by tab key (mobile/characterpages.lua:
-- Reputation, Skills, Honor; mobile/characterpet.lua: Pet). Each has Build,
-- Layout, Show, Draw, OnTap and, for a list, Step (every frame); a page with a
-- model has dragArea and Rotate. A tab whose page did not build opens the
-- client's own Character window on that page instead.
CH.PAGES = {}

function CH.PageFor(key)
  local page = key and CH.PAGES[key]
  if page and page.built then return page end
  return nil
end

-- Helpers -------------------------------------------------------------------------

function CH.L(key, a)
  local text = M.L("MOBILE_CHARACTER_" .. key)
  if a ~= nil then
    local ok, value = pcall(string.format, text, a)
    if ok then text = value end
  end
  return text
end

function CH.Call(name, a, b)
  local fn = getglobal(name)
  if type(fn) ~= "function" then return false end
  return pcall(fn, a, b)
end

function CH.S(value)
  return value * (CH.s or 1)
end

function CH.At(object, x, y, width, height, owner)
  if not object then return end
  CH.Client.PlaceMapDrawerObject(object, "TOPLEFT", owner or CH.root, "TOPLEFT", CH.S(x), -CH.S(y))
  if width or height then
    CH.Client.SetObjectSize(object, width and CH.S(width) or nil, height and CH.S(height) or nil)
  end
end

function CH.Pin(object, point, relative, relativePoint, x, y)
  if object and relative then
    CH.Client.PlaceMapDrawerObject(object, point, relative, relativePoint, CH.S(x or 0), CH.S(y or 0))
  end
end

function CH.Cover(object, target, inset)
  if not object or not target then return end
  local i = inset and CH.S(inset) or 0
  CH.Client.PlaceMapDrawerObject(object, "TOPLEFT", target, "TOPLEFT", i, -i)
  CH.Client.PlaceMapDrawerObject(object, "BOTTOMRIGHT", target, "BOTTOMRIGHT", -i, i, true)
end

function CH.Label(owner, template)
  return CH.Client.AddMobileJournalLabel(owner, template or "GameFontHighlight")
end

function CH.Fit(label, text, size, limit, color)
  if not label then return 0 end
  CH.Client.SizeMobileJournalLabel(label, CH.S(size))
  local width = CH.Client.FitMobileJournalLabel(label, text, CH.S(limit))
  if color then CH.Client.SetMapDrawerColor(label, color) end
  return width / (CH.s or 1)
end

function CH.Texture(owner, layer, path)
  if not owner then return nil end
  local ok, texture = pcall(owner.CreateTexture, owner, nil, layer or "ARTWORK")
  if not ok or not texture then return nil end
  if path then pcall(texture.SetTexture, texture, path) end
  return texture
end

function CH.SetTexture(texture, path, coords)
  if not texture then return end
  local key = tostring(path) .. (coords and table.concat(coords, ",") or "")
  if texture.uuiKey == key then return end
  texture.uuiKey = key
  pcall(texture.SetTexture, texture, path)
  if coords then
    pcall(texture.SetTexCoord, texture, coords[1], coords[2], coords[3], coords[4])
  else
    pcall(texture.SetTexCoord, texture, 0, 1, 0, 1)
  end
end

function CH.Show(object, shown)
  if shown then CH.Client.ShowObject(object) else CH.Client.HideObject(object) end
end

function CH.Button(name, parent)
  return CH.Client.CreateMapDrawerButton(CH.NAME .. name, parent, nil, function(button)
    CH:OnTap(button)
  end)
end

function CH.MicroCoords(name)
  local cell = CH.MICRO_CELL[name]
  if not cell then return nil end
  local m = CH.MICRO
  local index = cell * 2
  local row = math.floor(index / m.columns)
  local x = (index - row * m.columns) * m.cell
  local y = row * m.cell
  return { x / m.width, (x + m.cell) / m.width, y / m.height, (y + m.cell) / m.height }
end

-- Data -----------------------------------------------------------------------------

function CH.Number(value)
  return tonumber(value) or 0
end

function CH.Mine()
  return CH.unit == "player"
end

function CH.Identity()
  local unit = CH.unit
  local _, name = CH.Call("UnitName", unit)
  local _, level = CH.Call("UnitLevel", unit)
  local _, race, raceToken = CH.Call("UnitRace", unit)
  local _, class, classToken = CH.Call("UnitClass", unit)
  local _, faction = CH.Call("UnitFactionGroup", unit)
  local who = {
    name = name or "", level = tonumber(level) or 0, race = race or "",
    class = class or "", classToken = classToken, faction = faction,
    raceToken = raceToken,
  }
  -- An inspected player's last known identity outlives the unit.
  if not CH.Mine() and CH.inspect then return CH.inspect.Identity(who) end
  return who
end

-- Green when a bonus raises the value, red when a malus lowers it.
function CH.Tint(plus, minus)
  if CH.Number(minus) < 0 then return CH.COLOR.down end
  if CH.Number(plus) > 0 then return CH.COLOR.up end
  return CH.COLOR.value
end

function CH.Stat(index)
  local ok, _, effective, plus, minus = CH.Call("UnitStat", "player", index)
  if not ok or not effective then return "-", CH.COLOR.value end
  return tostring(math.floor(CH.Number(effective))), CH.Tint(plus, minus)
end

-- The reads below take the Pet page's unit (mobile/characterpet.lua); without
-- one they read the player.
function CH.Armor(unit)
  local ok, _, effective, _, plus, minus = CH.Call("UnitArmor", unit or "player")
  if not ok or not effective then return "-", CH.COLOR.value end
  return tostring(math.floor(CH.Number(effective))), CH.Tint(plus, minus)
end

function CH.AttackPower(ranged, unit)
  local ok, base, plus, minus = CH.Call(ranged and "UnitRangedAttackPower" or "UnitAttackPower", unit or "player")
  if not ok or not base then return "-", CH.COLOR.value end
  local total = CH.Number(base) + CH.Number(plus) + CH.Number(minus)
  if total < 0 then total = 0 end
  return tostring(math.floor(total)), CH.Tint(plus, minus)
end

function CH.HasRanged()
  local ok, texture = CH.Call("GetInventoryItemTexture", "player", 18)
  return ok and texture and true or false
end

function CH.Damage(ranged, unit)
  local ok, low, high
  if ranged then
    if not CH.HasRanged() then return CH.L("NA") end
    local _
    ok, _, low, high = CH.Call("UnitRangedDamage", "player")
  else
    ok, low, high = CH.Call("UnitDamage", unit or "player")
  end
  if not ok or not low or not high then return "-" end
  return math.floor(CH.Number(low)) .. " - " .. math.ceil(CH.Number(high))
end

function CH.Speed(ranged, unit)
  local ok, speed
  if ranged then
    if not CH.HasRanged() then return CH.L("NA") end
    ok, speed = CH.Call("UnitRangedDamage", "player")
  else
    ok, speed = CH.Call("UnitAttackSpeed", unit or "player")
  end
  if not ok or not tonumber(speed) then return "-" end
  return string.format("%.2f", speed)
end

function CH.Skill(ranged, unit)
  local ok, base, mod
  if ranged then
    if not CH.HasRanged() then return CH.L("NA"), CH.COLOR.value end
    ok, base, mod = CH.Call("UnitRangedAttack", "player")
  else
    ok, base, mod = CH.Call("UnitAttackBothHands", unit or "player")
  end
  if not ok or not base then return "-", CH.COLOR.value end
  return tostring(CH.Number(base) + CH.Number(mod)), CH.Tint(mod, mod)
end

function CH.Defense(unit)
  local ok, base, mod = CH.Call("UnitDefense", unit or "player")
  if not ok or not base then return "-", CH.COLOR.value end
  return tostring(CH.Number(base) + CH.Number(mod)), CH.Tint(mod, mod)
end

-- Quick View: two columns of six, as the mock-up.
function CH.QuickRows()
  local rows = {}
  local stats = { "STR", "AGI", "STA", "INT", "SPI" }
  local n
  for n = 1, 5 do
    local value, color = CH.Stat(n)
    rows[n] = { label = CH.L(stats[n]), value = value, color = color }
  end
  local armor, armorColor = CH.Armor()
  rows[6] = { label = CH.L("ARMOR"), value = armor, color = armorColor }
  local power, powerColor = CH.AttackPower()
  local melee, meleeColor = CH.Skill()
  local ranged, rangedColor = CH.Skill(true)
  local defense, defenseColor = CH.Defense()
  rows[7] = { label = CH.L("POWER"), value = power, color = powerColor }
  rows[8] = { label = CH.L("DAMAGE"), value = CH.Damage() }
  rows[9] = { label = CH.L("MELEE"), value = melee, color = meleeColor }
  rows[10] = { label = CH.L("RANGED"), value = ranged, color = rangedColor }
  rows[11] = { label = CH.L("DEFENSE"), value = defense, color = defenseColor }
  rows[12] = { label = CH.L("SPEED"), value = CH.Speed() }
  local U = UnrealUI
  rows[13] = { label = U.L("ITEMLEVEL_TITLE"),
               value = tostring(U.itemLevel.Unit("player") or 0) }
  return rows
end

-- Which column of the Stats page each category of the desktop readout takes.
CH.STAT_COLUMN = {
  ITEMLEVEL_TITLE = 1,
  CHARSTATS_CAT_GENERAL = 1, CHARSTATS_CAT_ATTRIBUTES = 1, CHARSTATS_CAT_RESIST = 1,
  CHARSTATS_CAT_MELEE = 2, CHARSTATS_CAT_RANGED = 2,
  CHARSTATS_CAT_SPELL = 3, CHARSTATS_CAT_DEFENSE = 3,
}

-- Stats page: the desktop panel's categories and rows, column by column.
function CH.StatSections()
  local columns = { {}, {}, {} }
  local stats = UnrealUI and UnrealUI.CharacterStats
  if not stats then return columns end
  local ok, sections = pcall(stats.Collect)
  if not ok or type(sections) ~= "table" then
    CH.errors = CH.errors + 1
    return columns
  end
  local n
  for n = 1, table.getn(sections) do
    table.insert(columns[CH.STAT_COLUMN[sections[n].key] or 1], sections[n])
  end
  return columns
end

function CH.ReadSlot(slotName)
  local okSlot, id, empty = CH.Call("GetInventorySlotInfo", slotName)
  if not okSlot or not tonumber(id) then return nil end
  local texture, quality
  if not CH.Mine() and CH.inspect then
    texture = CH.inspect.Texture(CH.unit, id)
  else
    local _, value = CH.Call("GetInventoryItemTexture", CH.unit, id)
    texture = value
  end
  if CH.Mine() then
    local _, value = CH.Call("GetInventoryItemQuality", "player", id)
    quality = value
  elseif texture and CH.inspect then
    quality = CH.inspect.Quality(CH.unit, id)
  end
  local count
  -- Ammo, and a thrown weapon in the ranged slot (own character only: the
  -- count API reads the player, never the inspected unit).
  if texture and (slotName == "AmmoSlot" or (slotName == "RangedSlot" and CH.Mine())) then
    local _, value = CH.Call("GetInventoryItemCount", "player", id)
    count = tonumber(value)
  end
  return { id = id, empty = empty, texture = texture, quality = tonumber(quality), count = count }
end

function CH.QualityColor(quality)
  if not quality or quality < 2 then return nil end
  local r, g, b = CH.Client.GetItemQualityRGB(quality)
  return { r, g, b }
end

-- Build ------------------------------------------------------------------------------

function CH:Slot(parent, slotName, n)
  local button = CH.Button("Slot" .. n, parent)
  if not button then return nil end
  button.uuiAction = "slot"
  button.uuiSubject = slotName
  button.face = CH.Texture(button, "BACKGROUND", CH.ART.slotFill)
  CH.Cover(button.face, button)
  button.icon = CH.Texture(button, "BORDER")
  button.rim = CH.Texture(button, "ARTWORK", CH.ART.rim)
  CH.Cover(button.rim, button)
  button.count = CH.Label(button, "NumberFontNormal")
  if button.count then pcall(button.count.SetJustifyH, button.count, "RIGHT") end
  button.level = CH.Label(button, "NumberFontNormal")
  return button
end

function CH:Build()
  local Client = self.Client
  local root = Client.CreateMobileJournal(CH.NAME)
  if not root then return false end
  self.root = root
  local art = Client.AddMobileJournalArt

  self.fill = art(root, "BACKGROUND", "List_Tile")
  CH.Cover(self.fill, root)
  self.outer = Client.BuildMobileJournalFrame(root, "BORDER")
  self.header = art(root, "ARTWORK", "Header_Background")

  -- Portrait in the journal's emblem ring, on a frame above the ring.
  local e = CH.EMBLEM
  self.emblem = CH.Texture(root, "OVERLAY", CH.ART.emblem)
  if self.emblem then
    pcall(self.emblem.SetTexCoord, self.emblem, 0, e.box[1] / e.canvas[1], 0, e.box[2] / e.canvas[2])
  end
  local portraitHolder = Client.CreateMobileJournalPanel(CH.NAME .. "Portrait", root, 2)
  self.portrait = CH.Texture(portraitHolder or root, "ARTWORK")
  self.name = CH.Label(root, "GameFontNormalLarge")
  self.diamond = CH.Texture(root, "OVERLAY", CH.ART.diamond)
  self.subtitle = CH.Label(root)
  self.crest = CH.Texture(root, "OVERLAY")
  self.close = CH.Button("Close", root)
  if self.close then
    self.close.uuiAction = "close"
    self.close.art = art(self.close, "ARTWORK", "Close")
    CH.Cover(self.close.art, self.close)
  end
  self.transmog = self:FacedButton("Transmog", root, "Button_Dark", "transmog")

  -- Tabs.
  self.tabs = {}
  local n
  for n = 1, table.getn(CH.TABS) do
    local tab = self:FacedButton("Tab" .. n, root, "Tab_Normal", "tab")
    if tab then
      tab.uuiSubject = CH.TABS[n]
      tab.icon = CH.Texture(tab, "ARTWORK")
    end
    self.tabs[n] = tab
  end

  -- Content frame.
  local content = Client.CreateMobileJournalPanel(CH.NAME .. "Content", root, 1)
  if not content then return false end
  self.content = content
  self.contentFrame = Client.BuildMobileJournalFrame(content, "BORDER", "List_Tile")

  -- Character page.
  local doll = Client.CreateMobileJournalPanel(CH.NAME .. "Doll", content, 1)
  if not doll then return false end
  self.doll = doll
  self.alcove = CH.Texture(doll, "BACKGROUND")
  self.modelHolder = Client.CreateMobileJournalPanel(CH.NAME .. "ModelHolder", doll, 1)
  local okModel, model = pcall(CreateFrame, "PlayerModel", CH.NAME .. "Model", self.modelHolder or doll)
  if okModel and model then self.model = model end

  self.slots = {}
  local index = 0
  local columns = { "left1", "left2", "right1", "right2", "weapons" }
  local c
  for c = 1, table.getn(columns) do
    local list = CH.SLOTS[columns[c]]
    local r
    for r = 1, table.getn(list) do
      index = index + 1
      local slot = self:Slot(doll, list[r], index)
      if slot then
        slot.uuiColumn, slot.uuiRow = columns[c], r
        Client.RaiseMobileJournalObject(slot, doll, 3)
      end
      self.slots[index] = slot
    end
  end
  -- Controller: Up from a column's top slot goes to its bottom one (user
  -- request 2026-12-14).
  local tops = {}
  local n
  for n = 1, index do
    local slot = self.slots[n]
    if slot and slot.uuiColumn ~= "weapons" then
      if slot.uuiRow == 1 then
        tops[slot.uuiColumn] = slot
      elseif slot.uuiRow == table.getn(CH.SLOTS[slot.uuiColumn]) and tops[slot.uuiColumn] then
        tops[slot.uuiColumn].uuiPadUp = slot
      end
    end
  end
  self.ammoArrow = CH.Texture(doll, "ARTWORK")

  -- Mouse-less hit area for drag rotation (CH:StepTouch).
  self.dragArea = Client.CreateMobileJournalPanel(CH.NAME .. "DragArea", doll, 1)

  -- Quick View.
  local quick = Client.CreateMobileJournalPanel(CH.NAME .. "Quick", content, 1)
  if not quick then return false end
  self.quick = quick
  self.quickFrame = Client.BuildMobileJournalFrame(quick, "BORDER", "Content_Tile")
  self.quickTitle = CH.Label(quick, "GameFontNormalLarge")
  self.quickRule = CH.Texture(quick, "ARTWORK", CH.ART.divider)
  -- 1-12: the stats, six per column; 13: the average item level above them,
  -- across both columns (user request, 2026-12-29).
  self.quickRows = {}
  for n = 1, 13 do
    local row = {
      stripe = CH.Texture(quick, "ARTWORK", CH.WHITE),
      label = CH.Label(quick),
      value = CH.Label(quick),
    }
    if row.value then pcall(row.value.SetJustifyH, row.value, "RIGHT") end
    CH.Client.SetMapDrawerColor(row.stripe, CH.COLOR.stripe)
    self.quickRows[n] = row
  end

  -- Stats page: three column panels; rows are made as needed.
  local stats = Client.CreateMobileJournalPanel(CH.NAME .. "Stats", content, 1)
  if not stats then return false end
  self.stats = stats
  self.statColumns = self:BuildColumns(stats, "StatsColumn")
  local c
  for c = 1, CH.SPEC.STATS_COLUMNS do
    if self.statColumns[c] then self:BuildStatScroll(self.statColumns[c], c) end
  end

  -- Pages of other files; one that fails stays off and its tab opens the
  -- client's page.
  local key, page
  for key, page in pairs(CH.PAGES) do
    local ok, built = pcall(page.Build, page, self, content)
    page.built = ok and built and true or false
    if not ok then self.errors = self.errors + 1 end
  end
  local inspect = CH.inspect
  if inspect then
    local ok, built = pcall(inspect.Build, inspect, self, content)
    inspect.built = ok and built and true or false
    if not ok then self.errors = self.errors + 1 end
  end
  -- Gear Sets (characterequipsets.lua); off when it cannot build.
  local sets = CH.gearSets
  if sets then
    local ok, built = pcall(sets.Build, sets, self, content)
    sets.built = ok and built and true or false
    if not ok then self.errors = self.errors + 1 end
  end
  return true
end

-- Column panels in the Stats page's frame; their rows are made as needed.
function CH:BuildColumns(parent, prefix)
  local columns = {}
  local n
  for n = 1, CH.SPEC.STATS_COLUMNS do
    local column = self.Client.CreateMobileJournalPanel(CH.NAME .. prefix .. n, parent, 1)
    if column then
      column.frame = self.Client.BuildMobileJournalFrame(column, "BORDER", "Content_Tile")
      column.titles, column.rules, column.rows, column.icons = {}, {}, {}, {}
    end
    columns[n] = column
  end
  return columns
end

-- A Stats column's finger scrolling (mobile/scroll.lua), and one button over
-- the whole column: row buttons scrolled out of the clip would still take taps
-- meant for the header. The tapped row is found from the cursor.
function CH:BuildStatScroll(column, index)
  column.index = index
  column.list = M.scroll.NewList({
    owner = column,
    scale = function() return CH.S(1) end,
    moved = function()
      CH:HideTooltip()
      CH:DrawStatBar(column)
    end,
  })
  column.body = column.list.body
  column.tap = CH.Button("StatsTap" .. index, column)
  if column.tap then
    column.tap.uuiAction = "stat"
    column.tap.uuiSubject = column
    self.Client.RaiseMobileJournalObject(column.tap, column, 5)
  end
  self:BuildStatBar(column)
end

-- The Reputation page's scrollbar (mobile/characterpages.lua, which loads
-- after this file but before the first Build).
function CH:BuildStatBar(column)
  local pages = CH.characterPages
  if not pages then return end
  local holder = { name = "StatsColumn" .. column.index, panel = column }
  holder.bar = pages.List.BuildScrollbar(holder, column)
  local steps = { up = -1, down = 1 }
  local key, step
  for key, step in pairs(steps) do
    local button = holder.bar[key]
    if button then
      button.uuiAction = "statScroll"
      button.uuiSubject = { column = column, step = step }
      self.Client.RaiseMobileJournalObject(button, column, 6)
    end
  end
  column.scrollBar = holder
end

-- Shown only on a column with more rows than it can show.
function CH:DrawStatBar(column)
  local holder, list = column.scrollBar, column.list
  if not holder or not column.height then return end
  local spec = CH.SPEC
  local overflow = list.max > 0
  local key, part
  for key, part in pairs(holder.bar) do CH.Show(part, overflow) end
  if not overflow then return end
  local x = (column.width or self.statColumnWidth) - spec.STAT_BAR_RIGHT - self.Client.MOBILE_JOURNAL.SCROLL_WIDTH
  CH.characterPages.List.DrawScrollbar(holder, self, x, spec.STAT_BAR_PAD, column.height - spec.STAT_BAR_PAD,
    list.offset + 1, list.max + 1, list.view, list.content)
end

function CH:FacedButton(name, parent, family, action)
  local button = CH.Button(name, parent)
  if button then
    button.uuiAction = action
    button.slices = self.Client.BuildMobileJournalSlices(button, "BORDER", family)
    button.label = CH.Label(button, "GameFontNormal")
  end
  return button
end

-- Layout -----------------------------------------------------------------------------

function CH:LayoutHeader(spec, journal)
  local W = self.W
  local root = self.root
  CH.At(self.header, 0, 0, W, journal.HEADER_HEIGHT)
  local e = CH.EMBLEM
  CH.At(self.emblem, journal.EMBLEM_X, journal.EMBLEM_Y, e.box[1], e.box[2])
  CH.At(self.portrait, journal.EMBLEM_X + e.centre[1] - e.portrait / 2,
    journal.EMBLEM_Y + e.centre[2] - e.portrait / 2, e.portrait, e.portrait)
  CH.Pin(self.name, "LEFT", root, "TOPLEFT", spec.NAME_X, -spec.NAME_Y)
  CH.At(self.diamond, spec.NAME_X, spec.SUB_Y - spec.DIAMOND / 2, spec.DIAMOND, spec.DIAMOND)
  CH.Pin(self.subtitle, "LEFT", root, "TOPLEFT", spec.NAME_X + spec.DIAMOND + spec.DIAMOND_GAP, -spec.SUB_Y)
  CH.At(self.close, W - journal.CLOSE_RIGHT - journal.CLOSE_WIDTH, journal.CLOSE_TOP,
    journal.CLOSE_WIDTH, journal.CLOSE_HEIGHT)
  -- Controller shortcuts (windowpad.lua): B closes, X opens Transmogrify.
  if self.close then
    self.close.uuiPadShortcut = { id = "B", point = "BOTTOMLEFT",
      x = CH.S(8), y = CH.S(10), size = CH.S(spec.PAD_GLYPH) }
  end
  local t = self.transmog
  if t then
    t.uuiPadShortcut = { id = "X", point = "LEFT", x = CH.S(-8), y = 0, size = CH.S(spec.PAD_GLYPH) }
    CH.At(t, W - journal.CLOSE_RIGHT - journal.CLOSE_WIDTH - spec.TRANSMOG_GAP - spec.TRANSMOG_WIDTH,
      journal.CLOSE_TOP + (journal.CLOSE_HEIGHT - spec.TRANSMOG_HEIGHT) / 2,
      spec.TRANSMOG_WIDTH, spec.TRANSMOG_HEIGHT)
    self.Client.PlaceMobileJournalSlices(t.slices, t, CH.S(spec.TRANSMOG_HEIGHT))
    CH.Pin(t.label, "CENTER", t, "CENTER", 0, 2)
  end
end

function CH:LayoutTabs(spec)
  local n
  for n = 1, table.getn(self.tabs) do
    local tab = self.tabs[n]
    if tab then
      CH.At(tab, spec.TAB_X, spec.TAB_TOP + (n - 1) * (spec.TAB_HEIGHT + spec.TAB_GAP),
        spec.TAB_WIDTH, spec.TAB_HEIGHT)
      self.Client.PlaceMobileJournalSlices(tab.slices, tab, CH.S(spec.TAB_HEIGHT))
      CH.Pin(tab.icon, "LEFT", tab, "LEFT", spec.TAB_ICON_X, 0)
      self.Client.SetObjectSize(tab.icon, CH.S(spec.TAB_ICON), CH.S(spec.TAB_ICON))
      CH.Pin(tab.label, "LEFT", tab, "LEFT", spec.TAB_TEXT_X, 2)
    end
  end
end

-- A slot at design (x, y) from the doll panel's top-left.
function CH:PlaceSlot(slot, x, y, size)
  if not slot then return end
  CH.At(slot, x, y, size, size, self.doll)
  local inset = CH.SPEC.SLOT_INSET * size / CH.SPEC.SLOT
  CH.Cover(slot.icon, slot, inset)
  CH.Pin(slot.count, "BOTTOMRIGHT", slot, "BOTTOMRIGHT", -6, 5)
  CH.Pin(slot.level, "BOTTOMLEFT", slot, "BOTTOMLEFT", 6, 5)
end

-- The paper doll was laid out for a fixed height and left the content's
-- lower part empty (user screenshot, 2026-12-03). It now fills the content's
-- height, which follows the phone's (a narrow screen is taller in design
-- units, Client.GetMobileJournalScale): every height is stretched by `v`,
-- the content's height over the layout's own; slots, gaps and the weapon row
-- grow by `g`, as far as the width leaves the alcove its own width, and the
-- character by `v`, so it stays as tall as its alcove. 1 and 1 at the
-- layout's own height, where nothing moves.
function CH:DollScale(spec, width, height)
  local natural = spec.WEAPON_TOP + spec.SLOT + spec.SLOT_TOP
  local v = math.min(math.max(height / natural, 1), spec.DOLL_MAX_STRETCH)
  -- The alcove is the width less four slots, five gaps and RESIST; the
  -- slots may grow until it is DOLL_MIN_ALCOVE of its width at scale 1.
  local slotRun = 4 * spec.SLOT + 5 * spec.SLOT_GAP
  local alcove = width - slotRun - spec.RESIST
  local room = (width - spec.RESIST - alcove * spec.DOLL_MIN_ALCOVE) / slotRun
  local g = math.max(1, math.min(v, room, spec.DOLL_MAX_GROW))
  return v, g, alcove
end

function CH:LayoutDoll(spec, x0, width, height)
  local doll = self.doll
  CH.At(doll, x0, 0, width, height, self.content)
  local v, g, naturalAlcove = self:DollScale(spec, width, height)
  self.dollStretch, self.dollGrow = v, g
  local S, G, WG = spec.SLOT * g, spec.SLOT_GAP * g, spec.WEAPON_GAP * g
  local left1, left2 = 0, S + G
  local right2 = width - S
  local right1 = right2 - G - S
  -- Centred between the slot columns now the resistance column is gone
  -- (user, 2026-12-03). The alcove keeps the width it had beside that
  -- column (RESIST + G narrower), so the model's size and per-race nudges,
  -- measured then, still hold.
  local spaceLeft, spaceRight = left2 + S + G, right1 - G
  self.modelCentre = (spaceLeft + spaceRight) / 2
  local alcoveWidth = spaceRight - spaceLeft - spec.RESIST - G
  local modelLeft, modelRight = self.modelCentre - alcoveWidth / 2, self.modelCentre + alcoveWidth / 2
  local xs = { left1 = left1, left2 = left2, right1 = right1, right2 = right2 }
  local slotTop, slotStep, weaponTop = spec.SLOT_TOP * v, spec.SLOT_STEP * v, spec.WEAPON_TOP * v
  local n
  for n = 1, table.getn(self.slots) do
    local slot = self.slots[n]
    if slot and xs[slot.uuiColumn] then
      self:PlaceSlot(slot, xs[slot.uuiColumn], slotTop + (slot.uuiRow - 1) * slotStep, S)
    elseif slot then
      -- Weapon row, centred under the model.
      -- An inspected player shows no ammo slot, the row's last.
      local count = table.getn(CH.SLOTS.weapons) - (CH.Mine() and 0 or 1)
      local rowWidth = count * S + (count - 1) * WG
      local x = self.modelCentre - rowWidth / 2 + (slot.uuiRow - 1) * (S + WG)
      self:PlaceSlot(slot, x, weaponTop, S)
      if slot.uuiRow == table.getn(CH.SLOTS.weapons) then self.ammoX = x - WG / 2 end
    end
  end
  local ammo = spec.AMMO_SIZE * g
  CH.At(self.ammoArrow, (self.ammoX or 0) - ammo / 2, weaponTop + (S - ammo) / 2, ammo, ammo, doll)

  -- Keep the square scene behind the slots, with its pedestal at model feet.
  local modelTop, modelBottom = spec.MODEL_TOP * v, spec.MODEL_BOTTOM * v
  local alcove = { modelLeft, modelTop, modelRight - modelLeft, modelBottom - modelTop }
  local sceneSize = math.min(alcove[4] / 0.87, self.modelCentre * 2, (width - self.modelCentre) * 2)
  CH.At(self.alcove, self.modelCentre - sceneSize / 2,
    modelBottom - sceneSize * 0.87, sceneSize, sceneSize, doll)
  -- The holder keeps the alcove's aspect, grown MODEL_SIZE times around the
  -- model's centre line, and is centred where the render's feet reach
  -- MODEL_FEET. A Model draws past its frame and has no mouse input, so the
  -- holder may overlap the slots (drawn above it) and the content's top.
  -- Sized from the alcove's width at scale 1, times `v`: the render follows
  -- the holder's width, so this keeps the character as tall as its alcove
  -- whatever the larger slots took from the alcove's width.
  local holderHeight = alcove[4] * (1 + spec.MODEL_FOOT_PADDING) * spec.MODEL_SIZE
  -- A wide, short screen (about 2.2:1) widens the alcove but not its height,
  -- so the width-fitted render grew past the panel (player report,
  -- 2026-12-06). The width is capped to the 16:9 proportion it was tuned on.
  local holderWidth = math.min(naturalAlcove * spec.MODEL_SIZE * v, holderHeight * spec.MODEL_MAX_ASPECT)
  local centreY = spec.MODEL_FEET * v - holderWidth * spec.MODEL_RENDER / 2
  local raceToken = CH.Identity().raceToken
  local nudge = (CH.MODEL_X[raceToken or ""] or 0) * v
  CH.At(self.modelHolder, self.modelCentre + nudge - holderWidth / 2, centreY - holderHeight / 2,
    holderWidth, holderHeight, doll)
  if self.model then CH.Cover(self.model, self.modelHolder) end

  -- Drag area: the alcove between the slot columns, down to the weapon row.
  CH.At(self.dragArea, spaceLeft, modelTop, spaceRight - spaceLeft, weaponTop - modelTop, doll)
end

-- Full height beside the doll; its seven rows share the height under the rule
-- (never shorter than QUICK_ROW), so they reach the panel's foot.
function CH:LayoutQuick(spec, x0, width, height)
  local quick = self.quick
  local unit = CH.S(self.Client.MOBILE_JOURNAL.FRAME_UNIT)
  local quickHeight = math.max(spec.QUICK_HEIGHT, height - spec.QUICK_TOP * 2)
  CH.At(quick, x0, spec.QUICK_TOP, width, quickHeight, self.content)
  local rowHeight = math.max(spec.QUICK_ROW, (quickHeight - spec.QUICK_ROWS_Y - spec.QUICK_BOTTOM) / 7)
  self.Client.LayMobileJournalFrame(self.quickFrame, quick, unit)
  CH.Pin(self.quickTitle, "CENTER", quick, "TOPLEFT", width / 2, -spec.QUICK_TITLE_Y)
  CH.At(self.quickRule, spec.QUICK_ROW_X, spec.QUICK_RULE_Y, width - spec.QUICK_ROW_X * 2, spec.QUICK_RULE, quick)
  self.quickWidth = width
  local columnWidth = (width - spec.QUICK_ROW_X * 2) / 2
  self.quickColumn = columnWidth
  self.quickLevelY = spec.QUICK_ROWS_Y + rowHeight / 2
  local n
  for n = 1, 13 do
    local row = self.quickRows[n]
    local column = n > 6 and n < 13 and 1 or 0
    local r = n == 13 and 0 or (column == 1 and n - 6 or n)
    local rowWidth = n == 13 and columnWidth * 2 or columnWidth
    local x = spec.QUICK_ROW_X + column * columnWidth
    local y = spec.QUICK_ROWS_Y + r * rowHeight
    CH.At(row.stripe, x, y, rowWidth, rowHeight, quick)
    CH.Show(row.stripe, math.mod(r, 2) == 0)
    CH.Pin(row.label, "LEFT", quick, "TOPLEFT", x + spec.QUICK_TEXT_X, -(y + rowHeight / 2))
    CH.Pin(row.value, "RIGHT", quick, "TOPLEFT", x + rowWidth - spec.QUICK_TEXT_X, -(y + rowHeight / 2))
  end
end

function CH:Layout()
  local spec, journal = CH.SPEC, self.Client.MOBILE_JOURNAL
  local W, H = self.W, self.H
  local unit = CH.S(journal.FRAME_UNIT)
  self.Client.LayMobileJournalFrame(self.outer, self.root, unit)
  self:LayoutHeader(spec, journal)
  self:LayoutTabs(spec)

  local contentX = spec.TAB_X + spec.TAB_WIDTH + spec.CONTENT_GAP
  local contentWidth = W - journal.MARGIN - contentX
  local contentHeight = H - journal.PANEL_TOP - journal.PANEL_BOTTOM
  self.contentWidth, self.contentHeight = contentWidth, contentHeight
  CH.At(self.content, contentX, journal.PANEL_TOP, contentWidth, contentHeight)
  self.Client.LayMobileJournalFrame(self.contentFrame, self.content, unit)

  local quickWidth = math.floor(contentWidth * spec.QUICK_SHARE)
  local quickX = contentWidth - spec.QUICK_RIGHT - quickWidth
  self:LayoutDoll(spec, spec.DOLL_X, quickX - spec.DOLL_GAP - spec.DOLL_X, contentHeight)
  self:LayoutQuick(spec, quickX, quickWidth, contentHeight)
  local sets = CH.gearSets
  if sets and sets.built and not pcall(sets.Layout, sets, self, quickX, quickWidth, contentHeight) then
    self.errors = self.errors + 1
  end
  local inspect = CH.inspect
  if inspect and inspect.built and not pcall(inspect.Layout, inspect, self, quickX, quickWidth, contentHeight) then
    self.errors = self.errors + 1
  end

  CH.At(self.stats, 0, 0, contentWidth, contentHeight, self.content)
  self.statColumnWidth = self:LayoutColumns(self.statColumns, self.stats, contentWidth, contentHeight)
  local columnHeight = contentHeight - spec.STATS_TOP * 2
  local clipHeight = columnHeight - spec.CLIP_INSET * 2
  local c
  for c = 1, spec.STATS_COLUMNS do
    local column = self.statColumns[c]
    if column and column.list then
      column.list:Lay(0, spec.CLIP_INSET, self.statColumnWidth, clipHeight, column)
      column.height = columnHeight
      if column.tap then
        CH.At(column.tap, 0, 0, self.statColumnWidth - spec.STAT_BAR_TAP, columnHeight, column)
      end
    end
  end

  local key, page
  for key, page in pairs(CH.PAGES) do
    if page.built and not pcall(page.Layout, page, self, contentWidth, contentHeight) then
      self.errors = self.errors + 1
    end
  end
end

-- Lays CH:BuildColumns' panels across `parent`; returns a column's width.
function CH:LayoutColumns(columns, parent, width, height)
  local spec = CH.SPEC
  local unit = CH.S(self.Client.MOBILE_JOURNAL.FRAME_UNIT)
  local count = spec.STATS_COLUMNS
  local columnWidth = (width - spec.STATS_X * 2 - spec.STATS_GAP * (count - 1)) / count
  local n
  for n = 1, count do
    local column = columns[n]
    if column then
      CH.At(column, spec.STATS_X + (n - 1) * (columnWidth + spec.STATS_GAP), spec.STATS_TOP,
        columnWidth, height - spec.STATS_TOP * 2, parent)
      self.Client.LayMobileJournalFrame(column.frame, column, unit)
    end
  end
  return columnWidth
end

function CH:UpdateScale()
  local Client = self.Client
  local s, W, H = Client.GetMobileJournalScale()
  if not s then
    s, W, H = self.s or 1, self.W or 1672, self.H or Client.MOBILE_JOURNAL.DESIGN_HEIGHT
  end
  if self.s and math.abs(s - self.s) < 0.0001 and math.abs(W - self.W) < 0.5
      and math.abs(H - (self.H or 0)) < 0.5 then
    return false
  end
  self.s, self.W, self.H = s, W, H
  self:Layout()
  return true
end

-- Drawing ----------------------------------------------------------------------------

function CH:DrawHeader(who)
  local spec, journal = CH.SPEC, self.Client.MOBILE_JOURNAL
  local color = journal.COLOR
  local t = self.transmog
  if t then
    local available = CH.Mine() and CH.TransmogAvailable()
    CH.Show(t, available)
    if available then
      CH.Fit(t.label, CH.L("TRANSMOG"), spec.TRANSMOG_SIZE, spec.TRANSMOG_WIDTH - 40, color.tabSelected)
    end
  end
  -- Out of range, the inspected player's portrait is left as drawn.
  if self.portrait and (CH.Mine() or not CH.inspect or CH.inspect.Live()) then
    CH.Call("SetPortraitTexture", self.portrait, CH.unit)
  end
  CH.Fit(self.name, who.name, spec.NAME_SIZE, 620, CH.COLOR.gold)
  local subtitle = CH.L("LEVEL", who.level)
  if who.race ~= "" then subtitle = subtitle .. " " .. who.race end
  if who.class ~= "" then subtitle = subtitle .. " " .. who.class end
  CH.Fit(self.subtitle, subtitle, spec.SUB_SIZE, 620, color.cream)

  -- Faction crest: the medallion once delivered; the Quick Menu's flat
  -- faction mark tinted gold until then.
  local horde = who.faction == "Horde"
  local crest = CH.NewArt(horde and "crestHorde" or "crestAlliance")
  local size = crest and spec.CREST or spec.CREST_STANDIN
  if crest then
    CH.SetTexture(self.crest, crest)
    self.Client.SetMapDrawerColor(self.crest, { 1, 1, 1 })
  else
    CH.SetTexture(self.crest, horde and CH.ART.horde or CH.ART.alliance)
    self.Client.SetMapDrawerColor(self.crest, CH.COLOR.crest)
  end
  CH.Show(self.crest, who.faction == "Horde" or who.faction == "Alliance")
  CH.At(self.crest, (self.W - size) / 2, crest and spec.CREST_Y or (journal.HEADER_HEIGHT - size) / 2, size, size)
end

function CH.HasPet()
  local ok, has = CH.Call("HasPetUI")
  return ok and has and true or false
end

function CH.TabAvailable(info)
  if info.needsPet and not (CH.Mine() and CH.HasPet()) then return false end
  if not CH.Mine() then
    return info.key == "character" or (info.key == "honor" and CH.PageFor(info.key) ~= nil)
  end
  if not info.native or CH.PageFor(info.key) then return true end
  return getglobal(info.native) ~= nil and type(getglobal("ToggleCharacter")) == "function"
end

function CH:DrawTabs()
  local spec, color = CH.SPEC, self.Client.MOBILE_JOURNAL.COLOR
  local shownIndex = 0
  local n
  for n = 1, table.getn(self.tabs) do
    local tab = self.tabs[n]
    local info = CH.TABS[n]
    if tab then
      local available = CH.TabAvailable(info)
      if available then
        shownIndex = shownIndex + 1
        CH.At(tab, spec.TAB_X, spec.TAB_TOP + (shownIndex - 1) * (spec.TAB_HEIGHT + spec.TAB_GAP),
          spec.TAB_WIDTH, spec.TAB_HEIGHT)
        local selected = self.page == info.key
        self.Client.SetMobileJournalSlicesFamily(tab.slices, selected and "Tab_Selected" or "Tab_Normal")
        self.Client.PlaceMobileJournalSlices(tab.slices, tab, CH.S(spec.TAB_HEIGHT))
        local icon = CH.NewArt(info.art)
        local coords = not icon and info.micro and CH.MicroCoords(info.micro)
        if icon then
          CH.SetTexture(tab.icon, icon)
          self.Client.ShowObject(tab.icon)
        elseif info.portrait then
          CH.Call("SetPortraitTexture", tab.icon, info.portrait)
          self.Client.SetMapDrawerColor(tab.icon, { 1, 1, 1 })
          self.Client.ShowObject(tab.icon)
        elseif coords then
          CH.SetTexture(tab.icon, CH.ART.microIcons, coords)
          self.Client.ShowObject(tab.icon)
        else
          self.Client.HideObject(tab.icon)
        end
        CH.Fit(tab.label, CH.L("TAB_" .. string.upper(info.key)), spec.TAB_SIZE,
          spec.TAB_WIDTH - spec.TAB_TEXT_X - 14, selected and color.tabSelected or color.tab)
      end
      CH.Show(tab, available)
    end
  end
end

-- Gold rim untinted; uncommon and better swap to the neutral rim tinted by
-- quality (vertex colour on the gold art would turn blue/purple muddy).
function CH:SetRim(slot, quality)
  local tint = CH.QualityColor(quality)
  CH.SetTexture(slot.rim, tint and CH.ART.rimQuality or CH.ART.rim)
  self.Client.SetMapDrawerColor(slot.rim, tint or { 1, 1, 1 })
end

function CH:DrawSlot(slot)
  local data = CH.ReadSlot(slot.uuiSubject)
  slot.uuiData = data
  if data and data.texture then
    CH.SetTexture(slot.icon, data.texture, { 0.07, 0.93, 0.07, 0.93 })
    self.Client.SetMapDrawerColor(slot.icon, { 1, 1, 1 })
    self:SetRim(slot, data.quality)
  elseif data and data.empty then
    CH.SetTexture(slot.icon, data.empty, { 0.07, 0.93, 0.07, 0.93 })
    self.Client.SetMapDrawerColor(slot.icon, CH.COLOR.emptySlot)
    self:SetRim(slot, nil)
  else
    self.Client.HideObject(slot.icon)
    self:SetRim(slot, nil)
  end
  if data and (data.texture or data.empty) then self.Client.ShowObject(slot.icon) end
  if slot.count then
    if data and data.count and data.count > 1 then
      pcall(slot.count.SetText, slot.count, tostring(data.count))
      self.Client.ShowObject(slot.count)
    else
      self.Client.HideObject(slot.count)
    end
  end
  -- The item's level (core/itemlevel.lua), on the player's own gear.
  if slot.level then
    local levels = UnrealUI and UnrealUI.itemLevel
    local level = levels and CH.Mine() and data and data.texture and
                  levels.Get(levels.ReadLink("player", data.id))
    if level then pcall(slot.level.SetText, slot.level, tostring(level)) end
    CH.Show(slot.level, level and true or false)
  end
end

-- The client's own rule for its Character window button: transmog on, and
-- no NPC needed. Its CharacterFrameTransmogButton is only made when that
-- window is laid out, so the button is never looked up (traced on the
-- emulator, 2026-12-10: TransmogFrame_LayoutCharacterButton).
function CH.TransmogAvailable()
  local rule = getglobal("TransmogFrame_ButtonModeAvailable")
  if type(rule) ~= "function" then return false end
  local ok, available = pcall(rule)
  return ok and available and true or false
end

function CH:DrawDoll(who)
  local spec, color = CH.SPEC, self.Client.MOBILE_JOURNAL.COLOR
  local n
  for n = 1, table.getn(self.slots) do
    local slot = self.slots[n]
    if slot then
      self:DrawSlot(slot)
      CH.Show(slot, CH.Mine() or slot.uuiSubject ~= "AmmoSlot")
    end
  end

  local raceArt = CH.RACE_ART[who.raceToken or who.race]
  if raceArt then
    CH.SetTexture(self.alcove, CH.ART.raceBackground .. raceArt)
    local alpha = CH.SCENE_ALPHA[who.raceToken or who.race or ""] or 1
    self.Client.SetMapDrawerColor(self.alcove, { 1, 1, 1, alpha })
  end
  CH.Show(self.alcove, raceArt ~= nil)

  CH.Show(self.ammoArrow, CH.Mine() and CH.NewArt("ammoArrow") ~= nil)
  if CH.NewArt("ammoArrow") then CH.SetTexture(self.ammoArrow, CH.NewArt("ammoArrow")) end
end

function CH:DrawQuick()
  local spec, color = CH.SPEC, self.Client.MOBILE_JOURNAL.COLOR
  CH.Fit(self.quickTitle, CH.L("QUICK_VIEW"), spec.QUICK_TITLE_SIZE, self.quickWidth - spec.QUICK_TITLE_X * 2, CH.COLOR.gold)
  local rows = CH.QuickRows()
  local limit = self.quickColumn - spec.QUICK_TEXT_X * 2
  local n
  for n = 1, 13 do
    local row, data = self.quickRows[n], rows[n]
    if n == 13 then limit = limit + self.quickColumn end
    local valueWidth = CH.Fit(row.value, data.value, spec.QUICK_ROW_SIZE, limit / 2, data.color or CH.COLOR.value)
    local labelWidth = CH.Fit(row.label, data.label, spec.QUICK_ROW_SIZE, limit - valueWidth - 10, CH.COLOR.label)
    if n == 13 then
      -- The item level: label and value side by side, centred as one.
      local left = (self.quickWidth - labelWidth - spec.QUICK_LEVEL_GAP - valueWidth) / 2
      CH.Pin(row.label, "LEFT", self.quick, "TOPLEFT", left, -self.quickLevelY)
      CH.Pin(row.value, "LEFT", self.quick, "TOPLEFT", left + labelWidth + spec.QUICK_LEVEL_GAP, -self.quickLevelY)
    end
  end
end

function CH:StatLine(column, n)
  local host = column.body or column
  local row = column.rows[n]
  if row then return row end
  row = {
    stripe = CH.Texture(host, "ARTWORK", CH.WHITE),
    label = CH.Label(host),
    value = CH.Label(host),
  }
  if row.value then pcall(row.value.SetJustifyH, row.value, "RIGHT") end
  self.Client.SetMapDrawerColor(row.stripe, CH.COLOR.stripe)
  column.rows[n] = row
  return row
end

function CH:DrawStats()
  self:DrawColumns(self.statColumns, CH.StatSections(), self.statColumnWidth)
end

-- `sections` column by column: { title, rows = { label, value, color },
-- icon = optional texture path drawn at the title's right }. A row may carry
-- the readout's `tip` and `estimate` (modules/characterstats.lua), shown on tap.
function CH:DrawColumns(columns, sections, width)
  local spec = CH.SPEC
  local c
  for c = 1, spec.STATS_COLUMNS do
    local column = columns[c]
    local list = sections[c] or {}
    if column then
      local inner = width - spec.STAT_X * 2 - (column.list and spec.STAT_BAR_GUTTER or 0)
      local host = column.body or column
      local y = spec.SECTION_TOP - (column.body and spec.CLIP_INSET or 0)
      column.hits = {}
      local rowIndex = 0
      local s
      for s = 1, table.getn(list) do
        local section = list[s]
        local title = column.titles[s]
        if not title then
          title = CH.Label(host, "GameFontNormalLarge")
          column.titles[s] = title
          column.rules[s] = CH.Texture(host, "ARTWORK", CH.ART.divider)
        end
        local icon = column.icons[s]
        if section.icon and not icon then
          icon = CH.Texture(host, "ARTWORK")
          column.icons[s] = icon
        end
        local iconRoom = section.icon and spec.SECTION_ICON + 12 or 0
        CH.Fit(title, section.title, spec.SECTION_SIZE, inner - iconRoom, CH.COLOR.gold)
        CH.Pin(title, "LEFT", host, "TOPLEFT", spec.STAT_X, -(y + spec.SECTION_SIZE / 2 + 6))
        self.Client.ShowObject(title)
        if section.icon then
          CH.SetTexture(icon, section.icon)
          CH.At(icon, spec.STAT_X + inner - spec.SECTION_ICON,
            y + spec.SECTION_SIZE / 2 + 6 - spec.SECTION_ICON / 2, spec.SECTION_ICON, spec.SECTION_ICON, host)
        end
        if icon then CH.Show(icon, section.icon ~= nil) end
        CH.At(column.rules[s], spec.STAT_X - 10, y + spec.SECTION_SIZE + 18, inner + 20, spec.SECTION_RULE, host)
        self.Client.ShowObject(column.rules[s])
        y = y + spec.SECTION_ROWS - spec.SECTION_TOP + 16
        local r
        for r = 1, table.getn(section.rows) do
          rowIndex = rowIndex + 1
          local row, data = self:StatLine(column, rowIndex), section.rows[r]
          CH.At(row.stripe, spec.STAT_X - 10, y, inner + 20, spec.STAT_ROW, host)
          CH.Show(row.stripe, math.mod(r, 2) == 1)
          CH.Pin(row.label, "LEFT", host, "TOPLEFT", spec.STAT_X, -(y + spec.STAT_ROW / 2))
          CH.Pin(row.value, "RIGHT", host, "TOPLEFT", spec.STAT_X + inner, -(y + spec.STAT_ROW / 2))
          local value = data.estimate and data.value .. " ?" or data.value
          local valueWidth = CH.Fit(row.value, value, spec.STAT_SIZE, inner / 2, data.color or CH.COLOR.value)
          CH.Fit(row.label, data.label, spec.STAT_SIZE, inner - valueWidth - 10, data.labelColor or CH.COLOR.label)
          self.Client.ShowObject(row.label)
          self.Client.ShowObject(row.value)
          if data.tip or data.estimate then
            table.insert(column.hits, { top = y, bottom = y + spec.STAT_ROW, row = rowIndex, data = data })
          end
          y = y + spec.STAT_ROW
        end
        y = y + spec.SECTION_GAP
      end
      for s = table.getn(list) + 1, table.getn(column.titles) do
        self.Client.HideObject(column.titles[s])
        self.Client.HideObject(column.rules[s])
        if column.icons[s] then self.Client.HideObject(column.icons[s]) end
      end
      local r = rowIndex + 1
      while column.rows[r] do
        self.Client.HideObject(column.rows[r].stripe)
        self.Client.HideObject(column.rows[r].label)
        self.Client.HideObject(column.rows[r].value)
        r = r + 1
      end
      if column.list then
        column.list:Set({}, 1, y)
        self:DrawStatBar(column)
      end
    end
  end
end

function CH:Refresh()
  if not self.shown or not self.root then return end
  self.refreshedAt = self.Client.Now() or 0
  self.dirty = false
  self:UpdateScale()
  -- The pet was dismissed or died while its page was up.
  if self.page == "pet" and not (CH.Mine() and CH.HasPet()) then self.page = "character" end
  local who = CH.Identity()
  self:DrawHeader(who)
  self:DrawTabs()
  local character = self.page == "character"
  local custom = CH.PageFor(self.page)
  CH.Show(self.doll, character)
  -- Gear Sets takes Quick View's place while it is open.
  local gearSets = false
  local sets = CH.gearSets
  if sets and sets.built then
    local ok, shown = pcall(sets.Refresh, sets, self)
    if ok then gearSets = shown else self.errors = self.errors + 1 end
  end
  CH.Show(self.quick, character and CH.Mine() and not gearSets)
  local inspect = CH.inspect and CH.inspect.built and CH.inspect
  if inspect then inspect:Show(self, character and not CH.Mine()) end
  CH.Show(self.stats, not character and not custom)
  local key, page
  for key, page in pairs(CH.PAGES) do
    if page.built then page:Show(self, page == custom) end
  end
  if character then
    self:DrawDoll(who)
    if CH.Mine() then
      if not gearSets then self:DrawQuick() end
    elseif inspect then
      inspect:Draw(self)
    end
  elseif custom then
    custom:Draw(self)
  else
    self:DrawStats()
  end
end

-- Model ------------------------------------------------------------------------------

function CH:LoadModel()
  local model = self.model
  if not model then return end
  if not CH.Mine() and CH.inspect and not CH.inspect.Live() then return end
  if type(model.SetUnit) == "function" then
    local loaded = pcall(model.SetUnit, model, CH.unit)
    if loaded and type(model.SetModelScale) == "function" then
      pcall(model.SetModelScale, model, CH.SPEC.MODEL_SCALE)
    end
  end
  self:ApplyRotation()
end

function CH:ApplyRotation()
  local model = self.model
  if not model then return end
  if type(model.SetRotation) == "function" then
    pcall(model.SetRotation, model, self.rotation)
  elseif type(model.SetFacing) == "function" then
    pcall(model.SetFacing, model, self.rotation)
  end
end

-- Touch: a finger dragged across the alcove turns the character, as the
-- desktop drag does. Mobile sends no drag events, only GetCursorPosition
-- follows a resting finger (mobile.touch_drag_no_mouse_events), so the
-- cursor is polled; a touch that lands outside the alcove never rotates.
function CH:StepTouch(now)
  local x, y = self.Client.GetCursorPixels()
  if not x or (x == self.cursorX and y == self.cursorY) then return end
  local first = self.cursorX == nil
  local idle = now - (self.movedAt or 0) > CH.TOUCH_GAP
  self.cursorX, self.cursorY, self.movedAt = x, y, now
  if first then return end
  if idle then
    local page = CH.PageFor(self.page)
    local area
    if self.page == "character" then
      area = self.dragArea
    elseif page then
      area = page.dragArea
    end
    self.touch = { lastX = x, page = page,
      model = area and self.Client.IsCursorOnObject(area, x, y) }
    return
  end
  local touch = self.touch
  if not touch or not touch.model then return end
  local scale = self.Client.GetObjectEffectiveScale(self.root) or 1
  local delta = (x - touch.lastX) / scale * CH.ROTATE_SPEED
  touch.lastX = x
  if touch.page then
    touch.page:Rotate(delta)
  else
    self.rotation = self.rotation + delta
    self:ApplyRotation()
  end
end

-- Actions ----------------------------------------------------------------------------

-- The tapped equipment slot keeps the pad focus glow (padglow.lua) while its
-- tooltip and action panel are open (user request 2026-12-09).
function CH:SelectSlot(slot)
  local PG = UnrealUIMobile and UnrealUIMobile.padGlow
  if not PG then return end
  local glows, n = self.selectGlows, nil
  if not slot then
    if glows then
      for n = 1, table.getn(glows) do glows[n]:Hide() end
    end
    return
  end
  -- Two glows, the second a little further out: a thicker ring.
  if not glows then
    glows = { PG.New(self.root), PG.New(self.root) }
    self.selectGlows = glows
  end
  glows[1]:Attach(slot, 0)
  glows[2]:Attach(slot, 6)
end

function CH:HideTooltip()
  self:SelectSlot(nil)
  -- The worn item's action panel (characteritem.lua) goes with its tooltip.
  if CH.items then CH.items.Close() end
  if self.statTip then
    self.statTip = nil
    if UnrealUI and UnrealUI.HideInfoTooltip then UnrealUI.HideInfoTooltip() end
  end
  if self.tooltipSlot then
    self.tooltipSlot = nil
    self.Client.HideQuestLogItemTooltip()
  end
end

function CH:ShowSlotTooltip(slot)
  local tooltip = getglobal("GameTooltip")
  local data = slot.uuiData
  if self.tooltipSlot == slot then
    self:HideTooltip()
    return
  end
  self:HideTooltip()
  if not tooltip or not data or not data.texture or type(tooltip.SetInventoryItem) ~= "function" then return end
  -- Own gear: Unequip and Link beside the stats; the tooltip opens left of them.
  local owner, anchor = slot, "ANCHOR_RIGHT"
  if CH.Mine() and CH.items then
    local ok, panel = pcall(CH.items.Open, slot)
    if ok and panel then owner, anchor = panel, "ANCHOR_NONE" end
  end
  pcall(tooltip.SetOwner, tooltip, owner, anchor)
  if anchor == "ANCHOR_NONE" then pcall(CH.items.PlaceTooltip, tooltip) end
  if not CH.Mine() and CH.inspect then
    CH.inspect.SetTooltip(tooltip, data.id)
  else
    pcall(tooltip.SetInventoryItem, tooltip, CH.unit, data.id)
  end
  if type(tooltip.Show) == "function" then pcall(tooltip.Show, tooltip) end
  -- Placed again now its height is known (characteritem.lua).
  if anchor == "ANCHOR_NONE" then pcall(CH.items.PlaceTooltip, tooltip) end
  self.tooltipSlot = slot
  pcall(self.SelectSlot, self, slot)
end

-- The row of a scrolled Stats column under the cursor that has something to
-- explain, or nil.
function CH.StatAt(column)
  local list = column.list
  if not list or list:TapBlocked() then return nil end
  local _, y = M.scroll.Cursor()
  local top, scale = list.frame:GetTop(), list.frame:GetEffectiveScale()
  local unit = CH.S(1) * (column:GetEffectiveScale() or 1)
  if not (y and top and scale) or unit <= 0 then return nil end
  local at = (top * scale - y) / unit + list.offset
  local n
  for n = 1, table.getn(column.hits or {}) do
    local hit = column.hits[n]
    if at >= hit.top and at < hit.bottom then return hit end
  end
  return nil
end

-- The desktop panel's two hovers (modules/characterstatspanel.lua
-- SP.RowTooltip, SP.EstimateTooltip) as one tap tooltip.
function CH.StatTipLines(data)
  local U = UnrealUI
  local tip = data.tip
  local lines = { { tip and tip.title or data.label, CH.COLOR.gold } }
  local i
  for i = 1, table.getn(tip or {}) do
    local line = tip[i]
    if line[2] then
      table.insert(lines, { line[1], CH.COLOR.label, right = line[2], rightColor = CH.COLOR.value })
    else
      table.insert(lines, { line[1], line.note and CH.COLOR.label or CH.COLOR.value })
    end
  end
  if data.estimate then
    table.insert(lines, { U.L("CHARSTATS_EST_TITLE"), CH.COLOR.label })
    table.insert(lines, { U.L("CHARSTATS_EST_BODY"), CH.COLOR.value })
    for i = 1, table.getn(data.estimate) do
      table.insert(lines, { data.estimate[i], CH.COLOR.value })
    end
  end
  return lines
end

-- A second tap on the same row closes it.
function CH:ShowStatTooltip(column)
  local hit = CH.StatAt(column)
  local key = hit and column.index .. ":" .. hit.row
  local same = key and key == self.statTip
  self:HideTooltip()
  local U = UnrealUI
  if not hit or same or not (U and U.ShowInfoTooltip) then return end
  if pcall(U.ShowInfoTooltip, column.tap, CH.StatTipLines(hit.data)) then self.statTip = key end
end

function CH:OpenNative(frameName)
  self:Close()
  self:HookNativeReturn()
  CH.Call("ToggleCharacter", frameName)
end

-- Reputation, Skills and Honor live in the client's own Character window.
-- Its Character tab showed the client's paper doll, and the Character button
-- left that window over this one (user report, 2026-12-03): the paper doll
-- coming up there now hands back to this window. Checked a frame later, as
-- the page shows briefly while that window opens on another page.
CH.NATIVE_PAGES = { "PaperDollFrame", "PetPaperDollFrame", "ReputationFrame", "SkillFrame", "HonorFrame" }

function CH.Visible(name)
  local object = getglobal(name)
  if not object or type(object.IsVisible) ~= "function" then return false end
  local ok, visible = pcall(object.IsVisible, object)
  return ok and visible and true or false
end

function CH:HookNativeReturn()
  if self.returnHooked then return end
  local page = getglobal("PaperDollFrame")
  if not page or type(page.HookScript) ~= "function" then return end
  local okShow = pcall(page.HookScript, page, "OnShow", function() CH.returnPending = true end)
  self.returnHooked = okShow
end

-- The client's toggle hides its window when asked for the page it already
-- shows (character.native_tab_selection_transient_geometry).
function CH:CloseNative()
  if not CH.Visible("CharacterFrame") then return end
  local n
  for n = 1, table.getn(CH.NATIVE_PAGES) do
    local name = CH.NATIVE_PAGES[n]
    if CH.Visible(name) then
      CH.Call("ToggleCharacter", name)
      return
    end
  end
end

function CH:ReturnFromNative()
  CH.returnPending = false
  if self.shown or not CH.Visible("PaperDollFrame") then return end
  if not self:EnsureBuilt() then return end
  self:Open()
end

-- What the client's own button does: OpenTransmog raises TRANSMOG_SHOW
-- and the client shows its TransmogFrame.
function CH:Transmog()
  if not CH.TransmogAvailable() then return end
  self:Close()
  CH.Call("PlaySound", "igMainMenuOptionCheckBoxOn")
  CH.Call("OpenTransmog")
end

function CH:OnTap(button)
  local action = button and button.uuiAction
  if not action or not self.shown then return end
  -- Choosing the worn item a kit or an enchant goes on (characterpick.lua).
  if CH.picker and CH.picker.OnTap(action, button) then return end
  -- Choosing the item an enchant goes on (characteritem.lua).
  if CH.items and CH.items.OnTap(action, button) then return end
  if CH.gearSets and CH.gearSets.OnTap(action, button) then return end
  local subject = button.uuiSubject
  if action ~= "slot" and action ~= "stat" and action ~= "inspectItem" then self:HideTooltip() end
  if action == "close" then
    self:Close()
    return
  elseif action == "transmog" then
    self:Transmog()
    return
  elseif action == "page" then
    -- A page's own button (fold a header, step its scrollbar).
    local page = CH.PageFor(self.page)
    if not page or not page:OnTap(self, subject, button) then return end
  elseif action == "tab" and subject then
    if subject.native and not CH.PageFor(subject.key) then
      self:OpenNative(subject.native)
      return
    end
    self.page = subject.key
  elseif action == "slot" then
    self:ShowSlotTooltip(button)
    return
  elseif action == "stat" then
    self:ShowStatTooltip(subject)
    return
  elseif action == "inspectItem" then
    CH.inspect:ShowItemTooltip(subject)
    return
  elseif action == "statScroll" then
    subject.column.list:Glide(subject.step * CH.SPEC.STAT_ROW * 2)
    return
  end
  self.dirty = true
  self:Refresh()
end

-- Open and close ---------------------------------------------------------------------

function CH:EnsureBuilt()
  if self.built then return true end
  if self.buildFailed then return false end
  local ok, built = pcall(self.Build, self)
  if not ok or not built then
    self.buildFailed = true
    self.buildError = not ok and tostring(built) or nil
    if self.root then self.Client.HideObject(self.root) end
    return false
  end
  self.built = true
  return true
end

function CH:Open()
  if not self:EnsureBuilt() then return false end
  self.opens = self.opens + 1
  self:CloseNative()
  if not self.shown then
    self.shown = true
    self.page = "character"
    local stats = UnrealUI and UnrealUI.CharacterStats
    if stats then stats.Invalidate() end
    local c
    for c = 1, CH.SPEC.STATS_COLUMNS do
      local column = self.statColumns[c]
      if column and column.list then column.list:Reset() end
    end
    self.Client.ShowObject(self.root)
    self.Client.RaiseMobileJournal(self.root)
    self.s = nil
  end
  local ok = pcall(self.Refresh, self)
  if not ok then self.errors = self.errors + 1 end
  pcall(self.LoadModel, self)
  return true
end

function CH:Close()
  if not self.shown then return end
  self.shown = false
  if CH.gearSets then pcall(CH.gearSets.Leave) end
  self:HideTooltip()
  self.Client.HideObject(self.root)
  if not CH.Mine() and CH.inspect then CH.inspect.Leave() end
end

-- True when the fullscreen window handled it; false leaves the native one.
function CH.Toggle()
  if CH.shown then
    CH:Close()
    return true
  end
  return CH:Open()
end

CH.ticker = CreateFrame("Frame")
CH.EVENTS = {
  "UNIT_INVENTORY_CHANGED", "UNIT_STATS", "UNIT_RESISTANCES", "UNIT_ATTACK_POWER",
  "UNIT_RANGED_ATTACK_POWER", "UNIT_DAMAGE", "UNIT_RANGEDDAMAGE", "UNIT_ATTACK_SPEED",
  "UNIT_DEFENSE", "UNIT_ATTACK", "UNIT_MODEL_CHANGED", "UNIT_PORTRAIT_UPDATE",
  "PLAYER_LEVEL_UP", "UNIT_MAXHEALTH", "UNIT_MAXMANA", "UNIT_PET",
}
do
  local n
  for n = 1, table.getn(CH.EVENTS) do pcall(CH.ticker.RegisterEvent, CH.ticker, CH.EVENTS[n]) end
end
CH.ticker:SetScript("OnEvent", function()
  if not CH.shown then return end
  if arg1 and arg1 ~= CH.unit and event ~= "PLAYER_LEVEL_UP" then return end
  CH.dirty = true
  if event == "UNIT_MODEL_CHANGED" then pcall(CH.LoadModel, CH) end
end)
CH.ticker:SetScript("OnUpdate", function()
  if CH.returnPending and not pcall(CH.ReturnFromNative, CH) then CH.errors = CH.errors + 1 end
  if not CH.shown then return end
  local now = CH.Client.Now() or 0
  if CH.built and not pcall(CH.StepTouch, CH, now) then CH.errors = CH.errors + 1 end
  local page = CH.built and CH.PageFor(CH.page)
  if page and page.Step and not pcall(page.Step, page) then CH.errors = CH.errors + 1 end
  if CH.built and CH.page == "stats" and not pcall(CH.StepStats, CH) then CH.errors = CH.errors + 1 end
  local sets = CH.built and CH.gearSets
  if sets and sets.built and not pcall(sets.Step, sets) then CH.errors = CH.errors + 1 end
  local inspect = CH.built and not CH.Mine() and CH.page == "character" and CH.inspect
  if inspect and inspect.built and not pcall(inspect.Step, inspect) then CH.errors = CH.errors + 1 end
  if now - (CH.ticker.last or 0) < CH.REFRESH_INTERVAL then return end
  CH.ticker.last = now
  if CH.dirty or now - (CH.refreshedAt or 0) >= 1 then
    local ok = pcall(CH.Refresh, CH)
    if not ok then CH.errors = CH.errors + 1 end
  end
end)

function CH:StepStats()
  local c
  for c = 1, CH.SPEC.STATS_COLUMNS do
    local column = self.statColumns[c]
    if column and column.list then column.list:Step() end
  end
end

function CH:GetReport()
  return {
    built = self.built and true or false,
    buildFailed = self.buildFailed and true or false,
    buildError = self.buildError,
    shown = self.shown and true or false,
    page = self.page, opens = self.opens, errors = self.errors,
    model = self.model and true or false,
  }
end
