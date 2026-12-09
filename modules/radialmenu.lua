-- unrealUI :: modules/radialmenu.lua
--
-- Desktop client: what the radial wheel (core/radial.lua) opens. Opened by
-- the "Radial menu" key binding (Bindings.xml) or /uui radial; a segment is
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
  }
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
  Option("release", "RADIAL_SET_RELEASE", "RADIAL_SET_RELEASE_HINT", -254)
  Option("centre", "RADIAL_SET_CENTRE", "RADIAL_SET_CENTRE_HINT", -326)
  Option("atMouse", "RADIAL_SET_AT_MOUSE", nil, -398)

  local scale = U.CreateSlider(parent, {
    name = "UnrealUIRadialScale",
    text = U.L("RADIAL_SET_SCALE"),
    width = 220,
    min = R.scaleMin, max = R.scaleMax, step = R.scaleStep,
    value = R.UserScale() * 100,
    onChange = function(value) R.SetOption("scale", tonumber(value) or R.scaleMax) end,
  })
  scale.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -440)
  table.insert(widgets, scale)

  return widgets, function()
    hud.SetValue(R.hud and R.hud.Enabled() or false)
    local key, check
    for key, check in pairs(checks) do check.SetValue(R.Option(key) and true or false) end
    scale.SetValue(R.UserScale() * 100)
  end
end

function RM.OnInit()
  if type(U.RegisterSettingsTab) == "function" then
    U.RegisterSettingsTab("radialmenu", U.L("RADIAL_SET_TAB"), BuildSettings)
  end
end

function RM.OnEnable()
  R.Define(RM.Defs())
  U.SetG("BINDING_HEADER_UNREALUIRADIAL", U.L("RADIAL_BINDING"))
  U.SetG("BINDING_NAME_UNREALUIRADIAL", U.L("RADIAL_BINDING"))
end

-- The key binding's body (Bindings.xml).
function UnrealUIRadial()
  R.Toggle()
end
