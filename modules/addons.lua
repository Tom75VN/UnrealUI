-- unrealUI :: modules/addons.lua
--
-- The AddOns window (user request, 2026-12-06): every addon the client
-- registers, with its icon, a checkbox to turn it on or off, a search field and
-- a Reload UI button. Opened from the Escape menu (modules/gamemenu.lua) through
-- U.OpenAddOns.
--
-- knowledge.json / addons.enable_state_writable_reload_protected: the Addon API
-- is documented readable and writable (GetNumAddOns, GetAddOnInfo,
-- GetAddOnEnableState, EnableAddOn, DisableAddOn, SaveAddOns), the same calls
-- unrealQuest's Client.SetAddOnEnabled uses. A change is pending until the UI
-- reloads, and ReloadUI is PROTECTED on this client ("addons cannot call
-- this"), so the Reload UI button asks and then, when nothing happened, tells
-- the player to type /reload (core/commands.lua does the same for /rl).
-- DOCUMENTED_NOT_RUNTIME_VERIFIED: the write half has not been probed in game.
--
-- Icons: GetAddOnMetadata documents no icon field, so `IconTexture` / `Icon` are
-- asked for and a lettered tile stands in when the client returns nothing.
-- UnrealUI's own TOC names its logo.
--
-- Drawn with the shared components: the Modern WoW metal housing, red close
-- button, scrollbar, checkbox and 128RedButton face under `modern-wow`; the flat
-- panel and buttons under the other themes.

if not UnrealUI or UnrealUI.mobile then return end -- mobile: see core/init.lua
local U = UnrealUI
local M = U.media

local G = U.RegisterModule("addons")

local A = {
  width = 440,
  height = 500,
  side = 20,
  top = 82,
  rowHeight = 38,
  visible = 9,
  barWidth = 16,
  arrowPad = 16,
  iconSize = 28,
  titleMax = 46,
  subMax = 52,
  buttonHeight = 28,
  buttonGap = 8,
  buttonBottom = 16,
  reloadCheck = 2,
  own = "unrealUI",
  logo = "Interface\\AddOns\\unrealUI\\media\\icons\\uUI_logo",
  entries = {},
  shown = {},
  rows = {},
  offset = 1,
  maxOffset = 1,
  filter = "",
  pending = 0,
}

-- ---------------------------------------------------------------------------
-- Client reads. Every call is guarded: an unavailable call is "unknown", never
-- "disabled" (unrealQuest's Client.IsAddOnEnabled makes the same distinction).
-- ---------------------------------------------------------------------------
function A.Meta(name, field)
  local get = U.G("GetAddOnMetadata")
  if type(get) ~= "function" then return nil end
  local ok, value = pcall(get, name, field)
  if ok and type(value) == "string" and value ~= "" then return value end
  return nil
end

function A.Plain(text)
  if type(text) ~= "string" then return "" end
  text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
  text = string.gsub(text, "|r", "")
  return text
end

function A.Cut(text, limit)
  if string.len(text) <= limit then return text end
  return string.sub(text, 1, limit - 3) .. "..."
end

-- The sibling Unreal addons name no icon in their TOC and are not edited from
-- here, so their stock client icons are chosen by name (user report
-- 2026-12-06: they showed a lettered tile). Keys are lowercase addon names.
A.questLogo = "Interface\\AddOns\\unrealQuest\\media\\Textures\\Settings\\uQ_logo"
A.mapLogo = "Interface\\AddOns\\unrealMap\\Media\\Textures\\UI\\uM_logo"
A.siblingIcons = {
  unrealmap = A.mapLogo,
  unrealmap_instances = A.mapLogo,
  unrealmap_unexplored = A.mapLogo,
  unrealmap_world = A.mapLogo,
  unrealquest = A.questLogo,
  unrealconquest = "INV_Sword_04",
  unrealruntimeprobe = "INV_Misc_Gear_01",
}

function A.IconPath(name)
  local icon = A.Meta(name, "IconTexture") or A.Meta(name, "Icon")
  if not icon and name == A.own then icon = M.texture.addonLogo end
  if not icon then icon = A.siblingIcons[string.lower(name)] end
  if not icon then return nil end
  if not string.find(icon, "\\", 1, true) and not string.find(icon, "/", 1, true) then
    icon = "Interface\\Icons\\" .. icon
  end
  return icon
end

-- The registry, once per opening: names, titles and TOC fields do not change
-- while the game runs; only the enable flags do, and those are read live.
function A.Read()
  local entries = {}
  local count = U.G("GetNumAddOns")
  local info = U.G("GetAddOnInfo")
  if type(count) ~= "function" or type(info) ~= "function" then
    A.entries = entries
    return false
  end

  local okCount, total = pcall(count)
  total = okCount and tonumber(total) or 0

  local i
  for i = 1, total do
    local ok, name, title, notes = pcall(info, i)
    if ok and type(name) == "string" and name ~= "" then
      local plain = A.Plain(title)
      if plain == "" then plain = name end
      table.insert(entries, {
        name = name,
        title = plain,
        notes = A.Plain(notes),
        sort = string.lower(plain),
        author = A.Meta(name, "Author"),
        version = A.Meta(name, "Version"),
        lod = A.Meta(name, "LoadOnDemand") == "1",
        icon = A.IconPath(name),
      })
    end
  end

  table.sort(entries, function(a, b)
    if a.sort == b.sort then return a.name < b.name end
    return a.sort < b.sort
  end)
  A.entries = entries
  return true
end

function A.IsEnabled(entry)
  local state = U.G("GetAddOnEnableState")
  if type(state) == "function" then
    local ok, value = pcall(state, nil, entry.name)
    if ok and type(value) == "number" then return value ~= 0 end
  end
  return A.IsLoaded(entry)
end

function A.IsLoaded(entry)
  local loaded = U.G("IsAddOnLoaded")
  if type(loaded) ~= "function" then return false end
  local ok, value = pcall(loaded, entry.name)
  return ok and value and true or false
end

-- text, colour, pending (a change that only a reload will apply)
function A.Status(entry)
  local enabled = A.IsEnabled(entry)
  local loaded = A.IsLoaded(entry)
  local dim, accent = M.color.textDim, M.color.accent

  if enabled then
    if loaded then return U.L("ADDONS_STATE_LOADED"), dim, false end
    if entry.lod then return U.L("ADDONS_STATE_ON_DEMAND"), dim, false end

    local info = U.G("GetAddOnInfo")
    local ok, _, _, _, _, loadable, reason
    if type(info) == "function" then
      ok, _, _, _, _, loadable, reason = pcall(info, entry.name)
    end
    if ok and not loadable and type(reason) == "string" and reason ~= "" then
      reason = string.gsub(string.lower(reason), "_", " ")
      return U.L("ADDONS_STATE_BROKEN", reason), { 1, 0.42, 0.42, 1 }, false
    end
    return U.L("ADDONS_STATE_ENABLE_PENDING"), accent, true
  end

  if loaded then return U.L("ADDONS_STATE_DISABLE_PENDING"), accent, true end
  return U.L("ADDONS_STATE_DISABLED"), dim, false
end

-- ---------------------------------------------------------------------------
-- Writes
-- ---------------------------------------------------------------------------
function A.Apply(entry, enabled)
  local write = U.G(enabled and "EnableAddOn" or "DisableAddOn")
  if type(write) ~= "function" then return false end
  return pcall(write, entry.name) and true or false
end

function A.Save()
  local save = U.G("SaveAddOns")
  if type(save) == "function" then pcall(save) end
end

function A.SetEnabled(entry, enabled)
  if A.Apply(entry, enabled) then A.Save() end
  A.Refresh()
end

-- Enable all / Disable all act on what the list shows, so a search narrows
-- them. UnrealUI itself is never switched off in bulk.
function A.SetAll(enabled)
  local i
  for i = 1, table.getn(A.shown) do
    local entry = A.shown[i]
    if enabled or entry.name ~= A.own then A.Apply(entry, enabled) end
  end
  A.Save()
  A.Refresh()
end

-- ReloadUI is protected here, so a call that returns without the interface
-- going away is reported once the reload would have happened.
function A.Reload()
  local reload = U.G("ReloadUI")
  if type(reload) ~= "function" or not pcall(reload) then
    U.Print(U.L("ADDONS_RELOAD_BLOCKED"))
    return
  end
  U.RegisterUpdate("addons.reloadcheck", A.reloadCheck, function()
    U.UnregisterUpdate("addons.reloadcheck")
    U.Print(U.L("ADDONS_RELOAD_BLOCKED"))
  end)
end

-- ---------------------------------------------------------------------------
-- List
-- ---------------------------------------------------------------------------
function A.Filter()
  local shown = {}
  local needle = A.filter
  local i
  for i = 1, table.getn(A.entries) do
    local entry = A.entries[i]
    if needle == "" or
       string.find(entry.sort, needle, 1, true) or
       string.find(string.lower(entry.name), needle, 1, true) then
      table.insert(shown, entry)
    end
  end
  A.shown = shown

  local over = table.getn(shown) - A.visible + 1
  A.maxOffset = over > 1 and over or 1
  if A.offset > A.maxOffset then A.offset = A.maxOffset end
  if A.offset < 1 then A.offset = 1 end
end

function A.SyncBar()
  local bar = A.bar
  if not bar then return end
  A.syncing = true
  pcall(bar.SetMinMaxValues, bar, 1, A.maxOffset)
  pcall(bar.SetValue, bar, A.offset)
  A.syncing = false
  if A.maxOffset > 1 then pcall(bar.Show, bar) else pcall(bar.Hide, bar) end
  if A.modernWow and type(U.SetModernWowScrollbarProportion) == "function" then
    U.SetModernWowScrollbarProportion(bar, A.visible, table.getn(A.shown))
  end
end

function A.FillRow(row, entry)
  row.entry = entry
  if not entry then
    pcall(row.Hide, row)
    return
  end

  local text, color = A.Status(entry)
  local enabled = A.IsEnabled(entry)

  if entry.icon then
    row.icon:SetTexture(entry.icon)
    row.icon:SetVertexColor(1, 1, 1, 1)
    row.letter:SetText("")
  else
    row.icon:SetTexture(M.texture.plain)
    row.icon:SetVertexColor(0.13, 0.13, 0.13, 1)
    row.letter:SetText(string.upper(string.sub(entry.title, 1, 1)))
  end

  row.title:SetText(A.Cut(entry.title, A.titleMax))
  pcall(row.title.SetTextColor, row.title,
        M.Unpack(enabled and M.color.text or M.color.textDim))

  local sub = text
  if entry.version then sub = sub .. "  -  v" .. entry.version end
  if entry.name ~= entry.title then sub = sub .. "  -  " .. entry.name end
  row.sub:SetText(A.Cut(sub, A.subMax))
  pcall(row.sub.SetTextColor, row.sub, M.Unpack(color))

  row.check.SetValue(enabled)
  pcall(row.Show, row)
end

function A.Layout()
  local r
  for r = 1, A.visible do
    A.FillRow(A.rows[r], A.shown[A.offset + r - 1])
  end
  if A.empty then
    if table.getn(A.shown) == 0 then A.empty:Show() else A.empty:Hide() end
  end
  A.SyncBar()
end

-- Everything that depends on the flags: the rows, the pending count and the
-- footer line.
function A.Refresh()
  if not A.frame then return end
  A.Filter()
  A.Layout()

  local pending, enabledCount = 0, 0
  local i
  for i = 1, table.getn(A.entries) do
    local _, _, isPending = A.Status(A.entries[i])
    if isPending then pending = pending + 1 end
    if A.IsEnabled(A.entries[i]) then enabledCount = enabledCount + 1 end
  end
  A.pending = pending

  if pending > 0 then
    A.footer:SetText(U.L("ADDONS_RELOAD_NEEDED", pending))
    pcall(A.footer.SetTextColor, A.footer, M.Unpack(M.color.accent))
  else
    A.footer:SetText(U.L("ADDONS_COUNT", table.getn(A.entries), enabledCount))
    pcall(A.footer.SetTextColor, A.footer, M.Unpack(M.color.textDim))
  end
end

function A.Wheel(direction)
  if A.maxOffset <= 1 then return end
  local target = A.offset - direction
  if target < 1 then target = 1 end
  if target > A.maxOffset then target = A.maxOffset end
  if target == A.offset then return end
  A.offset = target
  A.Layout()
end

function A.ReadScroll()
  local bar = A.bar
  if not bar or A.syncing then return end
  local ok, value = pcall(bar.GetValue, bar)
  value = ok and tonumber(value) or nil
  if not value then return end
  value = math.floor(value + 0.5)
  if value < 1 then value = 1 end
  if value > A.maxOffset then value = A.maxOffset end
  if value == A.offset then return end
  A.offset = value
  A.Layout()
end

-- ---------------------------------------------------------------------------
-- Window
-- ---------------------------------------------------------------------------
function A.ModernWow()
  return type(U.GetActiveThemeStyle) == "function" and
         U.GetActiveThemeStyle() == "modern-wow" and
         type(U.ModernWowMetalFrame) == "function"
end

function A.Level(frame, owner, amount)
  local ok, level = pcall(owner.GetFrameLevel, owner)
  if ok and tonumber(level) then
    pcall(frame.SetFrameLevel, frame, tonumber(level) + amount)
  end
end

function A.Tooltip(row)
  local entry = row.entry
  local tip = U.G("GameTooltip")
  if not entry or not tip then return end
  pcall(tip.SetOwner, tip, row, "ANCHOR_RIGHT")
  pcall(tip.ClearLines, tip)
  pcall(tip.AddLine, tip, entry.title, M.color.accent[1], M.color.accent[2],
        M.color.accent[3])
  if entry.notes ~= "" then pcall(tip.AddLine, tip, entry.notes, 1, 1, 1, 1) end
  if entry.author then
    pcall(tip.AddLine, tip, U.L("ADDONS_AUTHOR", entry.author), 0.7, 0.7, 0.7)
  end
  pcall(tip.AddLine, tip, entry.name, 0.5, 0.5, 0.5)
  pcall(tip.Show, tip)
end

function A.HideTooltip()
  local tip = U.G("GameTooltip")
  if tip then pcall(tip.Hide, tip) end
end

function A.BuildRow(list, index, width)
  local row = CreateFrame("Button", nil, list)
  row:SetWidth(width)
  row:SetHeight(A.rowHeight)
  row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -(index - 1) * A.rowHeight)
  U.CreateBackdrop(row, { background = { 0, 0, 0, 0 }, border = false })
  pcall(row.EnableMouse, row, true)

  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetWidth(A.iconSize)
  row.icon:SetHeight(A.iconSize)
  row.icon:SetPoint("LEFT", row, "LEFT", 6, 0)

  row.letter = U.CreateLabel(row, {
    size = M.fontSize.large,
    color = M.color.accent,
    inherits = "GameFontNormal",
    justify = "CENTER",
  })
  row.letter:SetPoint("CENTER", row.icon, "CENTER", 0, 0)

  local textWidth = width - A.iconSize - 6 - 8 - 34
  row.title = U.CreateLabel(row, {
    size = M.fontSize.normal,
    color = M.color.text,
    inherits = "GameFontNormal",
    justify = "LEFT",
    width = textWidth,
    height = 14,
  })
  row.title:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, -1)

  row.sub = U.CreateLabel(row, {
    size = M.fontSize.small,
    color = M.color.textDim,
    inherits = "GameFontNormalSmall",
    justify = "LEFT",
    width = textWidth,
    height = 12,
  })
  row.sub:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, 1)

  row.check = U.CreateCheckbox(row, {
    size = 16,
    text = "",
    onChange = function(value)
      if row.entry then A.SetEnabled(row.entry, value) end
    end,
  })
  if row.check.label then pcall(row.check.label.Hide, row.check.label) end
  row.check.SetPoint("RIGHT", row, "RIGHT", -10, 0)
  if A.modernWow and type(U.StyleGameSettingsCheckbox) == "function" then
    pcall(U.StyleGameSettingsCheckbox, row.check)
  end

  row:SetScript("OnClick", function()
    if row.entry then A.SetEnabled(row.entry, not A.IsEnabled(row.entry)) end
  end)
  row:SetScript("OnEnter", function()
    U.SetBackgroundColor(row, M.Unpack(M.color.accentFill))
    A.Tooltip(row)
  end)
  row:SetScript("OnLeave", function()
    U.SetBackgroundColor(row, 0, 0, 0, 0)
    A.HideTooltip()
  end)

  pcall(row.Hide, row)
  return row
