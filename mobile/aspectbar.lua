-- unrealUI :: mobile/aspectbar.lua
--
-- Mobile client: a hunter's aspects on the stance bar (user request
-- 2026-12-09). The client has no stance bar for a hunter (aspects are buffs,
-- not shapeshift forms: GetNumShapeshiftForms is 0), so this module supplies
-- the same thing: a round toggle ("..." on the aspect in force, or the first
-- one) that opens a row with one round button per "Aspect of ..." spell of
-- the spellbook, and closes it again after a cast.
--
-- They are laid out by petbar.lua exactly as a warrior's stance toggle and
-- stances are (pet.Layout asks A.Items() for them): on the arc around the
-- movement stick after the pet buttons, or around the stance bar's Edit Mode
-- anchor (stancemove.lua: move and Scale). Every aspect button is placed
-- whether the row is open or not, so opening moves nothing. Edit Mode shows
-- the row open. The aspect in force carries the active halo.
--
-- The panel of that anchor gets "Show aspect bar" (on by default, hunters
-- only). With it off the toggle stays in Edit Mode, dimmed, so it can be
-- turned back on.
--
-- Buttons are plain addon buttons that call CastSpellByName (documented
-- protected on this client but refused to no addon caller: the quest item
-- button casts the same way, record_questitem_v2) and fall back to CastSpell
-- on the spell's book slot. NOT yet verified in game for aspects.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local A = {
  max = 8,                  -- buttons: Hawk, Monkey, Cheetah, Pack, Wild, Beast, ...
  period = 0.25, elapsed = 0,
  rescanPeriod = 5,         -- seconds between spellbook reads while none is known
  haloShare = 0.62,         -- disc radius in qa-active-halo (quickactions.lua)
  haloPath = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\qa-active-halo",
  fallbackIcon = "Interface\\Icons\\Spell_Nature_RavenForm",
  -- What an aspect's name starts with, or ends with, in each client language.
  -- The icon alone is not enough: Monkey's book icon is wrong (see override),
  -- so a Chinese client's bar missed it (player report 2026-12-28).
  prefixes = { "aspect of", "aspect d", "aspekt de", "aspecto de", "aspecto do", "aspecto da",
    "Дух ", "дух ", "Аспект ", "аспект " },
  suffixes = { "守护", "守護", "의 상" },
  -- Icon names of the hunter aspects, for a name none of these match.
  icons = {
    ["spell_nature_ravenform"] = true,               -- Hawk
    ["ability_hunter_aspectofthemonkey"] = true,     -- Monkey
    ["ability_mount_jungletiger"] = true,            -- Cheetah
    ["ability_mount_whitetiger"] = true,             -- Pack
    ["spell_nature_protectionformnature"] = true,    -- Wild
    ["ability_mount_pinktiger"] = true,              -- Beast
    ["ability_hunter_aspectoftheviper"] = true,      -- Viper
    ["ability_hunter_pet_dragonhawk"] = true,        -- Dragonhawk
    ["ability_hunter_aspectoftheiron"] = true,       -- Iron hawk
  },
  -- The spellbook answers a wrong icon for some aspects (Monkey: a white
  -- starburst, user screenshot 2026-12-09); the aspect's own buff shows the
  -- real one. Lower-case names; one not listed learns it from the buff.
  override = {
    ["aspect of the monkey"] = "Interface\\Icons\\Ability_Hunter_AspectOfTheMonkey",
  },
  monkeys = { "灵猴守护", "靈猴守護", "aspect du singe", "aspekt des affen", "aspecto del mono",
    "aspecto do macaco", "Дух обезьяны", "원숭이의 상" },
  known = {},               -- buff icon key -> true once resolved (A.Learn)
  scans = 0,
  list = {},                -- { name, icon, slot } in book order, one per name
  buttons = {},
  open = false,
  dirty = true,
  nextScan = 0,
  signature = "",
}
M.aspectBar = A

do
  local i
  for i = 1, table.getn(A.monkeys) do
    A.override[A.monkeys[i]] = A.override["aspect of the monkey"]
  end
end

function A.Config()
  local U = UnrealUI
  if not U or not U.db or type(U.ModuleConfig) ~= "function" then return nil end
  return U.ModuleConfig("mobileAspectBar", { enabled = true })
end

