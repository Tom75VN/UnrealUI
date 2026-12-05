-- unrealUI :: modules/bagcustomcategories.lua
--
-- The editor of the player's own bag categories on the desktop Bags settings
-- page (user request, 2026-10-31), after pandaUI's and Bagshui's editors. The
-- store, the rules and the item tests are core/itemcustomcategory.lua's, shared
-- with the mobile client (mobile/settingsbagcategories.lua is its touch
-- editor); the bag and live bank category views read them through
-- U.CustomItemCategory (modules/bagcategoryview.lua).

if not UnrealUI or UnrealUI.mobile then return end -- mobile: see core/init.lua
local U = UnrealUI
local M = U.media
local CC = U.customCategories
if not CC then return end

CC.ICON = 24
CC.ICON_GAP = 3
CC.ui = { rows = {}, icons = {}, styled = {} }

-- ---------------------------------------------------------------------------
-- Editor actions
-- ---------------------------------------------------------------------------

function CC.Selected()
  if not CC.ui.selected then return nil end
  return CC.Find(CC.ui.selected)
end

function CC.New()
  local id = CC.Create()
  if not id then return end
  CC.ui.selected = id
  CC.Refresh()
end

function CC.Copy()
  local source = CC.Selected()
  if not source then return end
  local id = CC.Create(source)
  if not id then return end
  CC.ui.selected = id
  CC.Refresh()
end

function CC.Delete()
  local cat = CC.Selected()
  if not cat then return end
  local id = cat.id
  U.ShowConfirm({
    owner = "bags.customcat-delete",
    centered = true,
    text = U.L("CUSTOMCAT_DELETE_CONFIRM", CC.DisplayName(cat)),
    onAccept = function()
      if CC.ui.selected == id then CC.ui.selected = nil end
      CC.Remove(id)
      CC.Refresh()
    end,
  })
end

function CC.Edit(fn)
  local cat = CC.Selected()
  if not cat then return end
  fn(cat)
  CC.Changed()
end

-- The item on the cursor joins the list and goes back to its slot. The record
-- is the last UnrealUI pickup; it is only trusted while that slot is still
-- locked and still holds the same item.
function CC.DropCursorItem()
  if not U.CursorHasItem() then return false end
  local source = type(U.BagCategoryCursorSource) == "function" and
                 U.BagCategoryCursorSource()
  local id = source and U.ItemLinkId(source.link)
  if id then
    local _, _, locked = U.ContainerSlotInfo(source.bagNum, source.slotNum)
    if not locked or
       U.ContainerSlotLink(source.bagNum, source.slotNum) ~= source.link then
      id = nil
    end
  end
  if not id then
    U.Print(U.L("CUSTOMCAT_DROP_UNKNOWN"))
    return true
  end
  pcall(ClearCursor)
  CC.AddItem(id)
  return true
end

function CC.AddItem(id)
  id = tonumber(id)
  if not id or id <= 0 then return end
  CC.Edit(function(cat) CC.AddItemTo(cat, id) end)
  CC.Refresh()
end

function CC.RemoveItem(index)
  CC.Edit(function(cat) table.remove(cat.items, index) end)
  U.HideInfoTooltip()
  CC.Refresh()
end

-- ---------------------------------------------------------------------------
-- Editor UI (the Bags settings page)
-- ---------------------------------------------------------------------------

function CC.SetShown(control, shown)
  if not control then return end
  if type(control.uuiSetShown) == "function" then
    control.uuiSetShown(shown)
  elseif control.uuiParts then
    local i
    for i = 1, table.getn(control.uuiParts) do
      local part = control.uuiParts[i]
      if shown then part:Show() else part:Hide() end
    end
  elseif shown then
    control:Show()
  else
    control:Hide()
  end
end

function CC.Label(parent, key, color)
  local label = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small,
    color = color or M.color.text,
    inherits = "GameFontNormalSmall",
    justify = "LEFT",
    width = 86,
  })
  if label then label:SetText(U.L(key)) end
  return label
