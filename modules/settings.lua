-- unrealUI :: modules/settings.lua
--
-- The settings window behind /uui and the minimap button.
--
-- Layout follows the reference design: the addon name and version across the
-- top, a category list down the left side where a group can be collapsed to
-- hide its pages, and the selected page filling the rest. The accent colour
-- (#f5ae0a, core/media.lua) marks headings, groups and the selected row.
--
-- It is still not a config framework. Profile persistence belongs to
-- core/config.lua, and there is no general schema or data binding: a module
-- registers a page, builds its own controls with
-- core/widgets.lua, and owns its own values. This file only decides what is on
-- screen.
--
-- knowledge.json / rendering.parent_alpha_not_propagated: nothing here relies
-- on a parent's visibility reaching its children. Every region is toggled by
-- hand, which is what the per-page widget lists are for.

if not UnrealUI then return end -- mobile client: see core/init.lua
local U = UnrealUI
local M = U.media

local S = U.RegisterModule("settings")

local PANEL_WIDTH = 700
-- Content area is PANEL_HEIGHT less the header and footer, and the fullest
-- page in the addon (Unit Frames: party, power ticks, combo placement, auras,
-- dispel types and colours) is what sets the floor. Every other page simply
-- gains bottom margin.
local PANEL_HEIGHT = 704
local SIDEBAR_WIDTH = 168
local ROW_HEIGHT = 18
local ROW_GAP = 1
local HEADER_HEIGHT = 46
local FOOTER_HEIGHT = 46

local panel, sidebar, content
local entries = {}     -- ordered: { kind, id, label, build, parent, expanded, ... }
local rows = {}        -- sidebar row button pool
local activePage       -- entry currently shown in the content area
local focusedId        -- id of the single row (page or expanded group, at any
                        -- depth) currently carrying the accent highlight

local RenderSidebar    -- forward declarations; rows and pages call each other
local SelectPage
local OpenStandaloneSettings

-- The unified Game Settings window uses the same registered pages rather than
-- maintaining a second settings schema. It supplies the outer category list;
-- this state owns only the scrollable page canvas inside that window.
-- Sibling addons' pages keep the width they were authored for and are scaled
-- to fit the page box; Unreal UI's own pages are laid out to fit it at full
-- size (U.SETTINGS_PAGE_WIDTH, core/widgets.lua). See IntegratedWidthFor.
local LEGACY_PAGE_WIDTH = PANEL_WIDTH - SIDEBAR_WIDTH - 24

local integrated = {
  width = LEGACY_PAGE_WIDTH,
  height = PANEL_HEIGHT - HEADER_HEIGHT - FOOTER_HEIGHT,
  offset = 0,
  -- Every UnrealUI and Unreal Quest page sits this far left of the host box,
  -- closer to the category list (user request, 2026-09-22: 10 left). The
  -- scroll frame moves rather than the canvas, so the stepper pad inside the
  -- sheet is not clipped.
  shiftX = -10,
  -- How far a page may grow past its authored width to fill the box. 1 on
  -- desktop; on the mobile client the window is fullscreen (modules/
  -- gamesettings.lua gs.FitMobileScreen) and pages grow for touch-sized
  -- controls and text (user request, 2026-12-03).
  maxScale = U.mobile and 1.35 or 1,
}

-- ---------------------------------------------------------------------------
-- Visibility helpers
-- ---------------------------------------------------------------------------
local function SetShown(region, show)
  if not region then return end

  if type(region.uuiSetShown) == "function" then
    region.uuiSetShown(show)
    return
  end

  -- Composite controls from core/widgets.lua are a plain table of parts rather
  -- than a frame, so they are toggled through the list they carry.
  if region.uuiParts then
    local i
    for i = 1, table.getn(region.uuiParts) do
      SetShown(region.uuiParts[i], show)
    end
    return
  end

  if show then region:Show() else region:Hide() end
  if region.label then
    if show then region.label:Show() else region.label:Hide() end
  end
end

local function SetListShown(list, show)
  if type(list) ~= "table" then return end
  local i
  for i = 1, table.getn(list) do SetShown(list[i], show) end
end

-- ---------------------------------------------------------------------------
-- Registration
-- ---------------------------------------------------------------------------
local function FindEntry(id)
  local i
  for i = 1, table.getn(entries) do
    if entries[i].id == id then return entries[i], i end
  end
  return nil
end

-- A collapsible heading in the category list. Groups hold pages; they have no
-- content of their own and clicking one expands or collapses it.
--
-- options  { after = "<entry id>", defaultPage = "<page id>",
--            icon = "<extensionless texture path>" }.
--          after places the group like RegisterSettingsTab's option does;
--          defaultPage is opened whenever a click expands the group.
function U.RegisterSettingsGroup(id, label, options)
  if type(id) ~= "string" then
    U.Error("RegisterSettingsGroup requires an id")
    return nil
  end
  if FindEntry(id) then
    U.Error("settings entry already registered: " .. id)
    return nil
  end

  local entry = {
    kind = "group",
    id = id,
    label = label or id,
    -- Open by default, and each group opens and closes on its own; no
    -- accordion (user request, 2026-09-23).
    expanded = true,
  }

  options = options or {}
  entry.defaultPage = options.defaultPage
  entry.icon = options.icon

  local afterIndex
  if options.after then
    local _, index = FindEntry(options.after)
    afterIndex = index
  end

  -- Same default placement as RegisterSettingsTab: slot in ahead of profiles
  -- so a group registered after it (e.g. action bar options, whose OnInit
  -- runs later in module order) doesn't end up stranded past its own pages.
  local _, profilesIndex = FindEntry("profiles")
  if afterIndex then
    table.insert(entries, afterIndex + 1, entry)
  elseif profilesIndex then
    table.insert(entries, profilesIndex, entry)
  else
    table.insert(entries, entry)
  end

  if panel then RenderSidebar() end
  return entry
end

-- id       stable key
-- label    row text
-- build    build(content) -> widgets[, refresh]
--          widgets is the array of regions shown with the page; refresh, when
--          returned, runs every time the page is opened.
-- options  { parent = "<group id>", after = "<entry id>", muted = true,
--            tooltip = "...", icon = "<extensionless texture path>",
--            pinned = { height = <units>, build = function(parent) -> widgets } }.
--          Muted pages remain selectable so they can explain why their normal
--          controls are unavailable; only their sidebar presentation changes.
--          pinned: a band of that height above the page that stays put while
--          the page scrolls beneath it (the Game Settings canvas only; the
--          standalone fallback window does not scroll and does not draw it).
function U.RegisterSettingsTab(id, label, build, options)
  if type(id) ~= "string" or type(build) ~= "function" then
    U.Error("RegisterSettingsTab requires an id and a build function")
    return nil
  end
  if FindEntry(id) then
    U.Error("settings entry already registered: " .. id)
    return nil
  end

  options = options or {}

  local entry = {
    kind = "page",
    id = id,
    label = label or id,
    build = build,
    parent = options.parent,
    muted = options.muted and true or false,
    tooltip = options.tooltip,
    icon = options.icon,
    pinned = type(options.pinned) == "table" and
             type(options.pinned.build) == "function" and options.pinned or nil,
  }
  local afterIndex
  if options.after then
    local _, index = FindEntry(options.after)
    afterIndex = index
  end

  if afterIndex then
    table.insert(entries, afterIndex + 1, entry)
  elseif id ~= "profiles" and id ~= "unrealquest" then
    -- Profiles stays the last built-in page; anything registering without an
    -- explicit "after" slots in ahead of it instead of past it. UnrealQuest's
    -- tab (registered late, via host polling from the sibling addon) is the
    -- one entry meant to land after profiles, so it keeps the plain append.
    local _, profilesIndex = FindEntry("profiles")
    if profilesIndex then
      table.insert(entries, profilesIndex, entry)
    else
      table.insert(entries, entry)
    end
  else
    table.insert(entries, entry)
  end

  if panel then RenderSidebar() end
  return entry
end

-- ---------------------------------------------------------------------------
-- Category list
--
-- Rows are a reused pool: expanding a group re-labels and re-points the rows it
-- needs and hides the rest, so collapsing never leaves an orphan button behind.
-- ---------------------------------------------------------------------------
local function VisibleEntries()
  local visible, i = {}, nil

  for i = 1, table.getn(entries) do
    local entry = entries[i]
    if entry.kind == "group" then
      table.insert(visible, entry)
    elseif not entry.parent then
      table.insert(visible, entry)
    else
      local parent = FindEntry(entry.parent)
      if parent and parent.expanded then table.insert(visible, entry) end
    end
  end

  return visible
end

local function StyleRow(row, entry, selected)
  local text = entry.label
  local color = M.color.text

  if entry.kind == "group" then
    -- Groups read as headings: white text plus the expand indicator on the
    -- right, which is the only thing in the list that is not a page. Like a
    -- selected page, a focused (expanded) group switches to accent text.
    color = selected and M.color.accent or M.color.text
    if row.indicator then
      row.indicator:SetText(entry.expanded and "-" or "+")
      row.indicator:Show()
    end
  else
    if entry.muted then
      color = M.color.textDim
      if row.indicator then
        row.indicator:SetText("x")
        row.indicator:Show()
      end
    else
      if row.indicator then row.indicator:Hide() end
      if selected then color = M.color.accent end
    end
  end

  if row.label then
    row.label:SetText(text)
    pcall(row.label.SetTextColor, row.label, M.Unpack(color))
  end

  row.selected = selected and true or false
  if row.selected then
    U.SetBackgroundColor(row, M.Unpack(M.color.accentFill))
  else
    U.SetBackgroundColor(row, 0, 0, 0, 0)
  end
end

local function CreateRow(index)
  local row = U.CreateButton(sidebar, {
    name = "UnrealUISettingsRow" .. index,
    text = "",
    width = SIDEBAR_WIDTH - 12,
    height = ROW_HEIGHT,
    border = false,
  })

  -- The row's own label is left-aligned and indented per level, which
  -- U.CreateButton's centred label cannot do, so it is replaced here.
  if row.label then
    row.label:ClearAllPoints()
    row.label:SetPoint("LEFT", row, "LEFT", 8, -1)
    pcall(row.label.SetWidth, row.label, SIDEBAR_WIDTH - 44)
    pcall(row.label.SetJustifyH, row.label, "LEFT")
  end

  row.indicator = U.CreateLabel(row, {
    size = M.fontSize.small,
    color = M.color.accent,
    inherits = "GameFontNormalSmall",
  })
  if row.indicator then
    row.indicator:SetPoint("RIGHT", row, "RIGHT", -8, 0)
  end

  -- A borderless row has no outline to highlight, so hover is carried by the
  -- fill. The selected row keeps its accent fill and ignores hover.
  row:SetScript("OnEnter", function()
    if not row.selected then U.SetBackgroundColor(row, 1, 1, 1, 0.07) end

    local entry = row.entry
    if not entry or type(entry.tooltip) ~= "string" or entry.tooltip == "" then
      return
    end
    local tooltip = U.G("GameTooltip")
    if not tooltip then return end
    pcall(tooltip.SetOwner, tooltip, row, "ANCHOR_RIGHT")
    pcall(tooltip.SetText, tooltip, entry.tooltip)
    pcall(tooltip.Show, tooltip)
  end)
  row:SetScript("OnLeave", function()
    if not row.selected then U.SetBackgroundColor(row, 0, 0, 0, 0) end
    local tooltip = U.G("GameTooltip")
    if tooltip then pcall(tooltip.Hide, tooltip) end
  end)

  rows[index] = row
  return row
end

RenderSidebar = function()
  if not sidebar then return end

  local visible = VisibleEntries()
  local i

  for i = 1, table.getn(visible) do
    local entry = visible[i]
    local row = rows[i] or CreateRow(i)

    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 6,
                 -34 - (i - 1) * (ROW_HEIGHT + ROW_GAP))

    -- Pages under a group sit one indent in, so the list reads as a tree
    -- without needing a second column of art.
    if row.label then
      row.label:ClearAllPoints()
      row.label:SetPoint("LEFT", row, "LEFT", entry.parent and 18 or 8, -1)
      pcall(row.label.SetWidth, row.label,
            SIDEBAR_WIDTH - (entry.parent and 54 or 44))
    end

    row.entry = entry
    row:SetScript("OnClick", function()
      local target = row.entry
      if not target then return end

      if target.kind == "group" then
        -- A group with a default page opens it on expand; SelectPage claims
        -- the highlight and re-renders the list itself.
        local default = not target.expanded and target.defaultPage
                        and FindEntry(target.defaultPage)
        if default and default.kind == "page" then
          target.expanded = true
          SelectPage(default)
          return
        end
        target.expanded = not target.expanded
        -- Only one row is ever highlighted: expanding a group claims the
        -- highlight, collapsing it releases the highlight (rather than
        -- falling back to whatever page used to hold it), and this holds at
        -- any depth for any future nested submenu.
        focusedId = target.expanded and target.id or nil
        RenderSidebar()
      else
        SelectPage(target)
      end
    end)

    StyleRow(row, entry, focusedId ~= nil and focusedId == entry.id)

    row:Show()
    if row.label then row.label:Show() end
    if row.indicator and entry.kind == "group" then row.indicator:Show() end
  end

  -- Hide the tail of the pool left over from a wider list.
  for i = table.getn(visible) + 1, table.getn(rows) do
    local row = rows[i]
    row.entry = nil
    if row.label then row.label:Hide() end
    if row.indicator then row.indicator:Hide() end
    row:Hide()
  end
