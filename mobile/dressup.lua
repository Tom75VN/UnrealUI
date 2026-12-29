-- unrealUI :: mobile/dressup.lua
--
-- Mobile client: the item panel's "Try on" (bagsdetail.lua), the touch stand-in
-- for the desktop Ctrl-click: the character in 3D wearing the tapped bag, bank
-- or merchant item, in the Character window's race scene. A finger dragged across it
-- turns it. The client's window of a tapped chat link (ItemRefTooltip) gets a
-- "Try on" button of its own, for gear, that opens the same preview.
--
-- A DressUpModel (documented, not runtime-verified here): SetUnit("player"),
-- then TryOn(item id). Its framing is the Character window's measured
-- PlayerModel one (character.lua SPEC): the render is fitted to the frame's
-- width, `render` x that width tall, centred, and drawn past the frame.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local bw = M.bags
if not bw then return end

local DV = {
  name = "UnrealUIMobileDressUp",
  -- Design units of the bag window (bw.k).
  width = 660, pad = 24, header = 88,
  shade = 0.72, level = 200, -- the least level (DV.Open)
  -- The race scene is square, its pedestal `feet` of its side down; the
  -- character's height as a share of that side (character.lua's proportions).
  feet = 0.87, share = 0.66,
  render = 0.71, aspect = 0.58, modelScale = 3.4,
  -- Radians per unscaled pixel dragged; a cursor move after `gap` seconds
  -- starts a new touch (character.lua).
  speed = 0.01, gap = 0.2,
  rotation = 0,
}
M.dressUp = DV

-- The slots a preview can show: no neck, ring, trinket, bag or ammo.
DV.slots = {
  INVTYPE_HEAD = true, INVTYPE_SHOULDER = true, INVTYPE_BODY = true,
  INVTYPE_CHEST = true, INVTYPE_ROBE = true, INVTYPE_WAIST = true,
  INVTYPE_LEGS = true, INVTYPE_FEET = true, INVTYPE_WRIST = true,
  INVTYPE_HAND = true, INVTYPE_CLOAK = true, INVTYPE_TABARD = true,
  INVTYPE_WEAPON = true, INVTYPE_2HWEAPON = true,
  INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true,
  INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true, INVTYPE_RANGED = true,
  INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true,
}

-- The item id of a link the preview can show, or nil.
function DV.ItemId(link)
  local _, _, id = string.find(link or "", "item:(%d+)")
  id = tonumber(id)
  if not id then return nil end
  local ok, _, _, _, _, _, _, _, equipLoc = pcall(GetItemInfo, id)
  return ok and equipLoc and DV.slots[equipLoc] and id or nil
end

-- A link's own name, else the client's for the item.
function DV.Name(link, id)
  local name = bw.ItemName(link)
  if name then return name end
  local ok, known = pcall(GetItemInfo, id)
  return ok and known or nil
end

function DV.Turn(delta)
  DV.rotation = DV.rotation + delta
  local model = DV.model
  if model then pcall(model.SetRotation, model, DV.rotation) end
end

-- Mobile sends no drag events: the cursor, which follows the finger, is polled.
-- Not with the pad, whose cursor jumps from button to button.
function DV.OnUpdate()
  if M.scroll.PadDriven() then
    DV.cursorX, DV.lastX = nil, nil
    return
  end
  local x, y = M.scroll.Cursor()
  if not x or (x == DV.cursorX and y == DV.cursorY) then return end
  local now = GetTime()
  local first = DV.cursorX == nil
  local idle = now - (DV.movedAt or 0) > DV.gap
  DV.cursorX, DV.cursorY, DV.movedAt = x, y, now
  if first then return end
  if idle then
    DV.lastX = M.scroll.Over(DV.stage, x, y) and x or nil
    return
  end
  if not DV.lastX then return end
  DV.Turn((x - DV.lastX) / (DV.panel:GetEffectiveScale() or 1) * DV.speed)
  DV.lastX = x
end

