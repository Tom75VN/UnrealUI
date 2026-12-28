-- unrealUI :: mobile/spellbook.lua
--
-- Mobile client: a fullscreen Spellbook in the quest journal's frame (user
-- mock-up 2026-12-02), opened by the micro bar's Spellbook button
-- (quickmicrobar.lua). Left: the spell tabs, filters, search and a paged
-- two-column spell grid. Right: the selected spell's card and "Assign to
-- Action Bar": a page picker and the HUD arc (mobile/hudarc.lua offsets) as
-- slots; Assign places the spell there, Clear Slot empties it. A Pet tab,
-- while the pet has spells, lists them; its lower section turns a spell's
-- autocast on and off instead (CastSpell is protected, so none is cast here).
--
-- Drawn with the quest journal's helpers and art (QJ.Client,
-- mobile/questjournalclient.lua): same design units (941-high screen times
-- one scale, no SetScale), same frame, header, tabs, fields and buttons.
-- Round slot icons are drawn as the HUD's (mobile/roundbuttons.lua round.Rect,
-- textures.round_icon_by_horizontal_slices). The grid is clipped and scrolled
-- by finger with a glide (mobile/scroll.lua).
--
-- PickupSpell / PlaceAction / PickupAction / ClearCursor are documented for
-- this client, not yet runtime-verified on mobile.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local QJ = M.questJournal
if not QJ or not QJ.Client then return end
local Client = QJ.Client

local SB = {}
M.spellbook = SB

local NAME = "UnrealUIMobileSpellbook"
local TEXTURES = "Interface\\AddOns\\unrealUI\\media\\Textures\\"
local MOBILE = TEXTURES .. "Mobile\\"
local REFRESH_INTERVAL = 0.25

SB.ART = {
  iconBorder = TEXTURES .. "modern-wow\\ui\\golden-square-border",
  disc = MOBILE .. "hud-menu-disc",
  ring = MOBILE .. "small-spell-ring",
  ringLarge = MOBILE .. "small-spell-ring-large",
  mainRing = MOBILE .. "main-spell-ring",
  brackets = MOBILE .. "spellbook-slot-brackets",
  statMana = MOBILE .. "spellbook-stat-mana",
  statCast = MOBILE .. "spellbook-stat-cast",
  emblem = MOBILE .. "spellbook-header-emblem",
  parts = TEXTURES .. "modern-wow\\ui\\spellbook\\spellbook-parts",
  microIcons = MOBILE .. "micro-icons",
  -- unrealMap's mobile separator (unrealmap-mobile-separator.tga), copied.
  statSeparator = MOBILE .. "spellbook-stat-separator",
  page = MOBILE .. "page-button",
  pageSelected = MOBILE .. "page-button-selected",
  -- The mobile merchant's dropdown arrow (square art).
  dropdownArrow = MOBILE .. "worldmap\\uui-mobilemap-arrow-dropdown",
}

