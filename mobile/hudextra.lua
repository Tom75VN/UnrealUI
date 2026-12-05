-- unrealUI :: mobile/hudextra.lua
--
-- Mobile client: slots 9 and 10 of bar page 1. The client shows its extra
-- buttons (hotkeys 9 and 0) only while page 2-4 is held, so page 1 had 8
-- slots (user request 2026-12-04). Two addon buttons take those places on
-- the arc (hudarc.lua places them) while page 1 is shown, rounded by
-- roundbuttons.lua. A tap runs UseAction on the slot, or drops a spell or
-- item held on the cursor into it. In a stance they follow the bonus bar,
-- like BonusActionButton1-8.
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
  if not object or type(object[method]) ~= "function" then return false end
  local ok, r1, r2, r3 = pcall(object[method], object, a, b, c)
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

-- Action slot of HUD position `i` on page 1, or of the bonus bar in a
-- stance (stock ActionButton_GetPagedID for bonus buttons).
function extra.Slot(i)
  local _, bonus = Call(Global("BonusActionBarFrame"), "IsShown")
  if bonus then
    local _, offset = CallGlobal("GetBonusBarOffset")
    offset = tonumber(offset)
    if offset and offset > 0 then
      local pages = tonumber(NUM_ACTIONBAR_PAGES) or 6
      local per = tonumber(NUM_ACTIONBUTTONS) or 12
      return (pages + offset - 1) * per + i
    end
  end
  return i
end

-- GameFontHighlight is the template seen working here (petbar.lua).
local function Font(button, name, size)
  local fs = button:CreateFontString(name, "OVERLAY", "GameFontHighlight")
  local ok, path = Call(fs, "GetFont")
  if ok and path then Call(fs, "SetFont", path, size, "OUTLINE") end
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

-- Strata and level of ActionButton8, the nearest native slot.
function extra.Layer(button)
  local ref = Global("ActionButton8") or Global("ActionButton1")
  local _, strata = Call(ref, "GetFrameStrata")
  local _, level = Call(ref, "GetFrameLevel")
  local _, own = Call(button, "GetFrameStrata")
  local _, ownLevel = Call(button, "GetFrameLevel")
  if strata and own ~= strata then Call(button, "SetFrameStrata", strata) end
  level = tonumber(level)
  if level and ownLevel ~= level then Call(button, "SetFrameLevel", level) end
end

function extra.Cooldown(button)
  local text = ""
  local _, start, duration, enable = CallGlobal("GetActionCooldown", button.uuiSlot)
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

function extra.CountText(button)
  local text = ""
  local slot = button.uuiSlot
  local _, consumable = CallGlobal("IsConsumableAction", slot)
  if consumable then
    local _, n = CallGlobal("GetActionCount", slot)
    text = tostring(tonumber(n) or 0)
  end
  button.uuiCount:SetText(text)
end

-- `force` redraws the icon; otherwise only a changed slot or icon does.
function extra.Refresh(force)
  local big = Global("ActionButton1")
  local _, visible = Call(big, "IsVisible")
  local page = M.hudArc and M.hudArc.Page() or 1
  local show = visible and page <= 1
    and not (M.gamepadBar and M.gamepadBar.active)
  local round = M.roundButtons
  local built = false
  local _, i
  for _, i in ipairs(extra.slots) do
    local button = extra.buttons[i]
    local new = false
    if not button and show then
      button = extra.Build(i)
      new = button and true or false
      built = built or new
    end
    if button then
      if show then
        local slot = extra.Slot(i)
        local _, path = CallGlobal("GetActionTexture", slot)
        if force or new or slot ~= button.uuiSlot or path ~= button.uuiPath then
          button.uuiSlot, button.uuiPath = slot, path
          extra.Layer(button)
          if not button:IsShown() then button:Show() end
          if round then round.Refresh(button) end
          extra.CountText(button)
        elseif round then
          round.RefreshUsable(button)
        end
        extra.Cooldown(button)
      elseif button:IsShown() then
        button:Hide()
      end
    end
  end
  -- A new button goes onto the arc at once (hudarc.lua).
  if built and M.hudArc then M.hudArc.Apply() end
end

local driver = CreateFrame("Frame", nil, UIParent)
local elapsed = 0
local lastTick
local dirty = true

local events = { "PLAYER_ENTERING_WORLD", "ACTIONBAR_SLOT_CHANGED",
  "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR", "BAG_UPDATE",
  "UPDATE_SHAPESHIFT_FORMS" }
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
  -- and the bar places the arc again when touch comes back).
  if force and M.hudArc and not (M.gamepadBar and M.gamepadBar.active) then
    M.hudArc.Apply()
  end
end)
