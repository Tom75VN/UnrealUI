-- unrealUI :: mobile/talents.lua
--
-- Mobile client: a fullscreen Talents window in the quest journal's frame,
-- opened by the micro bar's Talents button (quickmicrobar.lua) and by
-- ToggleTalentFrame. It replaces the client's own three-tree window, whose
-- tree art is stretched to its panels (user report 2026-12-02).
--
-- The trees are the desktop `modern-wow` ones (modules/talentsmodernwow.lua):
-- the tree-coloured parchment header with the gold icon frame, spent-points
-- ring and role icons, the theme's branch and arrow sheets, slot and rank
-- badge. Their tokens live in core/media.lua, which does not load here, so
-- the numbers below are copies of M.modernWow.talents and M.talentTree: keep
-- them in step. The tree art keeps its aspect and covers its panel (cropped,
-- never stretched).
--
-- Build Advisor: the desktop advisor's data (Database/talent_advisor.lua,
-- shared) and rules (modules/talentadvisor.lua RefreshHighlights), with its
-- three marks: marching ants on a talent the build still wants, the spell
-- alert on the one to learn now, a pulsing red rim on a rank outside the
-- build. Its choices sit in a side panel opened from the header button: the
-- Quick Menu's frame and parts (mobile/quickactions.lua), sliding in from the
-- right with its easing. Closed on every open; "Show advice" turns the marks
-- off (UnrealUIMobileDB.talents.off).
--
-- A tap reads a talent (tooltip), a second tap on it learns a rank, as the
-- client's own window does. GameTooltip:SetTalent and LearnTalent are the
-- desktop path's calls, not yet runtime-verified on mobile.
--
-- Controller (windowpad.lua): the focused talent is read as by a first tap, so
-- A learns it; B closes, X opens and closes the advisor. Open, the advisor
-- keeps the focus and B closes it.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local QJ = M.questJournal
if not QJ or not QJ.Client then return end

local TL = {
  Client = QJ.Client,
  NAME = "UnrealUIMobileTalents",
  REFRESH_INTERVAL = 0.25,
  built = false,
  shown = false,
  panels = {},
  opens = 0,
  learns = 0,
  errors = 0,
}
M.talents = TL

local TEXTURES = "Interface\\AddOns\\unrealUI\\media\\Textures\\"
local MW = TEXTURES .. "modern-wow\\"

TL.ART = {
  emblem = TEXTURES .. "Mobile\\spellbook-header-emblem",
  microIcons = TEXTURES .. "Mobile\\micro-icons",
  iconBorder = MW .. "ui\\golden-square-border",
  parts = MW .. "ui\\talents\\talent-frame-parts",
  roleIcons = MW .. "ui\\talents\\role-icons",
  branches = MW .. "ui\\talents\\talent-branches",
  arrows = MW .. "ui\\talents\\talent-arrows",
  ring = MW .. "ui\\frame\\portrait-ring",
  disc = MW .. "unitframes\\unit-frame-portrait-background",
  ants = MW .. "ui\\icon-alert-ants",
  alertStart = MW .. "ui\\spell-alert-start",
  alertLoop = MW .. "ui\\spell-alert-loop",
  wrong = MW .. "ui\\talents\\icon-alert",
  slot = "Interface\\Buttons\\UI-EmptySlot-White",
  rankBorder = "Interface\\TalentFrame\\TalentFrame-RankBorder",
  highlight = "Interface\\Buttons\\ButtonHilight-Square",
  backgroundBase = "Interface\\TalentFrame\\",
}

-- Design units (Client.MOBILE_JOURNAL: 941-high screen).
TL.SPEC = {
  ADVISOR_BUTTON_WIDTH = 300, ADVISOR_BUTTON_HEIGHT = 72, ADVISOR_BUTTON_TOP = 14,
  ADVISOR_BUTTON_GAP = 22, ADVISOR_BUTTON_SIZE = 29,
  PAD_GLYPH = 66, -- controller glyph on Close and the advisor button
  STATUS_GAP = 48, STATUS_Y = 36, STATUS_SIZE = 30, HINT_Y = 72, HINT_SIZE = 23,
  TREE_GAP = 10, PANEL_PAD = 8,
  -- Header band: desktop's 33-unit header at HEADER_HEIGHT; every header
  -- number below is desktop's, multiplied by HEADER_HEIGHT / 33.
  HEADER_HEIGHT = 68, NAME_SIZE = 13.5, POINTS_SIZE = 10.5,
  -- Grid: the desktop 46 pitch and 30-unit button; GRID_MARGIN is the room
  -- around the grid inside the art, in pitches.
  BUTTON_SHARE = 30 / 46, GRID_MARGIN = 0.42, GRID_TOP_SHARE = 0.4,
  RANK_SIZE = 0.36,
  ADVISOR_WIDTH = 500, ADVISOR_GUTTER = 10,
  ADV_PAD = 26, ADV_TITLE_Y = 30, ADV_TITLE_SIZE = 38, ADV_RULE_GAP = 12, ADV_RULE_HEIGHT = 7,
  ADV_TOGGLE_HEIGHT = 50, ADV_TOGGLE_SIZE = 25, ADV_PILL_WIDTH = 66, ADV_PILL_HEIGHT = 33,
  ADV_PILL_SIZE = 17,
  ADV_CHOICE_HEIGHT = 58, ADV_CHOICE_GAP = 10, ADV_CHOICE_SIZE = 24, ADV_SECTION_GAP = 16,
  ADV_ROW_HEIGHT = 70, ADV_ROW_GAP = 8, ADV_ROW_TEXT_X = 22, ADV_ROW_SIZE = 24, ADV_ROWS = 6,
  ADV_ROW_SPLIT_GAP = 14,
  ADV_TEXT_SIZE = 23, ADV_STATUS_SIZE = 27, ADV_FOOTER_GAP = 14,
  -- Clears the Quick Menu panel's bottom corner ornaments.
  ADV_BOTTOM_PAD = 48,
}

-- The journal's emblem ring holding the Quick Menu's Talents icon
-- (micro-icons cell 3; mobile/spellbook.lua SB.EMBLEM).
TL.EMBLEM = {
  canvas = { 256, 128 }, box = { 141, 112 }, centre = { 74, 54.5 },
  iconSize = 104, icon = { 768 / 1024, 896 / 1024, 0, 128 / 512 },
}

-- M.modernWow.talents (header, background, rankColor, slot, rankBorder).
TL.TREE = {
  header = {
    texCoord = { 0.00390625, 0.77734375, 0.546875, 0.61132813 },
    -- The gold rim cell (1..199 x 315..348 of the 256x512 sheet) in three
    -- slices: its 8-texel chamfered ends keep their aspect.
    rim = { left = 1, right = 199, cap = 8, top = 0.61523438, bottom = 0.67968750, sheet = 256 },
    iconX = 1, iconY = 1, iconSize = 32,
    iconBorder = { canvas = 256, left = 32, top = 30, right = 224, bottom = 221 },
    pointsSize = 23, pointsX = 10, pointsY = -6,
    ringTexCoord = { 0.0078125, 0.6171875, 0.0078125, 0.6171875 },
    pointsDisc = { crop = 156, left = 19, top = 19, right = 131, bottom = 131 },
    nameX = 47, nameY = 9, nameRight = 32,
    roleIcon = {
      size = 16, x = -6, y = -9, gap = 1,
      cells = {
        DAMAGER = { 0.25, 0.5, 0, 1 },
        TANK    = { 0.5, 0.75, 0, 1 },
        HEALER  = { 0.75, 1, 0, 1 },
      },
    },
    artGap = 2,
  },
  -- The tree art: <tree>-TopLeft over <tree>-BottomLeft, cropped to the
  -- painted area desktop uses (M.modernWow.talents.background): 198x256 and
  -- 198x75, the bottom piece's top 0.414 (below it the file is dark; seen
  -- in game 2026-12-02). One 198 x 331 box, scaled to cover the panel and
  -- cropped, never stretched.
  art = { u1 = 0.19921875, u2 = 0.97265625, width = 198, top = 256, bottom = 75,
          bottomV = 0.4140625, cropTop = 0.35 },
  slot = 64 / 37, rankBorder = 32 / 37,
  -- The slot art's border line lies this share of the button outside it, each
  -- side: the controller highlight is fitted there.
  rim = (40 / 37 - 1) / 2,
  pointsPerTier = 5, firstTalentLevel = 10, maxLevel = 60,
  nameColor = { 1.00, 0.82, 0.00 },
  pointsColor = { 1.00, 1.00, 1.00 },
  rankColor = {
    available = { 0.10, 1.00, 0.10 },
    maxed     = { 1.00, 0.82, 0.00 },
    disabled  = { 0.50, 0.50, 0.50 },
  },
  branchCoords = {
    up = { [1] = { 0.12890625, 0.25390625, 0, 0.484375 }, [-1] = { 0.12890625, 0.25390625, 0.515625, 1.0 } },
    down = { [1] = { 0, 0.125, 0, 0.484375 }, [-1] = { 0, 0.125, 0.515625, 1.0 } },
    left = { [1] = { 0.2578125, 0.3828125, 0, 0.5 }, [-1] = { 0.2578125, 0.3828125, 0.5, 1.0 } },
    right = { [1] = { 0.2578125, 0.3828125, 0, 0.5 }, [-1] = { 0.2578125, 0.3828125, 0.5, 1.0 } },
    topright = { [1] = { 0.515625, 0.640625, 0, 0.5 }, [-1] = { 0.515625, 0.640625, 0.5, 1.0 } },
    topleft = { [1] = { 0.640625, 0.515625, 0, 0.5 }, [-1] = { 0.640625, 0.515625, 0.5, 1.0 } },
    bottomright = { [1] = { 0.38671875, 0.51171875, 0, 0.5 }, [-1] = { 0.38671875, 0.51171875, 0.5, 1.0 } },
    bottomleft = { [1] = { 0.51171875, 0.38671875, 0, 0.5 }, [-1] = { 0.51171875, 0.38671875, 0.5, 1.0 } },
    tdown = { [1] = { 0.64453125, 0.76953125, 0, 0.5 }, [-1] = { 0.64453125, 0.76953125, 0.5, 1.0 } },
    tup = { [1] = { 0.7734375, 0.8984375, 0, 0.5 }, [-1] = { 0.7734375, 0.8984375, 0.5, 1.0 } },
  },
  arrowCoords = {
    top = { [1] = { 0, 0.5, 0, 0.5 }, [-1] = { 0, 0.5, 0.5, 1.0 } },
    right = { [1] = { 1.0, 0.5, 0, 0.5 }, [-1] = { 1.0, 0.5, 0.5, 1.0 } },
    left = { [1] = { 0.5, 1.0, 0, 0.5 }, [-1] = { 0.5, 1.0, 0.5, 1.0 } },
  },
  defaultColor = { { 1.0, 0.72, 0.1 }, { 1.0, 0.0, 0.0 }, { 0.3, 0.5, 1.0 } },
  -- M.talentTree.color / .roles, keyed by background file.
  color = {
    DruidBalance = { 0.8, 0.3, 0.8 }, DruidFeralCombat = { 1.0, 0.0, 0.0 },
    DruidRestoration = { 0.4, 0.8, 0.2 }, HunterBeastMastery = { 1.0, 0.0, 0.3 },
    HunterMarksmanship = { 0.3, 0.6, 1.0 }, HunterSurvival = { 1.0, 0.6, 0.0 },
    MageArcane = { 0.7, 0.2, 1.0 }, MageFire = { 1.0, 0.5, 0.0 }, MageFrost = { 0.3, 0.6, 1.0 },
    PaladinHoly = { 1.0, 0.5, 0.0 }, PaladinProtection = { 0.3, 0.5, 1.0 },
    PaladinCombat = { 1.0, 0.0, 0.0 }, PriestDiscipline = { 1.0, 0.5, 0.0 },
    PriestHoly = { 0.6, 0.6, 1.0 }, PriestShadow = { 0.7, 0.4, 0.8 },
    RogueAssassination = { 0.5, 0.8, 0.5 }, RogueCombat = { 1.0, 0.5, 0.0 },
    RogueSubtlety = { 0.3, 0.5, 1.0 }, ShamanElementalCombat = { 0.8, 0.2, 0.8 },
    ShamanEnhancement = { 0.3, 0.5, 1.0 }, ShamanRestoration = { 0.2, 0.8, 0.4 },
    WarlockCurses = { 0.0, 1.0, 0.6 }, WarlockSummoning = { 1.0, 0.0, 0.0 },
    WarlockDestruction = { 1.0, 0.5, 0.0 }, WarriorArms = { 1.0, 0.72, 0.1 },
    WarriorFury = { 1.0, 0.0, 0.0 }, WarriorProtection = { 0.3, 0.5, 1.0 },
    DruidFeral = { 1.0, 0.0, 0.0 }, PaladinRetribution = { 1.0, 0.0, 0.0 },
    ShamanElemental = { 0.8, 0.2, 0.8 }, WarlockAffliction = { 0.0, 1.0, 0.6 },
    WarlockDemonology = { 1.0, 0.0, 0.0 },
  },
  roles = {
    DruidFeralCombat = { "DAMAGER", "TANK" }, DruidFeral = { "DAMAGER", "TANK" },
    DruidRestoration = { "HEALER" }, PaladinHoly = { "HEALER" },
    PaladinProtection = { "TANK" }, PriestDiscipline = { "HEALER" },
    PriestHoly = { "HEALER" }, ShamanRestoration = { "HEALER" },
    WarriorProtection = { "TANK" },
  },
}

