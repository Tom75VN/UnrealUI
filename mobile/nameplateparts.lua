-- unrealUI :: mobile/nameplateparts.lua
--
-- Mobile client: the optional parts of the mobile nameplates
-- (mobile/nameplates.lua), ported from modules/nameplates.lua (user request
-- 2026-12-03: every desktop nameplate feature on mobile). Each replaces a
-- no-op hook of that file, so the plates still draw if this one fails.
--
--   * target cast bar under the bar (UnitCastingInfo / UnitChannelInfo,
--     knowledge api.wotlk_335_ports_wotlkports_v1, desktop-verified; the
--     desktop combat-text fallback is not ported)
--   * target debuffs at a chosen corner (UnitDebuff texture, count, type;
--     no timers: desktop's aura duration data is off on mobile)
--   * combo points, raid mark, guild line, class colours
--     (core/playercache.lua), totem icons and critter / totem bar hiding
--
-- Art: core/media.lua (runs on mobile) -- the Modern WoW cast bar, aura
-- frame and combo circle; the flat themes draw plain bars with 1-unit edges.
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile or not UnrealUIMobile.nameplates then return end

local np = UnrealUIMobile.nameplates

np.CAST_COLOR = { 0.20, 0.55, 0.65 }
np.EDGE_COLOR = { 0.40, 0.40, 0.40 }
np.GUILD_OWN = { 0.30, 1.00, 0.50 }
np.GUILD_OTHER = { 0.65, 0.65, 0.65 }
np.GUILD_SIZE = 10
np.RAID_ICONS = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
np.AURA_MAX = 8
np.AURA_INTERVAL = 0.2
np.COMBO_MAX = 5
np.COMBO_GAP = 2
-- Stock Vanilla DebuffTypeColor (core/media.lua debuffColor).
np.DEBUFF_COLOR = {
  Magic = { 0.20, 0.60, 1.00 },
  Curse = { 0.60, 0.00, 1.00 },
  Poison = { 0.00, 0.60, 0.00 },
  Disease = { 0.60, 0.40, 0.00 },
  none = { 0.80, 0.00, 0.00 },
}
-- desktop M.rogueCombo
np.COMBO_COLOR = {
  { 0.704, 0.341, 0.341 },
  { 0.800, 0.550, 0.340 },
  { 0.679, 0.654, 0.389 },
  { 0.490, 0.640, 0.320 },
  { 0.310, 0.700, 0.310 },
}

function np.Media()
  return UnrealUI and UnrealUI.media or nil
end

-- Modern WoW art tables, or nil under a flat theme or without core/media.lua.
function np.ModernArt(overlay, key)
  if overlay.flat then return nil end
  local media = np.Media()
  local mw = media and media.modernWow
  if not mw then return nil end
  if key == "texture" then return mw.texture end
  return mw[key]
end

function np.Names()
  return UnrealUIMobile.unitNames or (UnrealUI and UnrealUI.unitNames) or nil
end

-- ---------------------------------------------------------------------------
-- Build and layout
-- ---------------------------------------------------------------------------
function np.BuildParts(overlay)
  local tex = np.ModernArt(overlay, "texture")
  local plate = np.ModernArt(overlay, "nameplate")
  local castArt = tex and tex.castFill and plate and plate.cast or nil
  overlay.castArt = castArt

  -- Cast bar.
  local cast = np.Frame(overlay)
  cast.uuiRaise = 1
  cast:Hide()
  local bg = cast:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(cast)
  local fill = cast:CreateTexture(nil, "ARTWORK")
  fill:SetPoint("TOPLEFT", cast, "TOPLEFT", 0, 0)
  if castArt then
    bg:SetTexture(tex.castBackground)
    fill:SetTexture(tex.castFill)
    -- Additive, or not at all: its black field is a dark square otherwise.
    local spark = cast:CreateTexture(nil, "OVERLAY")
    spark:SetTexture(tex.castSpark)
    if spark.SetBlendMode and pcall(spark.SetBlendMode, spark, "ADD") then
      overlay.castSpark = spark
    end
    spark:Hide()
  else
    bg:SetTexture(np.WHITE)
    local c = np.FLAT_BG
    bg:SetVertexColor(c[1], c[2], c[3], c[4])
    fill:SetTexture(overlay.flat or np.WHITE)
    c = np.CAST_COLOR
    fill:SetVertexColor(c[1], c[2], c[3], 1)
    -- Classic WoW's cast bar matches its health bar: no outline.
    local style = UnrealUIMobile.theme and UnrealUIMobile.theme.Style()
    if style ~= "classic-wow" then
      overlay.castEdges = np.Edges(cast)
      c = np.EDGE_COLOR
      np.ShowEdges(overlay.castEdges, true, c[1], c[2], c[3])
    end
  end
  local icon = cast:CreateTexture(nil, "OVERLAY")
  icon:SetPoint("TOPLEFT", cast, "TOPLEFT", 0, 0)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  icon:Hide()
  local font = castArt and math.max(9, math.floor(castArt.font * overlay.k + 0.5)) or 9
  overlay.cast, overlay.castFill, overlay.castIcon = cast, fill, icon
  overlay.castName = np.Label(cast, font, "LEFT")
  overlay.castTime = np.Label(cast, font, "RIGHT")

  -- Debuffs: icons made on first use (np.AuraIcon).
  local auras = np.Frame(overlay)
  auras.uuiRaise = 2
  auras:SetPoint("TOPLEFT", overlay, "TOPLEFT", 0, 0)
  auras:SetWidth(1)
  auras:SetHeight(1)
  overlay.auras = { frame = auras, icons = {}, art = np.ModernArt(overlay, "nameplateAura") }

  -- Raid mark beside the bar, never on it; kept when the bar is hidden.
  local raid = overlay:CreateTexture(nil, "OVERLAY")
  raid:SetTexture(np.RAID_ICONS)
  raid:Hide()
  overlay.raidIcon = raid

  -- Combo points: Modern WoW's active circle, else the muted red-to-green
  -- squares with a black edge.
  local combo = np.ModernArt(overlay, "combo")
  local comboArt = combo and tex and tex.comboPoints and combo or nil
  local layer = np.Frame(overlay)
  layer.uuiRaise = 1
  layer:Hide()
  local pips = {}
  local i
  for i = 1, np.COMBO_MAX do
    local pip = np.Frame(overlay, layer)
    pip.uuiRaise = 1
    local pipFill = pip:CreateTexture(nil, "ARTWORK")
    pipFill:SetAllPoints(pip)
    if comboArt then
      local cell = comboArt.active
      pipFill:SetTexture(tex.comboPoints)
      pipFill:SetTexCoord(cell[1], cell[2], cell[3], cell[4])
    else
      pipFill:SetTexture(np.WHITE)
      local c = np.COMBO_COLOR[i]
      pipFill:SetVertexColor(c[1], c[2], c[3], 1)
      pip.edges = np.Edges(pip)
      np.ShowEdges(pip.edges, true, 0, 0, 0)
    end
    pip:Hide()
    pips[i] = pip
  end
  overlay.combo = { layer = layer, pips = pips, art = comboArt }

  overlay.guild = np.Label(overlay, np.GUILD_SIZE)
  overlay.guild:Hide()

  overlay.distance = np.Label(overlay, np.Config().healthTextSize)
  overlay.distance:Hide()

  local totem = overlay:CreateTexture(nil, "ARTWORK")
  totem:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  totem:SetPoint("CENTER", overlay.health, "CENTER", 0, 0)
  totem:Hide()
  overlay.totemIcon = totem
end

function np.LayoutParts(overlay)
  local cfg = np.Config()
  local k = overlay.k
  local width = overlay.width
  local castArt = overlay.castArt

  local castHeight = castArt and castArt.height * k or 12
  local cast = overlay.cast
  overlay.castHeight = castHeight
  overlay.castGap = castArt and castArt.spacing * k or 2 + overlay.underArt
  cast:ClearAllPoints()
  cast:SetPoint("TOPLEFT", overlay.health, "BOTTOMLEFT", 0, -overlay.castGap)
  cast:SetWidth(width)
  cast:SetHeight(castHeight)
  overlay.castFill:SetHeight(castHeight)
  overlay.castIcon:SetWidth(castHeight)
  overlay.castIcon:SetHeight(castHeight)
  local textX = castHeight + (castArt and castArt.textGap * k or 3)
  overlay.castName:ClearAllPoints()
  overlay.castName:SetPoint("LEFT", cast, "LEFT", textX, 0)
  overlay.castName:SetWidth(math.max(10, width - textX - 30))
  overlay.castTime:ClearAllPoints()
  overlay.castTime:SetPoint("RIGHT", cast, "RIGHT", castArt and -castArt.timeInset * k or -3, 0)
  if overlay.castSpark then
    overlay.castSpark:SetWidth(castArt.sparkWidth * k)
    overlay.castSpark:SetHeight((castArt.height + castArt.sparkExtra) * k)
  end
  np.LayoutEdges(overlay.castEdges, cast, width, castHeight)

  local raid = overlay.raidIcon
  local size, x, y = cfg.raidIconSize, cfg.raidIconX, cfg.raidIconY
  raid:SetWidth(size)
  raid:SetHeight(size)
  raid:ClearAllPoints()
  if cfg.raidIconPos == "TOP" then
    raid:SetPoint("BOTTOM", overlay.health, "TOP", x, y + cfg.nameSize + 4 + overlay.overArt)
  elseif cfg.raidIconPos == "RIGHT" then
    raid:SetPoint("LEFT", overlay.health, "RIGHT", 4 + x + np.LevelReach(overlay), y)
  else
    raid:SetPoint("RIGHT", overlay.health, "LEFT", -4 + x, y)
  end

  local combo = overlay.combo
  local height = cfg.comboSize
  local pipWidth = combo.art and height * combo.art.aspect or height
  local gap = combo.art and combo.art.gap or np.COMBO_GAP
  combo.layer:SetWidth(np.COMBO_MAX * pipWidth + (np.COMBO_MAX - 1) * gap)
  combo.layer:SetHeight(height)
  local i
  for i = 1, np.COMBO_MAX do
    local pip = combo.pips[i]
    pip:SetWidth(pipWidth)
    pip:SetHeight(height)
    pip:ClearAllPoints()
    pip:SetPoint("TOPRIGHT", combo.layer, "TOPRIGHT", -(i - 1) * (pipWidth + gap), 0)
    np.LayoutEdges(pip.edges, pip, pipWidth, height)
  end

  overlay.totemIcon:SetWidth(cfg.totemSize)
  overlay.totemIcon:SetHeight(cfg.totemSize)
  overlay.auras.next = nil
end

-- ---------------------------------------------------------------------------
-- Players: class colours and guild (core/playercache.lua)
-- ---------------------------------------------------------------------------

-- Known live, then from the party / raid / guild cache; otherwise a name the
-- creature index does not list counts as a player (pets too).
function np.IsPlayer(name)
  if not name then return false end
  local known = np.isPlayer[name]
  if known ~= nil then return known end
  local U = UnrealUI
  if U and type(U.PlayerKnown) == "function" and U.PlayerKnown(name) then return true end
  local names = np.Names()
  if type(names) ~= "table" then return false end
  return names[name] == nil
end

-- Friends-list names, re-read every few seconds (a plate has no unit token).
np.FRIEND_REFRESH = 5
np.friends = { names = {}, stamp = nil }

function np.IsListedFriend(name)
  local friends = np.friends
  local now = type(GetTime) == "function" and GetTime() or 0
  if not friends.stamp or now - friends.stamp >= np.FRIEND_REFRESH or now < friends.stamp then
    friends.stamp = now
    local names = {}
    local okCount, count = pcall(GetNumFriends)
    count = okCount and tonumber(count) or 0
    local i
    for i = 1, count do
      -- One argument only: a trailing nil reads "Unknown" on this client.
      local ok, friend = pcall(GetFriendInfo, i)
      if ok and type(friend) == "string" and friend ~= "" then names[friend] = true end
    end
    friends.names = names
  end
  return friends.names[name] == true
end

-- A cached name never seen live came from the party, raid, guild or friends list.
function np.CachedFriend(name)
  if not name then return nil end
  local U = UnrealUI
  if U and type(U.PlayerKnown) == "function" and U.PlayerKnown(name) and
     np.isPlayer[name] ~= false then
    return "FRIENDLY_UNIT"
  end
  if np.isPlayer[name] ~= false and np.IsListedFriend(name) then
    return "FRIENDLY_UNIT"
  end
  return nil
end

function np.ClassOf(name)
  local U = UnrealUI
  local media = np.Media()
  if not name or not U or type(U.PlayerInfo) ~= "function" or
     np.isPlayer[name] == false or not media or type(media.ClassColor) ~= "function" then
    return nil
  end
  local token = U.PlayerInfo(name)
  if token and media.ClassColor(token) then return token end
  return nil
end

np.FRIENDLY_KIND = { FRIENDLY_UNIT = true, FRIENDLY_NPC = true }

function np.RefreshColors(overlay, kind, name)
  local cfg = np.Config()
  local class
  if overlay.preview then
    local media = np.Media()
    class = overlay.preview.class
    if not (media and type(media.ClassColor) == "function" and media.ClassColor(class or "")) then
      class = nil
    end
  else
    class = np.ClassOf(name)
  end
  local friendly = np.FRIENDLY_KIND[kind] and true or false
  local barClass = class and ((friendly and cfg.classColorFriendly) or
                              (not friendly and cfg.classColorEnemy)) and class or nil
  local barKey = barClass or kind
  if barKey ~= overlay.cache.barColor then
    overlay.cache.barColor = barKey
    local r, g, b
    if barClass then
      r, g, b = np.Media().ClassColor(barClass)
    else
      local c = np.COLOR[kind]
      r, g, b = c[1], c[2], c[3]
    end
    overlay.fill:SetVertexColor(r, g, b, 1)
  end
  local nameClass = class and friendly and cfg.classColorFriendlyName and class or nil
  local nameKey = nameClass or "plain"
  if nameKey == overlay.cache.nameColor then return end
  overlay.cache.nameColor = nameKey
  local r, g, b = 1, 1, 1
  if nameClass then r, g, b = np.Media().ClassColor(nameClass) end
  overlay.name:SetTextColor(r, g, b, 1)
end

-- Rows under the bar stack: cast bar, guild line, combo points.
function np.BelowOffset(overlay, withGuild)
  -- Classic WoW's border reaches under the bar; castGap already clears it.
  local offset = overlay.underArt
  if overlay.cast:IsShown() then offset = overlay.castGap + overlay.castHeight end
  if withGuild and overlay.guild:IsShown() then offset = offset + 2 + np.GUILD_SIZE + 2 end
  return offset
end

function np.RefreshGuild(overlay, name)
  local cfg = np.Config()
  local U = UnrealUI
  local guild, own
  if cfg.showGuild and overlay.preview then
    guild, own = overlay.preview.guild, overlay.preview.ownGuild
  elseif cfg.showGuild and name and np.isPlayer[name] ~= false and U and
     type(U.PlayerInfo) == "function" then
    local _, known = U.PlayerInfo(name)
    guild = known
    own = guild and type(U.PlayerGuild) == "function" and U.PlayerGuild() == guild
  end
  if guild == "" or overlay.textHidden then guild = nil end
  local cache = overlay.cache
  local label = overlay.guild
  if not guild then
    if cache.guild == false then return end
    cache.guild = false
    label:Hide()
    return
  end
  local offset = np.BelowOffset(overlay, false)
  own = own and true or false
  if guild == cache.guild and offset == cache.guildOffset and
     own == cache.guildOwn then
    return
  end
  cache.guild, cache.guildOffset, cache.guildOwn = guild, offset, own
  label:SetText("<" .. guild .. ">")
  local c = own and np.GUILD_OWN or np.GUILD_OTHER
  label:SetTextColor(c[1], c[2], c[3], 1)
  label:ClearAllPoints()
  label:SetPoint("TOP", overlay.health, "BOTTOM", 0, -(offset + 2))
  label:Show()
end

-- ---------------------------------------------------------------------------
-- Totems and critters (desktop style.TOTEM_IDS / CRITTER_IDS; keep in step)
-- ---------------------------------------------------------------------------
np.TOTEM_IDS = {
  Spell_Nature_DiseaseCleansingTotem = { 5924 },
  Spell_Nature_StrengthOfEarthTotem02 = { 2630 },
  Spell_Fire_SealOfFire = { 5879, 6110, 6111, 7844, 7845 },
  Spell_FireResistanceTotem_01 = { 5927, 7424, 7425 },
  Spell_Nature_GuardianWard = { 5950, 6012, 7423, 10557 },
  Spell_FrostResistanceTotem_01 = { 5926, 7412, 7413 },
  Spell_Nature_InvisibilityTotem = { 7486, 7487, 15463 },
  Spell_Nature_GroundingTotem = { 5925 },
  INV_Spear_04 = { 3527, 3906, 3907, 3908, 3909 },
  Spell_Fire_SelfDestruct = { 5929, 7464, 7465, 7466 },
  Spell_Nature_ManaRegenTotem = { 3573, 7414, 7415, 7416 },
  Spell_Frost_SummonWaterElemental = { 10467, 11100, 11101 },
  Spell_Nature_NatureResistanceTotem = { 7467, 7468, 7469 },
  Spell_Nature_PoisonCleansingTotem = { 5923 },
  Spell_Fire_SearingTotem = { 2523, 3902, 3903, 3904, 7400, 7402 },
  Spell_Nature_RemoveCurse = { 3968 },
  Spell_Nature_StoneClawTotem = { 3579, 3911, 3912, 3913, 7398, 7399 },
  Spell_Nature_StoneSkinTotem = { 5873, 5919, 5920, 7366, 7367, 7368 },
  Spell_Nature_EarthBindTotem = { 5874, 5921, 5922, 7403, 15464 },
  Spell_Nature_Brilliance = { 15803 },
  Spell_Nature_TremorTotem = { 5913 },
  Spell_Nature_Windfury = { 6112, 7483, 7484 },
  Spell_Nature_EarthBind = { 9687, 9688, 9689 },
}
np.totemByName = {}

function np.TotemIcon(name)
  if not name then return nil end
  local cached = np.totemByName[name]
  if cached ~= nil then return cached or nil end
  if not np.totemById then
    np.totemById = {}
    local icon, ids, i
    for icon, ids in pairs(np.TOTEM_IDS) do
      for i = 1, table.getn(ids) do
        np.totemById[ids[i]] = "Interface\\Icons\\" .. icon
      end
    end
  end
  local result = false
  local names = np.Names()
  local entry = type(names) == "table" and names[name]
  if type(entry) == "number" then
    result = np.totemById[entry] or false
  elseif type(entry) == "table" then
    local i
    for i = 1, table.getn(entry) do
      if np.totemById[entry[i]] then
        result = np.totemById[entry[i]]
        break
      end
    end
  end
  np.totemByName[name] = result
  return result or nil
end

np.CRITTER_IDS = {
  385, 582, 620, 721, 883, 890, 1262, 1352, 1412, 1420, 1932, 1933, 2098,
  2110, 2442, 2620, 2848, 2914, 3300, 3444, 3681, 3835, 4075, 4076, 4166,
  4953, 5689, 5739, 5740, 5741, 5742, 5743, 5866, 5867, 5868, 5951, 6145,
  6271, 6368, 6653, 6827, 7208, 8881, 8963, 9600, 9699, 9700, 10016, 10017,
  10441, 10461, 10510, 10536, 10582, 10685, 10716, 10779, 10780, 11776,
  12120, 12152, 12296, 12297, 12298, 12299, 12383, 13016, 13017, 13321,
  13338, 14361, 14681, 14801, 14881, 14886, 14892, 15010, 15065, 15066,
  15071, 15072, 15219, 15475, 15476, 16030, 16068, 16369, 16372, 16373,
  16479, 16779, 16998, 18078,
}
np.critterByName = {}

-- Only when every id sharing the name is a critter.
function np.IsCritter(name)
  if not name then return false end
  local cached = np.critterByName[name]
  if cached ~= nil then return cached end
  if not np.critterSet then
    np.critterSet = {}
    local i
    for i = 1, table.getn(np.CRITTER_IDS) do np.critterSet[np.CRITTER_IDS[i]] = true end
  end
  local result = false
  local names = np.Names()
  local entry = type(names) == "table" and names[name]
  if type(entry) == "number" then
    result = np.critterSet[entry] or false
  elseif type(entry) == "table" and table.getn(entry) > 0 then
    result = true
    local i
    for i = 1, table.getn(entry) do
      if not np.critterSet[entry[i]] then result = false end
    end
  end
  np.critterByName[name] = result
  return result
end

-- Icon mode: the totem's icon in place of the plate; name, level and bar step
-- aside, the raid mark, cast bar and combo points keep working.
function np.RefreshTotem(overlay, name)
  local cfg = np.Config()
  local icon = cfg.totemIcons and np.TotemIcon(name) or nil
  overlay.totemShown = icon and true or false
  if (icon or false) == overlay.cache.totem then return end
  overlay.cache.totem = icon or false
  if icon then
    overlay.totemIcon:SetTexture(icon)
    overlay.totemIcon:Show()
  else
    overlay.totemIcon:Hide()
  end
end

np.HIDE_KEY = {
  ENEMY         = { npc = "hideEnemyNpc",       player = "hideEnemyPlayer" },
  NEUTRAL       = { npc = "hideNeutralNpc",     player = "hideNeutralNpc" },
  FRIENDLY_NPC  = { npc = "hideFriendlyNpc",    player = "hideFriendlyPlayer" },
  FRIENDLY_UNIT = { npc = "hideFriendlyPlayer", player = "hideFriendlyPlayer" },
}

function np.HideHealth(overlay, kind, name, damaged)
  local cfg = np.Config()
  if overlay.totemShown then return true end
  if cfg.keepHealthTarget and overlay.isTarget then return false end
  if cfg.keepHealthDamaged and damaged then return false end
  if cfg.hideTotemHealth and np.TotemIcon(name) then return true end
  return np.HideByType(overlay, kind, name)
end

-- The critter and unit-type "hide health bar" options alone.
function np.HideByType(overlay, kind, name)
  local cfg = np.Config()
  if cfg.hideCritterHealth and np.IsCritter(name) then return true end
  local keys = np.HIDE_KEY[kind]
  if not keys then return false end
  local player
  if overlay.preview then player = overlay.preview.player else player = np.IsPlayer(name) end
  return cfg[player and keys.player or keys.npc] and true or false
end

-- ---------------------------------------------------------------------------
-- Raid mark (desktop style.RaidIndex)
-- ---------------------------------------------------------------------------
function np.RaidIndex(overlay)
  if overlay.preview then return overlay.preview.raid end
  if overlay.isTarget then
    local fn = np.Global("GetRaidTargetIndex")
    if type(fn) == "function" then
      local ok, index = pcall(fn, "target")
      index = ok and tonumber(index) or nil
      if index and index >= 1 and index <= 8 then return index end
    end
  end
  local region = overlay.parts.raidicon
  if not region or not np.Read(region, "IsShown") then return nil end
  local left, top = np.Read(region, "GetTexCoord")
  left, top = tonumber(left), tonumber(top)
  if not left or not top then return nil end
  local index = math.floor(top * 4 + 0.5) * 4 + math.floor(left * 4 + 0.5) + 1
  if index < 1 or index > 8 then return nil end
  return index
end

function np.RefreshRaidIcon(overlay)
  -- false, not nil, for "no mark" (desktop style.RefreshRaidIcon).
  local index = np.Config().raidIcon and np.RaidIndex(overlay) or false
  if index == overlay.cache.raid then return end
  overlay.cache.raid = index
  local icon = overlay.raidIcon
  if not index then
    icon:Hide()
    return
  end
  local col = math.mod(index - 1, 4) * 0.25
  local row = math.floor((index - 1) / 4) * 0.25
  icon:SetTexCoord(col, col + 0.25, row, row + 0.25)
  icon:Show()
end

-- ---------------------------------------------------------------------------
-- Target debuffs (desktop U.CreateNameplateAuraRows, one row of up to 8)
-- ---------------------------------------------------------------------------
function np.AuraIcon(overlay, index)
  local auras = overlay.auras
  if auras.icons[index] then return auras.icons[index] end
  local icon = np.Frame(overlay, auras.frame)
  icon.uuiRaise = 2
  -- Made after np.SetLevel ran: take the plate's level now.
  local level = (overlay.isTarget and np.TARGET_LEVEL or 0) + 2
  pcall(icon.SetFrameLevel, icon, level)
  local texture = icon:CreateTexture(nil, "ARTWORK")
  texture:SetAllPoints(icon)
  local art = auras.art
  local crop = art and art.iconCrop or 0.08
  texture:SetTexCoord(crop, 1 - crop, crop, 1 - crop)
  icon.texture = texture
  -- A raised child for the radial timer, so the wipe covers the artwork and
  -- the chrome and stack count stay on top of it (desktop modules/auras.lua).
  local top = np.Frame(overlay, icon)
  top.uuiRaise = 3
  pcall(top.SetFrameLevel, top, level + 1)
  icon.top = top
  if art and art.overlay and art.texture and art.sheet then
    top:SetAllPoints(icon)
    local cell = art.overlay
    local chrome = top:CreateTexture(nil, "OVERLAY")
    chrome:SetTexture(art.texture)
    chrome:SetTexCoord(cell[1] / art.sheet[1], cell[3] / art.sheet[1],
                       cell[2] / art.sheet[2], cell[4] / art.sheet[2])
    icon.chrome = chrome
  else
    -- Inset one unit: the wipe never covers the outline.
    top:SetPoint("TOPLEFT", icon, "TOPLEFT", 1, -1)
    top:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -1, 1)
    icon.edges = np.Edges(icon)
  end
  local U = UnrealUI
  if U and U.CreateRadialWipe then icon.wipe = U.CreateRadialWipe(top) end
  icon.count = np.Label(top, 9)
  icon.count:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", art and 3 or 1, art and -2 or 0)
  icon.size = nil
  auras.icons[index] = icon
  return icon
