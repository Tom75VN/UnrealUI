-- unrealUI :: mobile/hudextra.lua
--
-- Mobile client: slots 9 and 10 of bar page 1. The client shows its extra
-- buttons (hotkeys 9 and 0) only while page 2-4 is held, so page 1 had 8
-- slots (user request 2026-12-04). Two addon buttons take those places on
-- the arc (hudarc.lua places them) while page 1 is shown, rounded by
-- roundbuttons.lua. A tap runs UseAction on the slot, or drops a spell or
-- item held on the cursor into it. In a stance they follow the bonus bar,
-- like BonusActionButton1-8 (user request 2026-12-07). The pad bar's page 1
-- (gamepadbar.lua) and the Spellbook's page 1 (spellbook.lua) read the same
-- slots through Slot: the Spellbook used to fill slots 9-10 while the HUD
-- showed the stance's own, so a spell placed there never showed in a stance.
--
-- Shown state is checked on every tick, not only after an event: the HUD
-- comes back after a full screen window or the pad bar with no event, and
-- the buttons used to stay hidden until one (player reports 2026-12-07).
--
-- The cooldown model draws nothing on this client
-- (cooldown.model_swipe_not_rendered): the time left is shown as text.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local extra = { buttons = {}, period = 0.1 }
M.hudExtra = extra

extra.slots = { 9, 10 }

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Call(object, method, a, b, c)
  local fn = object and M.Method(object, method)
  if not fn then return false end
  local ok, r1, r2, r3 = pcall(fn, object, a, b, c)
  if ok then return true, r1, r2, r3 end
  return false
end

local function CallGlobal(name, a)
  local fn = Global(name)
  if type(fn) ~= "function" then return false end
  local ok, r1, r2, r3 = pcall(fn, a)
  if ok then return true, r1, r2, r3 end
  return false
end

-- Action slot of HUD position `i` (1-10) on page 1, or of the stance bar in
-- a stance. The stance slots are asked from the client's own paging, the
-- same ActionButton_GetPagedID that draws and casts BonusActionButton1-8
-- (roundbuttons.lua round.Slot): a stock formula of our own gave other slots
-- than the HUD on a warrior (Spellbook page 1 and 9-10 empty while 1-8 were
-- filled, user screenshot 2026-12-07; this client's pages are not stock
-- either, see PageSlot). In a stance while BonusActionBarFrame is shown (the
-- stock toggle) or the offset is above 0 (desktop Bar 1's measured signal,
-- actionpaging.state_sequence.v1): either one is enough, so a hidden frame
-- behind a fullscreen window or a late offset does not switch bars.
function extra.StanceBase()
  local _, shown = Call(Global("BonusActionBarFrame"), "IsShown")
  local _, offset = CallGlobal("GetBonusBarOffset")
  offset = tonumber(offset) or 0
  if not shown and offset <= 0 then return nil end
  local paged = Global("ActionButton_GetPagedID")
  local first = Global("BonusActionButton1")
  if type(paged) == "function" and first then
    local ok, slot = pcall(paged, first)
    slot = ok and tonumber(slot)
    if slot and slot > 1 then return slot - 1 end
  end
  if offset > 0 then
    local pages = tonumber(NUM_ACTIONBAR_PAGES) or 6
    local per = tonumber(NUM_ACTIONBUTTONS) or 12
    return (pages + offset - 1) * per
  end
  return nil
end

function extra.Slot(i)
  local base = extra.StanceBase()
  if base then return base + i end
  return i
end

-- The mobile HUD pages hold 10 slots, not 12: held page p shows slots
-- (p - 1) * 10 + 1-10 (user screenshots 2026-12-07: page 3's button 7 showed
-- what the Spellbook had placed in slot 27, page 4's button 1 slot 31). The
-- Spellbook and the pad bar read every page through here so all three agree.
extra.perPage = 10

-- Pages 5-6 (own buttons beside the stick, pagebuttons.lua) hold 41-60.
function extra.PageSlot(page, i)
  if page == 1 then return extra.Slot(i) end
  return (page - 1) * extra.perPage + i
end

-- Where core/autorank.lua puts a new ability: pages 1-4, page 1 as shown.
-- Pages 5-6 stay the player's (the pad bar's D-pad sits there).
function UnrealUI.AutoRankSlots()
  local slots, page, i = {}, nil, nil
  for page = 1, 4 do
    for i = 1, extra.perPage do table.insert(slots, extra.PageSlot(page, i)) end
  end
  return slots
end

-- Edit Mode's "Clear slot" (hudarc.lua, hudpins.lua, hudbar.lua panels): shown
-- while the selected button's action slot holds something.
function extra.Filled(action)
  local ok, has = CallGlobal("HasAction", action)
  return ok and has and true or false
end

