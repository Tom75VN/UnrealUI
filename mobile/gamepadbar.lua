-- unrealUI :: mobile/gamepadbar.lua
--
-- Both clients (desktop: modules/gamepadhost.lua stands in for the mobile
-- table, `bar.M.desktop`): the action bar shown while the last input came from a
-- controller (user decision 2026-12-05, .claude/reference/gamepad.md section
-- 12; art and geometry from sections 2, 7 and 8). Nothing held it shows the
-- basic actions of WoW Forever's default bar and four D-pad spells; holding
-- LT, RT, RB or LT + RT shows that spell page (bindings: gamepadbinds.lua).
-- A tap of RB targets the nearest enemy (LB's tap is a binding).
-- LB + LT is the pet bar, LB + RT the stances / forms.
--
-- Two states. bar.bound: a controller is connected and the setting is on, so
-- the pad bindings and four-page wrapping apply, touching or not (the first
-- pad press must already do the right thing). bar.active: bound, and the
-- client says the last input was the controller (IsGamepadActive; on Android
-- it turned on and off with GAMEPAD_ACTIVE_CHANGED, emulator 2026-12-05).
-- While active the touch spell arc, its extra buttons, the page buttons and
-- Jump / Target are placed off screen (hudarc.lua, hudextra.lua,
-- pagebuttons.lua read bar.active); touch input brings them back (a Shift
-- keyboard shortcut does not, see bar.InUse). This also
-- happens in combat: no widget method is protected on this client (official
-- documentation, Protected functions; NOT_TESTED in combat).
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUI or not UnrealUI.Gamepad
  or not (UnrealUIMobile or UnrealUI.padHost) then return end

local U = UnrealUI

local bar = {
  M = UnrealUIMobile or UnrealUI.padHost,
  TEXTURES = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\",
  scale = 1.6,          -- Forever units (expanded bar) to UIParent units
  zoom = 1.265,         -- whole bar, help line included (user: +15%, then +10%)
  bottom = 8,           -- screen edge to the help line
  margin = 60,          -- screen side to a half's outer edge (bar units)
  legendHeight = 20,
  lift = 16,            -- slots and shoulders up, off the help line (bar units)
  slotGlyph = 32,       -- button glyph at a slot's top right (Forever units)
  rowGlyph = 25.5,      -- glyphs over a page number, and LB + RT over the forms slot
  pages = 4,
  strips = 5,           -- pieces of a round icon (roundbuttons.lua round.Rect)
  iconShare = 0.92,     -- round icon / ring: its edge stays under the metal
  stripReach = 1.052,   -- the pieces' corners / that icon: on the metal, 0.97 of the ring
  period = 0.2,         -- s between button refreshes (stock range check rate)
  slow = 1,             -- s between glyph style and API lookups
  settle = 2,           -- no binding writes this long after load
  flash = 0.15,
  combo = 0.07,         -- s one trigger waits for the other, see bar.Settle
  tap = 0.2,            -- s RB may stay down and still be a tap
  drawn = "",           -- the hold last painted (bar.Update)
  tapping = nil,        -- RB is down and may still be a tap
  buttons = {},
  tabs = {},
  legend = {},
  shoulderPressed = {},
  shoulderGlyphs = {},
  down = {},            -- hold buttons seen pressed
  hold = "",            -- held now
  applied = "",         -- the hold page and bindings follow (bar.Turn)
  shown = "",           -- the hold the bar draws
  since = nil,          -- first frame that saw a hold that waits
  bound = false,
  active = false,
  -- B / X / LB+RB+A context (bar.ReadContext, gamepadbinds.lua Wanted).
  ctx = { esc = false, attack = false, sit = false, pet = false, auto = false,
    forms = false, stance = false },
  castUntil = 0,        -- a cast runs until (SPELLCAST_* events)
  channelUntil = 0,
  melee = false,        -- melee auto attack on (PLAYER_ENTER / LEAVE_COMBAT)
  flashRate = 0.4,      -- s per half of X's attack flash (stock attack button)
  xIndex = 3,           -- bar.layout index of X
}
bar.M.gamepadBar = bar
-- The glow follows the client's pad cursor only with controller support on.
if bar.M.padGlow then bar.M.padGlow.Hook() end

-- gamepad.md section 2: centre offsets and sizes of the expanded bar; L3 / R3
-- sit outside the diamonds (section 12). DL / DR and X / B stand 4-5 further
-- out than Forever's, room for the glyph at each slot's top right corner.
-- L3 / R3 stand 18 clear of their neighbours (user 2026-12-13), reaching into
-- the side margin: `reach` is kept, so no other button moves.
bar.layout = {
  { id = "A",  x =   70, y = -23, size = 40, round = true },
  { id = "DD", x =  -75, y = -23, size = 38 },
  { id = "X",  x =   27, y =   0, size = 40, round = true },
  { id = "Y",  x =   70, y =  23, size = 40, round = true },
  { id = "B",  x =  113, y =   0, size = 40, round = true },
  { id = "DL", x = -123, y =   0, size = 38 },
  { id = "DU", x =  -75, y =  23, size = 38 },
  { id = "DR", x =  -27, y =   0, size = 38 },
  { id = "LS", x = -176, y =  -4, size = 32, round = true, stick = true },
  { id = "RS", x =  167, y =  -4, size = 32, round = true, stick = true },
}

-- The cross bar is split so the middle of the screen stays empty (user
-- 2026-12-05): what lies left of its centre hangs from the left side of the
-- screen, the rest from the right. `reach` is each half's outer edge from that
-- centre. The four page numbers stay in the middle, at the bottom, `tabY` from
-- the middle of the bar (Forever units; their glyphs sit 20 above).
bar.reach = { left = 180, right = 169 }
bar.tabY = -48
-- Page number `n`'s centre, the space between the two glyphs of LT + RT, and the
-- glyphs' centre over the number's (Forever units). Desktop sets its own
-- (modules/gamepadhost.lua PlaceBar), and `helpY`, its help line's row.
bar.pairGap, bar.glyphUp = 26, 20
function bar.TabX(n)
  return (n - 2.5) * 40
end
-- Help entries of these buttons go under the left half.
bar.leftHand = { DU = true, DD = true, DL = true, DR = true, LS = true,
  LB = true, LT = true, BACK = true }

-- WoW Forever's targeting shoulders beside the page tabs (section 2): green on
-- the LB side, red on the RB side. Forever's 50x45 art looked low resolution,
-- so it is redrawn at 3x (tools/make_mobile_shoulders.py): pixel rects in
-- gamepad-shoulders (512x512). Centre offsets from its anchors (BOTTOM corner
-- at +-108, 42; size 50x45).
bar.shoulderWidth, bar.shoulderHeight = 50, 45
bar.shoulders = {
  { id = "LB", x = -133, y = 64.5, back = { 0, 150, 0, 135 },
    icon = { 152, 302, 137, 272 }, pressed = { 304, 454, 0, 135 } },
  { id = "RB", x = 133, y = 64.5, back = { 152, 302, 0, 135 },
    icon = { 304, 454, 137, 272 }, pressed = { 0, 150, 137, 272 } },
}

-- Pixel rects { left, right, top, bottom } in gamepad-slots (2048x1024),
-- gamepad.md section 8.
bar.slotArt = {
  round = {
    border = { 1021, 1085, 1, 65 }, pressed = { 1021, 1085, 67, 131 },
    selected = { 919, 999, 385, 465 }, shadow = { 919, 1007, 205, 293 },
  },
  square = {
    border = { 1549, 1613, 67, 131 }, pressed = { 1615, 1679, 67, 131 },
    selected = { 919, 999, 467, 547 }, shadow = { 919, 1007, 295, 383 },
  },
}
bar.blank = { 919, 983, 681, 745 }   -- circleslot-blank-normal, under L3 / R3
bar.emptyDpad = {
  DU = { 1153, 1217, 925, 989 }, DD = { 1813, 1877, 67, 131 },
  DL = { 1153, 1217, 265, 329 }, DR = { 1153, 1217, 595, 659 },
}
bar.emptyFace = {
  xbox = {
    A = { 1681, 1745, 1, 65 }, B = { 1087, 1151, 67, 131 },
    X = { 1087, 1151, 397, 461 }, Y = { 1087, 1151, 727, 791 },
  },
  playstation = {
    A = { 1021, 1085, 595, 659 }, B = { 1021, 1085, 265, 329 },
    X = { 1021, 1085, 925, 989 }, Y = { 1351, 1415, 1, 65 },
  },
}
-- Switch reverses the face letters (section 8, "Reverse"); it has no empty
-- slot art of its own.
bar.emptyFace.switch = {
  A = bar.emptyFace.xbox.B, B = bar.emptyFace.xbox.A,
  X = bar.emptyFace.xbox.Y, Y = bar.emptyFace.xbox.X,
}

-- Button glyphs (ForeverFrameXML atlas map, "-normal" atlases). RSH / RSV:
-- the right stick's left-right and up-down glyphs (normal state, picked off
-- the sheets 2026-12-13); drawn on one spot they make its 4-way glyph.
bar.glyphs = {
  xbox = { file = "gamepad-glyphs-xbox", width = 1024,
    A = { 625, 701, 1, 76 }, B = { 1, 77, 78, 153 },
    X = { 1, 77, 463, 538 }, Y = { 1, 77, 848, 923 },
    DU = { 547, 623, 232, 307 }, DD = { 547, 623, 155, 230 },
    DL = { 937, 1013, 155, 230 }, DR = { 157, 233, 925, 1000 },
    LB = { 547, 623, 540, 615 }, RB = { 547, 623, 925, 1000 },
    LT = { 937, 1013, 540, 615 }, RT = { 937, 1013, 617, 692 },
    LS = { 547, 623, 386, 461 }, RS = { 703, 779, 463, 538 },
    RSH = { 781, 857, 848, 923 }, RSV = { 469, 545, 617, 692 },
    DPAD = { 157, 233, 155, 230 },
    START = { 235, 311, 617, 692 }, BACK = { 703, 779, 694, 769 },
  },
  playstation = { file = "gamepad-glyphs-playstation", width = 2048,
    A = { 1, 77, 617, 692 }, B = { 1, 77, 232, 307 },
    X = { 79, 155, 1, 76 }, Y = { 79, 155, 386, 461 },
    DU = { 391, 467, 617, 692 }, DD = { 157, 233, 540, 615 },
    DL = { 157, 233, 925, 1000 }, DR = { 391, 467, 232, 307 },
    LB = { 937, 1013, 540, 615 }, RB = { 1327, 1403, 1, 76 },
    LT = { 937, 1013, 925, 1000 }, RT = { 1717, 1793, 1, 76 },
    LS = { 703, 779, 463, 538 }, RS = { 859, 935, 1, 76 },
    RSH = { 781, 857, 78, 153 }, RSV = { 781, 857, 617, 692 },
    DPAD = { 157, 233, 155, 230 },
    START = { 547, 623, 155, 230 }, BACK = { 547, 623, 925, 1000 },
  },
  switch = { file = "gamepad-glyphs-switch", width = 1024,
    A = { 469, 545, 155, 230 }, B = { 79, 155, 925, 1000 },
    X = { 157, 233, 463, 538 }, Y = { 859, 935, 155, 230 },
    DU = { 79, 155, 155, 230 }, DD = { 1, 77, 386, 461 },
    DL = { 1, 77, 617, 692 }, DR = { 625, 701, 78, 153 },
    LB = { 625, 701, 309, 384 }, RB = { 313, 389, 386, 461 },
    LT = { 703, 779, 771, 846 }, RT = { 937, 1013, 771, 846 },
    LS = { 469, 545, 540, 615 }, RS = { 859, 935, 617, 692 },
    RSH = { 547, 623, 540, 615 }, RSV = { 547, 623, 848, 923 },
    DPAD = { 937, 1013, 1, 76 },
    START = { 235, 311, 540, 615 }, BACK = { 859, 935, 232, 307 },
  },
}

-- The held pages, in page order, and the glyphs of what holds each.
bar.holds = { "LT", "RT", "RB", "LT+RT" }
bar.holdPage = { LT = 1, RT = 2, RB = 3, ["LT+RT"] = 4 }
bar.holdGlyphs = { { "LT" }, { "RT" }, { "RB" }, { "LT", "RT" } }
bar.holdButtons = { LT = true, RT = true, LB = true, RB = true }

-- LB held: Forever's friendly targeting bar (FriendlyTargetingActionBar.lua).
-- D-pad: party 1-4 in its class colour under a numeral; A self, X pet, B the
-- target's target (not the player) as round portraits under a ring; Y the
-- target's next raid marker. L3 and R3 stay empty. Rects in gamepad-targeting
-- (512x256).
bar.friendly = {
  DU = { unit = "party1", mark = { 1, 73, 149, 221 } },
  DR = { unit = "party2", mark = { 149, 221, 75, 147 } },
  DD = { unit = "party3", mark = { 149, 221, 149, 221 } },
  DL = { unit = "party4", mark = { 75, 147, 1, 73 } },
  A = { unit = "player", portrait = true },
  X = { unit = "pet", portrait = true },
  B = { unit = "targettarget", portrait = true, notPlayer = true },
  Y = { marker = true },
}
bar.raidIcons = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
bar.friendlyRing = { 223, 287, 75, 139 }   -- gamepad-targeting-overlay

-- Icons of the basic actions shown with nothing held.
bar.fixed = { A = "hud-jump", X = "gossip-interact",
  B = "gamepad-b", LS = "qa-autorun", RS = "qa-look-back" }

-- The main actions as shown where a page carries them in place of slots (the
-- shortcut screen draws the taken buttons greyed with these).
bar.takenIcons = { A = "hud-jump", X = "gossip-interact", Y = "pad-y-inspect",
  B = "gamepad-b" }