end

-- A "?" beside a label whose hover explains the setting, on the shared info
-- tooltip (core/widgets.lua). The locale string is one tooltip line per "\n":
-- the tooltip does not wrap, so lines stay short.
function CC.HelpMark(parent, titleKey, tipKey)
  local mark = CreateFrame("Button", nil, parent)
  mark:SetWidth(14)
  mark:SetHeight(16)
  pcall(mark.EnableMouse, mark, true)
  mark.text = U.CreateLabel(mark, {
    size = M.fontSize.small, color = M.color.textDim,
    inherits = "GameFontNormalSmall", justify = "CENTER",
  })
  if mark.text then
    mark.text:SetPoint("CENTER", mark, "CENTER", 0, 0)
    mark.text:SetText("?")
  end
  mark:SetScript("OnEnter", function()
    if mark.text then pcall(mark.text.SetTextColor, mark.text, M.Unpack(M.color.accent)) end
    if type(U.ShowInfoTooltip) ~= "function" then return end
    local lines = { { U.L(titleKey), M.color.accent } }
    local rest = U.L(tipKey)
    while rest and rest ~= "" do
      local cut = string.find(rest, "\n", 1, true)
      local line = cut and string.sub(rest, 1, cut - 1) or rest
      rest = cut and string.sub(rest, cut + 1) or nil
      table.insert(lines, { line, M.color.text })
    end
    U.ShowInfoTooltip(mark, lines)
  end)
  mark:SetScript("OnLeave", function()
    if mark.text then pcall(mark.text.SetTextColor, mark.text, M.Unpack(M.color.textDim)) end
    U.HideInfoTooltip()
  end)
  return mark
end

function CC.Button(parent, key, width, onClick)
  local button = U.CreateButton(parent, {
    text = U.L(key), width = width, height = 22, size = M.fontSize.small,
    onClick = onClick,
  })
  table.insert(CC.ui.styled, button)
  return button
end

function CC.Dropdown(parent, width, onChange, name)
  local control = U.CreateDropdown(parent, {
    name = name, width = width, height = 24, rowHeight = 18,
    items = { { text = "", value = 0 } },
    onChange = onChange,
  })
  table.insert(CC.ui.styled, control)
  return control
end

function CC.TextBox(parent, width, placeholder, onChange)
  local box = U.CreateSearchBox(parent, {
    placeholder = U.L(placeholder), onChange = onChange, noIcon = true,
  })
  if box then
    box:SetWidth(width)
    U.PaintSearchBox(box)
  end
  return box
end

function CC.BuildRuleRow(body, index)
  local row = { index = index }
  local function Rule()
    local cat = CC.Selected()
    return cat and cat.rules[index]
  end

  row.negate = U.CreateCheckbox(body, {
    text = U.L("CUSTOMCAT_NOT"), textWidth = 30,
    onChange = function(value)
      CC.Edit(function(cat)
        if cat.rules[index] then cat.rules[index].negate = value and true or false end
      end)
    end,
  })
  table.insert(CC.ui.styled, row.negate)

  local kinds = {}
  local i
  for i = 1, table.getn(CC.kinds) do
    kinds[i] = { text = U.L(CC.kinds[i].label), value = CC.kinds[i].id }
  end
  row.kind = CC.Dropdown(body, 150, function(value)
    CC.Edit(function(cat)
      local old = cat.rules[index]
      local rule = CC.DefaultRule(value)
      if old then rule.negate = old.negate end
      cat.rules[index] = rule
    end)
    CC.Refresh()
  end)
  row.kind.SetItems(kinds)

  row.value = CC.Dropdown(body, 170, function(value)
    CC.Edit(function(cat)
      local rule = cat.rules[index]
      if not rule then return end
      rule.value = value
      if CC.kindById[rule.kind].value == "subtype" then
        local subs = CC.SubtypeItems(value)
        rule.value2 = subs[1] and subs[1].value or nil
      end
    end)
    CC.Refresh()
  end)
  row.value2 = CC.Dropdown(body, 110, function(value)
    CC.Edit(function(cat)
      if cat.rules[index] then cat.rules[index].value2 = value end
    end)
  end)
  row.text = CC.TextBox(body, 170, "CUSTOMCAT_VALUE", function(text)
    local clean = CC.CleanText(text)
    CC.Edit(function(cat)
      if cat.rules[index] then cat.rules[index].text = clean end
    end)
  end)
  row.remove = CC.Button(body, "CUSTOMCAT_REMOVE", 24, function()
    CC.Edit(function(cat) table.remove(cat.rules, index) end)
    CC.Refresh()
  end)
  row.Rule = Rule
  return row
