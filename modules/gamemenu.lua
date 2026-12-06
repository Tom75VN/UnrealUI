-- unrealUI :: modules/gamemenu.lua
--
-- UnrealUI-owned presentation for the native GameMenuFrame (Escape menu).
-- The native buttons remain in place as the click targets, preserving every
-- client action, but an opaque mouse-transparent layer replaces their artwork.
--
-- knowledge.json / frames.stock_singletons_structure_nonvanilla: the client
-- can return no GameMenuFrame regions/children and can add its own buttons.
-- Collection is therefore capability-checked and retains the known-global
-- fallback from the working UnrealPfUI game-menu implementation.

--
-- Mobile (user request, 2026-12-03): the menu is the Modern WoW one whatever
-- theme the desktop profile picked, like every mobile surface outside the unit
-- frames (mobile/theme.lua). Only the rows with a working mobile target are
-- added: Edit Mode (user request, 2026-12-04), Unreal UI and Return to Game.
-- The client's own settings rows stay, since the grouped settings window lists
-- no Video / Sound / Interface / Key Bindings pages there (gamesettings.lua
-- gs.PageAvailable), and quick binding and the micro bar's support window are
-- not adapted there.
if not UnrealUI then return end -- mobile client: see core/init.lua
local U = UnrealUI
local M = U.media

local G = U.RegisterModule("gamemenu")

-- Draws the Modern WoW faces with no Modern WoW theme selected (mobile).
local FORCE_ART = U.mobile and true or false

local MENU_WIDTH_SCALE = 0.8
local FRAME_WIDTH = 197
local BUTTON_WIDTH = 144
local BUTTON_HEIGHT = 26
local TOP_OFFSET = 34
local BOTTOM_PADDING = 20
local SPACING = 4
local GROUP_SPACING = 18
local OPTIONS_BOTTOM_GAP = 5

-- User request, 2026-09-22: every break between two groups of rows is the same
-- number -- twice the menu's own group break, less GROUP_GAP_TRIM. It started
-- as the break below Options and below Macros, which is why it is built from
-- those two metrics, and it is now what separates any two groups so no pair of
-- sections sits closer than another.
local SECTION_GAP_SCALE = 2
local GROUP_GAP_TRIM = 4

-- Classic only: this client centres a button label high inside its own button
-- face, so every row of the native menu -- the client's own as well as the two
-- added here -- is nudged down onto the face. USER_CONFIRMED_INGAME.
local CLASSIC_TEXT_Y_OFFSET = -2

-- Classic rows are labelled in white rather than the client's gold, so the
-- redrawn rows and the two added ones read as one menu.
local CLASSIC_TEXT_COLOR = { 1, 1, 1, 1 }

local styled = false
local order
local chrome
local title
local titlePlate
local uuiButton
local bindButton
local editModeButton
local supportButton
local addOnsButton
local gameSettingsButton
local closeButton

-- Layout metrics and drawing hooks for the non-native menu. Both start as the
-- `modern` theme's; G:OnEnable swaps them once for Modern WoW (wowMenu).
local metrics = {
  frameWidth = FRAME_WIDTH,
  buttonWidth = BUTTON_WIDTH,
  buttonHeight = BUTTON_HEIGHT,
  top = TOP_OFFSET,
  bottom = BOTTOM_PADDING,
  spacing = SPACING,
  groupSpacing = GROUP_SPACING,
  -- `modern` halves the break between groups (user request, 2026-09-23);
  -- Modern WoW keeps the full one.
  groupGapScale = 0.5,
}
local skin = {}
local wowMenu = {}

local LABELS = {
  GameMenuButtonOptions = "Video",
  GameMenuButtonSoundOptions = "Sound",
  GameMenuButtonUIOptions = "Interface",
  GameMenuButtonKeybindings = "Key Bindings",
  GameMenuButtonMacros = "Macros",
  GameMenuButtonAddOns = "AddOns",
  GameMenuButtonHelp = "Help / Report Bug",
  GameMenuButtonLogout = "Logout",
  GameMenuButtonQuit = "Exit Game",
  GameMenuButtonContinue = "Return to Game",
}

-- The client still creates four separate settings rows.  The grouped Forever
-- settings window owns those pages now, so none of the individual rows belong
-- in the Escape menu.
local GAME_SETTINGS_ROWS = {
  GameMenuButtonOptions = true,
  GameMenuButtonSoundOptions = true,
  GameMenuButtonUIOptions = true,
  GameMenuButtonKeybindings = true,
}

local function IsGameSettingsRow(button)
  if U.mobile then return false end
  local name
  if button and button.GetName then pcall(function() name = button:GetName() end) end
  return name and GAME_SETTINGS_ROWS[name] or false
end

local function HideGameSettingsRows()
  if U.mobile then return end
  local name
  for name in pairs(GAME_SETTINGS_ROWS) do
    local button = U.G(name)
    if button then pcall(button.Hide, button) end
  end
  local addons = U.G("GameMenuButtonAddOns")
  if addons then pcall(addons.Hide, addons) end
end

local function IsNamed(button, name)
  return button and button == U.G(name)
end

-- The client's own AddOns row. UnrealUI's AddOns window (modules/addons.lua)
-- takes its seat on desktop, so the native row goes the way the four settings
-- rows did.
local function IsNativeAddOnsRow(button)
  if U.mobile or not button then return false end
  return IsNamed(button, "GameMenuButtonAddOns")
end

-- The caption the client drew on a native row, read raw (NativeText below
-- rewrites it for display and must not be used to recognise a row).
local function RowCaption(button)
  if not button then return nil end

  local text
  if button.GetText then pcall(function() text = button:GetText() end) end
  if (type(text) ~= "string" or text == "") and button.GetFontString then
    local fontstring
    pcall(function() fontstring = button:GetFontString() end)
    if fontstring and fontstring.GetText then
      pcall(function() text = fontstring:GetText() end)
    end
  end
  if type(text) ~= "string" or text == "" then return nil end
  return string.lower(text)
end

-- A row matched by the client's own caption global, with the English literal
-- as the last resort. This is how rows this build does not expose as globals
-- are recognised -- see IsClosingRow.
local function IsCaptioned(button, globalName, fallback)
  local caption = RowCaption(button)
  if not caption then return false end

  local expected = U.G(globalName)
  if type(expected) == "string" and expected ~= "" and
     string.lower(expected) == caption then
    return true
  end
  return string.lower(fallback) == caption
end

-- Logout and Exit Game. This client (seen on the Classic menu)
-- does not present them as GameMenuButtonLogout / GameMenuButtonQuit, so the
-- name check alone never matches here and the captions are what actually
-- resolve them. Both forms are kept so a build that does name them still works.
local function IsClosingRow(button)
  if IsNamed(button, "GameMenuButtonLogout") or
     IsNamed(button, "GameMenuButtonQuit") then return true end
  return IsCaptioned(button, "LOGOUT", "Logout") or
         IsCaptioned(button, "EXIT_GAME", "Exit Game")
end

-- Macros, resolved the same way, because the Edit Mode / Support pair seats
-- itself above that row.
local function IsMacrosRow(button)
  return IsNamed(button, "GameMenuButtonMacros") or
         IsCaptioned(button, "MACROS", "Macros")
end

local function RaiseAbove(frame, owner, amount)
  if not frame or not owner then return end
  local ok, level = pcall(owner.GetFrameLevel, owner)
  if ok and tonumber(level) then
    pcall(frame.SetFrameLevel, frame, tonumber(level) + (amount or 1))
  end
end

-- The title box sits fully above the menu. The flat menu reuses its own panel
-- border; Modern WoW wears a small diamond-metal box, the same
-- character-create-diamond-metal housing as the menu window (user request,
-- 2026-09-23), tokenised as M.modernWow.titlePlate.
local function BuildTitlePlate(parent, color, border, modernWow)
  local header = modernWow and M.modernWow.titlePlate or nil

  if modernWow then
    titlePlate = CreateFrame("Frame", "UnrealUIGameMenuTitlePlate", parent)
    titlePlate:SetWidth(header and header.minWidth or 112)
    titlePlate:SetHeight(header and header.height or 31.68)
    titlePlate:SetPoint("CENTER", parent, "TOP", 0, header and header.centerY or -3)
  else
    titlePlate = U.CreatePanel(parent, {
      name = "UnrealUIGameMenuTitlePlate",
      width = 112,
      height = 31.68,
      background = { 0.04, 0.04, 0.04, 0.40 },
      border = border,
    })
    titlePlate:SetPoint("CENTER", parent, "TOP", 0, -3)
  end
  pcall(titlePlate.EnableMouse, titlePlate, false)
  RaiseAbove(titlePlate, parent, 6)

  title = U.CreateLabel(titlePlate, {
    size = M.fontSize.large,
    color = color,
    inherits = "GameFontNormal",
  })
  title:SetText(U.L("GAMEMENU_TITLE"))
  if header then
    title:SetPoint("CENTER", titlePlate, "CENTER", 0, header.textY)
  else
    title:SetPoint("CENTER", titlePlate, "CENTER", 0, -1)
  end

