-- unrealUI :: mobile/quest.lua
--
-- Mobile client: the quest-giver's pages -- quest list, offer, progress and
-- turn-in -- in the shared dialogue window (dialog.lua, user request
-- 2026-12-04). It stands in for QuestFrame; a tapped item opens its details
-- beside the window.
--
-- Pages are read only on their page event: between a tap and that event the
-- client still holds the previous quest
-- (quest_dialog.stock_flash_on_gossip_to_quest).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local D = M.dialog
if not D then return end
local bw, mc, dt = M.bags, M.merchant, M.bags.detail

M.AddStrings("enUS", {
  QUESTWIN_GOODBYE = "Goodbye", QUESTWIN_ACCEPT = "Accept", QUESTWIN_DECLINE = "Decline",
  QUESTWIN_CONTINUE = "Continue", QUESTWIN_COMPLETE = "Complete Quest",
  QUESTWIN_ACTIVE = "Current Quests", QUESTWIN_AVAILABLE = "Available Quests",
  QUESTWIN_OBJECTIVES = "Quest Objectives", QUESTWIN_REWARDS = "Rewards",
  QUESTWIN_CAN_CHOOSE = "You will be able to choose one of:",
  QUESTWIN_CHOOSE = "Choose your reward:", QUESTWIN_RECEIVE = "You will receive:",
  QUESTWIN_MONEY = "Money:", QUESTWIN_REQUIRED_ITEMS = "Required items",
  QUESTWIN_REQUIRED_MONEY = "Required money:", QUESTWIN_SPELL = "You will learn:",
})
M.AddStrings("frFR", {
  QUESTWIN_GOODBYE = "Au revoir", QUESTWIN_ACCEPT = "Accepter", QUESTWIN_DECLINE = "Refuser",
  QUESTWIN_CONTINUE = "Continuer", QUESTWIN_COMPLETE = "Terminer la quete",
  QUESTWIN_ACTIVE = "Quetes en cours", QUESTWIN_AVAILABLE = "Quetes disponibles",
  QUESTWIN_OBJECTIVES = "Objectifs de la quete", QUESTWIN_REWARDS = "Recompenses",
  QUESTWIN_CAN_CHOOSE = "Vous pourrez choisir parmi :",
  QUESTWIN_CHOOSE = "Choisissez votre recompense :", QUESTWIN_RECEIVE = "Vous recevrez :",
  QUESTWIN_MONEY = "Argent :", QUESTWIN_REQUIRED_ITEMS = "Objets requis",
  QUESTWIN_REQUIRED_MONEY = "Argent requis :", QUESTWIN_SPELL = "Vous apprendrez :",
})
M.AddStrings("ruRU", {
  QUESTWIN_GOODBYE = "До свидания", QUESTWIN_ACCEPT = "Принять",
  QUESTWIN_DECLINE = "Отказаться", QUESTWIN_CONTINUE = "Продолжить",
  QUESTWIN_COMPLETE = "Завершить", QUESTWIN_ACTIVE = "Текущие задания",
  QUESTWIN_AVAILABLE = "Доступные задания", QUESTWIN_OBJECTIVES = "Цели задания",
  QUESTWIN_REWARDS = "Награды", QUESTWIN_CAN_CHOOSE = "Вы сможете выбрать одно из:",
  QUESTWIN_CHOOSE = "Выберите награду:", QUESTWIN_RECEIVE = "Вы получите:",
  QUESTWIN_MONEY = "Деньги:", QUESTWIN_REQUIRED_ITEMS = "Требуемые предметы",
  QUESTWIN_REQUIRED_MONEY = "Требуется денег:", QUESTWIN_SPELL = "Вы изучите:",
})
M.AddStrings("zhCN", {
  QUESTWIN_GOODBYE = "再见", QUESTWIN_ACCEPT = "接受", QUESTWIN_DECLINE = "拒绝",
  QUESTWIN_CONTINUE = "继续", QUESTWIN_COMPLETE = "完成任务",
  QUESTWIN_ACTIVE = "当前任务", QUESTWIN_AVAILABLE = "可接任务",
  QUESTWIN_OBJECTIVES = "任务目标", QUESTWIN_REWARDS = "奖励",
  QUESTWIN_CAN_CHOOSE = "你可以从中选择一项：",
  QUESTWIN_CHOOSE = "选择你的奖励：", QUESTWIN_RECEIVE = "你将获得：",
  QUESTWIN_MONEY = "金钱：", QUESTWIN_REQUIRED_ITEMS = "需要的物品",
  QUESTWIN_REQUIRED_MONEY = "需要金钱：", QUESTWIN_SPELL = "你将学会：",
})

local q = {}
M.questWindow = q