-- Design units (Client.MOBILE_JOURNAL: 941-high screen).
SB.SPEC = {
  LEFT_SHARE = 0.47,
  TAB_TOP = 132, TAB_HEIGHT = 62, TAB_INSET = 20, TAB_GAP = 14,
  TAB_ICON = 38, TAB_ICON_X = 16, TAB_SIZE = 28,
  TAB_TIGHT_GAP = 8, TAB_PAD = 8, TAB_ICON_GAP = 6, TAB_SHORT_SIZE = 26,
  -- More tabs than TAB_ROW_MAX whose names do not fit one row take two, and
  -- everything below moves down by the second one (SB:LayoutLeft).
  TAB_ROW_MAX = 4, TAB_ROW_GAP = 8,
  FILTER_TOP = 222, FILTER_HEIGHT = 52, FILTER_WIDTH = 214, FILTER_GAP = 16, FILTER_INSET = 28,
  FILTER_SIZE = 25, FILTER_TEXT_X = 20, ARROW_HEIGHT = 30, ARROW_RIGHT = 14,
  -- Bronze-framed bands: the filter row and the spell list, SECTION_X in
  -- from the panel's sides; the list band ends LIST_BAND_BOTTOM above it.
  -- The list band, spell card and assign section keep only their top: their
  -- sides fade out over BAND_FADE below the corners and they have no bottom
  -- (no double border beside the panel's own).
  SECTION_X = 8, FILTER_BAND_TOP = 202, FILTER_BAND_HEIGHT = 92,
  LIST_BAND_TOP = 310, LIST_BAND_BOTTOM = 8, BAND_FADE = 160,
  GRID_TOP = 330, GRID_LEFT = 28, GRID_RIGHT = 68, GRID_BOTTOM = 26,
  ROWS = 6, COLUMNS = 2, TILE_GAP_X = 16, TILE_GAP_Y = 14,
  TILE_ICON_PAD = 9, TILE_TEXT_GAP = 16, TILE_NAME_SIZE = 29, TILE_RANK_SIZE = 23,
  -- Icon border rim and how far it overlaps the icon, as icon-size shares
  -- (the art at its own scale was a 0.145 rim; user asked for half or less).
  BORDER_RIM = 0.065, BORDER_OVERLAP = 0.03,
  SCROLL_RIGHT = 26,
  CARD_TOP = 132, CARD_HEIGHT = 300, CARD_INSET = 18,
  ICON = 112, ICON_X = 30, ICON_Y = 30,
  NAME_SIZE = 46, RANK_SIZE = 28, STAT_SIZE = 26, STAT_LINE = 34, BODY_SIZE = 28,
  BODY_MIN_SIZE = 22, STAT_GAP = 22,
  -- Description view: gap to the card's end, slack under the last line, and
  -- the thumb right of it while it scrolls.
  BODY_BOTTOM = 8, BODY_PAD = 4, BODY_THUMB = 5, BODY_THUMB_GAP = 8, BODY_THUMB_MIN = 24,
  STAT_ICON = 30, STAT_ICON_GAP = 12, STAT_MAX = 4, STAT_NAME_MIN = 200,
  -- Separator: height (design units) its art's line is drawn at, for its
  -- width; extra height above and below the stat rows.
  STAT_SEPARATOR = 48, STAT_SEPARATOR_PAD = 6,
  DETAIL_RULE = 9, DETAIL_RULE_GAP = 12,
  ASSIGN_GAP = 16, ASSIGN_X = 26, ASSIGN_TITLE_Y = 20, ASSIGN_TITLE_SIZE = 34,
  ASSIGN_RULE_Y = 68, PAGE_Y = 98, PAGE_LABEL_SIZE = 27, PAGE_BUTTON = 54,
  PAGE_GAP = 12, PAGE_SIZE = 26, PAGE_DIGIT_Y = -1, SLOT_Y = 176, SLOT_SIZE = 27, HINT_SIZE = 24,
  ARC_PAD = 14,
  -- Free mode's Edit Mode button, in the arc's place.
  EDIT_WIDTH = 330, EDIT_HEIGHT = 72, EDIT_SIZE = 28,
  ACTION_HEIGHT = 86, ACTION_BOTTOM = 20, ACTION_GAP = 30, ACTION_INSET = 20,
  -- The divider's centre sits ACTION_RULE_GAP above Assign and Clear Slot;
  -- the assign section ends ASSIGN_GAP / 2 above it.
  ACTION_SIZE = 36, ACTION_RULE_GAP = 28,
  EMPTY_SIZE = 30,
}

-- mobile/hudarc.lua, UIParent units around ActionButton1's centre (y up).
SB.ARC = {
  big = 164, medium = 116, small = 92,
  medium_slots = { [2] = true, [3] = true, [4] = true },
  offsets = {
    [1] = { 0, 0 },
    [2] = { -155, 0 }, [3] = { -110, 110 }, [4] = { 0, 155 },
    [5] = { -269, -47 }, [6] = { -267, 57 }, [7] = { -226, 153 },
    [8] = { -153, 226 }, [9] = { -57, 267 }, [10] = { 47, 269 },
  },
  strips = 4, crop0 = 0.08, crop1 = 0.92,
  iconShare = 83.04 / 98.16,
}

-- The slots' own fan, centre-relative: left, right, bottom, top.
function SB.ArcSize(n)
  local arc = SB.ARC
  if n == 1 then return arc.big end
  return arc.medium_slots[n] and arc.medium or arc.small
end

-- Each slot's centre x, y and width, y up, on the fan.
function SB.SlotPlaces()
  local list, n = {}, nil
  for n = 1, 10 do
    local offset = SB.ARC.offsets[n]
    list[n] = { offset[1], offset[2], SB.ArcSize(n) }
  end
  return list
end

function SB.ArcBounds(places)
  local left, right, bottom, top
  local n
  for n = 1, 10 do
    local offset, half = places[n], places[n][3] / 2
    if not left or offset[1] - half < left then left = offset[1] - half end
    if not right or offset[1] + half > right then right = offset[1] + half end
    if not bottom or offset[2] - half < bottom then bottom = offset[2] - half end
    if not top or offset[2] + half > top then top = offset[2] + half end
  end
  return { left, right, bottom, top }
end

-- Header emblem (tools/make_mobile_spellbook_emblem.py): canvas, art box and
-- ring centre in texels (drawn 1 texel = 1 design unit, as the journal's);
-- the icon's side; the Quick Menu Spellbook cell of micro-icons (1024x512,
-- 128 cells, cell 1's normal version at index 2: quickmicrobar.lua).
SB.EMBLEM = {
  canvas = { 256, 128 }, box = { 141, 112 }, centre = { 74, 54.5 },
  iconSize = 104, icon = { 256 / 1024, 384 / 1024, 0, 128 / 512 },
}

-- "Not on action bars" glow: M.modernWow.spellBook.parts.barGlow and
-- barGlowPulse (core/media.lua, off on mobile), texels of the 256 atlas as
-- left, right, top, bottom: the burst's rim square, its clean left half, the
-- name streak; then the breathe.
SB.BAR_GLOW = {
  canvas = 256,
  square = { 34, 74.5, 34.5, 74.5 },
  burst = { 0, 54.25, 0, 95 },
  streak = { 80, 200, 0, 95 }, streakScale = 0.9,
  period = 2.5, alphaMin = 0.25, alphaMax = 0.675, streakMax = 0.54,
}

-- Stat separator art (32x128): its line's texels left, right, top, bottom,
-- then the canvas width and height.
SB.SEPARATOR = { 13, 19, 45, 77, 32, 128 }

-- Page digits: white on both the gold (selected) and dark discs.
SB.PAGE_DIGIT = { 1, 1, 1 }

-- Selected-slot brackets (tools/make_mobile_slot_brackets.py), drawn as the
-- texture's four quarters at a fixed size and only moved, never resized, so
-- the art is not resampled each frame.
--   share: texture side / slot side, so the ring sits inside the corners.
--   Snap-in: each corner flies in from `from` times the rest distance,
--   `stagger` seconds after the previous one (clockwise), over `intro`
--   seconds, fading in, then flashes (`flash` seconds, `flashPeak`).
--   Idle: the corners stay still (a slow move of a pixel or two snaps to
--   the pixel grid and trembles); only their glow breathes between glowMin
--   and glowMax, one way per `breath` seconds; every
--   `sweepEvery` seconds a glint runs round the corners (`sweepStep` apart,
--   `sweepLength` long, `sweepPeak` bright).
SB.BRACKETS = {
  share = 0.94,
  intro = 0.42, stagger = 0.06, from = 1.7,
  flash = 0.4, flashPeak = 0.85,
  breath = 1.2, glowMin = 0.05, glowMax = 0.4,
  sweepEvery = 3, sweepStep = 0.1, sweepLength = 0.45, sweepPeak = 0.7,
  -- Clockwise from the top left: texture quarter (u0, u1, v0, v1), the
  -- corner's inner point and its outward direction.
  corners = {
    { 0, 0.5, 0, 0.5, "BOTTOMRIGHT", -1, 1 },
    { 0.5, 1, 0, 0.5, "BOTTOMLEFT", 1, 1 },
    { 0.5, 1, 0.5, 1, "TOPLEFT", 1, -1 },
    { 0, 0.5, 0.5, 1, "TOPRIGHT", -1, -1 },
  },
}

SB.FILTERS = { "all", "active", "passive" }
SB.RANKS = { "all", "highest" }
SB.PAGES = 6   -- pages 5-6 hold slots 41-60 (hudextra.lua PageSlot)

SB.built = false
SB.buildFailed = false
SB.shown = false
SB.tab = nil
SB.filter = "all"
SB.rank = "all"
SB.searchText = ""
SB.page = 1
SB.actionPage = 1
SB.slot = 1
SB.selected = nil
SB.dirty = false
SB.opens = 0
SB.assigns = 0

-- Helpers -------------------------------------------------------------------------

local function L(key, a, b)
  local text = M.L(key)
  if a ~= nil then
    local ok, value = pcall(string.format, text, a, b)
    if ok then text = value end
  end
  return text
end

local function Global(name)
  return getglobal(name)
end

local function Call(name, a, b, c)
  local fn = Global(name)
  if type(fn) ~= "function" then return false end
  return pcall(fn, a, b, c)
end

local function Color(name)
  return Client.MOBILE_JOURNAL.COLOR[name]
end

local function S(value)
  return value * (SB.s or 1)
end

local function Paint(object, color)
  if object and color then Client.SetMapDrawerColor(object, color) end
end

local function Show(object, shown)
  if shown then Client.ShowObject(object) else Client.HideObject(object) end
end

-- TOPLEFT of `object` at design (x, y) from `owner`'s (the root's) top-left.
local function At(object, x, y, width, height, owner)
  if not object then return end
  Client.PlaceMapDrawerObject(object, "TOPLEFT", owner or SB.root, "TOPLEFT", S(x), -S(y))
  if width or height then
    Client.SetObjectSize(object, width and S(width) or nil, height and S(height) or nil)
  end
end

local function Pin(object, point, relative, relativePoint, x, y)
  if object and relative then
    Client.PlaceMapDrawerObject(object, point, relative, relativePoint, S(x or 0), S(y or 0))
  end
end

local function Cover(object, target)
  if object and target then
    Client.PlaceMapDrawerObject(object, "TOPLEFT", target, "TOPLEFT", 0, 0)
    Client.PlaceMapDrawerObject(object, "BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0, true)
  end
end

local function Label(owner, template)
  return Client.AddMobileJournalLabel(owner, template or "GameFontHighlight")
end

local function Fit(label, text, size, limit, color)
  if not label then return 0 end
  Client.SizeMobileJournalLabel(label, S(size))
  local width = Client.FitMobileJournalLabel(label, text, S(limit))
  Paint(label, color)
  return width / (SB.s or 1)
end

local function Wrap(label, text, size, width, color)
  if not label then return 0 end
  Client.SizeMobileJournalLabel(label, S(size))
  local height = Client.WrapMobileJournalLabel(label, text, S(width))
  Paint(label, color)
  return height / (SB.s or 1)
end

local function Texture(owner, layer, path)
  if not owner then return nil end
  local ok, texture = pcall(owner.CreateTexture, owner, nil, layer or "ARTWORK")
  if not ok or not texture then return nil end
  if path then pcall(texture.SetTexture, texture, path) end
  return texture
end

local function SetIcon(texture, path)
  return Client.SetMobileJournalIcon(texture, path)
end

local function OnTap(button)
  SB:OnTap(button)
end

local function Button(name, parent)
  return Client.CreateMapDrawerButton(NAME .. name, parent, nil, OnTap)
end

local function Locked()
  if type(InCombatLockdown) ~= "function" then return false end
  local ok, locked = pcall(InCombatLockdown)
  return ok and locked and true or false
end

-- Data -----------------------------------------------------------------------------

function SB.BookType()
  local book = Global("BOOKTYPE_SPELL")
  if type(book) ~= "string" or book == "" then book = "spell" end
  return book
end

function SB.PetBook()
  local book = Global("BOOKTYPE_PET")
  if type(book) ~= "string" or book == "" then book = "pet" end
  return book
end

-- The Pet tab, while the pet has spells. None while a slot is being filled
-- from Edit Mode: pet spells do not go on the player's bars.
function SB.PetTab()
  if SB.pick then return nil end
  local ok, count = Call("HasPetSpells")
  count = ok and tonumber(count) or 0
  if count < 1 then return nil end
  local iconOk, icon = Call("GetPetIcon")
  return { key = "pet", name = L("MOBILE_SPELLBOOK_TAB_PET"), icon = iconOk and icon or nil,
    offset = 0, count = count, book = SB.PetBook() }
end

-- The pet bar's spell slot (4-7) holding `spell`, whether it can autocast and
-- whether that is on. Read and toggled through the bar because
-- GetSpellAutocast / ToggleSpellAutocast are documented to take an index in
-- "the pet autocast spell list", not the spellbook's, and an Imp's one spell
-- cannot tell the two apart (MuMu 2026-12-08). nil: not on the pet bar.
function SB.Autocast(spell)
  local slot
  for slot = 4, 7 do
    local ok, name, _, _, _, _, can, on = Call("GetPetActionInfo", slot)
    if ok and name == spell.name then
      return slot, can and can ~= 0 and true or false, on and on ~= 0 and true or false
    end
  end
  return nil, false, false
end

function SB.ReadTabs()
  local tabs = {}
  local ok, count = Call("GetNumSpellTabs")
  count = ok and tonumber(count) or 0
  local index
  for index = 1, count do
    local infoOk, name, icon, offset, spells = Call("GetSpellTabInfo", index)
    offset, spells = tonumber(offset), tonumber(spells)
    if infoOk and type(name) == "string" and offset and spells then
      table.insert(tabs, { key = index, name = name, icon = icon, offset = offset, count = spells })
    end
  end
  local pet = SB.PetTab()
  if pet then table.insert(tabs, pet) end
  return tabs
end

function SB.IsPassive(index, book, rank)
  local names = { "IsPassiveSpell", "IsSpellPassive" }
  local n
  for n = 1, 2 do
    local fn = Global(names[n])
    if type(fn) == "function" then
      local ok, value = pcall(fn, index, book)
      if ok then return value and true or false end
    end
  end
  local word = Global("PASSIVE")
  if type(word) ~= "string" or word == "" then word = "Passive" end
  return rank == word
end

function SB.ReadSpell(index, book)
  local ok, name, rank = Call("GetSpellName", index, book)
  if not ok or type(name) ~= "string" or name == "" then return nil end
  local iconOk, icon = Call("GetSpellTexture", index, book)
  rank = type(rank) == "string" and rank or ""
  icon = iconOk and type(icon) == "string" and icon or nil
  -- A hunter's aspects: the client's book icon for some is wrong (Monkey shows
  -- a starburst), aspectbar.lua knows the real one.
  local aspects = UnrealUIMobile and UnrealUIMobile.aspectBar
  if aspects and aspects.IsAspect(name, icon) then icon = aspects.IconFor(name, icon) end
  return {
    index = index, name = name, rank = rank, book = book,
    icon = icon,
    passive = SB.IsPassive(index, book, rank),
  }
end

-- Defined with the scanner below; used by the action-slot index first.
local LineText

local function Lower(text)
  return string.lower(type(text) == "string" and text or "")
end

-- The spells shown: the selected tab, or every tab of the player's while
-- searching (the Pet tab searches itself), through the type and rank filters. Highest rank keeps a name's last book entry
-- (ranks are listed in rising order).
function SB:Spells(tabs)
  local pet = self.tab == "pet"
  local list, byName = {}, {}
  local query = Lower(self.searchText)
  local n
  for n = 1, table.getn(tabs) do
    local tab = tabs[n]
    if (tab.key == "pet") == pet and (query ~= "" or tab.key == self.tab) then
      local book = tab.book or SB.BookType()
      -- The tab read whole first: a name's last entry is its highest rank.
      local read, last = {}, {}
      local index
      for index = tab.offset + 1, tab.offset + tab.count do
        local spell = SB.ReadSpell(index, book)
        if spell then
          spell.tab = tab.key
          last[spell.name] = index
          table.insert(read, spell)
        end
      end
      local r
      for r = 1, table.getn(read) do
        local spell = read[r]
        spell.highest = last[spell.name] == spell.index
        spell.missing = not pet and SB.NotOnBars(spell)
        local keep = true
        if keep and self.filter == "active" then keep = not spell.passive end
        if keep and self.filter == "passive" then keep = spell.passive end
        if keep and query ~= "" then
          keep = string.find(Lower(spell.name), query, 1, true) ~= nil
        end
        if keep then
          local at = self.rank == "highest" and byName[spell.name]
          if at then
            list[at] = spell
          else
            table.insert(list, spell)
            byName[spell.name] = table.getn(list)
          end
        end
      end
    end
  end
  return list
end

-- "Not on action bars" (desktop modules/spellbook.lua, missing.*): which
-- spell names (and ranks) sit on any action slot 1-120. There is no
-- GetActionInfo here, so each slot is read from the SetAction tooltip's
-- first line: name left, rank right
-- (spellbook.action_slot_spell_identity_tooltip_unverified). Macros are
-- skipped (their body is unreadable). A scan that found actions but resolved
-- none switches the mark off rather than marking every spell.
SB.bars = { any = {}, ranked = {}, unranked = {}, built = false, dirty = true, usable = true }

function SB.RebuildBars()
  local bars = SB.bars
  local any, ranked, unranked = {}, {}, {}
  local occupied, resolved = 0, 0
  local tip = SB.Scanner()
  local slot
  for slot = 1, 120 do
    local ok, filled = Call("HasAction", slot)
    if ok and filled then
      local textOk, macro = Call("GetActionText", slot)
      if not (textOk and type(macro) == "string" and macro ~= "") and tip then
        occupied = occupied + 1
        pcall(tip.ClearLines, tip)
        pcall(tip.SetOwner, tip, Global("WorldFrame") or UIParent, "ANCHOR_NONE")
        local name, rank
        if pcall(tip.SetAction, tip, slot) then
          name = LineText(NAME .. "ScannerTextLeft1")
          rank = LineText(NAME .. "ScannerTextRight1")
        end
        pcall(tip.Hide, tip)
        if name then
          resolved = resolved + 1
          local key = string.lower(name)
          any[key] = true
          if rank then ranked[key .. "\001" .. rank] = true else unranked[key] = true end
        end
      end
    end
  end
  bars.any, bars.ranked, bars.unranked = any, ranked, unranked
  bars.usable = not (occupied > 0 and resolved == 0)
  bars.built, bars.dirty = true, false
end

-- Marked: a class-tab (tab 1 is General), active, highest-rank spell whose
-- name and rank are on no slot. Ambiguity (rank unread) counts as present.
function SB.NotOnBars(spell)
  local bars = SB.bars
  if spell.passive or not spell.highest or not spell.tab or spell.tab <= 1 then return false end
  if not bars.built or bars.dirty then SB.RebuildBars() end
  if not bars.usable then return false end
  local key = string.lower(spell.name)
  if not bars.any[key] then return true end
  if spell.rank == "" or bars.unranked[key] then return false end
  return not bars.ranked[key .. "\001" .. spell.rank]
end

function SB.Scanner()
  if SB.tip == nil then
    local ok, tip = pcall(CreateFrame, "GameTooltip", NAME .. "Scanner", UIParent, "GameTooltipTemplate")
    SB.tip = ok and tip or false
    if SB.tip then pcall(SB.tip.Hide, SB.tip) end
  end
  return SB.tip or nil
end

LineText = function(name)
  local region = Global(name)
  if not region or type(region.GetText) ~= "function" then return nil end
  local shownOk, shown = pcall(region.IsShown, region)
  if not shownOk or not shown then return nil end
  local ok, text = pcall(region.GetText, region)
  if not ok or type(text) ~= "string" or text == "" then return nil end
  return text
end

-- Stat kinds, in card order, each from the client's own tooltip format
-- strings (so every locale matches), then English words as a fallback.
SB.STAT_KINDS = {
  { kind = "mana", globals = { "MANA_COST", "MANA_COST_PER_TIME" }, words = { "mana" } },
  { kind = "cost", globals = { "RAGE_COST", "ENERGY_COST", "FOCUS_COST", "HEALTH_COST" },
    words = { "rage", "energy", "focus" } },
  { kind = "cast", globals = { "SPELL_CAST_TIME_SEC", "SPELL_CAST_TIME_MIN", "SPELL_CAST_TIME_INSTANT",
      "SPELL_CAST_TIME_INSTANT_NO_MANA", "SPELL_CAST_CHANNELED", "SPELL_ON_NEXT_SWING",
      "SPELL_ON_NEXT_RANGED", "SPELL_CAST_TIME_RANGED" },
    words = { "cast", "instant", "channeled", "next melee", "next ranged" } },
  { kind = "range", globals = { "SPELL_RANGE", "MELEE_RANGE", "SPELL_RANGE_UNLIMITED" },
    words = { "range" } },
  { kind = "cooldown", globals = { "SPELL_RECAST_TIME_SEC", "SPELL_RECAST_TIME_MIN" },
    words = { "cooldown" } },
}

-- A format string ("%s yd range", "%.3g sec cast") as an anchored pattern.
local function FormatPattern(format)
  local p = string.gsub(format, "%%[%d%$%-%.]*[dsfgi]", "\001")
  p = string.gsub(p, "%%%%", "%%")
  p = string.gsub(p, "([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
  p = string.gsub(p, "\001", ".-")
  return "^" .. p .. "$"
end

function SB.StatPatterns()
  if SB.statPatterns then return SB.statPatterns end
  local list = {}
  local k, g
  for k = 1, table.getn(SB.STAT_KINDS) do
    local entry = SB.STAT_KINDS[k]
    for g = 1, table.getn(entry.globals) do
      local format = Global(entry.globals[g])
      if type(format) == "string" and format ~= "" then
        table.insert(list, { kind = entry.kind, order = k, pattern = FormatPattern(format) })
      end
    end
  end
  SB.statPatterns = list
  return list
end

-- Kind and card order of one stat text; unknown text sorts last.
function SB.ClassifyStat(text)
  local list = SB.StatPatterns()
  local n
  for n = 1, table.getn(list) do
    if string.find(text, list[n].pattern) then return list[n].kind, list[n].order end
  end
  local lower = string.lower(text)
  for n = 1, table.getn(SB.STAT_KINDS) do
    local words = SB.STAT_KINDS[n].words
    local w
    for w = 1, table.getn(words) do
      if string.find(lower, words[w], 1, true) then return SB.STAT_KINDS[n].kind, n end
    end
  end
  return "other", table.getn(SB.STAT_KINDS) + 1
end

-- The spell tooltip's lines: the stats (every left and right text between
-- the name and the last line, classified and ordered) and the description
-- (the last line).
function SB.ReadDetail(spell)
  local detail = { stats = {}, text = nil }
  local tip = SB.Scanner()
  if not tip or not spell then return detail end
  pcall(tip.ClearLines, tip)
  pcall(tip.SetOwner, tip, Global("WorldFrame") or UIParent, "ANCHOR_NONE")
  local ok = pcall(tip.SetSpell, tip, spell.index, spell.book or SB.BookType())
  local countOk, count = pcall(tip.NumLines, tip)
  count = ok and countOk and tonumber(count) or 0
  local lines = {}
  local i
  for i = 2, count do
    local left = LineText(NAME .. "ScannerTextLeft" .. i)
    local right = LineText(NAME .. "ScannerTextRight" .. i)
    if left or right then table.insert(lines, { left = left, right = right }) end
  end
  pcall(tip.Hide, tip)
  local total = table.getn(lines)
  if total > 0 and lines[total].left and not lines[total].right then
    detail.text = lines[total].left
    total = total - 1
  end
  for i = 1, total do
    local sides = { lines[i].left, lines[i].right }
    local s
    for s = 1, 2 do
      if sides[s] then
        local kind, order = SB.ClassifyStat(sides[s])
        table.insert(detail.stats, { kind = kind, order = order, text = sides[s],
          seq = table.getn(detail.stats) })
      end
    end
  end
  table.sort(detail.stats, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.seq < b.seq
  end)
  return detail
end

-- Action slot of the HUD arc's button `slot` on bar page `page`. Page 1
-- follows the stance bar like the HUD (hudextra.lua), so a spell placed
-- there shows on the HUD in a stance or form too. Pages 2-6 hold 10 slots
-- each, as the HUD reads them (hudextra.lua PageSlot).
function SB.ActionSlot(page, slot)
  if M.hudExtra then return M.hudExtra.PageSlot(page, slot) end
  return (page - 1) * 10 + slot
end

function SB.ActionIcon(action)
  local ok, has = Call("HasAction", action)
  if ok and not has then return nil end
  local iconOk, icon = Call("GetActionTexture", action)
  if iconOk and type(icon) == "string" and icon ~= "" then return icon end
  return nil
end

-- The action's name: a macro's own text, else the tooltip's first line.
function SB.ActionName(action)
  local textOk, macro = Call("GetActionText", action)
  if textOk and type(macro) == "string" and macro ~= "" then return macro end
  local tip = SB.Scanner()
  if not tip then return nil end
  pcall(tip.ClearLines, tip)
  pcall(tip.SetOwner, tip, Global("WorldFrame") or UIParent, "ANCHOR_NONE")
  local name
  if pcall(tip.SetAction, tip, action) then name = LineText(NAME .. "ScannerTextLeft1") end
  pcall(tip.Hide, tip)
  return name
end

-- Building ---------------------------------------------------------------------------

function SB:IconButton(name, parent, piece, action)
  local button = Button(name, parent)
  if button then
    button.uuiAction = action
    button.art = Client.AddMobileJournalArt(button, "ARTWORK", piece)
    Cover(button.art, button)
  end
  return button
end

function SB:FacedButton(name, parent, family, action)
  local button = Button(name, parent)
  if button then
    button.uuiAction = action
    button.slices = Client.BuildMobileJournalSlices(button, "BORDER", family)
    button.label = Label(button, "GameFontNormal")
  end
  return button
end

-- A framed square icon: the icon under the gold square border, drawn as a
-- nine-slice (corners keep their aspect, edges stretch) so its rim can be
-- thinner than the art's own. `border` is a mouse-free holder frame.
SB.BORDER = {
  canvas = 256,   -- golden-square-border texels
  corner = 56,    -- corner cell: outer and inner chamfers end inside it
  rim = 31,       -- rim thickness on the art
}

function SB:FramedIcon(owner)
  local icon = Texture(owner, "ARTWORK")
  local ok, holder = pcall(CreateFrame, "Frame", nil, owner)
  holder = ok and holder or nil
  local pieces = {}
  if holder then
    local names = { "TL", "TR", "BL", "BR", "T", "B", "L", "R" }
    local n
    for n = 1, 8 do pieces[names[n]] = Texture(holder, "OVERLAY", SB.ART.iconBorder) end
    local a, b = SB.BORDER.corner / SB.BORDER.canvas, 1 - SB.BORDER.corner / SB.BORDER.canvas
    local coords = {
      TL = { 0, a, 0, a }, TR = { b, 1, 0, a }, BL = { 0, a, b, 1 }, BR = { b, 1, b, 1 },
      T = { a, b, 0, a }, B = { a, b, b, 1 }, L = { 0, a, a, b }, R = { b, 1, a, b },
    }
    local name, c
    for name, c in pairs(coords) do
      if pieces[name] then pcall(pieces[name].SetTexCoord, pieces[name], c[1], c[2], c[3], c[4]) end
    end
  end
  return { icon = icon, border = holder, pieces = pieces }
end

-- `s`: another window's own scale (mobile/trainer.lua); the Spellbook's else.
function SB:PlaceFramedIcon(framed, owner, x, y, size, s)
  local k = s or SB.s or 1
  local function At(object, ax, ay, width, height)
    if not object then return end
    Client.PlaceMapDrawerObject(object, "TOPLEFT", owner, "TOPLEFT", ax * k, -ay * k)
    Client.SetObjectSize(object, width * k, height * k)
  end
  At(framed.icon, x, y, size, size)
  local spec = SB.SPEC
  local rim = size * spec.BORDER_RIM
  local overlap = size * spec.BORDER_OVERLAP
  local side = size - overlap * 2 + rim * 2
  local pad = (side - size) / 2
  local holder = framed.border
  if not holder then return end
  At(holder, x - pad, y - pad, side, side)
  local p = framed.pieces
  local corner = rim * SB.BORDER.corner / SB.BORDER.rim * k
  local corners = { TL = "TOPLEFT", TR = "TOPRIGHT", BL = "BOTTOMLEFT", BR = "BOTTOMRIGHT" }
  local name, point
  for name, point in pairs(corners) do
    Client.PlaceMapDrawerObject(p[name], point, holder, point, 0, 0)
    Client.SetObjectSize(p[name], corner, corner)
  end
  -- Top: TL's right to TR's left; bottom: BL's right to BR's left;
  -- left: TL's bottom to BL's top; right: TR's bottom to BR's top.
  Client.PlaceMapDrawerObject(p.T, "TOPLEFT", p.TL, "TOPRIGHT", 0, 0)
  Client.PlaceMapDrawerObject(p.T, "BOTTOMRIGHT", p.TR, "BOTTOMLEFT", 0, 0, true)
  Client.PlaceMapDrawerObject(p.B, "TOPLEFT", p.BL, "TOPRIGHT", 0, 0)
  Client.PlaceMapDrawerObject(p.B, "BOTTOMRIGHT", p.BR, "BOTTOMLEFT", 0, 0, true)
  Client.PlaceMapDrawerObject(p.L, "TOPLEFT", p.TL, "BOTTOMLEFT", 0, 0)
  Client.PlaceMapDrawerObject(p.L, "BOTTOMRIGHT", p.BL, "TOPRIGHT", 0, 0, true)
  Client.PlaceMapDrawerObject(p.R, "TOPLEFT", p.TR, "BOTTOMLEFT", 0, 0)
  Client.PlaceMapDrawerObject(p.R, "BOTTOMRIGHT", p.BR, "TOPRIGHT", 0, 0, true)
end

function SB:BuildScrollbar(owner)
  local art = Client.AddMobileJournalArt
  local bar = {
    trackTop = art(owner, "BORDER", "Scroll_TrackTop"),
    track = art(owner, "BORDER", "Scroll_TrackMiddle"),
    trackBottom = art(owner, "BORDER", "Scroll_TrackBottom"),
    thumbTop = art(owner, "ARTWORK", "Scroll_ThumbTop"),
    thumb = art(owner, "ARTWORK", "Scroll_ThumbMiddle"),
    thumbBottom = art(owner, "OVERLAY", "Scroll_ThumbBottom"),
  }
  bar.up = self:IconButton("ScrollUp", owner, "Scroll_Up", "prev")
  bar.down = self:IconButton("ScrollDown", owner, "Scroll_Down", "next")
  -- The controller never focuses a scrollbar (windowpad.lua).
  if bar.up then bar.up.uuiPadSkip = true end
  if bar.down then bar.down.uuiPadSkip = true end
  return bar
end

-- One arc slot: dark disc, round icon pieces, rim.
function SB:BuildSlot(parent, slot)
  local button = Button("Slot" .. slot, parent)
  if not button then return nil end
  button.uuiAction = "slot"
  button.uuiSubject = slot
  local st = { strips = {}, inDisc = {} }
  st.disc = Texture(button, "BACKGROUND", SB.ART.disc)
  local n
  for n = 1, SB.ARC.strips do
    st.strips[n] = Texture(button, "BORDER")
  end
  local main = slot == 1
  st.ring = Texture(button, "ARTWORK", main and SB.ART.mainRing or SB.ART.ring)
  st.main = main
  button.round = st
  return button
end

function SB:Build()
  local root = Client.CreateMobileJournal(NAME)
  if not root then return false end
  self.root = root
  local art = Client.AddMobileJournalArt

  self.fill = art(root, "BACKGROUND", "List_Tile")
  Cover(self.fill, root)
  -- No frame border on the screen's edges: the panels carry their own.
  self.header = art(root, "ARTWORK", "Header_Background")
  -- The journal's emblem ring, emptied, with the Quick Menu's Spellbook
  -- icon in it on a frame above the ring.
  local e = SB.EMBLEM
  self.emblem = Texture(root, "OVERLAY", SB.ART.emblem)
  if self.emblem then
    pcall(self.emblem.SetTexCoord, self.emblem, 0, e.box[1] / e.canvas[1], 0, e.box[2] / e.canvas[2])
  end
  local emblemIcon = Client.CreateMobileJournalPanel(NAME .. "Emblem", root, 2)
  if emblemIcon then
    self.emblemIcon = Texture(emblemIcon, "OVERLAY", SB.ART.microIcons)
    local c = e.icon
    if self.emblemIcon then pcall(self.emblemIcon.SetTexCoord, self.emblemIcon, c[1], c[2], c[3], c[4]) end
  end
  self.title = Label(root, "GameFontNormalLarge")
  self.close = self:IconButton("Close", root, "Close", "close")

  local left = Client.CreateMobileJournalPanel(NAME .. "List", root, 1)
  local right = Client.CreateMobileJournalPanel(NAME .. "Detail", root, 1)
  if not left or not right then return false end
  self.left, self.right = left, right
  self.leftFrame = Client.BuildMobileJournalFrame(left, "BORDER", "List_Tile")
  -- The bands' frames are the left panel's own textures (under every
  -- button), laid on size-only anchor frames.
  self.filterBand = Client.CreateMobileJournalPanel(NAME .. "FilterBand", left, 0)
  self.filterBandFrame = Client.BuildMobileJournalFrame(left, "ARTWORK")
  self.listBand = Client.CreateMobileJournalPanel(NAME .. "ListBand", left, 0)
  self.listBandFrame = Client.BuildMobileJournalFrame(left, "ARTWORK")
  self.rightFrame = Client.BuildMobileJournalFrame(right, "BORDER", "List_Tile")

  -- Tabs are made as the book needs them (DrawTabs).
  self.tabButtons = {}

  self.filterButton = self:FacedButton("Filter", left, "Tab_Normal", "filter")
  self.rankButton = self:FacedButton("Rank", left, "Tab_Normal", "rank")
  local drops = { self.filterButton, self.rankButton }
  local n
  for n = 1, 2 do
    if drops[n] then drops[n].arrow = Texture(drops[n], "ARTWORK", SB.ART.dropdownArrow) end
  end
  self.searchHolder = Client.CreateMobileJournalPanel(NAME .. "SearchField", left, 1)
  if self.searchHolder then
    self.searchSlices = Client.BuildMobileJournalSlices(self.searchHolder, "BORDER", "Field")
    self.searchGlass = art(self.searchHolder, "ARTWORK", "Field_Glass")
    self.searchHint = Label(self.searchHolder)
    self.searchBox = Client.CreateMobileJournalSearchBox(self.searchHolder, NAME .. "SearchBox")
  end

  self.list = UnrealUIMobile.scroll.NewList({
    owner = left,
    scale = function() return SB.s or 1 end,
    create = function(_, n, body) return SB:CreateTile(n, body) end,
    draw = function(tile, item) SB:DrawTile(tile, item) end,
    hide = function(tile)
      SB:ShowBarGlow(tile, false)
      tile:Hide()
    end,
    moved = function() SB:DrawScrollbar() end,
  })
  self.emptyList = Label(left)
  self.bar = self:BuildScrollbar(left)

  -- Spell card.
  local card = Client.CreateMobileJournalPanel(NAME .. "Card", right, 1)
  if not card then return false end
  self.card = card
  self.cardFrame = Client.BuildMobileJournalFrame(card, "BORDER", "Content_Tile")
  local cardText = Client.CreateMobileJournalPanel(NAME .. "CardText", card, 1)
  self.cardText = cardText or card
  Cover(self.cardText, card)
  self.detailIcon = self:FramedIcon(self.cardText)
  self.detailName = Label(self.cardText, "GameFontNormalLarge")
  self.detailRank = Label(self.cardText)
  self.statRows = {}
  self.statDivider = Texture(self.cardText, "ARTWORK", SB.ART.statSeparator)
  if self.statDivider then
    local c = SB.SEPARATOR
    pcall(self.statDivider.SetTexCoord, self.statDivider, c[1] / c[5], c[2] / c[5], c[3] / c[6], c[4] / c[6])
  end
  -- The divider fades out on its right only: both halves draw that right
  -- half, the left one mirrored, so it fades out at both ends.
  self.detailRule = art(self.cardText, "ARTWORK", "Description_Divider")
  self.detailRuleRight = art(self.cardText, "ARTWORK", "Description_Divider")
  if self.detailRule then pcall(self.detailRule.SetTexCoord, self.detailRule, 1, 0.5, 0, 1) end
  if self.detailRuleRight then pcall(self.detailRuleRight.SetTexCoord, self.detailRuleRight, 0.5, 1, 0, 1) end
  -- The description is clipped to the card and finger scrolls (scroll.lua).
  self.bodyPage = UnrealUIMobile.scroll.NewList({
    owner = self.cardText,
    scale = function() return SB.s or 1 end,
    moved = function() SB:DrawBodyThumb() end,
  })
  self.detailBody = Label(self.bodyPage.body)
  self.bodyThumb = Texture(self.cardText, "OVERLAY", "Interface\\Buttons\\WHITE8X8")
  Paint(self.bodyThumb, { 0.75, 0.6, 0.3, 0.7 })
  self.emptyDetail = Label(self.cardText)

  -- Assign to Action Bar.
  local assign = Client.CreateMobileJournalPanel(NAME .. "Assign", right, 1)
  if not assign then return false end
  self.assign = assign
  self.assignFrame = Client.BuildMobileJournalFrame(assign, "BORDER", "Content_Tile")
  self.assignTitle = Label(assign, "GameFontNormalLarge")
  self.assignRule = art(assign, "ARTWORK", "Description_Divider")
  self.pageText = Label(assign)
  self.pageButtons = {}
  for n = 1, SB.PAGES do
    local button = Button("Page" .. n, assign)
    if button then
      button.uuiAction = "page"
      button.uuiSubject = n
      button.art = Texture(button, "ARTWORK", SB.ART.page)
      Cover(button.art, button)
      button.label = Label(button, "GameFontNormal")
      if button.label then pcall(button.label.SetJustifyH, button.label, "CENTER") end
    end
    self.pageButtons[n] = button
  end
  self.slotText = Label(assign)
  self.hintText = Label(assign)
  self.arcPanel = Client.CreateMobileJournalPanel(NAME .. "Arc", assign, 1)
  self.slots = {}
  for n = 1, 10 do
    self.slots[n] = self:BuildSlot(self.arcPanel or assign, n)
  end
  -- Selected-slot brackets on a mouse-free frame above the slots; animated
  -- by its own OnUpdate, which runs only while it is shown.
  local brackets = Client.CreateMobileJournalPanel(NAME .. "Brackets", self.arcPanel or assign, 5)
  if brackets then
    self.brackets = brackets
    self.bracketCorners = {}
    local c
    for c = 1, 4 do
      local quarter = SB.BRACKETS.corners[c]
      local corner = {
        art = Texture(brackets, "ARTWORK", SB.ART.brackets),
        glow = Texture(brackets, "OVERLAY", SB.ART.brackets),
      }
      local layer
      for _, layer in ipairs({ corner.art, corner.glow }) do
        pcall(layer.SetTexCoord, layer, quarter[1], quarter[2], quarter[3], quarter[4])
      end
      if corner.glow then pcall(corner.glow.SetBlendMode, corner.glow, "ADD") end
      self.bracketCorners[c] = corner
    end
    pcall(brackets.SetScript, brackets, "OnUpdate", function() SB:AnimateBrackets() end)
    Client.HideObject(brackets)
  end
  -- "Not on action bars" breathe: a size-less child of the root, so its
  -- OnUpdate runs only while the Spellbook is open.
  local animator = CreateFrame("Frame", nil, self.root)
  pcall(animator.SetScript, animator, "OnUpdate", function() SB:AnimateGlow() end)

  -- Divider over Assign and Clear Slot, fading out at both ends as the
  -- card's (two mirrored halves of the right-fading art).
  self.actionRule = art(right, "ARTWORK", "Description_Divider")
  self.actionRuleRight = art(right, "ARTWORK", "Description_Divider")
  if self.actionRule then pcall(self.actionRule.SetTexCoord, self.actionRule, 1, 0.5, 0, 1) end
  if self.actionRuleRight then pcall(self.actionRuleRight.SetTexCoord, self.actionRuleRight, 0.5, 1, 0, 1) end

  self.assignButton = self:FacedButton("AssignButton", right, "Button_Gold", "assign")
  if self.assignButton then Client.ClearMobileJournalLabelShadow(self.assignButton.label) end
  self.clearButton = self:FacedButton("ClearButton", right, "Button_Dark", "clear")
  -- Free mode: Open (or Back to) Edit Mode in the arc's place.
  self.editButton = self:FacedButton("EditButton", assign, "Button_Dark", "edit")
  return true
end

-- Layout -----------------------------------------------------------------------------

-- A frame inside a panel's own border (list band, spell card, assign
-- section): top edge and corners stay, the side edges hang `length` below
-- the corners and fade to nothing, the bottom is hidden. VERTICAL takes the
-- top stop first on this client (rendering.setgradientalpha_vertical_origin_top).
function SB:FadeBand(parts, length)
  if not parts then return end
  Client.HideObject(parts.B)
  Client.HideObject(parts.BL)
  Client.HideObject(parts.BR)
  local function Side(texture, corner, point, relativePoint)
    if not texture or not corner then return end
    pcall(texture.ClearAllPoints, texture)
    pcall(texture.SetPoint, texture, point, corner, relativePoint, 0, 0)
    pcall(texture.SetHeight, texture, length)
    pcall(texture.SetGradientAlpha, texture, "VERTICAL", 1, 1, 1, 1, 1, 1, 1, 0)
  end
  Side(parts.L, parts.TL, "TOPLEFT", "BOTTOMLEFT")
  Side(parts.R, parts.TR, "TOPRIGHT", "BOTTOMRIGHT")
end

function SB:LayoutLeft(spec, journal)
  local W, H = self.W, self.H
  -- The second row of tabs (SB:DrawTabs) takes one row of tiles.
  local extra = (self.tabRows or 1) - 1
  local drop = extra * (spec.TAB_HEIGHT + spec.TAB_ROW_GAP)
  local filterTop, listTop = spec.FILTER_TOP + drop, spec.LIST_BAND_TOP + drop
  local gridTop, rows = spec.GRID_TOP + drop, spec.ROWS - extra
  local unit = S(journal.FRAME_UNIT)
  local panelHeight = H - journal.PANEL_TOP - journal.PANEL_BOTTOM
  local leftWidth = math.floor((W - journal.MARGIN * 2 - journal.GUTTER) * spec.LEFT_SHARE)
  self.leftWidth = leftWidth
  At(self.left, journal.MARGIN, journal.PANEL_TOP, leftWidth, panelHeight)
  Client.LayMobileJournalFrame(self.leftFrame, self.left, unit)
  local bandX, bandWidth = journal.MARGIN + spec.SECTION_X, leftWidth - spec.SECTION_X * 2
  At(self.filterBand, bandX, spec.FILTER_BAND_TOP + drop, bandWidth, spec.FILTER_BAND_HEIGHT)
  Client.LayMobileJournalFrame(self.filterBandFrame, self.filterBand, unit)
  local listBottom = H - journal.PANEL_BOTTOM - spec.LIST_BAND_BOTTOM
  At(self.listBand, bandX, listTop, bandWidth, listBottom - listTop)
  Client.LayMobileJournalFrame(self.listBandFrame, self.listBand, unit)
  self:FadeBand(self.listBandFrame, S(spec.BAND_FADE))

  -- Filters, then the search field to the panel's right.
  local x = journal.MARGIN + spec.FILTER_INSET
  local drops = { self.filterButton, self.rankButton }
  local n
  for n = 1, 2 do
    local button = drops[n]
    if button then
      At(button, x, filterTop, spec.FILTER_WIDTH, spec.FILTER_HEIGHT)
      Client.PlaceMobileJournalSlices(button.slices, button, S(spec.FILTER_HEIGHT))
      Pin(button.label, "LEFT", button, "LEFT", spec.FILTER_TEXT_X, 1)
      Pin(button.arrow, "RIGHT", button, "RIGHT", -spec.ARROW_RIGHT, -1)
      Client.SetObjectSize(button.arrow, S(spec.ARROW_HEIGHT), S(spec.ARROW_HEIGHT))
    end
    x = x + spec.FILTER_WIDTH + spec.FILTER_GAP
  end
  local searchRight = journal.MARGIN + leftWidth - spec.FILTER_INSET
  local searchWidth = searchRight - x
  self.searchWidth = searchWidth
  if self.searchHolder then
    local field = journal.FIELD_HEIGHT
    At(self.searchHolder, x, filterTop + (spec.FILTER_HEIGHT - field) / 2, searchWidth, field)
    Client.PlaceMobileJournalSlices(self.searchSlices, self.searchHolder, S(field))
    Pin(self.searchGlass, "LEFT", self.searchHolder, "LEFT", journal.FIELD_GLASS_X, 0)
    Client.SetObjectSize(self.searchGlass, S(journal.FIELD_GLASS), S(journal.FIELD_GLASS))
    Pin(self.searchHint, "LEFT", self.searchHolder, "LEFT", journal.FIELD_TEXT_X + 2, 0)
    if self.searchBox then
      local top = Client.GetMobileJournalSearchTop(field, journal.SEARCH_TEXT_SIZE)
      Pin(self.searchBox, "BOTTOMLEFT", self.searchHolder, "BOTTOMLEFT", journal.FIELD_TEXT_X, 0)
      Client.SetObjectSize(self.searchBox, S(searchWidth - journal.FIELD_TEXT_X - 16), S(field - top))
      Client.SizeMobileJournalSearchBox(self.searchBox, S(journal.SEARCH_TEXT_SIZE))
    end
  end

  -- Two columns of tiles; the scrollbar right of them.
  local gridLeft = journal.MARGIN + spec.GRID_LEFT
  local gridWidth = leftWidth - spec.GRID_LEFT - spec.GRID_RIGHT
  local gridBottom = H - journal.PANEL_BOTTOM - spec.GRID_BOTTOM
  local tileWidth = (gridWidth - spec.TILE_GAP_X * (spec.COLUMNS - 1)) / spec.COLUMNS
  local tileHeight = (gridBottom - gridTop - spec.TILE_GAP_Y * (rows - 1)) / rows
  self.tileWidth, self.tileHeight = tileWidth, tileHeight
  -- Tiles made before this layout are laid again as they are drawn.
  self.tileLayout = (self.tileLayout or 0) + 1
  self.list:Lay(gridLeft, gridTop, gridWidth, gridBottom - gridTop, self.root)
  Pin(self.emptyList, "TOP", self.left, "TOP", 0, -(gridTop - journal.PANEL_TOP + 40))
  self.gridTop, self.gridBottom = gridTop, gridBottom
  self.scrollX = journal.MARGIN + leftWidth - spec.SCROLL_RIGHT - journal.SCROLL_WIDTH
end

function SB:CreateTile(n, body)
  local tile = Button("Tile" .. n, body)
  if not tile then return nil end
  tile.uuiAction = "spell"
  tile.slices = Client.BuildMobileJournalSlices(tile, "BORDER", "Row_Normal")
  tile.framed = self:FramedIcon(tile)
  tile.name = Label(tile)
  tile.rank = Label(tile)
  tile.glow = self:BuildBarGlow(tile)
  return tile
end

-- The parts of a tile at the current tile size.
function SB:LayTile(tile)
  local spec = SB.SPEC
  local tileWidth, tileHeight = self.tileWidth, self.tileHeight
  Client.SetObjectSize(tile, S(tileWidth), S(tileHeight))
  Client.PlaceMobileJournalSlices(tile.slices, tile, S(tileHeight))
  local icon = tileHeight - spec.TILE_ICON_PAD * 2
  self:PlaceFramedIcon(tile.framed, tile, spec.TILE_ICON_PAD + 2, spec.TILE_ICON_PAD, icon)
  local textX = spec.TILE_ICON_PAD + 2 + icon + spec.TILE_TEXT_GAP
  tile.textX = textX
  Pin(tile.name, "BOTTOMLEFT", tile, "LEFT", textX, 1)
  Pin(tile.rank, "TOPLEFT", tile, "LEFT", textX, -3)
  self:PlaceBarGlow(tile, spec.TILE_ICON_PAD + 2 + icon / 2, icon, textX, tileWidth)
  tile.laid = self.tileLayout
end

function SB:LayoutRight(spec, journal)
  local W, H = self.W, self.H
  local unit = S(journal.FRAME_UNIT)
  local rightX = journal.MARGIN + self.leftWidth + journal.GUTTER
  local rightWidth = W - rightX - journal.MARGIN
  local panelHeight = H - journal.PANEL_TOP - journal.PANEL_BOTTOM
  At(self.right, rightX, journal.PANEL_TOP, rightWidth, panelHeight)
  Client.LayMobileJournalFrame(self.rightFrame, self.right, unit)

  local innerX = rightX + spec.CARD_INSET
  local innerWidth = rightWidth - spec.CARD_INSET * 2
  self.innerWidth = innerWidth
  At(self.card, innerX, spec.CARD_TOP, innerWidth, spec.CARD_HEIGHT)
  Client.LayMobileJournalFrame(self.cardFrame, self.card, unit)
  self:FadeBand(self.cardFrame, S(spec.BAND_FADE))
  self:PlaceFramedIcon(self.detailIcon, self.cardText, spec.ICON_X, spec.ICON_Y, spec.ICON)
  local textX = spec.ICON_X + spec.ICON + 30
  self.detailTextX = textX
  At(self.detailName, textX, spec.ICON_Y - 4, nil, nil, self.cardText)
  At(self.detailRank, textX, spec.ICON_Y + 48, nil, nil, self.cardText)
  Pin(self.emptyDetail, "CENTER", self.card, "CENTER", 0, 0)

  -- Assign section between the card and the buttons.
  local assignTop = spec.CARD_TOP + spec.CARD_HEIGHT + spec.ASSIGN_GAP
  local buttonsTop = H - journal.PANEL_BOTTOM - spec.ACTION_BOTTOM - spec.ACTION_HEIGHT
  local ruleCentre = buttonsTop - spec.ACTION_RULE_GAP
  local assignHeight = ruleCentre - spec.ASSIGN_GAP / 2 - assignTop
  self.assignHeight = assignHeight
  At(self.assign, innerX, assignTop, innerWidth, assignHeight)
  Client.LayMobileJournalFrame(self.assignFrame, self.assign, unit)
  self:FadeBand(self.assignFrame, S(spec.BAND_FADE))
  At(self.assignTitle, spec.ASSIGN_X, spec.ASSIGN_TITLE_Y, nil, nil, self.assign)

  -- The arc fills the section's height at its right.
  local places = SB.SlotPlaces()
  local bounds = SB.ArcBounds(places)
  local arcWidth, arcHeight = bounds[2] - bounds[1], bounds[4] - bounds[3]
  local room = assignHeight - spec.ARC_PAD * 2
  local k = room / arcHeight
  local maxWidth = innerWidth * 0.55
  if arcWidth * k > maxWidth then k = maxWidth / arcWidth end
  self.arcK = k
  local arcLeft = innerWidth - spec.ARC_PAD - arcWidth * k
  local arcTop = (assignHeight - arcHeight * k) / 2
  At(self.arcPanel, arcLeft, arcTop, arcWidth * k, arcHeight * k, self.assign)
  self.arcRect = { arcLeft, arcTop, arcWidth * k, arcHeight * k }
  self.leftColumn = arcLeft - spec.ASSIGN_X - 10
  At(self.assignRule, spec.ASSIGN_X, spec.ASSIGN_RULE_Y, self.leftColumn, spec.DETAIL_RULE, self.assign)

  -- Page picker under the title.
  local labelWidth = Fit(self.pageText, L("MOBILE_SPELLBOOK_SPELL_PAGE"), spec.PAGE_LABEL_SIZE, 240, Color("cream"))
  self.pageLabelWidth = labelWidth
  local pageY = spec.PAGE_Y + spec.PAGE_BUTTON / 2
  Pin(self.pageText, "LEFT", self.assign, "TOPLEFT", spec.ASSIGN_X, -pageY)
  local x = spec.ASSIGN_X + labelWidth + 14
  -- Six pages may not fit beside the arc: buttons and gaps shrink together.
  local size, gap = spec.PAGE_BUTTON, spec.PAGE_GAP
  local room = self.leftColumn - labelWidth - 14
  local need = SB.PAGES * (size + gap) - gap
  if room > 0 and need > room then
    size, gap = size * room / need, gap * room / need
  end
  local n
  for n = 1, SB.PAGES do
    local button = self.pageButtons[n]
    if button then
      At(button, x, pageY - size / 2, size, size, self.assign)
      Pin(button.label, "CENTER", button, "CENTER", 0, spec.PAGE_DIGIT_Y)
    end
    x = x + size + gap
  end
  self.pageButtonSize = size
  At(self.slotText, spec.ASSIGN_X, spec.SLOT_Y, nil, nil, self.assign)
  At(self.hintText, spec.ASSIGN_X, spec.SLOT_Y + 42, nil, nil, self.assign)

  -- Slots, design y grows down.
  local function Place(object, offset, size)
    local cx = (offset[1] - bounds[1]) * k
    local cy = (bounds[4] - offset[2]) * k
    At(object, cx - size * k / 2, cy - size * k / 2, size * k, size * k, self.arcPanel)
  end
  for n = 1, 10 do
    local button = self.slots[n]
    if button then
      local size = places[n][3]
      Place(button, places[n], size)
      self:LayRound(button, size * k)
    end
  end

  -- Assign and Clear Slot, the divider above them.
  local ruleTop = ruleCentre - spec.DETAIL_RULE / 2
  At(self.actionRule, innerX, ruleTop, innerWidth / 2, spec.DETAIL_RULE)
  At(self.actionRuleRight, innerX + innerWidth / 2, ruleTop, innerWidth / 2, spec.DETAIL_RULE)
  local buttonWidth = (innerWidth - spec.ACTION_GAP) / 2
  self.actionX, self.buttonsTop = innerX, buttonsTop
  At(self.assignButton, innerX, buttonsTop, buttonWidth, spec.ACTION_HEIGHT)
  At(self.clearButton, innerX + buttonWidth + spec.ACTION_GAP, buttonsTop, buttonWidth, spec.ACTION_HEIGHT)
  self.actionWidth = buttonWidth
  local actions = { self.assignButton, self.clearButton }
  for n = 1, 2 do
    local button = actions[n]
    if button then
      Client.PlaceMobileJournalSlices(button.slices, button, S(spec.ACTION_HEIGHT))
      Pin(button.label, "CENTER", button, "CENTER", 0, 2)
    end
  end
end

-- Icon geometry of one round slot `size` design units wide.
function SB:LayRound(button, size)
  local st = button.round
  local arc = SB.ARC
  local side = S(size)
  local S0 = side * arc.iconShare
  local half = S0 / 2
  -- The crop spans the circle the ring leaves visible, as on the HUD
  -- (roundbuttons.lua ringView).
  local mid0 = (arc.crop0 + arc.crop1) / 2
  local round = M.roundButtons
  local view = st.main and round.mainRingView or round.ringView
  local r = half * (st.main and round.mainStripDisc or round.stripDisc)
  local per = (arc.crop1 - arc.crop0) / (S0 * view)
  Client.PlaceMapDrawerObject(st.ring, "CENTER", button, "CENTER", 0, 0)
  Client.SetObjectSize(st.ring, S0, S0)
  Client.PlaceMapDrawerObject(st.disc, "CENTER", button, "CENTER", 0, 0)
  Client.SetObjectSize(st.disc, S0 * 0.96, S0 * 0.96)
  button.side = side
  local n
  for n = 1, arc.strips do
    local tex = st.strips[n]
    if tex then
      local hw, hh = round.Rect(n, arc.strips, r)
      -- From the centre, as the ring: the two cannot drift apart.
      Client.PlaceMapDrawerObject(tex, "CENTER", button, "CENTER", 0, 0)
      Client.SetObjectSize(tex, hw * 2, hh * 2)
      pcall(tex.SetTexCoord, tex, mid0 - hw * per, mid0 + hw * per,
        mid0 - hh * per, mid0 + hh * per)
      st.inDisc[n] = true
    else
      st.inDisc[n] = false
    end
  end
  st.icon = nil
end

function SB:SetRoundIcon(button, path)
  local st = button.round
  if st.icon == (path or false) then return end
  st.icon = path or false
  local n
  for n = 1, SB.ARC.strips do
    local tex = st.strips[n]
    if tex then
      if path and st.inDisc[n] then
        pcall(tex.SetTexture, tex, path)
        Client.ShowObject(tex)
      else
        Client.HideObject(tex)
      end
    end
  end
end

-- "Not on action bars" glow --------------------------------------------------------------

-- The desktop Modern WoW book's mark (modules/spellbookmodernwow.lua,
-- book.GlowTexture / PlaceGlow): the Spellbook-Parts burst, its clean left
-- half drawn twice (once mirrored) so its rim lands on the icon, and the
-- streak behind the name; additive, alpha breathing through an ease-in-out
-- cubic. The burst sits on a frame above the icon's border; the streak on
-- the tile's ARTWORK under its labels.
function SB:BuildBarGlow(tile)
  local ok, holder = pcall(CreateFrame, "Frame", nil, tile)
  if not ok or not holder then return nil end
  Client.RaiseMobileJournalObject(holder, tile, 3)
  local g = SB.BAR_GLOW
  local function Part(owner, layer, cell, flip)
    local texture = Texture(owner, layer, SB.ART.parts)
    if not texture then return nil end
    local l, r = cell[1] / g.canvas, cell[2] / g.canvas
    if flip then l, r = r, l end
    pcall(texture.SetTexCoord, texture, l, r, cell[3] / g.canvas, cell[4] / g.canvas)
    pcall(texture.SetBlendMode, texture, "ADD")
    return texture
  end
  local glow = {
    holder = holder,
    burst = Part(holder, "OVERLAY", g.burst),
    mirror = Part(holder, "OVERLAY", g.burst, true),
    streak = Part(tile, "ARTWORK", g.streak),
  }
  Client.HideObject(holder)
  Client.HideObject(glow.streak)
  return glow
