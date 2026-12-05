-- unrealUI :: mobile/tutorialdiag.lua (temporary: tip popup dump)
if not UnrealUIMobile then return end

local D = { done = false, start = nil, events = {} }

local function R(o, m, a)
  local f = o and o[m]
  if type(f) ~= "function" then return nil end
  local ok, x, y, z, w, v = pcall(f, o, a)
  if ok then return x, y, z, w, v end
end

local function N(v) if type(v) == "number" then return string.format("%.0f", v) end return tostring(v) end

local function P(o)
  local p, rel, rp, x, y = R(o, "GetPoint", 1)
  if not p then return "-" end
  return p .. ">" .. tostring(rel and R(rel, "GetName")) .. ":" .. tostring(rp) .. " " .. N(x) .. "," .. N(y)
end

local function Dump(f, pre, depth, out)
  if table.getn(out) > 300 then return end
  local kind = R(f, "GetObjectType")
  table.insert(out, pre .. tostring(kind) .. " " .. tostring(R(f, "GetName")) .. " sh=" .. tostring(R(f, "IsShown"))
    .. " " .. N(R(f, "GetWidth")) .. "x" .. N(R(f, "GetHeight")) .. " " .. P(f)
    .. " st=" .. tostring(R(f, "GetFrameStrata")) .. " lv=" .. tostring(R(f, "GetFrameLevel"))
    .. " mouse=" .. tostring(R(f, "IsMouseEnabled"))
    .. (kind == "Button" and (" txt=" .. tostring(R(f, "GetText"))) or "")
    .. (kind == "CheckButton" and (" chk=" .. tostring(R(f, "GetChecked"))) or ""))
  local scripts = { "OnShow", "OnHide", "OnClick", "OnUpdate", "OnEvent" }
  local s
  for s = 1, table.getn(scripts) do
    local h = R(f, "GetScript", scripts[s])
    if h then table.insert(out, pre .. "  script " .. scripts[s]) end
  end
  local regions = { f:GetRegions() }
  local n
  for n = 1, table.getn(regions) do
    local r = regions[n]
    local rk = R(r, "GetObjectType")
    local line = pre .. "  r:" .. tostring(rk) .. " " .. tostring(R(r, "GetName")) .. " sh=" .. tostring(R(r, "IsShown"))
      .. " " .. tostring(R(r, "GetDrawLayer")) .. " " .. N(R(r, "GetWidth")) .. "x" .. N(R(r, "GetHeight")) .. " " .. P(r)
    if rk == "Texture" then line = line .. " tex=" .. tostring(R(r, "GetTexture"))
    elseif rk == "FontString" then line = line .. " text=" .. tostring(R(r, "GetText"))
    end
    table.insert(out, line)
  end
  if depth >= 4 then return end
  local kids = { f:GetChildren() }
  for n = 1, table.getn(kids) do Dump(kids[n], pre .. "  ", depth + 1, out) end
end

local function Store()
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  if type(UnrealUIDiagDB.mobileTutorial) ~= "table" then UnrealUIDiagDB.mobileTutorial = {} end
  return UnrealUIDiagDB.mobileTutorial
end

local function Save(tag)
  local out = {}
  local f = getglobal("TouchTutorialFrame")
  if f then pcall(Dump, f, "", 0, out) else out[1] = "missing" end
  local d = getglobal("TouchTutorialDriver")
  if d then pcall(Dump, d, "drv ", 3, out) end
  Store()[tag] = out
end

local function Globals()
  local out = {}
  local k, v
  for k, v in pairs(getfenv(0)) do
    if type(k) == "string" and string.find(string.lower(k), "tutorial") then
      local line = k .. " = " .. type(v)
      if type(v) == "string" or type(v) == "number" or type(v) == "boolean" then
        line = line .. " " .. string.sub(tostring(v), 1, 120)
      elseif type(v) == "table" and not v.GetObjectType then
        local keys, i, kk = {}, 0, nil
        for kk in pairs(v) do
          i = i + 1
          if i > 25 then break end
          table.insert(keys, tostring(kk))
        end
        line = line .. " {" .. table.concat(keys, ",") .. "}"
      end
      table.insert(out, line)
    end
  end
  table.sort(out)
  Store().globals = out
end

local ticker = CreateFrame("Frame")
ticker:RegisterEvent("PLAYER_ENTERING_WORLD")
ticker:RegisterEvent("TUTORIAL_TRIGGER")
ticker:SetScript("OnEvent", function()
  local now = GetTime()
  if event == "PLAYER_ENTERING_WORLD" then
    D.start = D.start or now
    pcall(Save, "atEnter")
    pcall(Globals)
  end
  table.insert(D.events, event .. " " .. tostring(arg1) .. " " .. tostring(arg2) .. " t=" .. N((now - (D.start or now)) * 10))
  Store().events = D.events
end)
ticker:SetScript("OnUpdate", function()
  D.t = (D.t or 0) + (arg1 or 0)
  if D.t < 0.25 then return end
  D.t = 0
  local f = getglobal("TouchTutorialFrame")
  local shown = f and R(f, "IsShown")
  if shown and not D.done then
    D.done = true
    pcall(Save, "shown")
    table.insert(D.events, "SHOWN t=" .. N((GetTime() - (D.start or GetTime())) * 10))
    Store().events = D.events
  elseif not shown then
    D.done = false
  end
end)