end

function np.SizeAuraIcon(icon, size, art)
  if icon.size == size then return end
  icon.size = size
  icon:SetWidth(size)
  icon:SetHeight(size)
  if icon.wipe then
    UnrealUI.SizeRadialWipe(icon.wipe, icon.chrome and size or size - 2)
  end
  if icon.chrome then
    local inset = art.overlayInset or { left = 0, top = 0, right = 0, bottom = 0 }
    icon.chrome:ClearAllPoints()
    icon.chrome:SetPoint("TOPLEFT", icon, "TOPLEFT", inset.left, inset.top)
    icon.chrome:SetWidth(size - inset.left + inset.right)
    icon.chrome:SetHeight(size + inset.top - inset.bottom)
  end
  np.LayoutEdges(icon.edges, icon, size, size)
end

function np.HideAuras(overlay)
  local auras = overlay.auras
  local i
  for i = 1, table.getn(auras.icons) do auras.icons[i]:Hide() end
  auras.frame:Hide()
end

function np.RefreshAuras(overlay)
  local auras = overlay.auras
  if not auras then return end
  local cfg = np.Config()
  if not (cfg.showAuras and overlay.isTarget) then
    if auras.active then
      auras.active = false
      np.HideAuras(overlay)
    end
    return
  end
  local now = GetTime()
  local preview = overlay.preview and overlay.preview.auras
  if auras.active and not preview and now < (auras.next or 0) then return end
  auras.active = true
  auras.next = now + np.AURA_INTERVAL

  local art = auras.art
  local size = art and art.size or 18
  local spacing = art and art.spacing or 2
  local corner = cfg.auraPosition
  local right = corner == "TOPRIGHT" or corner == "BOTTOMRIGHT"
  local bottom = corner == "BOTTOMLEFT" or corner == "BOTTOMRIGHT"
  local gap = tonumber(cfg.auraGap) or 0
  local health = overlay.health
  local fn = np.Global("UnitDebuff")
  -- Without UnitAura the caster is unknown, so everything stays drawn.
  local U = UnrealUI
  -- Timer starts and casters, tracked as the target frame's rows track them.
  local track = nil
  if not preview and U and U.TrackTargetDebuffs then
    track = auras.track
    if not track then
      track = {}
      auras.track = track
    end
    U.TrackTargetDebuffs(track)
  end
  local timers = U and U.GetAuraSetting and U.GetAuraSetting("showTimers")
  local onlyMine = cfg.onlyMyAuras and
                   (preview or (U and U.UnitAuraReady and U.UnitAuraReady()))
  local count = 0
  local i
  for i = 1, 16 do
    local ok, texture, stacks, kind, mine, progress
    if preview then
      local aura = preview[i]
      ok = aura ~= nil
      if aura then
        texture, stacks, kind, mine = aura.texture, aura.count, aura.kind, aura.mine
        if aura.duration then progress = aura.elapsed / aura.duration end
      end
    else
      if type(fn) ~= "function" then break end
      ok, texture, stacks, kind = pcall(fn, "target", i)
    end
    if count >= np.AURA_MAX or not ok or not texture then break end
    if track then
      -- Same index as UnitDebuff.
      mine = track.mine[i]
      local entry = track.entry[i]
      if entry and entry.duration then
        progress = (now - entry.start) / entry.duration
      end
    end
    if mine or not onlyMine then
      count = count + 1
      local icon = np.AuraIcon(overlay, count)
      np.SizeAuraIcon(icon, size, art)
      icon.texture:SetTexture(texture)
      stacks = tonumber(stacks) or 0
      icon.count:SetText(stacks > 1 and tostring(stacks) or "")
      if icon.wipe then
        if timers and progress then
          U.SetRadialWipeProgress(icon.wipe, progress)
        else
          U.HideRadialWipe(icon.wipe)
        end
      end
      if icon.edges then
        local c = np.DEBUFF_COLOR[kind or "none"] or np.DEBUFF_COLOR.none
        np.ShowEdges(icon.edges, true, c[1], c[2], c[3])
      end
      local x = (count - 1) * (size + spacing)
      icon:ClearAllPoints()
      if bottom then
        icon:SetPoint(right and "TOPRIGHT" or "TOPLEFT", health,
                      right and "BOTTOMRIGHT" or "BOTTOMLEFT", right and -x or x, -gap)
      else
        icon:SetPoint(right and "BOTTOMRIGHT" or "BOTTOMLEFT", health,
                      right and "TOPRIGHT" or "TOPLEFT", right and -x or x,
                      gap + overlay.overArt)
      end
      icon:Show()
    end
  end
  for i = count + 1, table.getn(auras.icons) do auras.icons[i]:Hide() end
  if count > 0 then auras.frame:Show() else auras.frame:Hide() end