-- The icon of aspect `name`: learned from its buff, else the table above, else
-- the spellbook's.
function A.IconFor(name, spellIcon)
  local lower = string.lower(name)
  local config = A.Config()
  local learned = config and type(config.icons) == "table" and config.icons[lower]
  if type(learned) == "string" then return (string.gsub(learned, "|", "\\")) end
  return A.override[lower] or A.override[name] or spellIcon
end

function A.Enabled()
  local config = A.Config()
  return config and config.enabled ~= false and true or false
end

function A.Request()
  local pet = M.petBar
  if pet and pet.Request then pet.Request() end
end

function A.SetEnabled(on)
  local config = A.Config()
  if not config then return end
  config.enabled = on and true or false
  if not on then A.open = false end
  A.Request()
end

-- With a controller the gamepad bar replaces the arc: no aspect HUD icon (the
-- aspects are on LB + RT, A.PadInfo).
function A.PadActive()
  return M.gamepadBar and M.gamepadBar.active and true or false
end

function A.Editing()
  local U = UnrealUI
  return U and U.IsUnlocked and U.IsUnlocked() and true or false
end

function A.Call(object, method, a, b)
  local fn = object and object[method]
  if not fn then return false end
  local ok, r1, r2 = pcall(fn, object, a, b)
  if ok then return true, r1, r2 end
  return false
end

-- Icon file name alone, lower case: "Interface\Icons\Spell_X" and the client's
-- other forms of the same path compare equal (core/compat.lua U.IconKey).
function A.Key(path)
  if type(path) ~= "string" or path == "" then return nil end
  local key = string.lower(path)
  key = string.gsub(key, "^.*[\\/]", "")
  key = string.gsub(key, "%.[a-z0-9]+$", "")
  -- The buff's own form carries the client's "_tex" suffix (U.IconKey).
  key = string.gsub(key, "_tex$", "")
  if key == "" then return nil end
  return key
end

-- Hunters only; the class is not known before the character is.
function A.IsHunter()
  if A.hunter ~= nil then return A.hunter end
  local ok, _, class = M.CallGlobal("UnitClass", "player")
  if not ok or type(class) ~= "string" then return false end
  A.hunter = class == "HUNTER"
  return A.hunter
end

-- ---------------------------------------------------------------------------
-- The spellbook
-- ---------------------------------------------------------------------------

-- string.lower only serves the Latin names; the others are compared as they are.
function A.IsAspectName(name)
  local lower = string.lower(name)
  local i
  for i = 1, table.getn(A.prefixes) do
    local part = A.prefixes[i]
    local size = string.len(part)
    if string.sub(lower, 1, size) == part or string.sub(name, 1, size) == part then return true end
  end
  for i = 1, table.getn(A.suffixes) do
    local part = A.suffixes[i]
    if string.sub(name, -string.len(part)) == part then return true end
  end
  return false
end

function A.IsAspect(name, icon)
  if type(name) ~= "string" then return false end
  if A.IsAspectName(name) then return true end
  local key = A.Key(icon)
  return key and A.icons[key] and true or false
end

-- Every aspect, once by name (each rank is a book entry; casting by name picks
-- the highest). The arc is laid out again when the list changed.
function A.Scan()
  A.dirty = false
  local book = M.G("BOOKTYPE_SPELL") or "spell"
  local found, seen = {}, {}
  local slot
  for slot = 1, 400 do
    local nameOk, name = M.CallGlobal("GetSpellName", slot, book)
    if not nameOk or not name then break end
    local iconOk, icon = M.CallGlobal("GetSpellTexture", slot, book)
    if A.IsAspect(name, iconOk and icon or nil) and not seen[name] then
      seen[name] = true
      table.insert(found, { name = name, slot = slot,
        icon = A.IconFor(name, iconOk and icon or nil) })
    end
  end
  local same = table.getn(found) == table.getn(A.list)
  local i
  for i = 1, same and table.getn(found) or 0 do
    if found[i].name ~= A.list[i].name or found[i].slot ~= A.list[i].slot
      or found[i].icon ~= A.list[i].icon then same = false end
  end
  if not same then
    A.list = found
    A.Request()
  end
end

-- ---------------------------------------------------------------------------
-- Buttons: the toggle and one per aspect, drawn like the stance buttons
-- ---------------------------------------------------------------------------

function A.Size()
  local arc = M.hudArc
  return arc and arc.smallSize or 92
end

