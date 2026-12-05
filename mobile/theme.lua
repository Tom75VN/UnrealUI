-- unrealUI :: mobile/theme.lua
--
-- Mobile client: the desktop theme (Modern, Modern WoW, Classic WoW) is read
-- from the saved desktop profile and applies only to the unit frames, the
-- party / raid frames and the nameplates (user request 2026-12-02). Every
-- other mobile surface keeps its one look.
--
-- Read-only: core/config.lua owns UnrealUIProfiles (it runs on mobile too,
-- for the settings window, so a theme picked there is read here).
-- Profile choice follows core/config.lua U.LoadConfig: the character's active
-- profile, else its assignment, else its own "Name - Realm" profile. No profile
-- (a device that never ran the desktop addon) keeps Modern WoW, the desktop
-- default and the mobile look before this file.
-- Like desktop, the theme is fixed for the session: read once, after login.

if not UnrealUIMobile then return end

local M = UnrealUIMobile

local theme = {}
M.theme = theme

theme.FALLBACK = "modern-wow"
theme.KNOWN = { ["modern"] = true, ["modern-wow"] = true, ["classic-wow"] = true }

local function Name(value)
  return type(value) == "string" and value ~= "" and value or nil
end

function theme.CharacterKey()
  local ok, name = pcall(UnitName, "player")
  local ok2, realm = pcall(GetRealmName)
  name = ok and Name(name) or nil
  realm = ok2 and Name(realm) or nil
  if name and realm then return name .. " - " .. realm end
  return name
end

function theme.Profile()
  local store = UnrealUIProfiles
  if type(store) ~= "table" or type(store.profiles) ~= "table" then return nil end
  local profiles = store.profiles
  local active = type(UnrealUIProfileDB) == "table" and Name(UnrealUIProfileDB.active)
  if active and type(profiles[active]) == "table" then return profiles[active] end
  local key = theme.CharacterKey()
  if not key then return nil end
  local assigned = type(store.assignments) == "table" and Name(store.assignments[key])
  if assigned and type(profiles[assigned]) == "table" then return profiles[assigned] end
  if type(profiles[key]) == "table" then return profiles[key] end
  return nil
end

function theme.Style()
  if theme.style then return theme.style end
  local profile = theme.Profile()
  local style = profile and profile.themeStyle
  if not theme.KNOWN[style] then style = theme.FALLBACK end
  -- Only cached once the character is known, so an early call cannot fix
  -- the fallback for the session.
  if theme.CharacterKey() then theme.style = style end
  return style
end

-- The look one surface draws: Classic WoW can hand the unit frames or the
-- party frames to Modern WoW (desktop core/theme.lua, Settings > Classic
-- modules; stored in the profile's modules.classicwow).
function theme.Surface(id)
  local style = theme.Style()
  if style ~= "classic-wow" or not id then return style end
  local profile = theme.Profile()
  local modules = profile and profile.modules
  local classic = type(modules) == "table" and modules.classicwow
  if type(classic) == "table" and classic[id] == true then return "modern-wow" end
  return style
end
