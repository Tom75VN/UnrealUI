-- unrealUI :: modules/warfrontpromo.lua
--
-- A window presenting Unreal Warfront a few seconds after login (user request,
-- 2026-12-20, wording validated by the user). Shown at a character's first
-- login, then every G.EVERY logins (user request, 2026-12-20; counted in
-- core/config.lua), only while Warfront is not installed and nothing else
-- popped up: while a like reminder (modules/supportpopup.lua,
-- unrealMap, unrealQuest) is up it waits for it to close (user request,
-- 2026-12-20); a client popup, an open window or combat then keeps it for a
-- later login. "/uui warfront" shows it whatever the conditions.
--
-- The settings windows carry the same art and button in their header, left of
-- the close button, while Warfront is not installed (user request,
-- 2026-12-20): G.BuildBanner here for modules/gamesettings.lua,
-- mobile/settingswindow.lua draws the touch one. "/uui warfront settings"
-- forces it.
--
-- Both clients. This file decides and draws the desktop window;
-- mobile/warfrontpromo.lua sets G.BuildMobile. The art is unrealUI's own copy
-- (tools/make_warfront_promo_art.py): Warfront is absent by definition.

if not UnrealUI then return end
local U = UnrealUI
local M = U.media

local G = U.RegisterModule("warfrontpromo")

G.NAME = "UnrealUIWarfrontPromo"
G.URL = "https://emberveil.org/wiki/addons/unreal-warfront"
-- After the like reminders, which show at 6 seconds.
G.DELAY = 10
-- Logins from one showing to the next, and the seconds under which a new load
-- is the same session.
G.EVERY = 5
G.SAME_SESSION = 1800
local PATH = "Interface\\AddOns\\unrealUI\\media\\Textures\\Warfront\\"
G.LOGO = PATH .. "warfront-logo"
G.TITLE = PATH .. "warfront-title"
-- The title's ink on its 512x128 canvas (printed by the art tool).
G.TITLE_WIDTH, G.TITLE_HEIGHT = 469, 107
G.TITLE_COORDS = { 0, 469 / 512, 0, 107 / 128 }
-- The text blocks, top to bottom: locale key, gap above, gold.
G.LINES = {
  { "WARFRONT_PROMO_GUILD", 0 },
  { "WARFRONT_PROMO_FACTION", 0 },
  { "WARFRONT_PROMO_CONQUER", 1 },
  { "WARFRONT_PROMO_MARCH", 0 },
  { "WARFRONT_PROMO_RANK", 1, true },
}

local desk = {
  width = 400,
  height = 380,
  textWidth = 356,
  top = 20,
  logo = 92,
  titleWidth = 300,
  gap = 12,
  buttonWidth = 220,
  buttonHeight = 30,
  buttonBottom = 18,
}

-- The settings header's banner, in the window's own units.
local header = {
  art = 28,
  gap = 4,
  buttonGap = 8,
  buttonWidth = 128,
  buttonHeight = 22,
}

-- nil when the client cannot tell (modules/addonlist.lua).
function G.Installed()
  return U.addonList.Installed("unrealWarfront")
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

function G.Download()
  local launch = U.G("LaunchURL")
  if type(launch) ~= "function" then return end
  local ok, err = pcall(launch, G.URL)
  if not ok then U.Error("warfrontpromo: " .. tostring(err)) end
end

function G.BannerShown()
  return G.bannerForced or G.Installed() == false
end

local function Art(owner, texture, width, height)
  local art = owner:CreateTexture(nil, "ARTWORK")
  art:SetTexture(texture)
  art:SetWidth(width)
  art:SetHeight(height)
  return art
end

local function Title(owner, width, height)
  local title = Art(owner, G.TITLE, width, height)
  title:SetTexCoord(G.TITLE_COORDS[1], G.TITLE_COORDS[2],
                    G.TITLE_COORDS[3], G.TITLE_COORDS[4])
  return title
end

-- Logo, then the two-line title, centred from the top. `unit` scales the
-- layout's units. Returns the title.
function G.Header(frame, top, logoSize, titleWidth, gap, unit)
  local logo = Art(frame, G.LOGO, logoSize * unit, logoSize * unit)
  logo:SetPoint("TOP", frame, "TOP", 0, -top * unit)
  local title = Title(frame, titleWidth * unit,
                      titleWidth * G.TITLE_HEIGHT / G.TITLE_WIDTH * unit)
  title:SetPoint("TOP", logo, "BOTTOM", 0, -gap * unit)
  return title