function A.Cast(entry)
  if not entry then return end
  local ok = M.CallGlobal("CastSpellByName", entry.name)
  if not ok then
    M.CallGlobal("CastSpell", entry.slot, M.G("BOOKTYPE_SPELL") or "spell")
  end
end

-- A round button the arc can place (pet.Place scales and anchors it), with
-- its state under round.state so round.Relayout follows each rescale.
function A.NewButton(name)
  local round = M.roundButtons
  if not round then return nil end
  local b = CreateFrame("Button", name, UIParent)
  b:SetWidth(A.Size())
  b:SetHeight(A.Size())
  b:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  A.Call(b, "RegisterForClicks", "LeftButtonUp")
  -- plain: not an action slot. Without it round.Watch tints the icon by
  -- whatever slot the client answers for this button, so it looks disabled.
  local st = { strips = {}, inDisc = {}, disc = round.stripDisc, view = round.ringView,
    plain = true }
  local n
  for n = 1, round.strips do
    st.strips[n] = b:CreateTexture(nil, "BACKGROUND")
  end
  st.ring = b:CreateTexture(nil, "ARTWORK")
  st.ring:SetTexture(round.ringPath)
  st.ring:SetPoint("CENTER", b, "CENTER", 0, 0)
  A.Call(b, "SetPushedTexture", round.pushedPath)
  A.Call(b, "SetHighlightTexture", round.highlightPath)
  b.uuiState = st
  round.state[name] = st
  b:Hide()
  return b
end

function A.BuildToggle()
  if A.toggle then return A.toggle end
  local b = A.NewButton("UnrealUIMobileAspectToggle")
  if not b then return nil end
  local st = b.uuiState
  st.dots = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  st.dots:SetText("...")
  st.dots:SetPoint("BOTTOM", b, "BOTTOM", 0, A.Size() * 0.14)
  b:SetScript("OnClick", function()
    A.open = not A.open
    A.Refresh()
  end)
  A.toggle = b
  return b
end

function A.Build(i)
  local b = A.buttons[i]
  if b then return b end
  b = A.NewButton("UnrealUIMobileAspect" .. i)
  if not b then return nil end
  local st = b.uuiState
  st.halo = b:CreateTexture(nil, "BORDER")
  st.halo:SetTexture(A.haloPath)
  st.halo:SetPoint("CENTER", b, "CENTER", 0, 0)
  st.halo:Hide()
  b:SetScript("OnClick", function()
    A.Cast(A.list[i])
    -- As a stance chosen: the row closes.
    A.open = false
    A.Refresh()
  end)
  A.buttons[i] = b
  return b
end

-- What the arc places, in order: the toggle, then every aspect (open or not,
-- so opening moves nothing). nil when this character has no aspect bar.
-- Edit Mode keeps the toggle even with nothing to show, so the option can be
-- turned back on.
function A.Items()
  if not A.IsHunter() or A.PadActive() then return nil end
  local editing, enabled = A.Editing(), A.Enabled()
  local count = enabled and math.min(table.getn(A.list), A.max) or 0
  if not editing and count == 0 then return nil end
  local toggle = A.BuildToggle()
  if not toggle then return nil end
  local items = { toggle }
  local i
  for i = 1, count do
    local b = A.Build(i)
    if b then table.insert(items, b) end
  end
  return items
end

-- Round icon of a button; the strips are set again only on a new icon or size.
function A.Draw(b, icon)
  local round, st = M.roundButtons, b.uuiState
  if not round or not st then return end
  round.Layout(b, st)
  if icon ~= st.path or st.size ~= st.pathSize then
    st.path, st.pathSize = icon, st.size
    local n
    for n = 1, round.strips do
      local strip = st.strips[n]
      if icon and st.inDisc[n] then
        strip:SetTexture(icon)
        strip:Show()
      else
        strip:Hide()
      end
    end
  end
end

-- Above the spell buttons, as the other HUD buttons of the corner.
function A.Layer(b)
  local arc = M.hudArc
  if arc and arc.Lift then arc.Lift(b) end
end

-- The name of the player's buff `index`, read off a private tooltip (the only
-- way to learn what a buff is on this client; modules/auras.lua ScanName).
function A.BuffName(index)
  if not A.scanner then
    A.scanner = M.CreateScannerTooltip and M.CreateScannerTooltip("UnrealUIMobileAspectScanner")
    if not A.scanner then return nil end
  end
  local text = M.ScanWithTooltip(A.scanner, function(tip, i)
    tip:SetUnitBuff("player", i)
    local line = M.G("UnrealUIMobileAspectScannerTextLeft1")
    return line and line:GetText() or nil
  end, index)
  return type(text) == "string" and text ~= "" and text or nil
