-- unrealUI :: mobile/petbarmove.lua
--
-- Mobile Edit Mode for the pet buttons (mobile/petbar.lua): one anchor that
-- moves and scales them together, or Free mode, where each button and the pet
-- menu button has an anchor and a size of its own.
--
-- Left alone, the pet buttons stay on their arc around the movement stick and
-- the anchor follows them. In Edit Mode, or once placed, they keep that arc's
-- shape around the anchor; stances stay on the arc by themselves. The shape
-- reserves room for the second row, so opening it moves nothing.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local pet = M.petBar
if not pet then return end

local mv = {}
M.petMove = mv

mv.groupId = "mobilepet"
mv.slotId = "mobilepetslot"  -- .. key
mv.toggleKey = pet.count + 1 -- the pet menu button, after PetActionButton1-10
mv.placeholder = 4           -- buttons the anchor is sized for with no pet out
mv.factor, mv.slotFactor = 1, {}
mv.slots, mv.entries = {}, {}
mv.shape = { off = {}, w = 0, h = 0, size = 0 }

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Call(object, method, a)
  if not object or type(object[method]) ~= "function" then return false end
  local ok, r1 = pcall(object[method], object, a)
  if ok then return true, r1 end
  return false
end

local function Num(object, method)
  local ok, v = Call(object, method)
  v = ok and tonumber(v) or nil
  if v and v > 0 then return v end
  return nil
end

local function Locked()
  if type(InCombatLockdown) ~= "function" then return false end
  local ok, locked = pcall(InCombatLockdown)
  return ok and locked and true or false
end

local function Editing()
  local U = UnrealUI
  return U and U.IsUnlocked and U.IsUnlocked() and true or false
end

function mv.Config()
  local U = UnrealUI
  if not U or not U.db or type(U.ModuleConfig) ~= "function" then return nil end
  return U.ModuleConfig("mobilePetBar")
end

function mv.Free()
  local config = mv.Config()
  return config and config.free and true or false
end

-- Button width at 100%.
function mv.Base()
  local arc = M.hudArc
  return arc and arc.smallSize or pet.size
end

function mv.Action(i)
  return pet.bars[1].info(i) and true or false
end

function mv.HasPet()
  local i
  for i = 1, pet.count do
    if mv.Action(i) then return true end
  end
  return false
end

function mv.Button(key)
  if key == mv.toggleKey then return pet.toggle end
  return Global("PetActionButton" .. key)
end

-- Same order as the arc: first row, menu button, second row.
function mv.Keys()
  local keys, later = {}, {}
  local i
  for i = 1, pet.count do
    if mv.Action(i) then
      if pet.FirstRow(i) then table.insert(keys, i) else table.insert(later, i) end
    end
  end
  if pet.toggle and table.getn(keys) > 0 then table.insert(keys, mv.toggleKey) end
  for i = 1, table.getn(later) do table.insert(keys, later[i]) end
  return keys
end

-- Where the pet buttons alone sit on the stick's arc: each one's offset from
-- the middle of the box around them (shape.x, shape.y), UIParent units.
function mv.Shape(sx, sy, sw, outer)
  local keys = mv.Keys()
  local n = table.getn(keys)
  local rings, size = pet.Fit(n > 0 and n or mv.placeholder, sy, sw, outer,
    pet.ChatBottom())
  local points = {}
  local left, right, bottom, top
  local r, i
  for r = 1, table.getn(rings) do
    local ring = rings[r]
    for i = 1, ring.take do
      local angle = ring.start + (i - 1) * ring.step
      local x = sx + ring.radius * math.cos(angle)
      local y = sy + ring.radius * math.sin(angle)
      table.insert(points, { x, y })
      left = math.min(left or x, x)
      right = math.max(right or x, x)
      bottom = math.min(bottom or y, y)
      top = math.max(top or y, y)
    end
  end
  if not left then return nil end
  local shape = mv.shape
  shape.keys, shape.size = keys, size
  shape.x, shape.y = (left + right) / 2, (bottom + top) / 2
  shape.w, shape.h = right - left + size, top - bottom + size
  shape.off = {}
  for i = 1, n do
    if points[i] then
      shape.off[keys[i]] = { points[i][1] - shape.x, points[i][2] - shape.y }
    end
  end
  return shape
end

-- An anchor never placed rests on the arc's spot.
function mv.Rest(id, anchor, x, y)
  local U = UnrealUI
  local entry = mv.entries[id]
  if not entry or not entry.default or Editing() or U.GetPosition(id) then return end
  local default = entry.default
  if math.abs(default.x - x) < 0.5 and math.abs(default.y - y) < 0.5 then return end
  default.x, default.y = x, y
  U.ReapplyMoverPosition(anchor)
end

local function Anchor(name, width, height, x, y)
  local anchor = CreateFrame("Frame", name, UIParent)
  anchor:SetWidth(width)
  anchor:SetHeight(height)
  anchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
  return anchor
end