end

-- ---------------------------------------------------------------------------
-- Pages
-- ---------------------------------------------------------------------------
SelectPage = function(entry)
  if not entry or entry.kind ~= "page" then return end

  local i
  for i = 1, table.getn(entries) do
    local other = entries[i]
    if other ~= entry then SetListShown(other.widgets, false) end
  end

  if not entry.widgets then
    local widgets, refresh = entry.build(content)
    entry.widgets = widgets or {}
    entry.refresh = refresh
  end

  SetListShown(entry.widgets, true)
  if type(entry.refresh) == "function" then entry.refresh() end

  activePage = entry
  focusedId = entry.id
  RenderSidebar()
end

-- Re-runs the shown page's refresh callback so it cannot keep displaying a
-- value that was changed somewhere else. A page is normally refreshed when it
-- is selected; this is for settings a second surface can write while the window
-- is open, which the edit-mode anchor panel is the first of. Pass the page id to
-- refresh only that page.
function U.RefreshSettingsPage(id)
  if not activePage then return false end
  if id and activePage.id ~= id then return false end
  if type(activePage.refresh) ~= "function" then return false end
  activePage.refresh()
  return true
end

-- Opens a page by id, expanding its group first. Modules use this to send the
-- user straight at their own options.
function U.OpenSettingsPage(id)
  local entry = FindEntry(id)
  if not entry or entry.kind ~= "page" then return false end

  if type(U.OpenGameSettings) == "function" and
     type(U.SelectIntegratedSettingsPage) == "function" then
    local scope = U.SettingsEntryScope(entry)
    U.OpenGameSettings(scope)
    U.SelectIntegratedSettingsPage(id, scope)
    if U.gameSettings then
      local gs = U.gameSettings
      if type(gs.LiftIntegrated) == "function" then gs.LiftIntegrated() end
      if type(gs.RenderList) == "function" then gs.RenderList() end
    end
    return true
  end

  if entry.parent then
    local parent = FindEntry(entry.parent)
    if parent then parent.expanded = true end
  end

  U.OpenSettings(true)
  SelectPage(entry)
  return true
end

-- ---------------------------------------------------------------------------
-- Language selector
--
-- Four flat badges in the top-right of the header, opposite the addon name.
-- Not a dropdown: there are only four languages, and a player who has just
-- landed in one they cannot read needs the way back to be visible on screen
-- rather than one click inside a closed control.
--
-- Each registered locale uses its flag from M.languageFlag. The ASCII language
-- code remains the fallback for a future locale whose artwork is not available.
--
-- Changing language does not retranslate what is already on screen: every
-- label in this addon is written once when its page is built. The reload
-- prompt is the same one core/theme.lua's theme switch uses.
-- ---------------------------------------------------------------------------
local LANGUAGE_BUTTON_WIDTH = 18
local LANGUAGE_BUTTON_HEIGHT = 14
local LANGUAGE_BUTTON_GAP = 3
local LANGUAGE_BUTTON_RIGHT_INSET = 14
local LANGUAGE_BUTTON_TOP_INSET = 10

local function LanguageSelectorInset()
  local count = table.getn(U.GetLanguages())
  -- The drag handle is raised above normal header children. Reserve the
  -- selector's full width plus its right margin and one gap, otherwise the
  -- handle intercepts every language-button click.
  return LANGUAGE_BUTTON_RIGHT_INSET +
         count * LANGUAGE_BUTTON_WIDTH + count * LANGUAGE_BUTTON_GAP
end

local languageButtons = {}

local function RefreshLanguageButtons()
  local active = U.GetLanguage()
  local i
  for i = 1, table.getn(languageButtons) do
    local button = languageButtons[i]
    local selected = button.uuiLanguage == active

    -- The flags have no added chrome. Selection is communicated only through
    -- opacity: full for the active language and 30% for the other choices.
    -- SetVertexColor alpha goes through U.SetColor because Texture:SetAlpha
    -- darkens instead of compositing reliably on this client.
    if button.uuiFlag then
      U.SetColor(button.uuiFlag, 1, 1, 1, selected and 1 or 0.3)
    end
    if button.label then
      pcall(button.label.SetTextColor, button.label,
            M.Unpack(selected and M.color.accent or M.color.textDim))
    end
    button.uuiSelected = selected
  end
end

local function BuildLanguageSelector(parent, topInset, namePrefix)
  local languages = U.GetLanguages()
  local count = table.getn(languages)
  local built = {}
  local i

  for i = 1, count do
    local entry = languages[i]

    local button = U.CreateButton(parent, {
      name = (namePrefix or "UnrealUISettingsLanguage") .. entry.code,
      -- A flag texture owns the whole face, so the badge text is dropped for
      -- any code that has artwork.
      text = M.languageFlag[entry.code] and "" or entry.short,
      size = M.fontSize.tiny,
      width = LANGUAGE_BUTTON_WIDTH,
      height = LANGUAGE_BUTTON_HEIGHT,
      background = { 0, 0, 0, 0 },
      border = false,
    })
    button.uuiLanguage = entry.code

    -- Right to left from the header's right edge, so the row keeps the 14px
    -- title inset no matter how many languages are registered. The flags use
    -- a compact 18x14 footprint, twenty percent smaller than the previous size.
    button:SetPoint("TOPRIGHT", parent, "TOPRIGHT",
                    -LANGUAGE_BUTTON_RIGHT_INSET - (count - i) *
                          (LANGUAGE_BUTTON_WIDTH + LANGUAGE_BUTTON_GAP),
                    -(topInset or LANGUAGE_BUTTON_TOP_INSET))

    if M.languageFlag[entry.code] and button.CreateTexture then
      local flag = button:CreateTexture(nil, "ARTWORK")
      flag:SetTexture(M.languageFlag[entry.code])
      flag:SetAllPoints(button)
      button.uuiFlag = flag
    end

    -- Inactive flags brighten to 95% while hovered. The selected flag remains
    -- at 100%, so pointing at it never makes the current choice look weaker.
    button:SetScript("OnEnter", function()
      if button.uuiSelected then return end
      if button.uuiFlag then U.SetColor(button.uuiFlag, 1, 1, 1, 0.95) end
    end)
    button:SetScript("OnLeave", function()
      if button.uuiSelected then return end
      if button.uuiFlag then U.SetColor(button.uuiFlag, 1, 1, 1, 0.3) end
    end)

    button:SetScript("OnClick", function()
      if not U.SetLanguage(entry.code) then return end
      RefreshLanguageButtons()
      -- Deliberately confirmed in the language just chosen. If the client's
      -- font has no glyphs for it the dialog comes up blank, which is the
      -- fastest possible signal that this language will not render -- and the
      -- English flag remains one visible click away.
      U.ShowConfirm({
        owner = "settings.language-reload",
        centered = true,
        text = U.L("SETTINGS_LANGUAGE_CHANGED"),
        detail = U.L("SETTINGS_LANGUAGE_RELOAD", entry.label),
        acceptText = U.L("COMMON_OK_SHORT"),
        cancelText = U.L("COMMON_CLOSE"),
      })
    end)

    table.insert(languageButtons, button)
    table.insert(built, button)
    if type(parent.chrome) == "table" then table.insert(parent.chrome, button) end
  end

  RefreshLanguageButtons()
  return built
end

-- ---------------------------------------------------------------------------
-- Panel
-- ---------------------------------------------------------------------------
local function HideContents()
  if not panel then return end

  -- A colour picker (core/widgets.lua) would otherwise leave its dialog open
  -- over a page that is about to be torn down, with callbacks still pointing
  -- at the hidden control. Closing without accepting also restores whatever
  -- colour was live-previewed, so an abandoned edit does not silently stick.
  if type(U.CloseColorPicker) == "function" then U.CloseColorPicker(false) end

  SetListShown(panel.chrome, false)

  local i
  for i = 1, table.getn(rows) do
    if rows[i].label then rows[i].label:Hide() end
    if rows[i].indicator then rows[i].indicator:Hide() end
    rows[i]:Hide()
  end
  for i = 1, table.getn(entries) do SetListShown(entries[i].widgets, false) end

  sidebar:Hide()
  content:Hide()
end

local function Hide()
  if not panel then return end

  HideContents()
  panel:Hide()
end

local function Build()
  panel = U.CreatePanel(UIParent, {
    name = "UnrealUISettings",
    width = PANEL_WIDTH,
    height = PANEL_HEIGHT,
  })
  panel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  pcall(panel.SetFrameStrata, panel, "HIGH")
  U.MakeWindowDraggable("settings", panel,
                         { headerHeight = HEADER_HEIGHT,
                           headerInset = LanguageSelectorInset() })

  panel.chrome = {}

  -- WORKING_SOURCE: UnrealPfUI and unrealUI's own bag window use
  -- UISpecialFrames for Escape-to-close. The panel owns child visibility
  -- explicitly, so cover direct client hides as well as the Close button.
  local special = U.G("UISpecialFrames")
  if type(special) == "table" then
    table.insert(special, "UnrealUISettings")
  end
  panel:SetScript("OnHide", function() HideContents() end)

  panel.title = U.CreateLabel(panel, {
    size = M.fontSize.large,
    color = { 1, 1, 1, 1 },
    inherits = "GameFontNormal",
    justify = "LEFT",
  })
  if panel.title then
    panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -14)
    panel.title:SetText("Unreal")
    table.insert(panel.chrome, panel.title)
  end

  panel.titleUI = U.CreateLabel(panel, {
    size = M.fontSize.large,
    color = M.color.accent,
    inherits = "GameFontNormal",
    justify = "LEFT",
  })
  if panel.titleUI then
    panel.titleUI:SetPoint("LEFT", panel.title, "RIGHT", 4, 0)
    panel.titleUI:SetText("UI")
    table.insert(panel.chrome, panel.titleUI)
  end

  panel.version = U.CreateLabel(panel, {
    size = M.fontSize.small,
    color = M.color.textDim,
    inherits = "GameFontNormalSmall",
  })
  if panel.version then
    panel.version:SetPoint("LEFT", panel.titleUI or panel.title, "RIGHT", 8, -1)
    panel.version:SetText("v" .. U.version)
    table.insert(panel.chrome, panel.version)
  end

  BuildLanguageSelector(panel)

  local rule = U.CreateRule(panel, { color = M.color.accentDim })
  if rule then
    rule:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -(HEADER_HEIGHT - 12))
    rule:SetWidth(PANEL_WIDTH - 24)
    table.insert(panel.chrome, rule)
  end

  sidebar = U.CreatePanel(panel, {
    name = "UnrealUISettingsSidebar",
    width = SIDEBAR_WIDTH,
    height = PANEL_HEIGHT - HEADER_HEIGHT - FOOTER_HEIGHT,
    background = { 0.03, 0.03, 0.03, 0.90 },
  })
  sidebar:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -HEADER_HEIGHT)

  -- Edit mode is a primary action rather than a setting, so it remains at the
  -- top of the menu no matter which settings page is selected.
  sidebar.move = U.CreateButton(sidebar, {
    name = "UnrealUISettingsMove",
    text = U.L("SETTINGS_MOVE_UI"),
    width = SIDEBAR_WIDTH - 12,
    height = 22,
    onClick = function()
      -- The window would sit on top of the edit panel and the frames being
      -- placed, so opening edit mode closes it.
      Hide()
      U.UnlockUI()
    end,
  })
  sidebar.move:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 6, -6)
  table.insert(panel.chrome, sidebar.move)

  -- The content frame is a positioning anchor. Its children are toggled through
  -- the owning page's widget list, never through this frame.
  content = CreateFrame("Frame", "UnrealUISettingsContent", panel)
  content:SetPoint("TOPLEFT", sidebar, "TOPRIGHT", 12, 0)
  content:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -12, FOOTER_HEIGHT)

  panel.close = U.CreateButton(panel, {
    name = "UnrealUISettingsClose",
    text = U.L("COMMON_CLOSE"),
    width = 100,
    height = 24,
    onClick = function() Hide() end,
  })
  panel.close:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -12, 12)
  table.insert(panel.chrome, panel.close)

  panel:Hide()
  sidebar:Hide()
  content:Hide()
  SetListShown(panel.chrome, false)
