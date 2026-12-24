-- unrealUI :: mobile/quickextras.lua
--
-- Mobile client: the addon's own buttons under the Quick Menu's action slots
-- (user request 2026-12-20): Focus / Unfocus and Mount / Dismount. Label and
-- icon follow the state on the drawer's 0.25 s refresh. They are not client
-- quick actions: no picker, no HUD pin.
--
-- The player frame's menu also gets "Clear Focus" while a focus is set (user
-- request 2026-12-21).
--
-- Client evidence (compat DB): FocusUnit, ClearFocus, IsMounted, GetPlayerBuff
-- and CancelPlayerBuff are documented only; UseContainerItem and a /cast line
-- through RunMacroText work from an addon button. There is no Dismount global
-- or /dismount, so dismounting cancels the mount's buff.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local qa = M.quickActions
if not qa then return end

local qx = {
  M = M,
  qa = qa,
  art = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\quick-drawer-icon-",
  iconSize = 76,
  -- Icon names of a mount, bag item or buff, lower case.
  mountArt = { "ability_mount_", "inv_misc_qirajicrystal" },
  -- Warlock and Paladin steeds; only counted for those classes.
  steedArt = "spell_nature_swiftness",
  -- Hunter aspects that carry a mount's icon (mobile/aspectbar.lua).
  notMounts = {
    ["ability_mount_jungletiger"] = true, -- Cheetah
    ["ability_mount_whitetiger"] = true,  -- Pack
    ["ability_mount_pinktiger"] = true,   -- Beast
  },
}
qa.extra = qx

-- State ------------------------------------------------------------------

function qx.Is(name, a, b)
  local ok, value = M.CallGlobal(name, a, b)
  return ok and value and value ~= 0 and true or false
end

function qx.Class()
  local ok, _, class = M.CallGlobal("UnitClass", "player")
  return ok and class or nil
end

function qx.IsMountArt(texture, class)
  if type(texture) ~= "string" then return false end
  local art = string.lower(texture)
  local _, _, leaf = string.find(art, "([^\\/]+)$")
  if leaf and qx.notMounts[leaf] then return false end
  local n
  for n = 1, table.getn(qx.mountArt) do
    if string.find(art, qx.mountArt[n], 1, true) then return true end
  end
  return (class == "WARLOCK" or class == "PALADIN")
    and string.find(art, qx.steedArt, 1, true) ~= nil
end

-- The mount's buff index, for CancelPlayerBuff.
function qx.MountBuff()
  local class = qx.Class()
  local ok, base = pcall(M.G, "PLAYER_BUFF_START_ID")
  base = ok and tonumber(base) or 0
  local n
  for n = 0, 32 do
    local okN, index = M.CallGlobal("GetPlayerBuff", base + n, "HELPFUL")
    index = okN and tonumber(index) or -1
    if index > -1 then
      local okT, texture = M.CallGlobal("GetPlayerBuffTexture", index)
      if okT and qx.IsMountArt(texture, class) then return index end
    end
  end
  return nil
end

function qx.Mounted()
  return qx.Is("IsMounted") or qx.MountBuff() ~= nil
end

-- The button offers "Unfocus": there is a focus, and the target is it (or
-- there is no target, where focusing would only clear it).
function qx.Focused()
  if not qx.Is("UnitExists", "focus") then return false end
  if not qx.Is("UnitExists", "target") then return true end
  return qx.Is("UnitIsUnit", "focus", "target")
end

-- Actions ----------------------------------------------------------------

function qx.Error(key)
  local frame = M.G("UIErrorsFrame")
  if frame and frame.AddMessage then
    pcall(frame.AddMessage, frame, M.L(key), 1, 0.1, 0.1)
  end
end

function qx.ToggleFocus()
  if qx.Focused() then
    M.CallGlobal("ClearFocus")
  elseif qx.Is("UnitExists", "target") then
    M.CallGlobal("FocusUnit", "target")
  else
    qx.Error("NO_TARGET")
  end
end

-- The carried mount to use: an epic one before any other. No class passed:
-- the steeds' icon marks a spell or a buff, never a bag item.
function qx.MountItem()
  local best, bag, slot
  for bag = 0, 4 do
    for slot = 1, M.ContainerSlotCount(bag) or 0 do
      local link = M.ContainerSlotLink(bag, slot)
      if link and qx.IsMountArt((M.ContainerSlotInfo(bag, slot))) then
        local rank = string.find(string.lower(link), "a335ee", 1, true) and 2 or 1
        if not best or rank > best.rank then
          best = { bag = bag, slot = slot, rank = rank }
        end
      end
    end
  end
  return best
end

