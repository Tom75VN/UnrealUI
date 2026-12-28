-- unrealUI :: mobile/settingswindow.lua
--
-- Mobile client: the Unreal UI settings window, touch-first and landscape
-- (user request, 2026-12-03). Dedicated mobile code in the quest journal's
-- frame, like the Character and Social windows; the settings themselves are
-- mobile/settingsdata.lua's rows on the shared settings logic, unrealQuest's
-- and unrealMap's among them (mobile/settingsaddons.lua). The desktop window
-- (modules/settings.lua, gamesettings.lua) is unchanged.
--
--   Header:  addon logo in the journal's emblem ring, title, version, Close.
--   Left:    one tab per category, icon + label, gold when selected; the
--            tabs scroll like the rows once they no longer fit.
--   Content: fixed band with the category's name and a line about it, or, for
--            a category with `pages` (unrealQuest), its name and one button per
--            page at the right (user request, 2026-12-04: one menu entry per
--            addon); the rows, scrolled by dragging; fixed footer with the pending /
--            reload notice and large Cancel and Apply buttons.
--
-- Smooth scrolling: rows move by the finger's exact distance and glide on
-- after a flick. Nothing clips on this client (no ScrollFrame,
-- map.worldmap_zoom_scaled_canvas_unclipped), so a row half out of the list
-- is covered instead: the window header (S.chrome), the category band and
-- the footer are frames above the rows, each drawn with the same fill and
-- border art as what lies under it, cut to its place by texture coords.
-- They also take the taps on a covered part of a row.
--   Rows:    sections with a divider; whole-row taps; right-aligned switches
--            for on/off values; segments (language) and cards (theme) for one
--            of several; profile rows with a check; actions with a button
--            behind a confirm. A description wraps under every title, and a
--            value that only shows after a reload says so.
--
-- Search fields, result lists and page steppers act at once.
--
-- Values are staged: a tap changes what the row shows, Apply writes them all,
-- Cancel or Close drops them (Close asks first when something is pending).
-- After Apply the footer asks for a reload when one is needed, and Apply
-- becomes Reload (ReloadUI guarded as /rl does, core/commands.lua).
--
-- Sizes are design units of a 941-high screen times one scale
-- (Client.GetMobileJournalScale), so the window fits any height and widens
-- with the screen. The side insets keep everything clear of notches and
-- rounded corners; no safe-area API reaches addons on this client, so the
-- inset is a share of the width, as the movement stick's
-- (mobile/movestick.lua). Touch targets are at least TOUCH design units:
-- about 48dp on a phone landscape screen of ~390dp height.
--
-- U.OpenSettings, U.OpenSettingsPage, U.CloseSettings and the Unreal UI
-- U.OpenGameSettings scope open this window on mobile (S.Route), sibling
-- addons' scopes and page ids on their category here.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile or not UnrealUI then return end

local M = UnrealUIMobile
local QJ = M.questJournal
local SD = M.settingsData
if not QJ or not QJ.Client or not SD then return end

local S = {
  Client = QJ.Client,
  U = UnrealUI,
  SD = SD,
  NAME = "UnrealUIMobileSettings",
  WHITE = "Interface\\Buttons\\WHITE8X8",
  MOBILE = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\",
  REFRESH_INTERVAL = 0.25,
  IDLE_REFRESH = 2,
  -- Frame levels over their parent: rows sit at content + 1..3.
  CHROME_RAISE = 30,
  BAND_RAISE = 10,
  -- Scrolling (seconds; design units, per second where a speed).
  TOUCH_GAP = 0.12,     -- no cursor move this long: the next move is a new touch
  RELEASE_GAP = 0.08,   -- no move this long during a drag: the finger left
  JUMP = 200,           -- one frame's move this far: a new touch, not a drag
  FRICTION = 5,         -- glide slows by e^-FRICTION per second
  FLING_MIN = 450,      -- slower releases stop dead
  FLING_MAX = 6000,
  GLIDE_STOP = 25,
  ARROW_SPEED = 1500,   -- an arrow tap glides about ARROW_SPEED / FRICTION
  TAP_GUARD = 0.25,     -- a tap this soon after a drag or glide only stops it
  built = false,
  buildFailed = false,
  shown = false,
  category = "general",
  subpages = {},      -- category id -> the page picked in its band
  pending = {},       -- key -> { value = staged value }
  offsets = {},       -- category or page id -> scroll offset, design units
  offset = 0,
  maxOffset = 0,
  velocity = 0,
  -- The left menu's own scroll; the rows' is on S itself (same fields).
  navScroll = { offset = 0, maxOffset = 0, velocity = 0 },
  errors = 0,
}
M.settingsWindow = S

S.ART = {
  emblem = S.MOBILE .. "spellbook-header-emblem",
  diamond = S.MOBILE .. "quick-drawer-diamond",
  divider = S.MOBILE .. "quick-drawer-divider",
  line = S.MOBILE .. "quick-drawer-line",
  -- The client's own page arrows (core/media.lua prevPage / nextPage).
  prevPage = "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up",
  prevPageOff = "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Disabled",
  nextPage = "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up",
  nextPageOff = "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Disabled",
  toggleOn = S.MOBILE .. "quick-drawer-toggle-on",
  toggleOff = S.MOBILE .. "quick-drawer-toggle-off",
}

-- Header emblem (mobile/character.lua CH.EMBLEM).
S.EMBLEM = { canvas = { 256, 128 }, box = { 141, 112 }, centre = { 74, 54.5 }, logo = 86 }