-- Help line: with nothing held, with LB alone, and none on a held page.
bar.help = {
  -- `also`: a second button held with the first (two glyphs, as the page
  -- numbers). With a pet out, nothing else tells that LB + LT is its bar.
  none = { { "LB", key = "GAMEPAD_ALLY_PARTY" },
    { "LB", also = "LT", key = "GAMEPAD_PET_BAR", pet = true },
    { "BACK", key = "GAMEPAD_BAGS_MAP" }, { "RB", key = "GAMEPAD_ENEMY" },
    { "RS" }, { "START", key = "GAMEPAD_MENU_RADIAL" } },
  page = {},
  LB = { { "DU", key = "GAMEPAD_PARTY_ALL" }, { "A", key = "GAMEPAD_SELF" },
    { "X", key = "GAMEPAD_PET" }, { "B", key = "GAMEPAD_TOT" },
    { "Y", key = "GAMEPAD_RAID_MARK" },
    { "LT", key = "GAMEPAD_PET_BAR", pet = true } },
  -- LB + RT: the icons say it all.
  stance = {},
  -- LB + LT with a pet: slots 1-3 are the same for every pet.
  pet = { { "A", key = "GAMEPAD_PET_ATTACK" }, { "DD", key = "GAMEPAD_PET_FOLLOW" },
    { "X", key = "GAMEPAD_PET_STAY" }, { "RT", key = "GAMEPAD_PET_AUTOCAST" } },
  petauto = { { "RT", key = "GAMEPAD_PET_AUTOCAST" } },
}
bar.commands = {
  TARGETNEARESTENEMY = "GAMEPAD_ENEMY", TARGETNEARESTFRIEND = "GAMEPAD_FRIEND",
  TARGETSELF = "GAMEPAD_SELF", ASSISTTARGET = "GAMEPAD_ASSIST",
  CAMERAZOOM = "GAMEPAD_FLIP_ZOOM", TOGGLEAUTORUN = "GAMEPAD_AUTORUN",
  TOGGLEGAMEMENU = "GAMEPAD_MENU", OPENALLBAGS = "GAMEPAD_BAGS",
}

local function Call(object, method, a, b, c, d, e)
  local fn = object and object[method]
  if not fn then return false end
  local ok, r1, r2, r3 = pcall(fn, object, a, b, c, d, e)
  if ok then return true, r1, r2, r3 end
  return false
end

local function Api(name, a)
  local fn = U.G(name)
  if type(fn) ~= "function" then return false end
  if a == nil then return pcall(fn) end
  return pcall(fn, a)
end

local function Truthy(value)
  return value and value ~= 0 and true or false
end

-- Read-only action queries, looked up once a second instead of on every
-- call (U.G is a pcall of its own). UseAction / PlaceAction stay looked up
-- at press time: actionpress.lua wraps them.
bar.queries = { "GetActionTexture", "IsUsableAction", "IsActionInRange",
  "IsCurrentAction", "IsAutoRepeatAction", "IsConsumableAction",
  "GetActionCount", "GetActionCooldown", "GetPetActionInfo",
  "GetPetActionCooldown", "GetPetActionsUsable", "GetShapeshiftFormInfo",
  "GetShapeshiftFormCooldown" }
bar.api = {}

function bar.Resolve()
  local n
  for n = 1, table.getn(bar.queries) do
    local fn = U.G(bar.queries[n])
    bar.api[bar.queries[n]] = type(fn) == "function" and fn or nil
  end
end

local function Query(name, a)
  local fn = bar.api[name]
  if not fn then return false end
  return pcall(fn, a)
end

-- Art ------------------------------------------------------------------------------

function bar.Crop(tex, file, width, rect)
  tex:SetTexture(bar.TEXTURES .. file)
  tex:SetTexCoord(rect[1] / width, rect[2] / width, rect[3] / 1024, rect[4] / 1024)
end

function bar.SlotArt(tex, rect)
  bar.Crop(tex, "gamepad-slots", 2048, rect)
end

function bar.Glyph(tex, id)
  local set = bar.glyphs[bar.family or bar.GlyphStyle() or "xbox"]
  bar.Crop(tex, set.file, set.width, set[id])
end

-- The smallest side a glyph is drawn at: 66 on a 941 high screen
-- (.claude/rules/unreal-ui.md: never smaller). In `region`'s units when given
-- (a frame), else UIParent's.
function bar.GlyphSide(region)
  local height = bar.M.desktop and bar.M.ScreenHeight() or tonumber(UIParent:GetHeight())
  local side = (height or 768) * 66 / 941
  if region then
    local _, own = Call(region, "GetEffectiveScale")
    local _, root = Call(UIParent, "GetEffectiveScale")
    own, root = tonumber(own), tonumber(root)
    if own and root and own > 0 then side = side * root / own end
  end
  return side
end

function bar.Font(frame, size)
  local fs = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  local ok, path = Call(fs, "GetFont")
  if ok and path then Call(fs, "SetFont", path, size, "OUTLINE") end
  return fs
end

local function Sized(tex, parent, size, x, y)
  tex:SetWidth(size)
  tex:SetHeight(size)
  tex:ClearAllPoints()
  tex:SetPoint("CENTER", parent, "CENTER", x or 0, y or 0)
end

-- Centres `region` at `x` (Forever units from the cross bar's centre) on its
-- half of the screen, `y` bar units (plus bar.lift) above the bar's middle.
function bar.Place(region, x, y)
  local s = bar.scale
  y = y + bar.lift
  if x < 0 then
    region:SetPoint("CENTER", bar.frame, "LEFT",
      bar.margin + (bar.reach.left + x) * s, y)
  else
    region:SetPoint("CENTER", bar.frame, "RIGHT",
      (x - bar.reach.right) * s - bar.margin, y)
  end
end

-- Round icons are a few overlapping rectangles whose corners lie under the
-- ring, as the touch HUD's (roundbuttons.lua round.Rect), made on `parent`
-- around `button`.
function bar.Strips(parent, button, size)
  local st = {}
  local n
  for n = 1, bar.strips do
    local hw, hh = bar.M.roundButtons.Rect(n, bar.strips, size / 2 * bar.stripReach)
    local tex = parent:CreateTexture(nil, "ARTWORK")
    tex:SetWidth(hw * 2)
    tex:SetHeight(hh * 2)
    tex:SetPoint("TOP", button, "CENTER", 0, hh)
    tex.uuiCoord = { 0.5 - hw / size * 0.84, 0.5 + hw / size * 0.84,
      0.5 - hh / size * 0.84, 0.5 + hh / size * 0.84 }
    tex.uuiRect = { 0, hh, hw * 2, hh * 2 }   -- see bar.Fit
    table.insert(st, tex)
  end
  return st
end

-- Pages ----------------------------------------------------------------------------
--
-- Every page has its icons in a container of its own (a view), kept painted
-- in the background one button per frame (bar.Warm). Turning a page hides one
-- container and shows another: no icon is re-textured in that frame (user
-- 2026-12-05: LT, RT and RB pages hitched when they appeared). Views: 0 =
-- nothing held, 1-4 = the held pages, 5 = the pet bar (LB + LT), 6 = the
-- stances (LB + RT); -1 (friendly bar) has none.

bar.views = {}
bar.viewCount = 7
bar.petView = 5
bar.stanceView = 6
bar.fixedPath = {}

-- The icon regions of one button inside a view: pieces for a round slot, one
-- texture inset in the slot art for a square one (follows its pressed size).
function bar.Icons(view, button)
  local s = bar.scale
  local set = { path = false }
  if button.spec.round then
    set.regions = bar.Strips(view, button, button.spec.size * bar.iconShare * s)
  else
    local icon = view:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", button.empty, "TOPLEFT", 3 * s, -3 * s)
    icon:SetPoint("BOTTOMRIGHT", button.empty, "BOTTOMRIGHT", -3 * s, 3 * s)
    icon.uuiCoord = { 0.08, 0.92, 0.08, 0.92 }
    set.regions = { icon }
  end
  return set
end

-- A round icon follows its ring, smaller and lower while pressed, so its edge
-- never shows past it. A square one is anchored to the slot art and follows.
function bar.Fit(set, button)
  if not button.spec.round then return end
  local down = button.uuiDown and true or false
  if (set.down or false) == down then return end
  set.down = down
  local k = down and (button.spec.size - 4) / button.spec.size or 1
  local y = down and -2 * bar.scale or 0
  local n
  for n = 1, table.getn(set.regions) do
    local tex = set.regions[n]
    local r = tex.uuiRect
    tex:SetWidth(r[3] * k)
    tex:SetHeight(r[4] * k)
    tex:ClearAllPoints()
    tex:SetPoint("TOP", button, "CENTER", r[1] * k, r[2] * k + y)
  end
end

function bar.SetIcon(set, path)
  if path == set.path then return end
  set.path = path
  local n
  for n = 1, table.getn(set.regions) do
    local tex = set.regions[n]
    if path then
      tex:SetTexture(path)
      local c = tex.uuiCoord
      tex:SetTexCoord(c[1], c[2], c[3], c[4])
      tex:Show()
    else
      tex:Hide()
    end
  end
end

function bar.Tint(set, r, g, b)
  local key = r + g * 10 + b * 100
  if key == set.tint then return end
  set.tint = key
  local n
  for n = 1, table.getn(set.regions) do
    set.regions[n]:SetVertexColor(r, g, b)
  end
end

-- The container of view `key`, made hidden between the buttons and their
-- borders; its icon sets are made by bar.Paint.
function bar.View(key)
  local view = bar.views[key]
  if view then return view end
  view = CreateFrame("Frame", nil, bar.frame)
  view:SetAllPoints(bar.frame)
  view:SetFrameLevel(bar.buttons[1]:GetFrameLevel() + 1)
  Call(view, "EnableMouse", false)
  view:Hide()
  view.sets = {}
  bar.views[key] = view
  return view
end

-- The hold that carries the main actions (A jump, X interact, Y target menu, B
-- cancel): "" or a held page ("Main actions page" setting), and its view.
function bar.BasicHold()
  return bar.M.gamepadBinds.Basic()
end

function bar.BasicView()
  return bar.holdPage[bar.M.gamepadBinds.Basic()] or 0
end

-- "Main actions page" setting: nil / "" = nothing held. The bindings follow at
-- once (a group of their own, gamepadbinds.lua Sync); the icons on the next
-- refresh.
function bar.MainPage()
  local hold = bar.M.gamepadBinds.Basic()
  return hold ~= "" and hold or nil
end

function bar.SetMainPage(value)
  bar.M.gamepadBinds.SetBasic(value)
  -- The next refresh paints it (the other views follow one button a frame,
  -- bar.Warm), and the bindings are written once the settings window is shut.
  bar.dirty = true
  if bar.M.padAssign and bar.M.padAssign.Forget then bar.M.padAssign.Forget() end
end

-- The view of what is drawn now.
function bar.ViewKey()
  if bar.Friendly() then return -1 end
  if bar.Pet() then return bar.petView end
  if bar.Stance() then return bar.stanceView end
  return bar.holdPage[bar.shown] or 0
end

-- Action slot of button `index` in view `key`, or nil for a basic action.
-- Page 1 follows the stance bar (hudextra.lua).
function bar.ViewSlot(key, index)
  local binds = bar.M.gamepadBinds
  if key == 0 then return binds.MainSlot(bar.layout[index].id) end
  -- The pet bar has no action slots: the client's BONUSACTIONBUTTON bindings
  -- fire its actions (CastPetAction is protected, modules/petbar.lua).
  if key == bar.petView or key == bar.stanceView then return nil end
  if key < 1 then return nil end
  -- The page that carries the main actions: its A / X / Y / B are those, not
  -- slots (its old slots keep their spells, hidden and unused).
  if key == bar.BasicView() and binds.Moved(bar.layout[index].id) then return nil end
  -- Same slots as the HUD page `key` (hudextra.lua PageSlot: 10 per page).
  if bar.M.hudExtra then return bar.M.hudExtra.PageSlot(key, index) end
  if bar.M.PageSlot then return bar.M.PageSlot(key, index) end
  if key == 1 then return index end
  return (key - 1) * 10 + index
end

-- Icon tint of a filled slot: r, g, b, out of range.
function bar.Look(slot)
  local _, usable, noMana = Query("IsUsableAction", slot)
  local _, range = Query("IsActionInRange", slot)
  if range == 0 then return 1, 0.35, 0.35, true end
  if not Truthy(usable) then
    if Truthy(noMana) then return 0.5, 0.5, 1, false end
    return 0.4, 0.4, 0.4, false
  end
  return 1, 1, 1, false
end

-- Y with nothing held: whom its target menu is about, in the pad-y- art (user
-- 2026-12-05). A friendly player outside the group gets "invite"; an NPC or
-- an enemy player the magnifier, grouped or not, as Forever: the raid marker
-- shows only while LB is held (bar.PaintMarker; user 2026-12-06).
function bar.TargetKind()
  local _, exists = Api("UnitExists", "target")
  if not Truthy(exists) or bar.Cursor() then return "none" end
  if bar.Both("UnitIsUnit", "target", "player") then return "self" end
  if bar.Both("UnitIsUnit", "target", "pet") then return "pet" end
  local _, player = Api("UnitIsPlayer", "target")
  if Truthy(player) then
    local _, party = Api("UnitInParty", "target")
    local _, raid = Api("UnitInRaid", "target")
    if Truthy(party) or Truthy(raid) then return "group" end
    if bar.Both("UnitCanCooperate", "player", "target") then return "invite" end
  end
  return "inspect"
end

function bar.Both(name, a, b)
  local fn = U.G(name)
  if type(fn) ~= "function" then return false end
  local ok, value = pcall(fn, a, b)
  return ok and Truthy(value)
end

-- Returns Y's texture.
-- No target: grey art of its own, drawn untinted, as X's disabled gear (a
-- tint darkened the disc too; user 2026-12-06).
bar.targetPath = {}
function bar.TargetIcon()
  local kind = bar.TargetKind()
  local name = kind == "none" and "pad-y-inspect-off" or "pad-y-" .. kind
  local path = bar.targetPath[name]
  if not path then
    path = bar.TEXTURES .. name
    bar.targetPath[name] = path
  end
  return path, kind == "none"
end

