-- unrealUI :: modules/warfrontpromo.lua
--
-- A window presenting Unreal Warfront a few seconds after login (user request,
-- 2026-12-20, wording validated by the user). Shown at a character's first
-- login, then every G.EVERY logins (user request, 2026-12-20; counted in
-- core/config.lua), only while Warfront is not installed or is disabled (user
-- request, 2026-12-28) and nothing else popped up: while a like reminder
-- (modules/supportpopup.lua, unrealMap, unrealQuest) is up it waits for it to
-- close (user request, 2026-12-20); a client popup, an open window or combat
-- then keeps it for a later login. "/uui warfront" shows it whatever the
-- conditions.
--
-- Unreal Homefront has the same window with its own art and text (user request,
-- 2026-12-28; "/uui homefront"). With both addons absent one window presents the
-- two side by side (G.BOTH, user request, 2026-12-28; "/uui warfront both").
-- Against spam, all share that one count (user request, 2026-12-28).
--
-- The settings windows carry the same art in their header while
-- Warfront is not installed or is disabled (user requests, 2026-12-20,
-- 2026-12-28): G.BuildBanner here for modules/gamesettings.lua (under its
-- title, a card each, and also while Homefront is missing),
-- mobile/settingswindow.lua draws the touch cards (left of the close button).
-- "/uui warfront settings" forces it.
--
-- Both clients. This file decides and draws the desktop window;
-- mobile/warfrontpromo.lua sets G.BuildMobile. The update and like windows
-- (modules/updatepopup.lua, modules/supportpopup.lua) are built with its pieces:
-- G.DesktopFrame, G.Notice. The art is unrealUI's own copy
-- (tools/make_warfront_promo_art.py): Warfront is absent by definition.

if not UnrealUI then return end
local U = UnrealUI
local M = U.media

local G = U.RegisterModule("warfrontpromo")

G.NAME = "UnrealUIWarfrontPromo"
G.URL = "https://emberveil.org/wiki/addons/unreal-warfront"
G.HOMEFRONT_URL = "https://emberveil.org/wiki/addons/unreal-homefront"
-- After the like reminders, which show at 6 seconds.
G.DELAY = 10
-- Logins from one showing to the next, and the seconds under which a new load
-- is the same session.
G.EVERY = 5
G.SAME_SESSION = 1800
local PATH = "Interface\\AddOns\\unrealUI\\media\\Textures\\Warfront\\"
G.LOGO = PATH .. "warfront-logo"
G.TITLE = PATH .. "warfront-title"
G.CARD_RIM = PATH .. "card-rim"
G.ICON_UPDATE, G.ICON_LIKE = PATH .. "icon-update", PATH .. "icon-like"
-- The title's ink on its 512x128 canvas (printed by the art tool).
G.TITLE_WIDTH, G.TITLE_HEIGHT = 469, 107
-- One window each, and one settings card (`card` its text, `shine` the white
-- title, `tint` its hover colour). `key` names its window, `titleWidth` and
-- `titleHeight` the title's ink on its 512x128 canvas. The window says
-- `hook`, then `points` (an icon, then the keys of its sentence).
G.WARFRONT = {
  key = "warfront", folder = "unrealWarfront", name = G.NAME, url = G.URL,
  logo = G.LOGO, title = G.TITLE,
  titleWidth = G.TITLE_WIDTH, titleHeight = G.TITLE_HEIGHT,
  button = "WARFRONT_PROMO_BUTTON",
  card = "WARFRONT_PROMO_CARD", shine = PATH .. "warfront-shine",
  tint = { 0.69, 0.17, 0.13 },
  hook = { "WARFRONT_PROMO_GUILD", "WARFRONT_PROMO_FACTION" },
  points = {
    { PATH .. "icon-conquest", "WARFRONT_PROMO_CONQUER", "WARFRONT_PROMO_MARCH" },
    { PATH .. "icon-ranking", "WARFRONT_PROMO_RANK" },
  },
}
-- Wording validated by the user, 2026-12-28.
G.HOMEFRONT = {
  key = "homefront", folder = "unrealHomefront",
  name = "UnrealUIHomefrontPromo", url = G.HOMEFRONT_URL,
  logo = PATH .. "homefront-emblem", title = PATH .. "homefront-title",
  titleWidth = 512, titleHeight = 106,
  button = "HOMEFRONT_PROMO_BUTTON",
  card = "HOMEFRONT_PROMO_CARD", shine = PATH .. "homefront-shine",
  tint = { 0.55, 0.23, 0.69 },
  hook = { "HOMEFRONT_PROMO_STRIKE", "HOMEFRONT_PROMO_OWN" },
  points = {
    { PATH .. "icon-wealth", "HOMEFRONT_PROMO_GATHER", "HOMEFRONT_PROMO_OFFLINE" },
    { PATH .. "icon-ranking", "HOMEFRONT_PROMO_RANK" },
  },
}
G.PROMOS = { G.WARFRONT, G.HOMEFRONT }
-- `promos`: the addons a window presents, a column each.
G.WARFRONT.promos = { G.WARFRONT }
G.HOMEFRONT.promos = { G.HOMEFRONT }
G.BOTH = { key = "both", name = "UnrealUIAddonsPromo", promos = G.PROMOS }

