-- unrealUI :: mobile/crafttracker.lua
--
-- Mobile client: the recipes ticked "Track this recipe" in the crafting
-- window (mobile/craft.lua), listed on the HUD with carried / needed counts,
-- as modules/crafttracker.lua does on desktop. A tap on a recipe name opens
-- its profession on that recipe.
--
-- Placed by its Edit Mode anchor (the desktop mover id, "crafttracker.frame"),
-- under the minimap until moved. CT.anchor is the mover's frame and takes its
-- scale; the list is a separate unscaled frame laid out at that factor, as a
-- frame's SetScale reaches textures but not text here
-- (frames.root_scale_reaches_textures_not_text).
--
-- The recipe APIs only answer while a session is open, so reagent names and
-- needs are stored when a recipe is tracked (UnrealUIMobileDB, per
-- character); the carried counts come from the bags. No icon path is stored
-- (config.savedvariables_backslash_corruption).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local U = UnrealUI
local CR = M.craft
if not CR then return end
local Client = M.questJournal.Client

local CT = {}
M.craftTracker = CT

CT.MAX = 10
CT.MOVER_ID = "crafttracker.frame"
CT.factor = 1
-- Size drawn at the player's 100% scale, as a share of CT.SPEC (user request).
CT.BASE = 0.8
-- Design units (941-high screen). TOP clears the minimap; EMPTY_HEIGHT is the
-- anchor with nothing tracked.
CT.SPEC = {
  WIDTH = 380, RIGHT = 24, TOP = 330, NAME_SIZE = 26, LINE_SIZE = 23,
  NAME_PITCH = 36, LINE_PITCH = 28, INDENT = 14, RECIPE_GAP = 8,
  EMPTY_HEIGHT = 120,
}
CT.NAME_COLOR = { 1.00, 0.82, 0.00 }
CT.DONE_COLOR = { 1.00, 1.00, 1.00 }
CT.PENDING_COLOR = { 0.60, 0.60, 0.60 }
CT.headers = {}
CT.lines = {}
CT.dirty = true

function CT.List()
  local store = CR.Store()
  if type(store.tracked) ~= "table" then store.tracked = {} end
  return store.tracked
end

function CT.IndexOf(name)
  local list = CT.List()
  local i
  for i = 1, table.getn(list) do
    if list[i].name == name then return i end
  end
  return nil
end

function CT.IsTracked(name)
  return type(UnrealUIMobileDB) == "table" and CT.IndexOf(name) ~= nil
end

-- `reagents` as CR.Reagents returns them; nil stops tracking the recipe.
function CT.Set(name, reagents, profession, kind)
  if type(name) ~= "string" or name == "" then return end
  local list, index = CT.List(), CT.IndexOf(name)
  if not reagents then
    if index then table.remove(list, index) end
  else
    if not index and table.getn(list) >= CT.MAX then
      M.Print(CR.L("MOBILE_CRAFT_TRACK_FULL", CT.MAX))
      return
    end
    local entry = { name = name, profession = profession, kind = kind, reagents = {} }
    local i
    for i = 1, table.getn(reagents) do
      table.insert(entry.reagents, { name = reagents[i].name, need = reagents[i].need })
    end
    if index then list[index] = entry else table.insert(list, entry) end
  end
  CT.dirty = true
end

function CT.BagCounts()
  local counts = {}
  local bag, slot
  for bag = 0, 4 do
    for slot = 1, (tonumber(M.ContainerSlotCount(bag)) or 0) do
      local link = M.ContainerSlotLink(bag, slot)
      if link then
        local _, _, name = string.find(link, "%[(.-)%]")
        if name then
          local _, count = M.ContainerSlotInfo(bag, slot)
          counts[name] = (counts[name] or 0) + (tonumber(count) or 1)
        end
      end
    end
  end
  return counts
end

-- Selects the recipe in the open session, else casts its profession first.
function CT.OpenRecipe(entry)
  CR.pending = entry.name
  if CR.shown and CR.kind == entry.kind and CR.lineName == entry.profession then
    CR:Refresh()
    return
  end
  local pp = M.professions
  local key = entry.profession and pp.Lookup()[entry.profession]
  if not key then return end
  local spells = pp.FindSpells({ key = key, name = entry.profession }, pp.GeneralSpells())
  local book = pp.BookType()
  local i
  for i = 1, table.getn(spells) do
    local ok, passive = M.CallGlobal("IsSpellPassive", spells[i].slot, book)
    if not (ok and CR.Truthy(passive)) then
      -- CastSpell no longer refuses add-on callers
      -- (.claude-shared/emberveil-lua-api.md), as mobile/professions.lua.
      M.CallGlobal("CastSpell", spells[i].slot, book)
      return
    end
  end
end

function CT.Header(i)
  local button = CT.headers[i]
  if button then return button end
  button = Client.CreateMapDrawerButton("UnrealUIMobileCraftTracked" .. i, CT.frame, nil,
    function(self)
      -- A tap while placing the list in Edit Mode opens nothing.
      if U and U.IsUnlocked and U.IsUnlocked() then return end
      if self.uuiEntry then pcall(CT.OpenRecipe, self.uuiEntry) end
    end)
  if not button then return nil end
  button.label = Client.AddMobileJournalLabel(button, "GameFontNormal")
  CT.headers[i] = button
  return button
end

function CT.Line(i)
  local line = CT.lines[i]
  if not line then
    line = Client.AddMobileJournalLabel(CT.frame)
    CT.lines[i] = line
  end
  return line
end

