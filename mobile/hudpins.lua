-- unrealUI :: mobile/hudpins.lua
--
-- Mobile client: extra spell buttons (user request 2026-12-07), for more
-- spells on screen than the fan's slots. Added from the spell buttons' Edit
-- Mode panel ("Add button", hudarc.lua), with the fan or in free mode. Each
-- one rests on an anchor of its own, moved and scaled like a free-mode slot,
-- and always holds the same action slot: pages and stances never change it.
-- A tap runs UseAction or drops what the cursor holds (hudextra.lua Press);
-- "Choose spell" in its panel opens the Spellbook for it (spellbook.lua
-- SB:Pick), "Remove button" takes it away.
--
-- In free mode's Bar layout they are action bar 2's buttons (hudbar.lua,
-- same slots), and Make / Draw also build and draw bars 3-5's.
--
-- Action slots 61-72: no mobile page (1-6 hold 1-60, hudextra.lua PageSlot)
-- and no stance bar (73-120) uses them. Character action bars are shared with
-- desktop, where they are a bar's slots: a character played on both sees the
-- same spells there.
--
-- The button is a sibling of the fan's (ActionButton1's parent), sized and
-- centred on its anchor by hudarc.lua's own placement (arc.PlaceOn): the fan's
-- small slot size times Edit Mode's scale, drawn exactly as a fan button. As a
-- child of the anchor it was drawn smaller than the fan's small slots, with
-- the icon off centre (user report 2026-12-07).
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local P = {
  anchors = {}, buttons = {}, factor = {},
  first = 61, max = 12,     -- action slots 61-72
  size = 92,                -- hudarc.lua smallSize
  idPrefix = "mobileextra",
  period = 0.1, elapsed = 0,
}
M.hudPins = P

function P.Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

function P.Call(object, method, a, b, c)
  local fn = object and M.Method(object, method)
  if not fn then return false end
  local ok, r1, r2 = pcall(fn, object, a, b, c)
  if ok then return true, r1, r2 end
  return false
end

function P.Locked()
  if type(InCombatLockdown) ~= "function" then return false end
  local ok, locked = pcall(InCombatLockdown)
  return ok and locked and true or false
end

function P.Config()
  local arc = M.hudArc
  local config = arc and arc.Config and arc.Config()
  if not config then return nil end
  if type(config.extras) ~= "table" then config.extras = {} end
  return config
end

function P.Added(k)
  local config = P.Config()
  return config and config.extras[k] == true or false
end

-- Every extra button is added: Add button has nothing left to give.
function P.Full()
  local k
  for k = 1, P.max do
    if not P.Added(k) then return false end
  end
  return true
end

function P.Slot(k) return P.first + k - 1 end
function P.Id(k) return P.idPrefix .. k end
function P.Label(k) return string.format(M.L("HUD_EXTRA_BUTTON"), k) end

-- On bar 2 (hudbar.lua): placed there, shown whether added or not.
function P.InBar(k)
  local bar = M.hudBar
  return bar and bar.HoldsExtra(k) or false
end

function P.Replaced()
  local arc = M.hudArc
  return arc and arc.Replaced and arc.Replaced() or false
end

-- Rows of four left of the fan, from the screen's bottom-right corner.
function P.Default(k)
  local row = math.floor((k - 1) / 4)
  local col = k - 1 - row * 4
  return { point = "CENTER", relativePoint = "BOTTOMRIGHT",
    x = -760 + col * 100, y = 330 + row * 100 }
end

-- Every anchor is registered once the profile is loaded; one not added has
-- no handle in Edit Mode.
function P.Register()
  if P.registered then return true end
  local U = UnrealUI
  if not U or not U.db or type(U.RegisterMover) ~= "function" then return false end
  P.registered = true
  local k
  for k = 1, P.max do
    local index = k
    local default = P.Default(k)
    local anchor = CreateFrame("Frame", "UnrealUIMobileExtraAnchor" .. k, UIParent)
    anchor:SetWidth(P.size)
    anchor:SetHeight(P.size)
    anchor:SetPoint("CENTER", UIParent, "BOTTOMRIGHT", default.x, default.y)
    P.anchors[k] = anchor
    U.RegisterMover(P.Id(k), anchor, {
      label = P.Label(k),
      default = default,
      visible = function()
        return P.Added(index) and not P.InBar(index) and not P.Replaced()
      end,
      inputStrata = "HIGH",
      scalable = true,
      sizeBase = P.size,
      -- The button is not the anchor's child: it follows on the next tick.
      onScale = function(factor) P.factor[index] = factor end,
      resettable = true,
      resetScale = true,
      -- Lines up with the spell slots (mover.lua; Magnet off: guides only).
      alignGroup = "mobilehud",
    })
    if type(U.RegisterMoverPanel) == "function" then
      P.panel = P.panel or {
        name = "UnrealUIMobileExtraMoverSettings",
        width = 220 + U.MoverPanelPad() * 2,
        height = 70,
        build = P.BuildPanel,
        title = function() return M.L("HUD_SPELLS") end,
      }
      U.RegisterMoverPanel(P.Id(k), P.panel)
    end
  end
  return true