end

-- `cx` the icon centre and `icon` its side, `textX` where the name starts,
-- all in tile design units.
function SB:PlaceBarGlow(tile, cx, icon, textX, tileWidth)
  local glow = tile.glow
  if not glow then return end
  local g = SB.BAR_GLOW
  local sq = g.square
  local k = icon / (sq[2] - sq[1])
  local sqX, sqY = (sq[1] + sq[2]) / 2, (sq[3] + sq[4]) / 2
  local b = g.burst
  local bx = ((b[1] + b[2]) / 2 - sqX) * k
  local by = (sqY - (b[3] + b[4]) / 2) * k
  local width, height = (b[2] - b[1]) * k, (b[4] - b[3]) * k
  Client.PlaceMapDrawerObject(glow.burst, "CENTER", tile, "LEFT", S(cx + bx), S(by))
  Client.SetObjectSize(glow.burst, S(width), S(height))
  Client.PlaceMapDrawerObject(glow.mirror, "LEFT", glow.burst, "RIGHT", 0, 0)
  Client.SetObjectSize(glow.mirror, S(width), S(height))
  local streakWidth = (tileWidth - textX) * g.streakScale
  Client.PlaceMapDrawerObject(glow.streak, "LEFT", tile, "LEFT", S(textX - 10), 0)
  Client.SetObjectSize(glow.streak, S(streakWidth), S((g.streak[4] - g.streak[3]) * k))
