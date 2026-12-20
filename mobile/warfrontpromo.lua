-- unrealUI :: mobile/warfrontpromo.lua
--
-- Mobile client: the Unreal Warfront window of modules/warfrontpromo.lua in the
-- mobile windows' design (bronze frame, dark button, the controller's B on the
-- close button). Being in UISpecialFrames, windowpad.lua drives it.

if not UnrealUIMobile or not UnrealUI then return end

local M = UnrealUIMobile
local U = UnrealUI
local bw = M.bags
local G = U.GetModule("warfrontpromo")
if not bw or not G then return end

-- Reference units (bw.screenHeight is 800).
local page = {
  width = 700, height = 700, textWidth = 640,
  top = 30, logo = 170, titleWidth = 470, gap = 22,
  font = 28,
  buttonWidth = 440, buttonHeight = 76, buttonBottom = 34,
  close = 76,
}

function G.BuildMobile()
  if not bw.built then bw.Build() end
  local k = bw.k

  local frame = CreateFrame("Frame", G.NAME, UIParent)
  frame:Hide()
  frame:SetFrameStrata("DIALOG")
  frame:SetWidth(page.width * k)
  frame:SetHeight(page.height * k)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  frame:EnableMouse(true)
  bw.Frame(frame, bw.unit)

  local previous = G.Header(frame, page.top, page.logo, page.titleWidth, 8, k)
  local i
  for i = 1, table.getn(G.LINES) do
    local spec = G.LINES[i]
    local line = bw.Text(frame, page.font, spec[3] and bw.gold or bw.light, "CENTER")
    line:SetWidth(page.textWidth * k)
    line:SetText(U.L(spec[1]))
    local gap = i == 1 and page.gap or spec[2] * page.gap
    line:SetPoint("TOP", previous, "BOTTOM", 0, -gap * k)
    previous = line
  end

  local button = bw.Button(frame, page.buttonWidth, page.buttonHeight,
                           U.L("WARFRONT_PROMO_BUTTON"), nil, function()
                             G.Download()
                             frame:Hide()
                           end, page.font)
  button:SetPoint("BOTTOM", frame, "BOTTOM", 0, page.buttonBottom * k)

  bw.CloseButton(frame, page.close, function() frame:Hide() end)

  local special = U.G("UISpecialFrames")
  if type(special) == "table" then table.insert(special, G.NAME) end
  return frame
end
