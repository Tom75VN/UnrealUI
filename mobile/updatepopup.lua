-- unrealUI :: mobile/updatepopup.lua
--
-- Mobile client: the update window of modules/updatepopup.lua in the mobile
-- windows' design, as mobile/warfrontpromo.lua. Being in UISpecialFrames,
-- windowpad.lua drives it.

if not UnrealUIMobile or not UnrealUI then return end

local M = UnrealUIMobile
local U = UnrealUI
local bw = M.bags
local G = U.GetModule("updatepopup")
if not bw or not G then return end

-- Reference units (bw.screenHeight is 800), the desktop layout's fields: the
-- icons' middle on one line at 78, every text from 148. Heights: a band of 132,
-- 24, a row of 80, 24, one or two lines in 68, 24, the button of 76, 34.
local page = {
  width = 760, height = 462,
  band = 132,
  emblem = 84, emblemX = 36, emblemY = -26,
  textX = 148, textRight = 32,
  titleY = -48, subtitleY = -90,
  icon = 68, iconX = 44,
  rowY = -196, lineStep = 40,
  noteY = -294,
  title = 38, font = 28,
  buttonWidth = 300, buttonHeight = 76, buttonBottom = 34,
  close = 76,
}

function G.BuildMobile(name, title)
  if not bw.built then bw.Build() end
  local k = bw.k

  local frame = CreateFrame("Frame", name, UIParent)
  frame:Hide()
  frame:SetFrameStrata("DIALOG")
  frame:SetWidth(page.width * k)
  frame:SetHeight(page.height * k)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  frame:EnableMouse(true)
  bw.Frame(frame, bw.unit)

  G.Fill(frame, page, {
    unit = k,
    inset = M.frameBorder.FILL_INSET * bw.unit * k,
    layer = "BORDER",             -- over bw.Frame's fill, under its frame
    Text = function(role)
      return bw.Text(frame, role == "title" and page.title or page.font,
                     role == "gold" and bw.gold or bw.light)
    end,
  }, title)

  local function Close() frame:Hide() end
  local button = bw.Button(frame, page.buttonWidth, page.buttonHeight,
                           U.L("COMMON_CLOSE"), nil, Close, page.font)
  button:SetPoint("BOTTOM", frame, "BOTTOM", 0, page.buttonBottom * k)
  bw.CloseButton(frame, page.close, Close)

  local special = U.G("UISpecialFrames")
  if type(special) == "table" then table.insert(special, name) end
  return frame
end