-- Paints button `index` in view `key` (making its icons the first time):
-- returns slot, icon path, out of range.
function bar.Paint(key, index)
  local view = bar.View(key)
  local set = view.sets[index]
  if not set then
    set = bar.Icons(view, bar.buttons[index])
    view.sets[index] = set
  end
  bar.Fit(set, bar.buttons[index])
  local slot = bar.ViewSlot(key, index)
  local path, idle, off, castable
  if slot then
    local _, texture = Query("GetActionTexture", slot)
    if type(texture) == "string" then path = texture end
  elseif key == bar.petView then
    path = bar.PetIcon(index)
  elseif key == bar.stanceView then
    local texture, _, can = bar.FormInfo(bar.FormIndex(bar.layout[index].id))
    path, castable = texture, can
  elseif key < bar.petView then
    -- No slot: a main action (key 0 without a main actions page; else only
    -- the A / X / Y / B of the page that carries them), or L3 / R3 with
    -- nothing held.
    local id = bar.layout[index].id
    if id == "X" and bar.ctx.attack then
      path = bar.AttackIcon()
    elseif id == "X" then
      path, idle, off = bar.InteractIcon()
    elseif id == "Y" then
      path, off = bar.TargetIcon()
    elseif id == "B" and not bar.ctx.cancel then
      path, off = bar.TEXTURES .. "gamepad-b-off", true
    elseif bar.fixed[id] and (id ~= "RS" or bar.CanFlipCamera()) then
      path = bar.fixedPath[id]
      if not path then
        path = bar.TEXTURES .. bar.fixed[id]
        bar.fixedPath[id] = path
      end
    end
  end
  bar.SetIcon(set, path)
  local r, g, b, far = 1, 1, 1, false
  if slot and path then r, g, b, far = bar.Look(slot) end
  if key == bar.petView and path then
    -- Grey: the pet cannot be commanded, or (toggling autocast) cannot autocast.
    local info = bar.ctx.auto and bar.PetInfo(index)
    if not bar.PetUsable() or (info and not info.allowed) then r, g, b = 0.4, 0.4, 0.4 end
  end
  if key == bar.stanceView and path and not castable then r, g, b = 0.4, 0.4, 0.4 end
  if idle then r, g, b = 0.45, 0.45, 0.45 end
  if not slot and key == bar.BasicView() and index == bar.xIndex and bar.flashOn then
    r, g, b = 1, 0.35, 0.35
  end
  -- Greyed (its art or an even dim tint): bar.Off, no press look.
  set.off = (off or (r < 1 and r == g and g == b)) and true or false
  bar.Tint(set, r, g, b)
  return slot, path, far
end

-- Forever's X shows the auto attack icon on an attackable target: here the
-- main hand's icon (the stock Attack action shows it), else a sword.
function bar.AttackIcon()
  local fn = U.G("GetInventoryItemTexture")
  if type(fn) == "function" then
    local ok, texture = pcall(fn, "player", 16)
    if ok and type(texture) == "string" then return texture end
  end
  return "Interface\\Icons\\INV_Sword_04"
end

-- X without a target to attack: what the client's interact button offers
-- (interactbutton.lua), in the pad-x- art: no pointer arrow, and a margin so
-- the round slot cuts nothing off (emulator 2026-12-05).
-- Returns the path, whether to dim it and whether it is greyed (nothing to
-- interact with, or out of range). An offer without art shows the gear.
bar.interactPath = {}

function bar.InteractIcon()
  local own = bar.M.interactButton
  local shown, name, far
  if own then shown, name, far = own.Current() end
  local idle = own and (not shown or far) and true or false
  local off = idle
  name = shown and name or "interact"
  -- The disabled gear is grey art of its own, drawn untinted.
  if idle and name == "interact" then name, idle = "interact-off", false end
  local path = bar.interactPath[name]
  if not path then
    path = bar.TEXTURES .. "pad-x-" .. name
    bar.interactPath[name] = path
  end
  return path, idle, off
end

-- Forever flashes X while the melee auto attack runs (PLAYER_ENTER_COMBAT to
-- PLAYER_LEAVE_COMBAT), as the stock attack button flashes. Every frame only
-- while it runs.
function bar.AttackFlash(now)
  local on = false
  if bar.melee and bar.active then
    local step = math.floor(now / bar.flashRate)
    on = step - 2 * math.floor(step / 2) == 0
  end
  if on == (bar.flashOn or false) then return end
  bar.flashOn = on
  local key = bar.BasicView()
  if bar.viewKey == key then bar.Paint(key, bar.xIndex) end
end

-- One button of one hidden view per frame while the bar is up, so a page is
-- ready before it is held (5 views x 10 buttons: every view within ~2 s).
function bar.Warm()
  local count = table.getn(bar.buttons)
  local i = (bar.warmAt or 0) + 1
  if i > bar.viewCount * count then i = 1 end
  bar.warmAt = i
  local key = math.floor((i - 1) / count)
  -- A class without stances never pays for their view.
  if key == bar.stanceView and not bar.ctx.forms then return end
  if key ~= bar.viewKey then bar.Paint(key, i - key * count) end
end

-- Shows view `key`; true when it changed. Slots follow at once (clicks and
-- flashes); the rest of each button is refreshed the next frame.
function bar.ShowView(key)
  if key == bar.viewKey then return false end
  local old = bar.viewKey and bar.views[bar.viewKey]
  if old then old:Hide() end
  bar.viewKey = key
  local view = key >= 0 and bar.View(key) or nil
  local n
  for n = 1, table.getn(bar.buttons) do
    -- Not warmed yet (held within the first seconds): made now, once.
    if view and not view.sets[n] then bar.Paint(key, n) end
    if view then bar.Fit(view.sets[n], bar.buttons[n]) end
    bar.buttons[n].uuiSlot = bar.ViewSlot(key, n)
  end
  if view then view:Show() end
  return true
end

-- Buttons --------------------------------------------------------------------------

function bar.Page()
  local arc = bar.M.hudArc
  return arc and arc.Page() or tonumber(CURRENT_ACTIONBAR_PAGE) or 1
end