end

-- Closes the window without toggling it back open. A mode that takes over the
-- screen (modules/quickbind.lua) uses this rather than U.OpenSettings, which
-- would reopen an already-closed panel.
function U.CloseSettings()
  if type(U.CloseGameSettings) == "function" and U.gameSettings and
     U.gameSettings.active and U.gameSettings.active.settings then
    U.CloseGameSettings()
    return
  end
  Hide()
end

-- Single entry point: /uui and the minimap button both call this, so they can
-- never diverge (see core/commands.lua). keepOpen skips the toggle, which is
-- what U.OpenSettingsPage needs.
OpenStandaloneSettings = function(keepOpen)
  if not panel then Build() end

  local ok, shown = pcall(panel.IsShown, panel)
  if ok and shown then
    if keepOpen then return end
    Hide()
    return
  end

  panel:Show()
  sidebar:Show()
  content:Show()
  SetListShown(panel.chrome, true)

  RenderSidebar()

  -- Open on the last page used, or on the first page in the list.
  if activePage then
    SelectPage(activePage)
  else
    local i
    for i = 1, table.getn(entries) do
      if entries[i].kind == "page" then
        SelectPage(entries[i])
        return
      end
    end
  end
end

function U.OpenSettings(keepOpen)
  if type(U.OpenGameSettings) ~= "function" then
    OpenStandaloneSettings(keepOpen)
    return
  end

  local gs = U.gameSettings
  if not keepOpen and gs and gs.panel and gs.active and
     gs.active.settings then
    local shown = false
    pcall(function() shown = gs.panel:IsShown() and true or false end)
    if shown then
      U.CloseGameSettings()
      return
    end
  end
  Hide()
  U.OpenGameSettings("unrealui")
end

-- ---------------------------------------------------------------------------
-- Unified Game Settings canvas
-- ---------------------------------------------------------------------------

-- The Game Settings window lists these entries under one category per addon
-- (user requests, 2026-09-22 and 2026-10-01): a sibling addon's group --
-- registered as "unrealquest", "unrealmap", "warfront" or "homefront" -- and its
-- pages form that addon's own category; everything else is "Unreal UI". The group itself
-- is not a row there: its category header already names it, so its pages sit
-- directly beneath.
local SIBLING_SCOPES = { unrealquest = true, unrealmap = true, warfront = true, homefront = true }

function U.SettingsEntryScope(entry)
  if type(entry) == "string" then entry = FindEntry(entry) end
  if not entry then return nil end
  if SIBLING_SCOPES[entry.id] then return entry.id end
  if entry.parent and SIBLING_SCOPES[entry.parent] then return entry.parent end
  return "unrealui"
end

-- Whether any selectable page is registered under a scope; a sibling addon's
-- category exists only while that addon is installed and has registered.
function U.HasIntegratedSettingsScope(scope)
  local i
  for i = 1, table.getn(entries) do
    if entries[i].kind == "page" and
       U.SettingsEntryScope(entries[i]) == (scope or "unrealui") then
      return true
    end
  end
  return false
end

-- Optional branding supplied by a sibling addon through the registration
-- contract. The host keeps no texture path of its own for that addon, so
-- uninstalling it leaves no hard dependency behind.
function U.GetIntegratedSettingsIcon(scope)
  scope = scope or "unrealui"
  local i
  for i = 1, table.getn(entries) do
    local entry = entries[i]
    if U.SettingsEntryScope(entry) == scope and type(entry.icon) == "string"
       and entry.icon ~= "" then
      return entry.icon
    end
  end
  return nil
end

local function IntegratedEntry(id, scope)
  local entry = FindEntry(id)
  if entry and entry.kind == "page" and
     (not scope or U.SettingsEntryScope(entry) == scope) then
    return entry
  end
  return nil
end

local function IntegratedDefault(scope)
  scope = scope or "unrealui"
  if activePage and U.SettingsEntryScope(activePage) == scope then
    return activePage
  end
  local i
  for i = 1, table.getn(entries) do
    if entries[i].kind == "page" and U.SettingsEntryScope(entries[i]) == scope then
      return entries[i]
    end
  end
  return nil
end

-- Navigation rows consumed by modules/gamesettings.lua. Group headings expose
-- their expansion state; the pages beneath them remain the selectable rows.
function U.GetIntegratedSettingsTabs(scope)
  scope = scope or "unrealui"
  local tabs = {}
  local i
  for i = 1, table.getn(entries) do
    local entry = entries[i]
    if SIBLING_SCOPES[scope] then
      if entry.kind == "page" and U.SettingsEntryScope(entry) == scope then
        table.insert(tabs, {
          name = entry.id,
          label = entry.label,
          selected = activePage == entry,
          unavailable = false,
          muted = entry.muted and true or false,
          settings = true,
          indent = 0,
        })
      end
    elseif U.SettingsEntryScope(entry) == scope then
      if entry.kind == "group" then
        table.insert(tabs, {
          name = "settings-group:" .. entry.id,
          label = entry.label,
          unavailable = true,
          settingsHeader = true,
          settingsGroup = entry.id,
          collapsed = not entry.expanded,
        })
      elseif entry.kind == "page" then
        local visible = not entry.parent
        if entry.parent then
          local parent = FindEntry(entry.parent)
          visible = parent and parent.expanded
        end
        if visible then
          table.insert(tabs, {
            name = entry.id,
            label = entry.label,
            selected = activePage == entry,
            unavailable = false,
            muted = entry.muted and true or false,
            settings = true,
            indent = entry.parent and 7 or 0,
          })
        end
      end
    end
  end
  return tabs
end

function U.SetIntegratedSettingsGroupExpanded(id, expanded)
  local entry = FindEntry(id)
  if not entry or entry.kind ~= "group" then return false end
  entry.expanded = expanded and true or false
  return true
end

local function IntegratedPaintArrows()
  if not integrated.bar then return end
  local low, high, value = 0, 0, 0
  pcall(function() low, high = integrated.bar:GetMinMaxValues() end)
  pcall(function() value = integrated.bar:GetValue() end)
  local function Set(suffix, enabled)
    local button = U.G("UnrealUIGameSettingsUIBar" .. suffix)
    if not button then return end
    if enabled then pcall(button.Enable, button) else pcall(button.Disable, button) end
  end
  Set("ScrollUpButton", value > low + 0.5)
  Set("ScrollDownButton", value < high - 0.5)
end

-- The scroll frame never scrolls: its child (integrated.holder) stays at
-- vertical offset 0, and the page is scrolled by re-anchoring the sheet inside
-- it. With SetVerticalScroll, dragging the window made the addon and Unreal
-- Quest pages jump up and down (user report, 2026-09-29): every relayout the
-- move triggers draws a scroll child at its UNSCROLLED position for a frame
-- (knowledge.json / rendering.scroll_child_regions_flash_unscrolled_on_poll).
-- The Video/Sound/Interface list never scrolled its scroll frame either, and
-- did not flicker. The offset is in the sheet's own units, as SetPoint takes.
function integrated.PlaceSheet(value)
  if not integrated.sheet or not integrated.holder then return end
  pcall(integrated.sheet.ClearAllPoints, integrated.sheet)
  pcall(integrated.sheet.SetPoint, integrated.sheet, "TOPLEFT",
        integrated.holder, "TOPLEFT", 0, tonumber(value) or 0)
end

local function SetIntegratedOffset(value)
  local maximum = integrated.maximum or 0
  value = math.max(0, math.min(maximum, tonumber(value) or 0))
  integrated.offset = value
  integrated.PlaceSheet(value)
  if integrated.bar then pcall(integrated.bar.SetValue, integrated.bar, value) end
  IntegratedPaintArrows()
end

-- Mobile finger drag (modules/gamesettings.lua gs.MobileDrag): `units` in the
-- canvas root's own units, positive scrolls the page down. The page moves
-- 1:1 with the finger, so the sheet's fit scale is divided back out.
function U.ScrollIntegratedSettingsBy(units)
  if not integrated.root then return false end
  local scale = tonumber(integrated.scale) or 1
  if scale <= 0 then scale = 1 end
  SetIntegratedOffset((integrated.offset or 0) + (tonumber(units) or 0) / scale)
  return true
end

local function IntegratedLeftPad()
  local gs = U.gameSettings
  if gs and type(gs.DropdownStepperPads) == "function" then
    local left = gs.DropdownStepperPads()
    if tonumber(left) and left > 0 then return left end
  end
  return 30
end

-- The addon's own settings pages share one canvas frame across every category
-- (SelectIntegratedSettingsPage only toggles a page's widgets with
-- SetListShown; the canvas itself is never rebuilt), so integrated.height --
-- a fixed constant sized for the standalone window -- cannot say how tall the
-- CURRENTLY selected page actually is. A short page (Unit Frames > General,
-- user report 2026-09-23) left the range at that constant, so the bar could
-- scroll well past the page's real content into blank space below it.
--
-- Measured the same way gs.Overhang already does for a hosted native panel
-- (modules/gamesettings.lua): only the canvas's DIRECT, currently visible
-- children -- which is exactly what SetListShown toggles -- so a hidden
-- page's widgets are never counted. The delta between the canvas's own top and
-- the lowest visible child's bottom is in on-screen units common to both, so
-- only the canvas's own applied scale (the sheet's, its parent, already
-- applied this pass by the time this runs) needs dividing back out.
local function IntegratedContentHeight(scale)
  -- A page's widgets are children of its own container (integrated.Mount),
  -- which sits at the canvas's top-left, so the measure reads that container.
  local canvas = integrated.mounted and integrated.mounted.pageFrame or
                 integrated.canvas
  if not canvas or type(canvas.GetTop) ~= "function" then
    return integrated.height
  end
  local top
  pcall(function() top = canvas:GetTop() end)
  if not top then return integrated.height end

  local count = 0
  pcall(function() count = canvas:GetNumChildren() end)
  if count < 1 or type(canvas.GetChildren) ~= "function" then
    return integrated.height
  end

  local ok, kids = pcall(function() return { canvas:GetChildren() } end)
  if not ok or not kids then return integrated.height end

  local lowest = top
  local i
  for i = 1, table.getn(kids) do
    local kid = kids[i]
    local visible
    pcall(function() visible = kid:IsVisible() end)
    if visible then
      local bottom
      pcall(function() bottom = kid:GetBottom() end)
      if bottom and bottom < lowest then lowest = bottom end
    end
  end

  if not scale or scale <= 0 then scale = 1 end
  return (top - lowest) / scale
end

