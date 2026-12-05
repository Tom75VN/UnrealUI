-- unrealUI :: mobile/interactbutton.lua
--
-- Mobile client: HD art for the icons of the native interaction button.
--
-- The client sets InteractButton's normal texture in HUD_UpdateInteractIcon to
-- a low-resolution Interface\Cursor\<name> (seen for a vendor: Cursor\Buy;
-- unrealUI diag scan read through adb, 2026-12-01) and also has a table of
-- Interface\Buttons\MUI-Interact-<type> icons. That call is wrapped and a path
-- listed below is swapped for the matching art; any other path stays native and
-- is noted in UnrealUIDiagDB.mobileInteractPaths. Seen swapped in game: the
-- merchant and talk icons; the other names are the usual ones for each icon.
--
-- The marker over the NPC gets the same icon through SetInteractMarkerIcon,
-- given the addon path without extension (marker test on the mobile client,
-- 2026-12-02: "plain" spelling drew the HD art). A path without art is passed
-- through so the marker never keeps the previous NPC's icon. An earlier try
-- once drew a black square after a reload (emulator); not seen since.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local interact = {}
M.interactButton = interact

local TEXTURES = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\interact-"

-- Art name -> native paths below "interface\", lower case.
interact.sources = {
  buy = { "cursor\\buy", "buttons\\mui-interact-vendor" },
  flightmaster = { "cursor\\taxi", "cursor\\flightmaster",
    "buttons\\mui-interact-flightmaster" },
  interact = { "cursor\\interact", "buttons\\mui-interact-doororbutton",
    "buttons\\mui-interact-chair", "buttons\\mui-interact-meetingstone" },
  lootall = { "cursor\\lootall", "cursor\\loot", "buttons\\mui-interact-loot",
    "buttons\\mui-interact-chest" },
  mail = { "cursor\\mail", "buttons\\mui-interact-mailbox" },
  quest = { "cursor\\quest", "buttons\\mui-interact-questgiver" },
  speak = { "cursor\\speak", "buttons\\mui-interact-gossip" },
  stablemaster = { "cursor\\stablemaster",
    "buttons\\mui-interact-stablemaster" },
  trainer = { "cursor\\trainer" },
}

-- Interaction type (HUD_UpdateInteractIcon's argument) -> art name; used when
-- the client sets a path not listed above, so the icon is never low-res.
interact.kinds = {
  auction = "buy", vendor = "buy", gossip = "speak", text = "speak",
  questgiver = "quest", chest = "lootall", loot = "lootall",
  chair = "interact", doororbutton = "interact", meetingstone = "interact",
  flightmaster = "flightmaster", mailbox = "mail",
  stablemaster = "stablemaster", trainer = "trainer",
}

interact.art = {}
do
  local name, list
  for name, list in pairs(interact.sources) do
    local i
    for i = 1, table.getn(list) do
      interact.art["interface\\" .. list[i]] = TEXTURES .. name
    end
  end
end

-- Out of range the client uses Cursor\Unable<name> (seen: UnableSpeak for a
-- quest giver, emulator 2026-12-02); same HD art, drawn dimmed.
function interact.Lookup(key, kind)
  local art = interact.art[key]
  if art then return art, false end
  local _, _, rest = string.find(key, "^interface\\cursor\\unable(.+)$")
  if rest then
    art = interact.art["interface\\cursor\\" .. rest]
    if art then return art, true end
  end
  local name = type(kind) == "string" and interact.kinds[string.lower(kind)]
  if name then return TEXTURES .. name, rest ~= nil end
  return nil, false
end

function interact.Dim(texture, dim)
  if dim then
    pcall(texture.SetVertexColor, texture, 0.55, 0.55, 0.55)
  else
    pcall(texture.SetVertexColor, texture, 1, 1, 1)
  end
  if texture.SetDesaturated then pcall(texture.SetDesaturated, texture, dim) end
end

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function SetGlobal(name, value)
  if setglobal then setglobal(name, value) elseif _G then _G[name] = value end
end

-- Keeps a native path without art, with the interaction type it came with.
function interact.Note(path, kind)
  if string.find(path, "unrealui", 1, true) then return end
  if type(UnrealUIDiagDB) ~= "table" then return end
  if type(UnrealUIDiagDB.mobileInteractPaths) ~= "table" then
    UnrealUIDiagDB.mobileInteractPaths = {}
  end
  UnrealUIDiagDB.mobileInteractPaths[path] = tostring(kind)
end

function interact.Skin(kind)
  local button = Global("InteractButton")
  if not button or not button.GetNormalTexture then return end
  local ok, texture = pcall(button.GetNormalTexture, button)
  if not ok or not texture then return end
  local read, path = pcall(texture.GetTexture, texture)
  if not read or type(path) ~= "string" then return end
  local key = string.lower(string.gsub(path, "/", "\\"))
  -- Already our art (client did not reset it): keep its dim state.
  if string.find(key, "unrealui", 1, true) then return end
  local art, dim = interact.Lookup(key, kind)
  interact.name = art and string.sub(art, string.len(TEXTURES) + 1) or nil
  interact.dim = art and dim or false
  interact.key, interact.kind = key, type(kind) == "string" and string.lower(kind) or nil
  if art then
    pcall(texture.SetTexture, texture, art)
    interact.Dim(texture, dim)
  else
    interact.Dim(texture, false)
  end
  if not interact.art[key] then interact.Note(key, kind) end
  interact.Marker(art or path)
end

-- What the client offers now (the pad bar's X icon, gamepadbar.lua): shown,
-- art name (nil for a path without art), out of range, then the client's own
-- path and type (lower case). The client hides InteractButton when there is
-- nothing to interact with.
function interact.Current()
  local button = Global("InteractButton")
  if not button or not button.IsVisible then return false end
  local ok, shown = pcall(button.IsVisible, button)
  if not ok or not shown or shown == 0 then return false end
  return true, interact.name, interact.dim, interact.key, interact.kind
end

-- Shows the same icon on the marker over the NPC.
function interact.Marker(path)
  local set = Global("SetInteractMarkerIcon")
  if type(set) ~= "function" or path == interact.markerPath then return end
  if pcall(set, path) then interact.markerPath = path end
end

local update = Global("HUD_UpdateInteractIcon")
if type(update) == "function" then
  SetGlobal("HUD_UpdateInteractIcon", function(a, b, c, d)
    update(a, b, c, d)
    interact.Skin(a)
  end)
end

interact.Skin()