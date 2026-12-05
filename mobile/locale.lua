-- unrealUI :: mobile/locale.lua

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local strings = {
  enUS = {
    QUICK_MENU = "Quick Menu",
    ACTIONS = "Actions",
    GAME_MENU = "Game",
    TARGETING = "TARGETING",
    MOVEMENT_DISPLAY = "MOVEMENT & DISPLAY",
    CATEGORY_CHARACTER = "CHARACTER",
    CATEGORY_ADVENTURE = "ADVENTURE",
    CATEGORY_SOCIAL_SYSTEM = "SOCIAL & SYSTEM",
    CUSTOMIZE_SHORTCUTS = "Customize shortcuts",
    ON = "ON",
    CUSTOMIZE_HINT = "Tap a shortcut to change it",
    CHARACTER = "Character",
    SPELLBOOK = "Spellbook",
    PROFESSIONS = "Professions",
    TALENTS = "Talents",
    QUEST_LOG = "Quest Log",
    SOCIAL = "Social",
    GROUP_FINDER = "Group Finder",
    WORLD_MAP = "World Map",
    BAGS = "Bags",
    MAIN_MENU = "Main Menu",
    HELP = "Help",
    SHOW_ON_HUD = "Show on HUD",
    MOVE_HINT = "Drag to move the icon, tap to finish",
    MOVE_HOW = "Hold the icon to move it",
    CUSTOMIZE_HUD = "Customize HUD",
    HUD_HINT = "Tap a button to show it on the HUD",
    ADDONS = "Addons",
    TRACKING = "Tracking",
    MAIL = "Mail",
    BATTLEFIELD = "Battlefield",
    MEETING_STONE = "Meeting Stone",
    NO_MINIMAP_ICONS = "No minimap icons",
  },
  frFR = {
    QUICK_MENU = "Menu rapide",
    ACTIONS = "Actions",
    GAME_MENU = "Jeu",
    TARGETING = "CIBLAGE",
    MOVEMENT_DISPLAY = "MOUVEMENT ET AFFICHAGE",
    CATEGORY_CHARACTER = "PERSONNAGE",
    CATEGORY_ADVENTURE = "AVENTURE",
    CATEGORY_SOCIAL_SYSTEM = "SOCIAL ET SYSTEME",
    CUSTOMIZE_SHORTCUTS = "Personnaliser les raccourcis",
    ON = "OUI",
    CUSTOMIZE_HINT = "Touchez un raccourci pour le changer",
    CHARACTER = "Personnage",
    SPELLBOOK = "Grimoire",
    PROFESSIONS = "Métiers",
    TALENTS = "Talents",
    QUEST_LOG = "Quêtes",
    SOCIAL = "Contacts",
    GROUP_FINDER = "Groupes",
    WORLD_MAP = "Carte",
    BAGS = "Sacs",
    MAIN_MENU = "Menu",
    HELP = "Aide",
    SHOW_ON_HUD = "Afficher à l'écran",
    MOVE_HINT = "Glissez pour déplacer l'icône, touchez pour terminer",
    MOVE_HOW = "Maintenez l'icône pour la déplacer",
    CUSTOMIZE_HUD = "Personnaliser l'écran",
    HUD_HINT = "Touchez un bouton pour l'afficher à l'écran",
    ADDONS = "Addons",
    TRACKING = "Pistage",
    MAIL = "Courrier",
    BATTLEFIELD = "Champ de bataille",
    MEETING_STONE = "Pierre de rencontre",
    NO_MINIMAP_ICONS = "Aucune icone de minicarte",
  },
  ruRU = {
    QUICK_MENU = "Быстрое меню",
    ACTIONS = "Действия",
    GAME_MENU = "Игра",
    TARGETING = "ВЫБОР ЦЕЛИ",
    MOVEMENT_DISPLAY = "ДВИЖЕНИЕ И ИНТЕРФЕЙС",
    CATEGORY_CHARACTER = "ПЕРСОНАЖ",
    CATEGORY_ADVENTURE = "ПРИКЛЮЧЕНИЯ",
    CATEGORY_SOCIAL_SYSTEM = "ОБЩЕНИЕ И СИСТЕМА",
    CUSTOMIZE_SHORTCUTS = "Настроить команды",
    ON = "ВКЛ",
    CUSTOMIZE_HINT = "Нажмите на команду, чтобы изменить",
    CHARACTER = "Персонаж",
    SPELLBOOK = "Заклинания",
    PROFESSIONS = "Профессии",
    TALENTS = "Таланты",
    QUEST_LOG = "Задания",
    SOCIAL = "Общение",
    GROUP_FINDER = "Поиск группы",
    WORLD_MAP = "Карта мира",
    BAGS = "Сумки",
    MAIN_MENU = "Меню",
    HELP = "Помощь",
    SHOW_ON_HUD = "Показывать на экране",
    MOVE_HINT = "Перетащите значок, нажмите для завершения",
    MOVE_HOW = "Удерживайте значок, чтобы переместить",
    CUSTOMIZE_HUD = "Настроить экран",
    HUD_HINT = "Нажмите кнопку, чтобы показать её на экране",
    ADDONS = "Аддоны",
    TRACKING = "Отслеживание",
    MAIL = "Почта",
    BATTLEFIELD = "Поле боя",
    MEETING_STONE = "Камень встреч",
    NO_MINIMAP_ICONS = "Нет значков у миникарты",
  },
  zhCN = {
    QUICK_MENU = "快捷菜单",
    ACTIONS = "动作",
    GAME_MENU = "游戏",
    TARGETING = "目标",
    MOVEMENT_DISPLAY = "移动和显示",
    CATEGORY_CHARACTER = "角色",
    CATEGORY_ADVENTURE = "冒险",
    CATEGORY_SOCIAL_SYSTEM = "社交与系统",
    CUSTOMIZE_SHORTCUTS = "自定义快捷操作",
    ON = "开",
    CUSTOMIZE_HINT = "点击要更换的快捷操作",
    CHARACTER = "角色",
    SPELLBOOK = "法术书",
    PROFESSIONS = "专业技能",
    TALENTS = "天赋",
    QUEST_LOG = "任务日志",
    SOCIAL = "社交",
    GROUP_FINDER = "队伍查找器",
    WORLD_MAP = "世界地图",
    BAGS = "背包",
    MAIN_MENU = "主菜单",
    HELP = "帮助",
    SHOW_ON_HUD = "在屏幕上显示",
    MOVE_HINT = "拖动以移动图标，点击完成",
    MOVE_HOW = "长按图标即可移动",
    CUSTOMIZE_HUD = "自定义屏幕按钮",
    HUD_HINT = "点击按钮以在屏幕上显示",
    ADDONS = "插件",
    TRACKING = "追踪",
    MAIL = "邮件",
    BATTLEFIELD = "战场",
    MEETING_STONE = "集合石",
    NO_MINIMAP_ICONS = "没有小地图图标",
  },
}

local locale = "enUS"
if type(GetLocale) == "function" then
  local ok, value = pcall(GetLocale)
  if ok and strings[value] then locale = value end
end

-- The language picked with the settings window's flags (core/config.lua
-- U.StoreLanguage) wins over the client's, as on desktop (user request,
-- 2026-12-03). Read on each call: SavedVariables are not loaded yet while the
-- files run, and a choice made later shows after the reload it asks for.
local function Active()
  local chosen = type(UnrealUIProfiles) == "table" and UnrealUIProfiles.language
  if type(chosen) == "string" and strings[chosen] then return chosen end
  return locale
end

function M.L(key)
  return strings[Active()][key] or strings.enUS[key] or key
end

-- Adds a feature file's own strings (bagslocale.lua).
function M.AddStrings(name, list)
  local target = strings[name]
  if not target then return end
  local key, value
  for key, value in pairs(list) do target[key] = value end
end