-- The Warfront and Homefront cards left of Close (modules/warfrontpromo.lua,
-- its desktop cards on this window's dark button). Touch has no hover, so their
-- colour shows at rest. `room`: what the window's own title keeps.
S.PROMO = {
  width = 372, height = 76, gap = 16, closeGap = 20, y = 51, room = 320,
  inset = 9, tintShare = 0.85, tintAlpha = 0.5,
  emblem = 56, emblemX = 20,
  textX = 92, wordY = 11, wordHeight = 26,
  labelY = 53, labelSize = 22, labelMin = 18,
  arrowHeight = 30, arrowRight = 22,
}

-- Design units (Client.MOBILE_JOURNAL: 941-high screen).
S.SPEC = {
  SAFE_SHARE = 0.03, SAFE_MIN = 18,
  NAME_X = 160, NAME_Y = 32, NAME_SIZE = 42,
  SUB_Y = 72, SUB_SIZE = 28, DIAMOND = 26, DIAMOND_GAP = 8,
  TOUCH = 104,
  NAV_TOP = 134, NAV_WIDTH = 300, NAV_MIN = 84, NAV_GAP = 12, NAV_BOTTOM = 30,
  NAV_ICON = 50, NAV_ICON_X = 22, NAV_TEXT_X = 88, NAV_TEXT_Y = -2, NAV_SIZE = 30,
  CONTENT_GAP = 18,
  PAD_X = 34, HEAD = 116, HEAD_TITLE_Y = 26, HEAD_TITLE_SIZE = 38, HEAD_SUB_Y = 72, HEAD_SUB_SIZE = 25,
  RULE = 16,
  FOOT = 140, BUTTON_HEIGHT = 104, BUTTON_WIDTH = 300, BUTTON_GAP = 22, BUTTON_BOTTOM = 18,
  PREVIEW_MARGIN = 4,       -- Nameplates page: the plate preview's top/bottom margin
  BUTTON_SIZE = 32, NOTICE_SIZE = 25,
  LIST_TOP_GAP = 10, LIST_BOTTOM_GAP = 10, SCROLL_GAP = 18, SCROLL_RIGHT = 14,
  SECTION = 74, SECTION_SIZE = 30, SECTION_RULE = 14,
  ROW_PAD_Y = 22, ROW_TEXT_X = 46, ROW_GAP = 8, TEXT_GAP = 8,
  TITLE_SIZE = 31, DESC_SIZE = 25, MARK = 22, MARK_X = 14, GLYPH = 66, GLYPH_GAP = 8,
  SWITCH_WIDTH = 124, SWITCH_HEIGHT = 62, STATE_SIZE = 26, CONTROL_GAP = 28,
  ACTION_WIDTH = 230, ACTION_HEIGHT = 88, ACTION_SIZE = 29, OPTION_BUTTON = 200,
  SEGMENT = 100, SEGMENT_GAP = 12, SEGMENT_SIZE = 28, SEGMENT_ICON = 40,
  CARD = 150, CARD_GAP = 18, CARD_SIZE = 31, CARD_SUB_SIZE = 24,
  CHECK = 46,
  -- Steppers (numbers): [-] value [+]; swatches (colours) in segments.
  STEP_BUTTON = 96, STEP_HEIGHT = 88, STEP_VALUE = 150, STEP_SIZE = 40, STEP_VALUE_SIZE = 31,
  SWATCH = 46,
  -- The page buttons in the category band; tab labels shrink to TAB_MIN_SIZE
  -- before they are cut.
  PAGE_WIDTH = 300, PAGE_HEIGHT = 84, PAGE_GAP = 12, PAGE_TITLE_GAP = 30, PAGE_SIZE = 28,
  TAB_MIN_SIZE = 22,
  -- Pagination: an arrow, a fixed slot for the page text, an arrow.
  PAGER_ARROW = 104, PAGER_TEXT = 340, PAGER_GAP = 16,
  -- Text fields (search) and the state text of info rows.
  INPUT_WIDTH = 560, INPUT_HEIGHT = 80, INFO_WIDTH = 260, INFO_SIZE = 28, INFO_ICON = 36,
  -- The question box (S:Ask): footer-sized buttons under the wrapped text.
  CONFIRM_WIDTH = 900, CONFIRM_PAD = 48, CONFIRM_TEXT_SIZE = 34, CONFIRM_DETAIL_SIZE = 27,
  CONFIRM_TEXT_GAP = 16, CONFIRM_GAP = 30, CONFIRM_DIM = 0.6,
}

S.COLOR = {
  gold = { 0.98, 0.78, 0.36 },
  title = { 0.96, 0.92, 0.84 },
  desc = { 0.68, 0.64, 0.56 },
  heading = { 0.95, 0.74, 0.36 },
  stripe = { 1, 1, 1, 0.035 },
  pressed = { 1, 0.82, 0.30, 0.14 },
  line = { 1, 1, 1, 0.45 },
  off = { 0.45, 0.43, 0.40 },
  danger = { 1, 0.48, 0.38 },
  dim = { 1, 1, 1, 0.45 },
}

S.ACCENT = "|cfff5ae0a"

-- Helpers -------------------------------------------------------------------------

function S.L(key, a, b) return SD.L(key, a, b) end
function S.UL(key, a, b) return SD.UL(key, a, b) end

function S.S(value)
  return value * (S.s or 1)
end

function S.At(object, x, y, width, height, owner)
  if not object then return end
  S.Client.PlaceMapDrawerObject(object, "TOPLEFT", owner or S.root, "TOPLEFT", S.S(x), -S.S(y))
  if width or height then
    S.Client.SetObjectSize(object, width and S.S(width) or nil, height and S.S(height) or nil)
  end
end

function S.Pin(object, point, relative, relativePoint, x, y)
  if object and relative then
    S.Client.PlaceMapDrawerObject(object, point, relative, relativePoint, S.S(x or 0), S.S(y or 0))
  end
end

function S.Cover(object, target)
  if not object or not target then return end
  S.Client.PlaceMapDrawerObject(object, "TOPLEFT", target, "TOPLEFT", 0, 0)
  S.Client.PlaceMapDrawerObject(object, "BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0, true)
end

function S.Label(owner, template)
  return S.Client.AddMobileJournalLabel(owner, template or "GameFontHighlight")
end

-- One line, cut with "..." past `limit`.
function S.Fit(label, text, size, limit, color)
  if not label then return 0 end
  S.Client.SizeMobileJournalLabel(label, S.S(size))
  local width = S.Client.FitMobileJournalLabel(label, text, S.S(math.max(limit, 10)))
  if color then S.Client.SetMapDrawerColor(label, color) end
  return width / (S.s or 1)
end

-- S.Fit, in smaller sizes down to `smallest` before the text is cut.
function S.FitShrink(label, text, size, smallest, limit, color)
  if not label then return 0 end
  while true do
    local width = S.Fit(label, text, size, limit, color)
    local ok, shown = pcall(label.GetText, label)
    if not ok or shown == text or size <= smallest then return width end
    size = size - 2
  end
end

-- Wrapped at `width`; returns the height in design units.
function S.Wrap(label, text, size, width, color)
  if not label then return 0 end
  S.Client.SizeMobileJournalLabel(label, S.S(size))
  if color then S.Client.SetMapDrawerColor(label, color) end
  local height = S.Client.WrapMobileJournalLabel(label, text or "", S.S(math.max(width, 10)))
  return height / (S.s or 1)
end

function S.Texture(owner, layer, path)
  if not owner then return nil end
  local ok, texture = pcall(owner.CreateTexture, owner, nil, layer or "ARTWORK")
  if not ok or not texture then return nil end
  if path then pcall(texture.SetTexture, texture, path) end
  return texture
end

function S.Show(object, shown)
  if shown then S.Client.ShowObject(object) else S.Client.HideObject(object) end
end

function S.Button(name, parent)
  return S.Client.CreateMapDrawerButton(S.NAME .. name, parent, nil, function(button)
    S:OnTap(button)
  end)
end

function S:FacedButton(name, parent, family)
  local button = S.Button(name, parent)
  if button then
    button.slices = self.Client.BuildMobileJournalSlices(button, "BORDER", family)
    button.label = S.Label(button, "GameFontNormal")
    if button.label then pcall(button.label.SetJustifyH, button.label, "CENTER") end
  end
  return button
end

function S.Tint(slices, alpha)
  if not slices then return end
  local color = { 1, 1, 1, alpha }
  S.Client.SetMapDrawerColor(slices.L, color)
  S.Client.SetMapDrawerColor(slices.M, color)
  S.Client.SetMapDrawerColor(slices.R, color)
end

function S.ShowSlices(slices, shown)
  if not slices then return end
  S.Show(slices.L, shown)
  S.Show(slices.M, shown)
  S.Show(slices.R, shown)
end

-- Pressed feedback: a tap's press and release arrive together, so the shade
-- is held a moment after the click (mobile-client.md "Touch input").
function S.Press(button)
  if not button or not button.shade then return end
  S.Show(button.shade, true)
  button.pressedAt = S.Client.Now() or 0
end

-- Staged values ---------------------------------------------------------------------

function S:Value(item)
  if item.blockedBy and not self:Enabled(item) then return false end
  local staged = item.key and self.pending[item.key]
  if staged then return staged.value end
  local ok, value = pcall(item.get)
  if ok then return value end
  return nil
end

function S:Stage(item, value)
  if item.immediate then
    if not pcall(item.set, value) then self.errors = self.errors + 1 end
    return
  end
  if not item.key then return end
  local ok, current = pcall(item.get)
  if ok and current == value then
    self.pending[item.key] = nil
  else
    self.pending[item.key] = { value = value, reload = item.reload }
  end
end

-- Whether a row takes taps: `needs` follows another row's staged value.
function S:Enabled(item)
  if item.enabled == false then return false end
  if item.blockedBy and self:Value(item.blockedBy) then return false end
  if item.needs then return self:Value(item.needs) and true or false end
  return true
end

function S:PendingCount()
  local count, reload = 0, false
  local key, staged
  for key, staged in pairs(self.pending) do
    count = count + 1
    if staged.reload then reload = true end
  end
  return count, reload
end

-- Every staged value, written through its own row's set().
function S:Apply()
  local byKey = {}
  local categories = SD.Categories()
  local selected = self.pending.profile and self.pending.profile.value
  local n, i
  for n = 1, table.getn(categories) do
    local sources = categories[n].pages or { categories[n] }
    local p
    for p = 1, table.getn(sources) do
      local source = sources[p]
      if source.Items and not source.live then
        local ok, items = pcall(source.Items, selected)
        if ok and items then
          for i = 1, table.getn(items) do
            local item = items[i]
            if item.key and item.set and not byKey[item.key] then byKey[item.key] = item end
          end
        end
      end
    end
  end
  -- The profile last: switching it loads another set of values.
  local key, staged
  for key, staged in pairs(self.pending) do
    local item = byKey[key]
    if item and key ~= "profile" and (not item.blockedBy or self:Enabled(item)) then
      if pcall(item.set, staged.value) and item.reload then self.reloadNeeded = true end
    end
  end
  staged = self.pending.profile
  if staged and byKey.profile then
    if pcall(byKey.profile.set, staged.value) then self.reloadNeeded = true end
  end
  self.pending = {}
end

function S:Reload()
  local reload = getglobal("ReloadUI")
  if type(reload) == "function" and pcall(reload) then return end
  self.reloadBlocked = true
  S.U.Print(S.UL("CMD_RELOAD_BLOCKED"))
end

-- Leaving with staged values asks first; `run` goes on after the answer.
function S:Leave(run)
  local count = self:PendingCount()
  if count == 0 then
    self.pending = {}
    run()
    return
  end
  S:Ask({
    owner = "mobile.settings-discard",
    text = S.L("SET_DISCARD_ASK"),
    accept = S.L("SET_DISCARD"),
    danger = true,
    onAccept = function()
      S.pending = {}
      run()
    end,
  })
end

function S:RunAction(item)
  if not item or type(item.run) ~= "function" then return end
  if item.enabled == false then
    -- `blocked`: why the button is greyed, said in the footer.
    if item.blocked then
      S.flash, S.dirty = item.blocked, true
      if S.shown then pcall(S.Refresh, S) end
    end
    return
  end
  local function Go(input)
    -- run() may return a second value: a message for the footer.
    local ok, done, message = pcall(item.run, input)
    if ok and type(message) == "string" then S.flash = message end
    if ok and done ~= false and item.reload then S.reloadNeeded = true end
    -- A profile action can delete or rename the staged pick.
    if S.category == "profiles" then S.pending.profile = nil end
    S.dirty = true
    if S.shown then pcall(S.Refresh, S) end
    -- `selects`: the key of a field whose whole text the action selects
    -- (profile share: Export and Copy).
    if ok and done ~= false and item.selects and S.shown then
      pcall(S.SelectInputKey, S, item.selects)
    end
  end
  local ask = item.prompt or item.confirm
  if ask then
    S:Ask({
      owner = "mobile.settings-action",
      text = ask.text or item.title,
      detail = ask.detail,
      input = item.prompt and (item.prompt.value or ""),
      accept = item.button or S.UL("COMMON_ACCEPT"),
      danger = item.danger,
      onAccept = Go,
    })
    return
  end
  Go()
end

-- Question box ------------------------------------------------------------------------

-- The window's own confirm (user request, 2026-12-05: the shared desktop
-- dialog is too small to tap): a dimmed cover over the whole window and a
-- framed box with the question, an optional detail line, and Cancel and the
-- answer as footer-sized buttons. `ask` = { text, detail, accept, danger,
-- onAccept, owner, input }; `input` (a string) adds a text field holding it,
-- whose text is given to onAccept; `owner` names it for the desktop dialog, the fallback
-- when the box cannot be built.
function S:Ask(ask)
  local box = self.built and self:BuildConfirm()
  if not box then
    -- No dialog at all: go on unasked, as before the box existed.
    if type(S.U.ShowConfirm) ~= "function" then
      if type(ask.onAccept) == "function" then ask.onAccept() end
      return
    end
    S.U.ShowConfirm({
      owner = ask.owner, centered = true, text = ask.text, detail = ask.detail,
      acceptText = ask.accept or S.UL("COMMON_ACCEPT"),
      cancelText = S.UL("COMMON_CANCEL"), onAccept = ask.onAccept,
    })
    return
  end
  self.asking = ask
  self.touch, self.velocity, self.navScroll.velocity = nil, 0, 0
  self:ClearFocus()
  if not pcall(self.DrawConfirm, self) then self.errors = self.errors + 1 end
end

-- Built the first time a question is asked.
function S:BuildConfirm()
  if self.confirm ~= nil then return self.confirm end
  local Client = self.Client
  self.confirm = false
  local cover = Client.CreateMobileJournalPanel(S.NAME .. "Confirm", self.root, S.CHROME_RAISE + 20)
  if not cover then return false end
  -- Takes every tap outside the box, so nothing under it reacts.
  pcall(cover.EnableMouse, cover, true)
  local box = Client.CreateMobileJournalPanel(S.NAME .. "ConfirmBox", cover, 2)
  if not box then return false end
  pcall(box.EnableMouse, box, true)
  local c = { cover = cover, box = box }
  box.uuiPadModal = function() self:Answer("cancel") end
  c.dim = S.Texture(cover, "BACKGROUND", S.WHITE)
  Client.SetMapDrawerColor(c.dim, { 0, 0, 0, S.SPEC.CONFIRM_DIM })
  S.Cover(c.dim, cover)
  c.frame = Client.BuildMobileJournalFrame(box, "BORDER", "List_Tile")
  c.text = S.Label(box, "GameFontNormalLarge")
  c.detail = S.Label(box)
  local n
  for n = 1, 2 do
    local label = n == 1 and c.text or c.detail
    if label then pcall(label.SetJustifyH, label, "CENTER") end
  end
  c.rule = S.Texture(box, "ARTWORK", S.ART.divider)
  c.cancel = self:FacedButton("ConfirmCancel", box, "Button_Dark")
  c.accept = self:FacedButton("ConfirmAccept", box, "Button_Gold")
  if not c.cancel or not c.accept then return false end
  c.cancel.uuiAction, c.cancel.uuiSubject = "confirm", "cancel"
  c.accept.uuiAction, c.accept.uuiSubject = "confirm", "accept"
  S.Show(cover, false)
  self.confirm = c
  return c
end

-- The question's text field (profile rename), built the first time one needs it.
function S:BuildConfirmInput(c)
  if c.input ~= nil then return c.input end
  c.input = false
  local Client = self.Client
  local holder = Client.CreateMobileJournalPanel(S.NAME .. "ConfirmInput", c.box, 1)
  if not holder then return false end
  local box = Client.CreateMobileJournalSearchBox(holder, S.NAME .. "ConfirmInputBox")
  if not box then return false end
  c.input = {
    holder = holder, box = box,
    slices = Client.BuildMobileJournalSlices(holder, "BORDER", "Field"),
  }
  return c.input
end

-- Lays the box out for the current question, centred; hides it when none.
function S:DrawConfirm()
  local c, ask = self.confirm, self.asking
  if not c then return end
  if not ask or not self.shown then
    if c.input then
      pcall(c.input.box.ClearFocus, c.input.box)
      c.input.ask = nil
    end
    S.Show(c.cover, false)
    return
  end
  local spec, journal = S.SPEC, self.Client.MOBILE_JOURNAL
  local W, H = self.W, self.H
  local width = math.min(spec.CONFIRM_WIDTH, W - (self.safe or spec.SAFE_MIN) * 2)
  local pad = spec.CONFIRM_PAD
  local inner = width - pad * 2

  local textY = pad
  local y = textY + S.Wrap(c.text, ask.text or "", spec.CONFIRM_TEXT_SIZE, inner, S.COLOR.title)
  local detailY
  if ask.detail and ask.detail ~= "" then
    detailY = y + spec.CONFIRM_TEXT_GAP
    y = detailY + S.Wrap(c.detail, ask.detail, spec.CONFIRM_DETAIL_SIZE, inner, S.COLOR.desc)
  end
  S.Show(c.detail, detailY ~= nil)
  local input = ask.input and self:BuildConfirmInput(c)
  if c.input then S.Show(c.input.holder, input and true or false) end
  -- With no field, a controller answers with A and B (windowpad.lua WP.Pair).
  c.box.uuiPadA = not input and c.accept or nil
  c.box.uuiPadB = not input and c.cancel or nil
  local inputY
  if input then
    inputY = y + spec.CONFIRM_GAP
    y = inputY + spec.INPUT_HEIGHT
  end
  local ruleY = y + spec.CONFIRM_GAP
  local buttonY = ruleY + spec.RULE + spec.CONFIRM_GAP
  local height = buttonY + spec.BUTTON_HEIGHT + pad

  S.At(c.cover, 0, 0, W, H)
  S.At(c.box, (W - width) / 2, math.max(0, (H - height) / 2), width, height, c.cover)
  self.Client.LayMobileJournalFrame(c.frame, c.box, S.S(journal.FRAME_UNIT))
  S.Pin(c.text, "TOP", c.box, "TOP", 0, -textY)
  if detailY then S.Pin(c.detail, "TOP", c.box, "TOP", 0, -detailY) end
  if input then
    local field = spec.INPUT_HEIGHT
    S.At(input.holder, pad, inputY, inner, field, c.box)
    self.Client.PlaceMobileJournalSlices(input.slices, input.holder, S.S(field))
    local top = self.Client.GetMobileJournalSearchTop(field, journal.SEARCH_TEXT_SIZE)
    S.Pin(input.box, "BOTTOMLEFT", input.holder, "BOTTOMLEFT", journal.FIELD_TEXT_X, 0)
    self.Client.SetObjectSize(input.box, S.S(inner - journal.FIELD_TEXT_X - 16), S.S(field - top))
    self.Client.SizeMobileJournalSearchBox(input.box, S.S(journal.SEARCH_TEXT_SIZE))
    -- Filled once per question: a redraw must not undo what was typed.
    if input.ask ~= ask then
      input.ask = ask
      pcall(input.box.SetText, input.box, ask.input)
    end
  end
  S.At(c.rule, pad - 10, ruleY, inner + 20, spec.RULE, c.box)

  local each = math.min(spec.BUTTON_WIDTH, (inner - spec.BUTTON_GAP) / 2)
  local left = (width - each * 2 - spec.BUTTON_GAP) / 2
  local color = journal.COLOR
  -- A destructive answer keeps the dark face with red text, as its row's button.
  self.Client.SetMobileJournalSlicesFamily(c.accept.slices, ask.danger and "Button_Dark" or "Button_Gold")
  if not ask.danger then self.Client.ClearMobileJournalLabelShadow(c.accept.label) end
  local buttons = {
    { c.cancel, left, S.UL("COMMON_CANCEL"), color.tabSelected },
    { c.accept, left + each + spec.BUTTON_GAP, ask.accept or S.UL("COMMON_ACCEPT"),
      ask.danger and S.COLOR.danger or color.dark },
  }
  local n
  for n = 1, 2 do
    local button, x, text, textColor = buttons[n][1], buttons[n][2], buttons[n][3], buttons[n][4]
    S.At(button, x, buttonY, each, spec.BUTTON_HEIGHT, c.box)
    self.Client.PlaceMobileJournalSlices(button.slices, button, S.S(spec.BUTTON_HEIGHT))
    S.Tint(button.slices, 1)
    S.Fit(button.label, text, spec.BUTTON_SIZE, each - 40, textColor)
    S.Pin(button.label, "CENTER", button, "CENTER", 0, 2)
    self.Client.ShowObject(button)
  end
  S.Show(c.cover, true)
end

-- A tap on the box's buttons: closes it, and runs the answer on accept.
function S:Answer(choice)
  local ask = self.asking
  local input = self.confirm and self.confirm.input
  local text
  if ask and ask.input and input then text = self.Client.GetMobileJournalSearchText(input.box) end
  self.asking = nil
  self:DrawConfirm()
  if ask and choice == "accept" and type(ask.onAccept) == "function" then
    if not pcall(ask.onAccept, text) then self.errors = self.errors + 1 end
  end
end

-- Build ------------------------------------------------------------------------------

function S:Build()
  local Client = self.Client
  local root = Client.CreateMobileJournal(S.NAME)
  if not root then return false end
  self.root = root
  local art = Client.AddMobileJournalArt

  self.fill = art(root, "BACKGROUND", "List_Tile")
  S.Cover(self.fill, root)

  -- The window header and outer border, above the rows (S.CHROME_RAISE).
  local chrome = Client.CreateMobileJournalPanel(S.NAME .. "Chrome", root, S.CHROME_RAISE)
  if not chrome then return false end
  self.chrome = chrome
  pcall(chrome.EnableMouse, chrome, true)
  self.chromeFill = art(chrome, "BACKGROUND", "List_Tile")
  self.outer = Client.BuildMobileJournalFrame(chrome, "BORDER")
  self.header = art(chrome, "ARTWORK", "Header_Background")

  local e = S.EMBLEM
  self.emblem = S.Texture(chrome, "OVERLAY", S.ART.emblem)
  if self.emblem then
    pcall(self.emblem.SetTexCoord, self.emblem, 0, e.box[1] / e.canvas[1], 0, e.box[2] / e.canvas[2])
  end
  local logoHolder = Client.CreateMobileJournalPanel(S.NAME .. "Logo", chrome, 2)
  local media = S.U.media
  self.logo = S.Texture(logoHolder or chrome, "ARTWORK",
    media and media.texture and media.texture.addonLogo or nil)
  self.title = S.Label(chrome, "GameFontNormalLarge")
  self.diamond = S.Texture(chrome, "OVERLAY", S.ART.diamond)
  self.subtitle = S.Label(chrome)
  self.close = S.Button("Close", chrome)
  if self.close then
    self.close.uuiAction = "close"
    self.close.art = art(self.close, "ARTWORK", "Close")
    S.Cover(self.close.art, self.close)
  end

  self:BuildPromos(chrome)

  -- The left menu: its touch area (size only, no mouse), and the covers
  -- a tab scrolls under at the top and bottom.
  self.tabs = {}
  self.navArea = Client.CreateMobileJournalPanel(S.NAME .. "NavArea", root, 0)
  self.navTop = self:BuildNavCover("NavTop")
  self.navBottom = self:BuildNavCover("NavBottom")
  if not self.navTop or not self.navBottom then return false end

  local content = Client.CreateMobileJournalPanel(S.NAME .. "Content", root, 1)
  if not content then return false end
  self.content = content
  self.contentFrame = Client.BuildMobileJournalFrame(content, "BORDER", "List_Tile")

  -- The rows' touch area: size only, no mouse.
  self.area = Client.CreateMobileJournalPanel(S.NAME .. "Area", content, 0)
  self.rows = {}
  self:AddPadScrollers()
  self.bar = self:BuildScrollbar(content)

  -- Category band (top) and footer (bottom), above the rows.
  local head = self:BuildBand("Head", { "BL", "BR", "B" })
  local foot = self:BuildBand("Foot", { "TL", "TR", "T" })
  if not head or not foot then return false end
  self.head, self.foot = head, foot

  self.pageTabs = {}
  self.headTitle = S.Label(head, "GameFontNormalLarge")
  self.headSub = S.Label(head)
  self.headRule = S.Texture(head, "ARTWORK", S.ART.divider)

  self.footRule = S.Texture(foot, "ARTWORK", S.ART.divider)
  self.notice = S.Label(foot)
  self.cancel = self:FacedButton("Cancel", foot, "Button_Dark")
  if self.cancel then self.cancel.uuiAction = "cancel" end
  self.apply = self:FacedButton("Apply", foot, "Button_Gold")
  if self.apply then
    self.apply.uuiAction = "apply"
    -- Dark text on the gold face: no shadow (user request).
    Client.ClearMobileJournalLabelShadow(self.apply.label)
  end
  return true
end

-- A cover over the content's top or bottom: a copy of the root fill for the
-- strip between the content and the screen edge, a copy of the content fill,
-- and the content border's top or bottom half (`hidden` pieces left out).
function S:BuildBand(name, hidden)
  local Client = self.Client
  local band = Client.CreateMobileJournalPanel(S.NAME .. name, self.content, S.BAND_RAISE)
  if not band then return nil end
  pcall(band.EnableMouse, band, true)
  band.strip = Client.AddMobileJournalArt(band, "BACKGROUND", "List_Tile")
  band.fill = Client.AddMobileJournalArt(band, "BACKGROUND", "List_Tile")
  band.target = Client.CreateMobileJournalPanel(S.NAME .. name .. "Edge", band, 0)
  band.border = M.frameBorder.Build(band, "BORDER")
  local n
  for n = 1, table.getn(hidden) do
    S.Show(band.border[hidden[n]], false)
  end
  return band
end

-- A copy of the root fill above the menu's tabs.
function S:BuildNavCover(name)
  local cover = self.Client.CreateMobileJournalPanel(S.NAME .. name, self.root, S.BAND_RAISE)
  if not cover then return nil end
  pcall(cover.EnableMouse, cover, true)
  cover.fill = self.Client.AddMobileJournalArt(cover, "BACKGROUND", "List_Tile")
  S.Show(cover, false)
  return cover
end

-- `texture` shows the part fx1..fx2 x fy1..fy2 (0..1) of `piece`'s art.
function S.Crop(texture, piece, fx1, fx2, fy1, fy2)
  if not texture then return end
  local c = S.Client.GetMobileJournalCoords(piece)
  pcall(texture.SetTexCoord, texture,
    c[1] + (c[2] - c[1]) * fx1, c[1] + (c[2] - c[1]) * fx2,
    c[3] + (c[4] - c[3]) * fy1, c[3] + (c[4] - c[3]) * fy2)
end

-- The quest journal's MinimalScrollBar (mobile/social.lua).
function S:BuildScrollbar(owner)
  local art = self.Client.AddMobileJournalArt
  local bar = {
    trackTop = art(owner, "BORDER", "Scroll_TrackTop"),
    track = art(owner, "BORDER", "Scroll_TrackMiddle"),
    trackBottom = art(owner, "BORDER", "Scroll_TrackBottom"),
    thumbTop = art(owner, "ARTWORK", "Scroll_ThumbTop"),
    thumb = art(owner, "ARTWORK", "Scroll_ThumbMiddle"),
    thumbBottom = art(owner, "OVERLAY", "Scroll_ThumbBottom"),
  }
  local steps = { "Up", "Down" }
  local n
  for n = 1, 2 do
    local button = S.Button("Scroll" .. steps[n], owner)
    if button then
      -- The controller never focuses a scrollbar (windowpad.lua).
      button.uuiPadSkip = true
      button.uuiAction = "scroll"
      button.uuiSubject = n == 1 and -1 or 1
      button.art = art(button, "ARTWORK", "Scroll_" .. steps[n])
      S.Pin(button.art, "CENTER", button, "CENTER", 0, 0)
    end
    bar[string.lower(steps[n])] = button
  end
  return bar
end

function S:Tab(n)
  if self.tabs[n] then return self.tabs[n] end
  local tab = self:FacedButton("Tab" .. n, self.root, "Tab_Normal")
  if not tab then return nil end
  tab.uuiAction = "tab"
  if tab.label then pcall(tab.label.SetJustifyH, tab.label, "LEFT") end
  tab.icon = S.Texture(tab, "OVERLAY")
  self.tabs[n] = tab
  return tab
end

-- One pooled row frame draws any kind of row; its parts show as needed.
function S:Row(n)
  if self.rows[n] then return self.rows[n] end
  local row = S.Button("Row" .. n, self.content)
  if not row then return nil end
  row.uuiAction = "row"
  row.stripe = S.Texture(row, "BACKGROUND", S.WHITE)
  self.Client.SetMapDrawerColor(row.stripe, S.COLOR.stripe)
  S.Cover(row.stripe, row)
  row.shade = S.Texture(row, "BACKGROUND", S.WHITE)
  self.Client.SetMapDrawerColor(row.shade, S.COLOR.pressed)
  S.Cover(row.shade, row)
  S.Show(row.shade, false)
  row.selected = self.Client.BuildMobileJournalSlices(row, "BORDER", "Row_Selected")
  row.line = S.Texture(row, "ARTWORK", S.ART.line)
  row.rule = S.Texture(row, "ARTWORK", S.ART.divider)
  row.mark = S.Texture(row, "OVERLAY", S.ART.diamond)
  row.title = S.Label(row, "GameFontNormal")
  row.desc = S.Label(row)
  row.switch = S.Texture(row, "ARTWORK")
  row.state = S.Label(row, "GameFontNormal")
  if row.state then
    pcall(row.state.SetJustifyH, row.state, "CENTER")
    -- Text on the switch face: no shadow (user request).
    self.Client.ClearMobileJournalLabelShadow(row.state)
  end
  row.check = self.Client.AddMobileJournalArt(row, "OVERLAY", "Status_Green_Check")
  row.action = self:FacedButton("Row" .. n .. "Action", row, "Button_Dark")
  if row.action then row.action.uuiAction = "action" end
  row.minus = self:FacedButton("Row" .. n .. "Minus", row, "Button_Dark")
  if row.minus then row.minus.uuiAction, row.minus.uuiStep = "step", -1 end
  row.plus = self:FacedButton("Row" .. n .. "Plus", row, "Button_Dark")
  if row.plus then row.plus.uuiAction, row.plus.uuiStep = "step", 1 end
  row.value = S.Label(row, "GameFontNormal")
  if row.value then pcall(row.value.SetJustifyH, row.value, "CENTER") end
  -- A section's count on the right; an info row's status icon.
  row.note = S.Label(row, "GameFontNormal")
  row.statusIcon = S.Texture(row, "ARTWORK")
  row.choices = {}
  row.index = n
  self.rows[n] = row
  return row
end

function S:Choice(row, n)
  if row.choices[n] then return row.choices[n] end
  local family = "Row_Normal"
  local choice = self:FacedButton(row:GetName() .. "Choice" .. n, row, family)
  if not choice then return nil end
  choice.uuiAction = "choose"
  choice.icon = S.Texture(choice, "OVERLAY")
  choice.sub = S.Label(choice)
  if choice.sub then pcall(choice.sub.SetJustifyH, choice.sub, "CENTER") end
  row.choices[n] = choice
  return choice
end

-- Text fields ------------------------------------------------------------------------

-- The quest journal's search field (mobile/trainer.lua), built on the first
-- row that needs one and kept with that row.
function S:BuildInput(row)
  if row.input ~= nil then return row.input end
  local Client = self.Client
  local holder = Client.CreateMobileJournalPanel(S.NAME .. "Input" .. row.index, row, 1)
  if not holder then
    row.input = false
    return false
  end
  local input = {
    holder = holder,
    slices = Client.BuildMobileJournalSlices(holder, "BORDER", "Field"),
    glass = Client.AddMobileJournalArt(holder, "ARTWORK", "Field_Glass"),
    hint = S.Label(holder),
    box = Client.CreateMobileJournalSearchBox(holder, S.NAME .. "InputBox" .. row.index),
    text = "",
  }
  row.input = input
  return input
end

-- The field at the row's right edge; `height` nil hides it.
function S:DrawInput(row, item, value, height)
  if height == nil then
    local old = row.input
    if old and old.shown then
      old.shown = false
      self.Client.ResetMobileJournalSearch(old.box)
      old.key, old.text = nil, ""
      S.Show(old.holder, false)
      S.Show(old.button, false)
    end
    return
  end
  local input = self:BuildInput(row)
  if not input or not input.box then return end
  local spec, journal = S.SPEC, self.Client.MOBILE_JOURNAL
  local width, field = spec.INPUT_WIDTH, spec.INPUT_HEIGHT
  input.shown = true
  S.At(input.holder, self.rowWidth - spec.PAD_X / 2 - width, (height - field) / 2, width, field, row)
  self.Client.PlaceMobileJournalSlices(input.slices, input.holder, S.S(field))
  S.Pin(input.glass, "LEFT", input.holder, "LEFT", journal.FIELD_GLASS_X, 0)
  self.Client.SetObjectSize(input.glass, S.S(journal.FIELD_GLASS), S.S(journal.FIELD_GLASS))
  S.Pin(input.hint, "LEFT", input.holder, "LEFT", journal.FIELD_TEXT_X + 2, 0)
  local top = self.Client.GetMobileJournalSearchTop(field, journal.SEARCH_TEXT_SIZE)
  S.Pin(input.box, "BOTTOMLEFT", input.holder, "BOTTOMLEFT", journal.FIELD_TEXT_X, 0)
  self.Client.SetObjectSize(input.box, S.S(width - journal.FIELD_TEXT_X - 16), S.S(field - top))
  self.Client.SizeMobileJournalSearchBox(input.box, S.S(journal.SEARCH_TEXT_SIZE))
  -- Text set from outside (a picked suggestion, another row's field).
  value = type(value) == "string" and value or ""
  if input.key ~= item.key or input.text ~= value then
    input.key, input.text = item.key, value
    pcall(input.box.SetText, input.box, value)
  end
  S.Fit(input.hint, item.hint or "", journal.SEARCH_TEXT_SIZE, width - journal.FIELD_TEXT_X - 24, S.COLOR.desc)
  S.Show(input.hint, input.text == "")
  -- `selectAll`: a tap anywhere on the field selects its whole text. An owned
  -- Button over it takes the tap, so no script goes on the EditBox.
  if item.selectAll and not input.catcher then
    input.catcher = S.Button("InputSelect" .. row.index, input.holder)
    if input.catcher then
      input.catcher.uuiAction = "selectinput"
      input.catcher.uuiSubject = row
      pcall(input.catcher.SetAllPoints, input.catcher, input.holder)
      pcall(input.catcher.SetFrameLevel, input.catcher, input.box:GetFrameLevel() + 2)
    end
  end
  S.Show(input.catcher, item.selectAll and true or false)
  S.Show(input.holder, true)
  -- `button`: an action button just left of the field (profile share: Copy).
  if item.button and not input.button then
    input.button = self:FacedButton("InputButton" .. row.index, row, "Button_Dark")
    if input.button then
      input.button.uuiAction = "inputbutton"
      input.button.uuiSubject = row
    end
  end
  local button = input.button
  S.Show(button, item.button and true or false)
  if button and item.button then
    S.At(button, self.rowWidth - spec.PAD_X / 2 - width - spec.CONTROL_GAP - spec.ACTION_WIDTH,
      (height - spec.ACTION_HEIGHT) / 2, spec.ACTION_WIDTH, spec.ACTION_HEIGHT, row)
    self.Client.PlaceMobileJournalSlices(button.slices, button, S.S(spec.ACTION_HEIGHT))
    S.Fit(button.label, item.button, spec.ACTION_SIZE, spec.ACTION_WIDTH - 36,
      self.Client.MOBILE_JOURNAL.COLOR.tabSelected)
    S.Pin(button.label, "CENTER", button, "CENTER", 0, 2)
  end
end

-- A field's own button: its item's run(), then the field's whole text is
-- selected unless run() returned false.
function S:RunInputButton(row)
  local item = row and row.uuiSubject
  if not item or item.kind ~= "input" then return end
  local ok, done, message = true, nil, nil
  if type(item.run) == "function" then ok, done, message = pcall(item.run) end
  if ok and type(message) == "string" then self.flash = message end
  self.dirty = true
  if self.shown then pcall(self.Refresh, self) end
  if ok and done ~= false then self:SelectInput(row) end
end

-- Focus a field and select its whole text: a copy takes it all, a paste
-- replaces it. HighlightText() is select-all on the live wiki (not yet
-- runtime-verified); no Lua call reaches the system clipboard here.
function S:SelectInput(row)
  local input = row and row.input
  if not input or not input.shown or not input.box then return end
  -- With the pad in use, the on-screen keyboard too (windowpad.lua).
  local pad = M.windowPad
  if pad and pad.Bar() then
    pad.Type(input.box)
  else
    pcall(input.box.SetFocus, input.box)
  end
  pcall(input.box.HighlightText, input.box)
end

function S:SelectInputKey(key)
  local n
  for n = 1, (self.count or 0) do
    local row = self.rows[n]
    if row and row.input and row.input.shown and row.input.key == key then
      self:SelectInput(row)
      return
    end
  end
end

-- Typed text is polled: a scripted EditBox is unsafe on this client
-- (widgets.editbox_focus_crash).
function S:PollInputs()
  local n
  for n = 1, (self.count or 0) do
    local row = self.rows[n]
    local input = row and row.input
    if input and input.shown and row.uuiSubject and row.uuiSubject.set then
      local text = self.Client.GetMobileJournalSearchText(input.box)
      if text ~= input.text then
        input.text = text
        S.Show(input.hint, text == "")
        if not pcall(row.uuiSubject.set, text) then self.errors = self.errors + 1 end
        self.dirty = true
      end
    end
  end
end

-- Any other tap leaves the text field.
function S:ClearFocus()
  local n
  for n = 1, table.getn(self.rows or {}) do
    local input = self.rows[n].input
    if input and input.box then pcall(input.box.ClearFocus, input.box) end
  end
end

-- Pagination -------------------------------------------------------------------------

function S:PagerArrow(row, field, suffix, step)
  if row[field] then return row[field] end
  local button = S.Button("Row" .. row.index .. suffix, row)
  if not button then return nil end
  button.uuiAction, button.uuiStep = "step", step
  button.art = S.Texture(button, "ARTWORK")
  S.Cover(button.art, button)
  row[field] = button
  return button
end

-- [<] page text [>] centred in the row; `height` nil hides the arrows.
function S:DrawPager(row, item, value, height)
  local spec = S.SPEC
  if not height then
    if row.pagePrev then S.Show(row.pagePrev, false) end
    if row.pageNext then S.Show(row.pageNext, false) end
    return
  end
  local page = S.StepDisplay(item, value)
  S.Fit(row.title, item.title or "", spec.TITLE_SIZE, spec.PAGER_TEXT, S.COLOR.title)
  S.Pin(row.title, "CENTER", row, "CENTER", 0, 0)
  local centre = self.rowWidth / 2
  local reach = spec.PAGER_TEXT / 2 + spec.PAGER_GAP
  local arrows = {
    { self:PagerArrow(row, "pagePrev", "Prev", -1), centre - reach - spec.PAGER_ARROW,
      not item.min or page > item.min, S.ART.prevPage, S.ART.prevPageOff },
    { self:PagerArrow(row, "pageNext", "Next", 1), centre + reach,
      not item.max or page < item.max, S.ART.nextPage, S.ART.nextPageOff },
  }
  local n
  for n = 1, 2 do
    local button, x, enabled = arrows[n][1], arrows[n][2], arrows[n][3]
    if button then
      button.uuiSubject = item
      button.uuiDisabled = not enabled
      S.At(button, x, (height - spec.PAGER_ARROW) / 2, spec.PAGER_ARROW, spec.PAGER_ARROW, row)
      if button.art then pcall(button.art.SetTexture, button.art, enabled and arrows[n][4] or arrows[n][5]) end
      S.Show(button, true)
    end
  end
end

-- Layout -----------------------------------------------------------------------------

function S:Layout()
  local spec, journal = S.SPEC, self.Client.MOBILE_JOURNAL
  local W, H = self.W, self.H
  local root = self.root
  local unit = S.S(journal.FRAME_UNIT)
  self.Client.LayMobileJournalFrame(self.outer, root, unit)
  self.safe = math.max(spec.SAFE_MIN, W * spec.SAFE_SHARE)
  local safe = self.safe
  -- Header: emblem at the left edge, Close at the right edge, as every
  -- journal window; the inset only keeps the tabs and content clear.

  S.At(self.chrome, 0, 0, W, journal.HEADER_HEIGHT)
  S.At(self.chromeFill, 0, 0, W, journal.HEADER_HEIGHT)
  S.Crop(self.chromeFill, "List_Tile", 0, 1, 0, journal.HEADER_HEIGHT / H)
  S.At(self.header, 0, 0, W, journal.HEADER_HEIGHT)
  local e = S.EMBLEM
  S.At(self.emblem, journal.EMBLEM_X, journal.EMBLEM_Y, e.box[1], e.box[2])
  S.At(self.logo, journal.EMBLEM_X + e.centre[1] - e.logo / 2,
    journal.EMBLEM_Y + e.centre[2] - e.logo / 2, e.logo, e.logo)
  S.Pin(self.title, "LEFT", root, "TOPLEFT", spec.NAME_X, -spec.NAME_Y)
  S.At(self.diamond, spec.NAME_X, spec.SUB_Y - spec.DIAMOND / 2, spec.DIAMOND, spec.DIAMOND)
  S.Pin(self.subtitle, "LEFT", root, "TOPLEFT", spec.NAME_X + spec.DIAMOND + spec.DIAMOND_GAP, -spec.SUB_Y)
  S.At(self.close, W - journal.CLOSE_RIGHT - journal.CLOSE_WIDTH, journal.CLOSE_TOP,
    journal.CLOSE_WIDTH, journal.CLOSE_HEIGHT)
  self:PlacePromos()

  self.navX = safe
  local contentX = safe + spec.NAV_WIDTH + spec.CONTENT_GAP
  local contentWidth = W - safe - contentX
  local contentHeight = H - journal.PANEL_TOP - journal.PANEL_BOTTOM
  self.contentWidth, self.contentHeight = contentWidth, contentHeight
  S.At(self.content, contentX, journal.PANEL_TOP, contentWidth, contentHeight)
  self.Client.LayMobileJournalFrame(self.contentFrame, self.content, unit)

  -- The menu scrolls between the content panel's top and bottom.
  S.At(self.navArea, self.navX, journal.PANEL_TOP, spec.NAV_WIDTH, contentHeight)
  S.At(self.navTop, 0, journal.HEADER_HEIGHT, contentX, journal.PANEL_TOP - journal.HEADER_HEIGHT)
  S.Cover(self.navTop.fill, self.navTop)
  S.Crop(self.navTop.fill, "List_Tile", 0, contentX / W, journal.HEADER_HEIGHT / H, journal.PANEL_TOP / H)
  S.At(self.navBottom, 0, H - journal.PANEL_BOTTOM, contentX, journal.PANEL_BOTTOM)
  S.Cover(self.navBottom.fill, self.navBottom)
  S.Crop(self.navBottom.fill, "List_Tile", 0, contentX / W, 1 - journal.PANEL_BOTTOM / H, 1)

  self.listTop = spec.HEAD + spec.LIST_TOP_GAP
  self.listBottom = contentHeight - spec.FOOT - spec.LIST_BOTTOM_GAP
  self.scrollX = contentWidth - spec.SCROLL_RIGHT - journal.SCROLL_WIDTH
  self.rowX = spec.PAD_X
  self.rowWidth = self.scrollX - spec.SCROLL_GAP - spec.PAD_X
  S.At(self.area, self.rowX, self.listTop, self.rowWidth, self.listBottom - self.listTop, self.content)

  -- Covers: what lies under each, cut to its place (S.BuildBand).
  local inset = M.frameBorder.FILL_INSET * journal.FRAME_UNIT
  local fillHeight = contentHeight - inset * 2
  local corner = M.frameBorder.PIECES.TL[3] * journal.FRAME_UNIT
  local gapTop = journal.PANEL_TOP - journal.HEADER_HEIGHT
  local fx1, fx2 = contentX / W, (contentX + contentWidth) / W
  local head, foot = self.head, self.foot

  S.At(head, 0, -gapTop, contentWidth, gapTop + self.listTop, self.content)
  S.At(head.strip, 0, -gapTop, contentWidth, gapTop, self.content)
  S.Crop(head.strip, "List_Tile", fx1, fx2, journal.HEADER_HEIGHT / H, journal.PANEL_TOP / H)
  S.At(head.fill, inset, inset, contentWidth - inset * 2, self.listTop - inset, self.content)
  S.Crop(head.fill, "List_Tile", 0, 1, 0, (self.listTop - inset) / fillHeight)
  -- The border laid on the band's own frame, its bottom corners just
  -- under the band, so its side edges end at the list's top.
  S.At(head.target, 0, 0, contentWidth, self.listTop + corner, self.content)
  M.frameBorder.Lay(head.border, head.target, unit)

  local gapBottom = journal.PANEL_BOTTOM
  S.At(foot, 0, self.listBottom, contentWidth, contentHeight - self.listBottom + gapBottom, self.content)
  S.At(foot.strip, 0, contentHeight, contentWidth, gapBottom, self.content)
  S.Crop(foot.strip, "List_Tile", fx1, fx2, (journal.PANEL_TOP + contentHeight) / H, 1)
  S.At(foot.fill, inset, self.listBottom, contentWidth - inset * 2,
    contentHeight - inset - self.listBottom, self.content)
  S.Crop(foot.fill, "List_Tile", 0, 1, (self.listBottom - inset) / fillHeight, 1)
  S.At(foot.target, 0, self.listBottom - corner, contentWidth,
    contentHeight - self.listBottom + corner, self.content)
  M.frameBorder.Lay(foot.border, foot.target, unit)
end

function S:BuildPromos(chrome)
  self.promos = {}
  local promo = S.U.GetModule("warfrontpromo")
  if not promo then return end
  local i
  for i = 1, table.getn(promo.PROMOS) do
    local info = promo.PROMOS[i]
    local button = self:FacedButton("Promo" .. i, chrome, "Button_Dark")
    if button then
      button.uuiAction, button.uuiSubject = "promo", info
      if button.label then pcall(button.label.SetJustifyH, button.label, "LEFT") end
      local c = { info = info, button = button }
      -- One layer, in drawing order: colour, emblem, name, light.
      c.tint = S.Texture(button, "ARTWORK")
      if c.tint then promo.PaintTint(c.tint, info, S.PROMO.tintAlpha) end
      c.emblem = S.Texture(button, "ARTWORK", info.logo)
      c.word = S.Texture(button, "ARTWORK", info.title)
      local u1, u2, v1, v2, ratio = promo.WordCoords(info)
      c.ratio = ratio
      if c.word then pcall(c.word.SetTexCoord, c.word, u1, u2, v1, v2) end
      promo.BuildWordShine(c, button, info)
      c.arrow = promo.Arrow(button, "ARTWORK")
      table.insert(self.promos, c)
    end
  end
  self.lightPromos = promo.Lights("warfrontpromo.mobilecards", self.root, self.promos)
end

-- Side by side up to Close; smaller on a narrow screen, so that the window's
-- title keeps its room.
function S:PlacePromos()
  local count = table.getn(self.promos)
  if count == 0 then return end
  local p, journal = S.PROMO, self.Client.MOBILE_JOURNAL
  local right = self.W - journal.CLOSE_RIGHT - journal.CLOSE_WIDTH - p.closeGap
  local full = count * p.width + (count - 1) * p.gap
  local k = math.min(1, (right - S.SPEC.NAME_X - p.room) / full)
  self.promoScale = k
  local width, height, inset = p.width * k, p.height * k, p.inset * k
  local i, n
  for i = 1, count do
    local c = self.promos[i]
    local button = c.button
    c.x = right - full * k + (i - 1) * (p.width + p.gap) * k
    S.At(button, c.x, p.y - height / 2, width, height)
    self.Client.PlaceMobileJournalSlices(button.slices, button, S.S(height))
    S.At(c.tint, inset, inset, (width - 2 * inset) * p.tintShare, height - 2 * inset, button)
    S.At(c.emblem, p.emblemX * k, (p.height - p.emblem) / 2 * k, p.emblem * k, p.emblem * k, button)
    local wordHeight = p.wordHeight * k
    local wordWidth = wordHeight * c.ratio
    S.At(c.word, p.textX * k, p.wordY * k, wordWidth, wordHeight, button)
    local strips = table.getn(c.strips)
    for n = 1, strips do
      S.At(c.strips[n], p.textX * k + (n - 1) * wordWidth / strips, p.wordY * k,
        wordWidth / strips, wordHeight, button)
    end
    local arrowWidth = p.arrowHeight * 21 / 33   -- the glyph's own shape
    S.At(c.arrow, (p.width - p.arrowRight - arrowWidth) * k, (p.height - p.arrowHeight) / 2 * k,
      arrowWidth * k, p.arrowHeight * k, button)
    c.labelRoom = p.width - p.arrowRight - arrowWidth - 12 - p.textX
  end
end

-- No card for an addon that is there and on; the other keeps its place.
-- Returns the left edge of the first card shown.
function S:DrawPromos()
  local promo = S.U.GetModule("warfrontpromo")
  local p, k = S.PROMO, self.promoScale
  local left
  local i
  for i = 1, table.getn(self.promos) do
    local c = self.promos[i]
    c.present = promo.CardShown(c.info) and true or false
    S.Show(c.button, c.present)
    if c.present then
      left = left or c.x
      S.FitShrink(c.button.label, S.U.L(c.info.card), p.labelSize * k, p.labelMin * k,
        c.labelRoom * k, S.COLOR.title)
      S.Pin(c.button.label, "LEFT", c.button, "TOPLEFT", p.textX * k, -p.labelY * k)
    end
  end
  if left then self.lightPromos() end
  return left
end

function S:UpdateScale()
  local s, W, H = self.Client.GetMobileJournalScale()
  if not s then
    s, W, H = self.s or 1, self.W or 1672, self.H or self.Client.MOBILE_JOURNAL.DESIGN_HEIGHT
  end
  if self.s and math.abs(s - self.s) < 0.0001 and math.abs(W - self.W) < 0.5
      and math.abs(H - (self.H or 0)) < 0.5 then
    return false
  end
  self.s, self.W, self.H = s, W, H
  self:Layout()
  return true
end

-- Drawing: header and tabs ---------------------------------------------------------------

function S:DrawHeader()
  local spec = S.SPEC
  local media = S.U.media
  S.Show(self.logo, media and media.texture and media.texture.addonLogo and true or false)
  S.Fit(self.title, "Unreal UI", spec.NAME_SIZE, 620, S.COLOR.gold)
  local room = self.W - spec.NAME_X - self.safe * 2 - 360
  local promos = self:DrawPromos()
  if promos then room = promos - spec.NAME_X - 20 end
  S.Fit(self.subtitle, S.L("SET_SUBTITLE", tostring(S.U.version or "")), spec.SUB_SIZE,
    room, S.COLOR.title)
end

function S:DrawTabs(categories)
  local spec, color = S.SPEC, self.Client.MOBILE_JOURNAL.COLOR
  local count = table.getn(categories)
  local room = self.H - spec.NAV_TOP - spec.NAV_BOTTOM
  local height = math.floor((room - (count - 1) * spec.NAV_GAP) / math.max(count, 1))
  height = math.max(spec.NAV_MIN, math.min(spec.TOUCH, height))
  local n
  for n = 1, count do
    local tab, info = self:Tab(n), categories[n]
    if tab then
      tab.uuiSubject = info
      S.At(tab, self.navX, spec.NAV_TOP, spec.NAV_WIDTH, height)
      local selected = self.category == info.id
      self.Client.SetMobileJournalSlicesFamily(tab.slices, selected and "Tab_Selected" or "Tab_Normal")
      self.Client.PlaceMobileJournalSlices(tab.slices, tab, S.S(height))
      if tab.icon then
        pcall(tab.icon.SetTexture, tab.icon, info.icon)
        local c = info.coords or { 0, 1, 0, 1 }
        pcall(tab.icon.SetTexCoord, tab.icon, c[1], c[2], c[3], c[4])
        S.At(tab.icon, spec.NAV_ICON_X, (height - spec.NAV_ICON) / 2, spec.NAV_ICON, spec.NAV_ICON, tab)
        self.Client.SetMapDrawerColor(tab.icon, { 1, 1, 1, selected and 1 or 0.75 })
        S.Show(tab.icon, info.icon ~= nil)
      end
      S.FitShrink(tab.label, info.label or info.id, spec.NAV_SIZE, spec.TAB_MIN_SIZE,
        spec.NAV_WIDTH - spec.NAV_TEXT_X - 12, selected and color.tabSelected or color.tab)
      S.Pin(tab.label, "LEFT", tab, "LEFT", spec.NAV_TEXT_X, spec.NAV_TEXT_Y)
    end
  end
  n = count + 1
  while self.tabs[n] do
    self.Client.HideObject(self.tabs[n])
    n = n + 1
  end

  local nav, pitch = self.navScroll, height + spec.NAV_GAP
  self.tabCount, self.tabHeight = count, height
  nav.maxOffset = math.max(0, count * pitch - spec.NAV_GAP - room)
  -- On opening, the selected tab is brought into view.
  if self.revealTab then
    self.revealTab = nil
    for n = 1, count do
      if categories[n].id == self.category then
        local top = (n - 1) * pitch
        nav.offset = math.max(top + height - room, math.min(nav.offset, top))
      end
    end
  end
  S.Show(self.navTop, nav.maxOffset > 0.5)
  S.Show(self.navBottom, nav.maxOffset > 0.5)
  self:PlaceTabs()
end

-- Tabs at the menu's offset; one fully out hides, one half out goes on under
-- the header or a menu cover.
function S:PlaceTabs()
  local spec, journal = S.SPEC, self.Client.MOBILE_JOURNAL
  local nav, height = self.navScroll, self.tabHeight or 0
  nav.offset = math.max(0, math.min(nav.offset, nav.maxOffset))
  local n
  for n = 1, (self.tabCount or 0) do
    local tab = self.tabs[n]
    if tab then
      local top = spec.NAV_TOP + (n - 1) * (height + spec.NAV_GAP) - nav.offset
      if top + height <= journal.PANEL_TOP or top >= self.H - journal.PANEL_BOTTOM then
        self.Client.HideObject(tab)
      else
        self.Client.PlaceMapDrawerObject(tab, "TOPLEFT", self.root, "TOPLEFT", S.S(self.navX), -S.S(top))
        self.Client.ShowObject(tab)
      end
    end
  end
end

function S.navScroll:ScrollTo(offset)
  offset = math.max(0, math.min(offset, self.maxOffset))
  if math.abs(offset - self.offset) < 0.01 then return false end
  self.offset = offset
  S:PlaceTabs()
  return true
end

-- Drawing: rows ------------------------------------------------------------------------

-- Text of a row's description, with the reload note under it.
function S:DescText(item)
  local text = item.desc
  if item.reload and item.kind ~= "action" then
    local note = S.ACCENT .. S.L("SET_RELOAD_TAG") .. "|r"
    text = text and (text .. "\n" .. note) or note
  end
  return text
end

-- `item.glyph`: the controller button a description is about, drawn before it
-- (never named in text). Returns the width it takes; nil `id` hides it.
function S:DescGlyph(row, id)
  local bar = M.gamepadBar
  local glyph = row.descGlyph
  if id and bar and not glyph then
    glyph = S.Texture(row, "ARTWORK")
    row.descGlyph = glyph
  end
  if not glyph then return 0 end
  S.Show(glyph, id and bar and true or false)
  if not (id and bar) then return 0 end
  bar.Glyph(glyph, id)
  return S.SPEC.GLYPH + S.SPEC.GLYPH_GAP
end

-- Height of the title + description block at `width` (labels left set up).
function S:TextBlock(row, item, width)
  local spec = S.SPEC
  local height = S.Wrap(row.title, item.title or "", spec.TITLE_SIZE, width, S.COLOR.title)
  local desc = self:DescText(item)
  S.Show(row.desc, desc ~= nil)
  local indent = self:DescGlyph(row, desc and item.glyph)
  if desc then
    local wrapped = S.Wrap(row.desc, desc, spec.DESC_SIZE, width - indent, S.COLOR.desc)
    height = height + spec.TEXT_GAP + math.max(wrapped, indent > 0 and spec.GLYPH or 0)
  end
  return height
end

-- A selected option row's `buttons`, left of its check; nil `item` hides them.
function S:DrawOptionButtons(row, item, height)
  local spec = S.SPEC
  local list = item and item.buttons or nil
  local count = list and table.getn(list) or 0
  local made = row.optionButtons or {}
  row.optionButtons = made
  local right = self.rowWidth - spec.PAD_X / 2 - spec.CHECK - spec.CONTROL_GAP
  local n
  for n = 1, math.max(count, table.getn(made)) do
    if n <= count and not made[n] then
      made[n] = self:FacedButton("Row" .. row.index .. "Option" .. n, row, "Button_Dark")
      if made[n] then made[n].uuiAction = "optionbutton" end
    end
    local button, entry = made[n], n <= count and list[n] or nil
    if button then
      S.Show(button, entry ~= nil)
      if entry then
        button.uuiSubject = entry
        local x = right - (count - n + 1) * spec.OPTION_BUTTON - (count - n) * spec.CONTROL_GAP
        S.At(button, x, (height - spec.ACTION_HEIGHT) / 2, spec.OPTION_BUTTON, spec.ACTION_HEIGHT, row)
        self.Client.PlaceMobileJournalSlices(button.slices, button, S.S(spec.ACTION_HEIGHT))
        local enabled = entry.enabled ~= false
        S.Tint(button.slices, enabled and 1 or 0.45)
        local color = not enabled and S.COLOR.off or
          (entry.danger and S.COLOR.danger or self.Client.MOBILE_JOURNAL.COLOR.tabSelected)
        S.Fit(button.label, entry.button or "", spec.ACTION_SIZE, spec.OPTION_BUTTON - 36, color)
        S.Pin(button.label, "CENTER", button, "CENTER", 0, 2)
      end
    end
  end
end

-- Hides everything a pooled row shows besides its title.
function S:ClearRow(row, item)
  S.Show(row.stripe, false)
  S.ShowSlices(row.selected, false)
  S.Show(row.line, false)
  S.Show(row.desc, false)
  self:DescGlyph(row)
  S.Show(row.mark, false)
  S.Show(row.switch, false)
  S.Show(row.state, false)
  S.Show(row.check, false)
  S.Show(row.action, false)
  self:DrawOptionButtons(row, nil)
  self:DrawStepper(row, item, nil, nil)
  self:DrawChoices(row, item, nil, nil)
  self:DrawInput(row, item, nil, nil)
end

-- Lays row `row` for `item` at the content's `top`; returns its height. With
-- `measure` it only measures (the scroll range needs every row's height).
function S:DrawRow(row, item, top, measure)
  local spec = S.SPEC
  local width = self.rowWidth
  local kind = item.kind
  row.uuiSubject = item
  if not measure then
    S.Show(row.note, kind == "section" and item.note ~= nil)
    S.Show(row.statusIcon, kind == "info" and item.icon ~= nil)
  end

  if kind == "section" then
    if measure then return spec.SECTION end
    if item.note then
      S.Fit(row.note, item.note, spec.INFO_SIZE, width / 2, S.COLOR.desc)
      S.Pin(row.note, "BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, spec.SECTION_RULE + 8)
    end
    S.Fit(row.title, item.text or "", spec.SECTION_SIZE, width, S.COLOR.heading)
    S.Pin(row.title, "BOTTOMLEFT", row, "BOTTOMLEFT", 4, spec.SECTION_RULE + 8)
    S.At(row.rule, -10, spec.SECTION - spec.SECTION_RULE, width + 20, spec.SECTION_RULE, row)
    return spec.SECTION
  end
  if kind == "pager" then
    if measure then return spec.TOUCH end
    self:ClearRow(row, item)
    self:DrawPager(row, item, self:Value(item), spec.TOUCH)
    return spec.TOUCH
  end

  local textX = spec.ROW_TEXT_X
  local control = 0
  if kind == "input" then
    control = spec.INPUT_WIDTH + spec.CONTROL_GAP
      + (item.button and (spec.ACTION_WIDTH + spec.CONTROL_GAP) or 0)
  elseif kind == "info" then control = item.status and (spec.INFO_WIDTH + spec.CONTROL_GAP) or 0
  elseif kind == "toggle" then control = spec.SWITCH_WIDTH + spec.CONTROL_GAP
  elseif kind == "action" then control = spec.ACTION_WIDTH + spec.CONTROL_GAP
  elseif kind == "option" then
    control = spec.CHECK + spec.CONTROL_GAP
    if item.buttons and self:Value(item) == item.value then
      control = control + table.getn(item.buttons) * (spec.OPTION_BUTTON + spec.CONTROL_GAP)
    end
  elseif kind == "stepper" then control = spec.STEP_BUTTON * 2 + spec.STEP_VALUE + spec.CONTROL_GAP end
  local textWidth = width - textX - control - spec.PAD_X / 2
  local text = self:TextBlock(row, item, textWidth)

  local height = spec.ROW_PAD_Y * 2 + text
  local extra, block = 0, 0
  if kind == "choice" then
    local lines = 1
    if item.columns then
      lines = math.max(1, math.ceil(table.getn(item.options or {}) / item.columns))
    end
    block = lines * (item.style == "cards" and spec.CARD or spec.SEGMENT)
      + (lines - 1) * spec.SEGMENT_GAP
    extra = spec.TEXT_GAP * 2 + block
    height = height + extra
  end
  height = math.max(spec.TOUCH, height)
  if measure then return height end

  local value = self:Value(item)
  local staged = item.key and self.pending[item.key] ~= nil
  local selected = kind == "option" and value == item.value

  S.Show(row.stripe, kind ~= "option" or not selected)
  S.ShowSlices(row.selected, selected)
  if selected then self.Client.PlaceMobileJournalSlices(row.selected, row, S.S(height)) end
  S.At(row.line, 10, height - 2, width - 20, 2, row)
  self.Client.SetMapDrawerColor(row.line, S.COLOR.line)

  local textTop = kind == "choice" and spec.ROW_PAD_Y or (height - text) / 2
  S.Pin(row.title, "TOPLEFT", row, "TOPLEFT", textX, -textTop)
  if row.desc then
    local indent = 0
    if item.glyph and row.descGlyph then
      indent = spec.GLYPH + spec.GLYPH_GAP
      S.Pin(row.descGlyph, "TOPLEFT", row.title, "BOTTOMLEFT", 0, -spec.TEXT_GAP)
      S.Client.SetObjectSize(row.descGlyph, S.S(spec.GLYPH), S.S(spec.GLYPH))
    end
    S.Pin(row.desc, "TOPLEFT", row.title, "BOTTOMLEFT", indent, -spec.TEXT_GAP)
  end
  local enabled = self:Enabled(item)
  self.Client.SetMapDrawerColor(row.title, enabled and S.COLOR.title or S.COLOR.off)

  -- The diamond marks a value changed but not applied yet.
  S.Show(row.mark, (staged and kind ~= "option") or (kind == "option" and selected and staged))
  S.At(row.mark, spec.MARK_X, textTop + 6, spec.MARK, spec.MARK, row)

  S.Show(row.switch, kind == "toggle")
  S.Show(row.state, kind == "toggle")
  if kind == "toggle" then
    pcall(row.switch.SetTexture, row.switch, value and S.ART.toggleOn or S.ART.toggleOff)
    self.Client.SetMapDrawerColor(row.switch, enabled and { 1, 1, 1, 1 } or S.COLOR.dim)
    S.At(row.switch, width - spec.PAD_X / 2 - spec.SWITCH_WIDTH, (height - spec.SWITCH_HEIGHT) / 2,
      spec.SWITCH_WIDTH, spec.SWITCH_HEIGHT, row)
    -- ON in dark text on the gold pill, OFF in cream on the dark one.
    S.Fit(row.state, S.L(value and "SET_ON" or "SET_OFF"), spec.STATE_SIZE, spec.SWITCH_WIDTH - 20,
      value and self.Client.MOBILE_JOURNAL.COLOR.dark or S.COLOR.title)
    S.Pin(row.state, "CENTER", row.switch, "CENTER", 0, 1)
  end

  S.Show(row.check, kind == "option" and selected)
  if kind == "option" then
    S.At(row.check, width - spec.PAD_X / 2 - spec.CHECK, (height - spec.CHECK) / 2, spec.CHECK, spec.CHECK, row)
  end

  self:DrawOptionButtons(row, selected and item or nil, height)

  local action = row.action
  S.Show(action, kind == "action")
  if action and kind == "action" then
    action.uuiSubject = item
    S.At(action, width - spec.PAD_X / 2 - spec.ACTION_WIDTH, (height - spec.ACTION_HEIGHT) / 2,
      spec.ACTION_WIDTH, spec.ACTION_HEIGHT, row)
    self.Client.PlaceMobileJournalSlices(action.slices, action, S.S(spec.ACTION_HEIGHT))
    S.Tint(action.slices, enabled and 1 or 0.45)
    local color = not enabled and S.COLOR.off or (item.danger and S.COLOR.danger or self.Client.MOBILE_JOURNAL.COLOR.tabSelected)
    S.Fit(action.label, item.button or "", spec.ACTION_SIZE, spec.ACTION_WIDTH - 36, color)
    S.Pin(action.label, "CENTER", action, "CENTER", 0, 2)
  end

  self:DrawStepper(row, item, value, kind == "stepper" and height or nil)
  self:DrawChoices(row, item, value, kind == "choice" and (height - spec.ROW_PAD_Y - block) or nil)
  self:DrawInput(row, item, value, kind == "input" and height or nil)
  self:DrawPager(row, item, nil, nil)
  if kind == "info" and item.status then
    S.Show(row.value, true)
    local left = width - spec.PAD_X / 2 - spec.INFO_WIDTH
    if item.icon and row.statusIcon then
      -- Icons in one column, the state after them.
      pcall(row.statusIcon.SetTexture, row.statusIcon, item.icon)
      S.At(row.statusIcon, left, (height - spec.INFO_ICON) / 2, spec.INFO_ICON, spec.INFO_ICON, row)
      local offset = spec.INFO_ICON + 12
      S.FitShrink(row.value, item.status, spec.INFO_SIZE, 20, spec.INFO_WIDTH - offset,
        item.color or S.COLOR.desc)
      S.Pin(row.value, "LEFT", row, "TOPLEFT", left + offset, -height / 2)
    else
      S.Fit(row.value, item.status, spec.INFO_SIZE, spec.INFO_WIDTH, item.color or S.COLOR.desc)
      S.Pin(row.value, "CENTER", row, "TOPLEFT", left + spec.INFO_WIDTH / 2, -height / 2)
    end
  end
  return height
end

-- A stepper's number in display units (stored value * scale, rounded).
function S.StepDisplay(item, value)
  local shown = (tonumber(value) or 0) * (item.scale or 1)
  return math.floor(shown + 0.5)
end

-- The stored value one step from `value` in `dir`, held inside min..max.
function S.StepValue(item, value, dir)
  local step = item.step or 1
  local shown = S.StepDisplay(item, value) + dir * step
  if item.min and shown < item.min then shown = item.min end
  if item.max and shown > item.max then shown = item.max end
  return shown / (item.scale or 1)
end

-- [-] value [+] at the row's right edge; `height` nil hides it.
function S:DrawStepper(row, item, value, height)
  local spec = S.SPEC
  local shown = height ~= nil
  S.Show(row.minus, shown)
  S.Show(row.plus, shown)
  S.Show(row.value, shown)
  if not shown then return end
  local display = S.StepDisplay(item, value)
  local right = self.rowWidth - spec.PAD_X / 2
  local top = (height - spec.STEP_HEIGHT) / 2
  local color = self.Client.MOBILE_JOURNAL.COLOR.tabSelected
  local buttons = { { row.minus, "-", right - spec.STEP_BUTTON * 2 - spec.STEP_VALUE,
                      not item.min or display > item.min },
                    { row.plus, "+", right - spec.STEP_BUTTON,
                      not item.max or display < item.max } }
  local n
  for n = 1, 2 do
    local button, text, x, enabled = buttons[n][1], buttons[n][2], buttons[n][3], buttons[n][4]
    if button then
      button.uuiSubject = item
      button.uuiDisabled = not enabled
      S.At(button, x, top, spec.STEP_BUTTON, spec.STEP_HEIGHT, row)
      self.Client.PlaceMobileJournalSlices(button.slices, button, S.S(spec.STEP_HEIGHT))
      S.Tint(button.slices, enabled and 1 or 0.45)
      S.Fit(button.label, text, spec.STEP_SIZE, spec.STEP_BUTTON - 20, enabled and color or S.COLOR.off)
      S.Pin(button.label, "CENTER", button, "CENTER", 0, 2)
    end
  end
  S.Fit(row.value, tostring(display) .. (item.suffix or ""), spec.STEP_VALUE_SIZE,
    spec.STEP_VALUE - 12, S.COLOR.gold)
  S.Pin(row.value, "CENTER", row, "TOPLEFT",
    right - spec.STEP_BUTTON - spec.STEP_VALUE / 2, -height / 2 + 1)
end

-- Pad button glyphs on a segment (`option.glyphs`, "+" between two): textures
-- made the first time, never smaller than bar.GlyphSide, a button never named
-- in text. `ids` nil hides them. Returns whether glyphs are shown.
function S:ChoiceGlyphs(choice, ids, each, color)
  local bar = M.gamepadBar
  local list = choice.glyphTex
  local count = ids and bar and table.getn(ids) or 0
  if count == 0 and not list then return false end
  if not list then
    list = {}
    choice.glyphTex = list
  end
  local px = S.S(S.SPEC.GLYPH)
  if bar then px = math.max(px, bar.GlyphSide(choice)) end
  local side, gap = px / (S.s or 1), 28
  local start = (each - count * side - (count - 1) * gap) / 2
  local n
  for n = 1, math.max(count, table.getn(list)) do
    local tex = list[n]
    if n <= count then
      if not tex then
        tex = S.Texture(choice, "OVERLAY")
        list[n] = tex
      end
      if tex then
        tex:SetWidth(px)
        tex:SetHeight(px)
        bar.Glyph(tex, ids[n])
        S.Pin(tex, "LEFT", choice, "LEFT", start + (n - 1) * (side + gap), 0)
        S.Show(tex, true)
      end
    elseif tex then
      S.Show(tex, false)
    end
  end
  if count > 1 then
    local width = S.Fit(choice.label, "+", S.SPEC.SEGMENT_SIZE, gap, color)
    S.Pin(choice.label, "LEFT", choice, "LEFT", start + side + (gap - width) / 2, 2)
  else
    S.Fit(choice.label, "", S.SPEC.SEGMENT_SIZE, gap, color)
  end
  return count > 0
end

-- Segments (one line, icon + label) or cards (label + a line under it).
-- A segment with `swatch` = { r, g, b } shows that colour as its icon, one
-- with `glyphs` = { "LT", "RT" } the pad buttons.
function S:DrawChoices(row, item, value, top)
  local spec = S.SPEC
  local options = top and item.options or {}
  local count = table.getn(options)
  local cards = item.style == "cards"
  local gap = cards and spec.CARD_GAP or spec.SEGMENT_GAP
  local height = cards and spec.CARD or spec.SEGMENT
  local left = spec.ROW_TEXT_X
  local width = self.rowWidth - left - spec.PAD_X / 2
  local per = math.max(1, item.columns or count)
  local each = (width - (per - 1) * gap) / per
  local color = self.Client.MOBILE_JOURNAL.COLOR
  local n
  for n = 1, count do
    local option = options[n]
    local choice = self:Choice(row, n)
    if choice then
      choice.uuiSubject = item
      choice.uuiValue = option.value
      choice.uuiOption = option
      choice.uuiDisabled = option.disabled and true or false
      local selected = value == option.value
      local line = math.floor((n - 1) / per)
      S.At(choice, left + (n - 1 - line * per) * (each + gap), top + line * (height + gap),
        each, height, row)
      self.Client.SetMobileJournalSlicesFamily(choice.slices, selected and "Row_Selected" or "Row_Normal")
      self.Client.PlaceMobileJournalSlices(choice.slices, choice, S.S(height))
      S.Tint(choice.slices, option.disabled and 0.45 or 1)
      local textColor = option.disabled and S.COLOR.off or (selected and S.COLOR.gold or color.tab)
      local iconWidth = 0
      local swatch = option.swatch and not cards
      if choice.icon then
        S.Show(choice.icon, (option.icon ~= nil or swatch) and not cards)
        if swatch then
          local c = option.swatch
          pcall(choice.icon.SetTexture, choice.icon, S.WHITE)
          self.Client.SetMapDrawerColor(choice.icon, { c[1], c[2], c[3], 1 })
          iconWidth = spec.SWATCH + ((option.text or "") ~= "" and 12 or 0)
        elseif option.icon and not cards then
          pcall(choice.icon.SetTexture, choice.icon, option.icon)
          self.Client.SetMapDrawerColor(choice.icon, { 1, 1, 1, 1 })
          iconWidth = spec.SEGMENT_ICON + 12
        end
      end
      if cards then
        self:ChoiceGlyphs(choice, nil, each, textColor)
        S.Fit(choice.label, option.text or "", spec.CARD_SIZE, each - 28, textColor)
        S.Pin(choice.label, "CENTER", choice, "CENTER", 0, option.sub and 18 or 2)
        S.Show(choice.sub, option.sub ~= nil)
        if option.sub then
          S.Fit(choice.sub, option.sub, spec.CARD_SUB_SIZE, each - 28, option.disabled and S.COLOR.off or S.COLOR.desc)
          S.Pin(choice.sub, "CENTER", choice, "CENTER", 0, -24)
        end
      else
        S.Show(choice.sub, false)
        if not self:ChoiceGlyphs(choice, option.glyphs, each, textColor) then
          local textWidth = S.FitShrink(choice.label, option.text or "", spec.SEGMENT_SIZE, 20,
            each - 28 - iconWidth, textColor)
          local start = (each - textWidth - iconWidth) / 2
          if swatch then
            S.At(choice.icon, start, (height - spec.SWATCH) / 2, spec.SWATCH, spec.SWATCH, choice)
          elseif iconWidth > 0 then
            S.At(choice.icon, start, (height - spec.SEGMENT_ICON * 0.75) / 2,
              spec.SEGMENT_ICON, spec.SEGMENT_ICON * 0.75, choice)
          end
          S.Pin(choice.label, "LEFT", choice, "LEFT", start + iconWidth, 2)
        end
      end
      self.Client.ShowObject(choice)
    end
  end
  n = count + 1
  while row.choices[n] do
    self.Client.HideObject(row.choices[n])
    n = n + 1
  end
end

-- Every row of the category is drawn once, one pooled frame per item, at
-- its place in the list (self.tops); scrolling only moves them (S:Place).
function S:DrawList(items)
  local spec = S.SPEC
  local total = table.getn(items)
  local tops, heights = {}, {}
  local y, count, n = 0, 0, 0
  for n = 1, total do
    local row = self:Row(n)
    if row then
      count = n
      local height = self:DrawRow(row, items[n], 0)
      S.At(row, self.rowX, self.listTop, self.rowWidth, height, self.content)
      tops[n], heights[n] = y, height
      y = y + height + spec.ROW_GAP
      if items[n].kind == "section" then
        self:ClearRow(row, items[n])
        self:DrawPager(row, items[n], nil, nil)
        S.Show(row.rule, true)
        pcall(row.EnableMouse, row, false)
      else
        S.Show(row.rule, false)
        local kind = items[n].kind
        pcall(row.EnableMouse, row, kind ~= "info" and kind ~= "input" and kind ~= "pager")
      end
    end
  end
  n = count + 1
  while self.rows[n] do
    self:DrawInput(self.rows[n], nil, nil, nil)
    self.Client.HideObject(self.rows[n])
    n = n + 1
  end
  self.tops, self.heights, self.count = tops, heights, count
  self.total = math.max(0, y - spec.ROW_GAP)
  self.maxOffset = math.max(0, self.total - (self.listBottom - self.listTop))
  self.offset = self.offsets[self.listKey or self.category] or 0
  self:Place()
end

-- Rows at the current offset; one out of the list hides, one half out goes
-- on under the band or footer that covers it (see the file's head).
function S:Place()
  local offset = self.offset
  if offset > self.maxOffset then offset = self.maxOffset end
  if offset < 0 then offset = 0 end
  self.offset = offset
  self.offsets[self.listKey or self.category] = offset
  local room = self.listBottom - self.listTop
  local n
  for n = 1, (self.count or 0) do
    local row = self.rows[n]
    local top = self.tops[n] - offset
    if top + self.heights[n] <= 0 or top >= room then
      -- A field scrolled away must not keep the keys.
      if row.input and row.input.box then pcall(row.input.box.ClearFocus, row.input.box) end
      self.Client.HideObject(row)
    else
      self.Client.PlaceMapDrawerObject(row, "TOPLEFT", self.content, "TOPLEFT",
        S.S(self.rowX), -S.S(self.listTop + top))
      self.Client.ShowObject(row)
    end
  end
  self:DrawScrollbar()
end

-- Moves the list to `offset`; false when it was already there (or at an end).
function S:ScrollTo(offset)
  if offset > self.maxOffset then offset = self.maxOffset end
  if offset < 0 then offset = 0 end
  if math.abs(offset - self.offset) < 0.01 then return false end
  self.offset = offset
  self:Place()
  return true
end

-- mobile/social.lua DrawScrollbar, the thumb at the pixel offset.
function S:DrawScrollbar()
  local J = self.Client.MOBILE_JOURNAL
  local bar, panel = self.bar, self.content
  local top, bottom = self.listTop, self.listBottom
  local x, width = self.scrollX, J.SCROLL_WIDTH
  local centre = x + width / 2
  local hit, arrowHeight = J.SCROLL_ARROW_HIT, J.SCROLL_ARROW_HEIGHT
  local overflow = self.maxOffset > 0.5
  local arrows = {
    { bar.up, top, self.offset > 0.5 },
    { bar.down, bottom - arrowHeight, self.offset < self.maxOffset - 0.5 },
  }
  local n
  for n = 1, 2 do
    local button = arrows[n][1]
    if button then
      S.At(button, centre - hit / 2, arrows[n][2] + arrowHeight / 2 - hit / 2, hit, hit, panel)
      self.Client.SetObjectSize(button.art, S.S(J.SCROLL_ARROW_WIDTH), S.S(arrowHeight))
      self.Client.SetMapDrawerColor(button.art, { 1, 1, 1, arrows[n][3] and 1 or J.SCROLL_ARROW_DIM })
      S.Show(button, overflow)
    end
  end
  local parts = { bar.trackTop, bar.track, bar.trackBottom, bar.thumbTop, bar.thumb, bar.thumbBottom }
  for n = 1, 6 do
    if parts[n] then S.Show(parts[n], overflow) end
  end
  if not overflow then return end
  local trackTop = top + arrowHeight + J.SCROLL_ARROW_GAP
  local trackBottom = bottom - arrowHeight - J.SCROLL_ARROW_GAP
  local trackLength = trackBottom - trackTop
  local cap = J.SCROLL_CAP
  S.At(bar.trackTop, x, trackTop, width, cap, panel)
  S.At(bar.track, x, trackTop + cap, width, trackLength - cap * 2, panel)
  S.At(bar.trackBottom, x, trackBottom - cap, width, cap, panel)
  local room = bottom - top
  local length = math.min(math.max(trackLength * room / self.total, J.SCROLL_THUMB_MIN), trackLength)
  local thumbTop = trackTop + (trackLength - length) * self.offset / self.maxOffset
  local bottomCap = J.SCROLL_THUMB_BOTTOM
  S.At(bar.thumbTop, x, thumbTop, width, J.SCROLL_THUMB_TOP, panel)
  S.At(bar.thumb, x, thumbTop + J.SCROLL_THUMB_TOP, width,
    length - J.SCROLL_THUMB_TOP - bottomCap + J.SCROLL_THUMB_FADE, panel)
  S.At(bar.thumbBottom, x, thumbTop + length - bottomCap, width, bottomCap, panel)
end

-- Drawing: content header and footer ----------------------------------------------------

function S:DrawHead(category, page)
  local spec = S.SPEC
  local width = self.contentWidth - spec.PAD_X * 2
  local pages = category.pages
  local titleWidth = S.Fit(self.headTitle, category.label or "", spec.HEAD_TITLE_SIZE,
    pages and width * 0.3 or width, S.COLOR.gold)
  S.Pin(self.headTitle, "LEFT", self.content, "TOPLEFT", spec.PAD_X,
    pages and -(spec.HEAD - spec.RULE) / 2 or (-spec.HEAD_TITLE_Y - 12))
  S.Show(self.headSub, not pages)
  if not pages then
    S.Fit(self.headSub, category.sub or "", spec.HEAD_SUB_SIZE, width, S.COLOR.desc)
    S.Pin(self.headSub, "LEFT", self.content, "TOPLEFT", spec.PAD_X, -spec.HEAD_SUB_Y - 6)
  end
  S.At(self.headRule, spec.PAD_X - 10, spec.HEAD - spec.RULE, width + 20, spec.RULE, self.content)
  self:DrawPages(pages, page, width - titleWidth - spec.PAGE_TITLE_GAP)
end

function S:PageTab(n)
  if self.pageTabs[n] then return self.pageTabs[n] end
  local tab = self:FacedButton("Page" .. n, self.head, "Tab_Normal")
  if not tab then return nil end
  tab.uuiAction = "page"
  self.pageTabs[n] = tab
  return tab
end

-- The category's pages as buttons at the band's right, sharing `room`.
function S:DrawPages(pages, current, room)
  local spec, color = S.SPEC, self.Client.MOBILE_JOURNAL.COLOR
  local count = pages and table.getn(pages) or 0
  local each = count > 0 and math.min(spec.PAGE_WIDTH, (room - (count - 1) * spec.PAGE_GAP) / count) or 0
  local x = self.contentWidth - spec.PAD_X - count * each - (count - 1) * spec.PAGE_GAP
  local top = (spec.HEAD - spec.RULE - spec.PAGE_HEIGHT) / 2
  local n
  for n = 1, count do
    local tab, info = self:PageTab(n), pages[n]
    if tab then
      tab.uuiSubject = info
      local selected = info == current
      S.At(tab, x + (n - 1) * (each + spec.PAGE_GAP), top, each, spec.PAGE_HEIGHT, self.content)
      self.Client.SetMobileJournalSlicesFamily(tab.slices, selected and "Tab_Selected" or "Tab_Normal")
      self.Client.PlaceMobileJournalSlices(tab.slices, tab, S.S(spec.PAGE_HEIGHT))
      S.FitShrink(tab.label, info.label or info.id, spec.PAGE_SIZE, spec.TAB_MIN_SIZE,
        each - 28, selected and color.tabSelected or color.tab)
      S.Pin(tab.label, "CENTER", tab, "CENTER", 0, 2)
      self.Client.ShowObject(tab)
    end
  end
  n = count + 1
  while self.pageTabs[n] do
    self.Client.HideObject(self.pageTabs[n])
    n = n + 1
  end
end

function S:DrawFoot()
  local spec, color = S.SPEC, self.Client.MOBILE_JOURNAL.COLOR
  local top = self.contentHeight - spec.FOOT
  S.At(self.footRule, spec.PAD_X - 10, top, self.contentWidth - spec.PAD_X * 2 + 20, spec.RULE, self.content)

  local count, reload = self:PendingCount()
  local notice, noticeColor
  -- A message an action just returned (chat is hidden under the window);
  -- the next tap clears it.
  if self.flash then
    notice, noticeColor = self.flash, S.COLOR.gold
  elseif count > 0 then
    notice = S.L(reload and "SET_PENDING_RELOAD" or "SET_PENDING", count)
    noticeColor = S.COLOR.title
  elseif self.reloadNeeded then
    notice = S.L(self.reloadBlocked and "SET_RELOAD_TYPE" or "SET_RELOAD_NEEDED")
    noticeColor = S.COLOR.gold
  end

  local buttonTop = self.contentHeight - spec.BUTTON_BOTTOM - spec.BUTTON_HEIGHT
  local applyX = self.contentWidth - spec.PAD_X - spec.BUTTON_WIDTH
  local cancelX = applyX - spec.BUTTON_GAP - spec.BUTTON_WIDTH
  local applyMode = count > 0 and "apply" or (self.reloadNeeded and "reload" or nil)

  local buttons = {
    { self.cancel, cancelX, S.UL("COMMON_CANCEL"), true },
    { self.apply, applyX, applyMode == "reload" and S.L("SET_RELOAD") or S.L("SET_APPLY"), applyMode ~= nil },
  }
  local n
  for n = 1, 2 do
    local button, x, text, enabled = buttons[n][1], buttons[n][2], buttons[n][3], buttons[n][4]
    if button then
      S.At(button, x, buttonTop, spec.BUTTON_WIDTH, spec.BUTTON_HEIGHT, self.content)
      self.Client.PlaceMobileJournalSlices(button.slices, button, S.S(spec.BUTTON_HEIGHT))
      S.Tint(button.slices, enabled and 1 or 0.45)
      button.uuiEnabled = enabled
      -- Apply's gold face keeps the dark text while disabled (user request).
      local textColor = n == 2 and color.dark or (enabled and color.tabSelected or S.COLOR.off)
      S.Fit(button.label, text, spec.BUTTON_SIZE, spec.BUTTON_WIDTH - 40, textColor)
      S.Pin(button.label, "CENTER", button, "CENTER", 0, 2)
      self.Client.ShowObject(button)
    end
  end
  if self.apply then self.apply.uuiSubject = applyMode end

  -- The preview takes the notice's place; Apply / Reload still shows the state.
  if self:DrawPreview(top, cancelX) > 0 then notice = nil end
  S.Show(self.notice, notice ~= nil)
  if notice then
    local width = cancelX - spec.PAD_X - spec.BUTTON_GAP
    local height = S.Wrap(self.notice, notice, spec.NOTICE_SIZE, width, noticeColor)
    S.Pin(self.notice, "TOPLEFT", self.content, "TOPLEFT", spec.PAD_X,
      -(buttonTop + (spec.BUTTON_HEIGHT - height) / 2))
  end
end

-- Nameplates and Unit Frames pages: the live preview (mobile/nameplatepreview
-- .lua, modules/unitframes.lua U.DrawUnitFramePreview) in the footer, left of
-- Cancel, drawn with the staged values. Returns its width in design units, 0
-- when hidden.
S.PREVIEWS = {
  nameplates = {
    host = "npHost", suffix = "NpPreview",
    Draw = function(self, host, width, height)
      local np = M.nameplates
      if not np or not np.DrawPreview then return false end
      np.DrawPreview(host, width, height, SD.NpPreviewConfig(self.pending))
      return true
    end,
    Hide = function(host)
      local np = M.nameplates
      if np and np.HidePreview then np.HidePreview(host) end
    end,
  },
  unitframes = {
    host = "ufHost", suffix = "UfPreview",
    Draw = function(self, host, width, height)
      if not SD.UfDrawPreview then return false end
      return SD.UfDrawPreview(host, width, height, self.pending, self.items)
    end,
    Hide = function(host)
      if SD.UfHidePreview then SD.UfHidePreview(host) end
    end,
  },
}

function S:DrawPreview(top, cancelX)
  local spec = S.SPEC
  local preview = S.PREVIEWS[self.category]
  self:HidePreview(preview)
  if not preview then return 0 end
  local host = self[preview.host]
  if not host then
    host = self.Client.CreateMobileJournalPanel(S.NAME .. preview.suffix, self.foot, 2)
    if not host then return 0 end
    self[preview.host] = host
  end
  -- The whole footer left of Cancel (user request: as big as possible).
  local width = cancelX - spec.BUTTON_GAP - spec.PAD_X
  local y = top + spec.RULE + spec.PREVIEW_MARGIN
  local height = self.contentHeight - y - spec.PREVIEW_MARGIN
  if width < 120 or height < 40 then
    self:HidePreview()
    return 0
  end
  S.At(host, spec.PAD_X, y, width, height, self.content)
  self.Client.ShowObject(host)
  local ok, drawn = pcall(preview.Draw, self, host, S.S(width), S.S(height))
  if not ok then self.errors = self.errors + 1 end
  if not ok or not drawn then
    self:HidePreview()
    return 0
  end
  return width
end

-- Hides every preview but `keep`.
function S:HidePreview(keep)
  local id, preview
  for id, preview in pairs(S.PREVIEWS) do
    local host = self[preview.host]
    if host and preview ~= keep then
      pcall(preview.Hide, host)
      self.Client.HideObject(host)
    end
  end
end

function S:CategoryInfo(categories)
  local n
  for n = 1, table.getn(categories) do
    if categories[n].id == self.category and not categories[n].external then return categories[n] end
  end
  self.category = categories[1].id
  return categories[1]
end

-- The page shown of a category with pages: the one picked, else the first.
function S:CurrentPage(category)
  local pages = category.pages
  if not pages then return nil end
  local n
  for n = 1, table.getn(pages) do
    if pages[n].id == self.subpages[category.id] then return pages[n] end
  end
  return pages[1]
end

function S:Refresh()
  if not self.shown or not self.root then return end
  self.refreshedAt = self.Client.Now() or 0
  self.dirty = false
  self:UpdateScale()
  local categories = SD.Categories()
  local category = self:CategoryInfo(categories)
  local page = self:CurrentPage(category)
  local source = page or category
  self.listKey = source.id
  local items = {}
  if source.Items then
    local selected = category.id == "profiles" and self.pending.profile and self.pending.profile.value
    local ok, list = pcall(source.Items, selected)
    if ok and list then items = list else self.errors = self.errors + 1 end
  end
  self:DrawHeader()
  self:DrawTabs(categories)
  self:DrawHead(category, page)
  self.items = items
  self:DrawList(items)
  self:DrawFoot()
  -- Laid out again for a changed scale.
  if self.asking then self:DrawConfirm() end
end

-- Touch ------------------------------------------------------------------------------

-- A finger on the rows or the menu moves them by its own distance; only the
-- cursor follows a moving touch and a lifted finger sends nothing
-- (mobile-client.md "Touch input"), so the finger counts as lifted once the
-- cursor stops for RELEASE_GAP, and a fast one leaves the list gliding.
-- A scroller is S (the rows) or S.navScroll (the menu).
function S:StepTouch(now)
  local x, y = self.Client.GetCursorPixels()
  if not x then return end
  -- The colour dialog (core/widgets.lua, opened by a Custom colour) sits on
  -- top: a finger on its sliders must not scroll the rows under it.
  local picker = getglobal("UnrealUIColorPicker")
  if self.asking or (picker and picker:IsShown()) then
    self.cursorX, self.cursorY, self.touch, self.velocity = x, y, nil, 0
    self.navScroll.velocity = 0
    return
  end
  if x == self.cursorX and y == self.cursorY then
    local touch = self.touch
    if touch and now - (self.movedAt or 0) > S.RELEASE_GAP then
      self.touch = nil
      local v = touch.velocity
      if math.abs(v) >= S.FLING_MIN and now - touch.at < S.RELEASE_GAP * 2 then
        if v > S.FLING_MAX then v = S.FLING_MAX elseif v < -S.FLING_MAX then v = -S.FLING_MAX end
        touch.scroller.velocity = v
      end
    end
    return
  end
  local first = self.cursorX == nil
  local gap = now - (self.movedAt or 0)
  self.cursorX, self.cursorY, self.movedAt = x, y, now
  if first then return end
  -- The controller's cursor warping the pointer is no finger (scroll.lua).
  if M.scroll and M.scroll.PadDriven and M.scroll.PadDriven() then
    self.touch = nil
    return
  end
  -- Screen pixels per design unit.
  local px = S.S(1) * (self.Client.GetObjectEffectiveScale(self.root) or 1)
  if px <= 0 then return end
  local touch = self.touch
  local delta = touch and (y - touch.lastY) / px or 0
  if not touch or gap > S.TOUCH_GAP or math.abs(delta) > S.JUMP then
    -- A new touch: on the rows or a scrollable menu it catches that list
    -- (a glide stops). A menu that fits never turns a tap into a drag.
    local scroller
    if self.Client.IsCursorOnObject(self.area, x, y) then
      scroller = self
    elseif self.navScroll.maxOffset > 0.5 and self.Client.IsCursorOnObject(self.navArea, x, y) then
      scroller = self.navScroll
    end
    self.touch = scroller and { scroller = scroller, lastY = y, at = now, velocity = 0 }
    if scroller and scroller.velocity ~= 0 then
      scroller.velocity = 0
      scroller.caughtAt = now
    end
    return
  end
  local scroller = touch.scroller
  touch.lastY = y
  -- Finger up (cursor y grows) pulls the rows up: a larger offset.
  if math.abs(delta) > 0.5 then scroller.draggedAt = now end
  local dt = now - touch.at
  if dt < 0.008 then dt = 0.008 end
  touch.at = now
  touch.velocity = touch.velocity * 0.35 + (delta / dt) * 0.65
  if not scroller:ScrollTo(scroller.offset + delta) then touch.velocity = 0 end
end

-- A flick's or an arrow's glide, slowing by FRICTION.
function S:StepGlide(dt)
  self:Glide(self, dt)
  self:Glide(self.navScroll, dt)
end

function S:Glide(scroller, dt)
  if scroller.velocity == 0 or (self.touch and self.touch.scroller == scroller) then return end
  local moved = scroller:ScrollTo(scroller.offset + scroller.velocity * dt)
  scroller.velocity = scroller.velocity * math.exp(-S.FRICTION * dt)
  if not moved or math.abs(scroller.velocity) < S.GLIDE_STOP then scroller.velocity = 0 end
end

-- The rows and the menu as scroll.lua scrollers (SC.all), so the controller
-- (windowpad.lua) scrolls them when its focus reaches their edge.
function S:AddPadScrollers()
  local SC = M.scroll
  if not SC or not SC.all or self.padScrollers then return end
  self.padScrollers = true
  local window = self
  local function Pad(scroller, area)
    return {
      clip = area,
      spec = {
        over = function(x, y) return window.Client.IsCursorOnObject(area, x, y) end,
        pixels = function()
          return S.S(1) * (window.Client.GetObjectEffectiveScale(window.root) or 1)
        end,
        get = function() return scroller.offset end,
        set = function(offset) scroller:ScrollTo(offset) end,
      },
      Stop = function() scroller.velocity = 0 end,
      Move = function(_, offset) return scroller:ScrollTo(offset) and true or false end,
    }
  end
  table.insert(SC.all, Pad(self, self.area))
  table.insert(SC.all, Pad(self.navScroll, self.navArea))
end

-- A tap that lands while the list moves, or just after a drag, only stops it
-- (a touch that drags may still end in a click).
function S:TapBlocked(scroller)
  -- A controller press (windowpad.lua): no finger, nothing to guard.
  if M.padPress then return false end
  local now = self.Client.Now() or 0
  if scroller.velocity ~= 0 then
    scroller.velocity = 0
    return true
  end
  return now - (scroller.draggedAt or -10) < S.TAP_GUARD or now - (scroller.caughtAt or -10) < S.TAP_GUARD
end

function S:OnTap(button)
  local action = button and button.uuiAction
  if not action or not self.shown then return end
  local subject = button.uuiSubject
  self:ClearFocus()
  if self.flash then
    self.flash = nil
    self.dirty = true
  end
  -- While the question box is up, only its own buttons answer.
  if self.asking then
    if action ~= "confirm" then return end
    self:Answer(subject)
    self.dirty = true
    if self.shown then self:Refresh() end
    return
  end
  if (action == "row" or action == "choose" or action == "action" or action == "step" or
      action == "selectinput" or action == "inputbutton" or action == "optionbutton") and
      self:TapBlocked(self) then
    return
  end
  if action == "optionbutton" then
    S.Press(button)
    self:RunAction(subject)
    return
  elseif action == "selectinput" then
    self:SelectInput(subject)
    return
  elseif action == "inputbutton" then
    S.Press(button)
    self:RunInputButton(subject)
    return
  end
  if action == "tab" and self:TapBlocked(self.navScroll) then return end
  if action == "promo" and subject then
    S.U.GetModule("warfrontpromo").Open(subject.url)
    return
  end
  if action == "close" or action == "cancel" then
    self:Leave(function() S:Close() end)
    return
  elseif action == "tab" and subject then
    if subject.external then
      local scope = subject.external
      self:Leave(function()
        S:Close()
        local open = S.desktop and S.desktop.game
        if type(open) == "function" then pcall(open, scope) end
      end)
      return
    end
    self.category = subject.id
    self.velocity, self.touch, self.navScroll.velocity = 0, nil, 0
  elseif action == "page" and subject then
    self.subpages[self.category] = subject.id
    self.velocity, self.touch = 0, nil
  elseif action == "row" and subject then
    S.Press(button)
    if subject.kind == "toggle" then
      if not self:Enabled(subject) then return end
      self:Stage(subject, not self:Value(subject))
    elseif subject.kind == "option" then
      self:Stage(subject, subject.value)
    elseif subject.kind == "action" then
      self:RunAction(subject)
      return
    end
  elseif action == "choose" and subject then
    if button.uuiDisabled then return end
    local option = button.uuiOption
    if option and type(option.run) == "function" then
      -- An option that acts at once (a colour dialog, run): the row's own
      -- staged value is dropped so Apply cannot write over what it set.
      if subject.key then self.pending[subject.key] = nil end
      pcall(option.run)
    else
      self:Stage(subject, button.uuiValue)
    end
  elseif action == "step" and subject then
    if button.uuiDisabled then return end
    S.Press(button)
    self:Stage(subject, S.StepValue(subject, self:Value(subject), button.uuiStep or 0))
  elseif action == "action" and subject then
    self:RunAction(subject)
    return
  elseif action == "scroll" then
    -- A glide rather than a jump; taps add up.
    local v = self.velocity
    if v * (subject or 0) < 0 then v = 0 end
    self.velocity = v + (subject or 0) * S.ARROW_SPEED
    return
  elseif action == "apply" then
    if subject == "apply" then
      self:Apply()
    elseif subject == "reload" then
      self:Reload()
    else
      return
    end
  end
  self.dirty = true
  self:Refresh()
end

-- Open and close ---------------------------------------------------------------------

function S:EnsureBuilt()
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

function S:Open(category)
  if not self:EnsureBuilt() then return false end
  if category then
    -- A category's id, or one of its pages'.
    local found, page = SD.FindCategory(category)
    if found then
      category = found.id
      if page then self.subpages[category] = page end
    end
    self.category, self.revealTab = category, true
  end
  if not self.shown then
    self.shown = true
    self.pending = {}
    self.Client.ShowObject(self.root)
    self.Client.RaiseMobileJournal(self.root)
    self.s = nil
    self.cursorX, self.touch, self.velocity = nil, nil, 0
    self.navScroll.velocity, self.revealTab = 0, true
  end
  if not pcall(self.Refresh, self) then self.errors = self.errors + 1 end
  return true
end

function S:Close()
  if not self.shown then return end
  self.shown = false
  self.touch, self.velocity, self.navScroll.velocity = nil, 0, 0
  self.pending = {}
  self.flash = nil
  self.asking = nil
  self:DrawConfirm()
  self:ClearFocus()
  self:HidePreview()
  self.Client.HideObject(self.root)
end

-- /uui, the minimap logo and the game menu: open, or close when open.
function S.Toggle(keepOpen)
  if S.shown then
    if keepOpen then return true end
    S:Leave(function() S:Close() end)
    return true
  end
  return S:Open()
end

-- Routing ------------------------------------------------------------------------------

function S.Route()
  local U = S.U
  if S.desktop then return end
  S.desktop = {
    open = U.OpenSettings, close = U.CloseSettings,
    page = U.OpenSettingsPage, game = U.OpenGameSettings,
  }
  U.OpenSettings = function(keepOpen)
    if S.Toggle(keepOpen) then return end
    if S.desktop.open then return S.desktop.open(keepOpen) end
  end
  U.CloseSettings = function()
    S:Close()
    if S.desktop.close then return S.desktop.close() end
  end
  U.OpenSettingsPage = function(id)
    local category = SD.PAGE_CATEGORY[id]
    if SD.FindCategory(category) and S:Open(category) then return true end
    if not S.desktop.page then return false end
    -- The desktop page opens its own scope, which must not come back here.
    S.passthrough = true
    local ok, opened = pcall(S.desktop.page, id)
    S.passthrough = nil
    return ok and opened or false
  end
  U.OpenGameSettings = function(id)
    if not S.passthrough then
      if (id == nil or id == "unrealui") and S:Open() then return end
      local category = id and SD.PAGE_CATEGORY[id]
      if SD.FindCategory(category) and S:Open(category) then return end
    end
    if S.desktop.game then return S.desktop.game(id) end
  end
end

S.Route()

S.ticker = CreateFrame("Frame")
S.ticker:SetScript("OnUpdate", function()
  if not S.shown or not S.built then return end
  local now = S.Client.Now() or 0
  local dt = now - (S.frameAt or now)
  S.frameAt = now
  if dt > 0.1 then dt = 0.1 end
  if not pcall(S.PollInputs, S) then S.errors = S.errors + 1 end
  -- Every frame: the finger and the glide only move rows (S:Place).
  if not pcall(S.StepTouch, S, now) then S.errors = S.errors + 1 end
  if dt > 0 and not pcall(S.StepGlide, S, dt) then
    S.velocity, S.navScroll.velocity = 0, 0
    S.errors = S.errors + 1
  end
  -- Pressed shades fade a moment after the tap.
  local n
  for n = 1, table.getn(S.rows) do
    local row = S.rows[n]
    if row.pressedAt and now - row.pressedAt > 0.15 then
      row.pressedAt = nil
      S.Show(row.shade, false)
    end
  end
  -- Nameplates page: the preview's looping cast bar moves.
  if S.category == "nameplates" and M.nameplates and M.nameplates.TickPreview then
    if not pcall(M.nameplates.TickPreview) then S.errors = S.errors + 1 end
  end
  if now - (S.ticker.last or 0) < S.REFRESH_INTERVAL then return end
  S.ticker.last = now
  -- A full redraw measures every row: never while the list moves.
  if S.touch or S.velocity ~= 0 or S.navScroll.velocity ~= 0 then return end
  if S.dirty or now - (S.refreshedAt or 0) >= S.IDLE_REFRESH then
    if not pcall(S.Refresh, S) then S.errors = S.errors + 1 end
  end
end)

function S:GetReport()
  return {
    built = self.built and true or false,
    buildFailed = self.buildFailed and true or false,
    buildError = self.buildError,
    shown = self.shown and true or false,
    category = self.category, errors = self.errors,
  }
end