q.pages = { QUEST_GREETING = "greeting", QUEST_DETAIL = "detail",
            QUEST_PROGRESS = "progress", QUEST_COMPLETE = "reward" }
q.scanner = "UnrealUIMobileQuestTip"
q.infoWidth, q.infoSize = 380, 19

-- ---------------------------------------------------------------------------
-- Client reads
-- ---------------------------------------------------------------------------
function q.Value(getter, a)
  local ok, value = M.CallGlobal(getter, a)
  if ok then return value end
  return nil
end

function q.String(getter, a)
  local value = q.Value(getter, a)
  return type(value) == "string" and value or ""
end

function q.Number(getter)
  return tonumber(q.Value(getter)) or 0
end

-- Quest-log titles whose objectives are done.
function q.DoneTitles()
  local done = {}
  local i
  for i = 1, q.Number("GetNumQuestLogEntries") do
    local ok, title, _, _, isHeader, _, complete = M.CallGlobal("GetQuestLogTitle", i)
    if ok and title and not (isHeader and isHeader ~= 0) and complete and complete ~= 0
       and complete ~= -1 then
      done[title] = true
    end
  end
  return done
end

-- The window's items of one kind: "choice", "reward" or "required".
function q.Items(kind, count, selectable)
  local list = {}
  local i
  for i = 1, count do
    local index = i
    local ok, name, texture, number, _, usable = M.CallGlobal("GetQuestItemInfo", kind, i)
    local okLink, link = M.CallGlobal("GetQuestItemLink", kind, i)
    table.insert(list, {
      name = ok and type(name) == "string" and name ~= "" and name or "...",
      texture = ok and texture or nil,
      count = ok and tonumber(number) or 1,
      usable = not ok or kind == "required" or (usable and usable ~= 0) and true or false,
      color = okLink and mc.LinkColor(link) or nil,
      selected = selectable and q.choice == index or false,
      run = function() q.Tap(kind, index, selectable) end,
    })
  end
  return list
end

-- ---------------------------------------------------------------------------
-- Item details, beside the window
-- ---------------------------------------------------------------------------
function q.ReadTip(tip, kind, index)
  if not pcall(tip.SetQuestItem, tip, kind, index) then return nil end
  -- The filled tooltip's own link, for when GetQuestItemLink gives none.
  local okItem, _, link = pcall(function() return tip:GetItem() end)
  q.tipLink = okItem and type(link) == "string" and link or nil
  local ok, count = pcall(tip.NumLines, tip)
  count = ok and tonumber(count) or 0
  local lines = {}
  local i
  for i = 1, count do
    local left = M.G(q.scanner .. "TextLeft" .. i)
    local text = M.TooltipRegionText(left)
    if text then
      local color = { left:GetTextColor() }
      if dt.IsEffect(text) then color = dt.green end
      local right = M.GearTypeText(M.TooltipRegionText(M.G(q.scanner .. "TextRight" .. i)))
      local joined = right and (text .. "  -  " .. right) or text
      table.insert(lines, { text = joined, left = text, right = right, color = color })
    end
  end
  return UnrealUI.itemSets.Extend(tip, lines)
end

function q.HideInfo()
  q.inspect = nil
  if q.info then q.info:Hide() end
end

