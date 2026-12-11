-- unrealUI :: core/petfood.lua
--
-- Hunter: while Feed Pet waits for an item, the bags dim everything the pet
-- does not eat (user request 2026-12-11). Both bag windows ask
-- U.PetFoodDims(link) and register with U.OnPetFoodChanged.
--
-- No API names the spell that waits for a target, so the cast is noted from a
-- post-hook of UseAction / CastSpell / CastSpellByName and held while
-- SpellIsTargeting answers.
--
-- No API names an item's diet either. The item numbers are the vanilla ones of
-- Feed-O-Matic's FOM_Foods.lua; GetPetFoodTypes (documented, localized, not
-- runtime-verified) names the diets of the pet. The pet's refusal of food far
-- below its level is not modelled: this client reports no item level.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUI then return end
local U = UnrealUI

local pf = {
  period = 0.1,             -- seconds between reads of the waiting spell
  grace = 0.5,              -- seconds for the cast to start waiting
  icon = "ability_hunter_beasttraining",
  -- Feed Pet by name, for CastSpellByName.
  -- Cyrillic stems skip the first letter: its case is not folded here.
  names = { "feed pet", "nourrir le familier", "ормление питомца",
            "акормить питомца", "喂养宠物" },
  listeners = {},
  -- `words`: parts of the diet's name as GetPetFoodTypes may answer it.
  diets = {
    { words = { "meat", "viande", "ясо", "肉" }, items = [[
      117 723 729 769 1015 1017 1080 1081 2287 2672 2673 2677 2679 2680 2681
      2684 2685 2687 2886 2888 2924 3173 3220 3404 3662 3667 3712 3726 3727
      3728 3729 3730 3731 3770 3771 4457 4599 4739 5051 5465 5467 5469 5470
      5471 5472 5474 5477 5478 5479 5480 6890 7097 8952 9681 11444 12037
      12184 12202 12203 12204 12205 12208 12209 12210 12213 12223 12224
      13851 17119 17222 17407 18045 19223 19224 19304 19305 19306 19995
      20074 20424 21023 21024 21235 ]] },
    { words = { "fish", "poisson", "ыб", "鱼" }, items = [[
      787 1326 2674 2675 2682 4592 4593 4594 4603 4655 5095 5468 5476 5503
      5504 5527 6038 6289 6290 6291 6303 6308 6316 6317 6361 6362 6887 6889
      7974 8364 8365 8957 8959 12206 12207 12216 12238 13546 13754 13755
      13756 13758 13759 13760 13888 13889 13890 13893 13927 13928 13929
      13930 13932 13933 13934 13935 15924 16766 16971 19996 21071 21072
      21153 21217 21552 ]] },
    { words = { "cheese", "fromage", "ыр", "奶酪" }, items = [[
      414 422 1707 2070 3665 3927 8932 12218 17406 ]] },
    { words = { "bread", "pain", "леб", "面包" }, items = [[
      2683 3666 4540 4541 4542 4544 4601 8950 13724 16169 17197 19301 19696
      20857 ]] },
    { words = { "fruit", "рукт", "水果" }, items = [[
      4536 4537 4538 4539 4602 8953 11950 13810 16168 19994 20031 20516
      21030 21031 21033 22324 ]] },
    { words = { "fungus", "champignon", "риб", "蘑菇" }, items = [[
      3448 4604 4605 4606 4607 4608 8948 ]] },
  },
}