-- LB held with no page: the friendly targeting bar is drawn, once LB has been
-- held past a tap (bar.lbAt, as Forever's visual delay).
bar.friendlyDelay = 0.2

function bar.Friendly()
  return bar.lb and not bar.lbAt and bar.shown == "" and true or false
end

-- Action slot of a button with what is drawn now, or nil for a basic action
-- or a targeting button.
function bar.Action(index)
  return bar.ViewSlot(bar.ViewKey(), index)
end

function bar.Click(button)
  local slot = button.uuiSlot
  if not slot then return end
  local _, spell = Api("CursorHasSpell")
  local _, item = Api("CursorHasItem")
  if Truthy(spell) or Truthy(item) then
    Api("PlaceAction", slot)
  else
    -- Looked up at press time: actionpress.lua wraps the global.
    Api("UseAction", slot)
  end
end

function bar.Drop(button)
  if button.uuiSlot then Api("PlaceAction", button.uuiSlot) end
end

function bar.Build(index)
  local spec = bar.layout[index]
  local s = bar.scale
  local size = spec.size * s
  local button = CreateFrame("Button", "UnrealUIMobileGamepadButton" .. index, bar.frame)
  button:SetWidth(size)
  button:SetHeight(size)
  bar.Place(button, spec.x, spec.y * s)
  Call(button, "RegisterForClicks", "LeftButtonUp")
  button:SetScript("OnClick", function() bar.Click(button) end)
  button:SetScript("OnReceiveDrag", function() bar.Drop(button) end)

  button.spec = spec
  button.uuiIndex = index
  button.art = spec.round and bar.slotArt.round or bar.slotArt.square
  button.shadow = button:CreateTexture(nil, "BACKGROUND")
  button.empty = button:CreateTexture(nil, "BORDER")
  -- Icons live in the page views (bar.View).

  -- Border, text and glyph sit on a child so they always draw over the icon.
  local top = CreateFrame("Frame", nil, button)
  top:SetAllPoints(button)
  top:SetFrameLevel(button:GetFrameLevel() + 2)
  Call(top, "EnableMouse", false)
  button.top = top
  button.border = top:CreateTexture(nil, "ARTWORK")
  -- The glyph reaches past the button: a level up, so a neighbour's border
  -- never cuts it.
  local tip = CreateFrame("Frame", nil, top)
  tip:SetAllPoints(button)
  tip:SetFrameLevel(button:GetFrameLevel() + 3)
  Call(tip, "EnableMouse", false)
  button.glyph = tip:CreateTexture(nil, "OVERLAY")
  button.cooldown = bar.Font(top, 20)
  button.cooldown:SetPoint("CENTER", top, "CENTER", 0, 0)
  button.count = bar.Font(top, 13)
  button.count:SetPoint("BOTTOMRIGHT", top, "BOTTOMRIGHT", -5, 5)
  bar.buttons[index] = button
  bar.Dress(button)
  return button
end

-- Sizes and art for the resting or pressed state (section 2: pressed is 4
-- smaller and 2 lower).
-- The border alone: all a slot turning current (or back) changes.
function bar.Border(button)
  local s = bar.scale
  local down = button.uuiDown
  local size = (button.spec.size - (down and 4 or 0)) * s
  local state = down and "pressed" or button.uuiCurrent and "selected" or "border"
  if state == button.uuiBorder then return end
  button.uuiBorder = state
  -- The selected art is drawn 4 pixels of 64 outside the button on each side.
  Sized(button.border, button, state == "selected" and size * 80 / 64 or size,
    0, down and -2 * s or 0)
  bar.SlotArt(button.border, button.art[state])
end

function bar.Dress(button)
  local s = bar.scale
  local spec = button.spec
  local down = button.uuiDown
  local size = (spec.size - (down and 4 or 0)) * s
  local y = down and -2 * s or 0

  Sized(button.shadow, button, size * 88 / 64, 0, y)
  bar.SlotArt(button.shadow, button.art.shadow)
  Sized(button.empty, button, size, 0, y)
  if spec.stick or button.uuiPlain then
    bar.SlotArt(button.empty, bar.blank)
  elseif spec.round then
    bar.SlotArt(button.empty, bar.emptyFace[bar.family or "xbox"][spec.id])
  else
    bar.SlotArt(button.empty, bar.emptyDpad[spec.id])
  end
  if button.mark then bar.SizeFriendly(button, size, y) end
  bar.Border(button)

  -- Centred on the corner (a round slot: just outside its rim on the
  -- diagonal), so it covers as little of the icon as it can (user request).
  local corner = spec.round and spec.size * 0.43 or spec.size / 2 + 1
  button.glyph:SetWidth(bar.slotGlyph * s)
  button.glyph:SetHeight(bar.slotGlyph * s)
  button.glyph:ClearAllPoints()
  button.glyph:SetPoint("CENTER", button, "CENTER", corner * s, corner * s + y)
  bar.Glyph(button.glyph, spec.id)
end

function bar.SetDown(button, down)
  down = down and true or false
  if (button.uuiDown or false) == down then return end
  button.uuiDown = down
  bar.Dress(button)
  local view = bar.viewKey and bar.views[bar.viewKey]
  local set = view and view.sets[button.uuiIndex]
  if set then bar.Fit(set, button) end
  bar.FollowBurst(button)
end

-- Button `index` is drawn greyed: pressing it does nothing, so it stays still.
function bar.Off(index)
  local button = bar.buttons[index]
  if button and button.uuiFaded then return true end
  local view = bar.viewKey and bar.views[bar.viewKey]
  local set = view and view.sets[index]
  return set and set.off or false
end

-- The touch HUD's press burst (roundbuttons.lua), landing on the pad ring.
function bar.Burst(button)
  local round = bar.M.roundButtons
  if not bar.active or not round then return end
  if not button.uuiBurst then button.uuiBurst = { button = button } end
  -- The width share the ring has now.
  local size = button.spec.size
  button.uuiBurst.share = button.uuiDown and (size - 4) / size or 1
  round.burst.Play(button.uuiBurst)
  bar.FollowBurst(button)
end

-- The burst sits on the ring, lower while the slot is pressed.
function bar.FollowBurst(button)
  local st = button.uuiBurst
  if not st or not st.frame then return end
  st.frame:ClearAllPoints()
  st.frame:SetPoint("CENTER", button, "CENTER", 0,
    button.uuiDown and -2 * bar.scale or 0)
end

function bar.Cooldown(button, slot, pet, form)
  local text = ""
  if slot or pet or form then
    local _, start, duration, enable
    if form then
      _, start, duration, enable = Query("GetShapeshiftFormCooldown", form)
    elseif pet then
      _, start, duration, enable = Query("GetPetActionCooldown", pet)
    else
      _, start, duration, enable = Query("GetActionCooldown", slot)
    end
    start, duration = tonumber(start), tonumber(duration)
    -- The cooldown model draws nothing here; the global cooldown is not shown.
    if start and duration and duration > 1.5 and enable ~= 0 then
      local left = start + duration - GetTime()
      if left >= 60 then
        text = math.ceil(left / 60) .. "m"
      elseif left > 0 then
        text = tostring(math.ceil(left))
      end
    end
  end
  if text ~= button.uuiCooldownText then
    button.uuiCooldownText = text
    button.cooldown:SetText(text)
  end
end

-- Button `index` in the shown view: its icon and tint (bar.Paint), then the
-- parts every view shares.
function bar.Refresh(index)
  local button = bar.buttons[index]
  local key = bar.viewKey or bar.ViewKey()
  local friendly = key < 0
  local slot, path, outOfRange = nil, nil, false
  if not friendly then slot, path, outOfRange = bar.Paint(key, index) end
  -- Nothing held, X always has an icon, some see-through: a plain face, or the
  -- empty slot's engraved letter shows through.
  local plain = not slot and key == bar.BasicView() and index == bar.xIndex or nil
  if plain ~= button.uuiPlain then
    button.uuiPlain = plain
    bar.Dress(button)
  end
  button.uuiSlot = slot
  local current, count = false, ""
  local mouse = slot and true or false
  if mouse ~= button.uuiMouse then
    button.uuiMouse = mouse
    Call(button, "EnableMouse", mouse)
  end

  if slot and path then
    local _, now = Query("IsCurrentAction", slot)
    current = Truthy(now)
    if not current then
      local _, repeating = Query("IsAutoRepeatAction", slot)
      current = Truthy(repeating)
    end
    local _, consumable = Query("IsConsumableAction", slot)
    if Truthy(consumable) then
      local _, n = Query("GetActionCount", slot)
      count = tostring(tonumber(n) or 0)
    end
  end
  -- Forever checks X while the melee auto attack runs.
  if not slot and key == bar.BasicView() and index == bar.xIndex then
    current = bar.melee and true or false
  end
  -- Pet bar: the stance in force and the spells on autocast are checked.
  local petCooldown
  if key == bar.petView and path then
    local info = bar.PetInfo(index)
    current = info and (info.active or info.auto) and true or false
    petCooldown = index
  end
  -- Stance bar: the stance in force is checked.
  local formCooldown
  if key == bar.stanceView and path then
    formCooldown = bar.FormIndex(button.spec.id)
    local _, active = bar.FormInfo(formCooldown)
    current = active
  end
  if outOfRange ~= button.uuiOutOfRange then
    button.uuiOutOfRange = outOfRange
    button.glyph:SetVertexColor(1, outOfRange and 0.2 or 1, outOfRange and 0.2 or 1)
  end
  if current ~= (button.uuiCurrent or false) then
    button.uuiCurrent = current
    bar.Border(button)
  end
  if count ~= button.uuiCountText then
    button.uuiCountText = count
    button.count:SetText(count)
  end
  bar.Cooldown(button, path and slot or nil, petCooldown, formCooldown)
  bar.PaintFriendly(button, friendly and bar.friendly[button.spec.id])
end

-- Friendly targeting ----------------------------------------------------------------

-- Parts made the first time LB is held: most players never pay for them.
function bar.FriendlyParts(button)
  if button.mark then return end
  local s = bar.scale
  local spec = button.spec
  if spec.round then
    -- The client paints portraits as circles (merchant.lua header, user
    -- screenshot 2026-12-04): no strips needed.
    button.portrait = button:CreateTexture(nil, "ARTWORK")
  else
    button.fill = button:CreateTexture(nil, "ARTWORK")
    button.fill:SetTexture("Interface\\BUTTONS\\WHITE8X8")
  end
  -- Over the icon, under the border.
  button.mark = button.top:CreateTexture(nil, "BORDER")
  local rect = bar.friendly[spec.id].mark or bar.friendlyRing
  button.mark:SetTexture(bar.TEXTURES .. "gamepad-targeting")
  button.mark:SetTexCoord(rect[1] / 512, rect[2] / 512, rect[3] / 256, rect[4] / 256)
  bar.Dress(button)
end

-- Sizes of the targeting parts; `size` and `y` as bar.Dress has them.
function bar.SizeFriendly(button, size, y)
  local s = bar.scale
  if button.portrait then Sized(button.portrait, button, size - 6 * s, 0, y) end
  if button.fill then Sized(button.fill, button, size - 8 * s, 0, y) end
  Sized(button.mark, button, button.spec.round and size or size - 6 * s, 0, y)
end

local function Show(region, shown)
  if not region then return end
  if shown then region:Show() else region:Hide() end
end

-- A targeting button with nothing to do, faded as Forever's disabled ones.
function bar.Fade(button, off)
  off = off and true or nil
  if off == button.uuiFaded then return end
  button.uuiFaded = off
  button:SetAlpha(off and 0.3 or 1)
end

-- `want` is the button's bar.friendly entry while LB is held, else nil.
-- A missing unit leaves the empty slot art, faded.
function bar.PaintFriendly(button, want)
  if not want then
    bar.Fade(button, false)
    if button.uuiFriendly then
      button.uuiFriendly, button.uuiUnitKey = nil, nil
      Show(button.portrait, false)
      Show(button.fill, false)
      Show(button.mark, false)
    end
    return
  end
  bar.FriendlyParts(button)
  button.uuiFriendly = true
  if want.marker then return bar.PaintMarker(button) end
  local unit = want.unit
  local _, exists = Api("UnitExists", unit)
  exists = Truthy(exists)
  if exists and want.notPlayer then
    local fn = U.G("UnitIsUnit")
    if type(fn) == "function" then
      local ok, same = pcall(fn, "player", unit)
      if ok and Truthy(same) then exists = false end
    end
  end
  bar.Fade(button, not exists)
  if want.portrait then
    Show(button.mark, true)
    if not exists then
      button.uuiUnitKey = nil
      Show(button.portrait, false)
      return
    end
    -- Painted again only when the unit changes (it renders a portrait).
    local _, name = Api("UnitName", unit)
    local key = tostring(name)
    if key ~= button.uuiUnitKey then
      button.uuiUnitKey = key
      if type(SetPortraitTexture) ~= "function"
        or not pcall(SetPortraitTexture, button.portrait, unit) then
        button.portrait:SetTexture(bar.TEXTURES .. "hud-target")
      end
    end
    Show(button.portrait, true)
    return
  end
  -- Party: the numerals show while in a party, dimmed on an empty seat.
  local _, party = Api("UnitExists", "party1")
  Show(button.mark, Truthy(party))
  if not exists then
    Show(button.fill, false)
    return
  end
  local _, _, class = Api("UnitClass", unit)
  local media = U.media
  local r, g, b
  if media and type(media.ClassColor) == "function" then r, g, b = media.ClassColor(class) end
  button.fill:SetVertexColor(r or 0.5, g or 0.5, b or 0.5)
  Show(button.fill, true)
end

-- The marker LB + Y would set next (dimmed: the next press removes it), as
-- Forever's inspect button shows it while a targeting modifier is held.
function bar.PaintMarker(button)
  Show(button.mark, true)
  local _, exists = Api("UnitExists", "target")
  local mark, shown = 0, nil
  local usable = Truthy(exists) and bar.Grouped()
  bar.Fade(button, not usable)
  if usable then
    bar.LearnMark()
    mark = bar.MarkerAfter()
    local _, current = Api("GetRaidTargetIndex", "target")
    shown = mark > 0 and mark or tonumber(current)
  end
  if not shown or shown < 1 then
    button.uuiUnitKey = nil
    Show(button.portrait, false)
    return
  end
  local key = "mark" .. shown .. (mark > 0 and "" or "x")
  if key ~= button.uuiUnitKey then
    button.uuiUnitKey = key
    local row = math.floor((shown - 1) / 4)
    local col = shown - 1 - 4 * row
    button.portrait:SetTexture(bar.raidIcons)
    button.portrait:SetTexCoord(col / 4, (col + 1) / 4, row / 4, (row + 1) / 4)
    button.portrait:SetAlpha(mark > 0 and 1 or 0.4)
  end
  Show(button.portrait, true)
end

-- Forever's next friendly raid marker (TargetActionBars/Shared.lua): the next
-- one up from the target's that nothing else holds, 0 (remove) after the last.
-- The client has no "free marker" call, and a marked mob no longer targeted has
-- no unit id: markers set from here are remembered until the fight ends.
-- The server ignores marks sent while solo (compat
-- world.raid_mark_is_the_only_per_creature_world_marker), so a mark is only
-- remembered once the target is read carrying it.
bar.marks = {}         -- marker -> seen on a target and not freed since
bar.markUnits = { "player", "pet", "pettarget", "targettarget" }
bar.partyUnits, bar.raidUnits = {}, {}
do
  local n
  for n = 1, 4 do
    table.insert(bar.partyUnits, "party" .. n)
    table.insert(bar.partyUnits, "partypet" .. n)
    table.insert(bar.partyUnits, "party" .. n .. "target")
  end
  for n = 1, 40 do
    table.insert(bar.raidUnits, "raid" .. n)
    table.insert(bar.raidUnits, "raid" .. n .. "target")
  end
end

function bar.MarkUsed(units, used)
  local n
  for n = 1, table.getn(units) do
    local _, mark = Api("GetRaidTargetIndex", units[n])
    mark = tonumber(mark)
    if mark then used[mark] = true end
  end
end

function bar.Grouped()
  local _, party = Api("UnitExists", "party1")
  if Truthy(party) then return true end
  local _, raid = Api("UnitExists", "raid1")
  return Truthy(raid)
end

function bar.LearnMark()
  local _, mark = Api("GetRaidTargetIndex", "target")
  mark = tonumber(mark)
  if mark and mark > 0 then bar.marks[mark] = true end
end

-- Scanned once per change (bar.ForgetMarkerScan): the Y slot asks every refresh.
function bar.MarkerAfter()
  if bar.markNext then return bar.markNext end
  local _, current = Api("GetRaidTargetIndex", "target")
  current = tonumber(current) or 0
  local used = {}
  bar.MarkUsed(bar.markUnits, used)
  local _, raid = Api("UnitExists", "raid1")
  if Truthy(raid) then
    bar.MarkUsed(bar.raidUnits, used)
  else
    local _, party = Api("UnitExists", "party1")
    if Truthy(party) then bar.MarkUsed(bar.partyUnits, used) end
  end
  local mark = current + 1
  while mark <= 8 and (used[mark] or bar.marks[mark]) do mark = mark + 1 end
  -- All taken: an unmarked target still gets the first, as Forever.
  if mark > 8 then mark = current == 0 and 1 or 0 end
  bar.markNext = mark
  return mark
end

function bar.ForgetMarkerScan()
  bar.markNext = nil
end

-- LB + Y released: sets that marker on the target.
function bar.NextMarker()
  local _, exists = Api("UnitExists", "target")
  local fn = U.G("SetRaidTarget")
  if not Truthy(exists) or type(fn) ~= "function" or not bar.Grouped() then return end
  bar.ForgetMarkerScan()
  local _, current = Api("GetRaidTargetIndex", "target")
  local mark = bar.MarkerAfter()
  if not pcall(fn, "target", mark) then return end
  current = tonumber(current)
  if current then bar.marks[current] = nil end
  bar.ForgetMarkerScan()
  bar.dirty = true
end

-- Pet bar (LB + LT) -----------------------------------------------------------------
--
-- With a pet that has actions, holding LB and LT shows its ten actions in the
-- page's slot order (A, D-pad Down, X, Y, B, D-pad Left / Up / Right, L3, R3
-- = pet actions 1-10: attack, follow, stay, four spells, aggressive,
-- defensive, passive). The actions run from the client's BONUSACTIONBUTTON
-- bindings on the LB + LT layer (gamepadbinds.lua); this only draws them.

-- The pet's action `index`: { path, active, auto }, or nil for an empty slot.
-- GetPetActionInfo: name, subtext, texture, isToken, isActive, autoCastAllowed,
-- autoCastEnabled. A token's texture is the name of a global string.
function bar.PetInfo(index)
  local ok, name, _, texture, token, active, allowed, auto = Query("GetPetActionInfo", index)
  if not ok or not name then return nil end
  if token and type(texture) == "string" then texture = U.G(texture) or texture end
  if type(texture) ~= "string" then texture = nil end
  return { path = texture, active = Truthy(active), auto = Truthy(auto),
    allowed = Truthy(allowed) }
end

function bar.PetIcon(index)
  local info = bar.PetInfo(index)
  return info and info.path or nil
end

-- The pet can be commanded (not mind controlled, not out of reach).
function bar.PetUsable()
  local ok, usable = Query("GetPetActionsUsable")
  return not ok or Truthy(usable)
end

-- Whether the pet has any action: read with the context, not every frame.
function bar.HasPet()
  local n
  for n = 1, 10 do
    if bar.PetInfo(n) then return true end
  end
  return false
end

-- LB + LT held with a pet: its bar is drawn.
function bar.Pet()
  if not bar.lb or not bar.ctx.pet then return false end
  return bar.shown == "LT" or (bar.shown == "LT+RT" and bar.ctx.auto) and true or false
end

-- Autocast toggle (LB + LT + RT, then a slot button): only for the actions
-- that allow it. TogglePetAutocast stays available to addons
-- (modules/petbarcustom.lua).
function bar.ToggleAutocast(id)
  local binds = bar.M.gamepadBinds
  local n
  for n = 1, table.getn(binds.slots) do
    if binds.slots[n] == id then
      local info = bar.PetInfo(n)
      if info and info.allowed then
        local fn = U.G("TogglePetAutocast")
        if type(fn) == "function" then pcall(fn, n) end
        bar.dirty = true
      end
      return
    end
  end
end

-- Stance bar (LB + RT) ---------------------------------------------------------------
--
-- With stances, forms, auras, Stealth or a hunter's aspects, holding LB and RT
-- shows them in the page's slot order (A = the first). RT is no client layer: the press casts,
-- with LB's layer cleared meanwhile (gamepadbinds.lua).

-- The stance button `id` stands for, or nil.
function bar.FormIndex(id)
  local slots = bar.M.gamepadBinds.slots
  local n
  for n = 1, table.getn(slots) do
    if slots[n] == id then return n end
  end
  return nil
end

-- Stance `index`: texture, whether in force, whether it can be cast; nil when
-- there is none. GetShapeshiftFormInfo: texture, name, isActive, isCastable
-- (documented, not runtime-verified; an unread castable counts as yes).
function bar.FormInfo(index)
  if not index then return nil end
  local aspects = bar.Aspects()
  if aspects then return aspects.PadInfo(index) end
  local ok, texture, _, active, castable = Query("GetShapeshiftFormInfo", index)
  if not ok or type(texture) ~= "string" or texture == "" then return nil end
  return texture, Truthy(active), castable == nil or Truthy(castable)
end

-- A hunter has no forms (GetNumShapeshiftForms is 0): the spellbook's aspects
-- stand in (aspectbar.lua), whatever "Show aspect bar" says for the HUD.
function bar.Aspects()
  local aspects = bar.M.aspectBar
  if aspects and aspects.IsHunter() and aspects.list[1] then return aspects end
  return nil
end

function bar.HasForms()
  if bar.Aspects() then return true end
  local _, count = Api("GetNumShapeshiftForms")
  return (tonumber(count) or 0) > 0
end

-- LB + RT held with stances: their bar is drawn.
function bar.Stance()
  return bar.lb and bar.ctx.forms and bar.shown == "RT" and true or false
end

-- CastShapeshiftForm is documented "Not protected"; on the stance in force it
-- leaves it.
function bar.CastForm(id)
  local index = bar.FormIndex(id)
  if not bar.FormInfo(index) then return end
  local aspects = bar.Aspects()
  if aspects then
    aspects.Cast(aspects.list[index])
  else
    local fn = U.G("CastShapeshiftForm")
    if type(fn) == "function" then pcall(fn, index) end
  end
  bar.dirty = true
end

-- Held pages -----------------------------------------------------------------------

function bar.Select(page)
  if bar.M.pageButtons then bar.M.pageButtons.Select(page) end
end

-- One return of GetGamepadHeldModifiers as text.
function bar.ModifierText(value)
  if type(value) == "string" then return value end
  if type(value) ~= "table" then return "" end
  local found = ""
  local k, v
  for k, v in pairs(value) do
    if type(v) == "string" then found = found .. " " .. v end
    if type(k) == "string" and Truthy(v) then found = found .. " " .. k end
  end
  return found
end

