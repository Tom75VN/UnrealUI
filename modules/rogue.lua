-- unrealUI :: modules/rogue.lua
--
-- Rogue-only bag conveniences. Poison Shift-clicks are opt-in and preserve
-- the stock item-slot handler for every other click, including Shift-click
-- chat linking while the native chat edit box is open.
--
-- CastSpell/CastSpellByName are documented as protected on this client, so
-- the Pick Lock bag shortcut deliberately activates an existing action-bar
-- copy through UseAction instead. The icon appears when the spell is known;
-- its tooltip explains when Pick Lock still needs to be placed on a bar.

if not UnrealUI or UnrealUI.mobile then return end -- mobile: see core/init.lua
local U = UnrealUI
local M = U.media

local R = U.RegisterModule("rogue")

local rogue = {
  defaults = { poisonShiftClick = false },
  pickLockSpell = nil,
  pickLockAction = nil,
  pickLockTexture = "spell_nature_moonkey",
}

function rogue.Config()
  return U.ModuleConfig("rogue", rogue.defaults)
end

-- Class, poison detection and application are modules/roguepoison.lua's.
rogue.IsPlayer = U.IsRogue

-- Both of these were this module's own; they moved to core/compat.lua when
-- modules/bagfavorites.lua needed the same two answers for its own bag-slot
-- click chord. The resolution order is unchanged.
function rogue.ChatIsEditing()
  return U.ChatEditBoxActive()
end

function rogue.MouseButton(a, b)
  return U.ClickButtonName(a, b)
end

function rogue.CursorBusy()
  return U.CursorBusy()
end

function U.TryRoguePoisonClick(bag, slot, a, b)
  if not rogue.IsPlayer() or not rogue.Config().poisonShiftClick then
    return false
  end

  local shiftOk, shift = pcall(IsShiftKeyDown)
  if not shiftOk or not shift or rogue.ChatIsEditing() then return false end

  local button = rogue.MouseButton(a, b)
  local inventorySlot
  if button == "LeftButton" then
    inventorySlot = 16
  elseif button == "RightButton" then
    inventorySlot = 17
  else
    return false
  end

  if not U.IsPoisonItem(bag, slot) or rogue.CursorBusy() then return false end
  U.ApplyPoison(bag, slot, inventorySlot)
  return true
end

function rogue.TextureMatches(texture, token)
  return type(texture) == "string" and
         string.find(string.lower(texture), token, 1, true) and true or false
end

function rogue.ScanPickLock()
  rogue.pickLockSpell = nil
  rogue.pickLockAction = nil
  if not rogue.IsPlayer() then return end

  local tabsOk, tabCount = pcall(GetNumSpellTabs)
  tabCount = (tabsOk and tonumber(tabCount)) or 0
  local bookType = U.G("BOOKTYPE_SPELL") or "spell"
  local tab
  for tab = 1, tabCount do
    local tabOk, _, _, offset, count = pcall(GetSpellTabInfo, tab)
    offset = (tabOk and tonumber(offset)) or 0
    count = (tabOk and tonumber(count)) or 0

    local spell
    for spell = offset + 1, offset + count do
      local textureOk, texture = pcall(GetSpellTexture, spell, bookType)
      if textureOk and rogue.TextureMatches(texture, rogue.pickLockTexture) then
        rogue.pickLockSpell = spell
        break
      end
    end
    if rogue.pickLockSpell then break end
  end

  if not rogue.pickLockSpell then return end

  local action
  for action = 1, 120 do
    local actionOk, texture = pcall(GetActionTexture, action)
    if actionOk and rogue.TextureMatches(texture, rogue.pickLockTexture) then
      rogue.pickLockAction = action
      return
    end
  end
end

function rogue.PublishState()
  rogue.ScanPickLock()
  if type(U.RefreshRogueBagButton) == "function" then
    U.RefreshRogueBagButton()
  end
end

function U.RogueHasPickLock()
  return rogue.pickLockSpell and true or false
end

function U.RoguePickLockActionAvailable()
  return rogue.pickLockAction and true or false
end

function U.ActivateRoguePickLock()
  rogue.ScanPickLock()
  if rogue.pickLockAction then
    local ok = pcall(UseAction, rogue.pickLockAction)
    if ok then return true end
  end
  U.Print(U.L("BAGS_PICK_LOCK_ACTION_HINT"))
  return false
end

function rogue.BuildSettingsPage(parent)
  local widgets = {}

  local header = U.CreateSectionHeader(parent, {
    text = U.L("ROGUE_SETTINGS_HEADER"),
    width = U.SETTINGS_PAGE_WIDTH,
    y = -4,
  })
  table.insert(widgets, header)

  local poison = U.CreateCheckbox(parent, {
    name = "UnrealUIRoguePoisonShiftClick",
    text = U.L("ROGUE_POISON_SHIFT_CLICK"),
    value = rogue.Config().poisonShiftClick,
    onChange = function(value)
      rogue.Config().poisonShiftClick = value
    end,
  })
  poison.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -34)
  table.insert(widgets, poison)

  local hint = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small,
    color = M.color.textDim,
    inherits = "GameFontNormalSmall",
    justify = "LEFT",
    width = U.SETTINGS_PAGE_WIDTH,
  })
  if hint then
    U.AnchorSettingsDescription(hint, poison.box)
    hint:SetText(U.L("ROGUE_POISON_SHIFT_CLICK_HINT"))
    table.insert(widgets, hint)
  end

  local comboHeader = U.CreateSectionHeader(parent, {
    text = U.L("UF_COMBO_POINTS_HEADER"),
    width = U.SETTINGS_PAGE_WIDTH,
    y = -94,
  })
  table.insert(widgets, comboHeader)

  local comboAnchor = U.CreateDropdown(parent, {
    name = "UnrealUIRogueComboPointAnchor",
    width = 240,
    height = 24,
    rowHeight = 20,
    value = type(U.GetComboPointAnchor) == "function" and
            U.GetComboPointAnchor() or "player",
    items = {
      { value = "player", text = U.L("UF_COMBO_POINTS_PLAYER_FRAME") },
      { value = "target", text = U.L("UF_COMBO_POINTS_TARGET_FRAME") },
    },
    onChange = function(value)
      if type(U.SetComboPointAnchor) == "function" then
        U.SetComboPointAnchor(value)
      end
    end,
  })
  comboAnchor.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -122)
  table.insert(widgets, comboAnchor)

  local function Refresh()
    poison.SetValue(rogue.Config().poisonShiftClick)
    if type(U.GetComboPointAnchor) == "function" then
      comboAnchor.SetValue(U.GetComboPointAnchor())
    end
  end
  return widgets, Refresh
end

function R:OnEnable()
  if not rogue.IsPlayer() then return end

  U.RegisterSettingsTab("rogue", U.L("SETTINGS_PAGE_ROGUE"),
                        rogue.BuildSettingsPage, { after = "profiles" })
  rogue.PublishState()

  U.RegisterEvent("SPELLS_CHANGED", rogue.PublishState)
  U.RegisterEvent("LEARNED_SPELL_IN_TAB", rogue.PublishState)
  U.RegisterEvent("ACTIONBAR_SLOT_CHANGED", rogue.PublishState)
end