function CT.Draw()
  CT.dirty = false
  local spec = CT.SPEC
  local s = Client.GetMobileJournalScale()
  if not s then
    CT.dirty = true
    return
  end
  local list = CT.List()
  local count = table.getn(list)
  -- The anchor is sized unscaled (the mover scales it); the list at k.
  local k = s * CT.BASE * CT.factor
  CT.frame:SetWidth(spec.WIDTH * k)
  local counts = count > 0 and CT.BagCounts() or {}

  local function Text(label, text, size, x, y, color)
    Client.SizeMobileJournalLabel(label, size * k)
    Client.FitMobileJournalLabel(label, text, (spec.WIDTH - x) * k)
    Client.SetMapDrawerColor(label, color)
    label:Show()
  end

  local y, used = 0, 0
  local i, j
  for i = 1, count do
    local entry = list[i]
    local button = CT.Header(i)
    if i > 1 then y = y + spec.RECIPE_GAP end
    if button then
      button.uuiEntry = entry
      Client.PlaceMapDrawerObject(button, "TOPLEFT", CT.frame, "TOPLEFT", 0, -y * k)
      button:SetWidth(spec.WIDTH * k)
      button:SetHeight(spec.NAME_PITCH * k)
      Text(button.label, entry.name, spec.NAME_SIZE, 0, y, CT.NAME_COLOR)
      Client.PlaceMapDrawerObject(button.label, "LEFT", button, "LEFT", 0, 0)
      button:Show()
    end
    y = y + spec.NAME_PITCH
    for j = 1, table.getn(entry.reagents or {}) do
      local reagent = entry.reagents[j]
      local have = counts[reagent.name] or 0
      used = used + 1
      local line = CT.Line(used)
      if line then
        Text(line, "- " .. reagent.name .. ": " .. have .. "/" .. reagent.need,
          spec.LINE_SIZE, spec.INDENT, y,
          have >= reagent.need and CT.DONE_COLOR or CT.PENDING_COLOR)
        Client.PlaceMapDrawerObject(line, "TOPLEFT", CT.frame, "TOPLEFT",
          spec.INDENT * k, -y * k)
      end
      y = y + spec.LINE_PITCH
    end
  end
  for i = count + 1, table.getn(CT.headers) do
    CT.headers[i].uuiEntry = nil
    CT.headers[i]:Hide()
  end
  for i = used + 1, table.getn(CT.lines) do CT.lines[i]:Hide() end
  CT.frame:SetHeight(math.max(1, y * k))
  CT.anchor:SetWidth(spec.WIDTH * s * CT.BASE)
  CT.anchor:SetHeight((count > 0 and y or spec.EMPTY_HEIGHT) * s * CT.BASE)
  if count > 0 then CT.frame:Show() else CT.frame:Hide() end
end

-- Registered once the profile is loaded and the screen can be measured.
function CT.Register()
  if CT.mover or not U or not U.db or type(U.RegisterMover) ~= "function" then return end
  local s = Client.GetMobileJournalScale()
  if not s then return end
  local spec = CT.SPEC
  CT.anchor:SetWidth(spec.WIDTH * s * CT.BASE)
  CT.anchor:SetHeight(spec.EMPTY_HEIGHT * s * CT.BASE)
  CT.mover = U.RegisterMover(CT.MOVER_ID, CT.anchor, {
    label = U.L("MOVER_LABEL_CRAFT_TRACKER"),
    default = { point = "TOPRIGHT", relativePoint = "TOPRIGHT",
                x = -spec.RIGHT * s, y = -spec.TOP * s },
    scalable = true,
    onScale = function(factor)
      CT.factor = factor
      CT.dirty, CT.drawnAt = true, nil
    end,
  })
  if CT.mover and type(U.GuardOnScreen) == "function" then
    U.GuardOnScreen(CT.anchor, { id = CT.MOVER_ID, fit = false,
      suspended = function() return U.IsUnlocked() end })
  end
end

-- The anchor stays shown, tracked recipes or not, so Edit Mode can place it.
CT.anchor = CreateFrame("Frame", "UnrealUIMobileCraftTrackerAnchor", UIParent)
CT.anchor:SetFrameStrata("LOW")
CT.anchor:SetWidth(1)
CT.anchor:SetHeight(1)
CT.anchor:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", 0, 0)

-- LOW strata: every window draws over it, as over the quest tracker.
CT.frame = CreateFrame("Frame", "UnrealUIMobileCraftTracker", UIParent)
CT.frame:SetFrameStrata("LOW")
CT.frame:SetPoint("TOPLEFT", CT.anchor, "TOPLEFT", 0, 0)
CT.frame:SetWidth(1)
CT.frame:SetHeight(1)
CT.frame:Hide()

-- The frame hides itself with nothing tracked, so the driver is a separate one.
CT.driver = CreateFrame("Frame")
pcall(CT.driver.RegisterEvent, CT.driver, "BAG_UPDATE")
pcall(CT.driver.RegisterEvent, CT.driver, "PLAYER_ENTERING_WORLD")
CT.driver:SetScript("OnEvent", function() CT.dirty = true end)
CT.driver:SetScript("OnUpdate", function()
  if not CT.mover then
    local ok, err = pcall(CT.Register)
    if not ok then
      CT.mover = true
      M.Print("craft tracker: " .. tostring(err))
    end
  end
  if not CT.dirty then return end
  local now = GetTime()
  if now - (CT.drawnAt or 0) < 0.25 then return end
  CT.drawnAt = now
  local ok, err = pcall(CT.Draw)
  if not ok then
    CT.dirty = false
    M.Print("craft tracker: " .. tostring(err))
  end
end)