-- The desktop window (shared/design-interface.md): the icons' middle on one
-- line at 52, every text from 92. Heights: a band of 88, 16, two hook lines of
-- 20, 16, two points of 52, 22, the button of 34, 8, the note of 12, 12.
-- `width` is a column's; `pair` replaces fields when there are two.
local desk = {
  width = 440, height = 352,
  band = 88,
  metalInset = 8, flatInset = 1,  -- the band inside the window's border
  emblem = 56, emblemX = 24, emblemY = -20,
  textX = 92, textRight = 16,
  titleY = -24, titleHeight = 48,
  hookY = -114, hookStep = 20,    -- the first line's middle
  pointY = -160, pointStep = 52,
  icon = 36, iconX = 34,
  buttonWidth = 240, buttonHeight = 34, buttonBottom = 32,
  arrowRight = 14,
  noteY = 18,                     -- its middle, from the bottom
  hookColor = { 1, 1, 1 },
  pair = { width = 424 },
}

-- Not installed, or switched off (user request, 2026-12-28); Warfront unless
-- another folder is named. False when the client cannot tell
-- (modules/addonlist.lua).
function G.Missing(folder)
  folder = folder or "unrealWarfront"
  local installed = U.addonList.Installed(folder)
  if installed == nil then return false end
  return not installed or U.addonList.Disabled(folder)
end

local function Shown(name)
  local frame = U.G(name)
  if not frame or type(frame.IsShown) ~= "function" then return false end
  local ok, shown = pcall(frame.IsShown, frame)
  return ok and shown and shown ~= 0 and true or false
end

-- A like reminder of any Unreal addon is on screen: each one registers in
-- UnrealSupportPopups when it shows.
function G.LikeOpen()
  local likes = U.G("UnrealSupportPopups")
  if type(likes) ~= "table" then return false end
  local i
  for i = 1, table.getn(likes) do
    local ok, shown = pcall(likes[i].IsShown, likes[i])
    if ok and shown and shown ~= 0 then return true end
  end
  return false
end

function G.OtherPopup()
  local i
  for i = 1, 4 do
    if Shown("StaticPopup" .. i) then return true end
  end
  if Shown("TouchTutorialFrame") or Shown("GameMenuFrame") then return true end
  local special = U.G("UISpecialFrames")
  if type(special) == "table" then
    for i = 1, table.getn(special) do
      if Shown(special[i]) then return true end
    end
  end
  local combat = U.G("UnitAffectingCombat")
  if type(combat) == "function" then
    local ok, value = pcall(combat, "player")
    if ok and value and value ~= 0 then return true end
  end
  return false
end

function G.Open(url)
  local launch = U.G("LaunchURL")
  if type(launch) ~= "function" then return end
  local ok, err = pcall(launch, url)
  if not ok then U.Error("warfrontpromo: " .. tostring(err)) end
end

function G.CardShown(promo)
  return G.bannerForced or G.Missing(promo.folder)
end

-- A card each, so either addon missing shows the banner (user request,
-- 2026-12-28).
function G.BannerShown()
  return G.CardShown(G.WARFRONT) or G.CardShown(G.HOMEFRONT)
end

local function Art(owner, texture, width, height, layer)
  local art = owner:CreateTexture(nil, layer or "ARTWORK")
  art:SetTexture(texture)
  art:SetWidth(width)
  art:SetHeight(height)
  return art
end

local function Title(owner, width, height, promo)
  local title = Art(owner, promo.title, width, height)
  title:SetTexCoord(0, promo.titleWidth / 512, 0, promo.titleHeight / 128)
  return title
end

-- G.CloseButton and G.Button: also modules/updatepopup.lua.
function G.CloseButton(frame, modernWow, onClick)
  local close
  if modernWow and U.CreateRedCloseButton then
    close = U.CreateRedCloseButton(frame, { size = 20, onClick = onClick })
  end
  if not close then
    close = U.CreateButton(frame, { text = "X", width = 20, height = 20,
                                    onClick = onClick })
  end
  close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -8)
  return close
end

-- A button saying `text`. `red`: the game settings face, with our own white text,
-- since that face repaints button.label gold (as modules/supportpopup.lua).
function G.Button(parent, name, width, height, red, template, onClick, text)
  local button = U.CreateButton(parent, {
    name = name, text = "", width = width, height = height,
  })
  if red then U.StyleGameSettingsWidgets({ button }, true) end
  if button.label then
    button.label:SetText("")
    button.label:Hide()
    button.label = nil
  end
  local label = button:CreateFontString(nil, "OVERLAY", template)
  label:SetPoint("CENTER", button, "CENTER", 0, 0)
  label:SetTextColor(1, 1, 1)
  label:SetText(text)
  button.uuiText = label
  button:SetScript("OnClick", onClick)
  return button
end

