-- unrealUI :: mobile/characterpick.lua
--
-- Mobile client: the player chooses the worn item an item-targeting use goes
-- on (user request 2026-12-09): an armor kit, a sharpening stone, an oil or a
-- lure from the bag's Use (bagsdetail.lua dt.Use), or an enchant from the
-- crafting window (craft.lua CR:TargetBanner). The client's spell waits for
-- its item (SpellIsTargeting); the Character window opens on its paper doll,
-- a banner at the top names what is applied, the slots that can take it glow
-- (padglow.lua) and the rest are dimmed. A tap on a glowing slot hands that
-- item to the waiting spell (PickupInventoryItem, as roguepoison.lua
-- U.ApplyPoison does). Cancel, or the window's Close, gives the spell up.
--
-- The picker ends when the spell stops waiting: the item was taken, the
-- client asks "replace enchant?" or "bind?" (its popup must be in view), or
-- the cast was given up elsewhere. A slot the client refuses leaves the spell
-- waiting, so the picker stays. A Character window it opened closes again,
-- and the bag comes back.
--
-- Which slots: by item number for the families in GP.FAMILY (vanilla 1.12
-- item data, not runtime-verified on this client); anything else, and every
-- enchant, lights every worn item but ammo, shirt and tabard: the client
-- refuses a wrong one.
--
-- SpellStopTargeting is documented protected (gamepadbar.lua); Cancel calls
-- it as craft.lua's own Cancel does. Not yet verified on mobile.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local GP = {
  M = UnrealUIMobile,
  CH = UnrealUIMobile.character,
  period = 0.1,               -- seconds between reads of the waiting spell
  dim = 0.35,                 -- alpha of a slot that cannot take the item
  glowPad = 2,                -- glow outside the slot's rim, UIParent units
  popups = { "REPLACE_ENCHANT", "BIND_ENCHANT" },
  -- Inventory slot ids by family; nil: every worn item but these.
  SETS = {
    armor = { [5] = true, [7] = true, [8] = true, [10] = true },
    weapon = { [16] = true, [17] = true },
    pole = { [16] = true },
  },
  never = { [0] = true, [4] = true, [19] = true },   -- ammo, shirt, tabard
  FAMILY = {},
  glows = {},
  -- Banner, in bag reference units (bags.lua bw.k), as barpicker.lua's.
  width = 820, height = 132, top = 24, icon = 84, pad = 22, gap = 16,
  buttonWidth = 200, buttonHeight = 60,
  titleSize = 26, nameSize = 21,
}
if not GP.CH then return end
GP.M.gearPicker = GP
GP.CH.picker = GP

do
  local families = {
    -- Light, Medium, Heavy, Thick and Rugged Armor Kit.
    armor = { 2304, 2313, 4265, 8173, 15564 },
    -- Sharpening stones, weightstones, wizard and mana oils.
    weapon = { 2862, 2863, 2871, 7964, 12404, 18262, 3239, 3240, 3241, 7965, 12643,
               20744, 20745, 20746, 20747, 20748, 20749, 20750 },
    -- Fishing lures.
    pole = { 6529, 6530, 6532, 6533, 6811, 7307 },
  }
  local family, list, n
  for family, list in pairs(families) do
    for n = 1, table.getn(list) do GP.FAMILY[list[n]] = family end
  end
end

-- The slot set for an item link, or nil (every worn item).
function GP.SetFor(link)
  local _, _, id = string.find(link or "", "item:(%d+)")
  local family = id and GP.FAMILY[tonumber(id)]
  return family and GP.SETS[family] or nil
end

function GP.Waiting()
  local ok, value = GP.M.CallGlobal("SpellIsTargeting")
  return ok and value and value ~= 0 and true or false
end

-- The client asks before the item is taken: its popup must be in view.
function GP.Asking()
  local n
  for n = 1, table.getn(GP.popups) do
    local ok, shown = GP.M.CallGlobal("StaticPopup_Visible", GP.popups[n])
    if ok and shown then return true end
  end
  return false
end

