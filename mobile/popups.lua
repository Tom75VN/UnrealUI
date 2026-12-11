-- unrealUI :: mobile/popups.lua
--
-- Mobile client: the logout, quit, death and resurrect popups in the mobile
-- windows' design (bronze frame, dark and gold buttons), as modules/logout.lua
-- does on desktop. The client's StaticPopup frames, texts and buttons stay the
-- real controls: only the artwork is replaced, so a tap and the controller
-- cursor work as before.
--
-- A StaticPopup is reused for every other question, so the art is put back
-- the moment it shows something that is not listed below.
--
-- Client structure (emulator dump 2026-12-11): StaticPopup1..4 is 320x88 at
-- scale 1.7; its own mobile chrome is textures named "<popup>MUI_*" on the
-- popup and "<button>Mobile_*" / "<button>MUI_*" on each button.

if not UnrealUIMobile or not UnrealUI then return end

local M = UnrealUIMobile
local U = UnrealUI
local bw = M.bags
if not bw then return end

local pop = {}
M.popups = pop

pop.tracked = {
  CAMP = true,
  QUIT = true,
  DEATH = true,
  RESURRECT = true,
  RESURRECT_NO_SICKNESS = true,
  RESURRECT_NO_TIMER = true,
  RECOVER_CORPSE = true,
  RECOVER_CORPSE_INSTANCE = true,
}
pop.count = 4
pop.dialogs = {} -- popup frame -> its art and the client regions it hides

-- The client's mobile chrome among `frame`'s textures, by name: our own
-- textures have none.
function pop.NativeArt(frame, list)
  if type(frame.GetRegions) ~= "function" then return list end
  local regions = { frame:GetRegions() }
  local i
  for i = 1, table.getn(regions) do
    local region = regions[i]
    local ok, name = pcall(region.GetName, region)
    if ok and type(name) == "string" and
       (string.find(name, "MUI_", 1, true) or string.find(name, "Mobile_", 1, true)) then
      table.insert(list, region)
    end
  end
  return list
end

-- Reference units that cover `height` of the popup's own units (bw.Slices).
local function Reference(height)
  return height / bw.k
end

function pop.Button(dialog, button, entry)
  local ok, height = pcall(button.GetHeight, button)
  height = ok and tonumber(height) or 30
  local art = { button = button }
  art.face = bw.Slices(button, "BACKGROUND", "Button_Dark", Reference(height))

  local function Face(down)
    if not entry.shown then return end
    bw.SetSlices(art.face, down and "Button_Gold" or "Button_Dark")
    local label = pop.Label(button)
    if label then
      local color = down and bw.ink or bw.light
      pcall(label.SetTextColor, label, color[1], color[2], color[3])
      -- A dark label on gold takes no shadow.
      pcall(label.SetShadowColor, label, 0, 0, 0, down and 0 or 1)
    end
  end
  art.Face = Face
  local function Down() Face(true) end
  local function Up() Face(false) end
  U.PostHookScript(button, "OnMouseDown", Down)
  U.PostHookScript(button, "OnMouseUp", Up)
  U.PostHookScript(button, "OnLeave", Up)
  U.PostHookScript(button, "OnHide", Up)

  pop.NativeArt(button, entry.native)
  table.insert(entry.buttons, art)
end

function pop.Label(button)
  if type(button.GetFontString) ~= "function" then return nil end
  local ok, label = pcall(button.GetFontString, button)
  return ok and label or nil
end

