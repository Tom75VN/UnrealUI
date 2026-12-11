-- unrealUI :: mobile/lootroll.lua
--
-- Mobile client: group loot rolls (user request 2026-12-05), in the loot
-- window's look: one card per roll with the item, its time left and large
-- Need, Greed and Pass buttons.
--
-- As in loot.lua, the client's own buttons do the work: GroupLootFrame<n>'s
-- IconFrame (item tooltip), RollButton, GreedButton and PassButton lie unseen
-- over the card, and the frame stays shown, alpha 0 and parked off screen,
-- where its own timer keeps running. The frames and button names were read on
-- desktop (microbarfinder.locate.v1); the roll getters are documented only.
-- The client's frames are polled, so no roll event is relied on.
--
-- Card n follows GroupLootFrame<n> and keeps its place. A card that leaves
-- slides out as a looted item does, and a new one fades in. While the loot
-- window is open the two stand side by side.
--
-- Cards are HIGH, under the client's bind-on-pickup confirmation (DIALOG).
--
-- "/uui roll [count]" (core/commands.lua) shows made-up rolls.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local bw, mc, lt = M.bags, M.merchant, M.lootWindow
if not bw or not mc or not lt then return end

local rl = { count = 4, cards = {}, state = {}, moved = {}, ghosts = {},
             ghostSerial = 0, ghostNext = 0, x = 0 }
M.lootRoll = rl

rl.width, rl.height, rl.pitch = 560, 164, 172
rl.top, rl.gap = 340, 16
rl.level = 20
rl.icon = 78
rl.side = 18
rl.buttonHeight, rl.buttonGap = 56, 10
rl.barY, rl.barHeight = 86, 8
rl.testTime = 60
rl.font = { name = 22, sub = 16, time = 16, button = 19 }
-- Card button, the client's button it stands under, and its art.
rl.choices = {
  { key = "need", native = "RollButton", text = "LOOT_NEED",
    icon = "Interface\\Buttons\\UI-GroupLoot-Dice-Up" },
  { key = "greed", native = "GreedButton", text = "LOOT_GREED",
    icon = "Interface\\Buttons\\UI-GroupLoot-Coin-Up" },
  { key = "pass", native = "PassButton", text = "LOOT_PASS",
    icon = "Interface\\Buttons\\UI-GroupLoot-Pass-Up" },
}
rl.samples = {
  { texture = "INV_Chest_Cloth_17", name = "Robes of the Moonlit Wanderer", quality = 3,
    bind = true },
  { texture = "INV_Sword_04", name = "Gleaming Claymore", quality = 2 },
  { texture = "INV_Jewelry_Ring_03", name = "Band of the Forgotten King", quality = 4,
    bind = true },
  { texture = "INV_Hammer_05", name = "Sulfuron Hammer", quality = 5, bind = true },
}

-- ---------------------------------------------------------------------------
-- Reads: { id, texture, name, quality, bind, left, total } of roll `index`
-- ---------------------------------------------------------------------------
function rl.Native(index)
  local frame = M.G("GroupLootFrame" .. index)
  if not lt.Shown(frame) then return nil end
  local id = tonumber(frame.rollID)
  if not id then return nil end
  return frame, id
end

function rl.Read(index)
  if rl.test then
    local roll = rl.test[index]
    if not roll then return nil end
    roll.left = roll.ends - GetTime()
    if roll.left <= 0 then
      rl.test[index] = nil
      return nil
    end
    return roll
  end
  local frame, id = rl.Native(index)
  if not frame then return nil end
  local roll = rl.state[index]
  if not roll or roll.id ~= id then roll = { id = id, total = 0 } end
  -- An item not yet cached reads nil: asked again until it is there.
  if not roll.name then
    local ok, texture, name, _, quality, bind = M.CallGlobal("GetLootRollItemInfo", id)
    if ok and type(name) == "string" and name ~= "" then
      roll.name, roll.quality, roll.bind = name, tonumber(quality), lt.Flag(bind)
      roll.texture = texture ~= "" and texture or nil
    end
  end
  local ok, left = M.CallGlobal("GetLootRollTimeLeft", id)
  roll.left = math.max(0, (ok and tonumber(left) or 0) / 1000)
  -- The roll's full time: the client's bar, else the most seen.
  local bar = M.G("GroupLootFrame" .. index .. "Timer")
  if bar then
    local got, _, most = pcall(bar.GetMinMaxValues, bar)
    if got and tonumber(most) and most / 1000 > roll.total then roll.total = most / 1000 end
  end
  if roll.left > roll.total then roll.total = roll.left end
  return roll