-- A Warlock's or Paladin's summoned steed, the faster one first.
function qx.MountSpell()
  local class = qx.Class()
  if class ~= "WARLOCK" and class ~= "PALADIN" then return nil end
  local book = M.spellbook and M.spellbook.BookType() or "spell"
  local slow, fast, n
  for n = 1, 1024 do
    local ok, name = M.CallGlobal("GetSpellName", n, book)
    if not ok or not name then break end
    local _, art = M.CallGlobal("GetSpellTexture", n, book)
    if qx.IsMountArt(art, class) then
      if string.find(string.lower(art), qx.steedArt, 1, true) then
        slow = name
      else
        fast = name
      end
    end
  end
  return fast or slow
end

function qx.ToggleMount()
  local buff = qx.MountBuff()
  if buff then
    M.CallGlobal("CancelPlayerBuff", buff)
    return
  end
  -- Mounted with an icon not known here: nothing to cancel.
  if qx.Is("IsMounted") then return end
  local item = qx.MountItem()
  if item then
    -- At a merchant UseContainerItem would sell the mount.
    if M.MerchantOpen() then return end
    M.CallGlobal("ClearCursor")
    M.CallGlobal("UseContainerItem", item.bag, item.slot)
    return
  end
  local spell = qx.MountSpell()
  if spell then
    M.CallGlobal("RunMacroText", "/cast " .. spell)
    return
  end
  qx.Error("NO_MOUNT")
end

qx.defs = {
  { column = 1, on = qx.Focused, run = qx.ToggleFocus,
    off = { "FOCUS", "focus" }, lit = { "UNFOCUS", "unfocus" } },
  { column = 2, on = qx.Mounted, run = qx.ToggleMount,
    off = { "MOUNT", "mount" }, lit = { "DISMOUNT", "dismount" } },
}

-- Player menu --------------------------------------------------------------

-- An own key, so none of the client's show rules applies to the row.
qx.menuKey = "UNREALUI_CLEAR_FOCUS"

-- Puts the row above Cancel, or takes it out, before the client builds the
-- menu.
function qx.MenuRow()
  local menus = M.G("UnitPopupMenus")
  local list = type(menus) == "table" and menus.SELF
  if type(list) ~= "table" then return end
  local n
  for n = table.getn(list), 1, -1 do
    if list[n] == qx.menuKey then table.remove(list, n) end
  end
  if not qx.Is("UnitExists", "focus") then return end
  local at = table.getn(list)
  if list[at] ~= "CANCEL" then at = at + 1 end
  table.insert(list, at, qx.menuKey)
end

-- Runs at load: M.G and M.CallGlobal come with a later file (bagscore.lua).
function qx.HookMenu()
  local show = UnrealUI.G("UnitPopup_ShowMenu")
  local buttons = UnrealUI.G("UnitPopupButtons")
  if type(show) ~= "function" or type(buttons) ~= "table" then return end
  local row = { text = "", dist = 0 }
  buttons[qx.menuKey] = row
  UnrealUI.SetG("UnitPopup_ShowMenu", function(menu, which, ...)
    if which == "SELF" then
      row.text = M.L("CLEAR_FOCUS")
      pcall(qx.MenuRow)
    end
    return show(menu, which, ...)
  end)
  UnrealUI.PostHookGlobal("UnitPopup_OnClick", function()
    local button = M.G("this")
    if button and button.value == qx.menuKey then
      M.CallGlobal("ClearFocus")
    end
  end)
end

qx.HookMenu()

-- Buttons ----------------------------------------------------------------

function qx.RefreshButton(def)
  local slot = def.slot
  local state = def.on() and def.lit or def.off
  qa.SetText(slot.label, M.L(state[1]))
  if slot.path ~= state[2] then
    slot.path = state[2]
    slot.icon:SetTexture(qx.art .. state[2])
  end
  qa.Shade(slot)
end

function qx.Refresh()
  if not qx.slots then return end
  local n
  for n = 1, table.getn(qx.defs) do
    pcall(qx.RefreshButton, qx.defs[n])
  end
end

-- One row below the client's slots, with the same pitch.
function qx.Build(page)
  local row = math.floor((qa.SlotCount() + 1) / 2)
  local y = qa.rows[row + 1] or (728 + (row - 3) * 120)
  qx.slots = {}
  local n
  for n = 1, table.getn(qx.defs) do
    local def = qx.defs[n]
    local slot = qa.CreateSlot(page, qx.iconSize, function()
      -- "Customize shortcuts" changes the client's slots only.
      if not qa.customize then def.run() end
    end)
    slot.column = def.column
    qa.SetSlotPlace(slot, def.column, y)
    def.slot = slot
    qx.slots[n] = slot
  end
end