end

-- Rule rows are built the first time a category needs that many: every row
-- built is re-resolved on each move of the settings window, shown or not
-- (settingsdrill, 2026-11-26). Styled on its own, as the editor's first
-- controls were by U.BuildBagCustomCategoryEditor.
function CC.RuleRow(index)
  local ui = CC.ui
  if ui.rows[index] then return ui.rows[index] end
  local first = table.getn(ui.styled) + 1
  ui.rows[index] = CC.BuildRuleRow(ui.body, index)
  if type(U.StyleGameSettingsWidgets) == "function" then
    local added = {}
    local i
    for i = first, table.getn(ui.styled) do table.insert(added, ui.styled[i]) end
    U.StyleGameSettingsWidgets(added, true)
  end
  return ui.rows[index]
end

function CC.LayoutRuleRow(row, y)
  local ui = CC.ui
  local rule = row.Rule()
  local shown = rule ~= nil
  CC.SetShown(row.negate, shown)
  CC.SetShown(row.kind, shown)
  CC.SetShown(row.remove, shown)
  local kind = rule and CC.kindById[rule.kind]
  local valueKind = kind and kind.value
  local isText = valueKind == "text" or valueKind == "number"
  local isMenu = valueKind and not isText
  CC.SetShown(row.value, isMenu)
  CC.SetShown(row.value2, valueKind == "subtype")
  if row.text then CC.SetShown(row.text, isText) end
  if not shown then return end

  row.negate.SetPoint("LEFT", ui.body, "TOPLEFT", 0, y - 12)
  row.negate.SetValue(rule.negate)
  row.kind.SetPoint("TOPLEFT", ui.body, "TOPLEFT", 48, y)
  row.kind.SetValue(rule.kind, false)
  row.remove:ClearAllPoints()
  row.remove:SetPoint("TOPLEFT", ui.body, "TOPLEFT", 434, y - 1)

  if isMenu then
    local items
    if valueKind == "type" or valueKind == "subtype" then
      items = CC.TypeItems(rule.value)
    else
      items = CC.ValueItems(valueKind)
    end
    row.value.SetItems(items, rule.value)
    pcall(row.value.button.SetWidth, row.value.button,
          valueKind == "subtype" and 110 or 170)
    row.value.SetPoint("TOPLEFT", ui.body, "TOPLEFT", 204, y)
    if valueKind == "subtype" then
      row.value2.SetItems(CC.SubtypeItems(rule.value, rule.value2), rule.value2)
      row.value2.SetPoint("TOPLEFT", ui.body, "TOPLEFT", 318, y)
    end
  elseif isText and row.text then
    row.text:ClearAllPoints()
    row.text:SetPoint("TOPLEFT", ui.body, "TOPLEFT", 204, y - 1)
    U.SetSearchBoxText(row.text, rule.text)
    U.LevelSearchBox(row.text, (tonumber(ui.body:GetFrameLevel()) or 0) + 2)
  end
end

