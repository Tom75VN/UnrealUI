-- unrealUI :: modules/radialmenu.lua
--
-- Desktop client: what the radial wheel (core/radial.lua) opens. Opened by
-- the key chosen in its settings, its HUD icon or /uui radial; a segment is
-- picked with the mouse.
--
-- Each segment runs the client's own toggle function, the one its micro
-- button calls, so UnrealUI's reskinned windows open exactly as from the micro
-- bar; a micro button is clicked only when the function is missing. The
-- segment is drawn "down" while its window is shown.

if not UnrealUI or UnrealUI.mobile then return end -- mobile: mobile/radial.lua
local U = UnrealUI
local R = U.Radial
if not R then return end

local RM = U.RegisterModule("radialmenu")

local function Global(name)
  return name and U.G(name) or nil
end

local function Shown(name)
  local frame = Global(name)
  if not frame or type(frame.IsShown) ~= "function" then return false end
  local ok, shown = pcall(frame.IsShown, frame)
  return ok and shown and shown ~= 0 and true or false
end

local function Click(name)
  local button = Global(name)
  if button and type(button.Click) == "function" then
    pcall(button.Click, button)
    return true
  end
  return false
end

-- A segment from the client's toggle function (and its argument), its micro
-- button and the window that shows it is open.
local function Entry(label, family, spec)
  return {
    label = label,
    family = family,
    available = function()
      if spec.needs and not Global(spec.needs) then return false end
      return type(Global(spec.fn)) == "function" or Global(spec.button) ~= nil
    end,
    run = function()
      local fn = Global(spec.fn)
      if type(fn) == "function" and pcall(fn, spec.arg) then return end
      Click(spec.button)
    end,
    open = function() return Shown(spec.window) end,
  }
end

-- The client's group finder button runs its handler on mouse up (see
-- modules/microbar.lua, finder.Open).
local function OpenFinder()
  local target = Global("LFTMinimapButton")
  local ok, handler = false, nil
  if target and target.GetScript then
    ok, handler = pcall(target.GetScript, target, "OnMouseUp")
  end
  if ok and type(handler) == "function" then
    local oldThis, oldArg1 = this, arg1
    this, arg1 = target, "LeftButton"
    pcall(handler, target, "LeftButton")
    this, arg1 = oldThis, oldArg1
    return
  end
  Click("UnrealUIGroupFinderMicroButton")
end

-- Forever's Character segment also opens the backpack when it opens the
-- Character window, so gear can be swapped at once. Desktop only: the mobile
-- Character and Bags windows are both fullscreen. OpenBackpack / ToggleBackpack
-- have no compat record: whichever exists is used, guarded.
local function OpenCharacterAndBags(character)
  if not Shown("CharacterFrame") and not Shown("ContainerFrame1") then
    local open = Global("OpenBackpack")
    if type(open) == "function" then
      pcall(open)
    else
      local toggle = Global("ToggleBackpack")
      if type(toggle) == "function" then pcall(toggle) end
    end
  end
  character()
end