-- A shield or a held item takes no stone or oil.
function GP.Armed(slotId)
  local ok, link = GP.M.CallGlobal("GetInventoryItemLink", "player", slotId)
  local _, _, id = string.find(ok and type(link) == "string" and link or "", "item:(%d+)")
  if not id then return true end
  local known, _, _, _, _, _, _, _, equipLoc = pcall(GetItemInfo, tonumber(id))
  return not (known and (equipLoc == "INVTYPE_SHIELD" or equipLoc == "INVTYPE_HOLDABLE"))
end

-- Whether the worn item in `data` (character.lua CH.ReadSlot) can take it.
function GP.Takes(data)
  local id = data and tonumber(data.id)
  if not id or not data.texture then return false end
  local set = GP.spec and GP.spec.set
  if not set then return not GP.never[id] end
  if not set[id] then return false end
  if id == 17 and set == GP.SETS.weapon then return GP.Armed(id) end
  return true
end

-- ---------------------------------------------------------------------------
-- Banner
-- ---------------------------------------------------------------------------
function GP.Build()
  if GP.banner then return true end
  local bw = GP.M.bags
  if not bw then return false end
  if not bw.built and not pcall(bw.Build) then return false end
  local k = bw.k
  if not k or not GP.CH.root then return false end
  -- Under the Character window: it shows and hides with it, above its parts.
  local banner = CreateFrame("Frame", "UnrealUIMobileGearPicker", GP.CH.root)
  banner:SetFrameLevel(GP.CH.root:GetFrameLevel() + 50)
  banner:SetWidth(GP.width * k)
  banner:SetHeight(GP.height * k)
  banner:SetPoint("TOP", UIParent, "TOP", 0, -GP.top * k)
  banner:EnableMouse(true)
  banner:Hide()
  bw.Frame(banner, bw.smallUnit)
  local face = bw.Texture(banner, "BORDER", bw.art .. "ItemSlot", GP.icon)
  face:SetPoint("LEFT", banner, "LEFT", GP.pad * k, 0)
  GP.art = banner:CreateTexture(nil, "ARTWORK")
  GP.art:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  GP.art:SetPoint("TOPLEFT", face, "TOPLEFT", 5 * k, -5 * k)
  GP.art:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", -5 * k, 5 * k)
  GP.cancel = bw.Button(banner, GP.buttonWidth, GP.buttonHeight, GP.M.L("COMMON_CANCEL"), nil,
                        function() GP.Cancel() end)
  GP.cancel:SetPoint("RIGHT", banner, "RIGHT", -GP.pad * k, 0)
  GP.title = bw.Text(banner, GP.titleSize, bw.gold)
  GP.title:SetPoint("TOPLEFT", face, "TOPRIGHT", GP.gap * k, -8 * k)
  GP.name = bw.Text(banner, GP.nameSize, bw.light)
  GP.name:SetPoint("BOTTOMLEFT", face, "BOTTOMRIGHT", GP.gap * k, 8 * k)
  GP.room = (GP.width - GP.pad * 2 - GP.icon - GP.buttonWidth - GP.gap * 2) * k
  GP.banner = banner
  return true
end

-- ---------------------------------------------------------------------------
-- Slots
-- ---------------------------------------------------------------------------
function GP.Glow(n)
  local glow = GP.glows[n]
  if glow or not GP.M.padGlow then return glow end
  glow = GP.M.padGlow.New(GP.CH.root)
  GP.glows[n] = glow
  return glow
end

-- Glow on each slot that can take the item, the rest dimmed. Read again
-- while open: the window redraws its slots (character.lua CH:DrawSlot).
function GP.Paint()
  local slots = GP.CH.slots or {}
  local lit, n = 0
  for n = 1, table.getn(slots) do
    local slot = slots[n]
    if slot then
      local takes = GP.Takes(slot.uuiData)
      slot.uuiPick = takes or nil
      pcall(slot.SetAlpha, slot, takes and 1 or GP.dim)
      if takes then
        lit = lit + 1
        local glow = GP.Glow(lit)
        if glow then glow:Attach(slot, GP.glowPad) end
      end
    end
  end
  for n = lit + 1, table.getn(GP.glows) do GP.glows[n]:Hide() end
end