-- PickupAction lifts the action; ClearCursor drops it. As the Spellbook's
-- Clear Slot (spellbook.lua SB:ClearSlot).
function extra.Clear(action)
  if not action or not extra.Filled(action) then return end
  CallGlobal("ClearCursor")
  CallGlobal("PickupAction", action)
  CallGlobal("ClearCursor")
end

-- A "Clear slot" panel button for Edit Mode, or nil off the mobile editor.
-- `action()` gives the selected button's slot; `show(id)` from the panel's
-- refresh shows the button only while that slot is filled.
function extra.ClearButton(frame, action)
  local U = UnrealUI
  if type(U.CreateMoverPanelButton) ~= "function" then return nil end
  local button
  -- Beside the button before it when that one is alone on its line (bar
  -- panels' Choose spell; user request 2026-12-09), else on a line of its own.
  button = U.CreateMoverPanelButton(frame, {
    text = M.L("HUD_CLEAR_SLOT"),
    beside = true,
    onClick = function()
      extra.Clear(action())
      -- A panel button's tap runs no refresh (editmode.lua): hidden here.
      if button.SetShown then button.SetShown(extra.Filled(action())) end
    end,
  })
  button.Update = function()
    if button.SetShown then button.SetShown(extra.Filled(action())) end
  end
  return button
end

-- GameFontHighlight is the template seen working here (petbar.lua).
local function Font(button, name, size)
  local fs = button:CreateFontString(name, "OVERLAY", "GameFontHighlight")
  local ok, path = Call(fs, "GetFont")
  if ok and path then Call(fs, "SetFont", path, size, "OUTLINE") end
  return fs
end

-- The macro's name, as the client's own buttons show it (user report
-- 2026-12-09): font and width are read from ActionButton8's, placed as the
-- stock template does.
function extra.NameLabel(button)
  local native = Global("ActionButton8Name")
  local fs = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  local ok, path, size, flags = Call(native, "GetFont")
  if not (ok and path) then
    ok, path = Call(fs, "GetFont")
    size, flags = 12, "OUTLINE"
  end
  if ok and path then Call(fs, "SetFont", path, size, flags) end
  fs:SetPoint("BOTTOM", button, "BOTTOM", 0, 2)
  local _, width = Call(native, "GetWidth")
  width = tonumber(width)
  if width and width > 0 then
    fs:SetWidth(width)
    fs:SetHeight((tonumber(size) or 12) + 2)   -- one line, never two
  end
  return fs
end

function extra.Press(button)
  local slot = button.uuiSlot
  if not slot then return end
  local _, spell = CallGlobal("CursorHasSpell")
  local _, item = CallGlobal("CursorHasItem")
  if spell or item then
    CallGlobal("PlaceAction", slot)
  else
    -- Looked up at press time: actionpress.lua wraps the global.
    CallGlobal("UseAction", slot)
  end
  extra.Refresh(true)
end

function extra.Build(i)
  local big = Global("ActionButton1")
  if not big then return nil end
  local _, parent = Call(big, "GetParent")
  local name = "UnrealUIMobileActionButton" .. i
  local button = CreateFrame("Button", name, parent or UIParent)
  button:SetWidth(68)
  button:SetHeight(68)
  Call(button, "RegisterForClicks", "LeftButtonUp")
  button:SetScript("OnClick", function() extra.Press(button) end)
  button:Hide()

  local count = Font(button, name .. "Count", 14)
  count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -8, 8)
  button.uuiCount = count
  button.uuiName = extra.NameLabel(button)
  local cd = Font(button, nil, 22)
  cd:SetPoint("CENTER", button, "CENTER", 0, 0)
  button.uuiCooldown = cd

  local round = M.roundButtons
  if round then
    round.index[name] = i
    if round.burst then round.burst.Install(name) end
  end
  extra.buttons[i] = button
  return button
end

-- Strata of ActionButton8, the nearest native slot, one level above every
-- native button that can sit on this spot: hudarc.lua places the client's
-- ActionButton9-10 (and their bonus twins) here for the held pages, and an
-- invisible one on top would take the tap and fire another slot.
extra.under = { "ActionButton8", "BonusActionButton8", "ActionButton", "BonusActionButton" }

function extra.Layer(button, i)
  local ref = Global("ActionButton8") or Global("ActionButton1")
  local _, strata = Call(ref, "GetFrameStrata")
  local top
  local _, name
  for _, name in ipairs(extra.under) do
    if not string.find(name, "%d$") then name = name .. i end
    local _, lv = Call(Global(name), "GetFrameLevel")
    lv = tonumber(lv)
    if lv and (not top or lv > top) then top = lv end
  end
  local _, own = Call(button, "GetFrameStrata")
  local _, ownLevel = Call(button, "GetFrameLevel")
  if strata and own ~= strata then Call(button, "SetFrameStrata", strata) end
  if top and tonumber(ownLevel) ~= top + 1 then Call(button, "SetFrameLevel", top + 1) end
