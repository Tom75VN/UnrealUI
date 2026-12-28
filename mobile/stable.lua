-- unrealUI :: mobile/stable.lua
--
-- Mobile client: the stable master's window (player request 2026-12-27: the
-- client's own one swaps pets by dragging, awkward on a phone). The merchant
-- window's header and footer; on the left the selected pet (model, loyalty,
-- food), on the right one large row per place with its action on it, so a swap
-- is one tap: "With you" (Stable), then the stable's places (Swap / Take, or
-- Buy with its price). A tap on a row shows that pet on the left.
--
-- The client's PetStableFrame stays shown, invisible and far off screen
-- (dialog.lua's method): hiding it may end the interaction. Closing here calls
-- ClosePetStables; PET_STABLE_CLOSED closes this window.
--
-- Stable calls are DOCUMENTED_NOT_RUNTIME_VERIFIED (documentation.json, Pet and
-- Cursor): ids are 0 for the current pet, 1+ for the places. A swap is the
-- client's own drag, done in one go: PickupStablePet(place), ClickStablePet(0).
-- The PET_STABLE_* event names are Vanilla's, undocumented here, so the list is
-- also polled, and the poll is what tells that an action went through.
--
-- "/uui stable" (core/commands.lua) opens it with made-up pets; nothing is sent.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local bw, mc, dlg = M.bags, M.merchant, M.dialog
if not bw or not mc or not dlg then return end

local st = { name = "UnrealUIMobileStable", rows = {}, info = {}, selected = 0 }
M.stableWindow = st

-- Reference units (bags.lua). `top`: under the header; `foot`: the footer.
st.width, st.cardWidth, st.gap = 1040, 400, 24
st.top, st.foot = 88, 78
st.headHeight, st.groupGap = 32, 16
st.rowHeight, st.rowGap = 120, 8
st.icon, st.buttonWidth, st.buttonHeight = 84, 160, 60
-- The card's texts, from its bottom.
st.textHeight, st.infoPitch, st.infoLines = 182, 26, 4
st.font = { head = 21, name = 23, sub = 19, button = 21, title = 28, foot = 20, note = 24 }
st.places = 2          -- when the client does not name its own number
st.maxPlaces = 4
st.poll = 0.2
st.patience = 4        -- seconds an action may take before it counts as refused
st.turn = 0.012        -- radians per screen pixel dragged
st.portrait = mc.ui .. "Mobile\\interact-stablemaster"

-- ---------------------------------------------------------------------------
-- Client reads
-- ---------------------------------------------------------------------------
function st.Read(name, a)
  local ok, value = M.CallGlobal(name, a)
  if ok then return value end
  return nil
end

function st.Filled(value)
  return type(value) == "string" and value ~= "" and value or nil
end

function st.PlaceCount()
  local count = tonumber(M.G("NUM_PET_STABLE_SLOTS")) or st.places
  count = math.max(count, tonumber(st.Read("GetNumStableSlots")) or 0, 1)
  return math.min(count, st.maxPlaces)
end

function st.Pet(id)
  local ok, icon, name, level, family, loyalty = M.CallGlobal("GetStablePetInfo", id)
  local pet
  if ok and st.Filled(name) then
    pet = { name = name, icon = icon, level = tonumber(level) or 0,
            family = st.Filled(family), loyalty = st.Filled(loyalty) }
  elseif id == 0 and st.Filled(st.Read("UnitName", "pet")) then
    pet = { name = st.Read("UnitName", "pet"), level = tonumber(st.Read("UnitLevel", "pet")) or 0 }
  end
  if not pet then return nil end
  if id == 0 then
    pet.icon = pet.icon or st.Read("GetPetIcon")
    pet.family = pet.family or st.Filled(st.Read("UnitCreatureFamily", "pet"))
    pet.loyalty = pet.loyalty or st.Filled(st.Read("GetPetLoyalty"))
    pet.happiness = tonumber(st.Read("GetPetHappiness"))
  end
  pet.food = st.Filled(st.Read("GetStablePetFoodTypes", id))
  return pet
end

function st.Hunter()
  local ok, _, class = M.CallGlobal("UnitClass", "player")
  return ok and class == "HUNTER"
end

-- What the window shows: pets by id, places bought, the next one's price.
function st.Snapshot()
  if st.test then return st.test end
  local list = { pets = {}, money = mc.Money(),
                 owned = tonumber(st.Read("GetNumStableSlots")) or 0,
                 cost = tonumber(st.Read("GetNextStableSlotCost")) or 0 }
  local id
  for id = 0, st.count do list.pets[id] = st.Pet(id) end
  return list
end

-- Everything drawn, as one text: a change with no event still redraws.
function st.Signature(list)
  local parts = { list.owned, list.cost, list.money }
  local id
  for id = 0, st.count do
    local pet = list.pets[id]
    table.insert(parts, pet and pet.name .. "/" .. pet.level .. "/" .. tostring(pet.icon) ..
      "/" .. tostring(pet.family) .. "/" .. tostring(pet.loyalty) .. "/" ..
      tostring(pet.food) .. "/" .. tostring(pet.happiness) or "-")
  end
  return table.concat(parts, "|")
end

-- The places alone: what an action is expected to change.
function st.Layout(list)
  local parts = { list.owned }
  local id
  for id = 0, st.count do
    local pet = list.pets[id]
    table.insert(parts, pet and pet.name .. "/" .. pet.level .. "/" .. tostring(pet.family) or "-")
  end
  return table.concat(parts, "|")
end

function st.FreePlace(list)
  local id
  for id = 1, math.min(list.owned, st.count) do
    if not list.pets[id] then return id end
  end
  return nil
end

-- ---------------------------------------------------------------------------
-- Actions. `st.pending` until the list changes (st.Settle) or patience ends.
-- ---------------------------------------------------------------------------
function st.Say(text, color)
  st.said, st.saidColor = text, color
  st.dirty = true
end

function st.Begin(done, refused)
  st.pending = { from = st.Layout(st.list), at = GetTime(), done = done, refused = refused }
  st.Say(nil)
end

function st.Take(id)
  local pet = st.list.pets[id]
  if st.pending or not pet then return end
  st.Begin(string.format(M.L("STABLE_NOW_WITH_YOU"), pet.name), M.L("STABLE_REFUSED"))
  if st.test then
    st.test.pets[0], st.test.pets[id] = pet, st.test.pets[0]
    return
  end
  M.CallGlobal("PickupStablePet", id)
  local ok, only = M.CallGlobal("ClickStablePet", 0)
  -- 1: nothing was on the cursor, so the click only selected. With no pet out,
  -- the direct call does the same.
  if ok and only and only ~= 0 and not st.list.pets[0] then
    M.CallGlobal("UnstablePet", id)
  end
end

function st.Put()
  local pet, place = st.list.pets[0], st.FreePlace(st.list)
  if st.pending or not pet or not place then return end
  st.Begin(string.format(M.L("STABLE_NOW_STABLED"), pet.name), M.L("STABLE_REFUSED"))
  if st.test then
    st.test.pets[place], st.test.pets[0] = pet, nil
    return
  end
  M.CallGlobal("StablePet")
end

function st.Buy()
  if st.pending then return end
  local cost = st.list.cost
  bw.Confirm("UNREALUI_MOBILE_STABLEPLACE",
             M.L("STABLE_BUY_CONFIRM") .. "\n" .. M.bankWindow.Price(cost), M.L("STABLE_BUY"),
             function()
               if not st.IsOpen() or st.pending or st.list.cost ~= cost then return end
               st.Begin(M.L("STABLE_BOUGHT"), M.L("STABLE_BUY_REFUSED"))
               if st.test then
                 st.test.owned, st.test.money = st.test.owned + 1, st.test.money - cost
               else
                 M.CallGlobal("BuyStableSlot")
               end
             end)
end

-- The outcome of the action under way, from the list just read.
function st.Settle(list)
  local pending = st.pending
  if not pending then return end
  if st.Layout(list) ~= pending.from then
    st.pending = nil
    st.selected = list.pets[0] and 0 or st.selected
    st.Say(pending.done, bw.gold)
  elseif GetTime() - pending.at > st.patience then
    st.pending = nil
    st.Say(pending.refused, mc.red)
  end
end

function st.Select(id)
  if not st.list.pets[id] or st.selected == id then return end
  st.selected = id
  st.dirty = true
end

-- ---------------------------------------------------------------------------
-- The selected pet's model
-- ---------------------------------------------------------------------------
function st.TurnModel()
  if type(st.model.SetRotation) == "function" then
    pcall(st.model.SetRotation, st.model, st.rotation)
  elseif type(st.model.SetFacing) == "function" then
    pcall(st.model.SetFacing, st.model, st.rotation)
  end
end

function st.DrawModel()
  if not st.model then return end
  if st.test then
    pcall(st.model.SetUnit, st.model, "player")
  else
    M.CallGlobal("SetPetStablePaperdoll", st.model)
  end
  st.TurnModel()
end

-- Loaded only when another pet is to be shown. The client draws a stabled pet
-- once its creature is known: asked again on its event, and once by itself.
function st.LoadModel(pet)
  local key = pet and st.selected .. "/" .. pet.name .. "/" .. tostring(pet.family) or nil
  if key == st.modelKey then return end
  st.modelKey, st.modelAgain, st.modelTries = key, nil, 0
  if not st.model then return end
  if type(st.model.ClearModel) == "function" then pcall(st.model.ClearModel, st.model) end
  if not key then return end
  st.rotation = 0
  -- With nothing on the cursor this only selects, which is what the model reads.
  if not st.test then M.CallGlobal("ClickStablePet", st.selected) end
  st.DrawModel()
  if st.selected > 0 then st.modelAgain = GetTime() + 0.6 end
end

function st.ModelReady()
  if not st.modelKey or st.modelTries >= 3 then return end
  st.modelTries = st.modelTries + 1
  st.modelAgain = nil
  st.DrawModel()
end

-- ---------------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------------
-- A row's button: gold for the action a player came for.
function st.NewButton(row, onClick)
  local k = bw.k
  local b = bw.Button(row, st.buttonWidth, st.buttonHeight, "", nil, onClick, st.font.button)
  b:SetPoint("RIGHT", row, "RIGHT", -16 * k, 0)
  b:SetFrameLevel(row:GetFrameLevel() + 3)
  function b.Paint()
    local lit = b.on and (b.gold or b.down) and true or false
    mc.Label(b.label, lit, b.on and bw.light or bw.off)
    bw.SetSlices(b.face, lit and "Button_Gold" or "Button_Dark")
  end
  return b
end

function st.NewRow(id, y)
  local k = bw.k
  local row = CreateFrame("Button", nil, st.body)
  row:SetFrameLevel(st.body:GetFrameLevel() + 2)
  row:SetWidth(st.listWidth * k)
  row:SetHeight(st.rowTall * k)
  row:SetPoint("TOPLEFT", st.frame, "TOPLEFT", st.listX * k, -y * k)
  row:EnableMouse(true)
  row.face = bw.Slices(row, "BACKGROUND", "Row_Normal", st.rowTall)
  local slot = bw.Texture(row, "BORDER", bw.art .. "ItemSlot", st.icon)
  slot:SetPoint("LEFT", row, "LEFT", 16 * k, 0)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetPoint("TOPLEFT", slot, "TOPLEFT", 5 * k, -5 * k)
  row.icon:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -5 * k, 5 * k)
  row.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  local x = 16 + st.icon + 16
  row.textX = x
  row.room = st.listWidth - x - st.buttonWidth - 16 - 12
  row.name = bw.Text(row, st.font.name, bw.light)
  row.name:SetPoint("LEFT", row, "LEFT", x * k, 16 * k)
  row.sub = bw.Text(row, st.font.sub, bw.dim)
  row.sub:SetPoint("LEFT", row, "LEFT", x * k, -16 * k)
  row.coins = bw.Money(row, st.font.sub)
  row.button = st.NewButton(row, function() if row.run then row.run() end end)
  row.button.onOff = function() if row.why then st.Say(row.why, mc.red) end end
  row:SetScript("OnClick", function() st.Select(id) end)
  st.rows[id] = row