end

function SB:ShowBarGlow(tile, lit)
  local glow = tile.glow
  if not glow then return end
  Show(glow.holder, lit)
  Show(glow.streak, lit)
  self.glowLit = self.glowLit or {}
  self.glowLit[tile] = lit and glow or nil
end

local function EaseInOutCubic(x)
  if x < 0.5 then return 4 * x * x * x end
  local d = -2 * x + 2
  return 1 - d * d * d / 2
end

function SB:AnimateGlow()
  if not self.glowLit or not next(self.glowLit) then return end
  local g = SB.BAR_GLOW
  local progress = ((Client.Now() or 0) % g.period) / g.period
  local swing = progress < 0.5 and progress * 2 or (1 - progress) * 2
  local eased = EaseInOutCubic(swing)
  local alpha = g.alphaMin + (g.alphaMax - g.alphaMin) * eased
  local streakAlpha = g.alphaMin + (g.streakMax - g.alphaMin) * eased
  local tile, glow
  for tile, glow in pairs(self.glowLit) do
    if glow.burst then pcall(glow.burst.SetAlpha, glow.burst, alpha) end
    if glow.mirror then pcall(glow.mirror.SetAlpha, glow.mirror, alpha) end
    if glow.streak then pcall(glow.streak.SetAlpha, glow.streak, streakAlpha) end
  end