-- ---------------------------------------------------------------------------
-- The settings cards: one per addon, side by side under the window title, the
-- whole card opening its download page (user requests, 2026-12-28: cards, an
-- arrow, the companion web page's light and motion, a hover in the addon's own
-- colour). The face is the settings window's grey button.
--
-- Client facts behind the drawing: a texture fades by its vertex colour's
-- alpha, not by SetAlpha (rendering.texture_setalpha_darkens_not_translucent);
-- there is no mask texture, so the light crossing a name is a row of fixed
-- strips of a white copy of it, only their alpha moving.
-- ---------------------------------------------------------------------------
local card = {
  width = 174, height = 36, gap = 8,
  emblem = 24, emblemX = 12,
  textX = 44,                    -- both lines
  wordY = -7, wordHeight = 11,   -- the title's second line alone
  wordTop = 41, wordBottom = 102, -- that line on the 512x128 title canvas
  labelY = -25,
  labelColor = { 0.886, 0.847, 0.769 },
  -- The drawn glyph of M.modernWow.settingStepperIcon's `next` cell, texels.
  arrow = { 475, 496, 183, 216 },
  arrowHeight = 16, arrowRight = 12, arrowSlide = 3,
  tintInset = 3, tintWidth = 0.85, tintAlpha = 0.62,
  rimColor = { 1.00, 0.77, 0.29 },
  strips = 12,
  band = 0.3,                    -- half width of the light, share of the name
  shineAlpha = 0.95,
  -- Seconds: the web page's own timings.
  hoverTime = 0.18, hoverShine = 0.7,
  idleShine = 0.93, idleEvery = 5.5, idleFirst = 0.5, idleStep = 0.2,
  enterTime = 0.28, enterStep = 0.08, enterRise = 6,
}
local CARDS_ID = "warfrontpromo.cards"
local IDLE_POLL = 0.1

local function Ease(t)
  return t * t * (3 - 2 * t)
end

-- Light on the name at `x` (0 to 1) when it is centred on `centre`.
local function Light(x, centre)
  local away = x - centre
  if away < 0 then away = -away end
  if away >= card.band then return 0 end
  return card.shineAlpha * (1 - away / card.band)
end

local function Fade(texture, r, g, b, left, right)
  local gradient = texture.SetGradientAlpha
  if gradient then
    pcall(gradient, texture, "HORIZONTAL", r, g, b, left, r, g, b, right)
  else
    pcall(texture.SetVertexColor, texture, r, g, b, (left + right) / 2)
  end
end

local function HideShine(c)
  c.shineAt = nil
  if not c.lit then return end
  c.lit = false
  local i
  for i = 1, card.strips do c.strips[i]:Hide() end
end

-- The strips over a title drawn at `x`, `y`, `width`, `height` with the rows
-- `top` to `bottom` of its canvas; `place` anchors each one.
local function BuildShine(c, owner, promo, x, y, width, height, top, bottom,
                          place)
  c.strips = {}
  local step = width / card.strips
  local share = promo.titleWidth / 512 / card.strips
  local i
  for i = 1, card.strips do
    local strip = Art(owner, promo.shine, step, height)
    strip:SetTexCoord((i - 1) * share, i * share, top, bottom)
    strip:Hide()
    place(strip, "TOPLEFT", x + (i - 1) * step, y)
    c.strips[i] = strip
  end
end

-- `t` from 0 (light left of the name) to 1 (right of it).
local function DrawShine(c, t)
  local centre = 2 * Ease(t) - 0.5
  c.lit = true
  local i
  for i = 1, card.strips do
    local strip = c.strips[i]
    local left = Light((i - 1) / card.strips, centre)
    local right = Light(i / card.strips, centre)
    if left > 0 or right > 0 then
      Fade(strip, 1, 1, 0.94, left, right)
      strip:Show()
    else
      strip:Hide()
    end
  end
end

-- The light's own time: at `nextShine`, then regularly. True while it moves.
local function StepShine(c, now)
  if not c.shineAt and now >= c.nextShine then
    c.shineAt, c.shineTime = now, card.idleShine
    c.nextShine = now + card.idleEvery
  end
  if not c.shineAt then return false end
  local t = (now - c.shineAt) / c.shineTime
  if t >= 1 then
    HideShine(c)
    return false
  end
  DrawShine(c, t)
  return true
end

-- `c.mix` on its way to 1 while `c.over`, else to 0. Returns whether it changed
-- and whether it has further to go.
local function StepMix(c, elapsed)
  local target = c.over and 1 or 0
  if c.mix == target then return false, false end
  local step = elapsed / card.hoverTime
  if c.mix < target then
    c.mix = math.min(target, c.mix + step)
  else
    c.mix = math.max(target, c.mix - step)
  end
  return true, c.mix ~= target
end

-- Runs `step(now, elapsed)` every frame while it answers true, else as a slow
-- poll for the next light, and not at all once `frame` is off screen. Returns
-- the function that starts it, or wakes it from the poll.
local function Runner(id, frame, step)
  local last, interval, Tick
  local function Run(every)
    if interval == every and U.IsUpdateRegistered(id) then return end
    interval = every
    U.RegisterUpdate(id, every, Tick)
  end
  Tick = function()
    if not frame:IsVisible() then
      U.UnregisterUpdate(id)
      interval = nil
      return
    end
    local now = GetTime()
    -- The poll's own wait is not time spent moving.
    local elapsed = interval == 0 and last and now - last or 0
    last = now
    Run(step(now, elapsed) and 0 or IDLE_POLL)
  end
  return function()
    if interval ~= 0 then last = GetTime() end
    Run(0)
  end
