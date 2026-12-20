-- unrealUI :: core/petfeed.lua
--
-- Hunter: a one-tap Feed button, both clients (user request 2026-12-11). Shown
-- only while the pet is below Happy, alive, out of combat and not eating, and
-- the bags hold food it eats. A tap feeds it one item: plain food first, then
-- cooking materials, then food with a player buff; never a favorite; the
-- smallest stack first. Nothing is cast without the tap, unless the option
-- "Feed the pet automatically" is on: then the button is hidden, the pet is
-- fed while unhappy until happy, and a hungry pet with no food in the bags
-- gets a warning at the top of the screen. Edit Mode moves and scales it.
--
-- GetPetHappiness and the pet's "eating" buff are not runtime-verified for a
-- Hunter pet here; a used item also hides the button for the buff's 20 s.
-- A food the client refuses (SPELL_FAILED_*) is skipped until the pet changes.
--
-- Which items are food: core/petfood.lua. One top-level table
-- (rules/unreal-ui.md, Lua local budget).

if not UnrealUI or not UnrealUI.petFood then return end
local U = UnrealUI
local pf = U.petFood

local F = {
  id = "petfeed",
  size = U.mobile and 68 or 40,   -- UIParent units at 100 %
  period = 0.5,
  eating = 20,                    -- Feed Pet Effect's duration
  waited = 3,                     -- seconds for a fed item to leave the bag
  autoGap = 5,                    -- seconds between two automatic feeds
  warnGap = 60,                   -- seconds between two no-food warnings
  refused = {},
  dirty = true,
  fallback = "Interface\\Icons\\Ability_Hunter_BeastTraining",
  -- The aspect bar's "in force" halo, and the disc's share of that texture.
  haloPath = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\qa-active-halo",
  haloShare = 0.62,
}
U.petFeed = F

local function Truthy(value)
  return value and value ~= 0 and true or false
end

local function Read(name, a, b)
  local fn = U.G(name)
  if type(fn) ~= "function" then return nil end
  local ok, r1, r2, r3 = pcall(fn, a, b)
  if not ok then return nil end
  return r1, r2, r3
end

local function ItemId(link)
  local _, _, id = string.find(link or "", "item:(%d+)")
  return id and tonumber(id)
end

function F.Listed(list, id)
  return string.find(" " .. string.gsub(list, "%s+", " ") .. " ",
                     " " .. id .. " ", 1, true) ~= nil
end

function F.Rank(id)
  if F.Listed(pf.buff, id) then return 3 end
  if F.Listed(pf.raw, id) then return 2 end
  return 1
end

function F.Favorite(bag, slot, link)
  local M = UnrealUIMobile
  if M and M.IsFavoriteLink then return M.IsFavoriteLink(link) end
  return U.IsBagSlotFavorite and U.IsBagSlotFavorite(bag, slot) or false
end

-- The food to give next: bag, slot, item number, icon, link; or nil.
function F.Pick(eaten)
  local best, bestRank, bestCount
  local bag, slot
  for bag = 0, 4 do
    for slot = 1, U.ContainerSlotCount(bag) do
      local texture, count, locked = U.ContainerSlotInfo(bag, slot)
      local link = texture and U.ContainerSlotLink(bag, slot)
      local id = ItemId(link)
      if id and eaten[id] and not Truthy(locked) and not F.refused[id] and
         not F.Favorite(bag, slot, link) then
        local rank = F.Rank(id)
        count = tonumber(count) or 1
        if not best or rank < bestRank or
           (rank == bestRank and count < bestCount) then
          best = { bag = bag, slot = slot, id = id, icon = texture, link = link }
          bestRank, bestCount = rank, count
        end
      end
    end
  end
  return best
end

-- How many of item `id` the bags hold.
function F.Held(id)
  local total, bag, slot = 0
  for bag = 0, 4 do
    for slot = 1, U.ContainerSlotCount(bag) do
      if ItemId(U.ContainerSlotLink(bag, slot)) == id then
        local _, count = U.ContainerSlotInfo(bag, slot)
        total = total + (tonumber(count) or 1)
      end
    end
  end
  return total
end

function F.Eating()
  local i
  for i = 1, 16 do
    local a, _, c = Read("UnitBuff", "pet", i)
    if not a then return false end
    -- Texture first (1.12) or name first, texture third.
    local texture = string.find(a, "[\\/]") and a or c
    if type(texture) == "string" and
       string.find(string.lower(texture), pf.icon, 1, true) then
      return true
    end
  end
  return false
end

-- Only a hunter's pet has happiness; the client still answers for a warlock's
-- imp, so the class decides.
local function HunterPet()
  local _, class = Read("UnitClass", "player")
  return class == "HUNTER"
end

-- The pet could be fed now: out, alive, below Happy, nobody fighting.
function F.Hungry()
  if not HunterPet() then return false end
  if not Truthy(Read("UnitExists", "pet")) then return false end
  if Truthy(Read("UnitIsDead", "pet")) then return false end
  if Truthy(Read("UnitAffectingCombat", "player")) or
     Truthy(Read("UnitAffectingCombat", "pet")) then
    return false
  end
  local happiness = tonumber((Read("GetPetHappiness")))
  return happiness ~= nil and happiness < 3