function CC.ItemIcon(index)
  local ui = CC.ui
  local icon = ui.icons[index]
  if icon then return icon end
  icon = CreateFrame("Button", nil, ui.zone)
  icon:SetWidth(CC.ICON)
  icon:SetHeight(CC.ICON)
  U.CreateBackdrop(icon, {})
  pcall(icon.EnableMouse, icon, true)
  icon.art = icon:CreateTexture(nil, "ARTWORK")
  icon.art:SetPoint("TOPLEFT", icon, "TOPLEFT", 1, -1)
  icon.art:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -1, 1)
  pcall(icon.art.SetTexCoord, icon.art, 0.07, 0.93, 0.07, 0.93)
  pcall(icon.RegisterForClicks, icon, "LeftButtonUp", "RightButtonUp")
  icon:SetScript("OnClick", function()
    if CC.DropCursorItem() then return end
    CC.RemoveItem(icon.index)
  end)
  icon:SetScript("OnReceiveDrag", function() CC.DropCursorItem() end)
  icon:SetScript("OnEnter", function()
    U.SetBorderColor(icon, M.Unpack(M.color.accentDim))
    U.ShowInfoTooltip(icon, {
      { icon.itemName or ("#" .. tostring(icon.itemId)), M.color.text },
      { U.L("CUSTOMCAT_REMOVE_ITEM"), M.color.textDim },
    })
  end)
  icon:SetScript("OnLeave", function()
    U.SetBorderColor(icon, M.Unpack(M.color.border))
    U.HideInfoTooltip()
  end)
  ui.icons[index] = icon
  return icon
end

-- Lays the item list out and returns the zone's height.
function CC.LayoutItems(cat)
  local ui = CC.ui
  local perRow = math.floor((U.SETTINGS_PAGE_WIDTH - 8 + CC.ICON_GAP) /
                            (CC.ICON + CC.ICON_GAP))
  local count = table.getn(cat.items)
  local i
  for i = 1, count do
    local icon = CC.ItemIcon(i)
    local id = cat.items[i]
    local info = CC.Info("item:" .. id .. ":0:0:0")
    icon.index = i
    icon.itemId = id
    icon.itemName = info and info.name or nil
    icon.art:SetTexture((info and info.texture) or "Interface\\Icons\\INV_Misc_QuestionMark")
    local column = math.mod(i - 1, perRow)
    local line = math.floor((i - 1) / perRow)
    icon:ClearAllPoints()
    icon:SetPoint("TOPLEFT", ui.zone, "TOPLEFT", 4 + column * (CC.ICON + CC.ICON_GAP),
                  -4 - line * (CC.ICON + CC.ICON_GAP))
    icon:Show()
  end
  for i = count + 1, table.getn(ui.icons) do ui.icons[i]:Hide() end
  if ui.zoneHint then
    if count == 0 then ui.zoneHint:Show() else ui.zoneHint:Hide() end
  end
  local lines = math.max(1, math.ceil(count / perRow))
  return 8 + lines * CC.ICON + (lines - 1) * CC.ICON_GAP
end