function GP.Unpaint()
  local slots = GP.CH.slots or {}
  local n
  for n = 1, table.getn(slots) do
    local slot = slots[n]
    if slot then
      slot.uuiPick = nil
      pcall(slot.SetAlpha, slot, 1)
    end
  end
  for n = 1, table.getn(GP.glows) do GP.glows[n]:Hide() end
end

-- ---------------------------------------------------------------------------
-- Start and end
-- ---------------------------------------------------------------------------

-- spec: texture, name (a link keeps its colour), title, set (GP.SetFor; nil
-- for every worn item), bags (standalone inventory), fade (a docked owner).
-- False when no spell waits or the window cannot show the player's own gear.
function GP.Start(spec)
  local CH = GP.CH
  if type(spec) ~= "table" or GP.spec or not GP.Waiting() then return false end
  local shown = CH.shown
  if shown and not CH.Mine() then return false end
  if not CH:Open() then return false end
  if not GP.Build() then
    if not shown then CH:Close() end
    return false
  end
  GP.spec = spec
  spec.opened = not shown
  spec.page = CH.page
  CH:HideTooltip()
  if CH.page ~= "character" then
    CH.page = "character"
    CH.dirty = true
    pcall(CH.Refresh, CH)
  end
  GP.art:SetTexture(spec.texture)
  GP.M.bags.FitText(GP.title, spec.title or "", GP.room)
  -- A link's own colour, without its brackets.
  local name = type(spec.name) == "string" and string.gsub(spec.name, "|H.-|h%[(.-)%]|h", "%1") or ""
  GP.M.bags.FitText(GP.name, name, GP.room)
  -- A transparent Inventory still sits above Character and can take its taps.
  if spec.bags and spec.bags.frame:IsShown() then
    spec.bagsWereShown = true
    spec.bags.Close()
  end
  if spec.fade then
    spec.alpha = spec.fade:GetAlpha()
    spec.fade:SetAlpha(0)
  end
  GP.banner:Show()
  GP.nextRead = nil
  GP.ticker:Show()
  GP.Paint()
  return true
end

function GP.Finish()
  local spec = GP.spec
  if not spec then return end
  GP.spec = nil
  GP.ticker:Hide()
  if GP.banner then GP.banner:Hide() end
  GP.Unpaint()
  if spec.opened then
    GP.CH:Close()
  elseif spec.page and GP.CH.page ~= spec.page then
    GP.CH.page = spec.page
    GP.CH.dirty = true
  end
  if spec.bagsWereShown then
    spec.bags.dirty = true
    spec.bags.frame:Show()
  end
  if spec.fade then pcall(spec.fade.SetAlpha, spec.fade, spec.alpha or 1) end
end

function GP.Cancel()
  if not GP.spec then return end
  GP.M.CallGlobal("SpellStopTargeting")
  GP.Finish()
end

function GP.Active()
  return GP.spec ~= nil
end

-- Called right after an item was handed to the waiting spell. A refused one
-- is lifted instead, and its icon then follows the finger (user report,
-- 2026-12-12, a bow): put it back. A client prompt keeps the cursor as it is.
function GP.DropRefused()
  if GP.M.CursorHasItem() and not GP.Asking() then GP.M.CallGlobal("ClearCursor") end
end

-- From character.lua CH:OnTap while picking: true when it took the tap. A
-- glowing slot hands its item to the spell; Close gives up; the rest waits.
function GP.OnTap(action, button)
  if not GP.spec then return false end
  if action == "close" then
    GP.Cancel()
  elseif action == "slot" and button and button.uuiPick and button.uuiData and
         GP.Waiting() and not GP.M.CursorHasItem() then
    GP.M.CallGlobal("PickupInventoryItem", button.uuiData.id)
    GP.DropRefused()
  end
  return true
end

GP.ticker = CreateFrame("Frame")
GP.ticker:Hide()
GP.ticker:SetScript("OnUpdate", function()
  if not GP.spec then
    GP.ticker:Hide()
    return
  end
  -- Closed under the picker (the micro bar, Escape).
  if not GP.CH.shown then
    GP.Cancel()
    return
  end
  local now = GetTime()
  if GP.nextRead and now < GP.nextRead then return end
  GP.nextRead = now + GP.period
  if not GP.Waiting() or GP.Asking() then
    GP.Finish()
    return
  end
  GP.Paint()
end)