end

-- Selected-slot brackets ---------------------------------------------------------------

-- Easing curves on 0..1.
local function EaseOutBack(x)
  local c1 = 1.70158
  local c3 = c1 + 1
  local d = x - 1
  return 1 + c3 * d * d * d + c1 * d * d
end

local function EaseInOutSine(x)
  return 0.5 - 0.5 * math.cos(math.pi * x)
end

-- On the selected slot; a new slot or bar page plays the snap-in again.
function SB:PlaceBrackets()
  local holder = self.brackets
  local button = self.slots and self.slots[self.slot]
  if not holder or not button or not button.side then return end
  local key = self.actionPage .. ":" .. self.slot .. ":" .. button.side
  if key ~= self.bracketKey then
    self.bracketKey = key
    self.bracketButton = button
    self.bracketStart = Client.Now() or 0
    self.bracketRest = button.side * SB.BRACKETS.share
    Client.PlaceMapDrawerObject(holder, "CENTER", button, "CENTER", 0, 0)
    Client.SetObjectSize(holder, button.side, button.side)
    local half = self.bracketRest / 2
    local corner
    for _, corner in ipairs(self.bracketCorners or {}) do
      Client.SetObjectSize(corner.art, half, half)
      Client.SetObjectSize(corner.glow, half, half)
    end
  end
  Client.ShowObject(holder)
  self:AnimateBrackets()
end

local function Clamp01(x)
  if x < 0 then return 0 elseif x > 1 then return 1 end
  return x
end

-- Each corner's distance out from its rest spot, its alpha and its glow.
function SB:BracketFrame(b, c, t, rest)
  local introEnd = b.intro + b.stagger * 3
  local local0 = t - (c - 1) * b.stagger
  if local0 < 0 then return (b.from - 1) * rest / 2, 0, 0 end
  if local0 < b.intro then
    local x = local0 / b.intro
    local out = (b.from - 1) * rest / 2 * (1 - EaseOutBack(x))
    return out, EaseInOutSine(Clamp01(x / 0.6)), 0
  end
  -- Landed: a flash that fades out, squared.
  local since = local0 - b.intro
  local flash = 0
  if since < b.flash then
    local f = 1 - since / b.flash
    flash = b.flashPeak * f * f
  end
  if t < introEnd then return 0, 1, flash end
  local idle = t - introEnd
  local phase = (idle / b.breath) % 2
  if phase > 1 then phase = 2 - phase end
  local eased = EaseInOutSine(phase)
  local glow = b.glowMin + (b.glowMax - b.glowMin) * eased
  local sweep = idle % b.sweepEvery - (c - 1) * b.sweepStep
  if sweep >= 0 and sweep < b.sweepLength then
    glow = glow + b.sweepPeak * math.sin(math.pi * sweep / b.sweepLength)
  end
  if flash > glow then glow = flash end
  return 0, 1, Clamp01(glow)