end

-- A buff icon the aspects do not use: read once what the buff is. An aspect
-- whose spellbook icon differs from its buff's takes the buff's from then on
-- (kept in the profile).
function A.Learn(key, texture, index)
  if A.known[key] or A.scans >= 2 then return end
  local i
  for i = 1, table.getn(A.list) do
    if A.Key(A.list[i].icon) == key then
      A.known[key] = true
      return
    end
  end
  A.scans = A.scans + 1
  A.known[key] = true
  local name = A.BuffName(index)
  if not name then return end
  name = string.lower(name)
  for i = 1, table.getn(A.list) do
    local entry = A.list[i]
    if string.lower(entry.name) == name then
      entry.icon = texture
      local config = A.Config()
      if config then
        if type(config.icons) ~= "table" then config.icons = {} end
        -- "|" for "\": core/config.lua drops a saved string with a backslash.
        config.icons[name] = (string.gsub(texture, "\\", "|"))
      end
      A.Request()
    end
  end
end

-- Keys of the icons of the auras on the player.
function A.Active()
  A.scans = 0
  local active = {}
  local i, ok, a, b, c
  for i = 1, 32 do
    ok, a, b, c = M.CallGlobal("UnitBuff", "player", i)
    if not ok or not a then break end
    -- The client answers the 1.12 way (texture first); a 3.3.5a form puts the
    -- name first and the texture third.
    local key = A.Key(a)
    if key and not string.find(a, "[\\/]") then key = A.Key(c) end
    if key then
      active[key] = true
      A.Learn(key, string.find(a, "[\\/]") and a or c, i)
    end
  end
  A.LogKeys(active)
  return active
end

-- What the buffs and the aspects look like, once per change, for the next
-- check of the toggle's icon (UnrealUIDiagDB.mobileAspect).
function A.LogKeys(active)
  local buffs, spells, key = {}, {}, nil
  for key in pairs(active) do table.insert(buffs, key) end
  table.sort(buffs)
  local i
  for i = 1, table.getn(A.list) do
    table.insert(spells, tostring(A.list[i].icon) .. " -> " .. tostring(A.Key(A.list[i].icon)))
  end
  local text = table.concat(buffs, ",") .. "|" .. table.concat(spells, ",")
  if text == A.logged then return end
  A.logged = text
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  UnrealUIDiagDB.mobileAspect = { buffs = buffs, aspects = spells }
end

-- Aspect `index` for the pad's stance bar (gamepadbar.lua bar.FormInfo): icon,
-- whether in force, castable; nil past the last one. The buffs are read once a
-- frame for all its buttons.
function A.PadInfo(index)
  local entry = A.list[index]
  if not entry then return nil end
  local now = GetTime()
  if now ~= A.activeAt then A.activeAt, A.activeSet = now, A.Active() end
  local key = A.Key(entry.icon)
  return entry.icon, key and A.activeSet[key] and true or false, true
end

-- The icon of the toggle: the aspect in force, else the first one.
function A.ToggleIcon(active)
  local i
  for i = 1, table.getn(A.list) do
    local key = A.Key(A.list[i].icon)
    if key and active[key] then return A.list[i].icon, true end
  end
  local first = A.list[1]
  return first and first.icon or A.fallbackIcon, false
end