end

-- ---------------------------------------------------------------------------
-- Target cast bar
-- ---------------------------------------------------------------------------

-- spell, icon, start, stop (seconds, GetTime's clock), channel; or nil. The
-- desktop cast bar's target tracker first when it runs here (it also reads
-- combat text), then the client's cast query.
function np.CastInfo()
  local U = UnrealUI
  if U and type(U.TargetCastInfo) == "function" then
    local ok, spell, elapsed, duration, icon = pcall(U.TargetCastInfo)
    elapsed, duration = ok and tonumber(elapsed), ok and tonumber(duration)
    if ok and spell and elapsed and duration then
      local start = GetTime() - elapsed
      return spell, icon, start, start + duration, false
    end
  end
  local fn = np.Global("UnitCastingInfo")
  if type(fn) == "function" then
    local ok, spell, _, _, icon, startMs, endMs = pcall(fn, "target")
    startMs, endMs = ok and tonumber(startMs), ok and tonumber(endMs)
    if ok and spell and startMs and endMs then
      return spell, icon, startMs / 1000, endMs / 1000, false
    end
  end
  fn = np.Global("UnitChannelInfo")
  if type(fn) == "function" then
    local ok, spell, _, _, icon, startMs, endMs = pcall(fn, "target")
    startMs, endMs = ok and tonumber(startMs), ok and tonumber(endMs)
    if ok and spell and startMs and endMs then
      return spell, icon, startMs / 1000, endMs / 1000, true
    end
  end
  return nil