-- M.talentAdvisor.styles["modern-wow"] soft / wrong / next and
-- M.modernWow.iconAlertAnts. `grow` is per unit of talent button (desktop's
-- numbers over its 30-unit button).
TL.MARKS = {
  level = { soft = 10, wrong = 11, next = 12, arrow = 13, badge = 16 },
  soft = { grow = 2 / 30, antsInterval = 0.03, pulseMin = 0.75, pulseMax = 1.00,
           pulsePeriod = 2.50, restAlpha = 0.90 },
  ants = { sheet = 256, cell = 48, columns = 5, frames = 22 },
  wrong = { grow = 11 / 30, color = { 1.00, 0.06, 0.03 }, alpha = 0.90,
            pulseMin = 0.35, pulseMax = 0.56, pulsePeriod = 1.625 },
  next = { columns = 5, rows = 6, frames = 30, startDuration = 0.70, loopDuration = 1.00,
           loopScale = 1.95, startScale = 5.15, loopCrop = 0.0776 },
}

-- The Quick Menu's chrome (tools/make_mobile_quick_drawer.py). Parts are in
-- the generator's 2x reference pixels: `w`/`h` the whole file, `l`/`r`/`t`/`b`
-- its caps. A part with `t` is a nine-slice drawn at `unit` (the drawer's
-- 1070 px over the 941-unit screen); without, a three-slice scaled to its
-- drawn height. Colours are qa.gold / white / grey / dark.
TL.QM = {
  path = TEXTURES .. "Mobile\\quick-drawer-",
  unit = 941 / 1070 / 2,
  panel = { file = "list-panel", w = 840, h = 2140, l = 190, r = 190, t = 190, b = 208 },
  bar = { file = "tab", w = 1076, h = 142, l = 98, r = 98 },
  tab = { file = "tab-selected-third", w = 366, h = 152, l = 108, r = 108 },
  button = { file = "button", w = 538, h = 224, l = 80, r = 80 },
  buttonOn = { file = "button-selected", w = 538, h = 224, l = 80, r = 80 },
  -- The bar sits 4 of the tab's 80 reference units down, 71 tall.
  barTop = 4 / 80, barHeight = 71 / 80,
  gold = { 0.94, 0.71, 0.33 },
  white = { 0.95, 0.92, 0.87 },
  grey = { 0.66, 0.65, 0.63 },
  dark = { 0.06, 0.04, 0.01 },
}

-- Advisor slide: ease-out in, ease-in out, scaled by distance.
TL.SLIDE = { open = 0.34, close = 0.24 }

-- Helpers -------------------------------------------------------------------------

function TL.L(key, a, b, c)
  local text = M.L(key)
  if a ~= nil then
    local ok, value = pcall(string.format, text, a, b, c)
    if ok then text = value end
  end
  return text
end

function TL.Call(name, a, b, c)
  local fn = getglobal(name)
  if type(fn) ~= "function" then return false end
  return pcall(fn, a, b, c)
end

function TL.S(value)
  return value * (TL.s or 1)
end

function TL.Paint(object, color)
  if object and color then TL.Client.SetMapDrawerColor(object, color) end
end

function TL.Show(object, shown)
  if shown then TL.Client.ShowObject(object) else TL.Client.HideObject(object) end
end

-- TOPLEFT of `object` at design (x, y) from `owner`'s top-left.
function TL.At(object, x, y, width, height, owner)
  if not object then return end
  TL.Client.PlaceMapDrawerObject(object, "TOPLEFT", owner or TL.root, "TOPLEFT", TL.S(x), -TL.S(y))
  if width or height then
    TL.Client.SetObjectSize(object, width and TL.S(width) or nil, height and TL.S(height) or nil)
  end
end