local function LayoutIntegratedCanvas()
  if not integrated.root or not integrated.canvas or not integrated.sheet then return end
  local width, height
  pcall(function() width = integrated.root:GetWidth() end)
  pcall(function() height = integrated.root:GetHeight() end)
  width, height = tonumber(width) or 0, tonumber(height) or 0
  if width < 1 or height < 1 then return end

  -- The view is the scroll frame: the box less the bar's 22-unit column,
  -- widened by the leftward shift.
  local viewportWidth = math.max(1, width - 22 - (integrated.shiftX or 0))
  local contentWidth = integrated.width + (integrated.leftPad or 0)
  pcall(integrated.sheet.SetWidth, integrated.sheet, contentWidth)
  pcall(integrated.canvas.SetWidth, integrated.canvas, integrated.width)
  local page = integrated.mounted and integrated.mounted.pageFrame
  if page then pcall(page.SetWidth, page, integrated.width) end
  local scale = math.min(integrated.maxScale or 1, viewportWidth / contentWidth)
  integrated.scale = scale
  pcall(integrated.sheet.SetScale, integrated.sheet, scale)

  -- The selected page's pinned band (RegisterSettingsTab options.pinned):
  -- the scroll frame starts under it, so the page scrolls beneath the band
  -- and is clipped at its edge. The band takes the sheet's scale and sits
  -- where the canvas's left edge does.
  local pinned = (integrated.pinHeight or 0) * scale
  if pinned >= height then pinned = 0 end
  height = height - pinned
  integrated.pinned = pinned
  -- One point and an explicit size each, the same extent the old
  -- TOPLEFT/BOTTOMRIGHT pairs gave (see Page parking: a two-point link
  -- doubles the walk of every page object below it).
  pcall(integrated.scroll.ClearAllPoints, integrated.scroll)
  pcall(integrated.scroll.SetPoint, integrated.scroll, "TOPLEFT",
        integrated.root, "TOPLEFT", integrated.shiftX, -pinned)
  pcall(integrated.scroll.SetWidth, integrated.scroll, viewportWidth)
  pcall(integrated.scroll.SetHeight, integrated.scroll, math.max(1, height))
  if integrated.bar then
    pcall(integrated.bar.ClearAllPoints, integrated.bar)
    pcall(integrated.bar.SetPoint, integrated.bar, "TOPRIGHT",
          integrated.root, "TOPRIGHT", 0, -16 - pinned)
    pcall(integrated.bar.SetHeight, integrated.bar, math.max(1, height - 32))
  end
  if integrated.pin then
    pcall(integrated.pin.SetScale, integrated.pin, scale)
    pcall(integrated.pin.ClearAllPoints, integrated.pin)
    pcall(integrated.pin.SetPoint, integrated.pin, "TOPLEFT",
          integrated.root, "TOPLEFT",
          ((integrated.shiftX or 0) + (integrated.leftPad or 0) * scale) / scale,
          0)
    pcall(integrated.pin.SetWidth, integrated.pin, integrated.width)
    pcall(integrated.pin.SetHeight, integrated.pin,
          math.max(1, integrated.pinHeight or 0))
  end

  if integrated.holder then
    pcall(integrated.holder.SetWidth, integrated.holder, viewportWidth)
    pcall(integrated.holder.SetHeight, integrated.holder, height)
  end

  -- What a page may fill without scrolling, in the page's own units: the
  -- visible box divided back out of the width fit above. The canvas frame is
  -- taller than this, so a page that sizes itself to its parent overflows and
  -- gains a scrollbar -- U.GetIntegratedSettingsPageHeight is what a page that
  -- lays itself out to the space available reads instead.
  integrated.viewport = height / scale
  local contentHeight = IntegratedContentHeight(scale)
  integrated.maximum = math.max(0, contentHeight - height / scale)
  if integrated.bar then
    pcall(integrated.bar.SetMinMaxValues, integrated.bar, 0, integrated.maximum)
    if integrated.maximum > 0 then
      pcall(integrated.bar.Show, integrated.bar)
      local up = U.G("UnrealUIGameSettingsUIBarScrollUpButton")
      local down = U.G("UnrealUIGameSettingsUIBarScrollDownButton")
      if up then pcall(up.Show, up) end
      if down then pcall(down.Show, down) end
      if type(U.SetModernWowScrollbarProportion) == "function" then
        U.SetModernWowScrollbarProportion(integrated.bar,
          height / scale, contentHeight)
      end
    else
      pcall(integrated.bar.Hide, integrated.bar)
      local up = U.G("UnrealUIGameSettingsUIBarScrollUpButton")
      local down = U.G("UnrealUIGameSettingsUIBarScrollDownButton")
      if up then pcall(up.Hide, up) end
      if down then pcall(down.Hide, down) end
    end
  end
  SetIntegratedOffset(integrated.offset)
end

-- The height a page built into this canvas can use before it scrolls. nil
-- until the canvas has been laid out once, which callers read as "no answer
-- yet" rather than as a height.
function U.GetIntegratedSettingsPageHeight()
  return tonumber(integrated.viewport)
end

local function BuildIntegratedCanvas(parent)
  if integrated.root then return end

  integrated.root = CreateFrame("Frame", "UnrealUIGameSettingsUI", parent)
  integrated.Fill(integrated.root, parent)
  pcall(integrated.root.EnableMouse, integrated.root, false)

  integrated.scroll = CreateFrame("ScrollFrame", "UnrealUIGameSettingsUIScroll",
                                  integrated.root)
  integrated.scroll:SetPoint("TOPLEFT", integrated.root, "TOPLEFT",
                             integrated.shiftX, 0)
  -- Sized by LayoutIntegratedCanvas; one point only (see Page parking).
  pcall(integrated.scroll.EnableMouseWheel, integrated.scroll, true)

  -- The scroll child proper: unscaled, never scrolled, sized to the view in
  -- LayoutIntegratedCanvas. The scaled sheet rides inside it (PlaceSheet).
  integrated.holder = CreateFrame("Frame", "UnrealUIGameSettingsUIHolder",
                                  integrated.scroll)
  integrated.holder:SetWidth(integrated.width)
  integrated.holder:SetHeight(integrated.height)

  integrated.leftPad = IntegratedLeftPad()
  integrated.sheet = CreateFrame("Frame", "UnrealUIGameSettingsUISheet",
                                 integrated.holder)
  integrated.sheet:SetWidth(integrated.width + integrated.leftPad)
  integrated.sheet:SetHeight(integrated.height)

  integrated.canvas = CreateFrame("Frame", "UnrealUIGameSettingsUICanvas",
                                  integrated.sheet)
  integrated.canvas:SetWidth(integrated.width)
  integrated.canvas:SetHeight(integrated.height)
  integrated.canvas:SetPoint("TOPLEFT", integrated.sheet, "TOPLEFT",
                             integrated.leftPad, 0)
  integrated.PlaceSheet(0)
  pcall(integrated.scroll.SetScrollChild, integrated.scroll, integrated.holder)

  -- Pinned bands are built here, outside the scroll frame, and placed by
  -- LayoutIntegratedCanvas.
  integrated.pin = CreateFrame("Frame", "UnrealUIGameSettingsUIPin",
                               integrated.root)
  integrated.pin:SetWidth(integrated.width)
  integrated.pin:SetHeight(1)
  integrated.pinHeight = 0

  integrated.bar = CreateFrame("Slider", "UnrealUIGameSettingsUIBar",
                               integrated.root)
  pcall(integrated.bar.SetOrientation, integrated.bar, "VERTICAL")
  integrated.bar:SetWidth(16)
  integrated.bar:SetPoint("TOPRIGHT", integrated.root, "TOPRIGHT", 0, -16)
  integrated.bar:SetHeight(1)
  pcall(integrated.bar.SetValueStep, integrated.bar, 12)
  integrated.bar:SetScript("OnValueChanged", function()
    local value = 0
    pcall(function() value = integrated.bar:GetValue() end)
    if math.abs((integrated.offset or 0) - value) < 0.5 then return end
    integrated.offset = value
    integrated.PlaceSheet(value)
    IntegratedPaintArrows()
  end)

  local function Arrow(suffix, direction)
    local button = CreateFrame("Button", "UnrealUIGameSettingsUIBar" .. suffix,
                               integrated.bar)
    button:SetScript("OnClick", function()
      SetIntegratedOffset((integrated.offset or 0) + direction * 36)
    end)
  end
  Arrow("ScrollUpButton", -1)
  Arrow("ScrollDownButton", 1)
  if type(U.StyleModernWowScrollbar) == "function" then
    U.StyleModernWowScrollbar(integrated.bar)
  end

  integrated.scroll:SetScript("OnMouseWheel", function()
    local delta = tonumber(arg1)
    if not delta or delta == 0 then return end
    SetIntegratedOffset((integrated.offset or 0) + (delta > 0 and -36 or 36))
  end)

  integrated.root:SetScript("OnShow", function()
    U.DeferOnce("gamesettings:unrealui-layout", LayoutIntegratedCanvas)
  end)
end

-- ---------------------------------------------------------------------------
-- Page parking
--
-- knowledge.json / frames.anchor_chain_layout_cost: moving a frame
-- re-resolves every descendant each frame, and a HIDDEN descendant costs the
-- same as a shown one; only a subtree reparented out of the window stops
-- costing (settingsbisect: page root moved out, 1305ms -> 21ms a frame).
-- Pages used to be built straight into the canvas and only hidden, and the
-- first search query builds every page of every addon category, so dragging
-- the window by its header dragged all of them. Each page now has its own
-- container; every container not on screen -- and the whole Unreal UI root
-- while a client page is shown -- waits under one hidden frame outside the
-- window, anchored to nothing inside it.
-- ---------------------------------------------------------------------------
-- Covers `parent` with one point and its explicit size instead of
-- SetAllPoints. The Game Settings host is sized explicitly
-- (modules/gamesettings.lua gs.Build), so its size reads back without a
-- layout pass; an unsized parent keeps the two-point form.
function integrated.Fill(frame, parent)
  local okW, width = pcall(parent.GetWidth, parent)
  local okH, height = pcall(parent.GetHeight, parent)
  width = okW and tonumber(width) or 0
  height = okH and tonumber(height) or 0
  if width < 1 or height < 1 then
    pcall(frame.SetAllPoints, frame, parent)
    return
  end
  pcall(frame.SetPoint, frame, "TOPLEFT", parent, "TOPLEFT", 0, 0)
  pcall(frame.SetWidth, frame, width)
  pcall(frame.SetHeight, frame, height)
end

-- The shared parking frame (core/widgets.lua U.ParkFrame).
function integrated.Park(frame)
  U.ParkFrame(frame)
end

-- True for the frame a page is built into. Builders that only add their
-- window-specific parts inside this window test it instead of the canvas.
function integrated.IsPage(parent)
  return parent and (parent == integrated.canvas or parent.uuiIntegratedPage)
         and true or false
end

function integrated.PageFrame(entry)
  if not entry.pageFrame then
    local frame = CreateFrame("Frame", nil, integrated.canvas)
    frame.uuiIntegratedPage = true
    pcall(frame.EnableMouse, frame, false)
    entry.pageFrame = frame
  end
  return entry.pageFrame
end

-- Into the canvas at its top-left with one point and an explicit size, not
-- SetAllPoints: a two-point link doubles the walk of everything below it.
function integrated.Place(entry)
  local frame = integrated.PageFrame(entry)
  pcall(frame.SetParent, frame, integrated.canvas)
  pcall(frame.ClearAllPoints, frame)
  pcall(frame.SetPoint, frame, "TOPLEFT", integrated.canvas, "TOPLEFT", 0, 0)
  pcall(frame.SetWidth, frame, integrated.width)
  pcall(frame.SetHeight, frame, integrated.height)
  pcall(frame.Show, frame)
  return frame
end

function integrated.Mount(entry)
  local frame = integrated.Place(entry)
  integrated.mounted = entry
  return frame
end

-- Unreal UI's pages draw unscaled at U.SETTINGS_PAGE_WIDTH; a sibling addon's
-- page keeps the legacy width and the fit scale that comes with it.
local function IntegratedWidthFor(entry)
  if U.SettingsEntryScope(entry) == "unrealui" and
     tonumber(U.SETTINGS_PAGE_WIDTH) then
    return U.SETTINGS_PAGE_WIDTH
  end
  return LEGACY_PAGE_WIDTH