function RM.Defs()
  local character = Entry("RADIAL_CHARACTER", "character",
    { fn = "ToggleCharacter", arg = "PaperDollFrame",
      button = "CharacterMicroButton", window = "CharacterFrame" })
  local openCharacter = character.run
  character.run = function() OpenCharacterAndBags(openCharacter) end

  local menu = Entry("RADIAL_MENU", "gamemenu",
    { fn = "ToggleGameMenu", button = "MainMenuMicroButton",
      window = "GameMenuFrame" })
  menu.tooltip = R.PerfLines

  return {
    bags = Entry("RADIAL_BAGS", "bags",
      { fn = "OpenAllBags", button = "MainMenuBarBackpackButton",
        window = "ContainerFrame1" }),
    professions = {
      label = "RADIAL_PROFESSIONS", family = "professions",
      available = function() return type(U.ToggleSpellBookProfessions) == "function" end,
      run = function() U.ToggleSpellBookProfessions() end,
      open = function() return Shown("SpellBookFrame") end,
    },
    character = character,
    talents = Entry("RADIAL_TALENTS", "talents",
      { fn = "ToggleTalentFrame", button = "TalentMicroButton",
        window = "TalentFrame" }),
    quests = Entry("RADIAL_QUESTS", "quests",
      { fn = "ToggleQuestLog", button = "QuestLogMicroButton",
        window = "QuestLogFrame" }),
    chat = {
      label = "RADIAL_CHAT", family = "chat",
      available = function() return type(Global("ChatFrame_OpenChat")) == "function" end,
      run = function() Global("ChatFrame_OpenChat")("") end,
      open = function() return Shown("ChatFrameEditBox") end,
    },
    menu = menu,
    spellbook = Entry("RADIAL_SPELLBOOK", "spellbook",
      { fn = "ToggleSpellBook", arg = "spell", button = "SpellbookMicroButton",
        window = "SpellBookFrame" }),
    finder = {
      label = "RADIAL_FINDER", family = "groupfinder",
      available = function()
        return Global("LFTMinimapButton") ~= nil
          or Global("UnrealUIGroupFinderMicroButton") ~= nil
      end,
      run = OpenFinder,
      open = function() return Shown("LFTFrame") end,
    },
    social = Entry("RADIAL_SOCIAL", "social",
      { fn = "ToggleFriendsFrame", button = "SocialsMicroButton",
        window = "FriendsFrame" }),
    -- FriendsFrame tab 3 is Guild (mobile/social.lua, SO.NATIVE_TAB).
    -- IsInGuild: DOCUMENTED_NOT_RUNTIME_VERIFIED.
    guild = {
      label = "RADIAL_GUILD", family = "communities",
      disabledText = "RADIAL_NO_GUILD",
      available = function() return type(Global("ToggleFriendsFrame")) == "function" end,
      enabled = function()
        local inGuild = Global("IsInGuild")
        return type(inGuild) ~= "function" or inGuild()
      end,
      run = function() Global("ToggleFriendsFrame")(3) end,
      open = function() return Shown("GuildFrame") end,
    },
    map = Entry("RADIAL_MAP", "worldmap",
      { fn = "ToggleWorldMap", button = "WorldMapMicroButton",
        window = "WorldMapFrame" }),
    pvp = Entry("RADIAL_PVP", "pvp",
      { fn = "ToggleCharacter", arg = "HonorFrame", needs = "HonorFrame",
        window = "HonorFrame" }),
    -- OPie's Quest Items ring: a page of the usable quest items in the bags.
    questitems = R.QuestItemsEntry(),
    -- OPie's Hearthstones and Travel ring: travel items and teleport spells.
    travel = R.TravelEntry(),
    -- A page that zooms the minimap, as Forever's Tracking menu does.
    minimapzoom = R.MinimapZoomEntry(),
  }
end

-- The wheel's key -------------------------------------------------------------

-- Addon Bindings.xml commands never register on this client
-- (actionbars.pages_without_binding_command), and a shown keyboard frame takes
-- every key (scripts.keyboard_frame_captures_all_input). So the key goes on the
-- client's own "Toggle Minimap" command, which has no default key, and the
-- function that command calls opens the wheel. SetBinding and SaveBindings
-- keep it like any other key.
RM.keyCommand = "TOGGLEMINIMAP"

function RM.Call(name, a, b)
  local fn = Global(name)
  if type(fn) ~= "function" then return nil end
  local ok, x, y
  if b ~= nil then
    ok, x, y = pcall(fn, a, b)
  elseif a ~= nil then
    ok, x, y = pcall(fn, a)
  else
    ok, x, y = pcall(fn)
  end
  if ok then return x, y end
  return nil
end