end

-- `spec`: name, sub, color, icon, price, button, run, gold, off, why.
function st.PaintRow(row, spec, selected)
  local k = bw.k
  if spec.icon then
    row.icon:SetTexture(spec.icon)
    row.icon:Show()
  else
    row.icon:Hide()
  end
  bw.SetSlices(row.face, selected and "Row_Selected" or "Row_Normal")
  local room = (spec.button and row.room or st.listWidth - row.textX - 16) * k
  bw.FitText(row.name, spec.name, room)
  bw.Color(row.name, spec.color or bw.light)
  bw.FitText(row.sub, spec.sub or "", room)
  if spec.price then
    row.coins.Set(spec.price, "LEFT", row, "LEFT", row.textX * k, -16 * k, true)
    local n
    for n = 1, 3 do bw.Color(row.coins.parts[n].text, spec.off and mc.red or bw.light) end
  else
    row.coins.Hide()
  end
  row.run, row.why = spec.run, spec.why
  local b = row.button
  if not spec.button then
    b:Hide()
    return
  end
  b.gold = spec.gold
  b.on = not spec.off and not st.pending
  b.SetText(spec.button)
  b.Paint()
  b:Show()
end

function st.PetLine(pet)
  local line = string.format(M.L("STABLE_LEVEL"), pet.level)
  if pet.family then line = line .. "  " .. pet.family end
  return line