end

-- Choose spell and Remove button: mobile Edit Mode only (editmode.lua).
function P.BuildPanel(frame)
  local U = UnrealUI
  local widgets = {}
  if type(U.CreateMoverPanelButton) == "function" then
    table.insert(widgets, U.CreateMoverPanelButton(frame, {
      text = M.L("HUD_CHOOSE_SPELL"), onClick = P.ChooseSpell }))
    -- Beside Choose spell, on one line (editmode.lua `beside`).
    table.insert(widgets, U.CreateMoverPanelButton(frame, {
      text = M.L("HUD_REMOVE_BUTTON"), beside = true,
      onClick = function() P.Remove(P.panelK) end }))
  end
  -- A filled button's panel: Clear slot on a line of its own.
  local clear = M.hudExtra and M.hudExtra.ClearButton(frame, function()
    return P.panelK and P.Slot(P.panelK) or nil
  end)
  if clear then table.insert(widgets, clear) end
  -- The spell buttons' modes, as on the fan's and the bars' panels: cards
  -- (editmode.lua `card`). This button stays shown in either mode.
  local arc = M.hudArc
  local cards, i = {}, nil
  local specs = {
    { "FreeMode", "HUD_FREE_MODE", function() return arc.Free() end,
      function(value) arc.SetFree(value) end },
    { "BarLayout", "HUD_BAR_LAYOUT", function() return arc.Bar() end,
      function(value) arc.SetBar(value) end, true },
    { "Pages", "HUD_PAGE_BUTTONS", function() return not arc.PagesOff() end,
      function(value) arc.SetPages(value) end, true },
    { "Collapse", "HUD_COLLAPSE", function() return arc.Collapsible() end,
      function(value) arc.SetCollapsible(value) end },
    { "CooldownText", "HUD_COOLDOWN_TEXT", function() return M.hudCooldown.TextEnabled() end,
      function(value) M.hudCooldown.SetTextEnabled(value) end },
  }
  for i = 1, table.getn(specs) do
    local spec = specs[i]
    cards[i] = U.CreateCheckbox(frame, {
      name = "UnrealUIMobileExtra" .. spec[1],
      text = M.L(spec[2]), hint = M.L(spec[2] .. "_HINT"), card = true,
      value = spec[3](), onChange = spec[4],
    })
    table.insert(widgets, cards[i])
  end
  -- Last: the editor adds Size and Reset position under it (as hudarc.lua).
  local heading = U.CreateSettingsLabel(frame, {})
  if heading then
    heading:SetText(M.L("HUD_BUTTON_SETTINGS"))
    table.insert(widgets, heading)
  end
  return widgets, function(id)
    if type(id) == "string" then
      P.panelK = tonumber(string.sub(id, string.len(P.idPrefix) + 1))
    end
    if clear then clear.Update() end
    local n
    for n = 1, table.getn(specs) do
      cards[n].SetValue(specs[n][3]())
      -- Bar layout and Page buttons belong to free mode.
      if specs[n][5] then cards[n].SetEnabled(arc.Free()) end
    end
  end
end

-- The first free one, on its default place at 100%, selected so its panel
-- (Choose spell) opens at once.
function P.Add()
  local config = P.Config()
  if not config or not P.Register() then return false end
  local k
  for k = 1, P.max do
    if not config.extras[k] then
      local U = UnrealUI
      config.extras[k] = true
      U.ResetMoverPosition(P.Id(k))
      P.Refresh(true)
      if type(U.SelectMover) == "function" then U.SelectMover(P.Id(k)) end
      return true
    end
  end
  return false
end

-- Its spell stays in the slot: added again, it comes back with it.
function P.Remove(k)
  local config = P.Config()
  if not k or not config or not config.extras[k] then return end
  local U = UnrealUI
  if type(U.ClearMoverSelection) == "function" then U.ClearMoverSelection() end
  U.ResetMoverPosition(P.Id(k))
  config.extras[k] = nil
  P.Refresh(true)
end

function P.ChooseSpell()
  local k, arc = P.panelK, M.hudArc
  if not k or not arc or not arc.Pick then return end
  arc.Pick({ action = P.Slot(k), label = P.Label(k), mover = P.Id(k) })
end

-- GameFontHighlight is the template seen working here (hudextra.lua).
function P.Font(button, size)
  local fs = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  local ok, path = P.Call(fs, "GetFont")
  if ok and path then P.Call(fs, "SetFont", path, size, "OUTLINE") end
  return fs