-- What GetGamepadHeldModifiers names, as one string. It is undocumented and
-- read "" with nothing held, "LB" with LB held (emulator 2026-12-05); tables
-- naming a modifier are read too. Read every frame while active, so the
-- function is looked up once and a lone string costs no allocation.
function bar.Modifiers()
  local fn = bar.heldFn
  if fn == nil then
    fn = U.G("GetGamepadHeldModifiers")
    if type(fn) ~= "function" then fn = false end
    bar.heldFn = fn
  end
  if not fn then return "" end
  local ok, a, b, c = pcall(fn)
  if not ok then return "" end
  if b == nil and c == nil and type(a) == "string" then return a end
  return bar.ModifierText(a) .. " " .. bar.ModifierText(b) .. " " .. bar.ModifierText(c)
end

-- The held page's hold, or "". RT and RB are seen through the button events;
-- LT and LB are the client's modifiers.
function bar.Hold()
  -- A menu is open (Quick Menu, dialogue, unit menu): its LB / RB / LT / RT
  -- belong to it, so the HUD pages and the friendly bar stay still.
  if bar.ctx.menu then
    bar.lb = false
    return ""
  end
  local found = bar.Modifiers()
  local lb = (bar.down.LB or string.find(found, "LB", 1, true)) and true or false
  if lb ~= bar.lb then
    bar.lb = lb
    bar.lbAt = lb and GetTime() + bar.friendlyDelay or nil
    if lb then bar.ForgetMarkerScan() end
  end
  if bar.lbAt and GetTime() >= bar.lbAt then bar.lbAt, bar.dirty = nil, true end
  local lt = bar.down.LT or string.find(found, "LT", 1, true)
  if lt and bar.down.RT then return "LT+RT" end
  if bar.down.RB then return "RB" end
  if bar.down.RT then return "RT" end
  if lt then return "LT" end
  return ""
end

-- Brings page and bindings in line with what is held. `full` (the periodic
-- refresh) also puts back a held page something else turned.
-- RB that may still be a tap turns nothing: a page change and binding writes
-- cost frames, and a tap only targets (user 2026-12-05: no hitch when
-- targeting). Its page comes once the tap ends or another button goes down.
-- RT and RB pages turn no client page either (the client then refreshes its
-- whole HUD): their slots are fired from the press event (bar.PressSlot).
-- When RB stops being a tap its page is painted at once and its bindings are
-- written the frame after (bar.defer), so writes and repaint never share a
-- frame (user: RB page appeared with a hitch) and the page shows without
-- delay (user: pages felt late). A press clears bar.defer: it needs them now.
function bar.Turn(full)
  if full then bar.ReadContext() end
  local hold = bar.bound and bar.Hold() or ""
  if hold ~= bar.hold then bar.hold, bar.since = hold, nil end
  local apply = hold
  if (hold == "RB" and bar.tapping) or bar.defer then apply = bar.applied end
  local page = bar.holdPage[apply]
  if bar.M.gamepadBinds.byPress[apply] then page = nil end
  if apply ~= bar.applied then
    bar.applied = apply
    -- A page change costs a frame of its own: only a real one is sent.
    if bar.Page() ~= (page or 1) then bar.Select(page or 1) end
  elseif full and page and bar.Page() ~= page then
    bar.Select(page)
  end
  -- The help line reads what it wants, not these writes (bar.HelpCommand).
  -- LB + RB is Forever's HUD modifier: A sits or stands.
  bar.ctx.sit = bar.lb and apply == "RB" or false
  -- LB + LT + RT with a pet: its buttons toggle autocast (bar.ToggleAutocast).
  bar.ctx.auto = bar.lb and apply == "LT+RT" and bar.ctx.pet and true or false
  -- LB + RT with stances: its buttons cast them (bar.CastForm).
  bar.ctx.stance = bar.lb and apply == "RT" and bar.ctx.forms and true or false
  if GetTime() >= bar.readyAt then
    bar.M.gamepadBinds.Sync(bar.bound, apply, bar.ctx)
  end
  if not bar.Wait(hold) then bar.shown = hold end
end

-- Basic actions that follow the context ---------------------------------------------

-- A window Escape would close (vanilla CloseWindows): the client's panels,
-- popups, the drop-down menu and UISpecialFrames.
bar.panelFns = { "GetLeftFrame", "GetCenterFrame", "GetDoublewideFrame",
  "GetFullScreenFrame" }
bar.popups = { "StaticPopup1", "StaticPopup2", "StaticPopup3", "StaticPopup4",
  "DropDownList1" }

function bar.Visible(frame)
  local ok, shown = Call(frame, "IsVisible")
  return ok and Truthy(shown)
end

function bar.WindowOpen()
  local n
  for n = 1, table.getn(bar.panelFns) do
    local ok, frame = Api(bar.panelFns[n])
    if ok and bar.Visible(frame) then return bar.panelFns[n] end
  end
  for n = 1, table.getn(bar.popups) do
    if bar.Visible(U.G(bar.popups[n])) then return bar.popups[n] end
  end
  local list = U.G("UISpecialFrames")
  if type(list) == "table" then
    for n = 1, table.getn(list) do
      if bar.Visible(U.G(list[n])) then return tostring(list[n]) end
    end
  end
  return false
end

-- A living target the player can attack (Forever's "attackable target").
function bar.CanAttack()
  local _, exists = Api("UnitExists", "target")
  if not Truthy(exists) then return false end
  local _, dead = Api("UnitIsDead", "target")
  if Truthy(dead) then return false end
  local fn = U.G("UnitCanAttack")
  if type(fn) ~= "function" then return false end
  local ok, can = pcall(fn, "player", "target")
  return ok and Truthy(can)
end

-- What B and X do now (gamepadbinds.lua Wanted). Read on the periodic refresh
-- and the frame after a cast, attack or target event.
-- esc: the client's Escape has something to cancel. SpellStopCasting and
-- SpellStopTargeting are protected on this client (official documentation),
-- so a cast or a targeting cursor keeps B on Escape; it then stops the cast
-- before the menu (user test 2026-12-05: Escape cleared the target, and opened
-- the menu with nothing to cancel).
function bar.ReadContext()
  local ctx = bar.ctx
  if not bar.bound then
    ctx.esc, ctx.attack, ctx.menu, ctx.pet, ctx.auto = false, false, false, false, false
    ctx.cancel, ctx.escMain = false, false
    ctx.forms, ctx.stance = false, false
    return
  end
  -- The pet bar (LB + LT): its layer and the LB help line follow the pet.
  local pet = bar.HasPet()
  if pet ~= ctx.pet then
    ctx.pet = pet
    bar.helpDirty = true
  end
  -- The stance bar (LB + RT): its slot by the D-pad follows (bar.PaintForms).
  ctx.forms = bar.HasForms()
  local now = GetTime()
  local _, targeting = Api("SpellIsTargeting")
  -- escMain: the reasons that leave out a cast or channel. A spell on the main
  -- B (main actions on a page) is never replaced by Escape then.
  local other = (Truthy(targeting) and "targeting") or (bar.Cursor() and "cursor")
    or bar.WindowOpen()
  local why = (now < bar.castUntil and "cast") or (now < bar.channelUntil and "channel")
    or other
  ctx.esc = why and true or false
  ctx.escMain = other and true or false
  -- The Quick Menu is open: its buttons are the pad's (quickpad.lua).
  -- An NPC dialogue is the same (dialogpad.lua), and the unit menu
  -- (gamepadmenu.lua): no press reaches the action bar while one is open.
  local qa, dialogs, unitMenu = bar.M.quickActions, bar.M.dialogPad, bar.M.gamepadMenu
  local merchant, radial = bar.M.merchantPad, bar.M.radialPad
  -- Any other window (windowpad.lua) is the same.
  local windows, assign = bar.M.windowPad, bar.M.padAssign
  ctx.menu = (assign and assign.Active()) or (qa and qa.IsOpen()) or (dialogs and dialogs.Active() ~= nil)
    or (bar.M.mapPad and bar.M.mapPad.Open())
    or (merchant and merchant.Active()) or (radial and radial.Active())
    or (unitMenu and unitMenu.open) or (windows and windows.Active())
    -- Typing in the world (no window): nothing stays bound either.
    or bar.Typing() or false
  -- B's art: grey when a press would do nothing (nothing to cancel, close
  -- or untarget).
  local _, target = Api("UnitExists", "target")
  ctx.cancel = ctx.esc or ctx.menu and true or Truthy(target)
  local attack = bar.CanAttack()
  if attack ~= ctx.attack then
    ctx.attack = attack
    -- X's icon: repainted in the container that carries it.
    local key = bar.BasicView()
    if bar.views[key] then bar.Paint(key, bar.xIndex) end
  end
end

-- B or X with nothing held, when the context left it unbound: B clears the
-- target (Forever: stop casting, else stop targeting, else clear target; the
-- first two stay with Escape), X starts the attack on an attackable target
-- (Forever calls AttackTarget, a toggle here: never while it runs).
function bar.Basic(id)
  -- LT and LT + RT carry their main actions on the client's LT layer (desktop:
  -- on the base, as every page).
  local apply = bar.applied
  local layer = not bar.M.desktop and (apply == "LT" or apply == "LT+RT") and "LT" or nil
  local _, command = bar.M.gamepadBinds.Read(layer, id)
  if command then return end
  if id == "B" then
    Api("ClearTarget")
  elseif not bar.melee and bar.CanAttack() then
    Api("AttackTarget")
  end
end

-- A cast or channel of `ms` started (0: it ended). Without a duration it is
-- held 10 s at most; the stop events end it.
function bar.Casting(field, ms)
  if ms == 0 then
    bar[field] = 0
  else
    bar[field] = GetTime() + (tonumber(ms) or 10000) / 1000 + 0.2
  end
  if bar.bound then bar.dirty = true end
end

-- Action slot a non-hold press fires itself, or nil: the D-pad with nothing
-- held, every slot of an RT / RB page (their buttons are unbound while held;
-- gamepadbinds.lua), L3 / R3 of LT and LT + RT. LB's layer keeps the buttons it
-- binds.
function bar.PressSlot(id)
  local binds = bar.M.gamepadBinds
  local apply = bar.applied
  if apply == "" then
    if bar.lb then return nil end
    -- The D-pad, and A / X / Y / B once the main actions are on a page. B is
    -- Escape's while it is bound (a window, a pad cursor, a spell being aimed):
    -- that press never also fires the slot.
    local slot = binds.MainSlot(id)
    if slot and id == "B" and binds.main.B == slot then
      local _, command = binds.Read(nil, "B")
      if command then return nil end
    end
    return slot
  end
  if not binds.byPress[apply] then
    if id ~= "LS" and id ~= "RS" then return nil end
    -- LB + LT with a pet is the pet bar.
    if bar.lb and bar.ctx.pet then return nil end
    -- Still bound (not written yet, or left to the client): never both, a
    -- second use of a wand would stop it.
    local _, command = binds.Read("LT", id)
    if command then return nil end
  end
  if bar.M.desktop and (apply == "LT" or apply == "LT+RT") then
    -- LB's own layer is off with LT there: the pet bar, else the plain page.
    if bar.lb and bar.ctx.pet then return nil end
  elseif bar.lb and binds.friendly[id] then
    return nil
  end
  local n
  for n = 1, table.getn(binds.slots) do
    if binds.slots[n] == id then
      return bar.ViewSlot(bar.holdPage[apply], n)
    end
  end
  return nil
end

-- L3 with nothing held: auto-run, unless the client's own binding does it.
function bar.AutoRun()
  local binds = bar.M.gamepadBinds
  local _, command = binds.Read(nil, "LS")
  local action = not command and binds.AutoRun()
  if action then pcall(action.run, action) end
end

-- Seconds a hold must last before it is drawn, or nil to draw it at once.
function bar.Wait(hold)
  if hold == "LT" or hold == "RT" then return bar.combo end
  if hold == "RB" and bar.tapping then return bar.tap end
  return nil
end

-- Once a frame. LT and RT never go down or up in the same instant: one of them
-- alone is drawn only once it stays, so LT + RT does not flash page 1 or 2.
-- RB waits too while it may be a tap, which ends when it stays.
-- The frame a press lands in can last longer than the wait (120-200 ms seen,
-- emulator 2026-12-05) with the other trigger still queued behind it, so the
-- wait starts at the first frame after the press, never at the press itself.
function bar.Settle()
  local hold = bar.hold
  local wait = bar.Wait(hold)
  if not wait or bar.shown == hold then return end
  if not bar.since then
    bar.since = GetTime()
  elseif GetTime() - bar.since >= wait then
    -- No longer a tap: painted now, bindings next frame (bar.Turn).
    if bar.tapping then bar.tapping, bar.defer = nil, true end
    bar.shown = hold
  end
end

-- The client's pad cursor is steering a window.
function bar.Cursor()
  local _, cursor = Api("IsGamepadCursorActive")
  return Truthy(cursor)
end

-- The client's on-screen keyboard is up: every pad press is its own (MuMu
-- 2026-12-13: the D-pad also moved the window focus under it, and B closed the
-- window with it). The grace covers the press that closes it, which the client
-- takes before it reaches us.
bar.typingGrace = 0.3
function bar.Typing()
  local now = GetTime()
  local keyboard = U.G("GamepadKeyboardFrame")
  if keyboard and bar.Visible(keyboard) then
    bar.typedAt = now
    return true
  end
  return bar.typedAt ~= nil and now - bar.typedAt < bar.typingGrace
end

-- RB went down or up. Released soon, with nothing else pressed meanwhile, it
-- was a tap: Forever's "target the nearest enemy".
function bar.Tap(down)
  if down then
    bar.tapping = bar.hold == "" and not bar.lb and not bar.Cursor() or nil
  elseif bar.tapping then
    bar.tapping = nil
    Api("TargetNearestEnemy")
    return true
  end
end

-- R3 with nothing held: released within `bar.flipHold` seconds without
-- zooming, it turns the camera around; a second press turns it back (user
-- 2026-12-14). Held, R3 stays the zoom. Another command the player had on R3
-- is left alone.
bar.flipHold = 0.3

function bar.CanFlipCamera()
  return bar.M.gamepadBinds.ZoomRS()
end

function bar.FlipDown()
  if bar.CanFlipCamera() then bar.flipAt = GetTime() end
end