function RM.Key()
  local key = RM.Call("GetBindingKey", RM.keyCommand)
  if type(key) == "string" and key ~= "" then return key end
  return nil
end

-- Moves the wheel to `key`, or takes its key away (nil).
function RM.SetKey(key)
  local taken
  if key then
    taken = RM.Call("GetBindingAction", key)
    RM.Call("SetBinding", key, RM.keyCommand)
    if RM.Call("GetBindingAction", key) ~= RM.keyCommand then
      U.Print(U.L("RADIAL_KEY_FAILED"))
      return false
    end
    if type(taken) == "string" and taken ~= "" and taken ~= RM.keyCommand then
      U.Print(U.L("RADIAL_KEY_TAKEN", key,
        tostring(Global("BINDING_NAME_" .. taken) or taken)))
    end
  end
  local first, second = RM.Call("GetBindingKey", RM.keyCommand)
  if first and first ~= key then RM.Call("SetBinding", first) end
  if second and second ~= key then RM.Call("SetBinding", second) end
  local set = tonumber(RM.Call("GetCurrentBindingSet")) or
              tonumber(Global("ACCOUNT_BINDINGS")) or 1
  RM.Call("SaveBindings", set)
  if type(U.RefreshActionBarBindings) == "function" then
    pcall(U.RefreshActionBarBindings)
  end
  return true
end

function RM.InstallKey()
  if RM.keyInstalled then return end
  RM.keyInstalled = true
  U.SetG("BINDING_NAME_" .. RM.keyCommand, U.L("RADIAL_BINDING"))
  local original = Global("ToggleMinimap")
  -- The press that sets the key also reaches the binding, whatever frame took
  -- it: nothing opens while the button waits, nor just after.
  U.SetG("ToggleMinimap", function()
    if RM.catcher and RM.catcher:IsShown() then return end
    if RM.quietUntil and R.Now() < RM.quietUntil then return end
    R.Toggle()
  end)
  -- The minimap's own button called the same function: it keeps the old one.
  local button = Global("MinimapToggleButton")
  if type(original) == "function" and button and button:GetScript("OnClick") then
    button:SetScript("OnClick", function() original() end)
  end
end

-- A key name from OnKeyDown, which arrives in the legacy arg1 here. A modifier
-- may be named the short or the Unreal engine way (LALT, LEFTALT).
local MODIFIERS = { ALT = "ALT", LALT = "ALT", RALT = "ALT",
  LEFTALT = "ALT", RIGHTALT = "ALT",
  CTRL = "CTRL", LCTRL = "CTRL", RCTRL = "CTRL",
  LEFTCTRL = "CTRL", RIGHTCTRL = "CTRL", CONTROL = "CTRL",
  LEFTCONTROL = "CTRL", RIGHTCONTROL = "CTRL",
  SHIFT = "SHIFT", LSHIFT = "SHIFT", RSHIFT = "SHIFT",
  LEFTSHIFT = "SHIFT", RIGHTSHIFT = "SHIFT" }

-- The modifiers pressed since the button started waiting. IsAltKeyDown and its
-- kin read the game viewport, so they are not trusted alone here.
RM.held = {}

function RM.Pressed(input)
  if type(input) ~= "string" or input == "" or input == "UNKNOWN" then
    return false
  end
  local modifier = MODIFIERS[string.upper(input)]
  if modifier then
    RM.held[modifier] = true
    return false
  end
  if input == "ESCAPE" then return true end
  local prefix = ""
  if RM.held.ALT or RM.Call("IsAltKeyDown") then prefix = "ALT-" end
  if RM.held.CTRL or RM.Call("IsControlKeyDown") then
    prefix = prefix .. "CTRL-"
  end
  if RM.held.SHIFT or RM.Call("IsShiftKeyDown") then
    prefix = prefix .. "SHIFT-"
  end
  if prefix == "" and (input == "DELETE" or input == "BACKSPACE") then
    RM.SetKey(nil)
  else
    RM.SetKey(prefix .. input)
  end
  return true