end

-- A page whose content grows or shrinks while it is open (a list the player
-- adds to) asks for its height to be measured again.
function U.RelayoutIntegratedSettings()
  if integrated and integrated.canvas then LayoutIntegratedCanvas() end
end

function U.SelectIntegratedSettingsPage(id, scope)
  local entry = IntegratedEntry(id, scope) or IntegratedDefault(scope)
  if not entry or not integrated.canvas then return false end
  integrated.width = IntegratedWidthFor(entry)

  if entry.parent then
    local parent = FindEntry(entry.parent)
    if parent and parent.kind == "group" then parent.expanded = true end
  end

  local i
  for i = 1, table.getn(entries) do
    if entries[i] ~= entry then
      SetListShown(entries[i].widgets, false)
      SetListShown(entries[i].pinnedWidgets, false)
      integrated.Park(entries[i].pageFrame)
    end
  end

  local page = integrated.Mount(entry)
  if not entry.widgets then
    local widgets, refresh = entry.build(page)
    entry.widgets = widgets or {}
    entry.refresh = refresh
  end
  if entry.pinned and not entry.pinnedWidgets and integrated.pin then
    entry.pinnedWidgets = entry.pinned.build(integrated.pin) or {}
  end
  integrated.pinHeight = entry.pinned and
                         (tonumber(entry.pinned.height) or 0) or 0
  if U.gameSettings and type(U.gameSettings.StyleIntegratedWidgets) == "function" then
    U.gameSettings.StyleIntegratedWidgets(entry.widgets)
    if entry.pinnedWidgets then
      U.gameSettings.StyleIntegratedWidgets(entry.pinnedWidgets)
    end
  end
  SetListShown(entry.widgets, true)
  SetListShown(entry.pinnedWidgets, true)
  if type(entry.refresh) == "function" then entry.refresh() end
  -- Its refresh may have rewritten labels; the next query reads them again.
  if type(U.ForgetIntegratedSettingsText) == "function" then
    U.ForgetIntegratedSettingsText(entry.id)
  end
  activePage = entry
  focusedId = entry.id
  if U.gameSettings then U.gameSettings.revealSettingsSelection = true end
  -- A full relayout, not just a reset offset: this page's widgets just
  -- changed which are shown, and LayoutIntegratedCanvas is what remeasures
  -- integrated.maximum against the newly visible content (IntegratedContent-
  -- Height only sees IsVisible children, so a page switch has to redo it).
  integrated.offset = 0
  LayoutIntegratedCanvas()
  return true
end

function U.ShowIntegratedSettings(parent, id, scope)
  if not parent then return false end
  BuildIntegratedCanvas(parent)
  pcall(integrated.root.SetParent, integrated.root, parent)
  pcall(integrated.root.ClearAllPoints, integrated.root)
  integrated.Fill(integrated.root, parent)
  pcall(integrated.root.Show, integrated.root)
  pcall(integrated.scroll.Show, integrated.scroll)
  pcall(integrated.holder.Show, integrated.holder)
  pcall(integrated.sheet.Show, integrated.sheet)
  pcall(integrated.canvas.Show, integrated.canvas)
  pcall(integrated.pin.Show, integrated.pin)
  pcall(integrated.bar.Show, integrated.bar)
  local up = U.G("UnrealUIGameSettingsUIBarScrollUpButton")
  local down = U.G("UnrealUIGameSettingsUIBarScrollDownButton")
  if up then pcall(up.Show, up) end
  if down then pcall(down.Show, down) end
  LayoutIntegratedCanvas()
  return U.SelectIntegratedSettingsPage(id, scope)
end

function U.HideIntegratedSettings()
  local i
  for i = 1, table.getn(entries) do
    SetListShown(entries[i].widgets, false)
    SetListShown(entries[i].pinnedWidgets, false)
  end
  if integrated.pin then pcall(integrated.pin.Hide, integrated.pin) end
  if integrated.scroll then pcall(integrated.scroll.Hide, integrated.scroll) end
  if integrated.sheet then pcall(integrated.sheet.Hide, integrated.sheet) end
  if integrated.holder then pcall(integrated.holder.Hide, integrated.holder) end
  if integrated.canvas then pcall(integrated.canvas.Hide, integrated.canvas) end
  if integrated.bar then pcall(integrated.bar.Hide, integrated.bar) end
  local up = U.G("UnrealUIGameSettingsUIBarScrollUpButton")
  local down = U.G("UnrealUIGameSettingsUIBarScrollDownButton")
  if up then pcall(up.Hide, up) end
  if down then pcall(down.Hide, down) end
  if integrated.root then
    pcall(integrated.root.Hide, integrated.root)
    -- Out of the window while a client page (or nothing) is shown; see Page
    -- parking. U.ShowIntegratedSettings reparents and re-anchors it.
    integrated.Park(integrated.root)
  end
end

-- ---------------------------------------------------------------------------
-- Search index for the Game Settings window (modules/gamesettingslist.lua)
--
-- A page's controls exist only once it has been built, so the first query
-- builds every page not built yet -- hidden, into the same canvas and at the
-- width it is normally built at -- and reads the text its widgets show. This
-- covers UnrealUI's own pages and every sibling addon that registered pages,
-- since all of them are entries here.
-- ---------------------------------------------------------------------------
local search = { text = {}, depth = 3, limit = 400 }

-- Colour codes are not part of what the player reads or types.
function search.Plain(text)
  if type(text) ~= "string" then return nil end
  text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
  text = string.gsub(text, "|r", "")
  if text == "" then return nil end
  return text
end

function search.Add(values, text)
  text = search.Plain(text)
  if text and table.getn(values) < search.limit then table.insert(values, text) end
end

function search.Read(object, method)
  if type(object) ~= "table" or type(object[method]) ~= "function" then return nil end
  local ok, value = pcall(object[method], object)
  if ok then return value end
  return nil
end

-- The text one widget shows: a FontString's or a button's own text, a
-- composite's parts (core/widgets.lua uuiParts) and a frame's own FontStrings
-- and children, a few levels down. Read-only; nothing is moved or hidden.
function search.Collect(values, object, depth)
  if type(object) ~= "table" or depth > search.depth then return end
  if object.uuiParts then
    local i
    for i = 1, table.getn(object.uuiParts) do
      search.Collect(values, object.uuiParts[i], depth + 1)
    end
    return
  end
  local kind = search.Read(object, "GetObjectType")
  if kind == "FontString" or kind == "Button" or kind == "CheckButton" then
    search.Add(values, search.Read(object, "GetText"))
  end
  if type(object.label) == "table" and object.label ~= object then
    search.Add(values, search.Read(object.label, "GetText"))
  end
  if kind == "Frame" or kind == "Button" or kind == "CheckButton" then
    if type(object.GetRegions) == "function" then
      local ok, regions = pcall(function() return { object:GetRegions() } end)
      local i
      if ok and regions then
        for i = 1, table.getn(regions) do
          if search.Read(regions[i], "GetObjectType") == "FontString" then
            search.Add(values, search.Read(regions[i], "GetText"))
          end
        end
      end
    end
    if type(object.GetChildren) == "function" then
      local ok, kids = pcall(function() return { object:GetChildren() } end)
      local i
      if ok and kids then
        for i = 1, table.getn(kids) do search.Collect(values, kids[i], depth + 1) end
      end
    end
  end
end

-- Builds one page the way SelectIntegratedSettingsPage does, then hides it.
-- A page whose build fails is not retried here; selecting it later runs its
-- build again exactly as before this index existed.
function search.Build(entry)
  if entry.widgets or entry.searchFailed or not integrated.canvas then return end
  local width = integrated.width
  integrated.width = IntegratedWidthFor(entry)
  pcall(integrated.canvas.SetWidth, integrated.canvas, integrated.width)
  -- Placed in the canvas for the build, so it measures as it does when shown.
  local page = integrated.Place(entry)
  local ok, widgets, refresh = pcall(entry.build, page)
  integrated.width = width
  pcall(integrated.canvas.SetWidth, integrated.canvas, width)
  if not ok then
    entry.searchFailed = true
    integrated.Park(page)
    return
  end
  entry.widgets = widgets or {}
  entry.refresh = refresh
  if entry ~= activePage then
    SetListShown(entry.widgets, false)
    integrated.Park(page)
  end
end

-- Builds every page not built yet. parent is the window's page box, needed
-- only when the canvas does not exist; a canvas made here is hidden again,
-- as U.ShowIntegratedSettings expects to find it.
function U.IndexIntegratedSettings(parent)
  local made = false
  if not integrated.canvas then
    if not parent then return false end
    BuildIntegratedCanvas(parent)
    made = true
  end
  local i
  for i = 1, table.getn(entries) do
    if entries[i].kind == "page" then search.Build(entries[i]) end
  end
  if made then U.HideIntegratedSettings() end
  return true
end

-- What a query is matched against for one page: its label and the text of
-- its widgets once it has been built. Cached until the page is shown again.
function U.GetIntegratedSettingsSearchText(id)
  local entry = FindEntry(id)
  if not entry then return {} end
  local values = search.text[entry.id]
  if values then return values end
  values = {}
  search.Add(values, entry.label)
  if entry.widgets then
    local i
    for i = 1, table.getn(entry.widgets) do
      search.Collect(values, entry.widgets[i], 1)
    end
    search.text[entry.id] = values
  end
  return values
end

function U.ForgetIntegratedSettingsText(id)
  if id then search.text[id] = nil end
end

-- Whether contains(text) holds for the page's label or any of its text.
function search.Matches(entry, contains)
  local values = U.GetIntegratedSettingsSearchText(entry.id)
  local i
  for i = 1, table.getn(values) do
    if contains(values[i]) then return true end
  end
  return false
end

-- U.GetIntegratedSettingsTabs while a query is active: only the pages with a
-- hit, whether or not their group is collapsed, under their group heading
-- (shown open). A group whose own name matches keeps all its pages.
function search.Tabs(scope, contains)
  local hit, groups = {}, {}
  local i
  for i = 1, table.getn(entries) do
    local entry = entries[i]
    if entry.kind == "page" and U.SettingsEntryScope(entry) == scope then
      local parent = entry.parent and FindEntry(entry.parent)
      local inGroup = parent and parent.kind == "group" and parent.id ~= scope
      if search.Matches(entry, contains) or
         (inGroup and contains(search.Plain(parent.label))) then
        hit[entry.id] = true
        if inGroup then groups[parent.id] = true end
      end
    end
  end

  local tabs = {}
  for i = 1, table.getn(entries) do
    local entry = entries[i]
    if entry.kind == "group" and groups[entry.id] then
      table.insert(tabs, {
        name = "settings-group:" .. entry.id,
        label = entry.label,
        unavailable = true,
        settingsHeader = true,
        settingsGroup = entry.id,
        collapsed = false,
      })
    elseif entry.kind == "page" and hit[entry.id] then
      local parent = entry.parent and FindEntry(entry.parent)
      table.insert(tabs, {
        name = entry.id,
        label = entry.label,
        selected = activePage == entry,
        unavailable = false,
        muted = entry.muted and true or false,
        settings = true,
        indent = (parent and parent.id ~= scope) and 7 or 0,
      })
    end
  end
  return tabs
end
U.GetIntegratedSettingsMatches = function(scope, contains)
  return search.Tabs(scope or "unrealui", contains)
end