function TL.Cover(object, target)
  if object and target then
    TL.Client.PlaceMapDrawerObject(object, "TOPLEFT", target, "TOPLEFT", 0, 0)
    TL.Client.PlaceMapDrawerObject(object, "BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0, true)
  end
end

function TL.Label(owner, template)
  return TL.Client.AddMobileJournalLabel(owner, template or "GameFontHighlight")
end

function TL.Fit(label, text, size, limit, color)
  if not label then return 0 end
  TL.Client.SizeMobileJournalLabel(label, TL.S(size))
  local width = TL.Client.FitMobileJournalLabel(label, text, TL.S(limit))
  TL.Paint(label, color)
  return (width or 0) / (TL.s or 1)
end

function TL.Wrap(label, text, size, width, color)
  if not label then return 0 end
  TL.Client.SizeMobileJournalLabel(label, TL.S(size))
  local height = TL.Client.WrapMobileJournalLabel(label, text, TL.S(width))
  TL.Paint(label, color)
  return (height or 0) / (TL.s or 1)
end

function TL.Texture(owner, layer, path, coords)
  if not owner then return nil end
  local ok, texture = pcall(owner.CreateTexture, owner, nil, layer or "ARTWORK")
  if not ok or not texture then return nil end
  if path then pcall(texture.SetTexture, texture, path) end
  if coords then pcall(texture.SetTexCoord, texture, coords[1], coords[2], coords[3], coords[4]) end
  return texture
end

function TL.Frame(parent, raise)
  local ok, frame = pcall(CreateFrame, "Frame", nil, parent)
  if not ok or not frame then return nil end
  pcall(frame.EnableMouse, frame, false)
  if raise then TL.Client.RaiseMobileJournalObject(frame, parent, raise) end
  return frame
end

function TL.Button(name, parent, action, subject)
  local button = TL.Client.CreateMapDrawerButton(TL.NAME .. name, parent, nil,
    function(self) TL:OnTap(self) end)
  if button then
    button.uuiAction = action
    button.uuiSubject = subject
  end
  return button
end

function TL.FacedButton(name, parent, family, action, subject)
  local button = TL.Button(name, parent, action, subject)
  if button then
    button.slices = TL.Client.BuildMobileJournalSlices(button, "BORDER", family)
    button.label = TL.Label(button, "GameFontNormal")
    if button.label then pcall(button.label.SetJustifyH, button.label, "CENTER") end
  end
  return button
end

-- A faced button's art and label at design size: the label centred, cut to
-- fit inside the slices' ends.
function TL.LayFaced(button, height, text, size, color)
  if not button then return end
  TL.Client.PlaceMobileJournalSlices(button.slices, button, TL.S(height))
  local width = TL.Number(button, "GetWidth") / (TL.s or 1)
  TL.Fit(button.label, text, size, math.max(20, width - 12), color)
  TL.Client.PlaceMapDrawerObject(button.label, "CENTER", button, "CENTER", 0, 0)
end

function TL.Number(object, method)
  local fn = object and object[method]
  if not fn then return 0 end
  local ok, value = pcall(fn, object)
  return (ok and tonumber(value)) or 0
end

function TL.Now()
  return TL.Client.Now() or 0
end

function TL.EaseInOutCubic(x)
  if x < 0.5 then return 4 * x * x * x end
  local f = -2 * x + 2
  return 1 - f * f * f / 2
end

function TL.EaseOut(p)
  local q = 1 - p
  return 1 - q * q * q
end

function TL.EaseIn(p)
  return p * p * p
end

-- A Quick Menu part (TL.QM) cut into its slices on `owner`.
function TL.Slices(owner, layer, part)
  local set = { part = part }
  local cols = { { 0, part.l }, { part.l, part.w - part.r }, { part.w - part.r, part.w } }
  local rows = part.t and { { 0, part.t }, { part.t, part.h - part.b }, { part.h - part.b, part.h } }
    or { { 0, part.h } }
  local r, c
  for r = 1, table.getn(rows) do
    for c = 1, 3 do
      local texture = TL.Texture(owner, layer, TL.QM.path .. part.file,
        { cols[c][1] / part.w, cols[c][2] / part.w, rows[r][1] / part.h, rows[r][2] / part.h })
      if texture then table.insert(set, { texture = texture, row = r, col = c }) end
    end
  end
  return set
end

function TL.LaySlices(set, x, y, w, h, owner)
  if not set then return end
  local part = set.part
  local k = part.t and TL.QM.unit or h / part.h
  local l, r = part.l * k, part.r * k
  if l + r > w then
    local f = w / (l + r)
    l, r = l * f, r * f
  end
  local xs = { 0, l, w - r, w }
  local ys = { 0, h }
  if part.t then ys = { 0, part.t * k, h - part.b * k, h } end
  local i
  for i = 1, table.getn(set) do
    local piece = set[i]
    TL.At(piece.texture, x + xs[piece.col], y + ys[piece.row],
      math.max(0.5, xs[piece.col + 1] - xs[piece.col]),
      math.max(0.5, ys[piece.row + 1] - ys[piece.row]), owner)
  end
end

function TL.ShowSlices(set, shown)
  local i
  for i = 1, table.getn(set or {}) do TL.Show(set[i].texture, shown) end
end

function TL.Saved()
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  if type(UnrealUIMobileDB.talents) ~= "table" then UnrealUIMobileDB.talents = {} end
  return UnrealUIMobileDB.talents
end

-- Client data (core/talentgrid.lua, off on mobile) ---------------------------------

function TL.TabInfo(tab)
  if type(GetTalentTabInfo) ~= "function" then return nil end
  local ok, name, icon, spent, background = pcall(GetTalentTabInfo, tab)
  if not ok or not name then return nil end
  return name, icon, tonumber(spent) or 0, background
end

function TL.NumTabs()
  if type(GetNumTalentTabs) ~= "function" then return 3 end
  local ok, count = pcall(GetNumTalentTabs)
  count = ok and tonumber(count) or 3
  if count > 3 then count = 3 end
  return count
end

function TL.NumTalents(tab)
  if type(GetNumTalents) ~= "function" then return 0 end
  local ok, count = pcall(GetNumTalents, tab)
  return (ok and tonumber(count)) or 0
end

function TL.TalentInfo(tab, index)
  if type(GetTalentInfo) ~= "function" then return nil end
  local ok, name, icon, tier, column, rank, maxRank, _, meets = pcall(GetTalentInfo, tab, index)
  if not ok or not name then return nil end
  return name, icon, tonumber(tier) or 1, tonumber(column) or 1,
         tonumber(rank) or 0, tonumber(maxRank) or 0, meets
end

function TL.UnspentPoints()
  if type(UnitCharacterPoints) ~= "function" then return 0 end
  local ok, points = pcall(UnitCharacterPoints, "player")
  return (ok and tonumber(points)) or 0
end

function TL.PlayerLevel()
  local ok, level = pcall(UnitLevel, "player")
  return (ok and tonumber(level)) or 0
end

-- A table keyed by tree background file, matched without path, suffix or case.
function TL.Lookup(source, background)
  if type(source) ~= "table" or type(background) ~= "string" or background == "" then return nil end
  local bare = string.gsub(background, "^.*[/\\]", "")
  bare = string.lower(string.gsub(string.gsub(bare, "%.%a+$", ""), "%-%a+$", ""))
  local key, value
  for key, value in pairs(source) do
    if string.lower(key) == bare then return value end
  end
  return nil
end

-- Branch nodes: core/talentgrid.lua (DF-main TALENT_BRANCH_ARRAY), unchanged.
function TL.NewNodes(rows, columns)
  local nodes, i, j = {}
  for i = 1, rows do
    nodes[i] = {}
    for j = 1, columns do
      nodes[i][j] = { up = 0, down = 0, left = 0, right = 0, leftArrow = 0, rightArrow = 0, topArrow = 0 }
    end
  end
  return nodes
end

function TL.ResetNodes(nodes)
  local i, j
  for i = 1, table.getn(nodes) do
    for j = 1, table.getn(nodes[i]) do
      local node = nodes[i][j]
      node.id = nil
      node.up, node.down, node.left, node.right = 0, 0, 0, 0
      node.leftArrow, node.rightArrow, node.topArrow = 0, 0, 0
    end
  end
end

function TL.DrawLines(nodes, buttonTier, buttonColumn, tier, column, requirementsMet)
  local met = requirementsMet and 1 or -1
  local i
  if not nodes[tier] or not nodes[buttonTier] then return end
  if buttonColumn == column then
    if (buttonTier - tier) > 1 then
      for i = tier + 1, buttonTier - 1 do
        if nodes[i][buttonColumn].id then return end
      end
    end
    for i = tier, buttonTier - 1 do
      nodes[i][buttonColumn].down = met
      if (i + 1) <= (buttonTier - 1) then nodes[i + 1][buttonColumn].up = met end
    end
    nodes[buttonTier][buttonColumn].topArrow = met
    return
  end
  if buttonTier == tier then
    local left, right = math.min(buttonColumn, column), math.max(buttonColumn, column)
    if (right - left) > 1 then
      for i = left + 1, right - 1 do
        if nodes[tier][i].id then return end
      end
    end
    for i = left, right - 1 do
      nodes[tier][i].right = met
      nodes[tier][i + 1].left = met
    end
    if buttonColumn < column then
      nodes[buttonTier][buttonColumn].rightArrow = met
    else
      nodes[buttonTier][buttonColumn].leftArrow = met
    end
    return
  end
  local left, right = math.min(buttonColumn, column), math.max(buttonColumn, column)
  if left == column then left = left + 1 else right = right - 1 end
  local blocked = nil
  for i = left, right do
    if nodes[tier][i].id then blocked = 1 end
  end
  left, right = math.min(buttonColumn, column), math.max(buttonColumn, column)
  if not blocked then
    nodes[tier][buttonColumn].down = met
    nodes[buttonTier][buttonColumn].up = met
    for i = tier, buttonTier - 1 do
      nodes[i][buttonColumn].down = met
      nodes[i + 1][buttonColumn].up = met
    end
    for i = left, right - 1 do
      nodes[tier][i].right = met
      nodes[tier][i + 1].left = met
    end
    nodes[buttonTier][buttonColumn].topArrow = met
    return
  end
  if left == buttonColumn then left = left + 1 else right = right - 1 end
  for i = left, right do
    if nodes[buttonTier][i].id then return end
  end
  for i = tier, buttonTier - 1 do
    nodes[i][column].up = met
    nodes[i + 1][column].down = met
  end
  if buttonColumn < column then
    nodes[buttonTier][buttonColumn].rightArrow = met
  else
    nodes[buttonTier][buttonColumn].leftArrow = met
  end
end

function TL.SetPrereqs(nodes, tier, column, forceDesaturated, tierUnlocked, tab, index)
  local requirementsMet = tierUnlocked and not forceDesaturated
  if type(GetTalentPrereqs) ~= "function" then return requirementsMet end
  local ok, t1, c1, m1, t2, c2, m2, t3, c3, m3 = pcall(GetTalentPrereqs, tab, index)
  if not ok then return requirementsMet end
  local prereqs = { { t1, c1, m1 }, { t2, c2, m2 }, { t3, c3, m3 } }
  local i
  for i = 1, 3 do
    local p = prereqs[i]
    local pTier, pColumn = tonumber(p[1]), tonumber(p[2])
    if pTier and pColumn then
      if forceDesaturated or not p[3] then requirementsMet = nil end
      TL.DrawLines(nodes, tier, column, pTier, pColumn, requirementsMet)
    end
  end
  return requirementsMet
end

-- Build ------------------------------------------------------------------------------

function TL:BuildPanel(index)
  local panel = TL.Client.CreateMobileJournalPanel(TL.NAME .. "Tree" .. index, self.trees, 1)
  if not panel then return nil end
  local h = TL.TREE.header
  local state = { id = index, frame = panel, buttons = {}, branches = {}, arrows = {},
                  branchIndex = 1, arrowIndex = 1, nodes = TL.NewNodes(11, 4) }
  state.bgTop = TL.Texture(panel, "BACKGROUND")
  state.bgBottom = TL.Texture(panel, "BACKGROUND")
  state.outline = TL.Client.BuildMobileJournalFrame(panel, "OVERLAY")

  local top = TL.Frame(panel, 3)
  state.header = TL.Texture(top, "BACKGROUND", TL.ART.parts, h.texCoord)
  state.rim = {}
  local r = h.rim
  local a, b, c, d = r.left / r.sheet, (r.left + r.cap) / r.sheet, (r.right - r.cap) / r.sheet, r.right / r.sheet
  state.rim.L = TL.Texture(top, "BORDER", TL.ART.parts, { a, b, r.top, r.bottom })
  state.rim.M = TL.Texture(top, "BORDER", TL.ART.parts, { b, c, r.top, r.bottom })
  state.rim.R = TL.Texture(top, "BORDER", TL.ART.parts, { c, d, r.top, r.bottom })
  state.icon = TL.Texture(top, "ARTWORK", nil, { 0.08, 0.92, 0.08, 0.92 })
  state.iconBorder = TL.Texture(top, "OVERLAY", TL.ART.iconBorder)
  state.name = TL.Label(top, "GameFontNormal")
  state.roles = {
    TL.Texture(top, "OVERLAY", TL.ART.roleIcons),
    TL.Texture(top, "OVERLAY", TL.ART.roleIcons),
  }
  local count = TL.Frame(panel, 4)
  state.disc = TL.Texture(count, "BORDER", TL.ART.disc)
  state.ring = TL.Texture(count, "ARTWORK", TL.ART.ring, h.ringTexCoord)
  state.points = TL.Label(count, "GameFontHighlightSmall")
  if state.points then
    pcall(state.points.SetJustifyH, state.points, "CENTER")
    pcall(state.points.SetJustifyV, state.points, "MIDDLE")
  end

  state.branchFrame = TL.Frame(panel, 1)
  -- Over the advisor's marks: the buttons sit 2 levels above the panel.
  state.arrowFrame = TL.Frame(panel, 2 + TL.MARKS.level.arrow)
  return state
end

function TL:BuildTalent(state, index)
  local button = TL.Button("Tree" .. state.id .. "Talent" .. index, state.frame, "talent", index)
  if not button then return nil end
  TL.Client.RaiseMobileJournalObject(button, state.frame, 2)
  button.uuiTab = state.id
  button.uuiPadRim = TL.TREE.rim
  button.slot = TL.Texture(button, "BACKGROUND", TL.ART.slot)
  button.icon = TL.Texture(button, "BORDER")
  TL.Cover(button.icon, button)
  button.selected = TL.Texture(button, "ARTWORK", TL.ART.highlight)
  if button.selected then
    TL.Cover(button.selected, button)
    pcall(button.selected.SetBlendMode, button.selected, "ADD")
    TL.Client.HideObject(button.selected)
  end
  local badge = TL.Frame(button, TL.MARKS.level.badge)
  if badge then TL.Cover(badge, button) end
  button.rankBorder = TL.Texture(badge or button, "OVERLAY", TL.ART.rankBorder)
  button.rank = TL.Label(badge or button, "GameFontNormalSmall")
  if button.rank then pcall(button.rank.SetJustifyH, button.rank, "CENTER") end
  state.buttons[index] = button
  return button
end

function TL:BuildAdvisor(parent)
  local adv = { contextButtons = {}, roleButtons = {}, rows = {} }
  self.adv = adv
  local panel = TL.Client.CreateMobileJournalPanel(TL.NAME .. "Advisor", parent, 1)
  if not panel then return end
  adv.panel = panel
  -- The Quick Menu's panel (its fill and bronze rim) and divider line.
  adv.frame = TL.Slices(panel, "BACKGROUND", TL.QM.panel)
  adv.title = TL.Label(panel, "GameFontNormalLarge")
  adv.rule = TL.Texture(panel, "ARTWORK", TL.QM.path .. "line")
  adv.listRule = TL.Texture(panel, "ARTWORK", TL.QM.path .. "line")
  adv.footRule = TL.Texture(panel, "ARTWORK", TL.QM.path .. "line")
  -- "Show advice": a row with the Quick Menu's ON / OFF pill at its end.
  local toggle = TL.Button("AdviceToggle", panel, "advice")
  if toggle then
    toggle.label = TL.Label(toggle, "GameFontNormal")
    local pill = TL.Frame(toggle, 1)
    if pill then
      pill.on = TL.Texture(pill, "BORDER", TL.QM.path .. "toggle-on")
      pill.off = TL.Texture(pill, "BORDER", TL.QM.path .. "toggle-off")
      TL.Cover(pill.on, pill)
      TL.Cover(pill.off, pill)
      pill.text = TL.Label(pill, "GameFontNormal")
      if pill.text then
        pcall(pill.text.SetJustifyH, pill.text, "CENTER")
        TL.Client.ClearMobileJournalLabelShadow(pill.text)
      end
    end
    toggle.pill = pill
  end
  adv.toggle = toggle
  local n
  for n = 1, 3 do
    adv.contextButtons[n] = TL.FacedButton("Context" .. n, panel, "Tab_Normal", "context", n)
  end
  for n = 1, 4 do
    adv.roleButtons[n] = TL.FacedButton("Role" .. n, panel, "Tab_Normal", "role", n)
  end
  for n = 1, TL.SPEC.ADV_ROWS do
    local row = TL.Button("Build" .. n, panel, "build", n)
    if row then
      row.slices = TL.Client.BuildMobileJournalSlices(row, "BORDER", "Row_Normal")
      row.label = TL.Label(row)
      row.split = TL.Label(row)
      if row.split then pcall(row.split.SetJustifyH, row.split, "RIGHT") end
    end
    adv.rows[n] = row
  end
  adv.legend = TL.Label(panel)
  adv.status = TL.Label(panel)
  adv.warning = TL.Label(panel)
  TL.Client.HideObject(panel)
end

function TL:Build()
  local Client = TL.Client
  local root = Client.CreateMobileJournal(TL.NAME)
  if not root then return false end
  self.root = root
  local art = Client.AddMobileJournalArt

  self.fill = art(root, "BACKGROUND", "List_Tile")
  TL.Cover(self.fill, root)
  self.outer = Client.BuildMobileJournalFrame(root, "BORDER")
  self.header = art(root, "ARTWORK", "Header_Background")
  local e = TL.EMBLEM
  self.emblem = TL.Texture(root, "OVERLAY", TL.ART.emblem,
    { 0, e.box[1] / e.canvas[1], 0, e.box[2] / e.canvas[2] })
  local emblemIcon = Client.CreateMobileJournalPanel(TL.NAME .. "Emblem", root, 2)
  if emblemIcon then self.emblemIcon = TL.Texture(emblemIcon, "OVERLAY", TL.ART.microIcons, e.icon) end
  self.title = TL.Label(root, "GameFontNormalLarge")
  self.status = TL.Label(root)
  self.hint = TL.Label(root)
  self.close = TL.Button("Close", root, "close")
  if self.close then
    self.close.art = art(self.close, "ARTWORK", "Close")
    TL.Cover(self.close.art, self.close)
  end
  self.advisorButton = TL.FacedButton("AdvisorButton", root, "Button_Dark", "advisor")
  if self.advisorButton then
    Client.ClearMobileJournalLabelShadow(self.advisorButton.label)
    -- Its X works over the open advisor too.
    self.advisorButton.uuiPadKeep = true
  end

  self.trees = Client.CreateMobileJournalPanel(TL.NAME .. "Trees", root, 1)
  if not self.trees then return false end
  local n
  for n = 1, 3 do self.panels[n] = self:BuildPanel(n) end
  self:BuildAdvisor(root)

  -- The `next` mark: one flipbook moved to whichever talent it points at.
  local effect = TL.Frame(root)
  if effect then
    effect.loop = TL.Texture(effect, "OVERLAY", TL.ART.alertLoop)
    effect.burst = TL.Texture(effect, "OVERLAY", TL.ART.alertStart)
    Client.PlaceMapDrawerObject(effect.loop, "CENTER", effect, "CENTER", 0, 0)
    Client.PlaceMapDrawerObject(effect.burst, "CENTER", effect, "CENTER", 0, 0)
    Client.HideObject(effect)
    self.nextEffect = effect
  end

  -- A tap on the window off any talent drops the selection.
  pcall(root.SetScript, root, "OnMouseUp", function() TL:Select(nil) end)
  -- Marks animate off a size-less child, so only while the window is open.
  local animator = CreateFrame("Frame", nil, root)
  pcall(animator.SetScript, animator, "OnUpdate", function()
    local ok = pcall(TL.Animate, TL)
    if not ok then TL.errors = TL.errors + 1 end
  end)
  return true
end

-- Layout -----------------------------------------------------------------------------

function TL:LayoutHeader()
  local spec, journal = TL.SPEC, TL.Client.MOBILE_JOURNAL
  local W, root = self.W, self.root
  TL.Client.LayMobileJournalFrame(self.outer, root, TL.S(journal.FRAME_UNIT))
  TL.At(self.header, 0, 0, W, journal.HEADER_HEIGHT)
  local e = TL.EMBLEM
  TL.At(self.emblem, journal.EMBLEM_X, journal.EMBLEM_Y, e.box[1], e.box[2])
  TL.At(self.emblemIcon, journal.EMBLEM_X + e.centre[1] - e.iconSize / 2,
    journal.EMBLEM_Y + e.centre[2] - e.iconSize / 2, e.iconSize, e.iconSize)
  local closeX = W - journal.CLOSE_RIGHT - journal.CLOSE_WIDTH
  TL.At(self.close, closeX, journal.CLOSE_TOP, journal.CLOSE_WIDTH, journal.CLOSE_HEIGHT)
  self.advisorX = closeX - spec.ADVISOR_BUTTON_GAP - spec.ADVISOR_BUTTON_WIDTH
  TL.At(self.advisorButton, self.advisorX, spec.ADVISOR_BUTTON_TOP,
    spec.ADVISOR_BUTTON_WIDTH, spec.ADVISOR_BUTTON_HEIGHT)
  -- Controller shortcuts (windowpad.lua), as on the Character window.
  if self.close then
    self.close.uuiPadShortcut = { id = "B", point = "BOTTOMLEFT",
      x = TL.S(8), y = TL.S(10), size = TL.S(spec.PAD_GLYPH) }
  end
  if self.advisorButton then
    self.advisorButton.uuiPadShortcut = { id = "X", point = "LEFT",
      x = TL.S(-8), y = 0, size = TL.S(spec.PAD_GLYPH) }
  end
end

-- The tree art at its own aspect, scaled to cover (x, y, w, h) of the panel
-- and cropped: the two pieces share one scale, each cut to its visible part.
function TL:LayArt(state, x, y, w, h)
  local a = TL.TREE.art
  local artH = a.top + a.bottom
  local scale = math.max(w / a.width, h / artH)
  local viewW, viewH = w / scale, h / scale
  local x0 = (a.width - viewW) / 2
  local y0 = (artH - viewH) * a.cropTop
  local u1 = a.u1 + (a.u2 - a.u1) * (x0 / a.width)
  local u2 = a.u1 + (a.u2 - a.u1) * ((x0 + viewW) / a.width)
  local drawn = 0
  local function Piece(texture, from, size, v)
    local s0 = math.max(y0, from)
    local s1 = math.min(y0 + viewH, from + size)
    if not texture or s1 - s0 <= 0.01 then
      TL.Client.HideObject(texture)
      return
    end
    pcall(texture.SetTexCoord, texture, u1, u2, (s0 - from) / size * v, (s1 - from) / size * v)
    local height = (s1 - s0) * scale
    TL.At(texture, x, y + drawn, w, height, state.frame)
    drawn = drawn + height
    TL.Client.ShowObject(texture)
  end
  Piece(state.bgTop, 0, a.top, 1)
  Piece(state.bgBottom, a.top, a.bottom, a.bottomV)
end

function TL:LayoutPanel(state, x, y, w, h)
  local spec, t = TL.SPEC, TL.TREE
  local hd = t.header
  local k = spec.HEADER_HEIGHT / 33
  state.width, state.height = w, h
  TL.At(state.frame, x, y, w, h, self.trees)
  TL.Client.LayMobileJournalFrame(state.outline, state.frame, TL.S(TL.Client.MOBILE_JOURNAL.FRAME_UNIT))

  local pad = spec.PANEL_PAD
  local innerW = w - pad * 2
  TL.At(state.header, pad, pad, innerW, spec.HEADER_HEIGHT, state.frame)
  local cap = hd.rim.cap * k
  TL.At(state.rim.L, pad, pad, cap, spec.HEADER_HEIGHT, state.frame)
  TL.At(state.rim.R, pad + innerW - cap, pad, cap, spec.HEADER_HEIGHT, state.frame)
  TL.At(state.rim.M, pad + cap, pad, innerW - cap * 2, spec.HEADER_HEIGHT, state.frame)

  local iconX, iconY, iconSize = pad + hd.iconX * k, pad + hd.iconY * k, hd.iconSize * k
  TL.At(state.icon, iconX, iconY, iconSize, iconSize, state.frame)
  local ib = hd.iconBorder
  local bw = iconSize * ib.canvas / (ib.right - ib.left)
  local bh = iconSize * ib.canvas / (ib.bottom - ib.top)
  TL.At(state.iconBorder, iconX - bw * ib.left / ib.canvas, iconY - bh * ib.top / ib.canvas,
    bw, bh, state.frame)
  local ring = hd.pointsSize * k
  local ringX = iconX + iconSize + hd.pointsX * k - ring
  local ringY = iconY + iconSize - hd.pointsY * k - ring
  TL.At(state.ring, ringX, ringY, ring, ring, state.frame)
  local pd = hd.pointsDisc
  local ds = ring / pd.crop
  TL.At(state.disc, ringX + pd.left * ds, ringY + pd.top * ds,
    (pd.right - pd.left) * ds, (pd.bottom - pd.top) * ds, state.frame)
  -- The count sits on the dark disc's centre, both ways (user request
  -- 2026-12-02; desktop nudges it 2 down).
  state.pointsCentre = { ringX + (pd.left + pd.right) / 2 * ds, ringY + (pd.top + pd.bottom) / 2 * ds }
  state.pointsBox = ring
  state.nameX, state.nameLimit = pad + hd.nameX * k, innerW - (hd.nameX + hd.nameRight) * k
  state.nameY = pad + spec.HEADER_HEIGHT / 2
  local ri = hd.roleIcon
  TL.At(state.roles[1], pad + innerW + ri.x * k - ri.size * k, pad - ri.y * k,
    ri.size * k, ri.size * k, state.frame)
  TL.At(state.roles[2], pad + innerW + ri.x * k - ri.size * k * 2 - ri.gap * k, pad - ri.y * k,
    ri.size * k, ri.size * k, state.frame)

  local artY = pad + spec.HEADER_HEIGHT + hd.artGap * k
  local artH = h - artY - pad
  state.art = { pad, artY, innerW, artH }
  self:LayArt(state, pad, artY, innerW, artH)
  state.laid = nil