function bar.FlipUp()
  if not bar.flipAt then return end
  local short = GetTime() - bar.flipAt < bar.flipHold
  bar.flipAt = nil
  if short and not bar.M.gamepadBinds.zoomed then Api("FlipCameraYaw", 180) end
end

-- Y with nothing held: the client's own unit menu of the target.
function bar.TargetMenu()
  local _, exists = Api("UnitExists", "target")
  if Truthy(exists) and U.ShowUnitFrameMenu then
    U.ShowUnitFrameMenu(nil, "target")
  end
end

-- Back (unbound, gamepadbinds.lua): a tap opens the bags, a hold of
-- `bar.backHold` seconds the world map (user 2026-12-06). Both run as the
-- Quick Menu's own entries (quickmicrobar.lua), so they toggle the same window.
bar.backHold = 0.5

function bar.OpenMicro(label)
  if bar.M.padActions then return bar.M.padActions.Open(label) end
  local qa = bar.M.quickActions
  local micro = qa and qa.micro
  if not micro or not micro.list then return end
  local n
  for n = 1, table.getn(micro.list) do
    local entry = micro.list[n]
    if entry.label == label then
      if micro.Available(entry) then pcall(micro.Open, entry) end
      return
    end
  end
end

function bar.Back(down)
  if down then
    bar.backAt, bar.backLong = GetTime(), nil
  elseif bar.backAt then
    if not bar.backLong then bar.OpenMicro("BAGS") end
    bar.backAt, bar.backLong = nil, nil
  end
end

-- Once a frame while Back is down: the map as soon as the hold is long enough.
function bar.BackHeld(now)
  if bar.backLong or now - bar.backAt < bar.backHold then return end
  bar.backLong = true
  bar.OpenMicro("WORLD_MAP")
end