-- Shows, hides and draws: the arc (petbar.lua) only places.
function A.Refresh()
  if not A.IsHunter() then return end
  local now = GetTime()
  if A.dirty or (table.getn(A.list) == 0 and now >= A.nextScan) then
    A.nextScan = now + A.rescanPeriod
    A.Scan()
  end
  local editing, enabled = A.Editing(), A.Enabled()
  local count = enabled and math.min(table.getn(A.list), A.max) or 0
  -- Edit Mode shows the row open; the HUD going away takes the bar with it.
  local visible = editing or A.Shown()
  local items = A.Items()
  local signature = (items and table.getn(items) or 0) .. ":" .. (editing and 1 or 0)
  if signature ~= A.signature then
    A.signature = signature
    A.Request()
  end
  local toggle = A.toggle
  if A.PadActive() then
    A.open = false
    if toggle and toggle:IsShown() then toggle:Hide() end
    local n
    for n = 1, A.max do
      local pb = A.buttons[n]
      if pb and pb:IsShown() then pb:Hide() end
    end
    return
  end
  if not items or not toggle then
    A.open = false
    return
  end
  local round = M.roundButtons
  local active = A.Active()
  local open = (A.open or editing) and count > 0
  if count == 0 then A.open = false end

  A.Layer(toggle)
  local icon = A.ToggleIcon(active)
  A.Draw(toggle, icon)
  if round and toggle.uuiState then
    local dim = enabled and 1 or 0.4
    if toggle.uuiDim ~= dim then
      toggle.uuiDim = dim
      round.Color(toggle.uuiState, dim, dim, dim)
    end
  end
  if visible then
    if not toggle:IsShown() then toggle:Show() end
  elseif toggle:IsShown() then
    toggle:Hide()
  end
  -- In Edit Mode a tap selects the anchor instead of casting.
  if toggle.uuiEditing ~= editing then
    toggle.uuiEditing = editing
    A.Call(toggle, "EnableMouse", not editing)
  end

  local i
  for i = 1, A.max do
    local b, entry = A.buttons[i], A.list[i]
    if b then
      if i <= count and entry and visible and open then
        A.Layer(b)
        A.Draw(b, entry.icon)
        local key = A.Key(entry.icon)
        local halo = b.uuiState.halo
        if key and active[key] then
          local S = A.Size() * round.iconShare * round.ringDisc / A.haloShare
          halo:SetWidth(S)
          halo:SetHeight(S)
          halo:Show()
        else
          halo:Hide()
        end
        if not b:IsShown() then b:Show() end
        if b.uuiEditing ~= editing then
          b.uuiEditing = editing
          A.Call(b, "EnableMouse", not editing)
        end
      elseif b:IsShown() then
        b:Hide()
      end
    end
  end
end

function A.Shown()
  local extra = M.hudExtra
  return extra and extra.HudVisible and extra.HudVisible() and true or false
end

-- ---------------------------------------------------------------------------
-- Edit Mode panel of the stance bar's anchor (registered by stancemove.lua)
-- ---------------------------------------------------------------------------

function A.BuildPanel(frame, contentTop)
  local U = UnrealUI
  local check = U.CreateCheckbox(frame, {
    name = "UnrealUIMobileAspectBarEnabled",
    text = M.L("HUD_ASPECT_ENABLE"),
    hint = M.L("HUD_ASPECT_ENABLE_HINT"), card = true,
    value = A.Enabled(),
    onChange = function(value) A.SetEnabled(value) end,
  })
  check.SetPoint("TOPLEFT", frame, "TOPLEFT", U.MoverPanelPad(), contentTop)
  local widgets = { check }
  -- Last: the editor adds Scale and Reset position under it.
  local heading = U.CreateSettingsLabel(frame, {})
  if heading then
    heading:SetText(M.L("HUD_BAR_SETTINGS"))
    table.insert(widgets, heading)
  end
  return widgets, function() check.SetValue(A.Enabled()) end
end

function A.RegisterPanel(id)
  local U = UnrealUI
  if A.panelDone or type(U.RegisterMoverPanel) ~= "function" then return end
  A.panelDone = true
  U.RegisterMoverPanel(id, {
    name = "UnrealUIMobileStanceMoverSettings",
    width = 220 + U.MoverPanelPad() * 2,
    height = 70,
    build = A.BuildPanel,
    title = function() return M.L("HUD_ASPECT_BAR") end,
  })
end

A.driver = CreateFrame("Frame", nil, UIParent)
A.driver:RegisterEvent("SPELLS_CHANGED")
A.driver:RegisterEvent("LEARNED_SPELL_IN_TAB")
A.driver:RegisterEvent("PLAYER_ENTERING_WORLD")
A.driver:SetScript("OnEvent", function() A.dirty = true end)
A.driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if A.lastTick then A.elapsed = A.elapsed + (now - A.lastTick) end
  A.lastTick = now
  if A.elapsed < A.period then return end
  A.elapsed = 0
  local ok, err = pcall(A.Refresh)
  if not ok and not A.failed then
    A.failed = true
    if UnrealUI and UnrealUI.Error then UnrealUI.Error("mobile aspect bar: " .. tostring(err)) end
  end
end)