end

-- `unit`: the size of a layout unit.
local function Arrow(owner, layer, unit)
  local cell, sheet = card.arrow, M.modernWow.settingStepperIcon.sheet
  local arrow = owner:CreateTexture(nil, layer)
  arrow:SetTexture(M.modernWow.settingStepperIcon.texture)
  arrow:SetTexCoord(cell[1] / sheet, cell[2] / sheet, cell[3] / sheet,
                    cell[4] / sheet)
  local height = card.arrowHeight * (unit or 1)
  arrow:SetWidth(height * (cell[2] - cell[1]) / (cell[4] - cell[3]))
  arrow:SetHeight(height)
  return arrow
end
G.Arrow = Arrow

-- The hover light: the addon's colour from the left, and the gold rim.
local function DrawHover(c)
  if c.mixDrawn == c.mix then return end
  c.mixDrawn = c.mix
  local i
  if c.mix <= 0 then
    c.tint:Hide()
    for i = 1, table.getn(c.rim) do c.rim[i]:Hide() end
    return
  end
  local mix = Ease(c.mix)
  local tint, rim = c.promo.tint, card.rimColor
  Fade(c.tint, tint[1], tint[2], tint[3], card.tintAlpha * mix, 0)
  c.tint:Show()
  for i = 1, table.getn(c.rim) do
    pcall(c.rim[i].SetVertexColor, c.rim[i], rim[1], rim[2], rim[3], mix)
    c.rim[i]:Show()
  end
end

-- The content: one unit down while pressed, the arrow ahead while hovered.
local function PlaceContent(c)
  local slide = card.arrowSlide * Ease(c.mix)
  local drop = c.pressed and -1 or 0
  if c.dropDrawn ~= drop then
    c.dropDrawn = drop
    c.slideDrawn = nil
    local i
    for i = 1, table.getn(c.items) do
      local item = c.items[i]
      item[1]:ClearAllPoints()
      item[1]:SetPoint(item[2], c.button, "TOPLEFT", item[3], item[4] + drop)
    end
  end
  if c.slideDrawn ~= slide then
    c.slideDrawn = slide
    c.arrow:ClearAllPoints()
    c.arrow:SetPoint("TOPRIGHT", c.button, "TOPLEFT",
                     card.width - card.arrowRight + slide,
                     (card.arrowHeight - card.height) / 2 + drop)
  end
end

local function PlaceCard(c, rise)
  if c.riseDrawn == rise then return end
  c.riseDrawn = rise
  c.button:ClearAllPoints()
  c.button:SetPoint("TOPLEFT", c.banner, "TOPLEFT", c.x, -rise)
end

local function Press(c, pressed)
  if c.pressed == pressed then return end
  c.pressed = pressed
  if type(U.PressGameSettingsSilverFace) == "function" then
    U.PressGameSettingsSilverFace(c.face, pressed)
  end
  PlaceContent(c)
end

-- One card, one frame. True while it still moves.
local function StepCard(c, now, elapsed)
  local moving = false
  if c.enterAt then
    local t = (now - c.enterAt) / card.enterTime
    if t >= 1 then
      c.enterAt = nil
      c.button:SetAlpha(1)
      PlaceCard(c, 0)
    else
      moving = true
      if t < 0 then t = 0 end
      local out = (1 - t) * (1 - t)
      c.button:SetAlpha(1 - out)
      PlaceCard(c, card.enterRise * out)
    end
  end

  local changed, further = StepMix(c, elapsed)
  if changed then
    if further then moving = true end
    DrawHover(c)
    PlaceContent(c)
  end

  -- Hovered, the name is lit once by the hover itself.
  if c.over then c.nextShine = now + card.idleEvery end
  return StepShine(c, now) or moving
end