end

-- The plate is the caption's own width plus the token's padding, so a
-- translated caption still sits inside the metal.
-- GetStringWidth is SUPPORTED / BEHAVIOR_VERIFIED on this client, but it can
-- report 0 before the font string has been laid out, so this runs again on
-- every layout pass rather than once at build time.
local function SizeTitlePlate()
  if not titlePlate or not title then return end
  local header = M.modernWow.titlePlate
  if not header then return end

  local textWidth
  if title.GetStringWidth then
    pcall(function() textWidth = title:GetStringWidth() end)
  end
  textWidth = tonumber(textWidth) or 0
  local width = textWidth + header.textPadding
  if width < header.minWidth then width = header.minWidth end
  pcall(titlePlate.SetWidth, titlePlate, width)
  U.ModernWowMetalFrame(titlePlate, width, header.height, FORCE_ART)
end

local function NativeText(button)
  local name
  pcall(function() name = button:GetName() end)
  if name and LABELS[name] then return LABELS[name] end

  local text
  if button.GetText then pcall(function() text = button:GetText() end) end
  if not text and button.GetFontString then
    local fontstring
    pcall(function() fontstring = button:GetFontString() end)
    if fontstring and fontstring.GetText then
      pcall(function() text = fontstring:GetText() end)
    end
  end

  if type(text) ~= "string" or text == "" then return "Option" end
  return string.gsub(text, " Options$", "")
end

-- The cover is a child frame above every native draw layer. EnableMouse(false)
-- leaves the original button as the physical click target, while the opaque
-- fill guarantees that late-restored red/stone button faces cannot show.
local function StyleNativeButton(button)
  if not button then return end

  local cover = button.uuiGameMenuCover
  if not cover then
    cover = CreateFrame("Frame", nil, button)
    cover:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    cover:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
    pcall(cover.EnableMouse, cover, false)
    RaiseAbove(cover, button, 10)
    U.CreateBackdrop(cover, {
      background = { 0.025, 0.025, 0.025, 0.96 },
      border = { 0.11, 0.11, 0.11, 1 },
    })

    local label = U.CreateLabel(cover, {
      size = M.fontSize.normal,
      color = M.color.text,
      inherits = "GameFontNormal",
    })
    label:SetPoint("CENTER", cover, "CENTER", 0, 0)
    cover.label = label
    button.uuiGameMenuCover = cover

    U.PostHookScript(button, "OnEnter", function()
      U.SetBorderColor(cover, M.Unpack(M.color.accent))
    end)
    U.PostHookScript(button, "OnLeave", function()
      U.SetBorderColor(cover, 0.11, 0.11, 0.11, 1)
    end)
  end

  -- Native OnShow/update code can restore faces; clear what is enumerable as
  -- well as keeping the opaque cover above anything that is not enumerable.
  U.RefreshStockButtonArtwork(button)
  cover.label:SetText(NativeText(button))

  local enabled = true
  if button.IsEnabled then
    local ok, value = pcall(button.IsEnabled, button)
    if ok then enabled = value and value ~= 0 end
  end
  pcall(cover.label.SetTextColor, cover.label,
        M.Unpack(enabled and M.color.text or M.color.textDim))
  cover:Show()
end

local function CollectButtons(frame)
  local buttons, seen = {}, {}

  local function Add(button)
    if not button or seen[button] then return end
    local ok, objType = pcall(button.GetObjectType, button)
    if not ok or objType ~= "Button" then return end
    seen[button] = true
    table.insert(buttons, button)
  end

  local scanOk = pcall(function()
    local _, child
    for _, child in ipairs({ frame:GetChildren() }) do Add(child) end
  end)

  if not scanOk or table.getn(buttons) == 0 then
    local known = {
      "GameMenuButtonContinue", "GameMenuButtonOptions", "GameMenuButtonUIOptions",
      "GameMenuButtonSoundOptions", "GameMenuButtonKeybindings", "GameMenuButtonMacros",
      "GameMenuButtonAddOns", "GameMenuButtonShop", "GameMenuButtonRatings",
      "GameMenuButtonHelp",
      "GameMenuButtonLogout", "GameMenuButtonQuit",
    }
    local i
    for i = 1, table.getn(known) do Add(U.G(known[i])) end
  end

  return buttons
end

local function HideMenu(frame)
  local hide = U.G("HideUIPanel")
  if type(hide) == "function" then
    pcall(hide, frame)
  else
    pcall(frame.Hide, frame)
  end
end

local function OpenSettingsPanel(frame)
  HideMenu(frame)
  U.OpenSettings(true)
end

local function OpenGameSettings(frame)
  HideMenu(frame)
  if type(U.OpenGameSettings) == "function" then
    U.OpenGameSettings()
  else
    U.Error(U.L("GAMESETTINGS_UNAVAILABLE"))
  end
end

local function OpenAddOns(frame)
  HideMenu(frame)
  if type(U.OpenAddOns) == "function" then U.OpenAddOns() end
end

local function OpenQuickBinding(frame)
  HideMenu(frame)
  if type(U.OpenQuickBind) == "function" then
    U.OpenQuickBind()
  else
    U.Error(U.L("QUICKBIND_UNAVAILABLE"))
  end
end

-- Edit mode is the UnrealUI mover overlay, the same one the settings window's
-- "Move UI" row opens. Like Quick Binding it is a mode rather than a page, so
-- the menu closes and core/mover.lua is called straight from here.
local function OpenEditMode(frame)
  HideMenu(frame)
  U.UnlockUI()
end

-- The support window is the client's own: it is what the micro bar's Help
-- button opens, and this client exposes no named global for it, so this row
-- runs that button's own OnClick handler. Button:Click is
-- RUNTIME_FAILURE_CONFIRMED broken here (knowledge.json /
-- loot.native_button_click.v1), and this client's handlers can read the
-- implicit `this` rather than their Lua argument (knowledge.json /
-- scripts.handler_arguments_direct), so `this` is pointed at the micro button
-- for the duration of the call and restored afterwards.
local function OpenSupport(frame)
  HideMenu(frame)

  local button = U.G("HelpMicroButton")
  local click
  if button then
    pcall(function() click = button:GetScript("OnClick") end)
  end
  if type(click) ~= "function" then
    U.Error(U.L("GAMEMENU_SUPPORT_UNAVAILABLE"))
    return
  end

  local previous = U.G("this")
  U.SetG("this", button)
  pcall(click, button, "LeftButton")
  U.SetG("this", previous)
end