end

-- The HUD is up: ActionButton1, or in a stance BonusActionButton1.
function extra.HudVisible()
  local _, visible = Call(Global("ActionButton1"), "IsVisible")
  if visible then return true end
  _, visible = Call(Global("BonusActionButton1"), "IsVisible")
  return visible and true or false
end

function extra.Cooldown(button)
  local text = ""
  local _, start, duration, enable
  -- hudcooldown.lua draws the number on every HUD button, these included
  -- (and lets the user turn it off); this one only without it.
  if not M.hudCooldown then
    _, start, duration, enable = CallGlobal("GetActionCooldown", button.uuiSlot)
  end
  start, duration = tonumber(start), tonumber(duration)
  -- The 1.5 s global cooldown is not shown.
  if start and duration and duration > 1.5 and enable ~= 0 then
    local left = start + duration - GetTime()
    if left > 0 then
      if left >= 60 then
        text = math.ceil(left / 60) .. "m"
      else
        text = tostring(math.ceil(left))
      end
    end
  end
  if button.uuiCdText ~= text then
    button.uuiCdText = text
    button.uuiCooldown:SetText(text)
  end
end

-- The button's texts: a consumable's count and a macro's name.
function extra.CountText(button)
  local text = ""
  local slot = button.uuiSlot
  local _, consumable = CallGlobal("IsConsumableAction", slot)
  if consumable then
    local _, n = CallGlobal("GetActionCount", slot)
    text = tostring(tonumber(n) or 0)
  end
  button.uuiCount:SetText(text)
  if button.uuiName then
    local _, macro = CallGlobal("GetActionText", slot)
    if UnrealUI.IsFeedMacroSlot(slot) then macro = nil end
    button.uuiName:SetText(macro or "")
  end
end

-- `force` redraws the icon; otherwise only a changed slot or icon, or a
-- button shown again, does. Shown state is enforced on every call.
function extra.Refresh(force)
  local page = M.hudArc and M.hudArc.Page() or 1
  local show = page <= 1 and extra.HudVisible()
    and not (M.gamepadBar and M.gamepadBar.active)
  local round = M.roundButtons
  local _, i
  for _, i in ipairs(extra.slots) do
    local button = extra.buttons[i]
    local new = false
    if not button and show then
      button = extra.Build(i)
      new = button and true or false
    end
    if button then
      if show then
        local slot = extra.Slot(i)
        local _, path = CallGlobal("GetActionTexture", slot)
        local back = not button:IsShown()
        extra.Layer(button, i)
        if force or new or back or slot ~= button.uuiSlot or path ~= button.uuiPath then
          button.uuiSlot, button.uuiPath = slot, path
          if back then button:Show() end
          if round then round.Refresh(button) end
          extra.CountText(button)
        elseif round then
          round.RefreshUsable(button)
        end
        -- A new or re-shown button goes onto the arc at once, alone: the
        -- whole layout on every return to page 1 was a needless pass.
        if back and M.hudArc then
          if M.hudArc.PlaceSlot then M.hudArc.PlaceSlot(button, i) else M.hudArc.Apply() end
        end
        extra.Cooldown(button)
      elseif button:IsShown() then
        button:Hide()
      end
    end
  end
end

local driver = CreateFrame("Frame", nil, UIParent)
local elapsed = 0
local lastTick
local dirty = true

local events = { "PLAYER_ENTERING_WORLD", "ACTIONBAR_SLOT_CHANGED",
  "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR", "BAG_UPDATE",
  "UPDATE_SHAPESHIFT_FORMS", "UPDATE_MACROS" }
local _, ev
for _, ev in ipairs(events) do
  pcall(driver.RegisterEvent, driver, ev)
end
driver:SetScript("OnEvent", function() dirty = true end)
driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if lastTick then elapsed = elapsed + (now - lastTick) end
  lastTick = now
  if elapsed < extra.period then return end
  elapsed = 0
  if not Global("ActionButton1") then return end
  local force = dirty
  dirty = false
  extra.Refresh(force)
  -- While the pad bar is up the arc sits off screen; a page it turns (LT + RT)
  -- needs no new placement (client moves are caught by hudarc.lua's hooks,
  -- and the bar places the arc again when touch comes back). Asked for, not
  -- run here: a page change already asks hudarc.lua for its next-frame pass,
  -- and the two requests make one pass instead of two.
  if force and M.hudArc and not (M.gamepadBar and M.gamepadBar.active) then
    if M.hudArc.Request then M.hudArc.Request() else M.hudArc.Apply() end
  end
end)