local function BuildCard(banner, promo, name, x)
  local c = { promo = promo, banner = banner, x = x, mix = 0, nextShine = 0,
              pressed = false,
              items = {}, rim = {} }
  local button = CreateFrame("Button", name, banner)
  button:SetWidth(card.width)
  button:SetHeight(card.height)
  button:EnableMouse(true)
  c.button = button

  local function Item(region, point, left, y)
    table.insert(c.items, { region, point, left, y })
    return region
  end

  -- One layer, drawn in creation order: face, colour, rim, content, light.
  if type(U.GameSettingsSilverFace) == "function" then
    c.face = U.GameSettingsSilverFace(button)
    c.rim = U.GameSettingsSilverFace(button, G.CARD_RIM) or c.rim
  end
  local i
  for i = 1, table.getn(c.rim) do c.rim[i]:Hide() end
  c.tint = Art(button, M.texture.plain,
               (card.width - 2 * card.tintInset) * card.tintWidth,
               card.height - 2 * card.tintInset)
  c.tint:SetPoint("TOPLEFT", button, "TOPLEFT", card.tintInset, -card.tintInset)
  c.tint:Hide()

  Item(Art(button, promo.logo, card.emblem, card.emblem), "TOPLEFT",
       card.emblemX, (card.emblem - card.height) / 2)

  -- The title without its "UNREAL" line, too small to read here.
  local top, bottom = card.wordTop / 128, card.wordBottom / 128
  local wordWidth = card.wordHeight * promo.titleWidth /
                    (card.wordBottom - card.wordTop)
  local word = Art(button, promo.title, wordWidth, card.wordHeight)
  word:SetTexCoord(0, promo.titleWidth / 512, top, bottom)
  Item(word, "TOPLEFT", card.textX, card.wordY)
  BuildShine(c, button, promo, card.textX, card.wordY, wordWidth,
             card.wordHeight, top, bottom, Item)

  local label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  label:SetJustifyH("LEFT")
  label:SetTextColor(card.labelColor[1], card.labelColor[2], card.labelColor[3])
  label:SetText(U.L(promo.card))
  button.uuiText = Item(label, "LEFT", card.textX, card.labelY)

  c.arrow = Arrow(button, "ARTWORK")
  PlaceContent(c)
  PlaceCard(c, 0)
  return c
end

-- The pieces of the touch settings window's cards (mobile/settingswindow.lua),
-- which lays them out itself and again for each scale.

-- The name alone, a title's second line: its texture coordinates and its width
-- for a height of 1.
function G.WordCoords(promo)
  return 0, promo.titleWidth / 512, card.wordTop / 128, card.wordBottom / 128,
         promo.titleWidth / (card.wordBottom - card.wordTop)
end

function G.PaintTint(texture, promo, alpha)
  texture:SetTexture(M.texture.plain)
  Fade(texture, promo.tint[1], promo.tint[2], promo.tint[3], alpha, 0)
end

-- `c.strips`, left to right, for the caller to size and place over the name.
function G.BuildWordShine(c, owner, promo)
  BuildShine(c, owner, promo, 0, 0, 1, 1, card.wordTop / 128,
             card.wordBottom / 128, function() end)
end

-- Lights the names of `cards` (those `present`) in turn while `frame` is on
-- screen. Returns the function to call whenever it is drawn.
function G.Lights(id, frame, cards)
  local Wake = Runner(id, frame, function(now)
    local moving = false
    local i
    for i = 1, table.getn(cards) do
      if cards[i].present and StepShine(cards[i], now) then moving = true end
    end
    return moving
  end)
  return function()
    if U.IsUpdateRegistered(id) then return end
    local i
    for i = 1, table.getn(cards) do
      HideShine(cards[i])
      cards[i].nextShine = GetTime() + card.idleFirst + (i - 1) * card.idleStep
    end
    Wake()
  end
end

-- Warfront's and Homefront's cards. The caller places `frame` and raises it,
-- `button` and `homeButton` (a level change does not carry to children on this
-- client), then calls `refresh` each time the window opens.
function G.BuildBanner(parent)
  local frame = CreateFrame("Frame", G.NAME .. "Banner", parent)
  frame:SetWidth(2 * card.width + card.gap)
  frame:SetHeight(card.height)
  local war = BuildCard(frame, G.WARFRONT, G.NAME .. "BannerButton", 0)
  local home = BuildCard(frame, G.HOMEFRONT, G.NAME .. "BannerHomefrontButton",
                         card.width + card.gap)
  local cards = { war, home }
  local Wake = Runner(CARDS_ID, frame, function(now, elapsed)
    local moving = false
    local i
    for i = 1, 2 do
      if cards[i].present and StepCard(cards[i], now, elapsed) then
        moving = true
      end
    end
    return moving
  end)

  local function Hook(c)
    c.button:SetScript("OnEnter", function()
      c.over = true
      HideShine(c)
      c.shineAt, c.shineTime = GetTime(), card.hoverShine
      Wake()
    end)
    c.button:SetScript("OnLeave", function()
      c.over = false
      Press(c, false)
      Wake()
    end)
    c.button:SetScript("OnMouseDown", function() Press(c, true) end)
    c.button:SetScript("OnMouseUp", function() Press(c, false) end)
    c.button:SetScript("OnClick", function() G.Open(c.promo.url) end)
  end
  Hook(war)
  Hook(home)

  -- No card for an addon that is there and on; the other keeps its place.
  local function refresh()
    local opening = not U.IsUpdateRegistered(CARDS_ID)
    local now, i = GetTime(), nil
    for i = 1, 2 do
      local c = cards[i]
      c.present = G.CardShown(c.promo)
      if not c.present then
        c.button:Hide()
      elseif opening then
        -- Closing the window may skip OnLeave and OnMouseUp.
        c.over, c.mix = false, 0
        Press(c, false)
        HideShine(c)
        DrawHover(c)
        PlaceContent(c)
        c.enterAt = now + (i - 1) * card.enterStep
        c.nextShine = now + card.idleFirst + (i - 1) * card.idleStep
        c.button:SetAlpha(0)
      end
      if c.present then c.button:Show() end
    end
    if opening then Wake() end
  end
  return { frame = frame, button = war.button, homeButton = home.button,
           refresh = refresh }