-- Built on a popup's first tracked use.
function pop.Build(dialog, name)
  if not bw.built then bw.Build() end
  local entry = { native = {}, buttons = {}, art = {} }
  pop.dialogs[dialog] = entry

  local ok, scale = pcall(dialog.GetScale, dialog)
  scale = ok and tonumber(scale) or 1
  if scale <= 0 then scale = 1 end
  -- The frame rim in the popup's own units, so it looks as on every window.
  local unit = bw.smallUnit * bw.k / scale

  pop.NativeArt(dialog, entry.native)

  local border = M.frameBorder
  local inset = border.FILL_INSET * unit
  local fill = bw.Art(dialog, "BACKGROUND", "Content_Tile")
  fill:SetPoint("TOPLEFT", dialog, "TOPLEFT", inset, -inset)
  fill:SetPoint("BOTTOMRIGHT", dialog, "BOTTOMRIGHT", -inset, inset)
  table.insert(entry.art, fill)
  local parts = border.Build(dialog, "BORDER")
  border.Lay(parts, dialog, unit)
  local key, texture
  for key, texture in pairs(parts) do table.insert(entry.art, texture) end

  local i
  for i = 1, 2 do
    local button = U.G(name .. "Button" .. i)
    if button then pop.Button(dialog, button, entry) end
  end
  entry.text = U.G(name .. "Text")
  return entry
end

local function SetShown(list, shown)
  local i
  for i = 1, table.getn(list) do
    local region = list[i]
    if shown then pcall(region.Show, region) else pcall(region.Hide, region) end
  end
end

function pop.Apply(dialog, name)
  local entry = pop.dialogs[dialog] or pop.Build(dialog, name)
  if not entry.shown then
    -- Only what the client was showing is shown again afterwards.
    entry.hidden = {}
    local i
    for i = 1, table.getn(entry.native) do
      local region = entry.native[i]
      local ok, shown = pcall(region.IsShown, region)
      if ok and shown and shown ~= 0 then table.insert(entry.hidden, region) end
    end
    entry.shown = true
  end
  SetShown(entry.native, false)
  SetShown(entry.art, true)
  if entry.text then pcall(entry.text.SetTextColor, entry.text, bw.light[1], bw.light[2], bw.light[3]) end
  local i
  for i = 1, table.getn(entry.buttons) do
    local art = entry.buttons[i]
    art.face.L:Show()
    art.face.M:Show()
    art.face.R:Show()
    art.Face(false)
  end
end

-- Back to the client's own look.
function pop.Restore(dialog)
  local entry = pop.dialogs[dialog]
  if not entry or not entry.shown then return end
  entry.shown = nil
  SetShown(entry.art, false)
  SetShown(entry.hidden, true)
  if entry.text then pcall(entry.text.SetTextColor, entry.text, 1, 1, 1) end
  local i
  for i = 1, table.getn(entry.buttons) do
    local art = entry.buttons[i]
    art.face.L:Hide()
    art.face.M:Hide()
    art.face.R:Hide()
    local label = pop.Label(art.button)
    if label then
      pcall(label.SetTextColor, label, bw.gold[1], bw.gold[2], bw.gold[3])
      pcall(label.SetShadowColor, label, 0, 0, 0, 1)
    end
  end
end

function pop.OnShow(dialog, name)
  local which = dialog.which
  if which and pop.tracked[which] then
    local ok, err = pcall(pop.Apply, dialog, name)
    if not ok then
      pop.Restore(dialog)
      if not pop.failed then
        pop.failed = true
        M.Print("popups: " .. tostring(err))
      end
    end
  else
    pop.Restore(dialog)
  end
end

function pop.Hook()
  if pop.hooked then return end
  local i
  for i = 1, pop.count do
    local name = "StaticPopup" .. i
    local dialog = U.G(name)
    if dialog then
      pop.hooked = true
      U.PostHookScript(dialog, "OnShow", function() pop.OnShow(dialog, name) end)
      local ok, shown = pcall(dialog.IsShown, dialog)
      if ok and shown and shown ~= 0 then pop.OnShow(dialog, name) end
    end
  end
end

local driver = CreateFrame("Frame", nil, UIParent)
pcall(driver.RegisterEvent, driver, "PLAYER_ENTERING_WORLD")
driver:SetScript("OnEvent", function() pop.Hook() end)
