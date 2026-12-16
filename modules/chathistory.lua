-- unrealUI :: modules/chathistory.lua
--
-- Desktop: records what each chat window shows and adds it again after a
-- /reload or relog (store: core/chathistory.lua). The window's AddMessage is
-- wrapped when this file loads, so the lines printed before login are caught
-- too: at login the window is emptied, the saved lines are added, then a mark,
-- then this session's lines again. ChatFrame2, the combat log, is left out.

if not UnrealUI or UnrealUI.mobile then return end -- mobile: mobile/chattabs.lua
local U = UnrealUI
local H = U.chatHistory
if not H then return end

local History = U.RegisterModule("chathistory")

local FRAMES = { 1, 3, 4, 5, 6, 7 }
local records = {}
local restored = false

-- Omitted arguments stay omitted rather than becoming explicit nils.
local function Send(record, self, text, r, g, b, id, hold)
  if r == nil then return record.inner(self, text) end
  if id == nil then return record.inner(self, text, r, g, b) end
  if hold == nil then return record.inner(self, text, r, g, b, id) end
  return record.inner(self, text, r, g, b, id, hold)
end

local function Hook(index)
  local frame = U.G("ChatFrame" .. index)
  if not frame or type(frame.AddMessage) ~= "function" then return end
  local record = {
    frame = frame,
    inner = frame.AddMessage,
    key = "ChatFrame" .. index,
    early = {}, -- lines shown before the saved ones could be read
  }
  table.insert(records, record)
  frame.AddMessage = function(self, text, r, g, b, id, hold)
    if type(text) == "string" and text ~= "" then
      if restored then
        H.Add(record.key, H.KEEP, text, r, g, b)
      elseif table.getn(record.early) < H.KEEP then
        table.insert(record.early,
                     { text = text, r = r, g = g, b = b, id = id, hold = hold })
      end
    end
    return Send(record, self, text, r, g, b, id, hold)
  end
end

local function Restore(record)
  local early = record.early
  record.early = {}
  if not H.Enabled() then return end

  local saved = H.Lines(record.key)
  local count = table.getn(saved)
  local i
  if count > 0 then
    pcall(record.frame.Clear, record.frame)
    for i = 1, count do
      local e = saved[i]
      if H.Valid(e) then
        pcall(Send, record, record.frame, e.text, e.r, e.g, e.b)
      end
    end
    pcall(Send, record, record.frame, U.L("CHAT_HISTORY_MARK"), 1, 0.82, 0)
    for i = 1, table.getn(early) do
      local e = early[i]
      pcall(Send, record, record.frame, e.text, e.r, e.g, e.b, e.id, e.hold)
    end
  end
  for i = 1, table.getn(early) do
    local e = early[i]
    H.Add(record.key, H.KEEP, e.text, e.r, e.g, e.b)
  end
end

function H.OnClear()
  local i
  for i = 1, table.getn(records) do
    pcall(records[i].frame.Clear, records[i].frame)
  end
end

function History:OnEnable()
  local i
  for i = 1, table.getn(records) do
    local ok, err = pcall(Restore, records[i])
    if not ok then U.Error("chat history: " .. tostring(err)) end
  end
  restored = true
end

local index
for index = 1, table.getn(FRAMES) do
  pcall(Hook, FRAMES[index])
end
