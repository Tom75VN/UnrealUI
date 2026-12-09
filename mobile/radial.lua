-- unrealUI :: mobile/radial.lua
--
-- Mobile client: what the radial wheel (core/radial.lua) opens, and its
-- controller input.
--
-- Each segment is one of the Quick Menu's Game Menu entries
-- (quickmicrobar.lua, micro.list), so a window opens exactly as from that tab
-- and is drawn "down" while it is shown. Touch: the Game Menu tab's "Radial
-- menu" entry (also placeable on the HUD); a tap on a segment runs it, a tap
-- outside the wheel or on its middle closes it. Controller: Start held
-- (gamepadbar.lua) opens it, the D-pad moves the focus, A runs it, B goes
-- back, LB / RB turn the page, Y opens the emotes, X sits (R.Handle). With
-- the "Hold, release to use" option, letting go of Start runs the focused
-- segment (R.Release).
--
-- The strings are core/radiallocale.lua's, copied into the mobile catalogue.

if not UnrealUIMobile or not UnrealUI then return end

local M = UnrealUIMobile
local U = UnrealUI
local R = U.Radial
if not R or not U.radialStrings then return end

local code, entries
for code, entries in pairs(U.radialStrings) do
  M.AddStrings(code, entries)
end

M.AddStrings("enUS", { RADIAL = "Radial menu" })
M.AddStrings("frFR", { RADIAL = "Menu radial" })
M.AddStrings("ruRU", { RADIAL = "Радиальное меню" })
M.AddStrings("zhCN", { RADIAL = "轮盘菜单" })

local function Micro(label)
  local qa = M.quickActions
  local micro = qa and qa.micro
  if not micro or not micro.list then return nil end
  local n
  for n = 1, table.getn(micro.list) do
    if micro.list[n].label == label then return micro.list[n], micro end
  end
  return nil
end

local function Entry(text, family, label)
  return {
    label = text,
    family = family,
    available = function()
      local entry, micro = Micro(label)
      return entry ~= nil and micro.Available(entry)
    end,
    run = function()
      local entry, micro = Micro(label)
      if entry then micro.Open(entry) end
    end,
    open = function()
      local entry = Micro(label)
      local window = entry and entry.window and U.G(entry.window)
      if not window or type(window.IsShown) ~= "function" then return false end
      local ok, shown = pcall(window.IsShown, window)
      return ok and shown and shown ~= 0 and true or false
    end,
  }
end

local function InGuild()
  local fn = U.G("IsInGuild") -- DOCUMENTED_NOT_RUNTIME_VERIFIED
  return type(fn) ~= "function" or fn()
end

-- Honor: the Character window's own page (mobile/characterpages.lua), else
-- the client's Character window on HonorFrame, as the Honor tab does.
local function OpenHonor()
  local ch = M.character
  if not ch then return end
  if ch:Open() and ch.PageFor("honor") then
    ch.page = "honor"
    ch.dirty = true
    pcall(ch.Refresh, ch)
    return
  end
  if U.G("HonorFrame") then ch:OpenNative("HonorFrame") end
end

local function HonorShown()
  local ch = M.character
  if ch and ch.shown and ch.page == "honor" then return true end
  local frame = U.G("HonorFrame")
  if not frame or type(frame.IsVisible) ~= "function" then return false end
  local ok, shown = pcall(frame.IsVisible, frame)
  return ok and shown and shown ~= 0 and true or false
end

-- Game Menu: latency / frame rate tooltip while the controller's focus is on
-- it (a tap runs it at once). Character does not also open the bags here, as
-- Forever's does: both are fullscreen windows on mobile.
local menu = Entry("RADIAL_MENU", "gamemenu", "MAIN_MENU")
menu.tooltip = R.PerfLines

R.Define({
  bags = Entry("RADIAL_BAGS", "bags", "BAGS"),
  professions = Entry("RADIAL_PROFESSIONS", "professions", "PROFESSIONS"),
  character = Entry("RADIAL_CHARACTER", "character", "CHARACTER"),
  talents = Entry("RADIAL_TALENTS", "talents", "TALENTS"),
  quests = Entry("RADIAL_QUESTS", "quests", "QUEST_LOG"),
  chat = {
    label = "RADIAL_CHAT", family = "chat",
    available = function() return type(U.G("ChatFrame_OpenChat")) == "function" end,
    run = function() U.G("ChatFrame_OpenChat")("") end,
  },
  menu = menu,
  spellbook = Entry("RADIAL_SPELLBOOK", "spellbook", "SPELLBOOK"),
  finder = Entry("RADIAL_FINDER", "groupfinder", "GROUP_FINDER"),
  social = Entry("RADIAL_SOCIAL", "social", "SOCIAL"),
  map = Entry("RADIAL_MAP", "worldmap", "WORLD_MAP"),
  -- The Social window's Guild tab (mobile/social.lua), greyed out outside a guild.
  guild = {
    label = "RADIAL_GUILD", family = "communities",
    disabledText = "RADIAL_NO_GUILD",
    available = function() return M.social ~= nil end,
    enabled = InGuild,
    run = function() M.social.Toggle("guild") end,
    open = function()
      local so = M.social
      return so ~= nil and so.shown and so.tab == "guild" or false
    end,
  },
  pvp = {
    label = "RADIAL_PVP", family = "pvp",
    available = function()
      local ch = M.character
      return ch ~= nil and (ch.PageFor("honor") ~= nil
        or (U.G("HonorFrame") ~= nil and type(U.G("ToggleCharacter")) == "function"))
    end,
    run = OpenHonor,
    open = HonorShown,
  },
  -- OPie's Quest Items ring: a page of the usable quest items in the bags.
  questitems = R.QuestItemsEntry(),
  -- OPie's Hearthstones and Travel ring: travel items and teleport spells.
  travel = R.TravelEntry(),
})

-- A controller is the input in use while the pad bar is bound and active.
function R.Pad()
  local bar = M.gamepadBar
  return bar ~= nil and bar.bound and bar.active and true or false
end

-- gamepadbar.lua hands every press here while the wheel is open.
M.radialPad = {
  Active = R.IsOpen,
  Handle = R.Handle,
  Open = R.Open,
  Close = R.Close,
  Release = R.Release,
}
M.radial = R