end

function rl.AnyNative()
  local i
  for i = 1, rl.count do
    if rl.Native(i) then return true end
  end
  return false
end

-- ---------------------------------------------------------------------------
-- Cards
-- ---------------------------------------------------------------------------
function rl.NewCard(parent)
  local k = bw.k
  local card = CreateFrame("Frame", nil, parent)
  card:SetFrameLevel(rl.level)
  card:SetWidth(rl.width * k)
  card:SetHeight(rl.height * k)
  card:Hide()
  bw.Frame(card, bw.smallUnit)

  local slot = CreateFrame("Frame", nil, card)
  card.slot = slot
  slot:SetWidth(rl.icon * k)
  slot:SetHeight(rl.icon * k)
  slot:SetPoint("TOPLEFT", card, "TOPLEFT", rl.side * k, -14 * k)
  slot:SetFrameLevel(rl.level + 2)
  local bed = bw.Texture(slot, "BACKGROUND", bw.art .. "ItemSlot")
  bed:SetAllPoints(slot)
  card.icon = slot:CreateTexture(nil, "ARTWORK")
  card.icon:SetPoint("TOPLEFT", slot, "TOPLEFT", 5 * k, -5 * k)
  card.icon:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -5 * k, 5 * k)
  card.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  card.rim = bw.Texture(slot, "OVERLAY", bw.art .. "ItemRim")
  card.rim:SetAllPoints(slot)

  local over = CreateFrame("Frame", nil, card)
  over:SetAllPoints(card)
  over:SetFrameLevel(rl.level + 2)
  local textX = rl.side + rl.icon + 14
  card.nameRoom = (rl.width - textX - rl.side) * k
  card.name = bw.Text(over, rl.font.name, bw.light, "LEFT")
  card.name:SetPoint("LEFT", card, "TOPLEFT", textX * k, -32 * k)
  card.sub = bw.Text(over, rl.font.sub, bw.dim, "LEFT")
  card.sub:SetPoint("LEFT", card, "TOPLEFT", textX * k, -61 * k)
  card.time = bw.Text(over, rl.font.time, bw.gold, "RIGHT")
  card.time:SetPoint("RIGHT", card, "TOPRIGHT", -rl.side * k, -61 * k)

  card.barWidth = rl.width - textX - rl.side
  local back = over:CreateTexture(nil, "BORDER")
  back:SetTexture("Interface\\BUTTONS\\WHITE8X8")
  back:SetVertexColor(0, 0, 0, 0.65)
  back:SetWidth(card.barWidth * k)
  back:SetHeight(rl.barHeight * k)
  back:SetPoint("TOPLEFT", card, "TOPLEFT", textX * k, -rl.barY * k + 8 * k)
  card.bar = over:CreateTexture(nil, "ARTWORK")
  card.bar:SetTexture("Interface\\BUTTONS\\WHITE8X8")
  card.bar:SetVertexColor(0.9, 0.68, 0.18, 1)
  card.bar:SetHeight(rl.barHeight * k)
  card.bar:SetPoint("TOPLEFT", back, "TOPLEFT", 0, 0)

  local width = math.floor((rl.width - rl.side * 2 - rl.buttonGap * 2) / 3)
  card.buttons = {}
  local i
  for i = 1, 3 do
    local choice = rl.choices[i]
    local number = i
    local button = bw.Button(card, width, rl.buttonHeight, "", nil,
                             function() rl.TestChoose(card.index, number) end,
                             rl.font.button)
    button:SetFrameLevel(rl.level + 3)
    button:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT",
                    (rl.side + (i - 1) * (width + rl.buttonGap)) * k, 14 * k)
    button.icon = bw.Texture(button, "ARTWORK", choice.icon, rl.buttonHeight * 0.5)
    button.SetText(M.L(choice.text))
    card.buttons[i] = button
  end
  return card
end