-- Of the numbers above: materials a cook may want to keep, and food that gives
-- the player a stat buff (Feed-O-Matic's tags). core/petfeed.lua uses plain
-- food first, these last.
pf.raw = [[
  723 729 769 1015 1080 1081 2672 2673 2674 2675 2677 2886 2924 3173 3404
  3667 3712 3730 3731 4603 4655 4739 5051 5465 5467 5468 5469 5470 5471 5503
  5504 6289 6291 6303 6308 6317 6361 6362 6889 7974 8365 12037 12184 12202
  12203 12204 12205 12206 12207 12208 12223 13754 13755 13756 13758 13759
  13760 13888 13889 13890 13893 15924 20424 21024 ]]
pf.buff = [[
  1017 2680 2683 2684 2687 2888 3220 3662 3665 3666 3726 3727 3728 3729 4457
  5472 5474 5476 5477 5479 5480 5527 6038 11950 12209 12210 12213 12216 12218
  12224 13810 13851 13927 13928 13929 13932 13934 16971 17197 17222 18045
  20074 20516 21023 21072 21217 ]]
U.petFood = pf

function pf.Targeting()
  local fn = U.G("SpellIsTargeting")
  if type(fn) ~= "function" then return false end
  local ok, value = pcall(fn)
  return ok and value and value ~= 0 and true or false
end

function pf.Fold(text)
  if type(U.SearchFold) == "function" then return U.SearchFold(text) end
  return string.lower(text)
end

-- Item numbers the pet eats, or nil when no diet could be read.
function pf.ReadDiet()
  local fn = U.G("GetPetFoodTypes")
  if type(fn) ~= "function" then return nil end
  local ok, a, b, c, d, e, f = pcall(fn)
  if not ok or type(a) ~= "string" then return nil end
  local text = pf.Fold(table.concat({ a, b or "", c or "", d or "", e or "",
                                      f or "" }, ","))
  -- Kept per diet: the bag's item panel asks on every redraw.
  if text == pf.dietText then return pf.dietItems end
  local eaten
  local n, w
  for n = 1, table.getn(pf.diets) do
    local diet = pf.diets[n]
    for w = 1, table.getn(diet.words) do
      if string.find(text, diet.words[w], 1, true) then
        eaten = eaten or {}
        local id
        for id in (string.gmatch or string.gfind)(diet.items, "%d+") do
          eaten[tonumber(id)] = true
        end
        break
      end
    end
  end
  pf.dietText, pf.dietItems = text, eaten
  return eaten
end

function pf.Has(eaten, link)
  local _, _, id = string.find(link or "", "item:(%d+)")
  return id and eaten[tonumber(id)] and true or false
end

-- True while the pet is being fed and `link` (nil: empty slot) is not its food.
function U.PetFoodDims(link)
  local eaten = pf.eaten
  if not eaten then return false end
  return not pf.Has(eaten, link)
end

function pf.IsHunter()
  local ok, _, class = pcall(UnitClass, "player")
  return ok and class == "HUNTER"
end

-- Whether the pet that is out eats `link`.
function U.PetEats(link)
  if not link or not pf.IsHunter() then return false end
  local eaten = pf.ReadDiet()
  return eaten and pf.Has(eaten, link) or false
end

-- Starts Feed Pet: from an action slot holding it when there is one (the
-- verified casting route here), else by the spellbook's own name.
function pf.CastFeed()
  local slot
  for slot = 1, 120 do
    if pf.IsFeedTexture("GetActionTexture", slot) then
      pcall(U.G("UseAction"), slot)
      return
    end
  end
  local book = U.G("BOOKTYPE_SPELL") or "spell"
  for slot = 1, 400 do
    local ok, name = pcall(GetSpellName, slot, book)
    if not ok or not name then return end
    if pf.IsFeedTexture("GetSpellTexture", slot, book) then
      pcall(U.G("CastSpellByName"), name)
      return
    end
  end
end

-- Feeds the pet the item in the bag slot. A refused cast (combat, no pet in
-- reach) leaves the item where it is: the client says why.
function U.FeedPet(bag, slot)
  -- Casting Feed Pet while it already waits would cancel it.
  if not (pf.eaten and pf.Targeting()) then
    if pf.Targeting() then return end
    pf.CastFeed()
  end
  if pf.Targeting() then U.PickupContainerSlot(bag, slot) end
end

-- Whether `link` is some pet's food, with or without a pet out (Hunters).
function U.IsPetFood(link)
  if not pf.IsHunter() then return false end
  if not pf.every then
    pf.every = {}
    local n, id
    for n = 1, table.getn(pf.diets) do
      for id in (string.gmatch or string.gfind)(pf.diets[n].items, "%d+") do
        pf.every[tonumber(id)] = true
      end
    end
  end
  return pf.Has(pf.every, link)
end

-- Feeds the pet from the first stack of item `id` (run by the feed macro).
function U.FeedPetItem(id)
  if U.CursorBusy() then return end
  local bag, slot
  for bag = 0, 4 do
    for slot = 1, U.ContainerSlotCount(bag) do
      local _, _, held = string.find(U.ContainerSlotLink(bag, slot) or "", "item:(%d+)")
      if tonumber(held) == id then
        U.FeedPet(bag, slot)
        return
      end
    end
  end
end

-- The macro icon showing `texture`, else the first one.
function pf.MacroIcon(texture)
  local function File(path)
    local _, _, name = string.find(string.lower(tostring(path)), "([^\\/]+)$")
    return name
  end
  local want = File(texture)
  local ok, count = pcall(U.G("GetNumMacroIcons"))
  local i
  for i = 1, ok and tonumber(count) or 0 do
    local got, path = pcall(U.G("GetMacroIconInfo"), i)
    if got and File(path) == want then return i end
  end
  return 1
end

-- The action bar refuses food without a Use effect (client probe 2026-12-11),
-- so a macro with the food's icon goes there instead. Returns the index of the
-- macro for `link`, made as a character macro when new; nil when none is free.
function U.PetFoodMacro(link, texture)
  local _, _, id = string.find(link or "", "item:(%d+)")
  local _, _, name = string.find(link or "", "%[(.-)%]")
  if not id or not name then return nil end
  local body = "/script UnrealUI.FeedPetItem(" .. id .. ")"
  local i
  for i = 1, 36 do
    local ok, _, _, text = pcall(U.G("GetMacroInfo"), i)
    if ok and text and string.find(text, body, 1, true) then return i end
  end
  -- 16 bytes of name, not cut inside a UTF-8 letter.
  local cut = 16
  while cut > 1 do
    local byte = string.byte(name, cut + 1)
    if not byte or byte < 128 or byte > 191 then break end
    cut = cut - 1
  end
  local ok, index = pcall(U.G("CreateMacro"), string.sub(name, 1, cut),
                          pf.MacroIcon(texture), body, nil, 1)
  index = ok and tonumber(index) or 0
  return index > 0 and index or nil
end

-- Whether action `slot` holds a feed macro: its name is the food's, which the
-- mobile buttons do not show (user request 2026-12-11).
function U.IsFeedMacroSlot(slot)
  local got, name = pcall(U.G("GetActionText"), slot)
  if not got or type(name) ~= "string" or name == "" then return false end
  local found, index = pcall(U.G("GetMacroIndexByName"), name)
  if not found or not tonumber(index) or tonumber(index) < 1 then return false end
  local ok, _, _, body = pcall(U.G("GetMacroInfo"), tonumber(index))
  return ok and type(body) == "string" and
         string.find(body, "UnrealUI.FeedPetItem(", 1, true) ~= nil or false
end

function U.OnPetFoodChanged(fn)
  if type(fn) == "function" then table.insert(pf.listeners, fn) end
end

function pf.Set(eaten)
  if pf.eaten == eaten then return end
  pf.eaten = eaten
  local n
  for n = 1, table.getn(pf.listeners) do
    local ok, err = pcall(pf.listeners[n])
    if not ok then U.Error("pet food listener: " .. tostring(err)) end
  end
end

function pf.Stop()
  U.UnregisterUpdate("petfood.watch")
  pf.deadline = nil
  pf.Set(nil)
end

-- Registered only from a Feed Pet cast until its spell stops waiting.
function pf.Watch()
  if pf.Targeting() then
    pf.deadline = nil
    if not pf.eaten then pf.Set(pf.ReadDiet()) end
  elseif not pf.deadline or GetTime() > pf.deadline then
    pf.Stop()
  end
end

-- Any other cast ends the feeding.
function pf.Cast(feeding)
  if not feeding then
    if pf.eaten or pf.deadline then pf.Stop() end
    return
  end
  pf.deadline = GetTime() + pf.grace
  U.RegisterUpdate("petfood.watch", pf.period, pf.Watch)
  pf.Watch()
end

function pf.IsFeedTexture(name, a, b)
  local fn = U.G(name)
  if type(fn) ~= "function" then return false end
  local ok, texture = pcall(fn, a, b)
  if not ok or type(texture) ~= "string" then return false end
  return string.find(string.lower(texture), pf.icon, 1, true) ~= nil
end

function pf.OnUseAction(slot)
  pf.Cast(pf.IsFeedTexture("GetActionTexture", slot))
end

function pf.OnCastSpell(id, book)
  pf.Cast(pf.IsFeedTexture("GetSpellTexture", id, book))
end

function pf.OnCastByName(name)
  local text = type(name) == "string" and pf.Fold(name) or ""
  local n
  for n = 1, table.getn(pf.names) do
    if string.find(text, pf.names[n], 1, true) then
      pf.Cast(true)
      return
    end
  end
  pf.Cast(false)
end

local P = U.RegisterModule("petfood")

function P:OnEnable()
  if not pf.IsHunter() then return end
  U.PostHookGlobal("UseAction", pf.OnUseAction)
  U.PostHookGlobal("CastSpell", pf.OnCastSpell)
  U.PostHookGlobal("CastSpellByName", pf.OnCastByName)
end