-- ---------------------------------------------------------------------------
-- Profile page
--
-- Named profiles are account-wide and selectable by every character. The
-- active profile assignment and all storage operations stay in core/config.lua;
-- this page only presents those operations with shared controls.
-- ---------------------------------------------------------------------------
local function BuildProfilePage(parent)
  local widgets = {}
  local pageWidth = U.SETTINGS_PAGE_WIDTH

  local function AddLabel(text, x, y, color, width)
    local label = U.CreateSettingsLabel(parent, {
      size = M.fontSize.small,
      color = color or M.color.text,
      inherits = "GameFontNormalSmall",
      justify = "LEFT",
      width = width,
    })
    if label then
      label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
      label:SetText(text)
      table.insert(widgets, label)
    end
    return label
  end

  local function AddHint(text, control)
    local hint = U.CreateSettingsLabel(parent, {
      size = M.fontSize.small,
      color = M.color.textDim,
      inherits = "GameFontNormalSmall",
      justify = "LEFT",
      width = pageWidth,
    })
    if hint and control then
      U.AnchorSettingsDescription(hint, control)
      hint:SetText(text)
      table.insert(widgets, hint)
    end
    return hint
  end

  local function ProfileItems(excludeCurrent, deleteOnly)
    local result = {}
    local names = deleteOnly and U.GetDeletableProfileNames() or
                  U.GetProfileNames(excludeCurrent)
    local i
    for i = 1, table.getn(names) do
      table.insert(result, { value = names[i], text = names[i] })
    end
    if table.getn(result) == 0 then
      table.insert(result, {
        value = "__none__",
        text = U.L("PROFILE_NONE_OTHER"),
        disabled = true,
      })
    end
    return result
  end

  local function ReloadNotice(message)
    U.CloseSettings()
    U.Print(U.L("PROFILE_RELOAD_NOTICE", message))
  end

  local header = U.CreateSectionHeader(parent, {
    text = U.L("SETTINGS_PAGE_PROFILES"),
    width = pageWidth,
    y = -4,
  })
  table.insert(widgets, header)

  AddLabel(U.L("PROFILE_SELECT"), 0, -32, M.color.accent, 220)
  local selectProfile = U.CreateDropdown(parent, {
    name = "UnrealUISettingsSelectProfile",
    value = U.GetCurrentProfileName(),
    width = pageWidth,
    height = 24,
    rowHeight = 20,
    items = ProfileItems(false, false),
    onChange = function(value)
      if value ~= U.GetCurrentProfileName() and U.SelectProfile(value) then
        ReloadNotice(U.L("PROFILE_SELECTED", value))
      end
    end,
  })
  selectProfile.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -49)
  table.insert(widgets, selectProfile)
  AddHint(U.L("PROFILE_SELECT_HINT"), selectProfile.button)

  local create = U.CreateButton(parent, {
    name = "UnrealUISettingsCreateProfile",
    text = U.L("PROFILE_CREATE_COPY"),
    width = 220,
    height = 24,
    onClick = function()
      local name = U.NextProfileName()
      if not name then
        U.Print(U.L("PROFILE_NO_NAME_FREE"))
        return
      end
      if U.CreateProfile(name) then
        ReloadNotice(U.L("PROFILE_CREATED", name))
      end
    end,
  })
  create:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -105)
  table.insert(widgets, create)
  AddHint(U.L("PROFILE_CREATE_HINT"), create)

  AddLabel(U.L("PROFILE_COPY_FROM"), 0, -164, M.color.accent, 220)
  local copyFrom = U.CreateDropdown(parent, {
    name = "UnrealUISettingsCopyProfile",
    width = 220,
    height = 24,
    rowHeight = 20,
    items = ProfileItems(true, false),
  })
  copyFrom.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -181)
  table.insert(widgets, copyFrom)
  if not copyFrom.GetValue() and copyFrom.button.label then
    copyFrom.button.label:SetText(U.L("PROFILE_NONE_OTHER"))
  end

  local copyButton = U.CreateButton(parent, {
    name = "UnrealUISettingsCopyProfileButton",
    text = U.L("PROFILE_COPY_SETTINGS"),
    width = 220,
    height = 24,
    onClick = function()
      local source = copyFrom.GetValue()
      if source and source ~= "__none__" and U.CopyProfile(source) then
        ReloadNotice(U.L("PROFILE_COPIED", source,
                         U.GetCurrentProfileName()))
      end
    end,
  })
  copyButton:SetPoint("TOPLEFT", parent, "TOPLEFT", U.SETTINGS_COLUMN_X, -183)
  table.insert(widgets, copyButton)
  AddHint(U.L("PROFILE_COPY_HINT"), copyFrom.button)

  AddLabel(U.L("PROFILE_DELETE_SECTION"), 0, -239, M.color.accent, 220)
  local deleteProfile = U.CreateDropdown(parent, {
    name = "UnrealUISettingsDeleteProfile",
    width = 220,
    height = 24,
    rowHeight = 20,
    items = ProfileItems(true, true),
  })
  deleteProfile.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -256)
  table.insert(widgets, deleteProfile)
  if not deleteProfile.GetValue() and deleteProfile.button.label then
    deleteProfile.button.label:SetText(U.L("PROFILE_NONE_OTHER"))
  end

  local armedDelete
  local deleteButton
  deleteButton = U.CreateButton(parent, {
    name = "UnrealUISettingsDeleteProfileButton",
    text = U.L("PROFILE_DELETE"),
    textColor = { 1, 0.35, 0.35, 1 },
    width = 220,
    height = 24,
    onClick = function()
      local name = deleteProfile.GetValue()
      if not name or name == "__none__" then return end
      if armedDelete ~= name then
        armedDelete = name
        if deleteButton and deleteButton.label then
          deleteButton.label:SetText(U.L("PROFILE_CONFIRM_DELETE"))
        end
        U.Print(U.L("PROFILE_CLICK_CONFIRM_DELETE", name))
        return
      end
      if U.DeleteProfile(name) then
        ReloadNotice(U.L("PROFILE_DELETED", name))
      end
    end,
  })
  deleteButton:SetPoint("TOPLEFT", parent, "TOPLEFT", U.SETTINGS_COLUMN_X, -258)
  table.insert(widgets, deleteButton)
  AddHint(U.L("PROFILE_DELETE_HINT"), deleteProfile.button)

  AddLabel(U.L("PROFILE_RESET_SECTION"), 0, -314, M.color.accent, 220)
  local resetArmed = false
  local reset
  reset = U.CreateButton(parent, {
    name = "UnrealUISettingsResetProfile",
    text = U.L("PROFILE_RESET"),
    width = 220,
    height = 24,
    onClick = function()
      if not resetArmed then
        resetArmed = true
        if reset.label then reset.label:SetText(U.L("PROFILE_CONFIRM_RESET")) end
        U.Print(U.L("PROFILE_CLICK_CONFIRM_RESET"))
        return
      end
      local name = U.GetCurrentProfileName()
      if U.ResetCurrentProfile() then
        ReloadNotice(U.L("PROFILE_WAS_RESET", name))
      end
    end,
  })
  reset:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -331)
  table.insert(widgets, reset)

  local current = AddLabel(U.L("PROFILE_CURRENT", U.GetCurrentProfileName()),
                           U.SETTINGS_COLUMN_X, -334, M.color.text, 220)
  AddHint(U.L("PROFILE_RESET_HINT"), reset)

  -- Send to a group member in game (core/profilesend.lua): needs no
  -- clipboard, so it shows even while the string field below is hidden.
  -- The player name field is the share field's shape: a scriptless EditBox
  -- (widgets.editbox_focus_crash); an owned Button over it focuses it and
  -- the Send button reads it and gives the keyboard back.
  AddLabel(U.L("PROFILE_SHARE_SECTION"), 0, -389, M.color.accent, 220)
  local SEND_WIDTH = 96
  local nameField = U.CreatePanel(parent, { width = 220, height = 24 })
  nameField:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -406)
  table.insert(widgets, nameField)
  local nameOk, nameBox = pcall(CreateFrame, "EditBox",
                                "UnrealUISettingsProfileSendName", nameField)
  if not nameOk then nameBox = nil end
  if nameBox then
    nameBox:SetWidth(208)
    nameBox:SetHeight(14)
    nameBox:SetPoint("CENTER", nameField, "CENTER", 0, -3)
    local font = getglobal("GameFontHighlightSmall")
    if font then pcall(nameBox.SetFontObject, nameBox, font) end
    pcall(nameBox.SetTextColor, nameBox, 1, 1, 1)
    pcall(nameBox.SetJustifyH, nameBox, "LEFT")
    pcall(nameBox.SetTextInsets, nameBox, 3, 3, 0, 0)
    pcall(nameBox.SetAutoFocus, nameBox, false)
    pcall(nameBox.SetMaxLetters, nameBox, 24)
    pcall(nameBox.SetText, nameBox, "")
    local nameCatcher = CreateFrame("Button", nil, nameField)
    nameCatcher:SetAllPoints(nameField)
    nameCatcher:SetFrameLevel(nameBox:GetFrameLevel() + 2)
    nameCatcher:SetScript("OnClick", function()
      pcall(nameBox.SetFocus, nameBox)
      pcall(nameBox.HighlightText, nameBox)
    end)
    nameField:SetScript("OnHide", function()
      pcall(nameBox.ClearFocus, nameBox)
    end)
  end
  local sendButton = U.CreateButton(parent, {
    name = "UnrealUISettingsSendProfile",
    text = U.L("PROFILE_SEND_BUTTON"),
    width = SEND_WIDTH,
    height = 24,
    onClick = function()
      if type(U.SendProfileTo) ~= "function" or not nameBox then return end
      pcall(nameBox.ClearFocus, nameBox)
      local ok, text = pcall(nameBox.GetText, nameBox)
      local sent, message = U.SendProfileTo(ok and text or nil)
      if sent then pcall(nameBox.SetText, nameBox, "") end
      if message then U.Print(message) end
    end,
  })
  sendButton:SetPoint("TOPLEFT", nameField, "TOPRIGHT", 4, 0)
  table.insert(widgets, sendButton)
  AddHint(U.L("PROFILE_SEND_HINT"), nameField)

  if U.PROFILE_SHARE_SHOWN then -- hidden until a client clipboard route (core/profileshare.lua)
    -- Share (core/profileshare.lua). The field is a scriptless EditBox, the
    -- shape probe widgets.editbox_minimal_search.v1 measured safe; a scripted
    -- one crashed this client (knowledge.json / widgets.editbox_focus_crash).
    -- Only the buttons read it and clear its focus.
    -- No Lua call writes to the system clipboard on this client (client
    -- documentation, 2026-12-08), so "Copy" selects the whole string with
    -- HighlightText() (documented on the live wiki as select-all; not yet
    -- runtime-verified) and the player presses Ctrl+C.
    local COPY_WIDTH = 96
    local shareField = U.CreatePanel(parent, {
      width = pageWidth - COPY_WIDTH - 4,
      height = 24,
    })
    shareField:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -470)
    table.insert(widgets, shareField)
    local shareOk, shareBox = pcall(CreateFrame, "EditBox",
                                    "UnrealUISettingsProfileShare", shareField)
    if not shareOk then shareBox = nil end
    if shareBox then
      shareBox:SetWidth(pageWidth - COPY_WIDTH - 16)
      shareBox:SetHeight(14)
      -- Text draws at the top of the box's own height: one line, centred.
      shareBox:SetPoint("CENTER", shareField, "CENTER", 0, -3)
      local font = getglobal("GameFontHighlightSmall")
      if font then pcall(shareBox.SetFontObject, shareBox, font) end
      pcall(shareBox.SetTextColor, shareBox, 1, 1, 1)
      pcall(shareBox.SetJustifyH, shareBox, "LEFT")
      pcall(shareBox.SetTextInsets, shareBox, 3, 3, 0, 0)
      pcall(shareBox.SetAutoFocus, shareBox, false)
      pcall(shareBox.SetText, shareBox, "")
    end

    -- Focus and select everything: a copy takes the whole string, a paste
    -- replaces it. Called from addon Buttons only; the EditBox keeps no script.
    local function SelectShare()
      if not shareBox then return end
      pcall(shareBox.SetFocus, shareBox)
      pcall(shareBox.HighlightText, shareBox)
    end

    if shareBox then
      -- A click on the field selects it all: an owned Button over it takes the
      -- click, so no script goes on the EditBox.
      local catcher = CreateFrame("Button", nil, shareField)
      catcher:SetAllPoints(shareField)
      catcher:SetFrameLevel(shareBox:GetFrameLevel() + 2)
      catcher:SetScript("OnClick", SelectShare)
      -- Leaving the page gives the keyboard back to the game.
      shareField:SetScript("OnHide", function()
        pcall(shareBox.ClearFocus, shareBox)
      end)
    end

    local copyButton = U.CreateButton(parent, {
      name = "UnrealUISettingsCopyProfileShare",
      text = U.L("PROFILE_SHARE_COPY"),
      width = COPY_WIDTH,
      height = 24,
      onClick = function()
        local ok, text = false, nil
        if shareBox then ok, text = pcall(shareBox.GetText, shareBox) end
        if not ok or type(text) ~= "string" or text == "" then
          U.Print(U.L("PROFILE_SHARE_COPY_EMPTY"))
          return
        end
        SelectShare()
        U.Print(U.L("PROFILE_SHARE_SELECTED"))
      end,
    })
    copyButton:SetPoint("TOPLEFT", shareField, "TOPRIGHT", 4, 0)
    table.insert(widgets, copyButton)

    local exportButton = U.CreateButton(parent, {
      name = "UnrealUISettingsExportProfile",
      text = U.L("PROFILE_SHARE_EXPORT"),
      width = 220,
      height = 24,
      onClick = function()
        if not shareBox then return end
        pcall(shareBox.ClearFocus, shareBox)
        local text = U.ExportProfileString and U.ExportProfileString()
        if not text then
          U.Print(U.L("PROFILE_SHARE_EXPORT_FAILED"))
          return
        end
        pcall(shareBox.SetText, shareBox, text)
        SelectShare()
        U.Print(U.L("PROFILE_SHARE_SELECTED"))
      end,
    })
    exportButton:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -502)
    table.insert(widgets, exportButton)

    local importButton = U.CreateButton(parent, {
      name = "UnrealUISettingsImportProfile",
      text = U.L("PROFILE_SHARE_IMPORT"),
      width = 220,
      height = 24,
      onClick = function()
        if not shareBox or not U.ImportProfileString then return end
        pcall(shareBox.ClearFocus, shareBox)
        local ok, text = pcall(shareBox.GetText, shareBox)
        local created, result = U.ImportProfileString(ok and text or nil)
        if not created then
          U.Print(U.L(result == "empty" and "PROFILE_SHARE_EMPTY" or
                      "PROFILE_SHARE_INVALID"))
          return
        end
        pcall(shareBox.SetText, shareBox, "")
        ReloadNotice(U.L("PROFILE_SHARE_IMPORTED", result))
      end,
    })
    importButton:SetPoint("TOPLEFT", parent, "TOPLEFT", U.SETTINGS_COLUMN_X, -502)
    table.insert(widgets, importButton)
    AddHint(U.L("PROFILE_SHARE_HINT"), exportButton)
  end

  local function Refresh()
    selectProfile.SetValue(U.GetCurrentProfileName(), false)
    if current then
      current:SetText(U.L("PROFILE_CURRENT", U.GetCurrentProfileName()))
    end
  end

  return widgets, Refresh