end

function st.RowSpec(list, id)
  local pet, out = list.pets[id], list.pets[0]
  if pet then
    local spec = { name = pet.name, sub = st.PetLine(pet),
                   icon = pet.icon or "Interface\\Icons\\INV_Misc_QuestionMark" }
    if id == 0 then
      spec.button, spec.run = M.L("STABLE_PUT"), st.Put
      if not st.FreePlace(list) then spec.off, spec.why = true, M.L("STABLE_FULL") end
    else
      spec.button, spec.gold = M.L(out and "STABLE_SWAP" or "STABLE_TAKE"), true
      spec.run = function() st.Take(id) end
    end
    return spec
  end
  if id == 0 then
    return { name = M.L("STABLE_NO_PET"), sub = M.L("STABLE_NO_PET_HINT"), color = bw.dim }
  end
  if id <= list.owned then
    return { name = M.L("STABLE_EMPTY"), sub = out and M.L("STABLE_EMPTY_HINT"), color = bw.dim }
  end
  if id > list.owned + 1 or list.cost <= 0 then
    return { name = M.L("STABLE_LOCKED"), color = bw.off,
             sub = id > list.owned + 1 and M.L("STABLE_LOCKED_HINT") or nil }
  end
  local poor = list.cost > list.money
  return { name = M.L("STABLE_LOCKED"), color = bw.dim, price = list.cost,
           button = M.L("STABLE_BUY"), run = st.Buy, off = poor,
           why = poor and M.L("MERCHANT_NO_MONEY") or nil }
