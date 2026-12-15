-- unrealUI :: core/geartype.lua
--
-- Item tooltips on a translated client still name the weapon or armor type in
-- English on the right ("Axe" beside a translated "Main Hand"). This rewrites
-- that word in the client's language; both clients.
--
-- Keyed on GetLocale(), not on UnrealUI's own language: the rest of the
-- tooltip is client text. Only an exact English type name is replaced, so a
-- client that already translates it is left alone. frFR is ASCII only (the
-- client's font draws French diacritics incorrectly).

local hosts = {}
if UnrealUI then table.insert(hosts, UnrealUI) end
if UnrealUIMobile then table.insert(hosts, UnrealUIMobile) end
if table.getn(hosts) == 0 then return end

local NAMES = {
  zhCN = {
    ["Axe"] = "斧", ["Sword"] = "剑", ["Mace"] = "锤", ["Dagger"] = "匕首",
    ["Staff"] = "法杖", ["Polearm"] = "长柄武器", ["Fist Weapon"] = "拳套",
    ["Bow"] = "弓", ["Gun"] = "枪械", ["Crossbow"] = "弩", ["Wand"] = "魔杖",
    ["Thrown"] = "投掷武器", ["Fishing Pole"] = "鱼竿", ["Cloth"] = "布甲",
    ["Leather"] = "皮甲", ["Mail"] = "锁甲", ["Plate"] = "板甲",
    ["Shield"] = "盾牌", ["Libram"] = "圣契", ["Idol"] = "神像",
    ["Totem"] = "图腾", ["Arrow"] = "箭", ["Bullet"] = "子弹",
  },
  ruRU = {
    ["Axe"] = "Топор", ["Sword"] = "Меч", ["Mace"] = "Дробящее",
    ["Dagger"] = "Кинжал", ["Staff"] = "Посох", ["Polearm"] = "Древковое",
    ["Fist Weapon"] = "Кистевое", ["Bow"] = "Лук",
    ["Gun"] = "Огнестрельное", ["Crossbow"] = "Арбалет", ["Wand"] = "Жезл",
    ["Thrown"] = "Метательное", ["Fishing Pole"] = "Удочка",
    ["Cloth"] = "Ткань", ["Leather"] = "Кожа", ["Mail"] = "Кольчуга",
    ["Plate"] = "Латы", ["Shield"] = "Щит", ["Libram"] = "Манускрипт",
    ["Idol"] = "Идол", ["Totem"] = "Тотем", ["Arrow"] = "Стрелы",
    ["Bullet"] = "Пули",
  },
  frFR = {
    ["Axe"] = "Hache", ["Sword"] = "Epee", ["Mace"] = "Masse",
    ["Dagger"] = "Dague", ["Staff"] = "Baton", ["Polearm"] = "Arme d'hast",
    ["Fist Weapon"] = "Arme de pugilat", ["Bow"] = "Arc",
    ["Gun"] = "Arme a feu", ["Crossbow"] = "Arbalete",
    ["Wand"] = "Baguette", ["Thrown"] = "Arme de jet",
    ["Fishing Pole"] = "Canne a peche", ["Cloth"] = "Tissu",
    ["Leather"] = "Cuir", ["Mail"] = "Mailles", ["Plate"] = "Plaques",
    ["Shield"] = "Bouclier", ["Libram"] = "Libram", ["Idol"] = "Idole",
    ["Totem"] = "Totem", ["Arrow"] = "Fleche", ["Bullet"] = "Balle",
  },
}

-- The type sits on the third line or so; a comparison tooltip adds a heading.
local LAST_LINE = 6

local names, resolved

local function Names()
  if not resolved then
    local ok, locale = pcall(GetLocale)
    if ok and type(locale) == "string" then
      names, resolved = NAMES[locale], true
    end
  end
  return names
end

-- The text to draw for one right-hand tooltip line.
local function Text(text)
  local list = Names()
  return list and text and list[text] or text
end

-- Line names per tooltip, built once: this runs on the tooltip timers.
local lines = {}

local function LineNames(name)
  local list = lines[name]
  if not list then
    list = {}
    local i
    for i = 2, LAST_LINE do table.insert(list, name .. "TextRight" .. i) end
    lines[name] = list
  end
  return list
end

-- Rewrites the type word on a shown client tooltip, by its frame name.
local function Tooltip(name)
  local list = Names()
  if not list then return end
  local frame = getglobal(name)
  if not frame or not frame.IsShown or not frame:IsShown() then return end
  local regions = LineNames(name)
  local i
  for i = 1, LAST_LINE - 1 do
    local label = getglobal(regions[i])
    if label and label.GetText then
      local ok, text = pcall(label.GetText, label)
      if ok and text and list[text] then
        pcall(label.SetText, label, list[text])
      end
    end
  end
end

local index
for index = 1, table.getn(hosts) do
  hosts[index].GearTypeText = Text
  hosts[index].TranslateGearType = Tooltip
end