end

-- The key's button: click it, then press the key. A keyboard frame inside the
-- settings window receives no key here, so it sits on UIParent, full screen and
-- above it, as Edit Mode's (core/mover.lua). It is shown only while the button
-- waits, so it does not keep the keyboard.
function RM.KeyButton(parent)
  local button, catcher
  local function Paint()
    if not button.label then return end
    if catcher:IsShown() then
      button.label:SetText(U.L("RADIAL_KEY_PRESS"))
    else
      button.label:SetText(U.L("RADIAL_KEY", RM.Key() or U.L("RADIAL_KEY_NONE")))
    end
  end
  local function Stop()
    RM.held = {}
    catcher:Hide()
    Paint()
  end
  button = U.CreateButton(parent, {
    name = "UnrealUIRadialKey", width = 220, height = 24,
    onClick = function()
      RM.held = {}
      if catcher:IsShown() then catcher:Hide() else catcher:Show() end
      Paint()
    end,
  })
  catcher = CreateFrame("Frame", "UnrealUIRadialKeyCatcher", UIParent)
  catcher:Hide()
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("FULLSCREEN_DIALOG")
  catcher:EnableMouse(false)
  catcher:EnableKeyboard(true)
  RM.catcher = catcher
  catcher:SetScript("OnKeyDown", function(a, b)
    local input = type(a) == "string" and a or type(b) == "string" and b
      or U.G("arg1")
    -- The window closed while the button was waiting: bind nothing.
    if not button:IsVisible() then Stop() return end
    if RM.Pressed(input) then
      RM.quietUntil = R.Now() + 0.5
      Stop()
    end
  end)
  button:SetScript("OnHide", Stop)
  button.Refresh = Stop
  Stop()
  return button
end