end

-- The happiness word and colour of the Character window's Pet page.
function st.Happiness(pet)
  local page = M.character and M.character.PAGES and M.character.PAGES.pet
  if not pet.happiness or not page or not page.HAPPINESS_CELL[pet.happiness] then return nil end
  return page.HappinessName(pet.happiness), page.HappinessColor(pet.happiness)
end

function st.PaintCard(pet)
  local k = bw.k
  local room = (st.cardWidth - 32) * k
  bw.FitText(st.petName, pet and pet.name or "", room)
  bw.FitText(st.petLine, pet and st.PetLine(pet) or "", room)
  local lines, colors = {}, {}
  local function Add(text, color)
    if not text then return end
    local cut = st.native:Wrap(text, st.cardWidth - 32, st.font.sub)
    local n
    for n = 1, table.getn(cut) do
      if table.getn(lines) < st.infoLines then
        table.insert(lines, cut[n])
        table.insert(colors, color)
      end
    end
  end
  if pet then
    Add(st.Happiness(pet))
    Add(pet.loyalty, bw.light)
    Add(pet.food and string.format(M.L("STABLE_EATS"), pet.food), bw.dim)
  end
  dlg.Lines(st.card, st.info, lines, st.font.sub, st.cardWidth / 2,
            st.tall - st.textHeight + 72, st.infoPitch, bw.light, true)
  local n
  for n = 1, table.getn(lines) do bw.Color(st.info[n], colors[n] or bw.light) end
  st.LoadModel(pet)
end