function DV.Build()
  if DV.panel then return true end
  if not bw.built then bw.Build() end
  local k, pad = bw.k, DV.pad

  -- The bag window's own strata (TOOLTIP): a lower one leaves the preview
  -- under the Inventory. Its level is set again on every open.
  local veil = CreateFrame("Button", nil, UIParent)
  veil:SetFrameStrata(bw.STRATA)
  veil:SetFrameLevel(DV.level)
  veil:SetAllPoints(UIParent)
  veil:EnableMouse(true)
  veil:Hide()
  veil:SetScript("OnClick", function() DV.Hide() end)
  local dark = bw.Texture(veil, "ARTWORK", "Interface\\BUTTONS\\WHITE8X8")
  dark:SetVertexColor(0, 0, 0)
  dark:SetAlpha(DV.shade)
  dark:SetAllPoints(veil)

  local panel = CreateFrame("Frame", DV.name, UIParent)
  panel:Hide()
  panel:SetFrameStrata(bw.STRATA)
  panel:SetFrameLevel(DV.level + 2)
  panel:SetWidth(DV.width * k)
  panel:SetHeight(bw.height * k)
  panel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  panel:EnableMouse(true)
  bw.Frame(panel, bw.smallUnit)

  DV.title = bw.Text(panel, 26, bw.light)
  DV.title:SetPoint("LEFT", panel, "TOPLEFT", pad * k, -46 * k)
  DV.closeButton = bw.CloseButton(panel, 42, function() DV.Hide() end, 22)

  local stageHeight = bw.height - DV.header - pad
  local stage = CreateFrame("Frame", nil, panel)
  stage:SetPoint("TOPLEFT", panel, "TOPLEFT", pad * k, -DV.header * k)
  stage:SetWidth((DV.width - pad * 2) * k)
  stage:SetHeight(stageHeight * k)

  local side = math.min(DV.width - pad * 2, stageHeight)
  local sceneTop = (stageHeight - side) / 2
  local scene = stage:CreateTexture(nil, "BACKGROUND")
  scene:SetPoint("TOP", stage, "TOP", 0, -sceneTop * k)
  scene:SetWidth(side * k)
  scene:SetHeight(side * k)

  local render = side * DV.share
  local width = render / DV.render
  local holder = CreateFrame("Frame", nil, stage)
  -- Centred so the render's feet stand on the pedestal.
  holder:SetPoint("CENTER", stage, "TOP", 0, -(sceneTop + side * DV.feet - render / 2) * k)
  holder:SetWidth(width * k)
  holder:SetHeight(width / DV.aspect * k)
  local ok, model = pcall(CreateFrame, "DressUpModel", DV.name .. "Model", holder)
  if not ok or not model then return false end
  model:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
  model:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0)

  panel.uuiPadModal = function() DV.Hide() end
  panel:SetScript("OnUpdate", DV.OnUpdate)
  -- Also reached by Escape and by the bag or bank closing.
  panel:SetScript("OnHide", function()
    veil:Hide()
    local done = DV.done
    DV.done = nil
    if done then done() end
  end)
  local special = M.G("UISpecialFrames")
  if type(special) == "table" then table.insert(special, DV.name) end

  DV.veil, DV.panel, DV.stage, DV.model = veil, panel, stage, model
  DV.scene, DV.holder = scene, holder
  DV.holderY = -(sceneTop + side * DV.feet - render / 2) * k
  return true
end

-- The player's race scene behind the character, and the Character window's
-- sideways nudge for races the client renders off centre. character.lua loads
-- after this file, so it is read on open.
function DV.PaintScene()
  local CH = M.character
  if not CH then return end
  local ok, _, token = pcall(UnitRace, "player")
  token = ok and token or ""
  local art = CH.RACE_ART[token]
  if art then
    DV.scene:SetTexture(CH.ART.raceBackground .. art)
    DV.scene:SetAlpha(CH.SCENE_ALPHA[token] or 1)
    DV.scene:Show()
  else
    DV.scene:Hide()
  end
  DV.holder:ClearAllPoints()
  DV.holder:SetPoint("CENTER", DV.stage, "TOP", (CH.MODEL_X[token] or 0) * bw.k, DV.holderY)
end