end

-- ---------------------------------------------------------------------------
-- General page
--
-- Shared settings and controls for features too small to need their own page.
-- Registered here rather than in core so the window has no special-cased page.
-- ---------------------------------------------------------------------------
local function BuildGeneralPage(parent)
  local widgets = {}

  local header = U.CreateSectionHeader(parent, {
    text = U.L("SETTINGS_PAGE_GENERAL"),
    width = U.SETTINGS_PAGE_WIDTH,
    y = -4,
  })
  table.insert(widgets, header)

  if integrated.IsPage(parent) then
    -- In the game settings window the flags sit in the page header band, on
    -- the Unreal UI title's line and flush with the page's right edge (user
    -- request, 2026-09-29). They are children of the canvas root rather than
    -- of the scrolling canvas, so they neither scroll nor get clipped by it.
    local gs = U.gameSettings
    local band = gs and gs.content
    local languages = BuildLanguageSelector(band and integrated.root or parent,
                                            32, "UnrealUIGameSettingsLanguage")
    local count = table.getn(languages)
    local languageIndex
    for languageIndex = 1, count do
      local button = languages[languageIndex]
      if band then
        pcall(button.ClearAllPoints, button)
        pcall(button.SetPoint, button, "RIGHT", band, "TOPRIGHT",
              -(count - languageIndex) *
                (LANGUAGE_BUTTON_WIDTH + LANGUAGE_BUTTON_GAP),
              -gs.CONTENT_HEADER / 2 + 4)   -- 4 up (user request, 2026-09-29)
      end
      table.insert(widgets, button)
    end
  end

  local themeLabel = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small,
    color = M.color.text,
    inherits = "GameFontNormalSmall",
    justify = "LEFT",
  })
  if themeLabel then
    themeLabel:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -32)
    themeLabel:SetText(U.L("SETTINGS_THEME_STYLE"))
    table.insert(widgets, themeLabel)
  end

  local themeItems = {}
  local themeStyles = U.GetThemeStyles()
  local themeIndex
  for themeIndex = 1, table.getn(themeStyles) do
    local style = themeStyles[themeIndex]
    table.insert(themeItems, {
      value = style.id,
      text = style.label .. (style.wip and U.L("SETTINGS_THEME_WIP") or ""),
      disabled = not style.available,
    })
  end

  local themes = U.CreateRadioGroup(parent, {
    name = "UnrealUISettingsThemeStyle",
    value = U.GetThemeStyle(),
    width = 144,
    columns = 3,
    columnGap = 2,
    items = themeItems,
    onChange = function(value)
      if U.SetThemeStyle(value) and U.ThemeStyleRequiresReload() then
        U.ShowConfirm({
          owner = "settings.theme-reload",
          centered = true,
          text = U.L("SETTINGS_THEME_CHANGED"),
          detail = U.L("SETTINGS_THEME_RELOAD",
                       tostring(U.GetThemeStyleLabel(value))),
          acceptText = U.L("COMMON_OK_SHORT"),
          cancelText = U.L("COMMON_CLOSE"),
        })
      end
    end,
  })
  themes.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -52)
  table.insert(widgets, themes)

  local themeHint = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small,
    color = M.color.textDim,
    inherits = "GameFontNormalSmall",
    justify = "LEFT",
  })
  if themeHint and themes.firstRow then
    -- The selector uses three columns, but the description spans the whole
    -- settings page. Anchor it below the leftmost row so its width stays
    -- within the content panel instead of starting under the last column.
    U.AnchorSettingsDescription(themeHint, themes.firstRow)
    themeHint:SetText(U.L(U.mobile and "SETTINGS_THEME_HINT_MOBILE" or
                          "SETTINGS_THEME_HINT"))
    table.insert(widgets, themeHint)
  end

  -- Mobile: the language and the theme are all this page holds there. The
  -- theme sets the unit frames' and nameplates' look (mobile/theme.lua); the
  -- font and every toggle below belong to desktop modules that are off on
  -- mobile (core/init.lua). Mobile options: mobile/settings.lua.
  if U.mobile then
    return widgets, function() themes.SetValue(U.GetThemeStyle(), false) end
  end

  -- In the game settings window, the page header's own rule separates the
  -- theme choice from the toggles below it (user request, 2026-09-29); the
  -- rows under it drop by `shift` to make room.
  local shift = 0
  local gs = U.gameSettings
  if integrated.IsPage(parent) and themeHint and gs and
     type(gs.CreateDivider) == "function" then
    local divider = gs.CreateDivider(parent)
    if divider then
      divider:SetPoint("TOPLEFT", themeHint, "BOTTOMLEFT", 0, -8)
      divider:SetWidth(integrated.width)
      table.insert(widgets, divider)
      shift = 12
    end
  end

  -- One face for all UnrealUI text: the general role and the unit frames'
  -- role move together. "original" is the client's own font.
  local fontLabel = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small,
    color = M.color.text,
    inherits = "GameFontNormalSmall",
    justify = "LEFT",
  })
  if fontLabel then
    fontLabel:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -102 - shift)
    fontLabel:SetText(U.L("SETTINGS_FONT"))
    table.insert(widgets, fontLabel)
  end

  -- Each row previews its own face; fontId pins the row label to it.
  local fontItems = { { value = "original", text = U.L("SETTINGS_FONT_DEFAULT"),
                        fontId = "original" } }
  local fontIndex
  for fontIndex = 1, table.getn(M.fonts) do
    local face = M.fonts[fontIndex]
    if face.selectable ~= false then
      table.insert(fontItems, { value = face.id, text = face.label,
                                fontId = face.id })
    end
  end

  local font = U.CreateDropdown(parent, {
    name = "UnrealUISettingsFont",
    value = U.GetFontChoice("default"),
    width = 220,
    height = 24,
    rowHeight = 20,
    items = fontItems,
    onChange = function(value)
      U.SetFontChoice("default", value)
      U.SetFontChoice("unitframe", value)
    end,
  })
  font.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -119 - shift)
  table.insert(widgets, font)

  local fontHint = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small,
    color = M.color.textDim,
    inherits = "GameFontNormalSmall",
    justify = "LEFT",
  })
  if fontHint then
    U.AnchorSettingsDescription(fontHint, font.button)
    fontHint:SetText(U.L("SETTINGS_FONT_HINT"))
    table.insert(widgets, fontHint)
  end
  shift = shift + 62

  local autoAttack = U.CreateCheckbox(parent, {
    name = "UnrealUISettingsAutoAttack",
    text = U.L("SETTINGS_AUTO_ATTACK"),
    value = U.ModuleConfig("autoattack", { enabled = false }).enabled,
    onChange = function(value)
      U.ModuleConfig("autoattack", { enabled = false }).enabled = value
    end,
  })
  autoAttack.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -102 - shift)
  table.insert(widgets, autoAttack)

  local autoAttackHint = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small,
    color = M.color.textDim,
    inherits = "GameFontNormalSmall",
    justify = "LEFT",
  })
  if autoAttackHint then
    U.AnchorSettingsDescription(autoAttackHint, autoAttack.box)
    autoAttackHint:SetText(U.L("SETTINGS_AUTO_ATTACK_HINT"))
    table.insert(widgets, autoAttackHint)
  end

  local swingBar = U.CreateCheckbox(parent, {
    name = "UnrealUISettingsSwingBar",
    text = U.L("SETTINGS_SWING_BAR"),
    value = U.ModuleConfig("swingbar", { enabled = true }).enabled,
    onChange = function(value)
      U.ModuleConfig("swingbar", { enabled = true }).enabled = value
      if type(U.ApplySwingBar) == "function" then U.ApplySwingBar() end
    end,
  })
  swingBar.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -158 - shift)
  table.insert(widgets, swingBar)

  local swingBarHint = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small,
    color = M.color.textDim,
    inherits = "GameFontNormalSmall",
    justify = "LEFT",
  })
  if swingBarHint then
    U.AnchorSettingsDescription(swingBarHint, swingBar.box)
    swingBarHint:SetText(U.L("SETTINGS_SWING_BAR_HINT"))
    table.insert(widgets, swingBarHint)
  end

  -- The micro bar (modules/microbar.lua) has a single setting, so its toggle
  -- lives here rather than on a dedicated tab of its own.
  local microbar = U.CreateCheckbox(parent, {
    name = "UnrealUISettingsMicroBar",
    text = U.L("SETTINGS_MICROBAR"),
    value = U.ModuleConfig("microbar", { enabled = true }).enabled,
    onChange = function(value)
      U.ModuleConfig("microbar", { enabled = true }).enabled = value
      if type(U.ApplyMicroBar) == "function" then U.ApplyMicroBar() end
    end,
  })
  microbar.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -214 - shift)
  table.insert(widgets, microbar)

  local microbarHint = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small,
    color = M.color.textDim,
    inherits = "GameFontNormalSmall",
    justify = "LEFT",
  })
  if microbarHint then
    U.AnchorSettingsDescription(microbarHint, microbar.box)
    microbarHint:SetText(U.L("SETTINGS_MICROBAR_HINT"))
    table.insert(widgets, microbarHint)
  end

  -- The reputation bar (modules/xpbar.lua) is the only other single-setting
  -- overlay; the XP bar itself is required scope and has no toggle.
  local reputation = U.CreateCheckbox(parent, {
    name = "UnrealUISettingsReputationBar",
    text = U.L("SETTINGS_REPUTATION_BAR"),
    value = U.ModuleConfig("xpbar", { repEnabled = false }).repEnabled,
    onChange = function(value)
      U.ModuleConfig("xpbar", { repEnabled = false }).repEnabled = value
      if type(U.ApplyXPBar) == "function" then U.ApplyXPBar() end
    end,
  })
  reputation.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -270 - shift)
  table.insert(widgets, reputation)

  -- The world map zone level ranges (modules/worldmap.lua) are a single
  -- readout on an otherwise untouched native screen, so like the micro bar and
  -- the reputation bar their toggle lives here instead of on a tab of its own.
  local zoneLevels = U.CreateCheckbox(parent, {
    name = "UnrealUISettingsZoneLevels",
    text = U.L("SETTINGS_ZONE_LEVELS"),
    value = U.ModuleConfig("worldmap", { zoneLevels = true }).zoneLevels,
    onChange = function(value)
      U.ModuleConfig("worldmap", { zoneLevels = true }).zoneLevels = value
      if type(U.ApplyWorldMapZoneLevels) == "function" then
        U.ApplyWorldMapZoneLevels()
      end
    end,
  })
  zoneLevels.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -302 - shift)
  table.insert(widgets, zoneLevels)

  local zoneLevelsHint = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small,
    color = M.color.textDim,
    inherits = "GameFontNormalSmall",
    justify = "LEFT",
  })
  if zoneLevelsHint then
    U.AnchorSettingsDescription(zoneLevelsHint, zoneLevels.box)
    zoneLevelsHint:SetText(U.L("SETTINGS_ZONE_LEVELS_HINT"))
    table.insert(widgets, zoneLevelsHint)
  end

  -- The glow trail behind the mouse cursor (modules/cursortrail.lua).
  local function TrailConfig()
    return U.ModuleConfig("cursortrail", { enabled = false, rgb = false })
  end

  local function TrailOption(name, key, labelKey, y)
    local box = U.CreateCheckbox(parent, {
      name = name,
      text = U.L(labelKey),
      value = TrailConfig()[key],
      onChange = function(value)
        TrailConfig()[key] = value
        if type(U.ApplyCursorTrail) == "function" then U.ApplyCursorTrail() end
      end,
    })
    box.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
    table.insert(widgets, box)

    local hint = U.CreateSettingsLabel(parent, {
      size = M.fontSize.small,
      color = M.color.textDim,
      inherits = "GameFontNormalSmall",
      justify = "LEFT",
    })
    if hint then
      U.AnchorSettingsDescription(hint, box.box)
      hint:SetText(U.L(labelKey .. "_HINT"))
      table.insert(widgets, hint)
    end
    return box
  end

  local cursorTrail = TrailOption("UnrealUISettingsCursorTrail", "enabled",
                                  "SETTINGS_CURSOR_TRAIL", -358 - shift)
  local cursorTrailRgb = TrailOption("UnrealUISettingsCursorTrailRgb", "rgb",
                                     "SETTINGS_CURSOR_TRAIL_RGB", -414 - shift)
  shift = shift + 112

  local tooltipFadeHold
  local tooltipConfig = U.ModuleConfig("tooltip", {
    followCursor = false,
    fadeHold = 0.25,
  })
  local tooltipCursor = U.CreateCheckbox(parent, {
    name = "UnrealUISettingsTooltipCursor",
    text = U.L("SETTINGS_TOOLTIP_CURSOR"),
    value = tooltipConfig.followCursor,
    onChange = function(value)
      tooltipConfig.followCursor = value
      SetShown(tooltipFadeHold, value)
      if type(U.ApplyTooltipPosition) == "function" then U.ApplyTooltipPosition() end
    end,
  })
  tooltipCursor.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -358 - shift)
  table.insert(widgets, tooltipCursor)

  local tooltipCursorHint = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small,
    color = M.color.textDim,
    inherits = "GameFontNormalSmall",
    justify = "LEFT",
  })
  if tooltipCursorHint then
    U.AnchorSettingsDescription(tooltipCursorHint, tooltipCursor.box)
    tooltipCursorHint:SetText(U.L("SETTINGS_TOOLTIP_CURSOR_HINT"))
    table.insert(widgets, tooltipCursorHint)
  end

  tooltipFadeHold = U.CreateSlider(parent, {
    name = "UnrealUISettingsTooltipFadeHold",
    text = U.L("SETTINGS_TOOLTIP_FADE_HOLD"),
    width = 220,
    min = 0.05,
    max = 1,
    step = 0.05,
    value = tooltipConfig.fadeHold,
    onChange = function(value)
      tooltipConfig.fadeHold = value
    end,
  })
  tooltipFadeHold.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -422 - shift)
  table.insert(widgets, tooltipFadeHold)
  SetShown(tooltipFadeHold, tooltipConfig.followCursor)

  -- Hunters only (core/petfeed.lua); the same saved value as the mobile row.
  local petFeed = U.petFeed
  local autoFeed
  if petFeed and U.petFood and U.petFood.IsHunter() then
    autoFeed = U.CreateCheckbox(parent, {
      name = "UnrealUISettingsAutoFeedPet",
      text = U.L("SETTINGS_AUTO_FEED_PET"),
      value = petFeed.AutoEnabled(),
      onChange = function(value) petFeed.SetAutoEnabled(value) end,
    })
    autoFeed.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -486 - shift)
    table.insert(widgets, autoFeed)

    local autoFeedHint = U.CreateSettingsLabel(parent, {
      size = M.fontSize.small,
      color = M.color.textDim,
      inherits = "GameFontNormalSmall",
      justify = "LEFT",
    })
    if autoFeedHint then
      U.AnchorSettingsDescription(autoFeedHint, autoFeed.box)
      autoFeedHint:SetText(U.L("SETTINGS_AUTO_FEED_PET_HINT"))
      table.insert(widgets, autoFeedHint)
    end
  end

  -- Which Unreal addons are installed (modules/addonlist.lua), under the last
  -- option.
  if U.addonList then
    table.insert(widgets, U.addonList.BuildDesktop(parent,
      (autoFeed and -556 or -492) - shift,
      integrated.IsPage(parent) and integrated.width or U.SETTINGS_PAGE_WIDTH))
  end

  local function Refresh()
    themes.SetValue(U.GetThemeStyle(), false)
    font.SetValue(U.GetFontChoice("default"), false)
    autoAttack.SetValue(U.ModuleConfig("autoattack", { enabled = false }).enabled)
    swingBar.SetValue(U.ModuleConfig("swingbar", { enabled = true }).enabled)
    microbar.SetValue(U.ModuleConfig("microbar", { enabled = true }).enabled)
    reputation.SetValue(U.ModuleConfig("xpbar", { repEnabled = false }).repEnabled)
    zoneLevels.SetValue(U.ModuleConfig("worldmap", { zoneLevels = true }).zoneLevels)
    cursorTrail.SetValue(TrailConfig().enabled)
    cursorTrailRgb.SetValue(TrailConfig().rgb)
    tooltipConfig = U.ModuleConfig("tooltip", {
      followCursor = false,
      fadeHold = 0.25,
    })
    tooltipCursor.SetValue(tooltipConfig.followCursor)
    tooltipFadeHold.SetValue(tooltipConfig.fadeHold)
    SetShown(tooltipFadeHold, tooltipConfig.followCursor)
    if autoFeed then autoFeed.SetValue(petFeed.AutoEnabled()) end
  end

  return widgets, Refresh