function mv.Add(id, anchor, label, x, y, visible, onScale, sizeBase)
  mv.entries[id] = UnrealUI.RegisterMover(id, anchor, {
    label = label,
    default = { point = "CENTER", relativePoint = "BOTTOMLEFT", x = x, y = y },
    visible = visible,
    -- Above the client's HUD, under the editor's panels (FULLSCREEN_DIALOG).
    inputStrata = "HIGH",
    scalable = true,
    sizeBase = sizeBase,
    onScale = onScale,
    resettable = true,
    resetScale = true,
    alignGroup = "mobilehud",
  })
  mv.RegisterPanel(id)
end

-- Registered once the profile is loaded and the stick has been measured.
function mv.Register(shape)
  if mv.group then return true end
  local U = UnrealUI
  if not mv.Config() or type(U.RegisterMover) ~= "function" then return false end
  mv.group = Anchor("UnrealUIMobilePetAnchor", shape.w, shape.h, shape.x, shape.y)
  mv.Add(mv.groupId, mv.group, M.L("HUD_PET_BAR"), shape.x, shape.y,
    function() return not mv.Free() and mv.HasPet() end,
    function(factor)
      mv.factor = factor
      pet.Request()
    end)
  local base = mv.Base()
  local i
  for i = 1, mv.toggleKey do
    local key = i
    local off = shape.off[key] or { 0, 0 }
    local x, y = shape.x + off[1], shape.y + off[2]
    local slot = Anchor("UnrealUIMobilePetSlotAnchor" .. key, base, base, x, y)
    mv.slots[key] = slot
    local label = key == mv.toggleKey and M.L("HUD_PET_TOGGLE")
      or string.format(M.L("HUD_PET_SLOT"), key)
    mv.Add(mv.slotId .. key, slot, label, x, y,
      function()
        if not mv.Free() then return false end
        if key == mv.toggleKey then return pet.toggle and mv.HasPet() and true or false end
        return mv.Action(key)
      end,
      function(factor)
        mv.slotFactor[key] = factor
        pet.Request()
      end, base)
  end
  return true
end

-- Called by pet.Layout. True when the pet buttons are placed here, so the arc
-- leaves them out.
function mv.Layout(sx, sy, sw, outer, uiEff)
  local shape = mv.Shape(sx, sy, sw, outer)
  if not shape or not mv.Register(shape) then return false end
  local group = mv.group
  local width = Num(group, "GetWidth")
  if not width or math.abs(width - shape.w) > 0.5
    or math.abs((Num(group, "GetHeight") or 0) - shape.h) > 0.5 then
    group:SetWidth(shape.w)
    group:SetHeight(shape.h)
  end
  mv.Rest(mv.groupId, group, shape.x, shape.y)

  local free = mv.Free()
  local detached = free or Editing() or UnrealUI.GetPosition(mv.groupId)
  local arc = M.hudArc
  local i
  for i = 1, table.getn(shape.keys) do
    local key = shape.keys[i]
    local off, slot, button = shape.off[key], mv.slots[key], mv.Button(key)
    if off then mv.Rest(mv.slotId .. key, slot, shape.x + off[1], shape.y + off[2]) end
    if detached and off and button then
      if free then
        if arc then arc.Layer(slot, button) end
        pet.Place(button, mv.Base() * (mv.slotFactor[key] or 1), 0, 0, uiEff, slot)
      else
        if arc then arc.Layer(group, button) end
        local f = mv.factor
        pet.Place(button, shape.size * f, off[1] * f, off[2] * f, uiEff, group)
      end
    end
  end
  return detached and true or false
end

-- Free mode turned on: a button never placed starts where it is drawn.
function mv.SeedSlots()
  local U = UnrealUI
  local shape = mv.shape
  local uiEff = Num(UIParent, "GetEffectiveScale")
  local groupEff = mv.group and Num(mv.group, "GetEffectiveScale")
  local left, _, bottom = U.MoverBounds(mv.groupId)
  if not uiEff or not groupEff or not left then return end
  local gf = groupEff / uiEff
  local cx, cy = left + shape.w * gf / 2, bottom + shape.h * gf / 2
  local percent = shape.size * gf / mv.Base() * 100
  local key, off
  for key, off in pairs(shape.off) do
    local id, slot = mv.slotId .. key, mv.slots[key]
    if slot and not U.GetPosition(id) then
      U.SetMoverScale(id, percent)
      local s = (Num(slot, "GetEffectiveScale") or uiEff) / uiEff
      U.SavePosition(id, "CENTER", "BOTTOMLEFT",
        (cx + off[1] * gf) / s, (cy + off[2] * gf) / s)
      U.ReapplyMoverPosition(slot)
    end
  end
end

function mv.SetFree(on)
  local config = mv.Config()
  if not config then return end
  if on then pcall(mv.SeedSlots) end
  config.free = on and true or false
  pet.Apply()
  -- The anchor the panel was open for has gone: the other mode's is selected.
  local U = UnrealUI
  if type(U.SelectMover) ~= "function" then return end
  local keys = mv.shape.keys
  U.SelectMover(config.free and mv.slotId .. (mv.panelKey or keys and keys[1] or 1)
    or mv.groupId)