end

-- Pitch and button size for the current art box and tier count.
function TL:GridFor(state)
  local spec = TL.SPEC
  local art = state.art
  local rows = self.rows or 7
  local b, m = spec.BUTTON_SHARE, spec.GRID_MARGIN
  local pitch = math.min(art[3] / (3 + b + m * 2), art[4] / ((rows - 1) + b + m * 2))
  local size = pitch * b
  local gridW, gridH = pitch * 3 + size, pitch * (rows - 1) + size
  return {
    pitch = pitch, size = size,
    left = art[1] + (art[3] - gridW) / 2,
    top = art[2] + (art[4] - gridH) * spec.GRID_TOP_SHARE,
  }
end

function TL:LayoutAdvisor(x, y, w, h)
  local adv = self.adv
  if not adv or not adv.panel then return end
  adv.x, adv.y, adv.width, adv.height = x, y, w, h
  TL.At(adv.panel, x, y, w, h)
  TL.LaySlices(adv.frame, 0, 0, w, h, adv.panel)
  self:PlaceAdvisor()
end

-- The panel at its slide (0 past the window's right edge, 1 in place).
function TL:PlaceAdvisor()
  local adv = self.adv
  if not adv or not adv.panel or not adv.x then return end
  TL.At(adv.panel, adv.x + (1 - (self.advSlide or 0)) * ((self.W or adv.x) - adv.x), adv.y)
end

-- Drawn while open or still sliding out.
function TL:AdvisorVisible()
  return (self.advisorOpen or (self.advSlide or 0) > 0) and self.adv and self.adv.panel and true or false
end

-- From where it is, ease-out in, ease-in out, its time scaled by the
-- distance left.
function TL:SlideAdvisor(open)
  local from = self.advSlide or 0
  local to = open and 1 or 0
  self.advAnim = { from = from, to = to, start = TL.Now(),
    ease = open and TL.EaseOut or TL.EaseIn,
    time = math.max(0.01, (open and TL.SLIDE.open or TL.SLIDE.close) * math.abs(to - from)) }
end

function TL:StepSlide()
  local a = self.advAnim
  if not a then return end
  local p = (TL.Now() - a.start) / a.time
  if p >= 1 then
    self.advAnim = nil
    self.advSlide = a.to
    if a.to == 0 then
      -- Out: the trees take the room back.
      self:Layout()
      self:Refresh()
      return
    end
  else
    self.advSlide = a.from + (a.to - a.from) * a.ease(p)
  end
  self:PlaceAdvisor()
end

function TL:Layout()
  local spec, journal = TL.SPEC, TL.Client.MOBILE_JOURNAL
  self:LayoutHeader()
  local open = self:AdvisorVisible()
  local top = journal.PANEL_TOP
  local height = self.H - top - journal.PANEL_BOTTOM
  local width = self.W - journal.MARGIN * 2
  if open then width = width - spec.ADVISOR_WIDTH - spec.ADVISOR_GUTTER end
  TL.At(self.trees, journal.MARGIN, top, width, height)
  local count = TL.NumTabs()
  local panelW = (width - spec.TREE_GAP * (count - 1)) / count
  local n
  for n = 1, 3 do
    local state = self.panels[n]
    if state then
      if n <= count then
        self:LayoutPanel(state, (n - 1) * (panelW + spec.TREE_GAP), 0, panelW, height)
      else
        TL.Client.HideObject(state.frame)
      end
    end
  end
  if open then
    self:LayoutAdvisor(self.W - journal.MARGIN - spec.ADVISOR_WIDTH, top, spec.ADVISOR_WIDTH, height)
  end
  self.laidOpen = open and true or false
end

function TL:UpdateScale()
  local s, W, H = TL.Client.GetMobileJournalScale()
  if not s then s, W, H = self.s or 1, self.W or 1672, self.H or TL.Client.MOBILE_JOURNAL.DESIGN_HEIGHT end
  local open = self:AdvisorVisible()
  if self.s and math.abs(s - self.s) < 0.0001 and math.abs(W - self.W) < 0.5
      and math.abs(H - (self.H or 0)) < 0.5 and open == self.laidOpen then
    return false
  end
  self.s, self.W, self.H = s, W, H
  TL.s = s
  self:Layout()
  return true
end

-- Drawing ----------------------------------------------------------------------------

function TL:Pooled(state, arrow)
  local pool = arrow and state.arrows or state.branches
  local index = arrow and state.arrowIndex or state.branchIndex
  if arrow then state.arrowIndex = index + 1 else state.branchIndex = index + 1 end
  local texture = pool[index]
  if not texture then
    if arrow then
      texture = TL.Texture(state.arrowFrame, "OVERLAY", TL.ART.arrows)
    else
      texture = TL.Texture(state.branchFrame, "ARTWORK", TL.ART.branches)
    end
    pool[index] = texture
  end
  return texture
end

function TL:Piece(state, arrow, coords, x, y, width, height)
  local texture = self:Pooled(state, arrow)
  if not texture or not coords then return end
  pcall(texture.SetTexCoord, texture, coords[1], coords[2], coords[3], coords[4])
  TL.At(texture, x, y, width, height, state.frame)
  TL.Client.ShowObject(texture)
end

-- desktop tal.DrawBranches, y growing downward.
function TL:DrawBranches(state, grid)
  local branch, arrow = TL.TREE.branchCoords, TL.TREE.arrowCoords
  local size, pitch = grid.size, grid.pitch
  local i, j
  for i = 1, table.getn(state.nodes) do
    for j = 1, 4 do
      local node = state.nodes[i][j]
      local x = grid.left + (j - 1) * pitch
      local y = grid.top + (i - 1) * pitch
      if node.down ~= 0 then
        self:Piece(state, false, branch.down[node.down], x, y + size, size, pitch - size)
      end
      if node.right ~= 0 then
        self:Piece(state, false, branch.right[node.right], x + size, y, pitch - size, size)
      end
      if node.id then
        if node.rightArrow ~= 0 then self:Piece(state, true, arrow.right[node.rightArrow], x + size / 2, y, size, size) end
        if node.leftArrow ~= 0 then self:Piece(state, true, arrow.left[node.leftArrow], x - size / 2, y, size, size) end
        if node.topArrow ~= 0 then self:Piece(state, true, arrow.top[node.topArrow], x, y - size / 2, size, size) end
      elseif node.up ~= 0 and node.left ~= 0 and node.right ~= 0 then
        self:Piece(state, false, branch.tup[node.up], x, y, size, size)
      elseif node.down ~= 0 and node.left ~= 0 and node.right ~= 0 then
        self:Piece(state, false, branch.tdown[node.down], x, y, size, size)
      elseif node.left ~= 0 and node.down ~= 0 then
        self:Piece(state, false, branch.topright[node.left], x, y, size, size)
      elseif node.left ~= 0 and node.up ~= 0 then
        self:Piece(state, false, branch.bottomright[node.left], x, y, size, size)
      elseif node.left ~= 0 and node.right ~= 0 then
        self:Piece(state, false, branch.right[node.right], x + size, y, size, size)
      elseif node.right ~= 0 and node.down ~= 0 then
        self:Piece(state, false, branch.topleft[node.right], x, y, size, size)
      elseif node.right ~= 0 and node.up ~= 0 then
        self:Piece(state, false, branch.bottomleft[node.right], x, y, size, size)
      elseif node.up ~= 0 and node.down ~= 0 then
        self:Piece(state, false, branch.up[node.up], x, y, size, size)
      end
    end
  end
  for i = state.branchIndex, table.getn(state.branches) do TL.Client.HideObject(state.branches[i]) end
  for i = state.arrowIndex, table.getn(state.arrows) do TL.Client.HideObject(state.arrows[i]) end
end

function TL:LayTalent(button, state, grid, tier, column)
  local size = grid.size
  TL.At(button, grid.left + (column - 1) * grid.pitch, grid.top + (tier - 1) * grid.pitch,
    size, size, state.frame)
  if button.laidSize == size then return end
  button.laidSize = size
  local slot = size * TL.TREE.slot
  TL.Client.PlaceMapDrawerObject(button.slot, "CENTER", button, "CENTER", 0, 0)
  TL.Client.SetObjectSize(button.slot, TL.S(slot), TL.S(slot))
  local rb = size * TL.TREE.rankBorder
  TL.Client.PlaceMapDrawerObject(button.rankBorder, "CENTER", button, "BOTTOMRIGHT", 0, 0)
  TL.Client.SetObjectSize(button.rankBorder, TL.S(rb), TL.S(rb))
  TL.Client.SizeMobileJournalLabel(button.rank, TL.S(size * TL.SPEC.RANK_SIZE))
  TL.Client.PlaceMapDrawerObject(button.rank, "CENTER", button.rankBorder, "CENTER", 0, 0)
  self:LayMarks(button, size)
end

-- desktop tal.PaintButton.
function TL.PaintTalent(button, rank, maxRank, learnable)
  local c = TL.TREE.rankColor
  local icon, slot, border, text = button.icon, button.slot, button.rankBorder, button.rank
  if learnable then
    if icon then
      pcall(icon.SetDesaturated, icon, nil)
      pcall(icon.SetVertexColor, icon, 1, 1, 1)
    end
    local color = rank < maxRank and c.available or c.maxed
    TL.Paint(slot, color)
    TL.Paint(text, color)
    TL.Paint(border, { 1, 1, 1 })
    TL.Show(border, true)
    TL.Show(text, true)
  else
    if icon then
      pcall(icon.SetDesaturated, icon, 1)
      pcall(icon.SetVertexColor, icon, 0.65, 0.65, 0.65)
    end
    TL.Paint(slot, { 0.5, 0.5, 0.5 })
    TL.Paint(border, { 0.5, 0.5, 0.5 })
    TL.Paint(text, c.disabled)
    TL.Show(border, rank > 0)
    TL.Show(text, rank > 0)
  end
end

function TL:RefreshPanel(state, unspent)
  local spec, t = TL.SPEC, TL.TREE
  local k = spec.HEADER_HEIGHT / 33
  local id = state.id
  local name, icon, spent, background = TL.TabInfo(id)
  if not name then
    TL.Client.HideObject(state.frame)
    return
  end
  TL.Client.ShowObject(state.frame)
  if state.background ~= background then
    state.background = background
    if type(background) == "string" and background ~= "" then
      local base = TL.ART.backgroundBase .. background .. "-"
      if state.bgTop then pcall(state.bgTop.SetTexture, state.bgTop, base .. "TopLeft") end
      if state.bgBottom then pcall(state.bgBottom.SetTexture, state.bgBottom, base .. "BottomLeft") end
    end
  end
  state.spent = spent
  TL.Client.SetMobileJournalIcon(state.icon, icon)
  TL.Fit(state.name, name, spec.NAME_SIZE * k, state.nameLimit, t.nameColor)
  TL.Client.PlaceMapDrawerObject(state.name, "LEFT", state.frame, "TOPLEFT",
    TL.S(state.nameX), -TL.S(state.nameY))
  TL.Fit(state.points, tostring(spent), spec.POINTS_SIZE * k, 60, t.pointsColor)
  TL.Client.SetObjectSize(state.points, nil, TL.S(state.pointsBox or 0))
  TL.Client.PlaceMapDrawerObject(state.points, "CENTER", state.frame, "TOPLEFT",
    TL.S(state.pointsCentre[1]), -TL.S(state.pointsCentre[2]))

  local color = TL.Lookup(t.color, background) or t.defaultColor[id] or t.defaultColor[1]
  TL.Paint(state.header, color)
  local roles = TL.Lookup(t.roles, background) or { "DAMAGER" }
  local shown = roles[2] and { roles[2], roles[1] } or roles
  local slot
  for slot = 1, 2 do
    local cell = shown[slot] and t.header.roleIcon.cells[shown[slot]]
    local texture = state.roles[slot]
    if texture and cell then pcall(texture.SetTexCoord, texture, cell[1], cell[2], cell[3], cell[4]) end
    TL.Show(texture, cell and true or false)
  end

  TL.ResetNodes(state.nodes)
  state.branchIndex, state.arrowIndex = 1, 1
  local grid = self:GridFor(state)
  local count = TL.NumTalents(id)
  local i
  for i = 1, count do
    local button = state.buttons[i] or self:BuildTalent(state, i)
    local tName, tIcon, tier, column, rank, maxRank, meets = TL.TalentInfo(id, i)
    if button and tName and state.nodes[tier] and state.nodes[tier][column] then
      state.nodes[tier][column].id = i
      self:LayTalent(button, state, grid, tier, column)
      TL.Client.SetMobileJournalIcon(button.icon, tIcon, true)
      if button.rank then pcall(button.rank.SetText, button.rank, tostring(rank)) end
      local forceDesaturated = (unspent <= 0 and rank == 0) and 1 or nil
      local tierUnlocked = ((tier - 1) * t.pointsPerTier <= spent) and 1 or nil
      local prereqsSet = TL.SetPrereqs(state.nodes, tier, column, forceDesaturated, tierUnlocked, id, i)
      button.meets = (prereqsSet and meets) and true or false
      button.talentName = tName
      TL.PaintTalent(button, rank, maxRank, button.meets)
      TL.Show(button.selected, self.selected == button)
      TL.Client.ShowObject(button)
    elseif button then
      TL.Client.HideObject(button)
    end
  end
  for i = count + 1, table.getn(state.buttons) do TL.Client.HideObject(state.buttons[i]) end
  self:DrawBranches(state, grid)
end

-- The deepest tier any tree uses (7 on Vanilla), so all three share one grid.
function TL:ReadRows()
  local rows, tab, i = 7
  for tab = 1, TL.NumTabs() do
    for i = 1, TL.NumTalents(tab) do
      local _, _, tier = TL.TalentInfo(tab, i)
      if tier and tier > rows and tier <= 11 then rows = tier end
    end
  end
  if rows ~= self.rows then
    self.rows = rows
    return true
  end
  return false
end

function TL:DrawHeader(unspent)
  local spec, journal, color = TL.SPEC, TL.Client.MOBILE_JOURNAL, TL.Client.MOBILE_JOURNAL.COLOR
  local titleW = TL.Fit(self.title, TL.L("MOBILE_TALENTS_TITLE"), journal.TITLE_SIZE, 400, color.heading)
  TL.Client.PlaceMapDrawerObject(self.title, "LEFT", self.root, "TOPLEFT",
    TL.S(journal.TITLE_X), -TL.S(journal.HEADER_HEIGHT / 2))
  local level = TL.PlayerLevel()
  local text = ""
  if unspent > 0 then
    text = TL.L("TALENTS_UNSPENT_POINTS", unspent)
  elseif level < TL.TREE.firstTalentLevel then
    text = TL.L("TALENTS_NEXT_LEVEL", TL.TREE.firstTalentLevel)
  elseif level < TL.TREE.maxLevel then
    text = TL.L("TALENTS_NEXT_LEVEL", level + 1)
  end
  local x = journal.TITLE_X + titleW + spec.STATUS_GAP
  local limit = (self.advisorX or self.W) - spec.STATUS_GAP - x
  TL.Fit(self.status, text, spec.STATUS_SIZE, limit, color.cream)
  TL.Client.PlaceMapDrawerObject(self.status, "LEFT", self.root, "TOPLEFT", TL.S(x), -TL.S(spec.STATUS_Y))
  TL.Fit(self.hint, TL.L("MOBILE_TALENTS_HINT"), spec.HINT_SIZE, limit, color.muted)
  TL.Client.PlaceMapDrawerObject(self.hint, "LEFT", self.root, "TOPLEFT", TL.S(x), -TL.S(spec.HINT_Y))
  -- It speaks of taps: not with a controller.
  TL.Show(self.hint, not self.padOn)

  local button = self.advisorButton
  if button then
    TL.Client.SetMobileJournalSlicesFamily(button.slices, self.advisorOpen and "Button_Gold" or "Button_Dark")
    TL.LayFaced(button, spec.ADVISOR_BUTTON_HEIGHT, TL.L("TA_TITLE"), spec.ADVISOR_BUTTON_SIZE,
      self.advisorOpen and color.dark or color.cream)
    TL.Show(button, self:AdvisorData() and true or false)
  end
end

function TL:Refresh()
  if not self.built then return end
  self.refreshedAt = TL.Now()
  self.dirty = false
  local rowsChanged = self:ReadRows()
  if not self:UpdateScale() and rowsChanged then self:Layout() end
  local unspent = TL.UnspentPoints()
  self:DrawHeader(unspent)
  local n
  for n = 1, TL.NumTabs() do
    if self.panels[n] then self:RefreshPanel(self.panels[n], unspent) end
  end
  self:AdvisorRefresh()
  self:ShowTooltip()
end

-- Selection, tooltip, learning ---------------------------------------------------------

function TL:ShowTooltip()
  local tip = getglobal("GameTooltip")
  local button = self.selected
  if not tip then return end
  if not button or not self.shown or not TL.Client.IsObjectVisible(button) then
    -- A plain Hide can leave it on screen on Android; the journal's reset.
    if self.tipOwned then TL.Client.HideQuestLogItemTooltip() end
    self.tipOwned = false
    return
  end
  pcall(tip.SetOwner, tip, button, "ANCHOR_NONE")
  pcall(tip.ClearAllPoints, tip)
  -- Right of the talent, over the next tree or the advisor; left only for
  -- the last tree when nothing is beside it.
  if button.uuiTab == TL.NumTabs() and not self.advisorOpen then
    pcall(tip.SetPoint, tip, "TOPRIGHT", button, "TOPLEFT", -TL.S(16), 0)
  else
    pcall(tip.SetPoint, tip, "TOPLEFT", button, "TOPRIGHT", TL.S(16), 0)
  end
  pcall(tip.SetTalent, tip, button.uuiTab, button.uuiSubject)
  pcall(tip.Show, tip)
  self.tipOwned = true
end

function TL:Select(button)
  if self.selected == button then return end
  if self.selected then TL.Client.HideObject(self.selected.selected) end
  self.selected = button
  if button then TL.Client.ShowObject(button.selected) end
  self:ShowTooltip()
end

function TL:TapTalent(button)
  if self.selected ~= button then
    self:Select(button)
    return
  end
  if TL.Call("LearnTalent", button.uuiTab, button.uuiSubject) then
    self.learns = self.learns + 1
  end
  self.dirty = true
end

function TL:SetAdvisor(open)
  if not self.shown or self.advisorOpen == open then return end
  self.advisorOpen = open
  self:SlideAdvisor(open)
  -- Drawer open / close sounds.
  local qa = M.quickActions
  if qa and qa.Sound then
    pcall(qa.Sound, open and "quick-drawer-open" or "quick-drawer-close")
  end
  self:Select(nil)
  self:Refresh()
end

-- B on the pad (the panel's uuiPadModal).
function TL.CloseAdvisor()
  TL:SetAdvisor(false)
end

-- The pad's focus reads a talent, so its A is the second tap.
function TL:FollowPad()
  local pad = M.windowPad
  local bar = pad and pad.was and pad.Bar()
  local on = bar and bar.active and true or false
  if on ~= self.padOn then self.padOn, self.dirty = on, true end
  local focus = on and pad.focus or nil
  if focus == self.padFocus then return end
  local last = self.padFocus
  self.padFocus = focus
  if focus and focus.uuiAction == "talent" then
    self:Select(focus)
  elseif last and self.selected == last then
    self:Select(nil)
  end
end

function TL:OnTap(button)
  local action = button and button.uuiAction
  if not action or not self.shown then return end
  if action == "talent" then
    self:TapTalent(button)
    return
  end
  local adv = self.adv
  if action == "close" then
    self:Close()
    return
  elseif action == "advisor" then
    self:SetAdvisor(not self.advisorOpen)
    return
  elseif action == "advice" then
    local saved = TL.Saved()
    saved.off = not saved.off or nil
  elseif action == "context" then
    local data = self:AdvisorData()
    adv.context = data and data.contexts[button.uuiSubject] or adv.context
    adv.buildId = nil
  elseif action == "role" then
    adv.role = self:AdvisorRoles()[button.uuiSubject] or adv.role
    adv.buildId = nil
  elseif action == "build" then
    adv.buildId = button.uuiBuildId or adv.buildId
  end
  if adv then
    local saved = TL.Saved()
    saved.context, saved.role, saved.build = adv.context, adv.role, adv.buildId
  end
  self:Select(nil)
  self:Refresh()
end

-- Build Advisor (modules/talentadvisor.lua rules) ----------------------------------------

function TL:AdvisorData()
  local data = M.TalentAdvisorBuilds
  if type(data) ~= "table" or type(data.builds) ~= "table" then return nil end
  return data
end

function TL:AdvisorClass()
  if self.class then return self.class end
  local ok, _, class = pcall(UnitClass, "player")
  if ok and class then self.class = class end
  return self.class
end

function TL:AdvisorRoles()
  local data = self:AdvisorData()
  return data and data.classRoles and data.classRoles[self:AdvisorClass()] or {}
end

function TL:AdvisorList()
  local data, adv = self:AdvisorData(), self.adv
  local catalog = data and data.catalog and data.catalog[self:AdvisorClass()]
  return catalog and catalog[adv.context] and catalog[adv.context][adv.role] or {}
end

function TL:AdvisorBuild()
  local data = self:AdvisorData()
  local builds = data and data.builds[self:AdvisorClass()]
  return builds and builds[self.adv.buildId]
end

function TL.BackgroundAlias(background)
  if type(background) ~= "string" then return nil end
  background = string.gsub(background, "^.*[/\\]", "")
  background = string.gsub(string.gsub(background, "%.%a+$", ""), "%-%a+$", "")
  local lower = string.lower(background)
  if lower == "paladinretribution" then return "PaladinCombat" end
  if lower == "warlockaffliction" then return "WarlockCurses" end
  if lower == "warlockdemonology" then return "WarlockSummoning" end
  return background
end

function TL:TreeIndex(background)
  local data = self:AdvisorData()
  local trees = data and data.trees and data.trees[self:AdvisorClass()]
  background = TL.BackgroundAlias(background)
  local i
  for i = 1, table.getn(trees or {}) do
    if background and string.lower(trees[i][1]) == string.lower(background) then
      return i, trees[i][2]
    end
  end
  return nil, nil
end

function TL:AdvisorEnsure()
  local adv, data = self.adv, self:AdvisorData()
  if not data then return end
  local function Has(list, value)
    local i
    for i = 1, table.getn(list) do
      if list[i] == value then return true end
    end
    return false
  end
  if not Has(data.contexts or {}, adv.context) then adv.context = data.contexts and data.contexts[1] end
  local roles = self:AdvisorRoles()
  if not Has(roles, adv.role) then adv.role = roles[1] end
  local list = self:AdvisorList()
  if not Has(list, adv.buildId) then adv.buildId = list[1] end
end

function TL:AdvisorValidate(build)
  if not build then return false end
  local found, i, j = {}
  for i = 1, TL.NumTabs() do
    local state = self.panels[i]
    local canonical, expected = self:TreeIndex(state and state.background)
    if canonical then
      found[canonical] = true
      if TL.NumTalents(state.id) ~= expected then return false end
      local code = build.codes and build.codes[canonical] or ""
      if string.len(code) > expected then return false end
      for j = 1, string.len(code) do
        local _, _, _, _, _, maxRank = TL.TalentInfo(state.id, j)
        if not maxRank or (tonumber(string.sub(code, j, j)) or 0) > maxRank then return false end
      end
    end
  end
  return found[1] and found[2] and found[3]
end

function TL:SequenceNext(build)
  local counts, i, j = {}
  for i = 1, table.getn(build.sequence or {}) do
    local _, _, treeText, indexText = string.find(build.sequence[i], "^(%d+):(%d+)$")
    local tree, index = tonumber(treeText), tonumber(indexText)
    local key = tostring(tree) .. ":" .. tostring(index)
    counts[key] = (counts[key] or 0) + 1
    for j = 1, TL.NumTabs() do
      local state = self.panels[j]
      if state and self:TreeIndex(state.background) == tree then
        local _, _, _, _, rank = TL.TalentInfo(state.id, index)
        if (tonumber(rank) or 0) < counts[key] then return tree, index, i end
      end
    end
  end
  return nil, nil, nil
end

-- One mark frame over a talent: ants (`soft`) or the red rim (`wrong`).
function TL:Mark(button, kind)
  local frame = TL.Frame(button, TL.MARKS.level[kind])
  if not frame then return nil end
  TL.Cover(frame, button)
  frame.glow = TL.Texture(frame, "OVERLAY", kind == "soft" and TL.ART.ants or TL.ART.wrong)
  if kind == "soft" then
    TL.AntsCell(frame.glow, 1)
    if frame.glow then pcall(frame.glow.SetAlpha, frame.glow, TL.MARKS.soft.restAlpha) end
  else
    TL.Paint(frame.glow, TL.MARKS.wrong.color)
    if frame.glow then pcall(frame.glow.SetAlpha, frame.glow, TL.MARKS.wrong.alpha) end
  end
  TL.Client.HideObject(frame)
  return frame
end

function TL:LayMarks(button, size)
  local marks = { soft = button.soft, wrong = button.wrong }
  local kind, frame
  for kind, frame in pairs(marks) do
    if frame and frame.glow then
      local grow = TL.S(size * TL.MARKS[kind].grow)
      TL.Client.PlaceMapDrawerObject(frame.glow, "TOPLEFT", frame, "TOPLEFT", -grow, grow)
      TL.Client.PlaceMapDrawerObject(frame.glow, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", grow, -grow, true)
    end
  end
end

function TL:EnsureMarks(button)
  if button.soft then return end
  button.soft = self:Mark(button, "soft")
  button.wrong = self:Mark(button, "wrong")
  self:LayMarks(button, button.laidSize or 0)
end

function TL.AntsCell(texture, frame)
  if not texture then return end
  local g = TL.MARKS.ants
  local unit = g.cell / g.sheet
  local left = math.mod(frame - 1, g.columns) * unit
  local bottom = math.ceil(frame / g.columns) * unit
  pcall(texture.SetTexCoord, texture, left, left + unit, bottom - unit, bottom)
end

function TL.FlipCell(texture, index, crop)
  if not texture then return end
  local cfg = TL.MARKS.next
  local column = math.mod(index - 1, cfg.columns)
  local row = math.floor((index - 1) / cfg.columns)
  local u1, u2 = column / cfg.columns, (column + 1) / cfg.columns
  local v1, v2 = row / cfg.rows, (row + 1) / cfg.rows
  crop = tonumber(crop) or 0
  if crop > 0 then
    local dx, dy = (u2 - u1) * crop, (v2 - v1) * crop
    u1, u2, v1, v2 = u1 + dx, u2 - dx, v1 + dy, v2 - dy
  end
  pcall(texture.SetTexCoord, texture, u1, u2, v1, v2)
end

function TL:ShowNext(button)
  local effect, cfg = self.nextEffect, TL.MARKS.next
  if not effect then return end
  if not button then
    TL.Client.HideObject(effect)
    effect.button = nil
    self.flipPhase = nil
    return
  end
  pcall(effect.SetParent, effect, button)
  TL.Client.PlaceMapDrawerObject(effect, "CENTER", button, "CENTER", 0, 0)
  TL.Client.RaiseMobileJournalObject(effect, button, TL.MARKS.level.next)
  local size = TL.Number(button, "GetWidth")
  local loop = size * cfg.loopScale * (1 - cfg.loopCrop * 2)
  local burst = size * cfg.startScale
  TL.Client.SetObjectSize(effect, loop, loop)
  TL.Client.SetObjectSize(effect.loop, loop, loop)
  TL.Client.SetObjectSize(effect.burst, burst, burst)
  if effect.button ~= button then
    effect.button = button
    self.flipPhase, self.flipCell, self.flipTime = "start", 1, 0
    TL.FlipCell(effect.burst, 1)
    TL.FlipCell(effect.loop, 1, cfg.loopCrop)
    TL.Client.ShowObject(effect.burst)
    TL.Client.HideObject(effect.loop)
  end
  TL.Client.ShowObject(effect)
end

function TL:AdvisorRefresh()
  local adv = self.adv
  if not adv then return end
  local data = self:AdvisorData()
  local softs, wrongs = {}, {}
  adv.softs, adv.wrongs = softs, wrongs
  local n, i
  for n = 1, 3 do
    local state = self.panels[n]
    for i = 1, table.getn(state and state.buttons or {}) do
      local button = state.buttons[i]
      TL.Client.HideObject(button.soft)
      TL.Client.HideObject(button.wrong)
    end
  end
  local nextButton, nextName, nextRank, nextTarget, nextScore
  local status, warning, highlight = "", nil, false
  adv.off = TL.Saved().off and true or false
  if data and adv.off then
    status = TL.L("TA_ADVICE_OFF")
  elseif data then
    self:AdvisorEnsure()
    local build = self:AdvisorBuild()
    if not self:AdvisorValidate(build) then
      status = TL.L("TA_STATUS_UNAVAILABLE")
    else
      local missing, outside = 0, 0
      local seqTree, seqIndex, seqPos = self:SequenceNext(build)
      local primary = tonumber(build.primary) or 1
      for n = 1, TL.NumTabs() do
        local state = self.panels[n]
        local canonical = self:TreeIndex(state.background)
        local code = build.codes and build.codes[canonical] or ""
        for i = 1, TL.NumTalents(state.id) do
          local button = state.buttons[i]
          local name, _, tier, _, rank = TL.TalentInfo(state.id, i)
          local target = i <= string.len(code) and (tonumber(string.sub(code, i, i)) or 0) or 0
          rank = tonumber(rank) or 0
          if button and rank < target then
            self:EnsureMarks(button)
            missing = missing + (target - rank)
            TL.Client.ShowObject(button.soft)
            table.insert(softs, button)
            local score
            if canonical == seqTree and i == seqIndex then
              score = -100000 + (seqPos or 0)
            else
              score = (canonical == primary and 0 or canonical) * 10000 + (tonumber(tier) or 9) * 100 + i
            end
            if button.meets and (not nextScore or score < nextScore) then
              nextButton, nextName, nextRank, nextTarget, nextScore = button, name, rank + 1, target, score
            end
          elseif button and rank > target then
            self:EnsureMarks(button)
            outside = outside + (rank - target)
            TL.Client.ShowObject(button.wrong)
            table.insert(wrongs, button)
          end
        end
      end
      local unspent, level = TL.UnspentPoints(), TL.PlayerLevel()
      if nextButton and unspent > 0 and math.min(51, level - 9) > 0 then
        TL.Client.HideObject(nextButton.soft)
        status, highlight = TL.L("TA_STATUS_NEXT", nextName or "", nextRank, nextTarget), true
      else
        nextButton = nil
        if missing == 0 then
          status = TL.L("TA_STATUS_COMPLETE")
        elseif unspent <= 0 then
          status = TL.L("TA_STATUS_EARN_POINT", level, missing)
        else
          status = TL.L("TA_STATUS_RESPEC")
        end
      end
      if outside > 0 then warning = TL.L("TA_STATUS_OUTSIDE", outside) end
    end
  end
  self:ShowNext(nextButton)
  adv.statusText, adv.warningText, adv.highlight = status, warning, highlight
  -- Controller: open, the panel keeps the focus and B closes it; sliding out,
  -- it is left at once.
  if adv.panel then
    adv.panel.uuiPadModal = self.advisorOpen and TL.CloseAdvisor or nil
    adv.panel.uuiPadBlock = not self.advisorOpen or nil
  end
  if self:AdvisorVisible() and data then
    TL.Client.ShowObject(adv.panel)
    self:DrawAdvisor()
  else
    TL.Client.HideObject(adv.panel)
  end
end

function TL.Choice(button, text, selected, height, size)
  if not button then return end
  local color = TL.Client.MOBILE_JOURNAL.COLOR
  TL.Client.SetMobileJournalSlicesFamily(button.slices, selected and "Tab_Selected" or "Tab_Normal")
  TL.LayFaced(button, height, text, size, selected and color.tabSelected or color.tab)
  TL.Client.ShowObject(button)
end

-- The side panel, top to bottom: title and rule, context row, role row (when
-- the class has more than one role), rule, builds; footer pinned at the bottom.
function TL:DrawAdvisor()
  local spec, adv = TL.SPEC, self.adv
  local color = TL.Client.MOBILE_JOURNAL.COLOR
  local panel, data = adv.panel, self:AdvisorData()
  local pad, w = spec.ADV_PAD, adv.width
  local inner = w - pad * 2
  local y = spec.ADV_TITLE_Y
  TL.Fit(adv.title, TL.L("TA_TITLE"), spec.ADV_TITLE_SIZE, inner, color.heading)
  TL.At(adv.title, pad, y, nil, nil, panel)
  y = y + spec.ADV_TITLE_SIZE + spec.ADV_RULE_GAP
  TL.At(adv.rule, pad, y, inner, spec.ADV_RULE_HEIGHT, panel)
  y = y + spec.ADV_RULE_HEIGHT + spec.ADV_RULE_GAP

  local toggle = adv.toggle
  if toggle then
    local qm, pill = TL.QM, toggle.pill
    TL.At(toggle, pad, y, inner, spec.ADV_TOGGLE_HEIGHT, panel)
    TL.Fit(toggle.label, TL.L("TA_SHOW_ADVICE"), spec.ADV_TOGGLE_SIZE,
      inner - spec.ADV_PILL_WIDTH - spec.ADV_CHOICE_GAP, color.cream)
    TL.Client.PlaceMapDrawerObject(toggle.label, "LEFT", toggle, "LEFT", 0, 0)
    if pill then
      TL.Client.PlaceMapDrawerObject(pill, "RIGHT", toggle, "RIGHT", 0, 0)
      TL.Client.SetObjectSize(pill, TL.S(spec.ADV_PILL_WIDTH), TL.S(spec.ADV_PILL_HEIGHT))
      TL.Show(pill.on, not adv.off)
      TL.Show(pill.off, adv.off)
      TL.Fit(pill.text, adv.off and TL.L("MOBILE_TALENTS_OFF") or TL.L("ON"), spec.ADV_PILL_SIZE,
        spec.ADV_PILL_WIDTH - 10, adv.off and qm.grey or qm.dark)
      TL.Client.PlaceMapDrawerObject(pill.text, "CENTER", pill, "CENTER", 0, 0)
    end
    TL.Client.ShowObject(toggle)
    y = y + spec.ADV_TOGGLE_HEIGHT + spec.ADV_RULE_GAP
  end

  local function Row(buttons, labels, current, values)
    local count = table.getn(labels)
    local bw = (inner - spec.ADV_CHOICE_GAP * (count - 1)) / count
    local i
    for i = 1, table.getn(buttons) do
      local button = buttons[i]
      if labels[i] then
        TL.At(button, pad + (i - 1) * (bw + spec.ADV_CHOICE_GAP), y, bw, spec.ADV_CHOICE_HEIGHT, panel)
        TL.Choice(button, labels[i], values[i] == current, spec.ADV_CHOICE_HEIGHT, spec.ADV_CHOICE_SIZE)
      else
        TL.Client.HideObject(button)
      end
    end
    y = y + spec.ADV_CHOICE_HEIGHT + spec.ADV_CHOICE_GAP
  end
  local contexts, labels = data.contexts or {}, {}
  local i
  for i = 1, table.getn(contexts) do labels[i] = TL.L("TA_CONTEXT_" .. contexts[i]) end
  Row(adv.contextButtons, labels, adv.context, contexts)
  local roles = self:AdvisorRoles()
  if table.getn(roles) > 1 then
    labels = {}
    for i = 1, table.getn(roles) do labels[i] = TL.L("TA_ROLE_" .. roles[i]) end
    Row(adv.roleButtons, labels, adv.role, roles)
  else
    for i = 1, table.getn(adv.roleButtons) do TL.Client.HideObject(adv.roleButtons[i]) end
  end
  y = y + spec.ADV_SECTION_GAP - spec.ADV_CHOICE_GAP
  TL.At(adv.listRule, pad, y, inner, spec.ADV_RULE_HEIGHT, panel)
  y = y + spec.ADV_RULE_HEIGHT + spec.ADV_SECTION_GAP

  -- Footer first, from the bottom up, so the build rows stop above it.
  local bottom = adv.height - spec.ADV_BOTTOM_PAD
  local warnH = 0
  if adv.warningText then
    warnH = TL.Wrap(adv.warning, adv.warningText, spec.ADV_TEXT_SIZE, inner, color.failed)
    bottom = bottom - warnH
    TL.At(adv.warning, pad, bottom, nil, nil, panel)
    bottom = bottom - spec.ADV_FOOTER_GAP
  end
  TL.Show(adv.warning, adv.warningText and true or false)
  local statusH = TL.Wrap(adv.status, adv.statusText or "", spec.ADV_STATUS_SIZE, inner,
    adv.highlight and color.heading or color.cream)
  bottom = bottom - statusH
  TL.At(adv.status, pad, bottom, nil, nil, panel)
  bottom = bottom - spec.ADV_FOOTER_GAP
  -- No marks, no legend.
  if not adv.off then
    local legendH = TL.Wrap(adv.legend, TL.L("TA_LEGEND"), spec.ADV_TEXT_SIZE, inner, color.cream)
    bottom = bottom - legendH
    TL.At(adv.legend, pad, bottom, nil, nil, panel)
  else
    bottom = bottom + spec.ADV_FOOTER_GAP
  end
  TL.Show(adv.legend, not adv.off)
  bottom = bottom - spec.ADV_FOOTER_GAP - spec.ADV_RULE_HEIGHT
  TL.At(adv.footRule, pad, bottom, inner, spec.ADV_RULE_HEIGHT, panel)
  bottom = bottom - spec.ADV_FOOTER_GAP

  local list = self:AdvisorList()
  local builds = data.builds[self:AdvisorClass()] or {}
  for i = 1, table.getn(adv.rows) do
    local row, id = adv.rows[i], list[i]
    local fits = y + spec.ADV_ROW_HEIGHT <= bottom
    if row and id and builds[id] and fits then
      local selected = id == adv.buildId
      row.uuiBuildId = id
      TL.At(row, pad, y, inner, spec.ADV_ROW_HEIGHT, panel)
      TL.Client.SetMobileJournalSlicesFamily(row.slices, selected and "Row_Selected" or "Row_Normal")
      TL.Client.PlaceMobileJournalSlices(row.slices, row, TL.S(spec.ADV_ROW_HEIGHT))
      local build = builds[id]
      local textW = inner - spec.ADV_ROW_TEXT_X * 2
      local splitW = TL.Fit(row.split, tostring(build.split or ""), spec.ADV_ROW_SIZE, textW / 2, color.muted)
      TL.Client.SetObjectSize(row.split, TL.S(splitW + 4))
      TL.Client.PlaceMapDrawerObject(row.split, "RIGHT", row, "RIGHT", -TL.S(spec.ADV_ROW_TEXT_X), 0)
      TL.Fit(row.label, TL.L(build.label), spec.ADV_ROW_SIZE, textW - splitW - spec.ADV_ROW_SPLIT_GAP,
        selected and color.tabSelected or color.tab)
      TL.Client.PlaceMapDrawerObject(row.label, "LEFT", row, "LEFT", TL.S(spec.ADV_ROW_TEXT_X), 0)
      TL.Client.ShowObject(row)
      y = y + spec.ADV_ROW_HEIGHT + spec.ADV_ROW_GAP
    else
      TL.Client.HideObject(row)
    end
  end
end

-- Marks: ants playhead, the soft breathe, the red pulse and the `next`
-- flipbook, all stepped by elapsed time (no animation system here).
function TL:Animate()
  local adv = self.adv
  if not adv or not self.shown then return end
  self:StepSlide()
  local now = TL.Now()
  local elapsed = now - (self.animAt or now)
  self.animAt = now
  if elapsed <= 0 then return end
  if elapsed > 0.25 then elapsed = 0.25 end
  local marks = TL.MARKS
  local i

  local soft = marks.soft
  self.antsTime = (self.antsTime or 0) + elapsed
  local step = false
  while self.antsTime >= soft.antsInterval do
    self.antsTime = self.antsTime - soft.antsInterval
    self.antsFrame = (self.antsFrame or 1) + 1
    if self.antsFrame > marks.ants.frames then self.antsFrame = 1 end
    step = true
  end
  self.softTime = math.mod((self.softTime or 0) + elapsed, soft.pulsePeriod)
  local p = self.softTime / soft.pulsePeriod
  local alpha = soft.pulseMin + (soft.pulseMax - soft.pulseMin) * TL.EaseInOutCubic(p < 0.5 and p * 2 or (1 - p) * 2)
  for i = 1, table.getn(adv.softs or {}) do
    local glow = adv.softs[i].soft and adv.softs[i].soft.glow
    if glow then
      pcall(glow.SetAlpha, glow, alpha)
      if step then TL.AntsCell(glow, self.antsFrame) end
    end
  end

  local wrong = marks.wrong
  self.wrongTime = math.mod((self.wrongTime or 0) + elapsed, wrong.pulsePeriod)
  p = self.wrongTime / wrong.pulsePeriod
  alpha = wrong.pulseMin + (wrong.pulseMax - wrong.pulseMin) * TL.EaseInOutCubic(p < 0.5 and p * 2 or (1 - p) * 2)
  for i = 1, table.getn(adv.wrongs or {}) do
    local glow = adv.wrongs[i].wrong and adv.wrongs[i].wrong.glow
    if glow then pcall(glow.SetAlpha, glow, alpha) end
  end

  local effect, cfg = self.nextEffect, marks.next
  if not effect or not self.flipPhase then return end
  local burst = self.flipPhase == "start"
  local interval = (burst and cfg.startDuration or cfg.loopDuration) / cfg.frames
  self.flipTime = self.flipTime + elapsed
  while self.flipTime >= interval do
    self.flipTime = self.flipTime - interval
    self.flipCell = self.flipCell + 1
    if self.flipCell > cfg.frames then
      self.flipCell = 1
      if burst then
        self.flipPhase, self.flipTime = "loop", 0
        TL.Client.HideObject(effect.burst)
        TL.Client.ShowObject(effect.loop)
        TL.FlipCell(effect.loop, 1, cfg.loopCrop)
        return
      end
    end
    if burst then
      TL.FlipCell(effect.burst, self.flipCell)
    else
      TL.FlipCell(effect.loop, self.flipCell, cfg.loopCrop)
    end
  end
end

-- Open and close ---------------------------------------------------------------------

function TL:EnsureBuilt()
  if self.built then return true end
  if self.buildFailed then return false end
  local ok, built = pcall(self.Build, self)
  if not ok or not built then
    self.buildFailed = true
    self.buildError = not ok and tostring(built) or nil
    if self.root then TL.Client.HideObject(self.root) end
    return false
  end
  self.built = true
  local saved = TL.Saved()
  saved.open = nil -- was the advisor's open state; it now starts closed
  if self.adv then
    self.adv.context, self.adv.role, self.adv.buildId = saved.context, saved.role, saved.build
  end
  return true
end

function TL:Open()
  if not self:EnsureBuilt() then return false end
  self.opens = self.opens + 1
  if not self.shown then
    self.shown = true
    -- The advisor starts closed on every open (user request 2026-12-02).
    self.advisorOpen, self.advSlide, self.advAnim = false, 0, nil
    TL.Client.ShowObject(self.root)
    TL.Client.RaiseMobileJournal(self.root)
    local native = getglobal("TalentFrame")
    if native and native.IsShown and native:IsShown() then TL.Call("HideUIPanel", native) end
  end
  self.animAt = nil
  local ok, err = pcall(self.Refresh, self)
  if not ok then
    self.errors = self.errors + 1
    self.lastError = tostring(err)
  end
  return true
end

function TL:Close()
  if not self.shown then return end
  self:Select(nil)
  self.shown, self.padFocus = false, nil
  TL.Client.HideObject(self.root)
end

-- True when the fullscreen window handled it; false leaves the native one.
function TL.Toggle()
  if TL.shown then
    TL:Close()
    return true
  end
  return TL:Open()
end

-- ToggleTalentFrame opens this window too (the client's own talent prompts).
function TL.HookToggle()
  local original = getglobal("ToggleTalentFrame")
  if type(original) ~= "function" or TL.hooked then return end
  TL.hooked = true
  local wrapped = function(a, b, c)
    if TL.Toggle() then return end
    return original(a, b, c)
  end
  if type(setglobal) == "function" then
    setglobal("ToggleTalentFrame", wrapped)
  elseif _G then
    _G.ToggleTalentFrame = wrapped
  end
end

TL.ticker = CreateFrame("Frame")
TL.ticker:RegisterEvent("PLAYER_LOGIN")
TL.ticker:RegisterEvent("CHARACTER_POINTS_CHANGED")
TL.ticker:RegisterEvent("SPELLS_CHANGED")
TL.ticker:RegisterEvent("PLAYER_LEVEL_UP")
-- Handler arguments differ by client (emberveil-lua-api.md): the event is the
-- second argument or the `event` global.
TL.ticker:SetScript("OnEvent", function(_, name)
  if (name or event) == "PLAYER_LOGIN" then
    pcall(TL.HookToggle)
    return
  end
  TL.dirty = true
end)
TL.ticker:SetScript("OnUpdate", function()
  if not TL.shown then return end
  -- Every frame: a press right after a D-pad move finds the talent read.
  local followed, why = pcall(TL.FollowPad, TL)
  if not followed then
    TL.errors = TL.errors + 1
    TL.lastError = tostring(why)
  end
  local now = TL.Now()
  if now - (TL.ticker.last or 0) < TL.REFRESH_INTERVAL then return end
  TL.ticker.last = now
  if TL.dirty or now - (TL.refreshedAt or 0) >= 1 then
    local ok, err = pcall(TL.Refresh, TL)
    if not ok then
      TL.errors = TL.errors + 1
      TL.lastError = tostring(err)
    end
  end
end)
