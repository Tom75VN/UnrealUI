-- unrealUI :: mobile/warfrontpromo.lua
--
-- Mobile client: the Unreal Warfront and Homefront windows of
-- modules/warfrontpromo.lua, with its content (G.Content) in the mobile
-- windows' design (bronze frame, dark button, the controller's B on the close
-- button). Being in UISpecialFrames, windowpad.lua drives it.

if not UnrealUIMobile or not UnrealUI then return end

local M = UnrealUIMobile
local U = UnrealUI
local bw = M.bags
local G = U.GetModule("warfrontpromo")
if not bw or not G then return end

-- Reference units (bw.screenHeight is 800), the desktop layout's fields: the
-- icons' middle on one line at 92, every text from 180. Heights: a band of 156,
-- 28, two hook lines of 44, 28, two points of 100, 28, the button of 76, 74.
-- `pair`: with two columns, 1420 of the 1500 the screen has; their icons' middle
-- at 70, their texts from 140: 132, 24, 2 x 40, 24, 2 x 112, 24, 76, 74.
local page = {
  width = 940, height = 678,
  band = 156,
  emblem = 104, emblemX = 40, emblemY = -32,
  textX = 180, textRight = 40,
  titleY = -40, titleHeight = 88,
  hookY = -206, hookStep = 44,
  pointY = -300, pointStep = 100,
  icon = 68, iconX = 58,
  hookFont = 36, font = 28, noteFont = 22,
  buttonWidth = 480, buttonHeight = 76, buttonBottom = 74,
  arrow = 1.9, arrowRight = 28,   -- `arrow`: times the desktop one
  noteY = 46,
  noteColor = { 0.68, 0.64, 0.56 },
  close = 76,
  pair = {
    width = 710, height = 658,
    band = 132,
    emblem = 84, emblemX = 28, emblemY = -26,
    textX = 140, textRight = 24,
    titleY = -32, titleHeight = 72,
    hookY = -176, hookStep = 40,
    pointY = -260, pointStep = 112,
    icon = 60, iconX = 40,
    hookFont = 30,
    buttonWidth = 440,
  },
}

function G.BuildMobile(window)
  if not bw.built then bw.Build() end
  local k = bw.k
  local page, width = G.Page(window, page)

  local frame = CreateFrame("Frame", window.name, UIParent)
  frame:SetFrameStrata("DIALOG")
  frame:SetWidth(width * k)
  frame:SetHeight(page.height * k)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  frame:EnableMouse(true)
  bw.Frame(frame, bw.unit)

  local function Button(promo, c, middle)
    local button = bw.Button(frame, page.buttonWidth, page.buttonHeight,
                             U.L(promo.button), nil,
                             function() G.Follow(frame, window, promo) end,
                             page.font)
    button:SetPoint("BOTTOM", frame, "BOTTOMLEFT", middle, page.buttonBottom * k)
    local arrow = G.Arrow(button, "OVERLAY", page.arrow * k)
    arrow:SetPoint("RIGHT", button, "RIGHT", -page.arrowRight * k, 0)
    local note = bw.Text(frame, page.noteFont, page.noteColor, "CENTER")
    note:SetText(U.L("PROMO_OPENS_PAGE"))
    note:SetPoint("CENTER", frame, "BOTTOMLEFT", middle, page.noteY * k)
  end

  G.Animate(frame, window, G.Content(frame, window, page, {
    unit = k,
    inset = M.frameBorder.FILL_INSET * bw.unit * k,
    layer = "BORDER",             -- over bw.Frame's fill, under its frame
    Button = Button,
    Text = function(role)
      local hook = role == "hook"
      return bw.Text(frame, hook and page.hookFont or page.font, bw.light)
    end,
    Fit = bw.FitText,
  }))
  bw.CloseButton(frame, page.close, function() frame:Hide() end)

  local special = U.G("UISpecialFrames")
  if type(special) == "table" then table.insert(special, window.name) end
  frame:Hide()
  return frame
end