-- `color`: the item name's quality colour. `done` runs when the preview closes.
function DV.Open(link, color, done)
  local id = DV.ItemId(link)
  if not id then return false end
  if not DV.Build() then return false end
  local model = DV.model
  DV.done = done
  DV.rotation, DV.cursorX, DV.lastX = 0, nil, nil
  bw.Color(DV.title, color or bw.light)
  bw.FitText(DV.title, DV.Name(link, id) or "?", (DV.width - DV.pad * 2 - 60) * bw.k)
  DV.PaintScene()
  DV.veil:Show()
  DV.panel:Show()
  -- Every frame inside too, as the item panel does (bagsdetail.lua).
  if bw.detail then bw.detail.Restrata(DV.panel, 1) end
  -- Over whatever level the bag's slots and panels have reached.
  local level = math.max(DV.level, bw.TopLevel(bw.frame, 1) + 10)
  DV.veil:SetFrameLevel(level)
  bw.SetLevel(level + 2, DV.panel, DV.stage)
  -- Off with what the last preview put on.
  pcall(model.Dress, model)
  pcall(model.SetUnit, model, "player")
  pcall(model.SetModelScale, model, DV.modelScale)
  pcall(model.TryOn, model, id)
  DV.Turn(0)
  return true
end

function DV.Hide()
  if DV.panel then DV.panel:Hide() end
end

-- ---------------------------------------------------------------------------
-- "Try on" on a chat link's window
-- ---------------------------------------------------------------------------
-- The button is a child of ItemRefTooltip, outside its box: under it, else over
-- it, else beside it, whichever has room on screen. Sizes in design units.
local CL = { width = 240, height = 58, gap = 10, period = 0.2, last = 0 }
DV.chatLink = CL

CL.sides = {
  below = { "TOP", "BOTTOM", 0, -1 }, above = { "BOTTOM", "TOP", 0, 1 },
  right = { "LEFT", "RIGHT", 1, 0 }, left = { "RIGHT", "LEFT", -1, 0 },
}

function CL.Link()
  local ok, _, link = pcall(CL.getItem, CL.tip)
  return ok and link or nil
end

function CL.TryOn()
  local link = CL.Link()
  if link then DV.Open(link, bw.quality[M.ItemQuality(link) or 1]) end
end

-- The side with room, in the tooltip's own units.
function CL.Side()
  local tip = CL.tip
  local scale, base = tip:GetEffectiveScale(), UIParent:GetEffectiveScale()
  local left, right, top, bottom = tip:GetLeft(), tip:GetRight(), tip:GetTop(), tip:GetBottom()
  if not (scale and base and left and right and top and bottom) or scale <= 0 then return "below" end
  local tall, wide = (CL.height + CL.gap) * bw.k, (CL.width + CL.gap) * bw.k
  if bottom >= tall then return "below" end
  if top + tall <= UIParent:GetHeight() * base / scale then return "above" end
  if right + wide <= UIParent:GetWidth() * base / scale then return "right" end
  return "left"
end

function CL.Place()
  local side = CL.Side()
  if side == CL.side then return end
  CL.side = side
  local spec, gap = CL.sides[side], CL.gap * bw.k
  CL.button:ClearAllPoints()
  CL.button:SetPoint(spec[1], CL.tip, spec[2], spec[3] * gap, spec[4] * gap)
end

-- An item the client has not loaded yet has no slot: asked again until it has.
function CL.Update()
  local link = CL.Link()
  if link ~= CL.link or not CL.shown then
    CL.link = link
    local shown = link and DV.ItemId(link) and true or false
    if shown and not CL.button then
      if not bw.built then bw.Build() end
      CL.button = bw.Button(CL.tip, CL.width, CL.height, M.L("BAGS_DETAIL_TRY_ON"),
                            "Search", CL.TryOn)
    end
    if shown ~= CL.shown and CL.button then
      if shown then CL.button:Show() else CL.button:Hide() end
    end
    CL.shown = shown
  end
  if CL.shown then CL.Place() end
end

-- The watcher is a child too, so it runs only while the window is shown.
function CL.Watch()
  local tip = M.G("ItemRefTooltip")
  if not tip or not tip.GetItem then return end
  CL.tip, CL.getItem = tip, tip.GetItem
  local watcher = CreateFrame("Frame", nil, tip)
  watcher:SetScript("OnUpdate", function()
    local now = GetTime()
    if now - CL.last < CL.period then return end
    CL.last = now
    local ok, why = pcall(CL.Update)
    if not ok and not CL.failed then
      CL.failed = true
      M.Print("try on: " .. tostring(why))
    end
  end)
end
CL.Watch()