-- Start (unbound, gamepadbinds.lua): a tap on release toggles the Quick Menu,
-- never the Game Menu, and never opens it over an interface (WP.AnyOpen); held `bar.startHold` seconds it opens the radial wheel
-- (mobile/radialpad.lua; as Forever's Menu button), and a tap closes an open one.
-- Desktop has no Quick Menu: the tap toggles the Game Menu instead.
bar.startHold = 0.5

function bar.Start(down)
  if down then
    bar.startAt, bar.startLong = GetTime(), nil
    return
  end
  if not bar.startAt then return end
  local long = bar.startLong
  bar.startAt, bar.startLong = nil, nil
  local radial, qa, windows = bar.M.radialPad, bar.M.quickActions, bar.M.windowPad
  if long then
    -- The hold opened the wheel: letting go uses the focused segment when
    -- the radial "release" option is on (R.Release), else nothing.
    if radial and radial.Release and radial.Release() then bar.Turn(true) end
    return
  end
  if radial and radial.Active() then
    radial.Close()
  elseif qa and (qa.IsOpen() or not (windows and windows.AnyOpen())) then
    qa.Toggle()
  elseif not qa and bar.M.padActions then
    bar.M.padActions.Menu(windows)
  end
  -- Its bindings at once (ctx.menu), not at the next refresh.
  bar.Turn(true)
end

-- Once a frame while Start is down: the wheel as soon as the hold is long
-- enough, unless a menu is already open.
function bar.StartHeld(now)
  if bar.startLong or now - bar.startAt < bar.startHold then return end
  local radial, qa = bar.M.radialPad, bar.M.quickActions
  if not radial or radial.Active() or (qa and qa.IsOpen()) then return end
  bar.startLong = true
  radial.Open()
  bar.Turn(true)
end

-- A pad button went down or up (GAMEPAD_BUTTON_PRESSED / RELEASED).
function bar.Press(id, down)
  if not bar.bound or type(id) ~= "string" then return end
  -- Ahead of the menus below, so a release is never swallowed.
  if id == "RS" then bar.M.gamepadBinds.Zoom(down) end
  -- Any press needs the bindings of what is held now.
  bar.defer = nil
  if bar.Typing() then
    -- A release still lets a held button up.
    if not down then bar.down[id] = nil end
    bar.tapping, bar.backAt, bar.startAt = nil, nil, nil
    bar.inspect, bar.marking, bar.flipAt = nil, nil, nil
    return
  end
  if down and id ~= "RB" then bar.tapping = nil end
  if down then bar.flipAt = nil end
  -- LB used with another button is no tap: its bar shows at once.
  if down and id ~= "LB" and bar.lbAt then bar.lbAt, bar.dirty = nil, true end
  -- The Quick Menu takes every press but Start while open (quickpad.lua);
  -- a held button's release still counts, so it never stays down.
  local pad, dialogs, unitMenu = bar.M.quickPad, bar.M.dialogPad, bar.M.gamepadMenu
  local merchant, radial = bar.M.merchantPad, bar.M.radialPad
  -- The shortcut screen (padassign.lua) lies over any of them.
  local windows, assign, map = bar.M.windowPad, bar.M.padAssign, bar.M.mapPad
  if (assign and assign.Handle(id, down)) or (pad and pad.Handle(id, down)) or (dialogs and dialogs.Handle(id, down))
    or (merchant and merchant.Handle(id, down)) or (radial and radial.Handle(id, down))
    or (unitMenu and unitMenu.Handle(id, down))
    or (map and map.Handle(id, down))
    or (windows and windows.Handle(id, down)) then
    if bar.holdButtons[id] and not down then bar.down[id] = nil end
    bar.tapping, bar.backAt, bar.flipAt = nil, nil, nil
    return
  end
  local tap
  if bar.holdButtons[id] then
    if id == "RB" then
      -- A tap only counts with nothing held: read LT / LB first.
      if down then bar.Turn() end
      tap = bar.Tap(down) or bar.tapping
    end
    bar.down[id] = down or nil
  elseif down then
    -- LT and LB are seen only by polling: read them now, or a D-pad press in
    -- the frame LT went down would fire both the LT layer and the slot below.
    bar.Turn()
  end
  if id == "BACK" then
    bar.Back(down)
  elseif id == "START" then
    bar.Start(down)
  elseif down and not bar.holdButtons[id] and not bar.Cursor() then
    local slot = bar.PressSlot(id)
    if bar.ctx.auto then
      bar.ToggleAutocast(id)
    elseif bar.ctx.stance then
      bar.CastForm(id)
    elseif slot then
      Api("UseAction", slot)
    elseif id == "Y" and bar.lb and bar.applied == "" then
      -- LB + Y: the raid marker (on release; the friendly bar is the main page's).
      bar.marking = true
    elseif id == "Y" and not bar.lb and bar.applied == bar.BasicHold() then
      -- Y alone: the target menu on release. Where the main actions are.
      bar.inspect = true
    elseif (id == "B" or id == "X") and bar.applied == bar.BasicHold() and not bar.lb then
      bar.Basic(id)
    elseif id == "LS" and bar.applied == "" and not bar.lb then
      bar.AutoRun()
    elseif id == "RS" and bar.applied == "" and not bar.lb then
      bar.FlipDown()
    end
  elseif not down and id == "RS" then
    bar.FlipUp()
  elseif not down and id == "Y" and bar.inspect then
    -- As Forever, the target menu opens when Y is let go.
    bar.inspect = nil
    bar.TargetMenu()
  elseif not down and id == "Y" and bar.marking then
    bar.marking = nil
    bar.NextMarker()
  end
  local n
  for n = 1, table.getn(bar.buttons) do
    local button = bar.buttons[n]
    if button.spec.id == id then
      button.uuiUntil = nil
      local press = down and not bar.Off(n)
      bar.SetDown(button, press)
      if press then bar.Burst(button) end
    end
  end
  -- RB, RT and LT repaint only their shoulder here: the page is drawn when
  -- bar.shown changes, a frame after any binding write. LB's bar waits
  -- bar.friendlyDelay.
  if tap or (bar.holdButtons[id] and id ~= "LB") then
    bar.Turn()
    if bar.active then bar.PaintShoulders() end
  elseif id == "LB" then
    bar.Update()
  end
end

-- Four page numbers, each under the glyphs that hold it.
function bar.BuildTabs()
  local s = bar.scale
  local n, i
  for n = 1, table.getn(bar.holds) do
    local x = bar.TabX(n)
    local tab = CreateFrame("Frame", nil, bar.frame)
    tab:SetWidth(20 * s)
    tab:SetHeight(20 * s)
    tab:SetPoint("CENTER", bar.frame, "CENTER", x * s, bar.tabY * s)
    -- Idle and selected art both made once: a page change only shows / hides.
    tab.art = tab:CreateTexture(nil, "ARTWORK")
    tab.art:SetAllPoints(tab)
    tab.art:SetTexture(bar.TEXTURES .. "page-button")
    tab.sel = tab:CreateTexture(nil, "ARTWORK")
    tab.sel:SetAllPoints(tab)
    tab.sel:SetTexture(bar.TEXTURES .. "page-button-selected")
    tab.sel:Hide()
    tab.text = bar.Font(tab, 15)
    -- This font draws right of and above its anchor (measured on an emulator
    -- screenshot): nudged back to the middle of the circle.
    tab.text:SetPoint("CENTER", tab, "CENTER", -1.75, -0.75)
    tab.text:SetText(tostring(n))
    tab.glyphs = {}
    local ids = bar.holdGlyphs[n]
    local count = table.getn(ids)
    for i = 1, count do
      local glyph = tab:CreateTexture(nil, "ARTWORK")
      glyph:SetWidth(bar.rowGlyph * s)
      glyph:SetHeight(bar.rowGlyph * s)
      glyph:SetPoint("CENTER", bar.frame, "CENTER",
        (x + (i - (count + 1) / 2) * bar.pairGap) * s, (bar.tabY + bar.glyphUp) * s)
      glyph.uuiId = ids[i]
      bar.Glyph(glyph, ids[i])
      tab.glyphs[i] = glyph
    end
    -- Two holds at once: a plus between their glyphs.
    if count > 1 then
      local plus = bar.Font(tab, 18)
      plus:SetPoint("CENTER", bar.frame, "CENTER", x * s - 1.75,
        (bar.tabY + bar.glyphUp) * s - 1.5)
      plus:SetText("+")
    end
    bar.tabs[n] = tab
  end
end

function bar.PaintTabs()
  local page = not bar.Pet() and not bar.Stance() and bar.holdPage[bar.shown] or nil
  local n
  for n = 1, table.getn(bar.tabs) do
    local tab = bar.tabs[n]
    local selected = n == page
    if selected ~= (tab.uuiSelected or false) then
      tab.uuiSelected = selected
      if selected then
        tab.art:Hide()
        tab.sel:Show()
      else
        tab.sel:Hide()
        tab.art:Show()
      end
    end
  end
end

-- Targeting shoulders ---------------------------------------------------------------

function bar.BuildShoulders()
  local s = bar.scale
  local n
  for n = 1, table.getn(bar.shoulders) do
    local spec = bar.shoulders[n]
    local function Part(layer, rect)
      local tex = bar.frame:CreateTexture(nil, layer)
      tex:SetWidth(bar.shoulderWidth * s)
      tex:SetHeight(bar.shoulderHeight * s)
      bar.Place(tex, spec.x, spec.y * s)
      tex:SetTexture(bar.TEXTURES .. "gamepad-shoulders")
      tex:SetTexCoord(rect[1] / 512, rect[2] / 512, rect[3] / 512, rect[4] / 512)
      return tex
    end
    Part("BACKGROUND", spec.back)
    Part("BORDER", spec.icon)
    local pressed = Part("ARTWORK", spec.pressed)
    pressed:Hide()
    bar.shoulderPressed[spec.id] = pressed
    -- The bumper's glyph, top right as on the slots.
    local glyph = bar.frame:CreateTexture(nil, "OVERLAY")
    glyph:SetWidth(bar.slotGlyph * s)
    glyph:SetHeight(bar.slotGlyph * s)
    glyph:SetPoint("CENTER", pressed, "TOPRIGHT", -2 - 7.5 * s, -2 - 7.5 * s)
    bar.Glyph(glyph, spec.id)
    bar.shoulderGlyphs[spec.id] = glyph
  end
end

-- The pressed frame while the bumper is held.
function bar.PaintShoulders()
  local id, tex
  for id, tex in pairs(bar.shoulderPressed) do
    local held
    if id == "LB" then held = bar.lb else held = bar.down.RB end
    held = held and true or false
    if held ~= (tex.uuiHeld or false) then
      tex.uuiHeld = held
      if held then tex:Show() else tex:Hide() end
    end
  end
end

-- Stances and aspects ---------------------------------------------------------------
--
-- A slot at the top right of the D-pad, across from LB (user 2026-12-21, in
-- place of a help line entry): the stance or aspect in force, greyed with none,
-- under the LB + RT that opens their bar. Display only.

bar.formSlot = { x = -17, y = 64.5, size = 30 }

function bar.BuildForms()
  local s, spec = bar.scale, bar.formSlot
  local size = spec.size * s
  local slot = CreateFrame("Frame", "UnrealUIMobileGamepadForms", bar.frame)
  slot:SetWidth(size)
  slot:SetHeight(size)
  bar.Place(slot, spec.x, spec.y * s)
  Call(slot, "EnableMouse", false)
  slot:Hide()
  local shadow = slot:CreateTexture(nil, "BACKGROUND")
  Sized(shadow, slot, size * 88 / 64)
  bar.SlotArt(shadow, bar.slotArt.square.shadow)
  slot.icon = slot:CreateTexture(nil, "ARTWORK")
  Sized(slot.icon, slot, size - 6 * s)
  local border = slot:CreateTexture(nil, "OVERLAY")
  Sized(border, slot, size)
  bar.SlotArt(border, bar.slotArt.square.border)
  -- LB + RT side by side above, sized and spaced as the page numbers' LT + RT
  -- (user 2026-12-21: smaller than a slot's glyph).
  local up = (spec.size + bar.rowGlyph) / 2 * s
  local ids = { "LB", "RT" }
  slot.glyphs = {}
  local n
  for n = 1, table.getn(ids) do
    local glyph = slot:CreateTexture(nil, "OVERLAY")
    Sized(glyph, slot, bar.rowGlyph * s,
      (n == 1 and -0.5 or 0.5) * bar.pairGap * s, up)
    glyph.uuiId = ids[n]
    bar.Glyph(glyph, ids[n])
    slot.glyphs[n] = glyph
  end
  local plus = bar.Font(slot, 18)
  plus:SetPoint("CENTER", slot, "CENTER", -1.75, up - 1.5)
  plus:SetText("+")
  bar.forms = slot
end

-- The icon of the stance or aspect in force, else of the first one; and whether
-- one is in force.
function bar.FormInForce()
  local first
  local n
  for n = 1, table.getn(bar.M.gamepadBinds.slots) do
    local texture, active = bar.FormInfo(n)
    if not texture then break end
    if active then return texture, true end
    first = first or texture
  end
  return first, false
end

function bar.PaintForms()
  local slot = bar.forms
  local texture, active
  if bar.ctx.forms then texture, active = bar.FormInForce() end
  if not texture then
    if slot:IsShown() then slot:Hide() end
    return
  end
  if texture ~= slot.uuiPath then
    slot.uuiPath = texture
    slot.icon:SetTexture(texture)
    slot.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  end
  local shade = active and 1 or 0.45
  if shade ~= slot.uuiShade then
    slot.uuiShade = shade
    slot.icon:SetVertexColor(shade, shade, shade)
  end
  if not slot:IsShown() then slot:Show() end
end

-- Help line ----------------------------------------------------------------------------

function bar.CommandText(command)
  if not command then return nil end
  local _, _, party = string.find(command, "^TARGETPARTYMEMBER(%d)$")
  if party then
    return string.format(bar.M.L("GAMEPAD_PARTY"), tonumber(party))
  end
  if bar.commands[command] then return bar.M.L(bar.commands[command]) end
  local name = U.G("BINDING_NAME_" .. command)
  return type(name) == "string" and name or command
end

-- One container per held state ("none", "LB", "page"): a page change shows
-- one and hides another; text is laid out only when it changes (bar.BuildHelp).
bar.helpBoxes = {}

function bar.HelpHeld()
  if bar.Pet() then return bar.ctx.auto and "petauto" or "pet" end
  if bar.Stance() then return "stance" end
  return bar.shown ~= "" and "page" or bar.Friendly() and "LB" or "none"
end

function bar.HelpBox(held)
  local box = bar.helpBoxes[held]
  if box then return box end
  box = CreateFrame("Frame", nil, bar.frame)
  box:SetAllPoints(bar.frame)
  Call(box, "EnableMouse", false)
  box:Hide()
  box.legend = {}
  bar.helpBoxes[held] = box
  return box
end

function bar.Entry(box, n)
  local entry = box.legend[n]
  if entry then return entry end
  entry = {
    box = box,
    glyph = box:CreateTexture(nil, "ARTWORK"),
    text = bar.Font(box, 13),
  }
  entry.glyph:SetWidth(bar.GlyphSide(box))
  entry.glyph:SetHeight(bar.GlyphSide(box))
  box.legend[n] = entry
  return entry
end

local function TextWidth(fs)
  local ok, width = Call(fs, "GetStringWidth")
  return ok and tonumber(width) or 80
end

-- The room one half of the help line has, from its side margin to the page
-- numbers in the middle (bar units). The bar is as wide as the screen.
-- Desktop: the line is a row of its own, so a half may take what `other`, the
-- width of the other half's entries, leaves.
function bar.HelpRoom(margin, other)
  local width = (tonumber(UIParent:GetWidth()) or 1365) / bar.zoom
  if bar.M.desktop then
    width = tonumber(bar.frame:GetWidth()) or width
    return math.max(width / 2 - margin - 8, width - 2 * margin - 16 - other)
  end
  local tabs = (1.5 * 40 + 10) * bar.scale   -- outer page circle's edge
  return width / 2 - tabs - margin - 8
end

-- "Press / Hold: what" on two lines: the glyph beside it is tall enough.
function bar.HelpSplit(entry)
  local first, last = string.find(entry.label, " / ", 1, true)
  if not first then return end
  if not entry.second then
    entry.second = bar.Font(entry.box, 13)
  end
  entry.text:SetText(string.sub(entry.label, 1, first - 1))
  entry.second:SetText(string.sub(entry.label, last + 1))
  entry.split = true
  entry.textWidth = math.max(TextWidth(entry.text), TextWidth(entry.second))
end

function bar.HelpFont(fs, size)
  local ok, path = Call(fs, "GetFont")
  if ok and path then Call(fs, "SetFont", path, size, "OUTLINE") end
end

-- Keeps one half clear of the page numbers: two-line labels first (widest
-- first), then narrower gaps and margin, then smaller words. Glyphs keep
-- their size. Returns the side's width, gap and margin.
function bar.FitHelp(list, side)
  local gap, margin, size = 16, bar.margin, 13
  local function Total(half)
    half = half or side
    local total, n = 0, nil
    for n = 1, table.getn(list) do
      if list[n].side == half then
        total = total + bar.GlyphSide(list[n].box) + 4 + list[n].textWidth
          + (list[n].extra or 0) + (total > 0 and gap or 0)
      end
    end
    return total
  end
  local other = Total(side == "LEFT" and "RIGHT" or "LEFT")
  while Total() > bar.HelpRoom(margin, other) do
    local widest, n = nil, nil
    for n = 1, table.getn(list) do
      local entry = list[n]
      if entry.side == side and not entry.split
        and string.find(entry.label, " / ", 1, true)
        and (not widest or entry.textWidth > widest.textWidth) then
        widest = entry
      end
    end
    if not widest then break end
    bar.HelpSplit(widest)
  end
  if Total() > bar.HelpRoom(margin, other) then gap, margin = 8, math.min(16, margin) end
  while Total() > bar.HelpRoom(margin, other) and size > 9 do
    size = size - 1
    local n
    for n = 1, table.getn(list) do
      local entry = list[n]
      if entry.side == side then
        bar.HelpFont(entry.text, size)
        entry.textWidth = TextWidth(entry.text)
        if entry.split then
          bar.HelpFont(entry.second, size)
          entry.textWidth = math.max(entry.textWidth, TextWidth(entry.second))
        end
      end
    end
  end
  return Total(), gap, margin
end

-- Shows the box of what is held; builds it the first time only.
function bar.PaintHelp()
  local held = bar.HelpHeld()
  if held == bar.helpHeld then return end
  local old = bar.helpHeld and bar.helpBoxes[bar.helpHeld]
  if old then old:Hide() end
  bar.helpHeld = held
  local box = bar.HelpBox(held)
  if not box.signature then bar.LayHelp(held, box) end
  box:Show()
end

-- The command a help item names. Buttons the bar writes itself are read from
-- what it wants with nothing held, so its own RT / RB writes never change the
-- line (GAMEPAD_BINDINGS_CHANGED would rebuild it on every page).
function bar.HelpCommand(item)
  local binds = bar.M.gamepadBinds
  local id = item[1]
  if item.layer == "LB" and binds.friendly[id] then return binds.friendly[id] end
  if not item.layer and bar.bound and binds.Store().original then
    local i
    for i = 1, table.getn(binds.base) do
      if binds.base[i] == id then
        local base = binds.Wanted("")
        return base[id]
      end
    end
  end
  local _, command = binds.Read(item.layer, id)
  return command
end

-- Lays out again every box made so far whose text changed (bindings, glyph
-- style). Run from the periodic refresh, never in a frame that turns a page.
function bar.BuildHelp()
  bar.helpDirty = nil
  local held, box
  for held, box in pairs(bar.helpBoxes) do bar.LayHelp(held, box) end
end

function bar.LayHelp(held, box)
  local list = bar.help[held]
  local shown, signature = {}, held .. (bar.family or "")
  local n
  for n = 1, table.getn(list) do
    local item = list[n]
    local text
    if item.pet and not bar.ctx.pet then
      text = nil
    elseif item.key then
      text = bar.M.L(item.key)
    else
      text = bar.CommandText(bar.HelpCommand(item))
    end
    if text then
      table.insert(shown, { id = item[1], also = item.also, text = text })
      signature = signature .. item[1] .. (item.also or "") .. text
    end
  end
  if signature == box.signature then return end
  box.signature = signature

  -- One line under each half, from its screen side.
  local used = {}
  for n = 1, table.getn(shown) do
    local entry = bar.Entry(box, n)
    bar.Glyph(entry.glyph, shown[n].id)
    bar.HelpFont(entry.text, 13)
    entry.text:SetText(shown[n].text)
    if entry.second then
      bar.HelpFont(entry.second, 13)
      entry.second:Hide()
    end
    entry.label, entry.split = shown[n].text, false
    entry.textWidth = TextWidth(entry.text)
    -- Two buttons: "+" and the second glyph sit between the first and the text.
    entry.also, entry.extra = shown[n].also, nil
    if entry.also then
      if not entry.glyph2 then
        entry.glyph2 = entry.box:CreateTexture(nil, "ARTWORK")
        entry.plus = bar.Font(entry.box, 13)
        entry.plus:SetText("+")
      end
      entry.glyph2:SetWidth(bar.GlyphSide(box))
      entry.glyph2:SetHeight(bar.GlyphSide(box))
      bar.Glyph(entry.glyph2, entry.also)
      entry.extra = bar.GlyphSide(box) + 4 + TextWidth(entry.plus) + 4
    end
    entry.side = bar.leftHand[shown[n].id] and "LEFT" or "RIGHT"
    used[n] = entry
  end
  local _, gapLeft, marginLeft = bar.FitHelp(used, "LEFT")
  local right, gapRight, marginRight = bar.FitHelp(used, "RIGHT")
  local x = { LEFT = marginLeft, RIGHT = -marginRight - right }
  local gap = { LEFT = gapLeft, RIGHT = gapRight }
  local y = bar.helpY or -43 * bar.scale - bar.legendHeight / 2 - 4
  for n = 1, table.getn(box.legend) do
    local entry = box.legend[n]
    if n <= table.getn(shown) then
      entry.glyph:ClearAllPoints()
      entry.glyph:SetPoint("LEFT", bar.frame, entry.side, x[entry.side], y)
      entry.text:ClearAllPoints()
      -- The text hangs from the last glyph.
      local last = entry.glyph
      if entry.also then
        entry.plus:ClearAllPoints()
        entry.plus:SetPoint("LEFT", entry.glyph, "RIGHT", 4, 0)
        entry.glyph2:ClearAllPoints()
        entry.glyph2:SetPoint("LEFT", entry.plus, "RIGHT", 4, 0)
        entry.glyph2:Show()
        entry.plus:Show()
        last = entry.glyph2
      elseif entry.glyph2 then
        entry.glyph2:Hide()
        entry.plus:Hide()
      end
      if entry.split then
        entry.text:SetPoint("LEFT", last, "RIGHT", 4, 8)
        entry.second:ClearAllPoints()
        entry.second:SetPoint("LEFT", last, "RIGHT", 4, -8)
        entry.second:Show()
      else
        entry.text:SetPoint("LEFT", last, "RIGHT", 4, 0)
      end
      entry.glyph:Show()
      entry.text:Show()
      x[entry.side] = x[entry.side] + bar.GlyphSide(box) + 4 + entry.textWidth
        + (entry.extra or 0) + gap[entry.side]
    else
      entry.glyph:Hide()
      entry.text:Hide()
      if entry.second then entry.second:Hide() end
      if entry.glyph2 then
        entry.glyph2:Hide()
        entry.plus:Hide()
      end
    end
  end
end

-- Bar ----------------------------------------------------------------------------------

function bar.Create()
  if bar.frame then return end
  local s = bar.scale
  local frame = CreateFrame("Frame", "UnrealUIMobileGamepadBar", UIParent)
  -- As wide as the screen; it takes no mouse, so the middle stays free.
  frame:SetHeight(86 * s)
  if bar.M.desktop then
    bar.M.PlaceBar(frame, bar)
  else
    frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0,
      bar.bottom + bar.legendHeight + 4)
    frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 0,
      bar.bottom + bar.legendHeight + 4)
    frame:SetFrameStrata("MEDIUM")
    frame:SetScale(bar.zoom)
  end
  frame:Hide()
  bar.frame = frame
  local n
  for n = 1, table.getn(bar.layout) do bar.Build(n) end
  bar.BuildTabs()
  bar.BuildShoulders()
  bar.BuildForms()
  if bar.M.BarMade then bar.M.BarMade(frame) end
end

-- "Controller buttons" setting: the family the player forces, nil for Auto.
function bar.GlyphStyle()
  return bar.M.gamepadBinds.Store().glyphs
end

function bar.SetGlyphStyle(value)
  if not bar.glyphs[value] then value = nil end
  bar.M.gamepadBinds.Store().glyphs = value
  bar.SetFamily(U.Gamepad.Detect())
  -- Also redraws the glyphs on the client's own texts.
  local legend = bar.M.gamepadLegend
  if legend and legend.on then legend.Refresh() end
end

-- `family` is the detected one; the forced setting wins over it.
function bar.SetFamily(family)
  family = bar.GlyphStyle() or family
  if family ~= "playstation" and family ~= "switch" then family = "xbox" end
  if family == bar.family then return end
  bar.family = family
  if not bar.frame then return end
  local n
  for n = 1, table.getn(bar.buttons) do bar.Dress(bar.buttons[n]) end
  local i
  for n = 1, table.getn(bar.tabs) do
    for i = 1, table.getn(bar.tabs[n].glyphs) do
      bar.Glyph(bar.tabs[n].glyphs[i], bar.tabs[n].glyphs[i].uuiId)
    end
  end
  local id, glyph
  for id, glyph in pairs(bar.shoulderGlyphs) do bar.Glyph(glyph, id) end
  for n = 1, table.getn(bar.forms.glyphs) do
    bar.Glyph(bar.forms.glyphs[n], bar.forms.glyphs[n].uuiId)
  end
  -- Glyphs of every help box are set again on the next refresh.
  local held, box
  for held, box in pairs(bar.helpBoxes) do box.signature = nil end
  bar.helpDirty = true
end

function bar.Enabled()
  return not bar.M.gamepadBinds.Store().off
end

function bar.SetEnabled(value)
  bar.M.gamepadBinds.Store().off = (not value) and true or nil
  bar.Update()
end

-- The touch HUD leaves or comes back at once.
function bar.MoveTouchHud()
  local arc, pages = bar.M.hudArc, bar.M.pageButtons
  if pages then pages.settleUntil = GetTime() + pages.settle end
  if arc then
    arc.Settle()
    arc.Apply()
  end
end

function bar.SetActive(active)
  if active == bar.active then return end
  bar.active = active
  if active then
    bar.Create()
    local family = U.Gamepad.Detect()
    bar.family = nil
    bar.SetFamily(family)
    bar.familyAt = GetTime() + bar.slow
    bar.flashing = nil
    local n
    for n = 1, table.getn(bar.buttons) do
      bar.buttons[n].uuiUntil = nil
      bar.SetDown(bar.buttons[n], false)
    end
    -- From now on hudarc.lua and pagebuttons.lua also move buttons in combat.
    bar.movesHud = true
    -- Nothing held is page 1, whatever touch had selected.
    if bar.applied == "" or bar.M.gamepadBinds.byPress[bar.applied] then bar.Select(1) end
  else
    if bar.frame then bar.frame:Hide() end
  end
  bar.MoveTouchHud()
  if bar.M.OnPadActive then bar.M.OnPadActive(active) end
end

function bar.SetBound(bound)
  if bound == bar.bound then return end
  bar.bound = bound
  -- Without the controller, touch paging starts from page 1 again.
  if not bound then
    bar.down, bar.hold, bar.shown, bar.lb = {}, "", "", false
    bar.applied, bar.tapping = "", nil
    bar.Select(1)
  end
end

-- The cursor, which a finger moves; nil when unreadable. (Not bar.Cursor:
-- that is the pad cursor, and one name hid the other: B always counted as
-- "in a window", user 2026-12-05.)
function bar.Pointer()
  local read = U.G("GetCursorPosition")
  if type(read) ~= "function" then return nil end
  local ok, x, y = pcall(read)
  if ok then return x, y end
end

function bar.ShiftDown()
  local read = U.G("IsShiftKeyDown")
  if type(read) ~= "function" then return false end
  local ok, down = pcall(read)
  return ok and down and down ~= 0 and true or false
end

-- The client's movement stick, and the HUD camera stick when it is on, kept
-- off screen while the pad HUD is held.
function bar.HoldStick(on, show)
  local stick = bar.M.moveStick
  if stick then stick.Suppress(on, show) end
  local camera = bar.M.cameraStick
  if camera then camera.Suppress(on, show) end
end

-- Whether the HUD should be the controller's right now. A keyboard shortcut
-- with Shift (Shift+Win+S, a screenshot) also ends the client's "last input
-- was the pad": if Shift is down as that happens, the pad HUD stays until the
-- pad is used again or the cursor moves (a touch).
function bar.InUse()
  if not bar.bound then
    bar.keyHeld = nil
    bar.HoldStick(false, true)
    return false
  end
  if U.Gamepad.Active() then
    bar.keyHeld = nil
    bar.HoldStick(false)
    return true
  end
  -- Desktop: a key is the keyboard taking over, Shift or not.
  if not bar.active or bar.M.desktop then return false end
  local x, y = bar.Pointer()
  if not bar.keyHeld then
    if not bar.ShiftDown() then return false end
    bar.keyHeld, bar.keyX, bar.keyY = true, x, y
  elseif x ~= bar.keyX or y ~= bar.keyY then
    bar.keyHeld = nil
    bar.HoldStick(false, true)
    return false
  end
  bar.HoldStick(true)
  return true
end

-- The client's interact button (InteractFrame: its X hint, button and name all
-- hang from its centre) is not drawn while the pad holds the HUD: the X slot
-- shows what it offers (user 2026-12-05). It is parked off screen, not hidden:
-- bar.InteractIcon reads whether InteractButton is visible. The client gives it
-- one point on WorldFrame (emulator probe 2026-12-05); that point comes back
-- with the touch HUD. Checked again on every refresh, in case the client places
-- it again.
bar.interactAway = 20000