local function EnsureOwnButtons(frame)
  -- Mobile: Edit Mode, Unreal UI and Return to Game only (see the file header).
  if U.mobile then
    if not editModeButton then
      editModeButton = skin.OwnButton(frame, "UnrealUIGameMenuEditModeButton",
        U.L("GAMEMENU_EDIT_MODE"),
        function() OpenEditMode(frame) end)
      RaiseAbove(editModeButton, frame, 20)
    end
    if not uuiButton then
      uuiButton = skin.OwnButton(frame, "UnrealUIGameMenuButton",
        "|cffffffffUnreal|cfff5ae0aUI|r",
        function() OpenSettingsPanel(frame) end, true)
      RaiseAbove(uuiButton, frame, 20)
    end
    if not closeButton then
      closeButton = skin.OwnButton(frame, "UnrealUIGameMenuCloseButton",
        U.L("GAMEMENU_RETURN"),
        function() HideMenu(frame) end)
      RaiseAbove(closeButton, frame, 20)
    end
    return
  end

  if not gameSettingsButton then
    gameSettingsButton = skin.OwnButton(frame, "UnrealUIGameMenuOptionsButton",
      U.L("GAMEMENU_OPTIONS"),
      function() OpenGameSettings(frame) end)
    RaiseAbove(gameSettingsButton, frame, 20)
  end

  if not uuiButton then
    uuiButton = skin.OwnButton(frame, "UnrealUIGameMenuButton",
      "|cffffffffUnreal|cfff5ae0aUI|r",
      function() OpenSettingsPanel(frame) end, true)
    RaiseAbove(uuiButton, frame, 20)
  end

  -- Quick binding sits directly under Edit Mode (user request, 2026-09-23)
  -- and carries the plain red face of that block. It is a mode, not a
  -- settings page, so it opens straight from here instead of through the
  -- settings window (which it would only have to close again).
  if not bindButton then
    bindButton = skin.OwnButton(frame, "UnrealUIGameMenuQuickBindButton",
      U.L("SETTINGS_QUICKBIND"),
      function() OpenQuickBinding(frame) end)
    RaiseAbove(bindButton, frame, 20)
  end

  -- Edit Mode and Support sit directly above Macros (user request,
  -- 2026-09-22). They are addon access rows like the pair above, but they
  -- belong to the native Macros/AddOns block rather than to the UnrealUI one,
  -- so they carry the plain red face the rows around them do.
  if not editModeButton then
    editModeButton = skin.OwnButton(frame, "UnrealUIGameMenuEditModeButton",
      U.L("GAMEMENU_EDIT_MODE"),
      function() OpenEditMode(frame) end)
    RaiseAbove(editModeButton, frame, 20)
  end

  if not supportButton then
    supportButton = skin.OwnButton(frame, "UnrealUIGameMenuSupportButton",
      U.L("GAMEMENU_SUPPORT"),
      function() OpenSupport(frame) end)
    RaiseAbove(supportButton, frame, 20)
  end

  -- The AddOns window's row, in the block with Edit Mode / Quick Binding /
  -- Support (user request, 2026-12-06).
  if not addOnsButton then
    addOnsButton = skin.OwnButton(frame, "UnrealUIGameMenuAddOnsButton",
      U.L("GAMEMENU_ADDONS"),
      function() OpenAddOns(frame) end)
    RaiseAbove(addOnsButton, frame, 20)
  end

  -- Labelled with the client's own wording for this row rather than "Close"
  -- (user request, 2026-09-22): it is the menu's Return to Game, and it stands
  -- in for the native GameMenuButtonContinue this module hides.
  if not closeButton then
    closeButton = skin.OwnButton(frame, "UnrealUIGameMenuCloseButton",
      U.L("GAMEMENU_RETURN"),
      function() HideMenu(frame) end)
    RaiseAbove(closeButton, frame, 20)
  end
end

local function CaptureOrder(frame, buttons)
  EnsureOwnButtons(frame)
  HideGameSettingsRows()

  local continueBtn = U.G("GameMenuButtonContinue")
  local sorted = {}
  local i
  for i = 1, table.getn(buttons) do
    local button = buttons[i]
    if button ~= continueBtn and button ~= gameSettingsButton and
       button ~= uuiButton and button ~= bindButton and
       button ~= editModeButton and button ~= supportButton and
       button ~= addOnsButton and button ~= closeButton and
       not IsNativeAddOnsRow(button) then
      table.insert(sorted, button)
    end
  end

  table.sort(sorted, function(a, b)
    local at, bt
    pcall(function() at = a:GetTop() end)
    pcall(function() bt = b:GetTop() end)
    return (at or 0) > (bt or 0)
  end)

  local result, settingsInserted = {}, false
  local closing = {}
  local editInserted = false

  -- The pair seats itself above Macros; when this client shows no Macros row
  -- it falls in just above the UnrealUI block instead, so the rows exist
  -- whatever the menu contains.
  -- Rows that were not built (mobile) are skipped, never inserted as nil.
  local function InsertOwn(button)
    if button then table.insert(result, button) end
  end

  local function InsertEditPair()
    if editInserted then return end
    InsertOwn(editModeButton)
    InsertOwn(bindButton)
    InsertOwn(supportButton)
    InsertOwn(addOnsButton)
    editInserted = true
  end

  for i = 1, table.getn(sorted) do
    local button = sorted[i]
    if IsGameSettingsRow(button) then
      if not settingsInserted then
        InsertOwn(gameSettingsButton)
        settingsInserted = true
      end
    elseif IsClosingRow(button) then
      -- Held back and re-seated at the bottom below.
      table.insert(closing, button)
    else
      if IsMacrosRow(button) then InsertEditPair() end
      table.insert(result, button)
    end
  end
  if not settingsInserted then InsertOwn(gameSettingsButton) end
  InsertEditPair()
  InsertOwn(uuiButton)

  -- Logout and Exit Game close the menu out directly above Close (user
  -- request, 2026-09-22), keeping the order the client listed them in.
  for i = 1, table.getn(closing) do
    table.insert(result, closing[i])
  end
  InsertOwn(closeButton)

  -- Replaced by the UnrealUI-owned Close row above.
  if continueBtn then pcall(continueBtn.Hide, continueBtn) end
  return result
end

local function ButtonGroup(button)
  if button == closeButton then return 5 end
  if IsClosingRow(button) then return 4 end
  if button == uuiButton or button == bindButton or
     button == editModeButton or button == supportButton or
     button == addOnsButton or
     IsNamed(button, "GameMenuButtonKeybindings") or
     IsMacrosRow(button) or
     IsNamed(button, "GameMenuButtonAddOns") then return 3 end
  -- Options replaces the old Video row immediately below Donation Rewards.
  -- It stays in that top group; the next native group supplies the section
  -- break below it.
  if button == gameSettingsButton then return 1 end
  return 1
end

-- The one break between any two groups (user request, 2026-09-22), derived
-- from whatever metrics the active skin supplied so both themes keep their own
-- density.
local function GroupGap()
  local gap = (metrics.groupSpacing + OPTIONS_BOTTOM_GAP) * SECTION_GAP_SCALE
             - GROUP_GAP_TRIM
  gap = gap * metrics.groupGapScale
  if gap < 0 then gap = 0 end
  return gap
end

-- Options and Macros close a section without the next row changing group, so
-- they ask for the break themselves.
local function EndsSection(button)
  return button == gameSettingsButton or IsMacrosRow(button)
end

-- The first native row (Donation Rewards) is enabled on every layout by user
-- request (2026-11-30): the client can show it disabled. Matched by position,
-- as the user named it; its native name is not in the compatibility evidence.
local function EnableDonationRow(button)
  if not button or not button.IsEnabled or not button.Enable then return end
  local ok, value = pcall(button.IsEnabled, button)
  if ok and (not value or value == 0) then pcall(button.Enable, button) end
end

local function IsShownRow(button)
  local shown = true
  pcall(function() shown = button:IsShown() and true or false end)
  return shown
end

-- The gap above `button`, from the row before it (unscaled).
local function RowGap(previous, previousGroup, group)
  if group ~= previousGroup or EndsSection(previous) then return GroupGap() end
  return metrics.spacing
end

-- ---------------------------------------------------------------------------
-- Mobile sizing (user request, 2026-12-03): rows big enough to tap, the menu
-- filling the screen's height. Every row, gap and label grows by one factor
-- worked out from the rows shown on this opening, so the menu is as tall as
-- the screen less a margin and the title plate above it. The width grows
-- with it up to `maxWidthScale`, so a tall screen does not make a wide menu.
-- The window's top and bottom insets keep their units.
-- ---------------------------------------------------------------------------
local mobileMenu = {
  margin = 8,        -- units kept clear above the plate and below the menu
  plateOverhang = 13, -- title plate reach above the window's top edge
  maxScale = 3,
  maxWidthScale = 2,
  maxFontScale = 1.7,
}

-- The screen's height in the menu's own units.
function mobileMenu.ScreenHeight(frame)
  local parent = U.G("UIParent")
  if not parent then return nil end
  local height, parentScale, frameScale
  pcall(function()
    height = parent:GetHeight()
    parentScale = parent:GetEffectiveScale()
    frameScale = frame:GetEffectiveScale()
  end)
  height, parentScale, frameScale = tonumber(height), tonumber(parentScale),
                                    tonumber(frameScale)
  if not height or height <= 0 then return nil end
  if parentScale and frameScale and parentScale > 0 and frameScale > 0 then
    height = height * parentScale / frameScale
  end
  return height
end

-- 1 on desktop; on mobile the factor that makes the menu fill the height.
function mobileMenu.Scale(frame)
  if not U.mobile then return 1 end

  local rows, gaps = 0, 0
  local previous, previousGroup
  local i
  for i = 1, table.getn(order) do
    local button = order[i]
    if IsShownRow(button) then
      local group = ButtonGroup(button)
      if previous then gaps = gaps + RowGap(previous, previousGroup, group) end
      rows = rows + 1
      previous, previousGroup = button, group
    end
  end
  if rows == 0 then return 1 end

  local screen = mobileMenu.ScreenHeight(frame)
  if not screen then return 1 end
  local target = screen - mobileMenu.plateOverhang - mobileMenu.margin * 2
                 - metrics.top - metrics.bottom
  local scale = target / (rows * metrics.buttonHeight + gaps)
  if scale < 1 then scale = 1 end
  if scale > mobileMenu.maxScale then scale = mobileMenu.maxScale end
  return scale