function q.ShowInfo(kind, index)
  local dialog, k = q.dialog, bw.k
  if not q.info then
    local panel = CreateFrame("Frame", nil, dialog.frame)
    q.info = panel
    panel:SetWidth(q.infoWidth * k)
    panel:SetHeight(120 * k)
    panel:SetPoint("TOPLEFT", dialog.frame, "TOPRIGHT", 12 * k, 0)
    panel:EnableMouse(true)
    panel:SetScript("OnMouseUp", function() q.HideInfo() end)
    bw.Frame(panel, bw.unit)
    q.infoLines = {}
  end
  if q.tip == nil then q.tip = M.CreateScannerTooltip(q.scanner) or false end
  q.tipLink = nil
  local lines = q.tip and M.ScanWithTooltip(q.tip, q.ReadTip, kind, index)
  if type(lines) ~= "table" or table.getn(lines) == 0 then
    local ok, name = M.CallGlobal("GetQuestItemInfo", kind, index)
    lines = { { text = ok and type(name) == "string" and name or "...", color = bw.light } }
  end
  local okLink, link = M.CallGlobal("GetQuestItemLink", kind, index)
  lines[1].color = okLink and mc.LinkColor(link) or lines[1].color

  local pitch, used, y = q.infoSize + 7, 0, 22
  local i, n
  for i = 1, table.getn(lines) do
    local rows = dialog:Wrap(lines[i].text, q.infoWidth - 40, q.infoSize)
    for n = 1, table.getn(rows) do
      used = used + 1
      local label = q.infoLines[used]
      if not label then
        label = bw.Text(q.info, q.infoSize, bw.light)
        q.infoLines[used] = label
      end
      label:ClearAllPoints()
      label:SetPoint("LEFT", q.info, "TOPLEFT", 20 * k, -(y + pitch / 2) * k)
      label:SetText(rows[n])
      bw.Color(label, lines[i].color)
      label:Show()
      y = y + pitch
    end
  end
  for i = used + 1, table.getn(q.infoLines) do q.infoLines[i]:Hide() end

  -- The vendor price of the stack, as the bag details show it.
  local sell = M.ItemSellPrice(okLink and link or q.tipLink)
  if sell and not q.sellMoney then
    q.sellLabel = bw.Text(q.info, q.infoSize, bw.dim)
    q.sellMoney = bw.Money(q.info, q.infoSize)
  end
  if sell then
    local okInfo, _, _, number = M.CallGlobal("GetQuestItemInfo", kind, index)
    local stack = math.max(1, okInfo and tonumber(number) or 1)
    local middle = -(y + pitch / 2) * k
    q.sellLabel:ClearAllPoints()
    q.sellLabel:SetPoint("LEFT", q.info, "TOPLEFT", 20 * k, middle)
    q.sellLabel:SetText(M.L("BAGS_DETAIL_VENDOR"))
    q.sellLabel:Show()
    q.sellMoney.Set(sell * stack, "LEFT", q.info, "TOPLEFT",
                    20 * k + bw.TextWidth(q.sellLabel) + 12 * k, middle, true)
    y = y + pitch
  elseif q.sellMoney then
    q.sellLabel:Hide()
    q.sellMoney.Hide()
  end
  q.info:SetHeight((y + 22) * k)
  q.info:Show()
  q.inspect = kind .. index
  if M.compare and M.compare.panel then
    M.compare.panel.Show(q.info, okLink and link or nil, lines, true)
  end
end

-- A tap on an item: picks it (a turn-in choice) and opens or closes details.
function q.Tap(kind, index, selectable)
  local same = q.inspect == kind .. index
  if selectable then
    q.choice = index
    q.dialog.spec.render(q.dialog)
  end
  if same then q.HideInfo() else q.ShowInfo(kind, index) end
end

-- ---------------------------------------------------------------------------
-- Pages
-- ---------------------------------------------------------------------------
function q.Heading(dialog, key)
  dialog:Gap(14)
  dialog:Text(M.L(key), 24, bw.gold)
  dialog:Gap(8)
end

function q.Title(dialog)
  dialog:Text(q.String("GetTitleText"), 28, bw.gold)
  dialog:Gap(10)
end

function q.Greeting(dialog)
  local greeting = q.String("GetGreetingText")
  if greeting ~= "" then
    dialog:Text(greeting, 20, nil, true)
    dialog:Gap(14)
  end
  local done = q.DoneTitles()
  local function List(heading, number, titleGetter, select, active)
    local count = q.Number(number)
    if count == 0 then return end
    q.Heading(dialog, heading)
    local i
    for i = 1, count do
      local index = i
      local title = q.String(titleGetter, i)
      dialog:Row({ text = title, icon = D.hd .. (active and "questturnin" or "quest"),
                   faded = active and not done[title],
                   run = function() M.CallGlobal(select, index) end })
    end
  end
  List("QUESTWIN_ACTIVE", "GetNumActiveQuests", "GetActiveTitle", "SelectActiveQuest", true)
  List("QUESTWIN_AVAILABLE", "GetNumAvailableQuests", "GetAvailableTitle",
       "SelectAvailableQuest")
end

-- The rewards of the offer and turn-in pages; `picking` on the turn-in.
function q.Rewards(dialog, picking)
  local choices, rewards = q.Number("GetNumQuestChoices"), q.Number("GetNumQuestRewards")
  local money = q.Number("GetRewardMoney")
  local ok, spellTexture, spellName = M.CallGlobal("GetRewardSpell")
  spellTexture = ok and spellTexture or nil
  if choices == 0 and rewards == 0 and money == 0 and not spellTexture then return end
  q.Heading(dialog, "QUESTWIN_REWARDS")
  if choices > 0 then
    dialog:Text(M.L(picking and "QUESTWIN_CHOOSE" or "QUESTWIN_CAN_CHOOSE"), 20, bw.dim)
    dialog:Gap(6)
    dialog:Tiles(q.Items("choice", choices, picking))
  end
  if rewards > 0 then
    dialog:Text(M.L("QUESTWIN_RECEIVE"), 20, bw.dim)
    dialog:Gap(6)
    dialog:Tiles(q.Items("reward", rewards))
  end
  if spellTexture then
    dialog:Text(M.L("QUESTWIN_SPELL"), 20, bw.dim)
    dialog:Gap(6)
    dialog:Tiles({ { texture = spellTexture,
                     name = type(spellName) == "string" and spellName or "" } })
  end
  if money > 0 then dialog:Money(M.L("QUESTWIN_MONEY"), money) end