end

-- A tapped item that left the bags was eaten.
function F.Settle()
  local tried = F.tried
  if not tried then return end
  if F.Held(tried.id) < tried.held then
    F.busy = GetTime() + F.eating
    F.tried = nil
  elseif GetTime() - tried.at > F.waited then
    F.tried = nil
  end
end

-- The food the button offers, or nil when it should not show.
function F.Offer()
  F.Settle()
  F.starving = false
  if F.busy and GetTime() < F.busy then return nil end
  if not F.Hungry() or F.Eating() then return nil end
  -- A new pet or level may eat what the last refused.
  local pet = tostring(Read("UnitName", "pet")) .. tostring(Read("UnitLevel", "pet"))
  if pet ~= F.pet then
    F.pet, F.refused, F.dirty = pet, {}, true
  end
  local eaten = pf.ReadDiet()
  if not eaten then return nil end
  if F.dirty or eaten ~= F.eaten then
    F.eaten, F.dirty = eaten, false
    F.food = F.Pick(eaten)
  end
  -- Hungry, nothing eating, and no food it eats in the bags.
  F.starving = F.food == nil
  return F.food
end

-- ---------------------------------------------------------------------------
-- Automatic feeding (option, off by default, both clients; user request
-- 2026-12-15)
-- ---------------------------------------------------------------------------
function F.AutoEnabled()
  return U.ModuleConfig("petfeed", { autoFeed = false }).autoFeed == true
end

function F.SetAutoEnabled(value)
  U.ModuleConfig("petfeed", { autoFeed = false }).autoFeed = value and true or false
  F.autoAt, F.warnAt, F.autoFeeding = nil, nil, false
end

-- A line at the top of the screen, as the client's own warnings.
function F.Warn()
  local frame = U.G("UIErrorsFrame")
  if frame then
    pcall(frame.AddMessage, frame, U.L("PET_FEED_NO_FOOD"), 1, 0.82, 0, 1)
  end
end

-- Feeds the pet by itself while the option is on; a pet that is hungry with
-- no food to give gets a warning, repeated every F.warnGap seconds.
function F.AutoStep(food)
  local now = GetTime()
  -- Food is saved: feeding starts when the pet is unhappy (it would run away
  -- at last), goes on until it is happy, then stops until unhappy again.
  local happiness = HunterPet() and tonumber((Read("GetPetHappiness"))) or nil
  if happiness == 1 then
    F.autoFeeding = true
  elseif not happiness or happiness >= 3 then
    F.autoFeeding = false
  end
  if food then
    if not F.autoFeeding then return end
    if F.autoAt and now < F.autoAt then return end
    if Truthy(Read("UnitIsDeadOrGhost", "player")) then return end
    F.autoAt = now + F.autoGap
    F.Feed()
  elseif F.starving then
    if F.warnAt and now < F.warnAt then return end
    F.warnAt = now + F.warnGap
    F.Warn()
  end
end

function F.Feed()
  if U.IsUnlocked and U.IsUnlocked() then return end
  if U.CursorBusy() or not F.Hungry() or F.Eating() then return end
  local eaten = pf.ReadDiet()
  -- Read again: a favorite mark moves no item.
  local food = eaten and F.Pick(eaten)
  if not food then return end
  F.tried = { id = food.id, held = F.Held(food.id), at = GetTime() }
  F.dirty = true
  U.FeedPet(food.bag, food.slot)
end

function F.OnError(_, message)
  if not F.tried or not message then return end
  if message == U.G("SPELL_FAILED_WRONG_PET_FOOD") or
     message == U.G("SPELL_FAILED_FOOD_LOWLEVEL") then
    F.refused[F.tried.id] = true
    F.tried, F.dirty = nil, true
  end
end

function F.MarkDirty()
  F.dirty = true
end

-- ---------------------------------------------------------------------------
-- Button
-- ---------------------------------------------------------------------------
function F.Default()
  if U.mobile then
    return { point = "CENTER", relativePoint = "BOTTOM", x = -230, y = 250 }
  end
  return { point = "BOTTOM", relativePoint = "BOTTOM", x = 330, y = 120 }
end

function F.Register()
  if F.anchor then return true end
  if not U.db or type(U.RegisterMover) ~= "function" then return false end
  local default = F.Default()
  local anchor = CreateFrame("Frame", "UnrealUIPetFeedAnchor", UIParent)
  anchor:SetWidth(F.size)
  anchor:SetHeight(F.size)
  anchor:SetFrameStrata("MEDIUM")
  anchor:SetPoint(default.point, UIParent, default.relativePoint, default.x,
                  default.y)
  F.anchor = anchor
  U.RegisterMover(F.id, anchor, {
    label = U.L("MOVER_LABEL_PET_FEED"),
    default = default,
    scalable = true,
    sizeBase = F.size,
    resettable = true,
    resetScale = true,
    alignGroup = U.mobile and "mobilehud" or nil,
  })
  return true
end

