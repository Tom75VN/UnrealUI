-- unrealUI :: modules/addonlist.lua
--
-- The Unreal addons on the General settings page, installed or not, in the
-- style of unrealMap's data pack list (user request, 2026-12-20). They are
-- installed from the launcher. Both clients: this file holds the list and draws
-- the desktop block, mobile/settingsdata.lua builds the touch rows from it.

if not UnrealUI then return end
local U = UnrealUI
local M = U.media

local A = {}
U.addonList = A

-- unrealUI's copy of unrealMap's pack icons: unrealMap may be absent.
local PATH = "Interface\\AddOns\\unrealUI\\media\\Textures\\Addons\\"
A.ICON_INSTALLED = PATH .. "addon-installed"
A.ICON_MISSING = PATH .. "addon-missing"
A.ICON_NOTICE = PATH .. "addon-notice"
A.GREEN = { 0.36, 0.84, 0.28, 1 }
A.GREEN_HEX = "5cd648"

A.LIST = {
  { folder = "unrealWarfront", name = "Unreal Warfront", note = "ADDONS_WARFRONT_NOTE" },
  { folder = "unrealHomefront", name = "Unreal Homefront", note = "ADDONS_HOMEFRONT_NOTE" },
  { folder = "unrealQuest", name = "Unreal Quest", note = "ADDONS_QUEST_NOTE" },
  { folder = "unrealMap", name = "Unreal Map", note = "ADDONS_MAP_NOTE" },
}

local desk = {
  header = 22,
  row = 46,
  icon = 18,
  status = 92,
  indent = 20,
  notice = 16,
  footer = 40,
}
local RULE = { 0.24, 0.24, 0.24, 1 }

-- The addon folders on disk, lower case; false when the client cannot tell.
function A.Read()
  local count, info = U.G("GetNumAddOns"), U.G("GetAddOnInfo")
  if type(count) ~= "function" or type(info) ~= "function" then return false end
  local ok, total = pcall(count)
  total = ok and tonumber(total)
  if not total then return false end
  local folders = {}
  local i
  for i = 1, total do
    local read, name = pcall(info, i)
    if read and type(name) == "string" then folders[string.lower(name)] = true end
  end
  return folders
end

-- nil when unknown. A disabled addon is still installed. The addon list cannot
-- change while the game runs: read once.
function A.Installed(folder)
  if A.folders == nil then A.folders = A.Read() end
  if not A.folders then return nil end
  return A.folders[string.lower(folder)] == true
end

-- False when the client cannot tell. Read each time: it can change in game.
function A.Disabled(folder)
  local state = U.G("GetAddOnEnableState")
  if type(state) ~= "function" then return false end
  local ok, value = pcall(state, nil, folder)
  return ok and value == 0
end

-- Text key, colour (nil: the caller's dim one) and icon; nil when unknown.
function A.Status(folder)
  local installed = A.Installed(folder)
  if installed == nil then return nil end
  if not installed then return "ADDONS_NOT_INSTALLED", nil, A.ICON_MISSING end
  if A.Disabled(folder) then
    return "ADDONS_STATE_DISABLED", M.color.accent, A.ICON_NOTICE
  end
  return "ADDONS_INSTALLED", A.GREEN, A.ICON_INSTALLED
end

function A.Count()
  local found, i = 0
  for i = 1, table.getn(A.LIST) do
    if A.Installed(A.LIST[i].folder) then found = found + 1 end
  end
  return found, table.getn(A.LIST)
end

function A.CountText()
  local found, total = A.Count()
  return U.L("ADDONS_LIST_COUNT", "|cff" .. A.GREEN_HEX .. found .. "|r", total)
end

local function Label(owner, text, color, width, justify, size)
  local label = U.CreateSettingsLabel(owner, {
    size = size or M.fontSize.small,
    color = color,
    inherits = "GameFontNormalSmall",
    justify = justify,
    width = width,
  })
  label:SetText(text)
  return label
end

local function Rule(owner, y, width)
  local rule = owner:CreateTexture(nil, "ARTWORK")
  rule:SetTexture(M.texture.plain)
  rule:SetVertexColor(RULE[1], RULE[2], RULE[3], RULE[4])
  rule:SetPoint("TOPLEFT", owner, "TOPLEFT", 0, y)
  rule:SetWidth(width)
  rule:SetHeight(1)
end

local function Icon(owner, path, size, x, y)
  local icon = owner:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(path)
  icon:SetWidth(size)
  icon:SetHeight(size)
  icon:SetPoint("TOPLEFT", owner, "TOPLEFT", x, y)
  return icon
end

local function Row(frame, addon, y, width)
  local statusLeft = width - desk.status - desk.icon - 6
  local textWidth = statusLeft - 8
  Label(frame, addon.name, M.color.text, textWidth, "LEFT", M.fontSize.normal)
    :SetPoint("TOPLEFT", frame, "TOPLEFT", 0, y - 8)
  Label(frame, U.L(addon.note), M.color.textDim, textWidth - desk.indent, "LEFT")
    :SetPoint("TOPLEFT", frame, "TOPLEFT", desk.indent, y - 26)

  local key, color, icon = A.Status(addon.folder)
  if key then
    local middle = y - desk.row / 2
    Icon(frame, icon, desk.icon, statusLeft, middle + desk.icon / 2)
    Label(frame, U.L(key), color or M.color.textDim, desk.status, "LEFT")
      :SetPoint("LEFT", frame, "TOPLEFT", statusLeft + desk.icon + 6, middle)
  end
  Rule(frame, y - desk.row, width)
end

-- Heading and count, one row an addon, then how to install them. A frame, so
-- the settings page's scroll height counts it.
function A.BuildDesktop(parent, y, width)
  local frame = CreateFrame("Frame", "UnrealUISettingsAddons", parent)
  frame:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
  frame:SetWidth(width)
  frame:SetHeight(desk.header + table.getn(A.LIST) * desk.row + desk.footer)

  Label(frame, U.L("ADDONS_LIST_TITLE"), M.color.accent, width - 200, "LEFT",
        M.fontSize.normal):SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  if A.Installed(A.LIST[1].folder) ~= nil then
    Label(frame, A.CountText(), M.color.textDim, 200, "RIGHT")
      :SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -2)
  end
  Rule(frame, -desk.header, width)

  local i
  for i = 1, table.getn(A.LIST) do
    Row(frame, A.LIST[i], -desk.header - (i - 1) * desk.row, width)
  end

  local foot = -desk.header - table.getn(A.LIST) * desk.row - 12
  Icon(frame, A.ICON_NOTICE, desk.notice, 0, foot + 3)
  Label(frame, U.L("ADDONS_NOTE"), M.color.textDim, width - desk.notice - 6, "LEFT")
    :SetPoint("TOPLEFT", frame, "TOPLEFT", desk.notice + 6, foot)
  return frame
end