function bar.MoveInteract(on)
  if bar.M.desktop then return end
  if not on and not bar.interactHome then return end
  local frame = U.G("InteractFrame")
  if not frame then return end
  local ok, point, rel, relPoint, x, y = pcall(frame.GetPoint, frame, 1)
  if not ok or not point then return end
  local name = rel
  if type(rel) ~= "string" then
    local _, read = Call(rel, "GetName")
    name = read
  end
  local ours = name == "UnrealUIMobileGamepadBar"
  if on then
    if ours then return end
    bar.interactHome = { point, rel, relPoint, x, y }
    frame:ClearAllPoints()
    -- Anchored to the bar: its name marks the point as ours.
    frame:SetPoint("CENTER", bar.frame, "RIGHT", bar.interactAway, 0)
  else
    local home = bar.interactHome
    bar.interactHome = nil
    if not ours then return end
    frame:ClearAllPoints()
    frame:SetPoint(home[1], home[2], home[3], home[4], home[5])
  end
end

-- Follows the client's own HUD: hidden whenever its spell buttons are.
function bar.HudVisible()
  if bar.M.desktop then return true end
  if bar.M.chat and bar.M.chat.full then return false end
  local _, main = Call(U.G("ActionButton1"), "IsVisible")
  local _, bonus = Call(U.G("BonusActionButton1"), "IsVisible")
  return Truthy(main) or Truthy(bonus)
end

function bar.Update(full)
  local bound = bar.M.gamepad.IsOn() and bar.Enabled() and true or false
  bar.SetBound(bound)
  bar.Turn(full)
  bar.drawn = bar.shown
  bar.SetActive(bar.InUse())
  bar.MoveInteract(bar.active)
  if not bar.active then
    if bar.M.EditShow then bar.M.EditShow() end
    return
  end
  if not bar.HudVisible() then
    if bar.frame:IsShown() then bar.frame:Hide() end
    return
  end
  if not bar.frame:IsShown() then bar.frame:Show() end
  local now = GetTime()
  if now >= (bar.resolveAt or 0) then
    bar.resolveAt = now + bar.slow
    bar.Resolve()
  end
  -- A page change only swaps prepared containers (view, tabs, help line);
  -- the buttons' own state follows next frame.
  local turned = bar.ShowView(bar.ViewKey())
  bar.PaintTabs()
  bar.PaintShoulders()
  bar.PaintForms()
  bar.PaintHelp()
  if turned then
    bar.dirty = true
    return
  end
  local n
  for n = 1, table.getn(bar.buttons) do bar.Refresh(n) end
  if bar.helpDirty then bar.BuildHelp() end
end

-- A short flash for a shown slot used any other way, a tap included.
function bar.Used(slot)
  if not bar.active then return end
  local n
  for n = 1, table.getn(bar.buttons) do
    local button = bar.buttons[n]
    if button.uuiSlot == slot and not button.uuiDown and not bar.Off(n) then
      button.uuiUntil = GetTime() + bar.flash
      bar.flashing = true
      bar.SetDown(button, true)
      bar.Burst(button)
    end
  end
end

-- Ends flashes on time, every frame while one runs (the refresh is slower).
function bar.Unflash(now)
  local left = nil
  local n
  for n = 1, table.getn(bar.buttons) do
    local button = bar.buttons[n]
    if button.uuiUntil then
      if now >= button.uuiUntil then
        button.uuiUntil = nil
        bar.SetDown(button, false)
      else
        left = true
      end
    end
  end
  bar.flashing = left
end

function bar.Hook()
  if bar.hooked then return end
  bar.hooked = true
  if type(U.RegisterActionUsed) == "function" then U.RegisterActionUsed(bar.Used) end
end

U.RegisterEvent("GAMEPAD_BUTTON_PRESSED", function(_, id) bar.Press(id, true) end)
U.RegisterEvent("GAMEPAD_BUTTON_RELEASED", function(_, id) bar.Press(id, false) end)
-- A release can be lost with the controller.
U.RegisterEvent("GAMEPAD_DISCONNECTED", function()
  bar.down, bar.tapping = {}, nil
end)
-- Connected / setting changes (mobile/gamepad.lua polls and listens).
bar.M.gamepad.OnChange(function() bar.dirty = true end)

-- Context of B and X (bar.ReadContext). SPELLCAST_START carries the cast time
-- in ms second; a channel's may come first or second (castbar.lua reads both).
U.RegisterEvent("SPELLCAST_START", function(_, _, ms) bar.Casting("castUntil", ms) end)
U.RegisterEvent("SPELLCAST_DELAYED", function(_, ms)
  if bar.castUntil > 0 then bar.castUntil = bar.castUntil + (tonumber(ms) or 0) / 1000 end
end)
U.RegisterEvent("SPELLCAST_STOP", function() bar.Casting("castUntil", 0) end)
U.RegisterEvent("SPELLCAST_FAILED", function() bar.Casting("castUntil", 0) end)
U.RegisterEvent("SPELLCAST_INTERRUPTED", function()
  bar.Casting("castUntil", 0)
  bar.Casting("channelUntil", 0)
end)
U.RegisterEvent("SPELLCAST_CHANNEL_START", function(_, a, b)
  bar.Casting("channelUntil", tonumber(a) or tonumber(b))
end)
U.RegisterEvent("SPELLCAST_CHANNEL_UPDATE", function(_, ms) bar.Casting("channelUntil", ms) end)
U.RegisterEvent("SPELLCAST_CHANNEL_STOP", function() bar.Casting("channelUntil", 0) end)
U.RegisterEvent("PLAYER_ENTER_COMBAT", function()
  bar.melee = true
  if bar.bound then bar.dirty = true end
end)
U.RegisterEvent("PLAYER_LEAVE_COMBAT", function()
  bar.melee = false
  if bar.bound then bar.dirty = true end
end)
U.RegisterEvent("PLAYER_TARGET_CHANGED", function()
  bar.ForgetMarkerScan()
  if bar.bound then bar.dirty = true end
end)
U.RegisterEvent("RAID_TARGET_UPDATE", function()
  bar.LearnMark()
  bar.ForgetMarkerScan()
  if bar.bound then bar.dirty = true end
end)
-- After a fight or a zone change the marked mobs are gone.
local function FreeMarkers()
  bar.marks = {}
  bar.ForgetMarkerScan()
end
U.RegisterEvent("PLAYER_REGEN_ENABLED", FreeMarkers)
U.RegisterEvent("PLAYER_ENTERING_WORLD", FreeMarkers)
-- A pet came or went, or its bar changed (the periodic refresh also reads it).
U.RegisterEvent("UNIT_PET", function()
  if bar.bound then bar.dirty = true end
end)
U.RegisterEvent("PET_BAR_UPDATE", function()
  if bar.bound then bar.dirty = true end
end)
-- A stance was taken, left or learned.
U.RegisterEvent("UPDATE_SHAPESHIFT_FORM", function()
  if bar.bound then bar.dirty = true end
end)
U.RegisterEvent("UPDATE_SHAPESHIFT_FORMS", function()
  if bar.bound then bar.dirty = true end
end)

bar.driver = CreateFrame("Frame", nil, UIParent)
bar.elapsed = 0
bar.readyAt = GetTime() + bar.settle
-- GAMEPAD_ACTIVE_CHANGED and GAMEPAD_BINDINGS_CHANGED were seen firing on
-- Android (emulator 2026-12-05); GAMEPAD_FAMILY_CHANGED is a name only. The
-- input source is still polled at bar.period, in case one does not fire.
bar.events = { "PLAYER_ENTERING_WORLD", "GAMEPAD_ACTIVE_CHANGED",
  "GAMEPAD_FAMILY_CHANGED", "GAMEPAD_BINDINGS_CHANGED" }
do
  local n
  for n = 1, table.getn(bar.events) do
    pcall(bar.driver.RegisterEvent, bar.driver, bar.events[n])
  end
end
bar.driver:SetScript("OnEvent", function(_, name)
  if name == "GAMEPAD_ACTIVE_CHANGED" then
    bar.dirty = true
  elseif name == "GAMEPAD_FAMILY_CHANGED" then
    bar.familyAt, bar.dirty = 0, true
  elseif name == "GAMEPAD_BINDINGS_CHANGED" then
    bar.helpDirty = true
  else
    bar.readyAt = GetTime() + bar.settle
    bar.down, bar.tapping = {}, nil
    bar.castUntil, bar.channelUntil, bar.melee = 0, 0, false
  end
end)
bar.driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if bar.lastTick then bar.elapsed = bar.elapsed + (now - bar.lastTick) end
  bar.lastTick = now
  -- Set in a loading event of a reload, where GetTime() reads 0 (knowledge.json
  -- / api.gettime_zero_at_entering_world): the wait starts now.
  if bar.readyAt <= bar.settle then bar.readyAt = now + bar.settle end
  -- Every frame only while the pad drives the HUD: LT and LB are seen only by
  -- polling GetGamepadHeldModifiers. RT / RB come from button events, the
  -- input source from GAMEPAD_ACTIVE_CHANGED; both are polled at bar.period.
  -- No controller: nothing but this timer.
  -- bar.defer: a page was painted last frame; its bindings are written now,
  -- even without the pad active. A hold drawn differently from bar.drawn
  -- (changed here or by a press event) is painted this frame.
  local lb, deferred = bar.lb, bar.defer
  bar.defer = nil
  -- The keyboard came or went: bindings at once. Polled every frame, so the
  -- press that closes it still finds it recent (bar.Typing).
  if bar.bound then
    local typing = bar.Typing()
    if typing ~= bar.wasTyping then bar.wasTyping, bar.dirty = typing, true end
  end
  if bar.active or deferred then bar.Turn() end
  if bar.bound then bar.Settle() end
  if bar.flashing then bar.Unflash(now) end
  if bar.backAt then bar.BackHeld(now) end
  if bar.startAt then bar.StartHeld(now) end
  -- Every frame, so a stick the client shows late does not linger.
  if bar.keyHeld then bar.HoldStick(true) end
  if bar.melee or bar.flashOn then bar.AttackFlash(now) end
  if not bar.dirty and bar.shown == bar.drawn and bar.lb == lb
    and bar.elapsed < bar.period then
    -- Idle frames keep the hidden pages painted, one button each.
    if bar.active and bar.resolveAt and bar.viewKey then bar.Warm() end
    return
  end
  if not bar.ready then
    if not U.G("ActionButton1") then
      bar.elapsed = 0
      return
    end
    bar.ready = true
    bar.Hook()
  end
  bar.dirty, bar.elapsed = nil, 0
  if bar.active and now >= (bar.familyAt or 0) then
    bar.familyAt = now + bar.slow
    bar.SetFamily(U.Gamepad.Detect())
  end
  bar.Update(true)
end)