end

-- Centres the menu in the space left once the plate's reach is kept clear.
function mobileMenu.Place(frame)
  local parent = U.G("UIParent")
  if not parent then return end
  pcall(frame.ClearAllPoints, frame)
  pcall(frame.SetPoint, frame, "CENTER", parent, "CENTER", 0,
        -mobileMenu.plateOverhang / 2)
end

-- The red face's caps keep their aspect at the new height, and the label
-- grows with the row.
function mobileMenu.Dress(button, height, scale)
  local owner = button.uuiGameMenuCover or button
  if owner.uuiModernWowAction then
    U.ModernWowRedButtonFace(owner, height, nil, FORCE_ART)
  end
  local label = owner.label
  if label then
    local fontScale = scale
    if fontScale > mobileMenu.maxFontScale then fontScale = mobileMenu.maxFontScale end
    U.SetFont(label, M.fontSize.normal * fontScale)
  end
end

local function Layout(frame)
  HideGameSettingsRows()
  order = order or CaptureOrder(frame, CollectButtons(frame))
  EnableDonationRow(order[1])

  local continueBtn = U.G("GameMenuButtonContinue")
  if continueBtn then pcall(continueBtn.Hide, continueBtn) end

  local scale = mobileMenu.Scale(frame)
  local widthScale = scale
  if widthScale > mobileMenu.maxWidthScale then widthScale = mobileMenu.maxWidthScale end
  local buttonWidth = metrics.buttonWidth * widthScale
  local buttonHeight = metrics.buttonHeight * scale
  local frameWidth = metrics.frameWidth + buttonWidth - metrics.buttonWidth

  local previous
  local previousGroup
  local height = metrics.top
  local i

  for i = 1, table.getn(order) do
    local button = order[i]

    if IsShownRow(button) then
      if button ~= gameSettingsButton and button ~= uuiButton and button ~= bindButton and
         button ~= editModeButton and button ~= supportButton and
         button ~= addOnsButton and button ~= closeButton then
        skin.StyleRow(button)
      end

      button:ClearAllPoints()
      pcall(button.SetWidth, button, buttonWidth)
      pcall(button.SetHeight, button, buttonHeight)
      if U.mobile then mobileMenu.Dress(button, buttonHeight, scale) end

      local group = ButtonGroup(button)
      if previous then
        local gap = RowGap(previous, previousGroup, group) * scale
        button:SetPoint("TOP", previous, "BOTTOM", 0, -gap)
        height = height + gap
      else
        button:SetPoint("TOP", frame, "TOP", 0, -metrics.top)
      end

      height = height + buttonHeight
      previous = button
      previousGroup = group
    end
  end

  frame:SetWidth(frameWidth)
  frame:SetHeight(height + metrics.bottom)
  if U.mobile then mobileMenu.Place(frame) end
  skin.AfterLayout(frame, frameWidth, height + metrics.bottom)
end

local function BuildChrome(frame)
  U.StripStockTextures(frame)
  pcall(frame.SetBackdrop, frame, nil)
  pcall(frame.SetBackdropBorderColor, frame, 0, 0, 0, 0)

  chrome = U.CreatePanel(frame, {
    name = "UnrealUIGameMenuChrome",
    background = { 0.04, 0.04, 0.04, 0.40 },
    border = { 0.10, 0.10, 0.10, 1 },
  })
  chrome:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  chrome:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
  pcall(chrome.EnableMouse, chrome, false)
  RaiseAbove(chrome, frame, 5)

  BuildTitlePlate(chrome, M.color.accent, { 0.10, 0.10, 0.10, 1 })
end

skin.StyleRow = StyleNativeButton
skin.BuildChrome = BuildChrome
skin.AfterLayout = function() end
skin.OwnButton = function(frame, name, text, onClick)
  return U.CreateButton(frame, {
    name = name,
    text = text,
    width = BUTTON_WIDTH,
    height = BUTTON_HEIGHT,
    background = { 0.025, 0.025, 0.025, 0.96 },
    border = { 0.11, 0.11, 0.11, 1 },
    onClick = onClick,
  })
end

-- ---------------------------------------------------------------------------
-- Modern WoW skin
--
-- The `modern` menu above, drawn with the theme's media instead of flat
-- surfaces. G:OnEnable selects it once; the ordering, grouping, hooks and
-- native strip are the modern path's own. Only what is drawn changes:
--  * chrome: the diamond-metal housing and its translucent bed
--    (M.modernWow.metalFrame) with an owned gold title;
--  * each native row: the modern path's child cover -- above every native
--    draw layer, taking no mouse, so the row stays the click target --
--    dressed with the measured 128RedButton three-slice and an owned label;
--  * the UnrealUI, Quick Binding and Close rows: plain owned buttons with the
--    same face, never U.CreateButton's flat surface or a native template.
-- Alpha is never used to hide native art: it did not hide this client's menu
-- rows (USER_CONFIRMED_INGAME, 2026-09-13 screenshot), and the covers, being
-- children of those rows, would inherit it.
-- ---------------------------------------------------------------------------
function wowMenu.Label(owner)
  local token = M.modernWow.gameMenu
  local label = U.CreateLabel(owner, {
    size = M.fontSize.normal,
    color = M.color.text,
    inherits = "GameFontNormal",
  })
  if label then label:SetPoint("CENTER", owner, "CENTER", 0, token.labelY) end
  return label
end