end

function SB:AnimateBrackets()
  local holder, rest = self.brackets, self.bracketRest
  if not holder or not rest or not self.bracketCorners then return end
  local b = SB.BRACKETS
  local t = (Client.Now() or 0) - (self.bracketStart or 0)
  local c
  for c = 1, 4 do
    local corner, quarter = self.bracketCorners[c], b.corners[c]
    local out, alpha, glow = self:BracketFrame(b, c, t, rest)
    -- Re-anchored only when the corner moves (a still one stays put).
    if corner.out ~= out or corner.rest ~= rest then
      corner.out, corner.rest = out, rest
      local x, y = quarter[6] * out, quarter[7] * out
      Client.PlaceMapDrawerObject(corner.art, quarter[5], holder, "CENTER", x, y)
      Client.PlaceMapDrawerObject(corner.glow, quarter[5], holder, "CENTER", x, y)
    end
    if corner.art then pcall(corner.art.SetAlpha, corner.art, alpha) end
    if corner.glow then pcall(corner.glow.SetAlpha, corner.glow, glow * alpha) end
  end
end

function SB:Layout()
  local spec, journal = SB.SPEC, Client.MOBILE_JOURNAL
  local W = self.W
  local unit = S(journal.FRAME_UNIT)
  local root = self.root
  At(self.header, 0, 0, W, journal.HEADER_HEIGHT)
  local e = SB.EMBLEM
  At(self.emblem, journal.EMBLEM_X, journal.EMBLEM_Y, e.box[1], e.box[2])
  At(self.emblemIcon, journal.EMBLEM_X + e.centre[1] - e.iconSize / 2,
    journal.EMBLEM_Y + e.centre[2] - e.iconSize / 2, e.iconSize, e.iconSize)
  Pin(self.title, "LEFT", root, "TOPLEFT", journal.TITLE_X, -journal.HEADER_HEIGHT / 2)
  At(self.close, W - journal.CLOSE_RIGHT - journal.CLOSE_WIDTH, journal.CLOSE_TOP,
    journal.CLOSE_WIDTH, journal.CLOSE_HEIGHT)
  self:LayoutLeft(spec, journal)
  self:LayoutRight(spec, journal)
end

function SB:UpdateScale()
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

function SB:TabButton(n)
  local tab = self.tabButtons[n]
  if tab or not self.left then return tab end
  tab = self:FacedButton("Tab" .. n, self.left, "Tab_Normal", "tab")
  if tab then
    tab.icon = Texture(tab, "ARTWORK")
    self.tabButtons[n] = tab
  end
  return tab
end

-- A tab name's first three characters (UTF-8) and a dot; up to three stay
-- whole.
function SB.ShortName(name)
  local count = 0
  local i
  for i = 1, string.len(name) do
    local byte = string.byte(name, i)
    if byte < 128 or byte >= 192 then
      count = count + 1
      if count > 3 then return string.sub(name, 1, i - 1) .. "." end
    end
  end
  return name
end

-- Whether equal tabs `width` wide cannot hold every icon and whole name.
function SB:TabsCrowded(tabs, width)
  local spec = SB.SPEC
  local n
  for n = 1, table.getn(tabs) do
    local tab = self:TabButton(n)
    local textLeft = width > 150 and spec.TAB_ICON_X + spec.TAB_ICON + 10 or 14
    -- Fit cuts a text wider than 0.94 of its limit.
    if tab and Fit(tab.label, tabs[n].name, spec.TAB_SIZE, 1000) > (width - textLeft - 12) * 0.94 then
      return true
    end
  end
  return false
end

-- The pet's family icon, else its portrait (the Character window's Pet tab).
-- Returns false when the tab has no icon.
function SB.SetTabIcon(texture, info)
  if type(info.icon) == "string" and info.icon ~= "" then
    SetIcon(texture, info.icon)
    return true
  end
  if info.key ~= "pet" or not texture then return false end
  -- SetIcon trims and remembers its path: both undone for the portrait.
  pcall(texture.SetTexCoord, texture, 0, 1, 0, 1)
  texture.uuiJournalPiece = nil
  if not Call("SetPortraitTexture", texture, "pet") then return false end
  Client.ShowObject(texture)
  return true
end

-- Equal tabs: icon and whole name, the name centred right of the icon. When
-- the names do not fit, many tabs are split over two rows; when they still do
-- not, every tab is its icon and a short name, centred as one.
function SB:DrawTabs(tabs)
  local spec, journal = SB.SPEC, Client.MOBILE_JOURNAL
  local count = table.getn(tabs)
  local left = journal.MARGIN + spec.TAB_INSET
  local width = self.leftWidth - spec.TAB_INSET * 2
  local gap = spec.TAB_GAP
  local tabWidth = count > 0 and (width - gap * (count - 1)) / count or width
  local crowded = self:TabsCrowded(tabs, tabWidth)
  local rows, perRow = 1, count
  if crowded and count > spec.TAB_ROW_MAX then
    rows, perRow = 2, math.ceil(count / 2)
    tabWidth = (width - gap * (perRow - 1)) / perRow
    crowded = self:TabsCrowded(tabs, tabWidth)
  end
  if crowded then
    gap = spec.TAB_TIGHT_GAP
    tabWidth = (width - gap * (perRow - 1)) / perRow
  end
  if rows ~= (self.tabRows or 1) then
    self.tabRows = rows
    self:LayoutLeft(spec, journal)
  end
  local n
  for n = 1, count do
    local tab = self:TabButton(n)
    if tab then
      local info = tabs[n]
      local selected = self.tab == info.key and (self.searchText == "" or info.key == "pet")
      local color = selected and Color("tabSelected") or Color("tab")
      tab.uuiSubject = info.key
      local row = math.floor((n - 1) / perRow)
      At(tab, left + (n - 1 - row * perRow) * (tabWidth + gap),
        spec.TAB_TOP + row * (spec.TAB_HEIGHT + spec.TAB_ROW_GAP), tabWidth, spec.TAB_HEIGHT)
      Client.SetMobileJournalSlicesFamily(tab.slices, selected and "Tab_Selected" or "Tab_Normal")
      Client.PlaceMobileJournalSlices(tab.slices, tab, S(spec.TAB_HEIGHT))
      local hasIcon = (crowded or tabWidth > 150) and SB.SetTabIcon(tab.icon, info)
      if hasIcon then
        Client.SetObjectSize(tab.icon, S(spec.TAB_ICON), S(spec.TAB_ICON))
      else
        Client.HideObject(tab.icon)
      end
      if crowded then
        local iconRoom = hasIcon and spec.TAB_ICON + spec.TAB_ICON_GAP or 0
        local room = tabWidth - spec.TAB_PAD * 2 - iconRoom
        local name = info.name
        if Fit(tab.label, name, spec.TAB_SHORT_SIZE, 1000) > room * 0.94 then name = SB.ShortName(name) end
        local textWidth = Fit(tab.label, name, spec.TAB_SHORT_SIZE, room, color)
        local x = (tabWidth - iconRoom - textWidth) / 2
        if hasIcon then Pin(tab.icon, "LEFT", tab, "LEFT", x, 0) end
        Pin(tab.label, "LEFT", tab, "LEFT", x + iconRoom, 2)
      else
        local textLeft = 14
        if hasIcon then
          Pin(tab.icon, "LEFT", tab, "LEFT", spec.TAB_ICON_X, 0)
          textLeft = spec.TAB_ICON_X + spec.TAB_ICON + 10
        end
        local textWidth = Fit(tab.label, info.name, spec.TAB_SIZE, tabWidth - textLeft - 12, color)
        -- Centred in the room right of the icon.
        Pin(tab.label, "LEFT", tab, "LEFT", textLeft + (tabWidth - textLeft - 12 - textWidth) / 2, 2)
      end
      Client.ShowObject(tab)
    end
  end
  n = count + 1
  while self.tabButtons[n] do
    Client.HideObject(self.tabButtons[n])
    n = n + 1
  end
end

function SB:DrawFilters()
  local spec = SB.SPEC
  local limit = spec.FILTER_WIDTH - spec.FILTER_TEXT_X - spec.ARROW_RIGHT - 30
  if self.filterButton then
    Fit(self.filterButton.label, L("MOBILE_SPELLBOOK_FILTER_" .. string.upper(self.filter)),
      spec.FILTER_SIZE, limit, self.filter == "all" and Color("tab") or Color("tabSelected"))
  end
  if self.rankButton then
    Fit(self.rankButton.label, L("MOBILE_SPELLBOOK_RANK_" .. string.upper(self.rank)),
      spec.FILTER_SIZE, limit, self.rank == "all" and Color("tab") or Color("tabSelected"))
  end
  if self.searchHint then
    Fit(self.searchHint, L("MOBILE_SPELLBOOK_SEARCH_HINT"), Client.MOBILE_JOURNAL.SEARCH_TEXT_SIZE,
      self.searchWidth - 80, Color("muted"))
    Show(self.searchHint, self.searchText == "")
  end
end

-- The thumb spans the visible share of `list`, at its pixel offset. `x`,
-- `top`, `bottom` in design units of the window whose scale is `s`; shared
-- with mobile/trainer.lua.
function SB.LayScrollbar(bar, list, root, s, x, top, bottom)
  local journal = Client.MOBILE_JOURNAL
  local function At(object, ax, ay, width, height)
    if not object then return end
    Client.PlaceMapDrawerObject(object, "TOPLEFT", root, "TOPLEFT", ax * s, -ay * s)
    Client.SetObjectSize(object, width * s, height * s)
  end
  local width = journal.SCROLL_WIDTH
  local centre = x + width / 2
  local hit = journal.SCROLL_ARROW_HIT
  local arrowHeight = journal.SCROLL_ARROW_HEIGHT
  local offset, max = list.offset, list.max
  local arrows = { { bar.up, top, offset > 0.5 }, { bar.down, bottom - arrowHeight, offset < max - 0.5 } }
  local n
  for n = 1, 2 do
    local button = arrows[n][1]
    if button then
      At(button, centre - hit / 2, arrows[n][2] + arrowHeight / 2 - hit / 2, hit, hit)
      Client.PlaceMapDrawerObject(button.art, "CENTER", button, "CENTER", 0, 0)
      Client.SetObjectSize(button.art, journal.SCROLL_ARROW_WIDTH * s, arrowHeight * s)
      Paint(button.art, { 1, 1, 1, arrows[n][3] and 1 or journal.SCROLL_ARROW_DIM })
    end
  end
  local trackTop = top + arrowHeight + journal.SCROLL_ARROW_GAP
  local trackBottom = bottom - arrowHeight - journal.SCROLL_ARROW_GAP
  local trackLength = trackBottom - trackTop
  local cap = journal.SCROLL_CAP
  At(bar.trackTop, x, trackTop, width, cap)
  At(bar.track, x, trackTop + cap, width, trackLength - cap * 2)
  At(bar.trackBottom, x, trackBottom - cap, width, cap)
  local parts = { bar.thumbTop, bar.thumb, bar.thumbBottom }
  for n = 1, 3 do Show(parts[n], max > 0) end
  if max <= 0 then return end
  local length = trackLength * list.view / list.content
  if length < journal.SCROLL_THUMB_MIN then length = journal.SCROLL_THUMB_MIN end
  local thumbTop = trackTop + (trackLength - length) * offset / max
  local bottomCap = journal.SCROLL_THUMB_BOTTOM
  At(bar.thumbTop, x, thumbTop, width, journal.SCROLL_THUMB_TOP)
  At(bar.thumb, x, thumbTop + journal.SCROLL_THUMB_TOP, width,
    length - journal.SCROLL_THUMB_TOP - bottomCap + journal.SCROLL_THUMB_FADE)
  At(bar.thumbBottom, x, thumbTop + length - bottomCap, width, bottomCap)
end

function SB:DrawScrollbar()
  SB.LayScrollbar(self.bar, self.list, self.root, self.s or 1, self.scrollX, self.gridTop, self.gridBottom)
end

function SB:DrawGrid(spells)
  local spec = SB.SPEC
  local total = table.getn(spells)
  local items = {}
  local n
  for n = 1, total do
    local row = math.floor((n - 1) / spec.COLUMNS)
    items[n] = { kind = "tile", top = row * (self.tileHeight + spec.TILE_GAP_Y),
      height = self.tileHeight, column = (n - 1) % spec.COLUMNS, spell = spells[n] }
  end
  self.list:Set(items)
  if total == 0 then
    Wrap(self.emptyList, L("MOBILE_SPELLBOOK_EMPTY"), spec.EMPTY_SIZE, self.leftWidth - 80, Color("muted"))
    Client.ShowObject(self.emptyList)
  else
    Client.HideObject(self.emptyList)
  end
  self:DrawScrollbar()
end

function SB:DrawTile(tile, item)
  local spec = SB.SPEC
  local spell = item.spell
  if tile.laid ~= self.tileLayout then self:LayTile(tile) end
  At(tile, item.column * (self.tileWidth + spec.TILE_GAP_X), item.top, nil, nil, self.list.body)
  local selected = self.selected and self.selected.index == spell.index
  Client.SetMobileJournalSlicesFamily(tile.slices, selected and "Row_Selected" or "Row_Normal")
  Client.PlaceMobileJournalSlices(tile.slices, tile, S(self.tileHeight))
  SetIcon(tile.framed.icon, spell.icon)
  Paint(tile.framed.icon, spell.passive and { 0.75, 0.75, 0.75 } or { 1, 1, 1 })
  local limit = self.tileWidth - tile.textX - 14
  Fit(tile.name, spell.name, spec.TILE_NAME_SIZE, limit,
    selected and Color("tabSelected") or Color("cream"))
  local rank = spell.passive and L("MOBILE_SPELLBOOK_PASSIVE") or spell.rank
  Fit(tile.rank, rank, spec.TILE_RANK_SIZE, limit, Color("muted"))
  Show(tile.rank, rank ~= "")
  self:ShowBarGlow(tile, spell.missing)
  tile.uuiSubject = spell