-- Mobile: round, as the other HUD buttons (mobile/aspectbar.lua A.NewButton),
-- with the bright main ring and the lit halo: the small bronze ring read as a
-- disabled button (user screenshot 2026-12-11).
function F.BuildRound(b)
  local round = UnrealUIMobile and UnrealUIMobile.roundButtons
  if not round then return false end
  -- `plain`: no action slot, so no usable / range tint (round.Watch).
  local st = { strips = {}, inDisc = {}, disc = round.mainStripDisc,
               view = round.mainRingView, plain = true }
  local n
  for n = 1, round.strips do
    st.strips[n] = b:CreateTexture(nil, "BACKGROUND")
  end
  st.halo = b:CreateTexture(nil, "BORDER")
  st.halo:SetTexture(F.haloPath)
  st.halo:SetPoint("CENTER", b, "CENTER", 0, 0)
  st.ring = b:CreateTexture(nil, "ARTWORK")
  st.ring:SetTexture(round.mainRingPath)
  st.ring:SetPoint("CENTER", b, "CENTER", 0, 0)
  pcall(b.SetPushedTexture, b, round.pushedPath)
  pcall(b.SetHighlightTexture, b, round.highlightPath)
  b.uuiState = st
  round.state["UnrealUIPetFeed"] = st
  return true
end

function F.Build()
  if F.button then return F.button end
  local b = CreateFrame("Button", "UnrealUIPetFeed", F.anchor)
  b:SetAllPoints(F.anchor)
  b:EnableMouse(true)
  b:RegisterForClicks("LeftButtonUp")
  if not (U.mobile and F.BuildRound(b)) then
    U.CreateBackdrop(b)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  end
  b:SetScript("OnClick", F.Feed)
  b:SetScript("OnEnter", function()
    if b.icon then b.icon:SetVertexColor(1, 0.9, 0.6) end
    if not U.mobile and type(U.ShowInfoTooltip) == "function" then
      local food = F.food
      local _, _, name = string.find(food and food.link or "", "%[(.-)%]")
      local lines = { { U.L("PET_FEED") } }
      if name then table.insert(lines, { name }) end
      pcall(U.ShowInfoTooltip, b, lines)
    end
  end)
  b:SetScript("OnLeave", function()
    if b.icon then b.icon:SetVertexColor(1, 1, 1) end
    if type(U.HideInfoTooltip) == "function" then pcall(U.HideInfoTooltip) end
  end)
  b:Hide()
  F.button = b
  return b
end

function F.Draw(b, icon)
  local round = UnrealUIMobile and UnrealUIMobile.roundButtons
  local st = b.uuiState
  if not st then
    if b.shownIcon ~= icon then
      b.shownIcon = icon
      b.icon:SetTexture(icon)
    end
    return
  end
  round.Layout(b, st)
  -- No size yet on the frame it is built: drawn on the next tick.
  if not st.size or (icon == st.path and st.size == st.pathSize) then return end
  st.path, st.pathSize = icon, st.size
  local halo = st.size * round.iconShare * round.ringDisc / F.haloShare
  st.halo:SetWidth(halo)
  st.halo:SetHeight(halo)
  local n
  for n = 1, round.strips do
    if st.inDisc[n] then
      st.strips[n]:SetTexture(icon)
      st.strips[n]:Show()
    else
      st.strips[n]:Hide()
    end
  end
end

-- Mobile: over the spell buttons, following the HUD; a tap in Edit Mode goes
-- to the anchor (core/radialhud.lua H.Layer).
function F.Layer(b, editing)
  local arc = UnrealUIMobile and UnrealUIMobile.hudArc
  if arc and arc.Lift then
    arc.Lift(b)
    arc.Layer(F.anchor, b)
  end
  if b.editing ~= editing then
    b.editing = editing
    b:EnableMouse(not editing)
  end
end

function F.HudVisible()
  local M = UnrealUIMobile
  if not (U.mobile and M and M.hudExtra and M.hudExtra.HudVisible) then
    return true
  end
  local ok, shown = pcall(M.hudExtra.HudVisible)
  return not ok or shown and true or false
end

function F.Refresh()
  if not F.Register() then return end
  local editing = U.IsUnlocked and U.IsUnlocked() and true or false
  local food = F.Offer()
  -- Automatic: no tap needed, so the button only shows in Edit Mode.
  local auto = F.AutoEnabled()
  if auto and not editing then F.AutoStep(food) end
  if editing or (food and not auto and F.HudVisible()) then
    local b = F.Build()
    F.Draw(b, food and food.icon or F.fallback)
    if not b:IsShown() then b:Show() end
    if U.mobile then F.Layer(b, editing) end
  elseif F.button and F.button:IsShown() then
    F.button:Hide()
    if type(U.HideInfoTooltip) == "function" then pcall(U.HideInfoTooltip) end
  end
end

local P = U.RegisterModule("petfeed")

function P:OnEnable()
  if not pf.IsHunter() then return end
  U.RegisterEvent("BAG_UPDATE", F.MarkDirty)
  U.RegisterEvent("UI_ERROR_MESSAGE", F.OnError)
  U.RegisterUpdate("petfeed.button", F.period, F.Refresh)
end