end

-- `text` on lines no wider than `width`, broken between words: the client's own
-- wrapping cuts a word in two. `label` has no width yet, which would clamp
-- what it measures (widgets.fontstring_stringwidth_clamped_by_setwidth).
local function SetWrapped(label, text, width)
  local done, line, from = "", "", 1
  while true do
    local space = string.find(text, " ", from, true)
    local word = string.sub(text, from, (space or string.len(text) + 1) - 1)
    local longer = line == "" and word or line .. " " .. word
    label:SetText(longer)
    local measured = tonumber(label:GetStringWidth()) or 0
    -- A lone "!" (French) stays with its word.
    if measured > width and line ~= "" and string.len(word) > 1 then
      done, line = done .. line .. "\n", word
    else
      line = longer
    end
    if not space then break end
    from = space + 1
  end
  label:SetText(done .. line)
end

-- A copy of `page` with the fields of `over`.
function G.Extend(page, over)
  local new, key, value = {}, nil, nil
  for key, value in pairs(page) do new[key] = value end
  for key, value in pairs(over) do new[key] = value end
  return new
end

-- The page of a window of `window.promos`: `page`, with its `pair` fields when
-- it has two columns; then the window's whole width.
function G.Page(window, page)
  local count = table.getn(window.promos)
  if count > 1 then page = G.Extend(page, page.pair) end
  return page, count * page.width
end

-- A window's top: the band, whose colour G.Tint sets, and the line under it.
local function Header(frame, page, kit, x, left, right)
  local k, inset = kit.unit, kit.inset
  local inside = page.width * k - left - right
  local band = Art(frame, M.texture.plain, inside * card.tintWidth,
                   page.band * k - inset, kit.layer)
  band:SetPoint("TOPLEFT", frame, "TOPLEFT", x + left, -inset)
  local rule = Art(frame, M.texture.plain, inside, 1, kit.layer)
  Fade(rule, card.rimColor[1], card.rimColor[2], card.rimColor[3], 0.6, 0.15)
  rule:SetPoint("TOPLEFT", frame, "TOPLEFT", x + left, -page.band * k)
  return band
end

local function Tint(band, tint)
  Fade(band, tint[1], tint[2], tint[3], card.tintAlpha, 0)
end

-- What a column shows above its button: the addon's name on its own colour,
-- then what awaits the player (user request, 2026-12-28: the settings cards'
-- rules on these windows). `page`: a layout as `desk`, in units of `kit.unit`.
-- `kit.inset`: the window's border, screen units. `kit.layer`: the colour's,
-- under that border. `kit.Text(role)`: a new label for a "hook" or a "point";
-- `kit.Fit` sets a hook in the room it has. `x`, `left`, `right`: the column's
-- place and what its sides leave to the border. Returns the light's state, for
-- G.Animate.
local function Content(frame, promo, page, kit, x, left, right)
  local k = kit.unit
  local function Place(region, point, regionX, y)
    region:SetPoint(point, frame, "TOPLEFT", x + regionX, y)
  end

  Tint(Header(frame, page, kit, x, left, right), promo.tint)
  Place(Art(frame, promo.logo, page.emblem * k, page.emblem * k), "TOPLEFT",
        page.emblemX * k, page.emblemY * k)
  local textX = page.textX * k
  local titleY, titleHeight = page.titleY * k, page.titleHeight * k
  local titleWidth = titleHeight * promo.titleWidth / promo.titleHeight
  Place(Title(frame, titleWidth, titleHeight, promo), "TOPLEFT", textX, titleY)
  local c = { mix = 0, nextShine = 0 }
  BuildShine(c, frame, promo, textX, titleY, titleWidth, titleHeight, 0,
             promo.titleHeight / 128, Place)

  local room = (page.width - page.textX - page.textRight) * k
  local i, j
  for i = 1, table.getn(promo.hook) do
    local line = kit.Text("hook")
    kit.Fit(line, U.L(promo.hook[i]), room)
    Place(line, "LEFT", textX, (page.hookY - (i - 1) * page.hookStep) * k)
  end
  for i = 1, table.getn(promo.points) do
    local point = promo.points[i]
    local middle = (page.pointY - (i - 0.5) * page.pointStep) * k
    local side = page.icon * k
    local icon = Art(frame, point[1], side, side)
    Place(icon, "LEFT", page.iconX * k, middle)
    local text = U.L(point[2])
    for j = 3, table.getn(point) do text = text .. " " .. U.L(point[j]) end
    local label = kit.Text("point")
    SetWrapped(label, text, room)
    Place(label, "LEFT", textX, middle)
  end
  return c
end

-- Every column of `window`, with `kit.Button(promo, c, middle)` for the button
-- under each, `middle` its centre from the window's left. Returns the columns.
function G.Content(frame, window, page, kit)
  local width = page.width * kit.unit
  local count = table.getn(window.promos)
  local columns = {}
  local i
  for i = 1, count do
    local promo = window.promos[i]
    local x = (i - 1) * width
    if i > 1 then
      local line = Art(frame, M.texture.plain, 1,
                       page.height * kit.unit - 2 * kit.inset, kit.layer)
      line:SetVertexColor(card.rimColor[1], card.rimColor[2], card.rimColor[3],
                          0.25)
      line:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -kit.inset)
    end
    local c = Content(frame, promo, page, kit, x, i == 1 and kit.inset or 1,
                      i == count and kit.inset or 0)
    kit.Button(promo, c, x + width / 2)
    columns[i] = c
  end
  return columns