end

function SB:StatRow(n)
  local row = self.statRows[n]
  if row then return row end
  row = { icon = Texture(self.cardText, "ARTWORK"), label = Label(self.cardText) }
  self.statRows[n] = row
  return row
end

local function SetStatIcon(texture, kind)
  if kind == "mana" then
    pcall(texture.SetTexture, texture, SB.ART.statMana)
    pcall(texture.SetTexCoord, texture, 0, 1, 0, 1)
    texture.uuiJournalPiece = nil
  elseif kind == "cast" then
    pcall(texture.SetTexture, texture, SB.ART.statCast)
    pcall(texture.SetTexCoord, texture, 0, 1, 0, 1)
    texture.uuiJournalPiece = nil
  elseif kind == "range" then
    Client.SetMobileJournalArt(texture, "Objective_Target")
  else
    return false
  end
  return true
end

-- One icon row per stat. Beside the name and rank behind a divider when
-- they fit there (the mock-up), else under them. Returns the stats' bottom
-- in card design units; with no stats, the rank's.
function SB:DrawStats(stats, textX, limit, spell, rank)
  local spec = SB.SPEC
  local count = stats and table.getn(stats) or 0
  if count > spec.STAT_MAX then count = spec.STAT_MAX end
  local n = count + 1
  while self.statRows[n] do
    Client.HideObject(self.statRows[n].icon)
    Client.HideObject(self.statRows[n].label)
    n = n + 1
  end
  if count == 0 then
    Client.HideObject(self.statDivider)
    return spec.ICON_Y + 88
  end
  local textLeft = spec.STAT_ICON + spec.STAT_ICON_GAP
  local widest = 0
  for n = 1, count do
    local row = self:StatRow(n)
    local width = Fit(row.label, stats[n].text, spec.STAT_SIZE, limit, Color("cream"))
    if width > widest then widest = width end
  end
  local column = textLeft + widest
  -- The name and rank are refitted to the room the column leaves.
  local nameRoom = limit - column - spec.STAT_GAP * 2
  local beside = nameRoom >= spec.STAT_NAME_MIN
  local x, top
  if beside then
    local nameWidth = Fit(self.detailName, spell.name, spec.NAME_SIZE, nameRoom, Color("heading"))
    local rankWidth = Fit(self.detailRank, rank, spec.RANK_SIZE, nameRoom, Color("heading"))
    local divider = textX + math.max(nameWidth, rankWidth) + spec.STAT_GAP
    top = spec.ICON_Y + (spec.ICON - count * spec.STAT_LINE) / 2
    if top < spec.ICON_Y - 4 then top = spec.ICON_Y - 4 end
    local cut = SB.SEPARATOR
    local width = spec.STAT_SEPARATOR * (cut[2] - cut[1]) / (cut[4] - cut[3])
    At(self.statDivider, divider - width / 2, top - spec.STAT_SEPARATOR_PAD,
      math.max(width, 3), count * spec.STAT_LINE + spec.STAT_SEPARATOR_PAD * 2, self.cardText)
    Client.ShowObject(self.statDivider)
    x = divider + spec.STAT_GAP
  else
    Client.HideObject(self.statDivider)
    x, top = textX, spec.ICON_Y + 88
  end
  for n = 1, count do
    local row = self.statRows[n]
    local centre = top + (n - 0.5) * spec.STAT_LINE
    if SetStatIcon(row.icon, stats[n].kind) then
      Pin(row.icon, "CENTER", self.cardText, "TOPLEFT", x + spec.STAT_ICON / 2, -centre)
      Client.SetObjectSize(row.icon, S(spec.STAT_ICON), S(spec.STAT_ICON))
      Client.ShowObject(row.icon)
    else
      Client.HideObject(row.icon)
    end
    Pin(row.label, "LEFT", self.cardText, "TOPLEFT", x + textLeft, -centre)
    Client.ShowObject(row.label)
  end
  return top + count * spec.STAT_LINE
end

-- None while the whole description fits.
function SB:DrawBodyThumb()
  local page, thumb = self.bodyPage, self.bodyThumb
  if not page or not thumb then return end
  Show(thumb, page.max > 0)
  if page.max <= 0 then return end
  local spec = SB.SPEC
  local length = math.max(spec.BODY_THUMB_MIN, page.view * page.view / page.content)
  At(thumb, self.bodyThumbX, self.bodyTop + (page.view - length) * page.offset / page.max,
    spec.BODY_THUMB, length, self.cardText)
end

function SB:DrawCard(spell)
  local spec = SB.SPEC
  local framed = self.detailIcon
  local parts = { framed.icon, framed.border, self.detailName, self.detailRank, self.detailRule, self.detailRuleRight, self.detailBody }
  local n
  for n = 1, table.getn(parts) do Show(parts[n], spell ~= nil) end
  if not spell then
    Client.HideObject(self.bodyPage.frame)
    Client.HideObject(self.bodyThumb)
    self:DrawStats(nil)
    Fit(self.emptyDetail, L("MOBILE_SPELLBOOK_NO_SELECTION"), spec.EMPTY_SIZE, self.innerWidth - 40, Color("muted"))
    Client.ShowObject(self.emptyDetail)
    return
  end
  Client.HideObject(self.emptyDetail)
  local key = spell.book .. ":" .. spell.index .. ":" .. spell.name
  if not self.detail or self.detailKey ~= key then
    self.detail = SB.ReadDetail(spell)
    self.detailKey = key
  end
  local detail = self.detail
  SetIcon(framed.icon, spell.icon)
  local textX = self.detailTextX
  local limit = self.innerWidth - textX - 30
  Fit(self.detailName, spell.name, spec.NAME_SIZE, limit, Color("heading"))
  local rank = spell.passive and L("MOBILE_SPELLBOOK_PASSIVE") or spell.rank
  Fit(self.detailRank, rank, spec.RANK_SIZE, limit, Color("heading"))
  Show(self.detailRank, rank ~= "")

  local statBottom = self:DrawStats(detail.stats, textX, limit, spell, rank)

  -- Description under the icon and stats, behind the quest journal's
  -- divider, smaller when it would overflow, scrolling when it still does.
  local width = self.innerWidth - spec.ICON_X * 2
  local ruleTop = math.max(spec.ICON_Y + spec.ICON, statBottom) + spec.DETAIL_RULE_GAP
  local top = ruleTop + spec.DETAIL_RULE + spec.DETAIL_RULE_GAP
  At(self.detailRule, spec.ICON_X, ruleTop, width / 2, spec.DETAIL_RULE, self.cardText)
  At(self.detailRuleRight, spec.ICON_X + width / 2, ruleTop, width / 2, spec.DETAIL_RULE, self.cardText)
  local size = spec.BODY_SIZE
  local room = spec.CARD_HEIGHT - top - spec.BODY_BOTTOM
  local text = detail.text or ""
  self.bodyTop, self.bodyThumbX = top, spec.ICON_X + width + spec.BODY_THUMB_GAP
  self.bodyPage:Lay(spec.ICON_X, top, width, room)
  At(self.detailBody, 0, 0, nil, nil, self.bodyPage.body)
  local height = Wrap(self.detailBody, text, size, width, Color("cream"))
  while height > room and size > spec.BODY_MIN_SIZE do
    size = size - 2
    height = Wrap(self.detailBody, text, size, width, Color("cream"))
  end
  Show(self.detailBody, text ~= "")
  Show(self.detailRule, text ~= "")
  Show(self.detailRuleRight, text ~= "")
  Show(self.bodyPage.frame, text ~= "")
  -- Another spell starts at the top; a redraw of the same one keeps its place.
  if key ~= self.bodyKey then
    self.bodyKey = key
    self.bodyPage:Reset()
  end
  self.bodyPage:Set({}, 1, text ~= "" and height + spec.BODY_PAD or 0)
  self:DrawBodyThumb()
end

-- Free mode is Edit Mode's (mobile/hudarc.lua).
function SB.FreeMode()
  local hud = M.hudArc
  return hud and type(hud.Free) == "function" and hud.Free() and true or false
end

-- Centred in the arc's place: Open Edit Mode, or Back to Edit Mode while a
-- slot picked there is being filled.
function SB:DrawEditButton(free)
  local button, rect = self.editButton, self.arcRect
  if not button then return end
  Show(button, free and rect ~= nil)
  if not free or not rect then return end
  local spec = SB.SPEC
  local width = math.min(spec.EDIT_WIDTH, rect[3])
  At(button, rect[1] + (rect[3] - width) / 2, rect[2] + (rect[4] - spec.EDIT_HEIGHT) / 2,
    width, spec.EDIT_HEIGHT, self.assign)
  Client.PlaceMobileJournalSlices(button.slices, button, S(spec.EDIT_HEIGHT))
  Fit(button.label, L(self.pick and "MOBILE_SPELLBOOK_BACK_EDIT" or "MOBILE_SPELLBOOK_OPEN_EDIT"),
    spec.EDIT_SIZE, width - 40, Color("cream"))
  Pin(button.label, "CENTER", button, "CENTER", 0, 2)
end

-- The Pet tab's lower section: the selected spell's autocast, in place of the
-- bar picker. Its one button is Assign's, centred; DrawAssign puts it back.
function SB:DrawAutocast(spell)
  local spec = SB.SPEC
  local width = self.innerWidth - spec.ASSIGN_X * 2
  local hidden = { self.pageText, self.clearButton, self.arcPanel, self.editButton, self.brackets }
  local n
  for n = 1, 5 do
    if hidden[n] then Client.HideObject(hidden[n]) end
  end
  for n = 1, SB.PAGES do
    if self.pageButtons[n] then Client.HideObject(self.pageButtons[n]) end
  end
  self.bracketKey = nil
  local slot, can, on
  if spell and not spell.passive then slot, can, on = SB.Autocast(spell) end
  Fit(self.assignTitle, L("MOBILE_SPELLBOOK_AUTOCAST_TITLE"), spec.ASSIGN_TITLE_SIZE, width, Color("heading"))
  At(self.slotText, spec.ASSIGN_X, spec.PAGE_Y, nil, nil, self.assign)
  Show(self.slotText, can)
  if can then
    Fit(self.slotText, L(on and "MOBILE_SPELLBOOK_AUTOCAST_ON" or "MOBILE_SPELLBOOK_AUTOCAST_OFF"),
      spec.SLOT_SIZE, width, on and Color("tabSelected") or Color("cream"))
  end
  At(self.hintText, spec.ASSIGN_X, can and spec.PAGE_Y + 42 or spec.PAGE_Y, nil, nil, self.assign)
  local hint = "MOBILE_SPELLBOOK_AUTOCAST_NONE"
  if can then
    hint = "MOBILE_SPELLBOOK_AUTOCAST_HINT"
  elseif spell and not spell.passive and not slot then
    hint = "MOBILE_SPELLBOOK_AUTOCAST_OFF_BAR"
  end
  Wrap(self.hintText, L(hint), spec.HINT_SIZE, width, Color("muted"))
  Show(self.assignButton, can)
  if not can then return end
  At(self.assignButton, self.actionX + (self.innerWidth - self.actionWidth) / 2, self.buttonsTop,
    self.actionWidth, spec.ACTION_HEIGHT)
  Fit(self.assignButton.label, L(on and "MOBILE_SPELLBOOK_AUTOCAST_DISABLE" or "MOBILE_SPELLBOOK_AUTOCAST_ENABLE"),
    spec.ACTION_SIZE, self.actionWidth - 60, Color("dark"))
  Paint(self.assignButton.slices.L, { 1, 1, 1 })
  Paint(self.assignButton.slices.M, { 1, 1, 1 })
  Paint(self.assignButton.slices.R, { 1, 1, 1 })
end