end

function np.RefreshCast(overlay)
  local cast = overlay.cast
  if not cast then return end
  local spell, icon, start, stop, channel
  local looped = overlay.preview and overlay.preview.cast
  if np.Config().attachTargetCast and overlay.isTarget and looped then
    -- The preview's cast loops (desktop castPreview).
    local now = GetTime()
    spell, icon = looped.spell, looped.icon
    start = now - math.mod(now, looped.length)
    stop = start + looped.length
  elseif np.Config().attachTargetCast and overlay.isTarget and not overlay.preview then
    spell, icon, start, stop, channel = np.CastInfo()
  end
  if not spell or not stop or not start or stop <= start then
    if cast:IsShown() then cast:Hide() end
    return
  end
  local duration = stop - start
  local elapsed = GetTime() - start
  if elapsed < 0 then elapsed = 0 end
  if elapsed > duration then elapsed = duration end
  local progress = elapsed / duration
  if channel then progress = 1 - progress end

  local fill = overlay.castFill
  if progress > 0 then
    fill:SetTexCoord(0, progress, 0, 1)
    fill:SetWidth(overlay.width * progress)
    fill:Show()
  else
    fill:Hide()
  end
  local spark = overlay.castSpark
  if spark then
    if progress > 0 and progress < 1 then
      spark:ClearAllPoints()
      spark:SetPoint("CENTER", cast, "LEFT", overlay.width * progress, 0)
      spark:Show()
    else
      spark:Hide()
    end
  end
  if icon and icon ~= overlay.cache.castIcon then
    overlay.cache.castIcon = icon
    pcall(overlay.castIcon.SetTexture, overlay.castIcon, icon)
  end
  if icon then overlay.castIcon:Show() else overlay.castIcon:Hide() end
  overlay.castName:SetText(spell)
  overlay.castTime:SetText(string.format("%.1f", duration - elapsed))
  cast:Show()