function st.PaintFoot(list)
  local k = bw.k
  st.money.Set(list.money, "LEFT", st.frame, "BOTTOMLEFT",
               42 * k + bw.TextWidth(st.moneyLabel), 32 * k, true)
  local text, color = st.said, st.saidColor
  if not st.hunter then
    text = ""
  elseif st.pending then
    text, color = M.L("STABLE_WAIT"), bw.dim
  elseif not text then
    color = bw.dim
    text = ""
    if list.pets[0] and list.owned > 0 and not st.FreePlace(list) then
      text = M.L("STABLE_FULL")
    elseif list.pets[0] and (list.pets[1] or list.pets[2]) then
      text = M.L("STABLE_TIP_SWAP")
    end
  end
  bw.FitText(st.message, text, (st.width - 360) * k)
  bw.Color(st.message, color or bw.dim)
end

function st.Refresh(list)
  st.dirty = false
  st.list = list
  st.PaintFoot(list)
  if not st.hunter then
    st.body:Hide()
    st.note:Show()
    return
  end
  st.note:Hide()
  st.body:Show()
  if not list.pets[st.selected] then
    st.selected = 0
    local id
    for id = st.count, 0, -1 do
      if list.pets[id] then st.selected = id end
    end
  end
  local stabled, id = 0
  for id = 0, st.count do
    if id > 0 and list.pets[id] then stabled = stabled + 1 end
    st.PaintRow(st.rows[id], st.RowSpec(list, id), list.pets[id] and id == st.selected)
  end
  st.stableHead:SetText(M.L("STABLE_IN_STABLE") .. "  " .. stabled .. " / " .. list.owned)
  st.PaintCard(list.pets[st.selected])
end

-- Reads the list and redraws only what changed.
function st.Step()
  local list = st.Snapshot()
  st.Settle(list)
  local signature = st.Signature(list)
  if st.dirty or signature ~= st.signature then
    st.signature = signature
    st.Refresh(list)
  end
  if st.modelAgain and GetTime() >= st.modelAgain then st.ModelReady() end
end

-- ---------------------------------------------------------------------------
-- Building
-- ---------------------------------------------------------------------------
function st.BuildCard()
  local k = bw.k
  local card = CreateFrame("Frame", nil, st.body)
  st.card = card
  card:SetFrameLevel(st.body:GetFrameLevel() + 1)
  card:SetWidth(st.cardWidth * k)
  card:SetHeight(st.tall * k)
  card:SetPoint("TOPLEFT", st.frame, "TOPLEFT", bw.side * k, -st.top * k)
  bw.NineSlice(card, "BACKGROUND", "BoxFrame", 14)

  -- Inset: a model draws a little past its frame.
  local modelHeight = st.tall - st.textHeight - 16
  local ok, model = pcall(CreateFrame, "PlayerModel", st.name .. "Model", card)
  if ok and model then
    st.model = model
    model:SetFrameLevel(card:GetFrameLevel() + 1)
    model:SetWidth((st.cardWidth - 48) * k)
    model:SetHeight(modelHeight * k)
    model:SetPoint("TOP", card, "TOP", 0, -12 * k)
  end
  -- Turned by dragging it: the press and the lift both reach the pressed
  -- frame, and the cursor follows the finger (mobile-client.md, Touch input).
  local turn = CreateFrame("Frame", nil, card)
  st.turnArea = turn
  turn.uuiPadSkip = true
  turn:SetFrameLevel(card:GetFrameLevel() + 3)
  turn:SetPoint("TOPLEFT", card, "TOPLEFT", 8 * k, -8 * k)
  turn:SetPoint("BOTTOMRIGHT", card, "TOPRIGHT", -8 * k, -(modelHeight + 12) * k)
  turn:EnableMouse(true)
  turn:SetScript("OnMouseDown", function() st.turnFrom = GetCursorPosition() end)
  turn:SetScript("OnMouseUp", function() st.turnFrom = nil end)
  turn:SetScript("OnHide", function() st.turnFrom = nil end)

  -- Texts above the model.
  local over = CreateFrame("Frame", nil, card)
  over:SetAllPoints(card)
  over:SetFrameLevel(card:GetFrameLevel() + 4)
  local textTop = st.tall - st.textHeight
  st.petName = bw.Text(over, st.font.title, bw.gold, "CENTER")
  st.petName:SetPoint("CENTER", card, "TOP", 0, -(textTop + 20) * k)
  st.petLine = bw.Text(over, st.font.sub, bw.dim, "CENTER")
  st.petLine:SetPoint("CENTER", card, "TOP", 0, -(textTop + 50) * k)