end

function A.BuildScroll(frame, height)
  local ok, bar = pcall(CreateFrame, "Slider", "UnrealUIAddOnsScroll", frame,
                        "UIPanelScrollBarTemplate")
  if not ok or not bar then return end
  -- The template's OnValueChanged scrolls its parent as a ScrollFrame; this
  -- list's parent is a plain Frame (modules/characterreputation.lua).
  pcall(bar.SetScript, bar, "OnValueChanged", nil)
  pcall(function()
    A.Level(bar, frame, 6)
    bar:SetOrientation("VERTICAL")
    bar:SetWidth(A.barWidth)
    bar:SetHeight(height - A.arrowPad * 2)
    bar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -A.side,
                 -(A.top + A.arrowPad))
    bar:SetMinMaxValues(1, 1)
    bar:SetValueStep(1)
    bar:SetValue(1)
  end)
  local up = U.G("UnrealUIAddOnsScrollScrollUpButton")
  local down = U.G("UnrealUIAddOnsScrollScrollDownButton")
  if up then up:SetScript("OnClick", function() A.Wheel(1) end) end
  if down then down:SetScript("OnClick", function() A.Wheel(-1) end) end
  A.bar = bar

  if A.modernWow and type(U.StyleModernWowScrollbar) == "function" then
    U.StyleModernWowScrollbar(bar, { onChange = A.ReadScroll })
  elseif type(U.StyleStockScrollbar) == "function" then
    U.StyleStockScrollbar(bar)
  end
  bar:SetScript("OnValueChanged", A.ReadScroll)