function rl.PaintCard(card, roll)
  local key = tostring(roll.id) .. "|" .. tostring(roll.name)
  if card.key ~= key then
    card.key = key
    card.icon:SetTexture(roll.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
    local quality = roll.quality or 1
    local color = roll.name and lt.QualityColor(quality) or bw.dim
    bw.FitText(card.name, roll.name or M.L("LOOT_UNKNOWN"), card.nameRoom)
    bw.Color(card.name, color)
    local sub = ""
    if roll.name and quality >= 0 and quality <= 6 then sub = M.L("LOOT_Q" .. quality) end
    if roll.bind then sub = sub .. " - " .. M.L("LOOT_BOP") end
    card.sub:SetText(sub)
    if roll.name and quality >= 2 then
      card.rim:SetVertexColor(color[1], color[2], color[3])
      card.rim:Show()
    else
      card.rim:Hide()
    end
  end
  local part = roll.total > 0 and math.max(0, math.min(1, roll.left / roll.total)) or 0
  card.bar:SetWidth(math.max(1, card.barWidth * part * bw.k))
  card.time:SetText(math.ceil(roll.left) .. "s")
end

function rl.SetAlpha(card, alpha)
  card:SetAlpha(alpha)
  card.name:SetAlpha(alpha)
  card.sub:SetAlpha(alpha)
  card.time:SetAlpha(alpha)
  local i
  for i = 1, 3 do card.buttons[i].label:SetAlpha(alpha) end
end

-- Card `index`'s top left from the screen's centre, `dx` further right.
function rl.PlaceCard(card, index, dx)
  local k = bw.k
  card:ClearAllPoints()
  card:SetPoint("TOPLEFT", UIParent, "CENTER", (rl.x - rl.width / 2 + dx) * k,
                (rl.top - (index - 1) * rl.pitch) * k)
end

function rl.Card(index)
  local card = rl.cards[index]
  if card then return card end
  if not bw.built then bw.Build() end
  if not rl.layer then
    -- Set before the cards are made: their children take the strata from it.
    rl.layer = CreateFrame("Frame", nil, UIParent)
    rl.layer:SetFrameStrata("HIGH")
  end
  card = rl.NewCard(rl.layer)
  card.index = index
  rl.cards[index] = card
  rl.PlaceCard(card, index, 0)
  return card
end

-- ---------------------------------------------------------------------------
-- Animation (loot.lua's timings)
-- ---------------------------------------------------------------------------
function rl.FadeIn(index)
  local a = lt.Anim()
  local card = rl.cards[index]
  if not a then return end
  rl.SetAlpha(card, 0)
  UnrealUI.StartEasing("mobileroll.card" .. index, { from = 0, to = 1,
    duration = a.row, ease = UnrealUI.EaseOutCubic,
    onUpdate = function(value) rl.SetAlpha(card, value) end })
end

function rl.FreeGhost()
  local i
  for i = 1, table.getn(rl.ghosts) do
    if not rl.ghosts[i].busy then return rl.ghosts[i] end
  end
  local level = rl.level
  rl.level = level + 20 -- over the cards and the client's unseen buttons
  local ghost = rl.NewCard(rl.layer)
  rl.level = level
  for i = 1, 3 do ghost.buttons[i]:EnableMouse(false) end -- never takes a tap
  table.insert(rl.ghosts, ghost)
  return ghost
end

-- Card `index` slides out with what it last showed.
function rl.Leave(index, roll)
  local card, a = rl.cards[index], lt.Anim()
  if not card then return end
  if a then UnrealUI.StopEasing("mobileroll.card" .. index) end
  card:Hide()
  if not a then return end
  local ghost = rl.FreeGhost()
  ghost.busy = true
  ghost.key = nil
  rl.PaintCard(ghost, roll)
  rl.PlaceCard(ghost, index, 0)
  rl.SetAlpha(ghost, 1)
  ghost:Show()

  local now = GetTime()
  local delay = math.max(0, rl.ghostNext - now)
  rl.ghostNext = now + delay + a.ghostStagger
  local total = delay + a.ghost

  rl.ghostSerial = rl.ghostSerial + 1
  UnrealUI.StartEasing("mobileroll.ghost" .. rl.ghostSerial, { from = 0, to = 1,
    duration = total,
    ease = function(progress)
      local part = (progress * total - delay) / a.ghost
      if part <= 0 then return 0 end
      return UnrealUI.EaseOutCubic(part)
    end,
    onUpdate = function(value)
      rl.PlaceCard(ghost, index, a.ghostSlide * value)
      rl.SetAlpha(ghost, 1 - value)
    end,
    onComplete = function()
      ghost:Hide()
      ghost.busy = false
    end })
end

-- ---------------------------------------------------------------------------
-- Refresh
-- ---------------------------------------------------------------------------
-- Beside the loot window while both show.
function rl.Arrange(any)
  local both = any and lt.frame and lt.frame:IsShown()
  lt.Place(both and -(rl.width + rl.gap) / 2 or 0)
  local x = both and (lt.width + rl.gap) / 2 or 0
  if rl.x == x then return end
  rl.x = x
  local index, card
  for index, card in pairs(rl.cards) do rl.PlaceCard(card, index, 0) end
end

function rl.Cover(index, card)
  local name = "GroupLootFrame" .. index
  local frame = M.G(name)
  lt.Remember(frame, rl.moved)
  frame.uuiScreenGuardOff = true -- core/screenguard.lua leaves it off screen
  if type(frame.SetClampedToScreen) == "function" then
    pcall(frame.SetClampedToScreen, frame, false)
  end
  pcall(frame.SetAlpha, frame, 0)
  lt.Park(frame, rl.moved)
  local level = rl.level + 20
  lt.Cover(M.G(name .. "IconFrame"), card.slot, level, rl.moved)
  local i
  for i = 1, 3 do
    lt.Cover(M.G(name .. rl.choices[i].native), card.buttons[i], level, rl.moved)
  end
end

-- A held finger turns a button gold, read off the client's button.
function rl.PaintPressed()
  if rl.test then return end
  local index, i
  for index = 1, rl.count do
    local card = rl.cards[index]
    if rl.state[index] and card then
      for i = 1, 3 do
        local native = M.G("GroupLootFrame" .. index .. rl.choices[i].native)
        local ok, state = false, nil
        if native and native.GetButtonState then
          ok, state = pcall(native.GetButtonState, native)
        end
        local down = ok and state == "PUSHED" and true or false
        local button = card.buttons[i]
        if (button.down and true or false) ~= down then
          button.down = down
          button.Paint()
        end
      end
    end
  end
end

function rl.Refresh()
  if rl.test and rl.AnyNative() then rl.test = nil end -- a real roll takes over
  local any = false
  local index
  for index = 1, rl.count do
    local roll, was = rl.Read(index), rl.state[index]
    if was and (not roll or roll.id ~= was.id) then
      rl.Leave(index, was)
      was = nil
    end
    rl.state[index] = roll
    if roll then
      any = true
      local card = rl.Card(index)
      local i
      -- Taps reach the card's own buttons in a test only.
      for i = 1, 3 do card.buttons[i]:EnableMouse(rl.test and true or false) end
      rl.PaintCard(card, roll)
      if not was then
        card:Show()
        rl.FadeIn(index)
      end
    end
  end
  if rl.test and not any then rl.test = nil end
  rl.Arrange(any)
  if rl.test then return end
  for index = 1, rl.count do
    if rl.state[index] then rl.Cover(index, rl.cards[index]) end
  end
end

-- A failure hands the rolls back to the client's own frames.
function rl.Safe()
  local ok, err = pcall(rl.Refresh)
  if ok then return end
  if rl.test then
    rl.test = nil
  else
    rl.failed = true
    lt.Restore(rl.moved)
    rl.moved = {}
  end
  rl.state = {}
  local _, card
  for _, card in pairs(rl.cards) do pcall(card.Hide, card) end
  lt.Place(0)
  M.Print("loot roll: " .. tostring(err))
end

-- A test's choice: the card leaves as a real one.
function rl.TestChoose(index, choice)
  if not rl.test or not rl.test[index] then return end
  M.Print(rl.test[index].name .. ": " .. M.L(rl.choices[choice].text))
  rl.test[index] = nil
  rl.Safe()
end

-- "/uui roll [count]": made-up rolls; again without a count removes them.
-- Nothing is sent.
function rl.Test(count)
  if rl.failed or rl.AnyNative() then return end
  if rl.test and not count then
    rl.test = {}
    rl.Safe()
    return
  end
  count = math.max(1, math.min(rl.count, math.floor(count or 3)))
  rl.test = {}
  local now = GetTime()
  local i
  for i = 1, count do
    local sample = rl.samples[i]
    rl.testSerial = (rl.testSerial or 0) + 1
    rl.test[i] = { id = "test" .. rl.testSerial, name = sample.name,
                   quality = sample.quality, bind = sample.bind,
                   texture = "Interface\\Icons\\" .. sample.texture,
                   total = rl.testTime, left = rl.testTime,
                   ends = now + rl.testTime - (i - 1) * 8 }
  end
  rl.Safe()
end

local driver = CreateFrame("Frame")
local nextTick = 0
driver:SetScript("OnUpdate", function()
  if rl.failed then return end
  rl.PaintPressed()
  local now = GetTime()
  if now < nextTick then return end
  nextTick = now + 0.05
  rl.Safe()
end)