-- Game Settings page: the HUD icon, the segments' customization and how the
-- wheel is used.
local function BuildSettings(parent)
  local M = U.media
  local widgets = {}
  local width = U.SETTINGS_PAGE_WIDTH

  table.insert(widgets, U.CreateSectionHeader(parent, {
    text = U.L("RADIAL_SET_TAB"), width = width, y = -4,
  }))

  local hud = U.CreateCheckbox(parent, {
    name = "UnrealUIRadialHudCheck",
    text = U.L("RADIAL_SET_HUD"),
    value = R.hud and R.hud.Enabled() or false,
    onChange = function(value)
      if R.hud then R.hud.SetEnabled(value) end
    end,
  })
  hud.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -40)
  table.insert(widgets, hud)

  local hint = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small, color = M.color.textDim,
    inherits = "GameFontNormalSmall", justify = "LEFT",
  })
  if hint then
    U.AnchorSettingsDescription(hint, hud.box)
    hint:SetText(U.L("RADIAL_SET_HUD_HINT"))
    table.insert(widgets, hint)
  end

  local note = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small, color = M.color.textDim,
    inherits = "GameFontNormalSmall", justify = "LEFT",
  })
  if note then
    note:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -112)
    note:SetText(U.L("RADIAL_SET_CUSTOMIZE_HINT"))
    table.insert(widgets, note)
  end

  local customize = U.CreateButton(parent, {
    name = "UnrealUIRadialCustomize",
    text = U.L("RADIAL_SET_CUSTOMIZE"), width = 220, height = 24,
    onClick = function()
      if type(U.CloseSettings) == "function" then pcall(U.CloseSettings) end
      R.Customize()
    end,
  })
  customize:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -140)
  table.insert(widgets, customize)

  local reset = U.CreateButton(parent, {
    name = "UnrealUIRadialReset",
    text = U.L("RADIAL_SET_RESET"), width = 220, height = 24,
    onClick = function() R.Reset() end,
  })
  reset:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -174)
  table.insert(widgets, reset)

  local keyButton = RM.KeyButton(parent)
  keyButton:SetPoint("TOPLEFT", parent, "TOPLEFT", 240, -140)
  table.insert(widgets, keyButton)
  local keyHint = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small, color = M.color.textDim,
    inherits = "GameFontNormalSmall", justify = "LEFT",
  })
  if keyHint then
    keyHint:SetPoint("TOPLEFT", parent, "TOPLEFT", 240, -168)
    keyHint:SetWidth(220)
    keyHint:SetText(U.L("RADIAL_KEY_HINT"))
    table.insert(widgets, keyHint)
  end

  -- OPie's interaction options (core/radial.lua, R.Option).
  table.insert(widgets, U.CreateSectionHeader(parent, {
    text = U.L("RADIAL_SET_USE"), width = width, y = -218,
  }))

  local checks = {}
  local function Option(key, text, hintKey, y)
    local check = U.CreateCheckbox(parent, {
      name = "UnrealUIRadialOption" .. key,
      text = U.L(text),
      value = R.Option(key) and true or false,
      onChange = function(value) R.SetOption(key, value and true or false) end,
    })
    check.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
    table.insert(widgets, check)
    checks[key] = check
    if not hintKey then return end
    local label = U.CreateSettingsLabel(parent, {
      size = M.fontSize.small, color = M.color.textDim,
      inherits = "GameFontNormalSmall", justify = "LEFT",
    })
    if label then
      U.AnchorSettingsDescription(label, check.box)
      label:SetText(U.L(hintKey))
      table.insert(widgets, label)
    end
  end
  Option("centre", "RADIAL_SET_CENTRE", "RADIAL_SET_CENTRE_HINT", -254)
  Option("light", "RADIAL_SET_LIGHT", "RADIAL_SET_LIGHT_HINT", -326)
  Option("labels", "RADIAL_SET_LABELS", nil, -398)
  Option("tips", "RADIAL_SET_TIPS", nil, -428)
  Option("atMouse", "RADIAL_SET_AT_MOUSE", nil, -458)

  local scale = U.CreateSlider(parent, {
    name = "UnrealUIRadialScale",
    text = U.L("RADIAL_SET_SCALE"),
    width = 220,
    min = R.scaleMin, max = R.scaleMax, step = R.scaleStep,
    value = R.UserScale() * 100,
    onChange = function(value) R.SetOption("scale", tonumber(value) or R.scaleMax) end,
  })
  scale.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -500)
  table.insert(widgets, scale)

  local quest = U.CreateCheckbox(parent, {
    name = "UnrealUIRadialQuestHudCheck",
    text = U.L("RADIAL_SET_QUEST_HUD"),
    value = R.hud and R.hud.QuestEnabled() or false,
    onChange = function(value)
      if R.hud then R.hud.SetQuestEnabled(value) end
    end,
  })
  quest.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -560)
  table.insert(widgets, quest)
  local questHint = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small, color = M.color.textDim,
    inherits = "GameFontNormalSmall", justify = "LEFT",
  })
  if questHint then
    U.AnchorSettingsDescription(questHint, quest.box)
    questHint:SetText(U.L("RADIAL_SET_QUEST_HUD_HINT"))
    table.insert(widgets, questHint)
  end

  return widgets, function()
    hud.SetValue(R.hud and R.hud.Enabled() or false)
    quest.SetValue(R.hud and R.hud.QuestEnabled() or false)
    local key, check
    for key, check in pairs(checks) do check.SetValue(R.Option(key) and true or false) end
    scale.SetValue(R.UserScale() * 100)
    keyButton.Refresh()
  end
end

function RM.OnInit()
  if type(U.RegisterSettingsTab) == "function" then
    U.RegisterSettingsTab("radialmenu", U.L("RADIAL_SET_TAB"), BuildSettings)
  end
end

function RM.OnEnable()
  R.Define(RM.Defs())
  RM.InstallKey()
end
