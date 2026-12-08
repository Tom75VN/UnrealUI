-- unrealUI :: mobile/characterpet.lua
--
-- Mobile client: the Pet page of the fullscreen Character window
-- (mobile/character.lua), so its tab no longer opens the client's own window.
-- The Stats page's three framed columns:
--
--   1: the pet's name, "Level n Family", the model on the character's scene
--      (turned by dragging it), its happiness face, experience bar and diet.
--   2: Attributes, and for a hunter's pet: happiness, damage, loyalty,
--      training points.
--   3: Combat and Resistances.
--
-- Client calls, DOCUMENTED_NOT_RUNTIME_VERIFIED on mobile (documentation.json
-- Pet / Unit; a hunter's pet not yet seen): UnitCreatureFamily, GetPetLoyalty,
-- GetPetExperience, GetPetTrainingPoints (total less spent, as
-- modules/character.lua), GetPetFoodTypes, PlayerModel:SetUnit("pet") and the
-- stat getters given "pet". The model's framing (SPEC.MODEL_*) was checked on
-- an imp only.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local CH = UnrealUIMobile.character
if not CH or not CH.PAGES then return end

local PT = {
  key = "pet",
  HAPPINESS_ART = "Interface\\AddOns\\unrealUI\\media\\Textures\\ui-pethappiness",
  -- The face cells of that 128x64 file by happiness index (core/media.lua
  -- M.petHappiness.cells, which the desktop Pet page reads).
  HAPPINESS_CELL = {
    { 48 / 128, 72 / 128, 0, 24 / 64 },
    { 24 / 128, 48 / 128, 0, 24 / 64 },
    { 0, 24 / 128, 0, 24 / 64 },
  },
  -- Design units, from the first column's top-left.
  SPEC = {
    NAME_Y = 42, NAME_SIZE = 36, SUB_Y = 80, SUB_SIZE = 26,
    RULE_Y = 102, RULE = 20, PAD = 22,
    SCENE_TOP = 130, FOOT = 138,
    -- The model's holder, in shares of the scene's side.
    MODEL_WIDTH = 0.86, MODEL_HEIGHT = 0.90, MODEL_CENTRE = 0.55,
    FACE = 60, FACE_PAD = 24,
    BAR_UP = 108, BAR_HEIGHT = 34, DIET_UP = 42, DIET_SIZE = 24,
  },
  XP_COLOR = { 0.55, 0.22, 0.72 },
}
CH.PAGES.pet = PT

-- Data --------------------------------------------------------------------------------

-- First return of a client call, or nil.
function PT.Read(name, a, b)
  local ok, value = CH.Call(name, a, b)
  if ok then return value end
  return nil
end

function PT.HappinessColor(index)
  if index == 3 then return CH.COLOR.up end
  if index == 1 then return CH.COLOR.down end
  return CH.COLOR.gold
end

function PT.HappinessName(index)
  local name = getglobal("PET_HAPPINESS" .. index)
  if type(name) == "string" and name ~= "" then return name end
  return CH.L("PET_MOOD_" .. index)
end

-- A hunter's pet only: the client answers GetPetHappiness for a warlock's imp
-- too (1, 75, -10; MuMu 2026-12-08), so the class decides.
function PT.HunterPet()
  local _, _, class = CH.Call("UnitClass", "player")
  return class == "HUNTER"
end

-- UnitStat("pet", n) gave the stat first and 0 as the second ("effective")
-- return (28, 0, 0, 0; MuMu 2026-12-08), unlike the player's.
function PT.Stat(index)
  local ok, base, effective, plus, minus = CH.Call("UnitStat", "pet", index)
  local value = ok and tonumber(effective) or 0
  if value <= 0 then value = ok and tonumber(base) or nil end
  if not value then return "-", CH.COLOR.value end
  return tostring(math.floor(value)), CH.Tint(plus, minus)
end

-- happiness is nil for a pet without it, which then has no loyalty, diet or
-- training points either.
function PT.Pet()
  local pet = {
    name = PT.Read("UnitName", "pet") or "",
    level = tonumber(PT.Read("UnitLevel", "pet")) or 0,
    family = PT.Read("UnitCreatureFamily", "pet") or "",
  }
  local happiness, damage
  if PT.HunterPet() then
    local ok, a, b = CH.Call("GetPetHappiness")
    if ok then happiness, damage = tonumber(a), b end
  end
  if happiness and PT.HAPPINESS_CELL[happiness] then
    pet.happiness, pet.damagePercent = happiness, tonumber(damage)
    local loyalty = PT.Read("GetPetLoyalty")
    if type(loyalty) == "string" and loyalty ~= "" then pet.loyalty = loyalty end
    local okPoints, total, spent = CH.Call("GetPetTrainingPoints")
    total, spent = tonumber(total), tonumber(spent)
    if okPoints and total and spent then pet.training = total - spent end
    local food = { CH.Call("GetPetFoodTypes") }
    local diet = {}
    local n
    for n = 2, 7 do
      if type(food[n]) == "string" and food[n] ~= "" then table.insert(diet, food[n]) end
    end
    if food[1] and table.getn(diet) > 0 then pet.diet = table.concat(diet, ", ") end
  end
  local okXP, xp, nextXP = CH.Call("GetPetExperience")
  xp, nextXP = tonumber(xp), tonumber(nextXP)
  if okXP and xp and nextXP and nextXP > 0 then pet.xp, pet.nextXP = xp, nextXP end
  return pet
end

function PT.Row(key, value, color)
  return { label = CH.L(key), value = value, color = color }
end

function PT.Resistances()
  local rows = {}
  local U = UnrealUI
  local stats = U and U.CharacterStats
  if not stats then return rows end
  local n
  for n = 1, table.getn(stats.RESISTANCES) do
    local entry = stats.RESISTANCES[n]
    local ok, _, total, _, minus = CH.Call("UnitResistance", "pet", entry[1])
    total = ok and tonumber(total) or nil
    table.insert(rows, { label = U.L(entry[2]),
      value = total and tostring(math.floor(total)) or "-",
      color = total and CH.Tint(0, minus) or nil })
  end
  return rows
end

-- Column by column, as CH:DrawColumns takes them; the first is the model's.
function PT.Sections(pet)
  local attributes = {}
  local stats = { "STR", "AGI", "STA", "INT", "SPI" }
  local n
  for n = 1, 5 do
    local value, color = PT.Stat(n)
    attributes[n] = PT.Row(stats[n], value, color)
  end
  table.insert(attributes, PT.Row("ARMOR", CH.Armor("pet")))
  local second = { { title = CH.L("PET_SECTION_ATTRIBUTES"), rows = attributes } }

  if pet.happiness then
    local rows = { PT.Row("PET_HAPPINESS", PT.HappinessName(pet.happiness), PT.HappinessColor(pet.happiness)) }
    if pet.damagePercent then
      table.insert(rows, PT.Row("PET_DAMAGE_DEALT", math.floor(pet.damagePercent) .. "%"))
    end
    if pet.loyalty then table.insert(rows, PT.Row("PET_LOYALTY", pet.loyalty)) end
    if pet.training then table.insert(rows, PT.Row("PET_TRAINING", tostring(pet.training))) end
    table.insert(second, { title = CH.L("TAB_PET"), rows = rows })
  end

  local combat = {
    PT.Row("POWER", CH.AttackPower(false, "pet")),
    PT.Row("DAMAGE", CH.Damage(false, "pet")),
    PT.Row("SPEED", CH.Speed(false, "pet")),
    PT.Row("MELEE", CH.Skill(false, "pet")),
    PT.Row("DEFENSE", CH.Defense("pet")),
  }
  return {
    {},
    second,
    { { title = CH.L("PET_SECTION_COMBAT"), rows = combat },
      { title = CH.L("PET_SECTION_RESISTANCES"), rows = PT.Resistances() } },
  }
end

-- Page --------------------------------------------------------------------------------

function PT:Build(ch, content)
  local Client = ch.Client
  local panel = Client.CreateMobileJournalPanel(CH.NAME .. "Pet", content, 1)
  if not panel then return false end
  self.panel = panel
  self.columns = ch:BuildColumns(panel, "PetColumn")
  local card = self.columns[1]
  if not card or not CH.characterPages then return false end
  self.card = card

  self.name = CH.Label(card, "GameFontNormalLarge")
  self.sub = CH.Label(card)
  if self.name then pcall(self.name.SetJustifyH, self.name, "CENTER") end
  if self.sub then pcall(self.sub.SetJustifyH, self.sub, "CENTER") end
  self.rule = CH.Texture(card, "ARTWORK", CH.ART.divider)
  self.scene = CH.Texture(card, "ARTWORK")

  self.modelHolder = Client.CreateMobileJournalPanel(CH.NAME .. "PetModelHolder", card, 1)
  local ok, model = pcall(CreateFrame, "PlayerModel", CH.NAME .. "PetModel", self.modelHolder or card)
  if ok and model then self.model = model end
  -- Mouse-less hit area for drag rotation (CH:StepTouch).
  self.dragArea = Client.CreateMobileJournalPanel(CH.NAME .. "PetDragArea", card, 1)

  -- The face, the bar and the diet line sit above the model, which draws past
  -- its frame.
  local over = Client.CreateMobileJournalPanel(CH.NAME .. "PetOver", card, 1)
  if not over then return false end
  Client.RaiseMobileJournalObject(over, card, 4)
  self.over = over
  self.face = CH.Texture(over, "ARTWORK", PT.HAPPINESS_ART)
  self.bar = CH.characterPages.BuildBar(over)
  self.diet = CH.Label(over)
  if self.diet then pcall(self.diet.SetJustifyH, self.diet, "CENTER") end

  self.rotation = 0
  Client.HideObject(panel)
  return true
end

function PT:Layout(ch, width, height)
  local s = PT.SPEC
  CH.At(self.panel, 0, 0, width, height, ch.content)
  self.columnWidth = ch:LayoutColumns(self.columns, self.panel, width, height)
  local w, h = self.columnWidth, height - CH.SPEC.STATS_TOP * 2
  self.height = h
  local card = self.card
  CH.Pin(self.name, "CENTER", card, "TOPLEFT", w / 2, -s.NAME_Y)
  CH.Pin(self.sub, "CENTER", card, "TOPLEFT", w / 2, -s.SUB_Y)
  CH.At(self.rule, s.PAD - 10, s.RULE_Y, w - s.PAD * 2 + 20, s.RULE, card)

  local room = h - s.SCENE_TOP - s.FOOT
  local side = math.min(w - s.PAD * 2, room)
  local left, top = (w - side) / 2, s.SCENE_TOP + (room - side) / 2
  CH.At(self.scene, left, top, side, side, card)
  local mw, mh = side * s.MODEL_WIDTH, side * s.MODEL_HEIGHT
  CH.At(self.modelHolder, (w - mw) / 2, top + side * s.MODEL_CENTRE - mh / 2, mw, mh, card)
  if self.model then CH.Cover(self.model, self.modelHolder) end
  CH.At(self.dragArea, left, top, side, side, card)

  CH.At(self.over, 0, 0, w, h, card)
  CH.At(self.face, w - s.FACE_PAD - s.FACE, s.SCENE_TOP, s.FACE, s.FACE, self.over)
  CH.Pin(self.diet, "CENTER", self.over, "TOPLEFT", w / 2, -(h - s.DIET_UP))
end

function PT:Show(ch, shown)
  CH.Show(self.panel, shown)
  -- A hidden model is loaded again the next time it shows.
  if not shown then self.modelKey = nil end
end

function PT:ApplyRotation()
  local model = self.model
  if not model then return end
  if type(model.SetRotation) == "function" then
    pcall(model.SetRotation, model, self.rotation)
  elseif type(model.SetFacing) == "function" then
    pcall(model.SetFacing, model, self.rotation)
  end
end

function PT:Rotate(delta)
  self.rotation = self.rotation + delta
  self:ApplyRotation()
end

-- Only when another pet (or the first one) is to be drawn.
function PT:LoadModel(key)
  if self.modelKey == key then return end
  self.modelKey = key
  local model = self.model
  if not model or type(model.SetUnit) ~= "function" then return end
  pcall(model.SetUnit, model, "pet")
  self:ApplyRotation()
end

function PT:Draw(ch)
  local s = PT.SPEC
  local w = self.columnWidth
  local pet = PT.Pet()
  CH.Fit(self.name, pet.name, s.NAME_SIZE, w - s.PAD * 2, CH.COLOR.gold)
  local sub = CH.L("LEVEL", pet.level)
  if pet.family ~= "" then sub = sub .. " " .. pet.family end
  CH.Fit(self.sub, sub, s.SUB_SIZE, w - s.PAD * 2, ch.Client.MOBILE_JOURNAL.COLOR.cream)

  local who = CH.Identity()
  local raceArt = CH.RACE_ART[who.raceToken or who.race]
  if raceArt then
    CH.SetTexture(self.scene, CH.ART.raceBackground .. raceArt)
    local alpha = CH.SCENE_ALPHA[who.raceToken or who.race or ""] or 1
    ch.Client.SetMapDrawerColor(self.scene, { 1, 1, 1, alpha })
  end
  CH.Show(self.scene, raceArt ~= nil)
  self:LoadModel(pet.name .. "/" .. pet.family .. "/" .. pet.level)

  if pet.happiness then
    CH.SetTexture(self.face, PT.HAPPINESS_ART, PT.HAPPINESS_CELL[pet.happiness])
  end
  CH.Show(self.face, pet.happiness ~= nil)

  local entry = {}
  if pet.xp then
    entry.share = pet.xp / pet.nextXP
    entry.text = CH.L("PET_XP", pet.xp .. " / " .. pet.nextXP)
    entry.barColor = PT.XP_COLOR
  end
  CH.characterPages.DrawBar(self.bar, self.over, s.PAD, self.height - s.BAR_UP, entry,
    w - s.PAD * 2, s.BAR_HEIGHT)

  if pet.diet then
    CH.Fit(self.diet, CH.L("PET_DIET", pet.diet), s.DIET_SIZE, w - s.PAD * 2,
      ch.Client.MOBILE_JOURNAL.COLOR.muted)
  end
  CH.Show(self.diet, pet.diet ~= nil)

  ch:DrawColumns(self.columns, PT.Sections(pet), w)
end

function PT:OnTap()
  return false
end