end

function A.BuildButton(frame, name, text, index, onClick)
  local width = (A.width - 2 * A.side - 2 * A.buttonGap) / 3
  local button = U.CreateButton(frame, {
    name = name,
    text = text,
    width = width,
    height = A.buttonHeight,
    onClick = onClick,
  })
  button:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT",
                  A.side + (index - 1) * (width + A.buttonGap), A.buttonBottom)
  A.Level(button, frame, 8)
  return button
end

function A.Build()
  A.modernWow = A.ModernWow()

  local frame = U.CreatePanel(UIParent, {
    name = "UnrealUIAddOnsFrame",
    width = A.width,
    height = A.height,
  })
  pcall(frame.SetFrameStrata, frame, "DIALOG")
  pcall(frame.SetPoint, frame, "CENTER", UIParent, "CENTER", 0, 0)
  pcall(frame.EnableMouse, frame, true)
  if A.modernWow and U.ModernWowMetalFrame(frame, A.width, A.height, true) then
    U.SetBackdropShown(frame, false)
  end
  A.frame = frame

  local token = M.modernWow and M.modernWow.gameMenu
  local titleColor = (A.modernWow and token and token.titleColor) or M.color.accent
  local title = U.CreateLabel(frame, {
    size = M.fontSize.large,
    color = titleColor,
    inherits = "GameFontNormal",
  })
  title:SetPoint("TOP", frame, "TOP", 0, -18)
  title:SetText(U.L("ADDONS_TITLE"))

  local close
  if A.modernWow and type(U.CreateRedCloseButton) == "function" then
    close = U.CreateRedCloseButton(frame, {
      name = "UnrealUIAddOnsClose",
      size = 17,
      onClick = function() A.Hide() end,
    })
  end
  if not close then
    close = U.CreateButton(frame, {
      name = "UnrealUIAddOnsClose",
      text = "x",
      width = 20,
      height = 20,
      onClick = function() A.Hide() end,
    })
  end
  close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -12)
  A.Level(close, frame, 12)

  local search = U.CreateSearchBox(frame, {
    name = "UnrealUIAddOnsSearch",
    placeholder = U.L("ADDONS_SEARCH"),
    onChange = function(text)
      A.filter = string.lower(type(text) == "string" and text or "")
      A.offset = 1
      A.Refresh()
    end,
  })
  if search then
    search:SetPoint("TOPLEFT", frame, "TOPLEFT", A.side, -46)
    search:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -A.side, -46)
    local ok, level = pcall(frame.GetFrameLevel, frame)
    U.LevelSearchBox(search, (ok and tonumber(level) or 1) + 6)
  end
  A.search = search

  local listWidth = A.width - 2 * A.side - A.barWidth - 4
  local listHeight = A.visible * A.rowHeight
  local list = CreateFrame("Frame", nil, frame)
  list:SetWidth(listWidth)
  list:SetHeight(listHeight)
  list:SetPoint("TOPLEFT", frame, "TOPLEFT", A.side, -A.top)
  A.Level(list, frame, 2)

  -- Under the rows, so the wheel scrolls wherever the cursor is on the list.
  if type(U.CreateWheelCatcher) == "function" then
    U.CreateWheelCatcher(list, A.Wheel)
  end

  local r
  for r = 1, A.visible do
    A.rows[r] = A.BuildRow(list, r, listWidth)
  end

  A.empty = U.CreateLabel(list, {
    size = M.fontSize.normal,
    color = M.color.textDim,
    inherits = "GameFontNormal",
    justify = "CENTER",
    width = listWidth,
    height = 14,
  })
  A.empty:SetPoint("TOP", list, "TOP", 0, -24)
  A.empty:SetText(U.L("ADDONS_NO_RESULTS"))
  A.empty:Hide()

  A.BuildScroll(frame, listHeight)

  A.footer = U.CreateLabel(frame, {
    size = M.fontSize.small,
    color = M.color.textDim,
    inherits = "GameFontNormalSmall",
    justify = "LEFT",
    width = A.width - 2 * A.side,
    height = 14,
  })
  A.footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", A.side,
                    A.buttonBottom + A.buttonHeight + 10)

  local enableAll = A.BuildButton(frame, "UnrealUIAddOnsEnableAll",
    U.L("ADDONS_ENABLE_ALL"), 1, function() A.SetAll(true) end)
  local disableAll = A.BuildButton(frame, "UnrealUIAddOnsDisableAll",
    U.L("ADDONS_DISABLE_ALL"), 2, function() A.SetAll(false) end)
  local reload = A.BuildButton(frame, "UnrealUIAddOnsReload",
    U.L("ADDONS_RELOAD"), 3, function() A.Reload() end)
  if A.modernWow and type(U.StyleGameSettingsWidgets) == "function" then
    pcall(U.StyleGameSettingsWidgets, { enableAll, disableAll, reload }, true)
  end

  if type(U.MakeWindowDraggable) == "function" then
    U.MakeWindowDraggable("addons", frame, {
      headerHeight = 40,
      headerInset = 36,
      interactiveFrames = { close },
    })
  end

  U.PostHookScript(frame, "OnHide", A.HideTooltip)
  U.PostHookScript(frame, "OnShow", function() A.OnShow() end)

  local special = U.G("UISpecialFrames")
  if type(special) == "table" then table.insert(special, "UnrealUIAddOnsFrame") end

  frame:Hide()
  return frame
end

function A.OnShow()
  A.Read()
  A.filter = ""
  A.offset = 1
  if A.search then U.ResetSearchBox(A.search) end
  A.Refresh()
end

function A.Hide()
  if A.frame then pcall(A.frame.Hide, A.frame) end
end

function A.Ensure()
  if A.frame then return A.frame end
  local ok, frame = pcall(A.Build)
  if not ok then
    U.Error("addons: " .. tostring(frame))
    return nil
  end
  return frame
end

function U.OpenAddOns()
  local frame = A.Ensure()
  if not frame then return end
  if not (frame.IsShown and frame:IsShown()) then
    pcall(frame.Show, frame)
  end
end

function U.ToggleAddOns()
  local frame = A.Ensure()
  if not frame then return end
  if frame:IsShown() then A.Hide() else U.OpenAddOns() end
end

function G:OnEnable()
  -- Built on first open; nothing to do at login.
end