function wowMenu.StyleRow(button)
  if not button then return end
  local token = M.modernWow.gameMenu

  local cover = button.uuiGameMenuCover
  if not cover then
    cover = CreateFrame("Frame", nil, button)
    cover:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    cover:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
    pcall(cover.EnableMouse, cover, false)
    RaiseAbove(cover, button, 10)
    cover.label = wowMenu.Label(cover)
    button.uuiGameMenuCover = cover

    U.PostHookScript(button, "OnEnter", function()
      U.ModernWowPaintRedButton(cover, true)
      wowMenu.ColorLabel(cover, true)
    end)
    U.PostHookScript(button, "OnLeave", function()
      U.ModernWowPaintRedButton(cover, false)
      wowMenu.ColorLabel(cover, false)
    end)
  end
  if type(U.ModernWowRedButtonInput) == "function" then
    U.ModernWowRedButtonInput(button, cover)
  end

  -- As in StyleNativeButton: clear what is enumerable, and let the cover's
  -- face hide anything that is not.
  U.RefreshStockButtonArtwork(button)
  U.ModernWowRedButtonFace(cover, token.buttonHeight, nil, FORCE_ART)

  local enabled = true
  if button.IsEnabled then
    local ok, value = pcall(button.IsEnabled, button)
    if ok then enabled = value and value ~= 0 end
  end
  cover.enabled = enabled
  -- Every row, Donation Rewards included, wears the red face on desktop and
  -- mobile (user request, 2026-12-03; it drew the grey cell since 2026-09-13).
  U.ModernWowSetRedButtonGrey(cover, false)
  U.ModernWowSetRedButtonDisabled(cover, not enabled)
  if cover.label then
    cover.label:SetText(NativeText(button))
    wowMenu.ColorLabel(cover, false)
  end
  -- The row's own caption can be wider than the face and show past its ends
  -- (mobile screenshot, 2026-12-03: "Touch Controls Tutorial", "Donation
  -- Rewards"); the cover's label replaces it. Re-hidden on every pass, as
  -- the client can restore it.
  local caption
  if button.GetFontString then
    pcall(function() caption = button:GetFontString() end)
  end
  if caption and caption.Hide then pcall(caption.Hide, caption) end
  cover:Show()
end

-- Rows keep their neutral label and hover through the face; a disabled row
-- dims it.
function wowMenu.ColorLabel(cover, hovered)
  if not cover.label then return end
  local color = M.color.text
  if not cover.enabled then color = M.color.textDim end
  pcall(cover.label.SetTextColor, cover.label, M.Unpack(color))
end

-- `gold` draws the gold-rimmed atlas (the UnrealUI row).
function wowMenu.OwnButton(frame, name, text, onClick, gold)
  local token = M.modernWow.gameMenu
  local button = CreateFrame("Button", name, frame)
  if not button then return nil end
  button:SetWidth(token.buttonWidth)
  button:SetHeight(token.buttonHeight)
  pcall(button.EnableMouse, button, true)
  button:SetScript("OnClick", onClick)

  button.label = wowMenu.Label(button)
  if button.label then button.label:SetText(text) end
  U.ModernWowRedButtonFace(button, token.buttonHeight, gold, FORCE_ART)

  button:SetScript("OnEnter", function()
    U.ModernWowPaintRedButton(button, true)
  end)
  button:SetScript("OnLeave", function()
    U.ModernWowPaintRedButton(button, false)
  end)
  if type(U.ModernWowRedButtonInput) == "function" then
    U.ModernWowRedButtonInput(button)
  end
  return button
end

-- The menu's own backdrop is the second, inset background that stops short of
-- the metal frame. SetBackdrop(nil) is not a documented way to clear one and
-- left it drawing, so both of its colours are zeroed instead -- the verified
-- way to silence native backdrop art on this client (knowledge:
-- rendering.setbackdrop_keeps_native_edge_art). Re-applied on every layout
-- pass in case the client repaints it; the housing's own bed is the only
-- background left.
function wowMenu.ClearNativeBackdrop(frame)
  pcall(frame.SetBackdropColor, frame, 0, 0, 0, 0)
  pcall(frame.SetBackdropBorderColor, frame, 0, 0, 0, 0)
end

function wowMenu.BuildChrome(frame)
  U.StripStockTextures(frame)
  wowMenu.ClearNativeBackdrop(frame)

  local token = M.modernWow.gameMenu
  chrome = CreateFrame("Frame", "UnrealUIGameMenuChrome", frame)
  chrome:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  chrome:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
  pcall(chrome.EnableMouse, chrome, false)
  RaiseAbove(chrome, frame, 5)

  -- The plate is its own small metal box, drawn by SizeTitlePlate; the
  -- housing below is still the window's own.
  BuildTitlePlate(chrome, token.titleColor, nil, true)
  SizeTitlePlate()
end

-- The housing is placed from the size Layout just gave the menu; the chrome
-- is anchored to it and may not report that size yet.
function wowMenu.AfterLayout(frame, width, height)
  wowMenu.ClearNativeBackdrop(frame)
  if chrome then U.ModernWowMetalFrame(chrome, width, height, FORCE_ART) end
  SizeTitlePlate()
end

function wowMenu.Select()
  local token = M.modernWow.gameMenu
  if not token or type(U.ModernWowMetalFrame) ~= "function" then return false end

  metrics.frameWidth = token.width
  metrics.buttonWidth = token.buttonWidth
  metrics.buttonHeight = token.buttonHeight
  metrics.top = token.top
  metrics.bottom = token.bottom
  metrics.spacing = token.spacing
  metrics.groupSpacing = token.groupSpacing
  metrics.groupGapScale = 1

  skin.StyleRow = wowMenu.StyleRow
  skin.OwnButton = wowMenu.OwnButton
  skin.BuildChrome = wowMenu.BuildChrome
  skin.AfterLayout = wowMenu.AfterLayout
  return true
end


-- Classic WoW keeps the client's own menu chrome, so none of the restyling
-- above runs there. The UnrealUI and Quick Binding rows are addon access
-- rather than decoration, so Classic still gets them: they are built from the
-- client's own menu-button template (with its faces copied by hand when that
-- template is unavailable, as UnrealPfUI's menu entry has to do here), placed
-- above the client's "Return to Game" row, and the frame is grown to fit.
--
-- Everything else on the frame is left exactly as the client drew it.
local classicMenu = {}

function classicMenu.Number(object, method)
  if not object or not object[method] then return nil end
  local ok, value = pcall(object[method], object)
  if not ok then return nil end
  return tonumber(value)
end

-- USER_CONFIRMED_INGAME: EnableMouse(false) on a sibling Button above these
-- native rows does not pass input through on this client. Keep the replacement
-- face below the transparent native row instead, so engine-dispatched clicks
-- still reach the row's original handler (including handlers that read the
-- client's implicit `this` rather than their Lua argument).
function classicMenu.PlaceVisualBelow(visual, row)
  local rowLevel = classicMenu.Number(row, "GetFrameLevel")
  local visualLevel = classicMenu.Number(visual, "GetFrameLevel")
  if rowLevel and visualLevel and visualLevel >= rowLevel then
    -- Child frame levels can be clamped to their parent's level, so lowering
    -- the visual is not sufficient. Raise the transparent native target one
    -- level instead; subsequent passes leave the stable ordering untouched.
    pcall(row.SetFrameLevel, row, visualLevel + 1)
  end
end

function classicMenu.CopyFace(button, source, getter, setter)
  if not button or not source then return end
  if not button[setter] or not source[getter] then return end

  local ok, region = pcall(source[getter], source)
  if not ok or not region or not region.GetTexture then return end

  local pathOk, path = pcall(region.GetTexture, region)
  if not pathOk or type(path) ~= "string" or path == "" then return end
  if not pcall(button[setter], button, path) then return end

  -- The stock faces are slices of a shared file. Copy the coordinates when
  -- this client exposes them; when it does not, the whole file is left in
  -- place rather than guessing an atlas rectangle.
  if not region.GetTexCoord then return end
  local applied
  local appliedOk, value = pcall(button[getter], button)
  if appliedOk then applied = value end
  if not applied or not applied.SetTexCoord then return end

  local coord = { pcall(region.GetTexCoord, region) }
  if coord[1] and table.getn(coord) == 9 then
    pcall(applied.SetTexCoord, applied, coord[2], coord[3], coord[4], coord[5],
          coord[6], coord[7], coord[8], coord[9])
  end
end

-- The rows this module owns are recognised by name as well as by identity.
-- /uui menu showed both of them coming back out of GetChildren() as native
-- rows even though they were stored here, so the layout re-anchored them into
-- a cycle and threw them off screen (top -104252). Whatever makes the stored
-- reference and the enumerated child compare unequal on this client, the name
-- is the client's own and cannot drift.
classicMenu.OWN = {
  ["UnrealUIGameMenuOptionsButton"] = true,
  ["UnrealUIGameMenuButton"] = true,
  ["UnrealUIGameMenuQuickBindButton"] = true,
  ["UnrealUIGameMenuEditModeButton"] = true,
  ["UnrealUIGameMenuSupportButton"] = true,
  ["UnrealUIGameMenuAddOnsButton"] = true,
}

function classicMenu.NameOf(object)
  if not object or not object.GetName then return nil end
  local name
  pcall(function() name = object:GetName() end)
  if type(name) ~= "string" then return nil end
  return name
end

function classicMenu.IsOwn(button)
  if not button then return false end
  if button == classicMenu.settings or button == classicMenu.bind or
     button == classicMenu.editMode or button == classicMenu.support or
     button == classicMenu.addOns then
    return true
  end
  if button.uuiClassicMenuVisual then return true end
  if button.uuiClassicMenuRow then return true end

  local name = classicMenu.NameOf(button)
  return (name and classicMenu.OWN[name]) and true or false
end

function classicMenu.Shown(object)
  if not object or not object.IsShown then return false end
  local ok, value = pcall(object.IsShown, object)
  return (ok and value and value ~= 0) and true or false
end

function classicMenu.HasFace(button)
  if not button or not button.GetNormalTexture then return false end
  local ok, texture = pcall(button.GetNormalTexture, button)
  if not ok or not texture or not texture.GetTexture then return false end
  local pathOk, path = pcall(texture.GetTexture, texture)
  return (pathOk and type(path) == "string" and path ~= "") and true or false
end

function classicMenu.FindTemplate(frame)
  local known = {
    "GameMenuButtonContinue", "GameMenuButtonOptions", "GameMenuButtonKeybindings",
    "GameMenuButtonLogout", "GameMenuButtonQuit",
  }
  local i
  for i = 1, table.getn(known) do
    local button = U.G(known[i])
    if button then return button end
  end

  local buttons = CollectButtons(frame)
  return buttons[1]
end

-- The client's own fontstring is the label whenever the button has one.
--
-- /uui menu showed a button built from the client's menu template carrying its
-- own fontstring while this module held a second one it had created: both drew
-- the same text, and only the module's copy moved, so the visible label never
-- shifted. GetFontString() can still be nil at creation time, so the lookup is
-- repeated on every pass and the created fallback is dropped as soon as the
-- client's own label is carrying the text.
function classicMenu.Label(button)
  if not button then return nil end

  local fontstring
  if button.GetFontString then
    local ok, value = pcall(button.GetFontString, button)
    if ok then fontstring = value end
  end
  if not fontstring or fontstring == button.uuiLabel then
    return button.uuiLabel or fontstring
  end

  local text
  pcall(function() text = fontstring:GetText() end)
  if type(text) ~= "string" or text == "" then
    -- The client's label is not carrying the text yet; keep drawing our own.
    return button.uuiLabel or fontstring
  end

  local spare = button.uuiLabel
  if spare and spare ~= fontstring then
    pcall(spare.SetText, spare, "")
    pcall(spare.Hide, spare)
    button.uuiLabel = nil
  end
  return fontstring
end

function classicMenu.SetLabelText(button, text)
  if not button then return end
  button.uuiText = text or button.uuiText

  if button.SetText then pcall(button.SetText, button, button.uuiText) end

  local label = classicMenu.Label(button)
  if not label then
    if not button.CreateFontString then return end
    label = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pcall(button.SetFontString, button, label)
    button.uuiLabel = label
  end

  local applied
  pcall(function() applied = label:GetText() end)
  if applied ~= button.uuiText then
    pcall(label.SetText, label, button.uuiText)
  end
  pcall(label.SetTextColor, label, M.Unpack(CLASSIC_TEXT_COLOR))
end

-- Re-applied on every layout pass, not only at creation: a label owned by the
-- client's template is the client's to move, and an anchor set once at
-- creation is not guaranteed to survive its next pass over the frame.
function classicMenu.AlignLabel(button)
  local label = classicMenu.Label(button)
  if not label or not label.SetPoint then return end

  pcall(label.ClearAllPoints, label)
  pcall(label.SetPoint, label, "CENTER", button, "CENTER", 0,
        CLASSIC_TEXT_Y_OFFSET)
end

function classicMenu.RowText(row)
  local text
  if row and row.GetText then pcall(function() text = row:GetText() end) end

  if type(text) ~= "string" or text == "" then
    local label = classicMenu.Label(row)
    if label and label.GetText then
      pcall(function() text = label:GetText() end)
    end
  end
  if type(text) ~= "string" then text = "" end
  return text
end

-- Build the same template-backed visual used by the two addon-owned rows. It is
-- a sibling rather than a child so the native row can be made fully transparent
-- without also hiding this replacement.
function classicMenu.CreateRowVisual(row)
  local parent
  pcall(function() parent = row:GetParent() end)
  if not parent then parent = U.G("GameMenuFrame") end
  if not parent then return nil end

  local visual
  pcall(function()
    visual = CreateFrame("Button", nil, parent, "GameMenuButtonTemplate")
  end)
  if not visual then visual = CreateFrame("Button", nil, parent) end
  if not visual then return nil end

  visual.uuiClassicMenuVisual = true
  pcall(visual.EnableMouse, visual, false)

  if not classicMenu.HasFace(visual) then
    local source = classicMenu.settings or classicMenu.bind or classicMenu.template
    classicMenu.CopyFace(visual, source, "GetNormalTexture", "SetNormalTexture")
    classicMenu.CopyFace(visual, source, "GetPushedTexture", "SetPushedTexture")
    classicMenu.CopyFace(visual, source, "GetHighlightTexture", "SetHighlightTexture")
  end

  if not classicMenu.HasFace(visual) then
    U.CreateBackdrop(visual, {
      background = { 0.025, 0.025, 0.025, 0.96 },
      border = { 0.11, 0.11, 0.11, 1 },
    })
  end

  classicMenu.PlaceVisualBelow(visual, row)

  -- The visual remains mouse-transparent and below the real target. Mirror the
  -- native row's interaction state onto it. All calls are capability-checked.
  U.PostHookScript(row, "OnEnter", function()
    if visual.LockHighlight then pcall(visual.LockHighlight, visual) end
  end)
  U.PostHookScript(row, "OnLeave", function()
    if visual.UnlockHighlight then pcall(visual.UnlockHighlight, visual) end
  end)
  U.PostHookScript(row, "OnMouseDown", function()
    if visual.SetButtonState then
      pcall(visual.SetButtonState, visual, "PUSHED")
    end
  end)
  U.PostHookScript(row, "OnMouseUp", function()
    if visual.SetButtonState then
      pcall(visual.SetButtonState, visual, "NORMAL")
    end
  end)

  return visual
end

-- The original row remains shown, enabled and anchored as the physical click
-- target, but alpha zero removes every piece of its independently rendered art
-- and text. The visible sibling behind it is a real GameMenuButtonTemplate,
-- just like Unreal UI and Quick Binding. This avoids Button:Click, which is
-- RUNTIME_FAILURE_CONFIRMED broken on this client
-- (behavior.json / loot.native_button_click.v1).
function classicMenu.CoverRow(row)
  if not row then return end

  if not row.uuiRowText or row.uuiRowText == "" then
    row.uuiRowText = classicMenu.RowText(row)
  end

  local visual = row.uuiRowVisual
  if not visual then
    visual = classicMenu.CreateRowVisual(row)
    row.uuiRowVisual = visual
  end
  if not visual then return end

  local width = classicMenu.Number(row, "GetWidth")
  local height = classicMenu.Number(row, "GetHeight")
  if width and width > 0 then pcall(visual.SetWidth, visual, width) end
  if height and height > 0 then pcall(visual.SetHeight, visual, height) end
  visual:ClearAllPoints()
  visual:SetPoint("CENTER", row, "CENTER", 0, 0)
  classicMenu.PlaceVisualBelow(visual, row)
  classicMenu.SetLabelText(visual, row.uuiRowText)
  classicMenu.AlignLabel(visual)
  if visual.SetButtonState then
    pcall(visual.SetButtonState, visual, "NORMAL")
  end
  visual:Show()

  -- Re-applied on every layout pass because the native menu may restore alpha
  -- while rebuilding its rows. Alpha does not remove the button or its scripts.
  pcall(row.SetAlpha, row, 0)
end

function classicMenu.CreateButton(frame, name, text, onClick)
  -- A button under this name from an earlier pass is reused rather than
  -- replaced: creating a second one would leave the first orphaned on the
  -- frame, still drawing, with the global pointing at the newer object.
  local button = U.G(name)
  if not button then
    pcall(function()
      button = CreateFrame("Button", name, frame, "GameMenuButtonTemplate")
    end)
  end
  if not button then button = CreateFrame("Button", name, frame) end
  if not button then return nil end
  button.uuiClassicMenuRow = true

  -- A template button already carries the client's faces; anything else has
  -- them copied off a real menu row.
  if not classicMenu.HasFace(button) then
    local source = classicMenu.template
    classicMenu.CopyFace(button, source, "GetNormalTexture", "SetNormalTexture")
    classicMenu.CopyFace(button, source, "GetPushedTexture", "SetPushedTexture")
    classicMenu.CopyFace(button, source, "GetHighlightTexture", "SetHighlightTexture")
  end

  if not classicMenu.HasFace(button) then
    -- This client exposed no reusable menu-button art. A visible row beats an
    -- invisible one, so it falls back to UnrealUI's own flat surface.
    U.CreateBackdrop(button, {
      background = { 0.025, 0.025, 0.025, 0.96 },
      border = { 0.11, 0.11, 0.11, 1 },
    })
    U.Debug("classic game menu: no native button face, using the flat fallback")
  end

  classicMenu.SetLabelText(button, text)
  classicMenu.AlignLabel(button)

  button:SetScript("OnClick", onClick)

  -- A size and a point before the first layout: a plain button starts at 0x0
  -- and unanchored, which would leave the row invisible if the layout pass
  -- below it never ran. Both are replaced the moment it does.
  local width = classicMenu.Number(classicMenu.template, "GetWidth")
  local height = classicMenu.Number(classicMenu.template, "GetHeight")
  pcall(button.SetWidth, button, (width and width > 0) and width or BUTTON_WIDTH)
  pcall(button.SetHeight, button, (height and height > 0) and height or BUTTON_HEIGHT)
  button:ClearAllPoints()
  button:SetPoint("BOTTOM", frame, "BOTTOM", 0, BOTTOM_PADDING)

  -- The client can draw menu art above a plain child, exactly as the Modern
  -- path has to allow for, so the row is lifted clear of the frame.
  RaiseAbove(button, frame, 20)
  button:Show()
  return button
end

function classicMenu.Ensure(frame)
  if classicMenu.options and classicMenu.settings and classicMenu.bind and
     classicMenu.editMode and classicMenu.support and classicMenu.addOns then
    return
  end
  classicMenu.template = classicMenu.template or classicMenu.FindTemplate(frame)

  classicMenu.options = classicMenu.options or classicMenu.CreateButton(
    frame, "UnrealUIGameMenuOptionsButton", U.L("GAMEMENU_OPTIONS"),
      function() OpenGameSettings(frame) end)

  classicMenu.settings = classicMenu.settings or classicMenu.CreateButton(
    frame, "UnrealUIGameMenuButton", "|cffffffffUnreal|cfff5ae0aUI|r",
      function() OpenSettingsPanel(frame) end)

  classicMenu.bind = classicMenu.bind or classicMenu.CreateButton(
    frame, "UnrealUIGameMenuQuickBindButton", "Quick Binding",
      function() OpenQuickBinding(frame) end)

  -- Seated above Macros by classicMenu.CaptureOrder, as on the Modern menus.
  classicMenu.editMode = classicMenu.editMode or classicMenu.CreateButton(
    frame, "UnrealUIGameMenuEditModeButton", U.L("GAMEMENU_EDIT_MODE"),
      function() OpenEditMode(frame) end)

  classicMenu.support = classicMenu.support or classicMenu.CreateButton(
    frame, "UnrealUIGameMenuSupportButton", U.L("GAMEMENU_SUPPORT"),
      function() OpenSupport(frame) end)

  classicMenu.addOns = classicMenu.addOns or classicMenu.CreateButton(
    frame, "UnrealUIGameMenuAddOnsButton", U.L("GAMEMENU_ADDONS"),
      function() OpenAddOns(frame) end)
end

-- Native rows, top to bottom, excluding the two UnrealUI adds.
function classicMenu.Rows(frame)
  local buttons = CollectButtons(frame)
  local rows = {}
  local i
  for i = 1, table.getn(buttons) do
    local button = buttons[i]
    if not classicMenu.IsOwn(button) and classicMenu.Shown(button) then
      table.insert(rows, button)
    end
  end

  table.sort(rows, function(a, b)
    local at, bt
    pcall(function() at = a:GetTop() end)
    pcall(function() bt = b:GetTop() end)
    return (at or 0) > (bt or 0)
  end)
  return rows
end

-- Return to Game, by name or by the client's caption, as IsClosingRow resolves
-- Logout and Exit Game.
function classicMenu.IsReturnRow(button)
  return IsNamed(button, "GameMenuButtonContinue") or
         IsCaptioned(button, "RETURN_TO_GAME", "Return to Game")
end

-- The client's own spacing is read once, from the untouched native layout.
-- Measuring again later would read back the layout this module applied. The
-- ordinary row spacing is the smallest gap between two visible rows; the gap
-- above Return to Game is the client's own group break; the insets are how far
-- the first row sits below the frame's top and the last row above its bottom.
function classicMenu.Measure(frame, rows)
  if classicMenu.measured then return end
  classicMenu.measured = true

  local count = table.getn(rows)
  local smallest
  local i
  for i = 2, count do
    local bottom = classicMenu.Number(rows[i - 1], "GetBottom")
    local top = classicMenu.Number(rows[i], "GetTop")
    if bottom and top and bottom >= top then
      local gap = bottom - top
      if not smallest or gap < smallest then smallest = gap end
      if classicMenu.IsReturnRow(rows[i]) then classicMenu.returnGap = gap end
    end
  end
  classicMenu.rowGap = smallest or 1

  local frameTop = classicMenu.Number(frame, "GetTop")
  local frameBottom = classicMenu.Number(frame, "GetBottom")
  local firstTop = classicMenu.Number(rows[1], "GetTop")
  local lastBottom = classicMenu.Number(rows[count], "GetBottom")
  if frameTop and firstTop then classicMenu.topInset = frameTop - firstTop end
  if frameBottom and lastBottom then
    classicMenu.bottomInset = lastBottom - frameBottom
  end
end

-- The same row order the Modern menus build in CaptureOrder (user request,
-- 2026-09-23): Options takes the first settings row's seat, Edit Mode / Quick
-- Binding / Support sit directly above Macros, Unreal UI follows that block,
-- and Logout / Exit Game close the menu out above Return to Game. Captured
-- once, from the untouched native order, as the Modern path keeps its own.
function classicMenu.CaptureOrder(frame)
  local buttons = CollectButtons(frame)
  local native = {}
  local i
  for i = 1, table.getn(buttons) do
    local button = buttons[i]
    -- The hidden settings rows stay in the sort: their seat is Options'.
    if not classicMenu.IsOwn(button) and
       (IsGameSettingsRow(button) or classicMenu.Shown(button)) then
      table.insert(native, button)
    end
  end

  table.sort(native, function(a, b)
    local at, bt
    pcall(function() at = a:GetTop() end)
    pcall(function() bt = b:GetTop() end)
    return (at or 0) > (bt or 0)
  end)

  local result, closing, returnRow = {}, {}, nil
  local settingsInserted, editInserted = false, false

  local function InsertEditBlock()
    if editInserted then return end
    table.insert(result, classicMenu.editMode)
    table.insert(result, classicMenu.bind)
    table.insert(result, classicMenu.support)
    table.insert(result, classicMenu.addOns)
    editInserted = true
  end

  for i = 1, table.getn(native) do
    local button = native[i]
    if IsGameSettingsRow(button) then
      if not settingsInserted then
        table.insert(result, classicMenu.options)
        settingsInserted = true
      end
    elseif IsNativeAddOnsRow(button) then
      -- Replaced by the AddOns window's own row above.
    elseif classicMenu.IsReturnRow(button) then
      returnRow = button
    elseif IsClosingRow(button) then
      table.insert(closing, button)
    else
      if IsMacrosRow(button) then InsertEditBlock() end
      table.insert(result, button)
    end
  end
  if not settingsInserted then table.insert(result, classicMenu.options) end
  InsertEditBlock()
  table.insert(result, classicMenu.settings)

  for i = 1, table.getn(closing) do
    table.insert(result, closing[i])
  end
  if returnRow then table.insert(result, returnRow) end
  return result
end

-- ButtonGroup / EndsSection for the Classic rows, so both menus break in the
-- same places.
function classicMenu.Group(button)
  if classicMenu.IsReturnRow(button) then return 5 end
  if IsClosingRow(button) then return 4 end
  if button == classicMenu.settings or button == classicMenu.bind or
     button == classicMenu.editMode or button == classicMenu.support or
     button == classicMenu.addOns or
     IsMacrosRow(button) or IsNamed(button, "GameMenuButtonAddOns") then
    return 3
  end
  return 1
end

function classicMenu.EndsSection(button)
  return button == classicMenu.options or IsMacrosRow(button)
end

function classicMenu.Layout()
  local frame = U.G("GameMenuFrame")
  if not frame then return end

  classicMenu.Ensure(frame)
  if not classicMenu.options or not classicMenu.settings or not classicMenu.bind or
     not classicMenu.editMode or not classicMenu.support or
     not classicMenu.addOns then return end

  HideGameSettingsRows()

  local rows = classicMenu.Rows(frame)
  local count = table.getn(rows)
  if count == 0 then return end

  classicMenu.layouts = (classicMenu.layouts or 0) + 1
  classicMenu.Measure(frame, rows)
  classicMenu.order = classicMenu.order or classicMenu.CaptureOrder(frame)
  local order = classicMenu.order
  if order[1] and not classicMenu.IsOwn(order[1]) then EnableDonationRow(order[1]) end
  local rowGap = classicMenu.rowGap

  -- One break between any two groups, as on the Modern menu: the client's own
  -- group spacing, or UnrealUI's when this menu has none.
  local separation = classicMenu.returnGap or 0
  if separation < GROUP_SPACING then separation = GROUP_SPACING end

  local width = classicMenu.baseButtonWidth or classicMenu.Number(rows[count], "GetWidth")
  if width and width > 0 then classicMenu.baseButtonWidth = width end
  if width and width > 0 then width = width * MENU_WIDTH_SCALE end
  local rowHeight = classicMenu.Number(rows[count], "GetHeight")
  if not rowHeight or rowHeight <= 0 then rowHeight = BUTTON_HEIGHT end

  -- Every row after the first is re-anchored down one chain, so the rows the
  -- settings rows used to fill close up and no two rows can overlap whether
  -- the client anchored them to each other or to the frame. The first row
  -- keeps the client's own anchor unless it is an UnrealUI row.
  local previous, previousGroup
  local height = classicMenu.topInset or 0
  local i
  for i = 1, table.getn(order) do
    local button = order[i]
    local own = classicMenu.IsOwn(button)
    if own or classicMenu.Shown(button) then
      if width and width > 0 then pcall(button.SetWidth, button, width) end
      if own then pcall(button.SetHeight, button, rowHeight) end

      local group = classicMenu.Group(button)
      if previous then
        local gap = rowGap
        if group ~= previousGroup or classicMenu.EndsSection(previous) then
          gap = separation
        end
        button:ClearAllPoints()
        button:SetPoint("TOP", previous, "BOTTOM", 0, -gap)
        height = height + gap
      elseif own then
        button:ClearAllPoints()
        button:SetPoint("TOP", frame, "TOP", 0, -(classicMenu.topInset or 0))
      end

      -- Every row's label, not only the ones added here: the client sits them
      -- all high on the face, and half a menu nudged would read worse than none.
      if own then
        classicMenu.SetLabelText(button)
        classicMenu.AlignLabel(button)
        button:Show()
      else
        classicMenu.CoverRow(button)
      end

      height = height + (classicMenu.Number(button, "GetHeight") or rowHeight)
      previous = button
      previousGroup = group
    end
  end

  U.Debug("classic game menu: " .. table.getn(order) .. " rows, gap " ..
          tostring(rowGap) .. ", break " .. tostring(separation) ..
          ", height " .. tostring(height))

  if classicMenu.topInset and classicMenu.bottomInset then
    pcall(frame.SetHeight, frame, height + classicMenu.bottomInset)
  end

  local currentWidth = classicMenu.Number(frame, "GetWidth")
  if currentWidth then
    if classicMenu.appliedWidth and classicMenu.baseWidth and
       math.abs(currentWidth - classicMenu.appliedWidth) < 0.5 then
      currentWidth = classicMenu.baseWidth
    end
    classicMenu.baseWidth = currentWidth
    classicMenu.appliedWidth = currentWidth * MENU_WIDTH_SCALE
    pcall(frame.SetWidth, frame, classicMenu.appliedWidth)
  end
end

-- Diagnostic for /uui menu. The classic rows depend on client behaviour that
-- compact evidence does not describe -- whether the menu template exists,
-- whether an OnShow hook survives, what the frame really parents -- so the
-- state they depend on is reportable rather than something to guess at.
function U.DumpGameMenu()
  local frame = U.G("GameMenuFrame")
  U.Print("game menu: " .. (frame and "found" or "|cffff5555missing|r") ..
          ", theme " .. U.GetActiveThemeStyle() ..
          ", native chrome " .. tostring(U.ThemeStyleUsesNativeChrome()))
  if not frame then return end

  U.Print("frame: shown " .. tostring(classicMenu.Shown(frame)) ..
          ", height " .. tostring(classicMenu.Number(frame, "GetHeight")) ..
          ", level " .. tostring(classicMenu.Number(frame, "GetFrameLevel")) ..
          ", layouts " .. tostring(classicMenu.layouts or 0))

  local names = { "UnrealUIGameMenuOptionsButton", "UnrealUIGameMenuButton",
                  "UnrealUIGameMenuQuickBindButton",
                  "UnrealUIGameMenuEditModeButton",
                  "UnrealUIGameMenuSupportButton",
                  "UnrealUIGameMenuAddOnsButton" }
  local i
  for i = 1, table.getn(names) do
    local button = U.G(names[i])
    if not button then
      U.Print(names[i] .. ": |cffff5555not created|r")
    else
      local point, relative, relativePoint, x, y
      pcall(function() point, relative, relativePoint, x, y = button:GetPoint(1) end)
      local relativeName
      if relative then pcall(function() relativeName = relative:GetName() end) end
      U.Print(names[i] .. ": shown " .. tostring(classicMenu.Shown(button)) ..
              ", face " .. tostring(classicMenu.HasFace(button)) ..
              ", " .. tostring(classicMenu.Number(button, "GetWidth")) .. "x" ..
              tostring(classicMenu.Number(button, "GetHeight")) ..
              ", level " .. tostring(classicMenu.Number(button, "GetFrameLevel")))
      local label = classicMenu.Label(button)
      local own = button.uuiLabel
      local fontstring
      if button.GetFontString then
        pcall(function() fontstring = button:GetFontString() end)
      end
      local lp, lrel, lrelPoint, lx, ly
      if label then
        pcall(function() lp, lrel, lrelPoint, lx, ly = label:GetPoint(1) end)
      end
      local labelText, buttonText
      if label then pcall(function() labelText = label:GetText() end) end
      if button.GetText then pcall(function() buttonText = button:GetText() end) end
      U.Print("  aligned " .. tostring(label) .. ", spare " ..
              tostring(own) .. ", fontstring " ..
              tostring(fontstring) .. ", text [" .. tostring(labelText) ..
              "] button text [" .. tostring(buttonText) .. "]")
      U.Print("  label anchored " .. tostring(lp) .. " to " ..
              tostring(lrelPoint) .. " " .. tostring(lx) .. "," ..
              tostring(ly) .. ", height " ..
              tostring(classicMenu.Number(label, "GetHeight")))
      U.Print("  object " .. tostring(button) .. ", stored " ..
              tostring(classicMenu.settings) .. "/" ..
              tostring(classicMenu.bind))
      U.Print("  anchored " .. tostring(point) .. " to " ..
              tostring(relativeName or relative) .. " " ..
              tostring(relativePoint) .. " " .. tostring(x) .. "," ..
              tostring(y) .. ", top " ..
              tostring(classicMenu.Number(button, "GetTop")))
    end
  end

  local rows = classicMenu.Rows(frame)
  U.Print("native rows shown: " .. table.getn(rows))
  for i = 1, table.getn(rows) do
    local name
    pcall(function() name = rows[i]:GetName() end)
    local text
    if rows[i].GetText then pcall(function() text = rows[i]:GetText() end) end
    U.Print("  " .. i .. ". " .. tostring(name or "unnamed") .. " [" ..
            tostring(text) .. "] top " ..
            tostring(classicMenu.Number(rows[i], "GetTop")) .. " " ..
            tostring(rows[i]))
  end
end

-- The client draws its own "Main Menu" caption as a FontString on
-- GameMenuFrame, and U.StripStockTextures leaves it alone -- that helper hides
-- Textures only. Two captions were therefore visible on the skinned menu; the
-- native one goes and the title plate above the frame keeps the single one
-- (user request, 2026-09-22).
--
-- A region walk is safe on this frame in particular. Everything UnrealUI adds
-- here is a child FRAME -- the chrome, the title plate, each row's cover, each
-- owned row -- so no addon-owned FontString can be walked, and the identity
-- trap in rules/unreal-ui.md (a walked region never compares equal to a kept
-- one) has nothing to catch. It is re-run on every show because the client can
-- repaint its own regions when the menu opens.
local function HideNativeTitleText(frame)
  local header = U.G("GameMenuFrameHeaderText")
  if header then U.HideRegion(header) end

  if not frame or not frame.GetRegions then return end
  local ok, regions = pcall(function() return { frame:GetRegions() } end)
  if not ok or type(regions) ~= "table" then return end

  local i
  for i = 1, table.getn(regions) do
    local region = regions[i]
    local objectType
    if region and region.GetObjectType then
      pcall(function() objectType = region:GetObjectType() end)
    end
    if objectType == "FontString" then U.HideRegion(region) end
  end
end

local function OnMenuShow()
  local frame = U.G("GameMenuFrame")
  if not frame then return end

  if not styled then
    styled = true
    skin.BuildChrome(frame)
  end

  -- The client can repaint stock regions when the menu opens. The opaque
  -- chrome and button covers are retained; this clears whatever is exposed.
  U.StripStockTextures(frame)
  local header = U.G("GameMenuFrameHeader")
  if header then U.HideRegion(header) end
  HideNativeTitleText(frame)
  Layout(frame)
end

function G:OnEnable()
  local frame = U.G("GameMenuFrame")
  if not frame then return end

  -- Modern WoW is the `modern` menu with its own skin (wowMenu above).
  -- Mobile always takes it (see the file header), or keeps the client's menu.
  local modernWow = (U.mobile or U.GetActiveThemeStyle() == "modern-wow") and
                    wowMenu.Select()
  if U.mobile and not modernWow then return end

  if modernWow or not U.ThemeStyleUsesNativeChrome() then
    U.PostHookScript(frame, "OnShow", OnMenuShow)
    if classicMenu.Shown(frame) then OnMenuShow() end
    return
  end

  -- Classic keeps the client's menu and only gains the two UnrealUI rows.
  --
  -- The rows are built here rather than on first show, so they exist even if
  -- this client never runs the hook below, and the layout is additionally
  -- driven by the shared ticker while the menu is open: a script this module
  -- installs is not guaranteed to survive whatever the client sets afterwards,
  -- and the rows must not depend on a single hook to appear at all.
  classicMenu.Ensure(frame)
  U.PostHookScript(frame, "OnShow", classicMenu.Layout)

  U.RegisterUpdate("gamemenu.classic", 0.2, function()
    if not classicMenu.Shown(frame) then
      classicMenu.passes = 0
      return
    end
    -- A few passes per opening, not one: the client can finish its own menu
    -- update after the first, and the layout is idempotent.
    classicMenu.passes = (classicMenu.passes or 0) + 1
    if classicMenu.passes > 3 then return end
    classicMenu.Layout()
  end)

  if classicMenu.Shown(frame) then classicMenu.Layout() end
end
