-- unrealUI :: mobile/breathbar.lua
--
-- Mobile client: the breath timer in the mobile HUD bars' art (the XP bar's
-- Modern WoW border and fill, xpbar.lua), with the time left, on its own Edit
-- Mode anchor. The client keeps counting: its MirrorTimer frame stays shown,
-- drawn invisible while it shows breath, and is given back for any other timer
-- (fatigue, feign death keep the client's look).
--
-- Client structure (emulator dump 2026-12-11): MirrorTimer1..3, `timer` and
-- `value` (seconds) fields, MirrorTimer#StatusBar and MirrorTimer#Text.

if not UnrealUIMobile or not UnrealUI then return end

local M = UnrealUIMobile
local U = UnrealUI
local media = U.media

local breath = {
  moverId = "mobilebreathbar",
  width = 300, height = 20,
  y = -150, -- below the top centre, clear of the XP bar
  count = 3,
  parts = { "Text", "Border" },
}
M.breathBar = breath

local names = {}

function breath.Find()
  local i
  for i = 1, breath.count do
    local name = names[i]
    if not name then
      name = "MirrorTimer" .. i
      names[i] = name
    end
    local frame = U.G(name)
    if frame then
      local timer = frame.timer
      if timer == "BREATH" then
        local ok, shown = pcall(frame.IsShown, frame)
        if ok and shown and shown ~= 0 then return frame, name end
      end
    end
  end
  return nil
end

-- The client's frame is made invisible, not hidden or moved: it keeps counting,
-- and a second timer hanging under it stays in place. Its text is hidden too,
-- as a parent's alpha does not reach it (mobile/dialog.lua).
function breath.Conceal(name)
  local concealed = breath.concealed
  if concealed == name then return end
  if concealed then breath.Reveal() end
  breath.concealed = name
  breath.SetNative(name, 0, "Hide")
end

function breath.Reveal()
  local name = breath.concealed
  if not name then return end
  breath.concealed = nil
  breath.SetNative(name, 1, "Show")
end

function breath.SetNative(name, alpha, method)
  local frame = U.G(name)
  if frame then pcall(frame.SetAlpha, frame, alpha) end
  local i
  for i = 1, table.getn(breath.parts) do
    local region = U.G(name .. breath.parts[i])
    if region then pcall(region[method], region) end
  end
end

function breath.Register()
  if breath.anchor then return true end
  if not U.db or type(U.RegisterMover) ~= "function" then return false end
  local anchor = CreateFrame("Frame", "UnrealUIMobileBreathAnchor", UIParent)
  anchor:SetFrameStrata("MEDIUM")
  anchor:SetWidth(breath.width)
  anchor:SetHeight(breath.height)
  anchor:SetPoint("TOP", UIParent, "TOP", 0, breath.y)
  breath.anchor = anchor
  U.RegisterMover(breath.moverId, anchor, {
    label = U.L("MOVER_LABEL_BREATH_BAR"),
    default = { point = "TOP", relativePoint = "TOP", x = 0, y = breath.y },
    inputStrata = "HIGH",
    scalable = true,
    resettable = true,
    resetScale = true,
    alignGroup = "mobilehud",
  })
  return true
end

function breath.Build()
  if breath.frame then return end
  local style = media.modernWow.xpbar
  local frame = CreateFrame("Frame", "UnrealUIMobileBreathBar", breath.anchor)
  frame:SetAllPoints(breath.anchor)
  frame:Hide()

  local bed = frame:CreateTexture(nil, "BACKGROUND")
  bed:SetTexture("Interface\\Buttons\\WHITE8X8")
  local color = style.background
  bed:SetVertexColor(color[1], color[2], color[3], color[4])
  bed:SetAllPoints(frame)

  local fill = frame:CreateTexture(nil, "BORDER")
  fill:SetTexture(media.modernWow.texture.xpFill)
  color = media.color.breath
  fill:SetVertexColor(color[1], color[2], color[3], 1)
  fill:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  fill:SetHeight(breath.height)
  breath.fill = fill

  -- The two mirrored border halves, as around the XP bar (xp.Border).
  local half = breath.width / 2 + style.borderWidthExtra
  local tall = breath.height + style.borderHeightExtra
  local left = frame:CreateTexture(nil, "ARTWORK")
  left:SetTexture(media.modernWow.texture.xpBorder)
  left:SetPoint("LEFT", frame, "LEFT", -style.borderOverhang, 0)
  left:SetWidth(half)
  left:SetHeight(tall)
  local right = frame:CreateTexture(nil, "ARTWORK")
  right:SetTexture(media.modernWow.texture.xpBorder)
  right:SetTexCoord(1, 0, 0, 1)
  right:SetPoint("RIGHT", frame, "RIGHT", style.borderOverhang, 0)
  right:SetWidth(half)
  right:SetHeight(tall)

  -- GameFontHighlight is the template seen working on this client (hudextra.lua).
  local function Label(point, x)
    local text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    local ok, path = pcall(text.GetFont, text)
    if ok and path then pcall(text.SetFont, text, path, 14, "OUTLINE") end
    text:SetPoint(point, frame, point, x, 0)
    return text
  end
  breath.title = Label("LEFT", 10)
  breath.time = Label("RIGHT", -10)
  breath.frame = frame
end

-- Draws `share` of the bar and `seconds` left, writing only what changed.
function breath.Draw(title, share, seconds)
  local width = math.floor(breath.width * math.max(0, math.min(1, share)) + 0.5)
  if width ~= breath.fillWidth then
    breath.fillWidth = width
    if width > 0 then
      breath.fill:SetWidth(width)
      breath.fill:SetTexCoord(0, width / breath.width, 0, 1)
      breath.fill:Show()
    else
      breath.fill:Hide()
    end
  end
  if title ~= breath.titleText then
    breath.titleText = title
    breath.title:SetText(title)
  end
  seconds = math.max(0, math.floor(seconds))
  if seconds ~= breath.seconds then
    breath.seconds = seconds
    breath.time:SetText(string.format("%d:%02d", math.floor(seconds / 60), math.mod(seconds, 60)))
  end
end

function breath.SetShown(shown)
  if breath.shown == shown then return end
  breath.shown = shown
  if shown then breath.frame:Show() else breath.frame:Hide() end
end

function breath.Step()
  if not breath.Register() then return end
  local native, name = breath.Find()
  local editing = U.IsUnlocked and U.IsUnlocked()
  if not native then
    breath.Reveal()
    if editing then
      breath.Build()
      breath.Draw(U.L("MOVER_LABEL_BREATH_BAR"), 0.6, 36)
    end
    if breath.frame then breath.SetShown(editing and true or false) end
    return
  end

  breath.Build()
  breath.Conceal(name)
  local bar = U.G(name .. "StatusBar")
  local maximum
  if bar then
    local ok, _, high = pcall(bar.GetMinMaxValues, bar)
    maximum = ok and tonumber(high) or nil
  end
  local value = tonumber(native.value)
  if not value and bar then
    local ok, current = pcall(bar.GetValue, bar)
    value = ok and tonumber(current) or 0
  end
  value = value or 0
  local label = U.G(name .. "Text")
  local title
  if label then
    local ok, text = pcall(label.GetText, label)
    if ok and type(text) == "string" and text ~= "" then title = text end
  end
  breath.Draw(title or U.L("MOVER_LABEL_BREATH_BAR"),
              maximum and maximum > 0 and value / maximum or 1, value)
  breath.SetShown(true)
end

local driver = CreateFrame("Frame", nil, UIParent)
pcall(driver.RegisterEvent, driver, "PLAYER_ENTERING_WORLD")
driver:SetScript("OnEvent", function()
  M.RegisterUpdate("mobile.breathbar", 0.1, breath.Step)
end)