end

function st.Head(text, y)
  local head = bw.Text(st.body, st.font.head, bw.gold)
  head:SetPoint("LEFT", st.frame, "TOPLEFT", (st.listX + 4) * bw.k,
                -(y + st.headHeight / 2 - 4) * bw.k)
  head:SetText(text)
  return head
end

function st.Build()
  if not bw.built then bw.Build() end
  local k = bw.k
  -- Rows as tall as wanted, less when the client has more places than two.
  st.count = st.PlaceCount()
  local fixed = st.headHeight * 2 + st.groupGap + (st.count - 1) * st.rowGap
  local most = bw.normal.height - st.top - st.foot - fixed
  st.rowTall = math.min(st.rowHeight, math.floor(most / (st.count + 1)))
  st.tall = fixed + (st.count + 1) * st.rowTall
  st.height = st.top + st.tall + st.foot
  st.listX = bw.side + st.cardWidth + st.gap
  st.listWidth = st.width - st.listX - bw.side

  local frame = CreateFrame("Frame", st.name, UIParent)
  st.frame = frame
  st.native.frame = frame -- P:Wrap measures on it
  frame:Hide()
  frame:SetFrameStrata("HIGH")
  frame:SetFrameLevel(20)
  frame:SetWidth(st.width * k)
  frame:SetHeight(st.height * k)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  frame:EnableMouse(true)
  bw.Frame(frame, bw.unit)

  st.head, st.title, st.subtitle = mc.Head(frame)
  st.subtitle:SetText(M.L("STABLE_TITLE"))
  bw.CloseButton(frame, 62, function() st.Close() end, 10)

  st.body = CreateFrame("Frame", nil, frame)
  st.body:SetAllPoints(frame)
  st.body:SetFrameLevel(frame:GetFrameLevel() + 2)
  st.BuildCard()
  local y = st.top
  st.Head(M.L("STABLE_WITH_YOU"), y)
  st.NewRow(0, y + st.headHeight)
  y = y + st.headHeight + st.rowTall + st.groupGap
  st.stableHead = st.Head(M.L("STABLE_IN_STABLE"), y)
  local id
  for id = 1, st.count do
    st.NewRow(id, y + st.headHeight + (id - 1) * (st.rowTall + st.rowGap))
  end

  st.note = bw.Text(frame, st.font.note, bw.dim, "CENTER")
  st.note:SetPoint("CENTER", frame, "CENTER", 0, 0)
  st.note:SetText(M.L("STABLE_HUNTERS"))
  st.note:Hide()

  bw.Rule(frame, st.foot - 12, true)
  st.moneyLabel = bw.Text(frame, st.font.foot, bw.dim)
  st.moneyLabel:SetPoint("LEFT", frame, "BOTTOMLEFT", 30 * k, 32 * k)
  st.moneyLabel:SetText(M.L("MERCHANT_YOUR_MONEY"))
  st.money = bw.Money(frame, st.font.foot)
  st.message = bw.Text(frame, st.font.foot, bw.dim, "RIGHT")
  st.message:SetPoint("RIGHT", frame, "BOTTOMRIGHT", -30 * k, 32 * k)

  local nextTick = 0
  frame:SetScript("OnUpdate", function()
    if not st.test then st.native:Park() end
    if st.turnFrom then
      local x = GetCursorPosition()
      if x ~= st.turnFrom then
        st.rotation = st.rotation + (x - st.turnFrom) * st.turn
        st.turnFrom = x
        st.TurnModel()
      end
    end
    local now = GetTime()
    if now < nextTick then return end
    nextTick = now + st.poll
    if not st.test then st.native:Conceal(true) end
    st.Step()
  end)
  frame:SetScript("OnHide", function()
    st.hiddenAt = GetTime()
    M.CallGlobal("StaticPopup_Hide", "UNREALUI_MOBILE_STABLEPLACE")
    if not st.quiet and not st.test then M.CallGlobal("ClosePetStables") end
    st.test, st.pending, st.modelKey, st.modelAgain = nil, nil, nil, nil
    st.native:Conceal(false)
  end)
  local special = M.G("UISpecialFrames")
  if type(special) == "table" then table.insert(special, st.name) end
  st.built = true