end

-- Every frame for the target's plate, so the bar moves smoothly.
function np.TickCast()
  if np.targetOverlay then np.RefreshCast(np.targetOverlay) end
end

-- The desktop cast bar hides its own target bar while the plate shows the
-- cast (modules/castbar.lua UpdateUnitVisibility); defined here only while
-- the desktop nameplates, which own it there, are off.
if UnrealUI and UnrealUI.mobile and not UnrealUI.NameplateTargetCastbarActive then
  function UnrealUI.NameplateTargetCastbarActive()
    local cfg = np.Config()
    return np.running and cfg.enabled and cfg.attachTargetCast and
           np.targetOverlay ~= nil and true or false
  end
end

-- ---------------------------------------------------------------------------
-- Combo points (target plate)
-- ---------------------------------------------------------------------------
function np.RefreshCombo(overlay)
  local combo = overlay.combo
  if not combo then return end
  local count = 0
  local enabled = overlay.isTarget and np.ComboEnabled(np.Config())
  if enabled and overlay.preview then
    count = overlay.preview.combo or 0
  elseif enabled then
    local fn = np.Global("GetComboPoints")
    if type(fn) == "function" then
      local ok, value = pcall(fn, "target")
      count = ok and tonumber(value) or 0
    end
  end
  local offset = np.BelowOffset(overlay, true)
  if count == overlay.cache.combo and offset == overlay.cache.comboOffset then return end
  overlay.cache.combo = count
  overlay.cache.comboOffset = offset
  combo.layer:ClearAllPoints()
  combo.layer:SetPoint("TOPRIGHT", overlay.health, "BOTTOMRIGHT", 0, -(offset + np.COMBO_GAP))
  local i
  for i = 1, np.COMBO_MAX do
    if i <= count then combo.pips[i]:Show() else combo.pips[i]:Hide() end
  end
  if count > 0 then combo.layer:Show() else combo.layer:Hide() end
