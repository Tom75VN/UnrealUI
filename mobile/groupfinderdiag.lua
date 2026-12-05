-- unrealUI :: mobile/groupfinderdiag.lua (temporary: Group Finder pop-up dump)
if not UnrealUIMobile then return end

local D = { done = {}, NAMES = { "LFTNewGroupFrame", "LFTRoleCheckFrame", "LFTGroupReadyFrame",
  "LFTGroupReadyStatusFrame" } }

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
  if table.getn(out) > 400 then return end
  local kind = R(f, "GetObjectType")
  table.insert(out, pre .. tostring(kind) .. " " .. tostring(R(f, "GetName")) .. " sh=" .. tostring(R(f, "IsShown"))
    .. " " .. N(R(f, "GetWidth")) .. "x" .. N(R(f, "GetHeight")) .. " " .. P(f)
    .. " st=" .. tostring(R(f, "GetFrameStrata")) .. " lv=" .. tostring(R(f, "GetFrameLevel"))
    .. (kind == "Button" and (" txt=" .. tostring(R(f, "GetText"))) or ""))
  local regions = { f:GetRegions() }
  local n
  for n = 1, table.getn(regions) do
    local r = regions[n]
    local rk = R(r, "GetObjectType")
    local line = pre .. "  r:" .. tostring(rk) .. " " .. tostring(R(r, "GetName")) .. " sh=" .. tostring(R(r, "IsShown"))
      .. " " .. tostring(R(r, "GetDrawLayer")) .. " " .. N(R(r, "GetWidth")) .. "x" .. N(R(r, "GetHeight")) .. " " .. P(r)
    if rk == "Texture" then line = line .. " tex=" .. tostring(R(r, "GetTexture"))
    elseif rk == "FontString" then
      local cr, cg, cb = R(r, "GetTextColor")
      line = line .. " text=" .. tostring(R(r, "GetText")) .. " col=" .. N((cr or 0) * 100) .. "," .. N((cg or 0) * 100) .. "," .. N((cb or 0) * 100)
    end
    table.insert(out, line)
  end
  if depth >= 6 then return end
  local kids = { f:GetChildren() }
  for n = 1, table.getn(kids) do Dump(kids[n], pre .. "  ", depth + 1, out) end
end

local function Save(name, tag)
  local f = getglobal(name)
  if not f then return end
  local out = {}
  pcall(Dump, f, "", 0, out)
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  if type(UnrealUIDiagDB.mobileFinderPopups) ~= "table" then UnrealUIDiagDB.mobileFinderPopups = {} end
  UnrealUIDiagDB.mobileFinderPopups[name .. tag] = out
end

local ticker = CreateFrame("Frame")
ticker:RegisterEvent("PLAYER_ENTERING_WORLD")
ticker:SetScript("OnEvent", function()
  local n
  for n = 1, table.getn(D.NAMES) do Save(D.NAMES[n], "_hidden") end
end)
ticker:SetScript("OnUpdate", function()
  D.t = (D.t or 0) + (arg1 or 0)
  if D.t < 0.5 then return end
  D.t = 0
  local n
  for n = 1, table.getn(D.NAMES) do
    local name = D.NAMES[n]
    local f = getglobal(name)
    if not D.done[name] and f and R(f, "IsShown") then
      D.done[name] = true
      Save(name, "_shown")
    end
  end
end)