end

local function CloseButton(frame, modernWow, onClick)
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

-- The download button. `red`: the game settings face, with our own white text,
-- since that face repaints button.label gold (as modules/supportpopup.lua).
local function Button(parent, name, width, height, red, template, onClick)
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
  label:SetText(U.L("WARFRONT_PROMO_BUTTON"))
  button:SetScript("OnClick", onClick)
  return button
end

-- Logo, title and button in one row. The caller places `frame` and raises it
-- and `button` (a level change does not carry to children on this client).
function G.BuildBanner(parent)
  local titleWidth = header.art * G.TITLE_WIDTH / G.TITLE_HEIGHT
  local frame = CreateFrame("Frame", G.NAME .. "Banner", parent)
  frame:SetWidth(header.art + header.gap + titleWidth + header.buttonGap +
                 header.buttonWidth)
  frame:SetHeight(header.art)
  local button = Button(frame, G.NAME .. "BannerButton", header.buttonWidth,
                        header.buttonHeight,
                        type(U.StyleGameSettingsWidgets) == "function",
                        "GameFontNormalSmall", G.Download)
  button:SetPoint("RIGHT", frame, "RIGHT", 0, 0)
  local title = Title(frame, titleWidth, header.art)
  title:SetPoint("RIGHT", button, "LEFT", -header.buttonGap, 0)
  local logo = Art(frame, G.LOGO, header.art, header.art)
  logo:SetPoint("RIGHT", title, "LEFT", -header.gap, 0)
  return { frame = frame, button = button }
end

function G.BuildDesktop()
  local modernWow = type(U.GetActiveThemeStyle) == "function" and
                    U.GetActiveThemeStyle() == "modern-wow" and
                    type(U.ModernWowMetalFrame) == "function" and
                    type(U.StyleGameSettingsWidgets) == "function"

  local frame = U.CreatePanel(UIParent, {
    name = G.NAME,
    width = desk.width,
    height = desk.height,
  })
  frame:Hide()
  frame:SetFrameStrata("DIALOG")
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  frame:EnableMouse(true)
  if modernWow and U.ModernWowMetalFrame(frame, desk.width, desk.height, true) then
    U.SetBackdropShown(frame, false)
  end

  local previous = G.Header(frame, desk.top, desk.logo, desk.titleWidth, 6, 1)
  local i
  for i = 1, table.getn(G.LINES) do
    local spec = G.LINES[i]
    local line = frame:CreateFontString(nil, "OVERLAY",
                                        spec[3] and "GameFontNormal" or "GameFontHighlight")
    line:SetWidth(desk.textWidth)
    line:SetJustifyH("CENTER")
    line:SetText(U.L(spec[1]))
    local gap = i == 1 and desk.gap or spec[2] * desk.gap
    line:SetPoint("TOP", previous, "BOTTOM", 0, -gap)
    previous = line
  end

  local button = Button(frame, G.NAME .. "Download", desk.buttonWidth,
                        desk.buttonHeight, modernWow, "GameFontNormal",
                        function()
                          G.Download()
                          frame:Hide()
                        end)
  button:SetPoint("BOTTOM", frame, "BOTTOM", 0, desk.buttonBottom)

  CloseButton(frame, modernWow, function() frame:Hide() end)

  -- Escape closes it.
  local special = U.G("UISpecialFrames")
  if type(special) == "table" then table.insert(special, G.NAME) end
  return frame
end

local function Build()
  local build = G.BuildDesktop
  if U.mobile then build = G.BuildMobile end
  if not build then return nil end
  local ok, frame = pcall(build)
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

-- `force` ("/uui warfront"): no condition, and the count is left alone. A login
-- showing kept back by another popup stays due for the next one.
function G.Show(force)
  if not force then
    if G.Installed() ~= false or G.OtherPopup() then return end
    if type(U.G("LaunchURL")) ~= "function" then return end
  end
  G.frame = G.frame or Build()
  if not G.frame then return end
  if not force then U.WarfrontPromoShown(G.Now(), G.EVERY) end
  G.frame:Show()
end

function G:OnEnable()
  if G.Installed() ~= false then return end
  if not U.WarfrontPromoLogin(G.Now(), G.SAME_SESSION) then return end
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
    G.Show()
  end)
end