function SB:DrawAssign(spell)
  -- A controller has a section of its own (spellbookpad.lua).
  if self.PadMode then
    if self:PadMode() then
      self:DrawPad(spell)
      return
    end
    self:HidePad()
  end
  if self.tab == "pet" then
    self:DrawAutocast(spell)
    return
  end
  local spec = SB.SPEC
  At(self.assignButton, self.actionX, self.buttonsTop, self.actionWidth, spec.ACTION_HEIGHT)
  Fit(self.assignTitle, L("MOBILE_SPELLBOOK_ASSIGN_TITLE"), spec.ASSIGN_TITLE_SIZE, self.leftColumn, Color("heading"))
  Fit(self.pageText, L("MOBILE_SPELLBOOK_SPELL_PAGE"), spec.PAGE_LABEL_SIZE, 240, Color("cream"))
  -- Free mode: no arc; a slot is chosen from Edit Mode, which opens the book
  -- for that slot or extra button (self.pick). Without one, only the way
  -- there is shown. An extra button (hudpins.lua) has one action slot of its
  -- own: no page to pick, and it is picked with the fan too.
  local free = SB.FreeMode()
  local pick = self.pick
  if pick and pick.slot and not free then self.pick, pick = nil, nil end
  local noArc = free or pick ~= nil
  local browse = free and not pick
  -- A swipe slot (swipeslots.lua) is one spell of its own: no page either.
  local fixed = pick and (pick.action or pick.swipe)
  if pick and pick.slot then self.slot = pick.slot end
  Show(self.pageText, not browse and not fixed)
  Show(self.slotText, not browse)
  Show(self.assignButton, not browse)
  Show(self.clearButton, not browse)
  local n
  for n = 1, SB.PAGES do
    local button = self.pageButtons[n]
    if button then
      Show(button, not browse and not fixed)
      local selected = self.actionPage == n
      pcall(button.art.SetTexture, button.art, selected and SB.ART.pageSelected or SB.ART.page)
      Fit(button.label, tostring(n), spec.PAGE_SIZE, self.pageButtonSize or spec.PAGE_BUTTON, SB.PAGE_DIGIT)
    end
  end
  -- Page 1's 9 and 10 are addon buttons on the HUD (hudextra.lua).
  local last = 10
  if self.slot > last then self.slot = 1 end
  for n = 1, 10 do
    local button = self.slots[n]
    if button then
      if n <= last and not noArc then
        self:SetRoundIcon(button, SB.ActionIcon(SB.ActionSlot(self.actionPage, n)))
        Client.ShowObject(button)
      else
        Client.HideObject(button)
      end
    end
  end
  Show(self.arcPanel, not noArc)
  if noArc then
    if self.brackets then Client.HideObject(self.brackets) end
    self.bracketKey = nil
  else
    self:PlaceBrackets()
  end
  -- A swipe slot was opened from the HUD, not Edit Mode: no way back there.
  self:DrawEditButton(noArc and not (pick and pick.swipe))
  local hint = "MOBILE_SPELLBOOK_HINT"
  if browse then hint = "MOBILE_SPELLBOOK_FREE_HINT"
  elseif pick then hint = "MOBILE_SPELLBOOK_PICK_HINT" end
  -- With no page row, the slot line and hint move up into its place.
  local slotY = fixed and spec.PAGE_Y or spec.SLOT_Y
  At(self.slotText, spec.ASSIGN_X, slotY, nil, nil, self.assign)
  At(self.hintText, spec.ASSIGN_X, browse and spec.PAGE_Y or slotY + 42, nil, nil, self.assign)
  Wrap(self.hintText, L(hint), spec.HINT_SIZE, self.leftColumn, Color("muted"))
  if browse then return end
  local action = self:CurrentAction()
  local slotLine
  local filled   -- something to clear (SB:ClearSlot)
  if pick and pick.swipe then
    local name = pick.swipe.get()
    filled = name ~= nil
    slotLine = name and L("MOBILE_SPELLBOOK_NAMED_FILLED", pick.label or "", name)
      or L("MOBILE_SPELLBOOK_NAMED_EMPTY", pick.label or "")
  elseif fixed then
    local name = SB.ActionIcon(action) and SB.ActionName(action)
    slotLine = name and L("MOBILE_SPELLBOOK_NAMED_FILLED", pick.label or "", name)
      or L("MOBILE_SPELLBOOK_NAMED_EMPTY", pick.label or "")
  elseif SB.ActionIcon(action) == nil then
    slotLine = L("MOBILE_SPELLBOOK_SLOT_EMPTY", self.slot)
  else
    local name = SB.ActionName(action)
    slotLine = name and L("MOBILE_SPELLBOOK_SLOT_FILLED", self.slot, name) or L("MOBILE_SPELLBOOK_SLOT", self.slot)
  end
  Fit(self.slotText, slotLine, spec.SLOT_SIZE, self.leftColumn, Color("cream"))
  if not (pick and pick.swipe) then filled = SB.ActionIcon(action) ~= nil end

  local canAssign = spell ~= nil and not spell.passive
  -- A disabled gold button keeps the dark text; only the face dims (user request).
  Fit(self.assignButton.label, L("MOBILE_SPELLBOOK_ASSIGN"), spec.ACTION_SIZE, self.actionWidth - 60,
    Color("dark"))
  local gold = canAssign and { 1, 1, 1 } or { 0.55, 0.55, 0.55 }
  Paint(self.assignButton.slices.L, gold)
  Paint(self.assignButton.slices.M, gold)
  Paint(self.assignButton.slices.R, gold)
  Fit(self.clearButton.label, L("MOBILE_SPELLBOOK_CLEAR"), spec.ACTION_SIZE, self.actionWidth - 60,
    filled and Color("cream") or Color("muted"))
end

function SB:Refresh()
  if not self.shown or not self.root then return end
  self.refreshedAt = Client.Now() or 0
  self.dirty = false
  self:UpdateScale()
  Fit(self.title, L("MOBILE_SPELLBOOK_TITLE"), Client.MOBILE_JOURNAL.TITLE_SIZE, 640, Color("cream"))
  local tabs = SB.ReadTabs()
  local valid = false
  local n
  for n = 1, table.getn(tabs) do
    if tabs[n].key == self.tab then valid = true end
  end
  -- First open: the first class tab (tab 1 is General).
  if not valid then self.tab = tabs[2] and tabs[2].key or (tabs[1] and tabs[1].key) end
  local spells = self:Spells(tabs)
  -- The Pet tab and the player's tabs are two books: no selection crosses.
  local book = self.tab == "pet" and SB.PetBook() or SB.BookType()
  if self.selected and self.selected.book ~= book then self.selected = nil end
  if self.selected then
    local still = SB.ReadSpell(self.selected.index, book)
    if not still or still.name ~= self.selected.name then self.selected = nil else self.selected = still end
  end
  if not self.selected and spells[1] then self.selected = spells[1] end
  self:DrawTabs(tabs)
  self:DrawFilters()
  self:DrawGrid(spells)
  self:DrawCard(self.selected)
  self:DrawAssign(self.selected)
end

-- Actions ----------------------------------------------------------------------------

local function Cycle(list, value)
  local n
  for n = 1, table.getn(list) do
    if list[n] == value then return list[n % table.getn(list) + 1] end
  end
  return list[1]
end

-- The action slot Assign and Clear Slot work on: an extra button's own
-- (hudpins.lua), else the selected slot on the selected page.
function SB:CurrentAction()
  if self.pick and self.pick.action then return self.pick.action end
  return SB.ActionSlot(self.actionPage, self.slot)
end

-- PlaceAction puts the slot's old action on the cursor; ClearCursor drops it.
function SB:Assign()
  local spell = self.selected
  if not spell or spell.passive then return end
  -- On the Pet tab the button turns autocast over.
  if spell.book == SB.PetBook() then
    local slot, can = SB.Autocast(spell)
    if slot and can then Call("TogglePetAutocast", slot) end
    return
  end
  if self.pick and self.pick.swipe then
    self.pick.swipe.set(spell.name)
    self.assigns = self.assigns + 1
    return
  end
  local action = self:CurrentAction()
  Call("ClearCursor")
  Call("PickupSpell", spell.index, SB.BookType())
  Call("PlaceAction", action)
  Call("ClearCursor")
  self.assigns = self.assigns + 1
end

function SB:ClearSlot()
  if self.pick and self.pick.swipe then
    self.pick.swipe.set(nil)
    return
  end
  local action = self:CurrentAction()
  if not SB.ActionIcon(action) then return end
  Call("ClearCursor")
  Call("PickupAction", action)
  Call("ClearCursor")
end

function SB:OnTap(button)
  local action = button and button.uuiAction
  if not action or not self.shown then return end
  local subject = button.uuiSubject
  if self.PadTap and self:PadTap(action, subject) then return end
  if action == "close" then
    self:Close()
    return
  elseif action == "tab" then
    self.tab = subject
    self.padPicked = nil
    self.list:Reset()
    if self.searchText ~= "" and self.searchBox then
      Client.ResetMobileJournalSearch(self.searchBox)
      self.searchText = ""
    end
  elseif action == "filter" then
    self.filter = Cycle(SB.FILTERS, self.filter)
    self.list:Reset()
  elseif action == "rank" then
    self.rank = Cycle(SB.RANKS, self.rank)
    self.list:Reset()
  elseif action == "prev" or action == "next" then
    local step = self.tileHeight + SB.SPEC.TILE_GAP_Y
    self.list:Glide(action == "prev" and -step or step)
    return
  elseif action == "spell" then
    if self.list:TapBlocked() then return end
    self.selected = subject
    -- With the pad, LB / RB now step this spell's pages (spellbookpad.lua).
    self.padPicked = self.padShown and subject.index or nil
  elseif action == "page" then
    self.actionPage = subject
  elseif action == "slot" then
    self.slot = subject
  elseif action == "assign" then
    self:Assign()
    -- A slot picked in Edit Mode is done: back there.
    if self.pick then
      self:Close()
      return
    end
  elseif action == "edit" then
    self:Close()
    SB.OpenEditMode()
    return
  elseif action == "clear" then
    self:ClearSlot()
  end
  self.dirty = true
  self:Refresh()
end

-- Open and close ---------------------------------------------------------------------

function SB:EnsureBuilt()
  if self.built then return true end
  if self.buildFailed then return false end
  local ok, built = pcall(self.Build, self)
  if not ok or not built then
    self.buildFailed = true
    if self.root then Client.HideObject(self.root) end
    return false
  end
  self.built = true
  return true
end

function SB:Open()
  if not self:EnsureBuilt() then return false end
  self.opens = self.opens + 1
  if not self.shown then
    self.shown = true
    Client.ShowObject(self.root)
    Client.RaiseMobileJournal(self.root)
    self.bracketKey = nil
    self.list.scroller:Stop()
  end
  local ok = pcall(self.Refresh, self)
  if not ok then self.errors = (self.errors or 0) + 1 end
  return true
end

function SB:Close()
  if not self.shown then return end
  self.shown = false
  self.padPicked = nil
  if self.searchBox then Client.ResetMobileJournalSearch(self.searchBox) end
  self.searchText = ""
  Client.HideObject(self.root)
  -- Opened from Edit Mode for one button: closing goes back there, that
  -- button's anchor selected again.
  local back = self.pick
  self.pick = nil
  if back and not back.swipe then SB.OpenEditMode(back.mover) end
end

function SB.OpenEditMode(mover)
  local U = UnrealUI
  if not U then return end
  if type(U.IsUnlocked) == "function" and not U.IsUnlocked() and
     type(U.UnlockUI) == "function" then
    pcall(U.UnlockUI)
  end
  if mover and type(U.SelectMover) == "function" then pcall(U.SelectMover, mover) end
end

-- From Edit Mode (hudarc.lua arc.Pick): the book for one button, as
-- { slot = HUD slot 1-10, mover } or { action = action slot, label, mover }
-- (an extra button, hudpins.lua). Assign or closing returns to Edit Mode.
-- Or { swipe = { get(), set(name) }, label }: one swipe slot of a HUD button
-- (swipeslots.lua), a spell name of its own; closing goes back to the game.
function SB:Pick(spec)
  if type(spec) ~= "table" then return false end
  local slot, action = tonumber(spec.slot), tonumber(spec.action)
  local swipe = type(spec.swipe) == "table" and spec.swipe or nil
  if swipe then slot, action = nil, nil end
  if not swipe and not action and (not slot or slot < 1 or slot > 10) then return false end
  self.pick = { slot = not action and slot or nil, action = action,
    label = spec.label, mover = spec.mover, swipe = swipe }
  if slot and not action then
    self.slot = slot
    -- The HUD's page (kept by "Tap to keep spell page", pagebuttons.lua):
    -- the slot picked is on that page, not on the book's last one.
    local page = tonumber(CURRENT_ACTIONBAR_PAGE)
    if page and page >= 1 and page <= SB.PAGES then self.actionPage = math.floor(page) end
  end
  if self.shown then
    self.dirty = true
    pcall(self.Refresh, self)
    return true
  end
  if self:Open() then return true end
  self.pick = nil
  return false
end

-- True when the fullscreen book handled it; false leaves the native one.
function SB.Toggle()
  if SB.shown then
    SB:Close()
    return true
  end
  return SB:Open()
end

function SB:Tick()
  if not self.shown then return end
  if self.searchBox then
    local text = Client.GetMobileJournalSearchText(self.searchBox)
    if text ~= self.searchText then
      self.searchText = text
      self.list:Reset()
      self.dirty = true
    end
  end
  if self.PadMode and self:PadMode() ~= (self.padShown or false) then self.dirty = true end
  local now = Client.Now() or 0
  if self.dirty or now - (self.refreshedAt or 0) >= 1 then
    self:Refresh()
  end
end

SB.ticker = CreateFrame("Frame")
SB.ticker:RegisterEvent("SPELLS_CHANGED")
SB.ticker:RegisterEvent("LEARNED_SPELL_IN_TAB")
SB.ticker:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
SB.ticker:SetScript("OnEvent", function()
  SB.detail = nil
  SB.dirty = true
  SB.bars.dirty = true
end)
SB.ticker:SetScript("OnUpdate", function()
  if not SB.shown then return end
  local now = Client.Now() or 0
  if SB.built and SB.tileHeight then
    local touchOk = pcall(SB.list.Step, SB.list)
    local bodyOk = pcall(SB.bodyPage.Step, SB.bodyPage)
    if not touchOk or not bodyOk then SB.errors = (SB.errors or 0) + 1 end
  end
  if now - (SB.ticker.last or 0) < REFRESH_INTERVAL then return end
  SB.ticker.last = now
  local ok = pcall(SB.Tick, SB)
  if not ok then SB.errors = (SB.errors or 0) + 1 end
end)

function SB:GetReport()
  return {
    built = self.built and true or false,
    buildFailed = self.buildFailed and true or false,
    shown = self.shown and true or false,
    tab = self.tab, filter = self.filter, rank = self.rank,
    listOffset = self.list and self.list.offset, actionPage = self.actionPage, slot = self.slot,
    selected = self.selected and self.selected.name or nil,
    opens = self.opens, assigns = self.assigns, errors = self.errors or 0,
    locked = Locked(),
  }
end