end

-- ---------------------------------------------------------------------------
-- Open / close
-- ---------------------------------------------------------------------------
st.native = dlg.New({ root = "PetStableFrame" })

function st.IsOpen()
  return st.built and st.frame:IsShown() and true or false
end

-- For quickmove.lua: also just after closing. The tap on the X hides the window
-- before the HUD icon under it reads that touch, which then began a move (MuMu
-- 2026-12-28).
function st.Covers()
  return st.IsOpen() or st.hiddenAt ~= nil and GetTime() - st.hiddenAt < 0.3
end

function st.Open(test)
  if not st.built then st.Build() end
  st.test = test
  st.hunter = test ~= nil or st.Hunter()
  if not test then st.native:Conceal(true) end
  st.pending, st.said, st.signature, st.modelKey = nil, nil, nil, nil
  st.selected, st.rotation, st.modelTries, st.dirty = 0, 0, 0, true
  local name = st.Filled(st.Read("UnitName", "npc"))
  bw.FitText(st.title, name or M.L("STABLE_TITLE"), (st.width - 92 - 90) * bw.k)
  if not name or type(SetPortraitTexture) ~= "function" or
     not pcall(SetPortraitTexture, st.head, "npc") then
    st.head:SetTexture(st.portrait)
  end
  -- Without the NPC's name the title sits in the middle of the header band.
  st.title:ClearAllPoints()
  st.title:SetPoint("LEFT", st.frame, "TOPLEFT", 92 * bw.k, -(name and 30 or 40) * bw.k)
  if name then st.subtitle:Show() else st.subtitle:Hide() end
  st.frame:Show()
  st.Step()
end

function st.Close()
  if st.frame then st.frame:Hide() end
end

-- The client ended it, or this window cannot be drawn: the client's window is
-- left as it is.
function st.Finish()
  st.quiet = true
  if st.frame then pcall(st.frame.Hide, st.frame) end
  st.quiet = nil
  st.native:Conceal(false)
end

-- "/uui stable [places]": made-up pets, again to close it.
function st.Test(owned)
  if st.IsOpen() then return st.Close() end
  local icon = "Interface\\Icons\\Ability_Hunter_Pet_"
  st.Open({ owned = math.max(0, math.min(2, owned or 2)), cost = 50000, money = 3368953, pets = {
    [0] = { name = "Skywing", icon = icon .. "Vulture", level = 60, family = "Carrion Bird",
            loyalty = "(Loyalty Level 6) Best Friend", food = "Meat, Fish", happiness = 3 },
    [1] = (owned or 2) >= 1 and { name = "Sandclaw", icon = icon .. "Cat", level = 58,
            family = "Cat", loyalty = "(Loyalty Level 4) Dependable", food = "Meat, Fish" } or nil,
    [2] = (owned or 2) >= 2 and { name = "Greymane the Old", icon = icon .. "Wolf", level = 60,
            family = "Wolf", loyalty = "(Loyalty Level 6) Best Friend", food = "Meat" } or nil,
  } })
end

function st.OnEvent(name)
  if name == "PET_STABLE_SHOW" then
    if st.failed then return end
    if st.test then st.Close() end
    local ok, err = pcall(st.Open)
    if not ok then
      st.failed = true
      st.Finish()
      M.Print("stable: " .. tostring(err))
    end
  elseif name == "PET_STABLE_CLOSED" then
    st.Finish()
  elseif st.IsOpen() and not st.test then
    if name == "PET_STABLE_UPDATE_PAPERDOLL" then st.ModelReady() else st.dirty = true end
  end
end

st.events = CreateFrame("Frame")
pcall(st.events.RegisterEvent, st.events, "PET_STABLE_SHOW")
pcall(st.events.RegisterEvent, st.events, "PET_STABLE_CLOSED")
pcall(st.events.RegisterEvent, st.events, "PET_STABLE_UPDATE")
pcall(st.events.RegisterEvent, st.events, "PET_STABLE_UPDATE_PAPERDOLL")
st.events:SetScript("OnEvent", function(_, name) st.OnEvent(name or event) end)