end

-- Starts the light on each name when the window shows (G.Show). A column's
-- `moved`, optional, follows its `mix`. Returns the function that wakes it for
-- a change of `over`.
function G.Animate(frame, window, columns)
  local count = table.getn(columns)
  local Wake = Runner("warfrontpromo.window." .. window.key, frame,
                      function(now, elapsed)
    local moving = false
    local i
    for i = 1, count do
      local c = columns[i]
      local changed, further = StepMix(c, elapsed)
      if changed and c.moved then c.moved() end
      if StepShine(c, now) or further then moving = true end
    end
    return moving
  end)
  frame.uuiOpened = function()
    local i
    for i = 1, count do
      local c = columns[i]
      c.over, c.mix = false, 0
      if c.moved then c.moved() end
      HideShine(c)
      c.nextShine = GetTime() + card.idleFirst + (i - 1) * card.idleStep
    end
    Wake()
  end
  return Wake
end

-- A button's page. With two columns the window stays, for the other addon.
function G.Follow(frame, window, promo)
  G.Open(promo.url)
  if table.getn(window.promos) == 1 then frame:Hide() end
end

-- The addon a window speaks of, by the word its name ends with, the same in every
-- language: its emblem and its colour. Another addon has neither.
local GOLD = { 0.55, 0.36, 0.10 }
G.MARKS = {
  { "Warfront", G.WARFRONT.logo, G.WARFRONT.tint },
  { "Homefront", G.HOMEFRONT.logo, G.HOMEFRONT.tint },
  { "Quest", "Interface\\AddOns\\unrealQuest\\media\\Textures\\Settings\\uQ_logo",
    GOLD },
  { "Map", "Interface\\AddOns\\unrealMap\\Media\\Textures\\UI\\uM_logo", GOLD },
  { "UI", M.texture.addonLogo, GOLD },
}