function CC.BuildBody(parent)
  local ui = CC.ui
  local body = CreateFrame("Frame", "UnrealUISettingsCustomCatBody", parent)
  body:SetWidth(U.SETTINGS_PAGE_WIDTH)
  body:SetHeight(1)
  ui.body = body

  ui.nameLabel = CC.Label(body, "CUSTOMCAT_NAME")
  ui.name = CC.TextBox(body, 200, "CUSTOMCAT_NAME", function(text)
    local clean = CC.CleanText(text)
    CC.Edit(function(cat) cat.name = clean end)
    CC.RefreshPicker()
  end)

  ui.priorityLabel = CC.Label(body, "CUSTOMCAT_PRIORITY")
  ui.priorityHelp = CC.HelpMark(body, "CUSTOMCAT_PRIORITY", "CUSTOMCAT_PRIORITY_TIP")
  ui.priority = U.CreateSlider(body, {
    text = "", width = 200, min = 1, max = 100, step = 1, value = 50,
    onChange = function(value)
      if ui.loading then return end
      CC.Edit(function(cat) cat.priority = math.floor(tonumber(value) or 50) end)
    end,
  })
  table.insert(ui.styled, ui.priority)

  ui.matchLabel = CC.Label(body, "CUSTOMCAT_MATCH")
  ui.matchHelp = CC.HelpMark(body, "CUSTOMCAT_MATCH", "CUSTOMCAT_MATCH_TIP")
  ui.match = CC.Dropdown(body, 200, function(value)
    CC.Edit(function(cat) cat.mode = value end)
  end, "UnrealUISettingsCustomCatMatch")
  ui.match.SetItems({
    { text = U.L("CUSTOMCAT_MATCH_ALL"), value = "all" },
    { text = U.L("CUSTOMCAT_MATCH_ANY"), value = "any" },
  })

  ui.rulesLabel = CC.Label(body, "CUSTOMCAT_RULES", M.color.accent)
  ui.rulesHelp = CC.HelpMark(body, "CUSTOMCAT_RULES", "CUSTOMCAT_RULES_TIP")
  ui.addRule = CC.Button(body, "CUSTOMCAT_ADD_RULE", 110, function()
    CC.Edit(function(cat)
      if table.getn(cat.rules) < CC.MAX_RULES then
        table.insert(cat.rules, CC.DefaultRule("name"))
      end
    end)
    CC.Refresh()
  end)

  ui.itemsLabel = CC.Label(body, "CUSTOMCAT_ITEMS", M.color.accent)
  ui.itemsHint = U.CreateSettingsLabel(body, {
    size = M.fontSize.small, color = M.color.textDim,
    inherits = "GameFontNormalSmall", justify = "LEFT",
    width = U.SETTINGS_PAGE_WIDTH,
  })
  if ui.itemsHint then ui.itemsHint:SetText(U.L("CUSTOMCAT_ITEMS_HINT")) end

  local zone = CreateFrame("Button", "UnrealUISettingsCustomCatItems", body)
  zone:SetWidth(U.SETTINGS_PAGE_WIDTH)
  zone:SetHeight(32)
  U.CreateBackdrop(zone, {})
  pcall(zone.EnableMouse, zone, true)
  pcall(zone.RegisterForClicks, zone, "LeftButtonUp")
  zone:SetScript("OnClick", function() CC.DropCursorItem() end)
  zone:SetScript("OnReceiveDrag", function() CC.DropCursorItem() end)
  ui.zone = zone
  ui.zoneHint = U.CreateLabel(zone, {
    size = M.fontSize.small, color = M.color.textDim,
    inherits = "GameFontDisableSmall", justify = "CENTER",
  })
  if ui.zoneHint then
    ui.zoneHint:SetPoint("CENTER", zone, "CENTER", 0, 0)
    ui.zoneHint:SetText(U.L("CUSTOMCAT_ITEMS_DROP"))
  end

  ui.idBox = CC.TextBox(body, 120, "CUSTOMCAT_ITEM_ID", nil)
  ui.addId = CC.Button(body, "CUSTOMCAT_ADD_ID", 80, function()
    local id = tonumber(U.SearchBoxText(ui.idBox))
    if ui.idBox then U.ResetSearchBox(ui.idBox) end
    if id then CC.AddItem(id) end
  end)
end

-- Sits right after the label's text, inside the label's 86 px column.
function CC.PlaceHelp(mark, label, y)
  if not mark then return end
  local x = 70
  if label then
    local ok, width = pcall(label.GetStringWidth, label)
    width = ok and tonumber(width) or nil
    if width and width > 0 then x = math.min(width + 1, 72) end
  end
  mark:ClearAllPoints()
  mark:SetPoint("LEFT", CC.ui.body, "TOPLEFT", x, y)
end