end

function q.RequiredMoney(dialog)
  local money = q.Number("GetQuestMoneyToGet")
  if money > 0 then
    dialog:Gap(10)
    dialog:Money(M.L("QUESTWIN_REQUIRED_MONEY"), money)
  end
end

function q.Detail(dialog)
  q.Title(dialog)
  dialog:Text(q.String("GetQuestText"), 20)
  q.Heading(dialog, "QUESTWIN_OBJECTIVES")
  dialog:Text(q.String("GetObjectiveText"), 20)
  q.RequiredMoney(dialog)
  q.Rewards(dialog)
end

function q.Progress(dialog)
  q.Title(dialog)
  dialog:Text(q.String("GetProgressText"), 20)
  local count = q.Number("GetNumQuestItems")
  if count > 0 then
    q.Heading(dialog, "QUESTWIN_REQUIRED_ITEMS")
    dialog:Tiles(q.Items("required", count))
  end
  q.RequiredMoney(dialog)
end

function q.Reward(dialog)
  q.Title(dialog)
  dialog:Text(q.String("GetRewardText"), 20)
  q.RequiredMoney(dialog)
  q.Rewards(dialog, true)
end

-- Sends a page's answer once: its buttons stay off until the next page.
function q.Answer(getter, a)
  if q.sent then return end
  q.sent = true
  q.HideInfo()
  q.dialog.buttons[1].SetOn(false)
  M.CallGlobal(getter, a)
end

function q.Buttons(dialog)
  local function Leave() dialog:Close() end
  local bye = { text = M.L("QUESTWIN_GOODBYE"), run = Leave, back = true }
  if q.page == "detail" then
    dialog:Buttons({
      { text = M.L("QUESTWIN_ACCEPT"), off = q.sent,
        run = function() q.Answer("AcceptQuest") end },
      { text = M.L("QUESTWIN_DECLINE"),
        run = function() M.CallGlobal("DeclineQuest") end },
    })
  elseif q.page == "progress" then
    local completable = q.Value("IsQuestCompletable")
    dialog:Buttons({
      { text = M.L("QUESTWIN_CONTINUE"),
        off = q.sent or not completable or completable == 0,
        run = function() q.Answer("CompleteQuest") end },
      bye,
    })
  elseif q.page == "reward" then
    local choices = q.Number("GetNumQuestChoices")
    -- A single choice is no choice to make.
    if choices == 1 then q.choice = 1 end
    dialog:Buttons({
      { text = M.L("QUESTWIN_COMPLETE"), off = q.sent or (choices > 1 and not q.choice),
        run = function() q.Answer("GetQuestReward", q.choice or 0) end },
      bye,
    })
  else
    dialog:Buttons({ bye })
  end
end

function q.Render(dialog)
  local name, unit = D.Npc()
  -- A quest from an item or an object has no NPC.
  dialog:Header(name or q.String("GetTitleText"), name and mc.Subname() or nil, unit,
                D.hd .. "quest")
  q.Buttons(dialog)
  dialog:Begin()
  if q.page == "greeting" then
    q.Greeting(dialog)
  elseif q.page == "detail" then
    q.Detail(dialog)
  elseif q.page == "progress" then
    q.Progress(dialog)
  else
    q.Reward(dialog)
  end
  dialog:End()
end

function q.Ready()
  if not q.page then return false end
  if q.page == "greeting" then
    return q.String("GetGreetingText") ~= "" or q.Number("GetNumActiveQuests") > 0
           or q.Number("GetNumAvailableQuests") > 0
  end
  return q.String("GetTitleText") ~= ""
end

q.dialog = D.New({ name = "UnrealUIMobileQuest", root = "QuestFrame",
                   close = function() M.CallGlobal("CloseQuest") end,
                   ready = q.Ready, render = q.Render,
                   onHide = function() q.HideInfo() end })

local events = CreateFrame("Frame")
local names = { "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE",
                "QUEST_FINISHED", "QUEST_ITEM_UPDATE" }
local i
for i = 1, table.getn(names) do events:RegisterEvent(names[i]) end
events:SetScript("OnEvent", function(_, name)
  name = name or event
  if name == "QUEST_FINISHED" then
    q.page = nil
    q.dialog:Finish()
  elseif name == "QUEST_ITEM_UPDATE" then
    -- Item names arrived: the same page again.
    if q.page and q.dialog:Shown() then q.dialog:Request(true) end
  else
    q.page, q.choice, q.sent = q.pages[name], nil, nil
    q.HideInfo()
    q.dialog:Request()
  end
end)