-- What an update or like window shows above its buttons: the header with the
-- addon's emblem, its name and a line; then `icon` and the texts beside it.
-- `page` and `kit` as for the windows above; `kit.Text(role)`: "title", "text",
-- "strong" or "gold". Returns the header's `title` and `subtitle` and `Line(role,
-- y)`, a text at that middle: each has SetText, which breaks its own lines.
function G.Notice(frame, page, kit, icon)
  local k = kit.unit
  local band = Header(frame, page, kit, 0, kit.inset, kit.inset)
  local emblem = Art(frame, nil, page.emblem * k, page.emblem * k)
  emblem:SetPoint("TOPLEFT", frame, "TOPLEFT", page.emblemX * k, page.emblemY * k)
  local picture = Art(frame, icon, page.icon * k, page.icon * k)
  picture:SetPoint("LEFT", frame, "TOPLEFT", page.iconX * k, page.rowY * k)

  local room = (page.width - page.textX - page.textRight) * k
  local function Line(role, y)
    local label = kit.Text(role)
    label:SetPoint("LEFT", frame, "TOPLEFT", page.textX * k, y * k)
    return {
      label = label,
      SetText = function(_, text) SetWrapped(label, text, room) end,
    }
  end

  local title = Line("title", page.titleY)
  title.SetText = function(_, text)
    title.label:SetText(text)
    local plain = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
    plain = string.gsub(plain, "|r", "")
    local logo, tint, i = nil, GOLD, nil
    for i = 1, table.getn(G.MARKS) do
      local mark = G.MARKS[i]
      if string.sub(plain, -string.len(mark[1])) == mark[1] then
        logo, tint = mark[2], mark[3]
        break
      end
    end
    Tint(band, tint)
    if logo then
      emblem:SetTexture(logo)
      emblem:Show()
    else
      emblem:Hide()
    end
  end
  return { title = title, subtitle = Line("text", page.subtitleY), Line = Line }
end

-- The desktop layout of G.Notice, 368 or more wide: a band of 88, 16, a row of
-- 52, then what each window adds.
G.NOTICE = G.Extend(desk, {
  titleY = -38, subtitleY = -60,
  rowY = -130, lineStep = 18,
  buttonHeight = 34, buttonBottom = 16,
})

function G.NoticeKit(frame, inset)
  return {
    unit = 1, inset = inset,
    Text = function(role)
      local label = frame:CreateFontString(nil, "OVERLAY",
        role == "title" and "GameFontNormalLarge" or
        role == "gold" and "GameFontNormal" or "GameFontHighlight")
      label:SetJustifyH("LEFT")
      if role == "text" then
        label:SetTextColor(card.labelColor[1], card.labelColor[2],
                           card.labelColor[3])
      end
      return label
    end,
  }
end

-- An empty window in the middle of the screen, in the theme's frame. Returns it,
-- whether it is Modern WoW's, and the width of its border.
function G.DesktopFrame(name, width, page)
  local modernWow = type(U.GetActiveThemeStyle) == "function" and
                    U.GetActiveThemeStyle() == "modern-wow" and
                    type(U.ModernWowMetalFrame) == "function" and
                    type(U.StyleGameSettingsWidgets) == "function"

  local frame = U.CreatePanel(UIParent, {
    name = name, width = width, height = page.height,
  })
  frame:Hide()
  frame:SetFrameStrata("DIALOG")
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  frame:EnableMouse(true)
  local inset = page.flatInset
  if modernWow and U.ModernWowMetalFrame(frame, width, page.height, true) then
    U.SetBackdropShown(frame, false)
    inset = page.metalInset
  end
  return frame, modernWow, inset
end

function G.BuildDesktop(window)
  local page, width = G.Page(window, desk)
  local frame, modernWow, inset = G.DesktopFrame(window.name, width, page)

  local Wake
  -- The one button of a column, which says where it leads.
  local function Button(promo, c, middle)
    local button = G.Button(frame, window.name .. promo.key, page.buttonWidth,
                            page.buttonHeight, modernWow, "GameFontNormal",
                            function() G.Follow(frame, window, promo) end,
                            U.L(promo.button))
    button:SetPoint("BOTTOM", frame, "BOTTOMLEFT", middle, page.buttonBottom)
    local arrow = Arrow(button, "OVERLAY")
    c.moved = function()
      arrow:ClearAllPoints()
      arrow:SetPoint("RIGHT", button, "RIGHT",
                     card.arrowSlide * Ease(c.mix) - page.arrowRight, 0)
    end
    local function Hover(over)
      c.over = over
      Wake()
    end
    U.PostHookScript(button, "OnEnter", function() Hover(true) end)
    U.PostHookScript(button, "OnLeave", function() Hover(false) end)
    local note = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    note:SetText(U.L("PROMO_OPENS_PAGE"))
    note:SetPoint("CENTER", frame, "BOTTOMLEFT", middle, page.noteY)
  end

  Wake = G.Animate(frame, window, G.Content(frame, window, page, {
    unit = 1, inset = inset, Button = Button,
    Text = function(role)
      local hook = role == "hook"
      local label = frame:CreateFontString(nil, "OVERLAY",
                                           hook and "GameFontNormalLarge" or
                                           "GameFontHighlight")
      local color = hook and page.hookColor or card.labelColor
      label:SetJustifyH("LEFT")
      label:SetTextColor(color[1], color[2], color[3])
      return label
    end,
    Fit = function(label, text) label:SetText(text) end,
  }))

  G.CloseButton(frame, modernWow, function() frame:Hide() end)

  -- Escape closes it.
  local special = U.G("UISpecialFrames")
  if type(special) == "table" then table.insert(special, window.name) end
  return frame
end

local function Build(window)
  local build = G.BuildDesktop
  if U.mobile then build = G.BuildMobile end
  if not build then return nil end
  local ok, frame = pcall(build, window)
  if ok then return frame end
  U.Error("warfrontpromo: " .. tostring(frame))
  return nil
end

-- Seconds since the epoch, 0 when the client has no clock.
function G.Now()
  local clock = U.G("time")
  if type(clock) ~= "function" then return 0 end
  local ok, value = pcall(clock)
  return ok and tonumber(value) or 0
end

-- `force` ("/uui warfront", "/uui homefront", "/uui warfront both"): no
-- condition, and the count is left alone. A login showing kept back by another
-- popup stays due for the next one.
function G.Show(force, window)
  window = window or G.WARFRONT
  if not force then
    local i
    for i = 1, table.getn(window.promos) do
      if not G.Missing(window.promos[i].folder) then return end
    end
    if G.OtherPopup() then return end
    if type(U.G("LaunchURL")) ~= "function" then return end
  end
  G.frames = G.frames or {}
  local frame = G.frames[window.key] or Build(window)
  if not frame then return end
  G.frames[window.key] = frame
  local key, other
  for key, other in pairs(G.frames) do
    if other ~= frame then other:Hide() end
  end
  if not force then U.WarfrontPromoShown(G.Now(), G.EVERY) end
  frame:Show()
  if frame.uuiOpened then frame.uuiOpened() end
end

-- The window this load is due, if any: the absent addon's, or the one of both.
-- The load is counted only while one is absent.
function G.Due()
  local window, i
  for i = 1, table.getn(G.PROMOS) do
    if G.Missing(G.PROMOS[i].folder) then
      window = window and G.BOTH or G.PROMOS[i]
    end
  end
  if not window or not U.WarfrontPromoLogin(G.Now(), G.SAME_SESSION) then
    return nil
  end
  return window
end

function G:OnEnable()
  local promo = G.Due()
  if not promo then return end
  local timer = CreateFrame("Frame", nil, UIParent)
  local due
  timer:SetScript("OnUpdate", function()
    local now = GetTime()
    if not due then due = now + G.DELAY end
    if now < due then return end
    if G.LikeOpen() then
      due = now + 0.5
      return
    end
    timer:SetScript("OnUpdate", nil)
    timer:Hide()
    G.Show(false, promo)
  end)
end