-- Places every body control from the top down; returns the body's height.
function CC.LayoutBody(cat)
  local ui = CC.ui
  local body = ui.body
  local y = 0
  local function Row(label, offset)
    if label then
      label:ClearAllPoints()
      label:SetPoint("LEFT", body, "TOPLEFT", 0, y - (offset or 12))
    end
  end

  Row(ui.nameLabel)
  if ui.name then
    ui.name:ClearAllPoints()
    ui.name:SetPoint("LEFT", body, "TOPLEFT", 90, y - 12)
    U.SetSearchBoxText(ui.name, cat.name)
    U.LevelSearchBox(ui.name, (tonumber(body:GetFrameLevel()) or 0) + 2)
  end
  y = y - 34

  Row(ui.priorityLabel, 6)
  CC.PlaceHelp(ui.priorityHelp, ui.priorityLabel, y - 6)
  ui.priority.SetPoint("LEFT", body, "TOPLEFT", 90, y - 6)
  ui.loading = true
  ui.priority.SetValue(cat.priority)
  ui.loading = false
  y = y - 40

  Row(ui.matchLabel)
  CC.PlaceHelp(ui.matchHelp, ui.matchLabel, y - 12)
  ui.match.SetPoint("LEFT", body, "TOPLEFT", 90, y - 12)
  ui.match.SetValue(cat.mode, false)
  y = y - 36

  Row(ui.rulesLabel, 8)
  CC.PlaceHelp(ui.rulesHelp, ui.rulesLabel, y - 8)
  y = y - 20
  local i
  for i = 1, CC.MAX_RULES do
    if cat.rules[i] then
      CC.LayoutRuleRow(CC.RuleRow(i), y)
      y = y - 30
    elseif ui.rows[i] then
      CC.LayoutRuleRow(ui.rows[i], y)
    end
  end
  ui.addRule:ClearAllPoints()
  ui.addRule:SetPoint("TOPLEFT", body, "TOPLEFT", 48, y - 2)
  if table.getn(cat.rules) >= CC.MAX_RULES then ui.addRule:Disable() else ui.addRule:Enable() end
  y = y - 40

  Row(ui.itemsLabel, 8)
  y = y - 18
  if ui.itemsHint then
    ui.itemsHint:ClearAllPoints()
    ui.itemsHint:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
    -- The hint wraps per language; one or two lines are reserved.
    local height = tonumber(ui.itemsHint:GetHeight()) or 12
    y = y - math.max(26, math.min(40, height)) - 6
  end
  ui.zone:ClearAllPoints()
  ui.zone:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
  local zoneHeight = CC.LayoutItems(cat)
  ui.zone:SetHeight(math.max(32, zoneHeight))
  y = y - math.max(32, zoneHeight) - 8

  if ui.idBox then
    ui.idBox:ClearAllPoints()
    ui.idBox:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
    U.LevelSearchBox(ui.idBox, (tonumber(body:GetFrameLevel()) or 0) + 2)
  end
  ui.addId:ClearAllPoints()
  ui.addId:SetPoint("TOPLEFT", body, "TOPLEFT", 126, y)
  y = y - 30

  return -y
end

function CC.RefreshPicker()
  local ui = CC.ui
  if not ui.pick then return end
  local list = CC.Store().list
  local items = {}
  local i
  for i = 1, table.getn(list) do
    local cat = list[i]
    if CC.Normalise(cat) then
      table.insert(items, { text = CC.DisplayName(cat), value = cat.id })
    end
  end
  if not CC.Find(ui.selected or -1) then
    ui.selected = items[1] and items[1].value or nil
  end
  if table.getn(items) == 0 then
    items = { { text = U.L("CUSTOMCAT_NONE"), value = 0 } }
  end
  ui.pick.SetItems(items, ui.selected or 0)
  local full = table.getn(list) >= CC.MAX_CATEGORIES
  if full then ui.new:Disable() else ui.new:Enable() end
  if ui.selected and not full then ui.copy:Enable() else ui.copy:Disable() end
  if ui.selected then ui.delete:Enable() else ui.delete:Disable() end
end

-- The picker bar hangs on the host, past the header title and the hint, not
-- on the hint itself: everything in this editor sits below the bar, and a
-- FontString in that chain is re-measured for each of them on every move of
-- the page (U.SettingsDescriptionDrop, core/widgets.lua). The title is the
-- section header's fixed-height label.
function CC.PlaceBar()
  local ui = CC.ui
  if not ui.bar or not ui.host then return end
  local title = ui.header and ui.header.title
  local titleHeight = 18
  if title then
    local ok, height = pcall(title.GetHeight, title)
    if ok and tonumber(height) and height > 0 then titleHeight = height end
  end
  ui.bar:ClearAllPoints()
  ui.bar:SetPoint("TOPLEFT", ui.host, "TOPLEFT", 0,
                  -(titleHeight + U.SettingsDescriptionDrop(ui.hint) + 12))
