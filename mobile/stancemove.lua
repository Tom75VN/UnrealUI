-- unrealUI :: mobile/stancemove.lua
--
-- Mobile Edit Mode for the stance buttons (mobile/petbar.lua): one anchor that
-- moves and scales the stance menu button and the stance buttons together.
--
-- Left alone, the stances stay on their arc around the movement stick (after
-- the pet buttons) and the anchor follows that spot. In Edit Mode, or once
-- placed, they keep the arc's shape around the anchor. Same approach as
-- petbarmove.lua, without a Free mode.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local pet = M.petBar
if not pet then return end

local mv = {}
M.stanceMove = mv

mv.id = "mobilestance"
mv.factor = 1
mv.shape = { off = {}, w = 0, h = 0, size = 0, count = 0 }
mv.items = {}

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

-- Where the stance buttons alone sit on the stick's arc: each one's offset
-- from the middle of the box around them (shape.x, shape.y), UIParent units.
function mv.Shape(sx, sy, sw, outer, count, boxCount)
  local rings, size = pet.Fit(count, sy, sw, outer, pet.ChatBottom())
  local points = {}
  local r, i
  for r = 1, table.getn(rings) do
    local ring = rings[r]
    for i = 1, ring.take do
      local angle = ring.start + (i - 1) * ring.step
      table.insert(points, { sx + ring.radius * math.cos(angle),
        sy + ring.radius * math.sin(angle) })
    end
  end
  -- The anchor wraps the first `boxCount` buttons only: the menu button, so it
  -- is no bigger than what shows. The stances open out from it.
  local left, right, bottom, top
  for i = 1, boxCount do
    local p = points[i]
    if p then
      left = math.min(left or p[1], p[1])
      right = math.max(right or p[1], p[1])
      bottom = math.min(bottom or p[2], p[2])
      top = math.max(top or p[2], p[2])
    end
  end
  if not left then return nil end
  local shape = mv.shape
  shape.size, shape.count = size, count
  shape.x, shape.y = (left + right) / 2, (bottom + top) / 2
  shape.w, shape.h = right - left + size, top - bottom + size
  shape.off = {}
  for i = 1, count do
    if points[i] then
      shape.off[i] = { points[i][1] - shape.x, points[i][2] - shape.y }
    end
  end
  return shape
end

-- An anchor never placed rests on the arc's spot.
function mv.Rest(anchor, x, y)
  local U = UnrealUI
  local entry = mv.entry
  if not entry or not entry.default or Editing() or U.GetPosition(mv.id) then return end
  local default = entry.default
  if math.abs(default.x - x) < 0.5 and math.abs(default.y - y) < 0.5 then return end
  default.x, default.y = x, y
  U.ReapplyMoverPosition(anchor)
end

function mv.Register(shape)
  if mv.group then return true end
  local U = UnrealUI
  if not U or not U.db or type(U.RegisterMover) ~= "function" then return false end
  local anchor = CreateFrame("Frame", "UnrealUIMobileStanceAnchor", UIParent)
  anchor:SetWidth(shape.w)
  anchor:SetHeight(shape.h)
  anchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", shape.x, shape.y)
  mv.group = anchor
  -- A hunter's anchor holds the aspect bar only, and is named for it.
  local aspects = M.aspectBar
  local hunter = aspects and aspects.IsHunter()
  mv.entry = U.RegisterMover(mv.id, anchor, {
    label = M.L(hunter and "HUD_ASPECT_BAR" or "HUD_STANCE_BAR"),
    default = { point = "CENTER", relativePoint = "BOTTOMLEFT", x = shape.x, y = shape.y },
    visible = function() return table.getn(mv.items) > 0 end,
    -- Above the client's HUD, under the editor's panels (FULLSCREEN_DIALOG).
    inputStrata = "HIGH",
    scalable = true,
    onScale = function(factor)
      mv.factor = factor
      pet.Request()
    end,
    resettable = true,
    resetScale = true,
    alignGroup = "mobilehud",
  })
  -- A hunter's aspect bar rides on this anchor; its option is in the panel.
  if hunter then
    aspects.RegisterPanel(mv.id)
  else
    mv.RegisterPanel()
  end
  return mv.entry and true or false