end

-- Room debuffs take past the bar's top (side "TOP") or bottom edge while they
-- show there.
function np.AuraReach(overlay, side)
  local auras = overlay.auras
  local cfg = np.Config()
  local corner = cfg.auraPosition
  local at = (corner == "BOTTOMLEFT" or corner == "BOTTOMRIGHT") and "BOTTOM" or
             "TOP"
  if not auras or not cfg.showAuras or at ~= side then return 0 end
  local icon = auras.icons[1]
  if not icon or not icon:IsShown() or not auras.frame:IsShown() then return 0 end
  return (tonumber(cfg.auraGap) or 0) + (side == "TOP" and overlay.overArt or 0) +
         (auras.art and auras.art.size or 18)
end

-- The target's estimated distance (desktop style.RefreshDistance). After the
-- combo points: BOTTOM sits under every row that shows there.
function np.RefreshDistance(overlay)
  local label = overlay.distance
  local U = UnrealUI
  if not label or not U or type(U.TargetRange) ~= "function" then return end
  local cfg = np.Config()
  local text = false
  if cfg.showDistance and overlay.isTarget then
    if overlay.preview then
      text = U.TargetRangeText(10, 30)
    else
      text = U.TargetRange(overlay.plate) or false
    end
  end
  local pos = cfg.distancePos
  -- The rows the chosen side has to clear: under the bar, or the name row and
  -- the debuffs above it.
  local clear = 0
  if text and pos == "BOTTOM" then
    clear = np.BelowOffset(overlay, true)
    if overlay.combo and overlay.combo.layer:IsShown() then
      clear = clear + np.COMBO_GAP + cfg.comboSize
    end
    clear = math.max(clear, np.AuraReach(overlay, "BOTTOM"))
  elseif text and pos == "TOP" then
    clear = cfg.nameSize + 4 + overlay.overArt
    local auras = np.AuraReach(overlay, "TOP")
    if auras > 0 then clear = math.max(clear, auras + 4) end
  end
  if text == overlay.cache.distance and clear == overlay.cache.distanceClear then
    return
  end
  overlay.cache.distance = text
  overlay.cache.distanceClear = clear
  if not text then
    label:Hide()
    return
  end

  local health = overlay.health
  local x, y = cfg.distanceX, cfg.distanceY
  label:ClearAllPoints()
  if pos == "TOP" then
    label:SetPoint("BOTTOM", health, "TOP", x, y + clear)
  elseif pos == "BOTTOM" then
    label:SetPoint("TOP", health, "BOTTOM", x, y - clear - 2)
  elseif pos == "LEFT" then
    label:SetPoint("RIGHT", health, "LEFT", x - 4, y)
  elseif pos == "CENTER" then
    label:SetPoint("CENTER", health, "CENTER", x, y)
  else
    label:SetPoint("LEFT", health, "RIGHT", x + 4 + np.LevelReach(overlay), y)
  end
  label:SetText(text)
  label:Show()
end

-- After the health bar, in the desktop's order (cast before the rows under it).
function np.RefreshParts(overlay, name)
  np.RefreshRaidIcon(overlay)
  np.RefreshAuras(overlay)
  np.RefreshCast(overlay)
  np.RefreshGuild(overlay, name)
  np.RefreshCombo(overlay)
  np.RefreshDistance(overlay)
end