end

function CC.Refresh()
  local ui = CC.ui
  if not ui.body then return end
  CC.PlaceBar()
  CC.RefreshPicker()
  local cat = CC.Selected()
  if cat then
    CC.Normalise(cat)
    ui.body:Show()
    ui.body:SetHeight(math.max(1, CC.LayoutBody(cat)))
  else
    ui.body:Hide()
  end
  if type(U.RelayoutIntegratedSettings) == "function" then
    U.RelayoutIntegratedSettings()
  end
end

-- Builds the editor under `anchor` on the Bags settings page. Returns the
-- page widgets (each a direct child of `parent`, so the page measures and
-- toggles them) and the page refresh.
function U.BuildBagCustomCategoryEditor(parent, anchor)
  local ui = CC.ui
  if ui.handle then return ui.handle end
  if not parent or not anchor then return nil end

  local host = CreateFrame("Frame", "UnrealUISettingsCustomCats", parent)
  host:SetWidth(U.SETTINGS_PAGE_WIDTH)
  host:SetHeight(20)
  host:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -24)
  ui.host = host

  ui.header = U.CreateSectionHeader(host, {
    text = U.L("SETTINGS_CUSTOMCAT_TITLE"),
    width = U.SETTINGS_PAGE_WIDTH,
    y = 0,
  })
  ui.hint = U.CreateSettingsLabel(host, {
    size = M.fontSize.small, color = M.color.textDim,
    inherits = "GameFontNormalSmall", justify = "LEFT",
    width = U.SETTINGS_PAGE_WIDTH,
  })
  local hintAnchor = ui.header.title or host
  if ui.hint then
    U.AnchorSettingsDescription(ui.hint, hintAnchor)
    ui.hint:SetText(U.L("SETTINGS_CUSTOMCAT_HINT"))
  end

  local bar = CreateFrame("Frame", "UnrealUISettingsCustomCatBar", parent)
  bar:SetWidth(U.SETTINGS_PAGE_WIDTH)
  bar:SetHeight(28)
  ui.bar = bar
  CC.PlaceBar()

  ui.pick = CC.Dropdown(bar, 200, function(value)
    ui.selected = value ~= 0 and value or nil
    CC.Refresh()
  end, "UnrealUISettingsCustomCatPick")
  ui.pick.SetPoint("LEFT", bar, "LEFT", 0, 0)
  ui.new = CC.Button(bar, "CUSTOMCAT_NEW", 70, CC.New)
  ui.new:SetPoint("LEFT", bar, "LEFT", 208, 0)
  ui.copy = CC.Button(bar, "CUSTOMCAT_COPY", 70, CC.Copy)
  ui.copy:SetPoint("LEFT", ui.new, "RIGHT", 4, 0)
  ui.delete = CC.Button(bar, "CUSTOMCAT_DELETE", 70, CC.Delete)
  ui.delete:SetPoint("LEFT", ui.copy, "RIGHT", 4, 0)

  CC.BuildBody(parent)
  ui.body:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -10)

  -- Art only: these controls are laid out at their own compact widths.
  if type(U.StyleGameSettingsWidgets) == "function" then
    U.StyleGameSettingsWidgets(ui.styled, true)
  end

  ui.handle = {
    widgets = { host, ui.header, ui.hint, bar, ui.body },
    Refresh = CC.Refresh,
    -- The page places the editor on one of its controls (a frame), offset
    -- past that control's description.
    Place = function(anchor, y)
      if not anchor then return end
      host:ClearAllPoints()
      host:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, tonumber(y) or -24)
    end,
  }
  return ui.handle
end
