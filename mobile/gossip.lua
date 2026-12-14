-- unrealUI :: mobile/gossip.lua
--
-- Mobile client: the NPC dialogue (gossip) window (user requests 2026-12-04):
-- centred greeting, one row per quest or option and Goodbye, in the shared
-- dialogue window (dialog.lua). Closing it calls CloseGossip; GOSSIP_CLOSED
-- closes it. Quest pages are quest.lua's.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local D = M.dialog
if not D then return end

M.AddStrings("enUS", { GOSSIP_GOODBYE = "Goodbye" })
M.AddStrings("frFR", { GOSSIP_GOODBYE = "Au revoir" })
M.AddStrings("ruRU", { GOSSIP_GOODBYE = "До свидания" })
M.AddStrings("zhCN", { GOSSIP_GOODBYE = "再见" })

local gs = {}
M.gossip = gs

-- One icon per option token.
gs.tokens = { gossip = "speak", vendor = "buy", auctioneer = "buy", taxi = "flightmaster",
              trainer = "trainer", banker = "lootall", binder = "interact",
              healer = "interact", tabard = "speak", battlemaster = "speak" }

-- A getter's flat list as pairs (name, second value). The three lists are
-- numbered separately; the index is the select call's argument.
function gs.Pairs(getter)
  local list = {}
  local fn = M.G(getter)
  if type(fn) ~= "function" then return list end
  -- Strings and numbers only, so the constructor keeps every value.
  local values = { pcall(fn) }
  if not values[1] then return list end
  local i
  for i = 2, table.getn(values), 2 do
    table.insert(list, { text = values[i], extra = values[i + 1] })
  end
  return list
end

-- Quests to take, quests to turn in, then talk options: the client's order.
function gs.Entries()
  local entries = {}
  local function Add(getter, select, icon)
    local list = gs.Pairs(getter)
    local i
    for i = 1, table.getn(list) do
      if type(list[i].text) == "string" and list[i].text ~= "" then
        local index = i
        table.insert(entries, { text = list[i].text, icon = D.hd .. icon(list[i]),
                                run = function() M.CallGlobal(select, index) end })
      end
    end
  end
  Add("GetGossipAvailableQuests", "SelectGossipAvailableQuest",
      function() return "quest" end)
  Add("GetGossipActiveQuests", "SelectGossipActiveQuest",
      function() return "questturnin" end)
  Add("GetGossipOptions", "SelectGossipOption", function(option)
    local token = type(option.extra) == "string" and string.lower(option.extra)
    return gs.tokens[token] or "speak"
  end)
  return entries
end

-- The client's own string first: each GetGossipText call may pick another line.
function gs.Greeting()
  local native = M.G("GossipGreetingText")
  if native then
    local ok, text = pcall(native.GetText, native)
    if ok and type(text) == "string" and text ~= "" then return text end
  end
  local ok, text = M.CallGlobal("GetGossipText")
  return ok and type(text) == "string" and text or ""
end

function gs.Ready(dialog)
  dialog.greeting, dialog.entries = gs.Greeting(), gs.Entries()
  return dialog.greeting ~= "" or table.getn(dialog.entries) > 0
end

function gs.Render(dialog)
  local name, unit = D.Npc()
  dialog:Header(name, M.merchant.Subname(), unit)
  dialog:Buttons({ { text = M.L("GOSSIP_GOODBYE"), back = true,
                    run = function() dialog:Close() end } })
  dialog:Begin()
  local greeting = dialog.greeting
  if greeting ~= "" then
    dialog:Text(greeting, 20, nil, true)
    dialog:Gap(22)
  end
  local entries = dialog.entries
  local i
  for i = 1, table.getn(entries) do dialog:Row(entries[i]) end
  dialog:End()
end

gs.dialog = D.New({ name = "UnrealUIMobileGossip", root = "GossipFrame",
                    close = function() M.CallGlobal("CloseGossip") end,
                    ready = gs.Ready, render = gs.Render })

local events = CreateFrame("Frame")
events:RegisterEvent("GOSSIP_SHOW")
events:RegisterEvent("GOSSIP_CLOSED")
events:SetScript("OnEvent", function(_, name)
  if (name or event) == "GOSSIP_CLOSED" then
    gs.dialog:Finish()
  else
    gs.dialog:Request()
  end
end)