end

-- "Show stance bar" (user request 2026-12-09: a rogue may not want Stealth
-- on the HUD). Off: the stance buttons leave the HUD (pet.Layout zeroes
-- them); Edit Mode still shows the menu button, dimmed, so it can come back.
function mv.Config()
  local U = UnrealUI
  if not U or not U.db or type(U.ModuleConfig) ~= "function" then return nil end
  return U.ModuleConfig("mobileStanceBar", { enabled = true })
end

function mv.Enabled()
  local config = mv.Config()
  return not config or config.enabled ~= false
end

function mv.SetEnabled(on)
  local config = mv.Config()
  if not config then return end
  config.enabled = on and true or false
  pet.Request()
end

function mv.BuildPanel(frame, contentTop)
  local U = UnrealUI
  local check = U.CreateCheckbox(frame, {
    name = "UnrealUIMobileStanceBarEnabled",
    text = M.L("HUD_STANCE_ENABLE"),
    hint = M.L("HUD_STANCE_ENABLE_HINT"), card = true,
    value = mv.Enabled(),
    onChange = function(value) mv.SetEnabled(value) end,
  })
  check.SetPoint("TOPLEFT", frame, "TOPLEFT", U.MoverPanelPad(), contentTop)
  local widgets = { check }
  -- Last: the editor adds Scale and Reset position under it.
  local heading = U.CreateSettingsLabel(frame, {})
  if heading then
    heading:SetText(M.L("HUD_BAR_SETTINGS"))
    table.insert(widgets, heading)
  end
  return widgets, function() check.SetValue(mv.Enabled()) end
end

function mv.RegisterPanel()
  local U = UnrealUI
  if mv.panelDone or type(U.RegisterMoverPanel) ~= "function" then return end
  mv.panelDone = true
  U.RegisterMoverPanel(mv.id, {
    name = "UnrealUIMobileStanceMoverSettings",
    width = 220 + U.MoverPanelPad() * 2,
    height = 70,
    build = mv.BuildPanel,
    title = function() return M.L("HUD_STANCE_BAR") end,
  })
end

-- Called by pet.Layout with the shown stance buttons in arc order. True when
-- they are placed here, so the arc leaves them out.
function mv.Layout(sx, sy, sw, outer, uiEff, items)
  mv.items = items or {}
  local count = table.getn(mv.items)
  if count == 0 then return false end
  -- With a menu button, it alone is the anchor's size.
  local aspects = M.aspectBar
  local boxCount = (mv.items[1] == Global(pet.stanceToggleName)
    or (aspects and mv.items[1] == aspects.toggle)) and 1 or count
  local shape = mv.Shape(sx, sy, sw, outer, count, boxCount)
  if not shape or not mv.Register(shape) then return false end
  local group = mv.group
  local width = Num(group, "GetWidth")
  if not width or math.abs(width - shape.w) > 0.5
    or math.abs((Num(group, "GetHeight") or 0) - shape.h) > 0.5 then
    group:SetWidth(shape.w)
    group:SetHeight(shape.h)
  end
  mv.Rest(group, shape.x, shape.y)

  local detached = Editing() or UnrealUI.GetPosition(mv.id)
  if not detached then return false end
  local arc = M.hudArc
  local f = mv.factor
  local i
  for i = 1, count do
    local off, button = shape.off[i], mv.items[i]
    if off and button then
      if arc and arc.Layer then arc.Layer(group, button) end
      pet.Place(button, shape.size * f, off[1] * f, off[2] * f, uiEff, group)
    end
  end
  return true
end

-- In Edit Mode a tap selects the anchor instead of casting (petbarmove.lua).
mv.editing = false

function mv.EnableTaps(on)
  local i
  for i = 1, pet.count do
    Call(Global(pet.bars[2].prefix .. i), "EnableMouse", on)
  end
  Call(Global(pet.stanceToggleName), "EnableMouse", on)
end

local driver = CreateFrame("Frame", nil, UIParent)
driver:SetScript("OnUpdate", function()
  local editing = Editing()
  if editing == mv.editing or Locked() then return end
  mv.editing = editing
  mv.EnableTaps(not editing)
  pet.Request()
end)