end

-- ---------------------------------------------------------------------------
-- Classic WoW module mixing
--
-- Registered only for a loaded Classic session. Each checkbox selects the
-- owning module's complete Modern WoW drawing path; the rest of the interface
-- remains on native Classic chrome. Like a theme switch, changes apply after
-- reload so a window is never left half native and half rebuilt.
-- ---------------------------------------------------------------------------
local function BuildClassicModulesPage(parent)
  local widgets = {}
  local controls = {}
  local pageWidth = U.SETTINGS_PAGE_WIDTH
  local columnWidth = math.floor(pageWidth / 2)

  local header = U.CreateSectionHeader(parent, {
    text = U.L("CLASSIC_MODULES_PAGE"),
    width = pageWidth,
    y = -4,
  })
  table.insert(widgets, header)

  local intro = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small,
    color = M.color.textDim,
    inherits = "GameFontNormalSmall",
    justify = "LEFT",
    width = pageWidth,
  })
  if intro then
    U.AnchorSettingsDescription(intro, header.title)
    intro:SetText(U.L("CLASSIC_MODULES_INTRO"))
    table.insert(widgets, intro)
  end

  local modules = U.GetClassicModernModules()
  -- Mobile: only the unit and party frames take a Classic -> Modern WoW
  -- override there (mobile/theme.lua); every other window is mobile's own.
  if U.mobile then
    local mobileModules = {}
    local m
    for m = 1, table.getn(modules) do
      if modules[m].id == "unitframes" or modules[m].id == "partyframes" then
        table.insert(mobileModules, modules[m])
      end
    end
    modules = mobileModules
  end
  local lastRowAnchor
  local firstBox
  local i
  for i = 1, table.getn(modules) do
    local entry = modules[i]
    local row = math.floor((i - 1) / 2)
    local column = (i - 1) - row * 2
    local control = U.CreateCheckbox(parent, {
      name = "UnrealUIClassicModule" .. entry.id,
      text = U.L(entry.labelKey),
      textWidth = columnWidth - 20,
      value = U.GetClassicModernModule(entry.id),
      onChange = function(value)
        if U.SetClassicModernModule(entry.id, value) then
          U.ShowConfirm({
            owner = "settings.modern-wow-modules-reload",
            centered = true,
            text = U.L("CLASSIC_MODULES_PAGE"),
            detail = U.L("CLASSIC_MODULES_RELOAD"),
            acceptText = U.L("COMMON_OK_SHORT"),
            cancelText = U.L("COMMON_CLOSE"),
          })
        end
      end,
    })
    -- The grid hangs off the intro text rather than a page offset, so the
    -- first row sits directly below it whatever height the text wraps to.
    if i == 1 then
      if intro then
        control.SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 0, -5)
      else
        control.SetPoint("TOPLEFT", header.title, "BOTTOMLEFT", 0, -5)
      end
      firstBox = control.box
    else
      control.SetPoint("TOPLEFT", firstBox, "TOPLEFT",
                       column * columnWidth, -row * 22)
    end
    if column == 0 then lastRowAnchor = control.box end
    table.insert(controls, { control = control, id = entry.id })
    table.insert(widgets, control)
  end

  local hint = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small,
    color = M.color.textDim,
    inherits = "GameFontNormalSmall",
    justify = "LEFT",
    width = pageWidth,
  })
  if hint and lastRowAnchor then
    U.AnchorSettingsDescription(hint, lastRowAnchor)
    hint:SetText(U.L("CLASSIC_MODULES_HINT"))
    table.insert(widgets, hint)
  end

  local function Refresh()
    local n
    for n = 1, table.getn(controls) do
      controls[n].control.SetValue(U.GetClassicModernModule(controls[n].id))
    end
  end

  return widgets, Refresh
end

function S:OnInit()
  U.RegisterSettingsTab("general", U.L("SETTINGS_PAGE_GENERAL"), BuildGeneralPage)
  local profilesAfter = "general"
  -- Mobile lists it too, with the unit and party frame entries only.
  if U.GetActiveThemeStyle() == "classic-wow" then
    U.RegisterSettingsTab("classic-modules", U.L("CLASSIC_MODULES_PAGE"),
                          BuildClassicModulesPage, { after = "general" })
    profilesAfter = "classic-modules"
  end
  U.RegisterSettingsTab("profiles", U.L("SETTINGS_PAGE_PROFILES"), BuildProfilePage,
                        { after = profilesAfter })
end

function S:OnEnable()
  -- Built lazily on first open; nothing to do here beyond making sure the
  -- module exists in the registry for /uui check.
end