end

-- A spell button on one fixed action slot: the extra buttons, and bars 3-5
-- (hudbar.lua). nil before the client's HUD exists.
function P.Make(name, slot, roundIndex)
  local big = P.Global("ActionButton1")
  if not big then return nil end
  local _, parent = P.Call(big, "GetParent")
  local button = CreateFrame("Button", name, parent or UIParent)
  -- The client's own button size (hudextra.lua); arc.PlaceOn scales it.
  button:SetWidth(68)
  button:SetHeight(68)
  P.Call(button, "RegisterForClicks", "LeftButtonUp")
  button:SetScript("OnClick", function()
    if M.hudExtra then M.hudExtra.Press(button) end
  end)
  button.uuiSlot = slot
  button.uuiCount = P.Font(button, 14)
  button.uuiCount:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -8, 8)
  if M.hudExtra then button.uuiName = M.hudExtra.NameLabel(button) end
  button.uuiCooldown = P.Font(button, 22)
  button.uuiCooldown:SetPoint("CENTER", button, "CENTER", 0, 0)
  button:Hide()
  -- Rounded like the fan's small slots (any index but 1).
  local round = M.roundButtons
  if round then
    round.index[name] = roundIndex
    if round.burst then round.burst.Install(name) end
  end
  return button
end

function P.Build(k)
  local button = P.Make("UnrealUIMobileExtraButton" .. k, P.Slot(k), 100 + k)
  P.buttons[k] = button
  return button
end

-- The fan's small slot size times Edit Mode's scale, centred on the anchor;
-- the anchor takes the button's layer so Edit Mode's handle covers it. On
-- bar 2 (hudbar.lua) the bar places it.
function P.Layer(k)
  local anchor, button, arc = P.anchors[k], P.buttons[k], M.hudArc
  if P.InBar(k) then
    M.hudBar.Place(button, 2, k)
  elseif arc and arc.PlaceOn then
    arc.PlaceOn(button, (arc.smallSize or P.size) * (P.factor[k] or 1), anchor)
    if arc.Layer then arc.Layer(anchor, button) end
  end
end

-- Shows or hides `button`; shown, `place(a, b, c)` puts it in its place first
-- (a function and its arguments: a closure per button was garbage every tick).
-- `force` redraws the icon; otherwise only a changed icon or a button shown
-- again does. In Edit Mode a tap selects the anchor, not the spell.
function P.Draw(button, show, force, editing, place, a, b, c)
  if not button then return end
  if not show then
    if button:IsShown() then button:Hide() end
    return
  end
  local extra, round = M.hudExtra, M.roundButtons
  local _, path = pcall(GetActionTexture, button.uuiSlot)
  local back = not button:IsShown()
  if back then button:Show() end
  place(a, b, c)
  if force or back or path ~= button.uuiPath then
    button.uuiPath = path
    if round then round.Refresh(button) end
    if extra then extra.CountText(button) end
  elseif round then
    round.RefreshUsable(button)
  end
  if extra then extra.Cooldown(button) end
  if button.uuiEditing ~= editing and not P.Locked() then
    button.uuiEditing = editing
    P.Call(button, "EnableMouse", not editing)
  end
end

-- Shown with the HUD, never with the pad bar.
function P.Refresh(force)
  if not P.Register() then return end
  local extra, U = M.hudExtra, UnrealUI
  local hud = extra and extra.HudVisible() and not P.Replaced()
  local editing = U.IsUnlocked and U.IsUnlocked() and true or false
  local k
  for k = 1, P.max do
    local show = hud and (P.Added(k) or P.InBar(k))
    if show and not P.buttons[k] then P.Build(k) end
    P.Draw(P.buttons[k], show, force, editing, P.Layer, k)
  end
  if M.hudBar then M.hudBar.Refresh(force, hud, editing) end
end

P.driver = CreateFrame("Frame", nil, UIParent)
P.dirty = true
local _, ev
for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "ACTIONBAR_SLOT_CHANGED",
    "BAG_UPDATE", "UPDATE_MACROS" }) do
  pcall(P.driver.RegisterEvent, P.driver, ev)
end
P.driver:SetScript("OnEvent", function() P.dirty = true end)
P.driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if P.lastTick then P.elapsed = P.elapsed + (now - P.lastTick) end
  P.lastTick = now
  if P.elapsed < P.period then return end
  P.elapsed = 0
  local force = P.dirty
  P.dirty = false
  local ok, err = pcall(P.Refresh, force)
  if not ok and not P.failed then
    P.failed = true
    if UnrealUI and UnrealUI.Error then UnrealUI.Error("mobile extra buttons: " .. tostring(err)) end
  end
end)