end

function mv.BuildPanel(frame, contentTop, slotPanel)
  local U = UnrealUI
  local check = U.CreateCheckbox(frame, {
    name = slotPanel and "UnrealUIMobilePetSlotFreeMode" or "UnrealUIMobilePetFreeMode",
    text = M.L("HUD_FREE_MODE"),
    hint = M.L("HUD_PET_FREE_MODE_HINT"), card = true,
    value = mv.Free(),
    onChange = function(value) mv.SetFree(value) end,
  })
  check.SetPoint("TOPLEFT", frame, "TOPLEFT", U.MoverPanelPad(), contentTop)
  local widgets = { check }
  -- Last: the editor adds Size / Scale and Reset position under it.
  local heading = U.CreateSettingsLabel(frame, {})
  if heading then
    heading:SetText(M.L(slotPanel and "HUD_BUTTON_SETTINGS" or "HUD_BAR_SETTINGS"))
    table.insert(widgets, heading)
  end
  return widgets, function(id)
    check.SetValue(mv.Free())
    if slotPanel and type(id) == "string" then
      mv.panelKey = tonumber(string.sub(id, string.len(mv.slotId) + 1))
    end
  end
end

function mv.RegisterPanel(id)
  local U = UnrealUI
  if type(U.RegisterMoverPanel) ~= "function" then return end
  local slotPanel = id ~= mv.groupId
  local key = slotPanel and "slotPanel" or "panel"
  mv[key] = mv[key] or {
    name = slotPanel and "UnrealUIMobilePetSlotMoverSettings"
      or "UnrealUIMobilePetMoverSettings",
    width = 220 + U.MoverPanelPad() * 2,
    height = 70,
    build = function(frame, contentTop) return mv.BuildPanel(frame, contentTop, slotPanel) end,
    title = function() return M.L("HUD_PET_BAR") end,
  }
  U.RegisterMoverPanel(id, mv[key])
end

-- Free mode in Edit Mode: an anchor whose button the client keeps hidden (the
-- second row, until the menu button opens it) shows its icon, so it is not
-- placed blind. Drawn like the buttons (roundbuttons.lua).
mv.previews = {}
mv.previewPeriod = 0.2
mv.previewNext = 0

function mv.Preview(key)
  local round, slot = M.roundButtons, mv.slots[key]
  if not round or not slot then return end
  local st = mv.previews[key]

  local path
  if mv.editing and mv.Free() then
    local button = mv.Button(key)
    local _, visible = Call(button, "IsVisible")
    local _, alpha = Call(button, "GetAlpha")
    if not visible or (tonumber(alpha) or 1) < 0.01 then
      if key == mv.toggleKey then
        if pet.toggle and mv.HasPet() then path = pet.ToggleIcon() end
      else
        path = pet.bars[1].info(key)
      end
    end
  end
  if not path or path == "" then
    if st then st.art:Hide() end
    return
  end

  if not st then
    local art = CreateFrame("Frame", "UnrealUIMobilePetPreview" .. key, slot)
    art:SetAllPoints(slot)
    art:EnableMouse(false)
    st = { art = art, strips = {}, inDisc = {}, disc = round.stripDisc,
      view = round.ringView, plain = true }   -- not an action slot: no tint
    local n
    for n = 1, round.strips do
      st.strips[n] = art:CreateTexture(nil, "BACKGROUND")
    end
    st.ring = art:CreateTexture(nil, "ARTWORK")
    st.ring:SetTexture(round.ringPath)
    st.ring:SetPoint("CENTER", slot, "CENTER", 0, 0)
    mv.previews[key] = st
  end

  local _, strata = Call(slot, "GetFrameStrata")
  local _, level = Call(slot, "GetFrameLevel")
  if strata then Call(st.art, "SetFrameStrata", strata) end
  if tonumber(level) then Call(st.art, "SetFrameLevel", level) end
  st.art:Show()
  round.Layout(slot, st)
  if path ~= st.path then
    st.path = path
    local n
    for n = 1, round.strips do
      st.strips[n]:SetTexture(path)
      st.strips[n]:Show()
    end
  end
end

function mv.Previews()
  local key
  for key = 1, mv.toggleKey do mv.Preview(key) end
end

-- In Edit Mode a tap selects the anchor instead of casting (hudarc.lua).
mv.editing = false
local driver = CreateFrame("Frame", nil, UIParent)
driver:SetScript("OnUpdate", function()
  local editing = Editing()
  if editing and GetTime() >= mv.previewNext then
    mv.previewNext = GetTime() + mv.previewPeriod
    mv.Previews()
  end
  if editing == mv.editing or Locked() then return end
  mv.editing = editing
  local key
  for key = 1, mv.toggleKey do
    Call(mv.Button(key), "EnableMouse", not editing)
  end
  -- Drawn at once on entering, taken down on leaving.
  mv.Previews()
  pet.Request()
end)
