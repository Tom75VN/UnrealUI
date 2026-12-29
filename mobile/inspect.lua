-- unrealUI :: mobile/inspect.lua
--
-- Mobile client: inspecting a player opens the fullscreen Character window
-- (mobile/character.lua) on that player instead of the client's Inspect
-- window (user request 2026-12-04).
--
--   Header: the player's portrait, name, "Level n Race Class", faction crest.
--   Tabs:   Character and Honor.
--   Character page: the same paper doll and turnable model (no ammo slot, no
--           Transmogrify); in Quick View's place a finger-scrolled panel with
--           the average item level, the guild and the equipped items by name, in quality colour. A tap
--           on a slot or an item row shows its tooltip.
--   Honor page: the Honor page's three columns, for the inspected player.
--
-- The window's drawing is CH's own; while CH.unit is not "player" it reads
-- that unit. This file owns the takeover, the item panel and the honor data.
--
-- The client's InspectFrame stays shown but concealed (alpha 0, off screen, as
-- mobile/merchant.lua): it owns the inspect request, and hiding it would clear
-- the inspected player. Closing here hides it. Its visibility is polled, as it
-- may only be created on the first inspect.
--
-- The window outlives the inspect (user request 2026-12-04): a player who walks
-- away, or the client hiding its window, does not close it. What was read is
-- kept in IN.cache until Close; the portrait, model and unit are only read again
-- while the same player is still visible (IN.Live). InspectFrame and its .unit on mobile: the desktop module's
-- names (modules/inspect.lua), not yet runtime-verified on mobile.
--
-- Client calls, DOCUMENTED_NOT_RUNTIME_VERIFIED (documentation.json
-- Inspection, Unit): UnitIsVisible, HasInspectHonorData, RequestInspectHonorData,
-- GetInspectHonorData, GetInspectPVPRankProgress; GameTooltip:SetInventoryItem,
-- GetInventoryItemLink and GetGuildInfo for another unit.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local CH = M.character
if not CH or not CH.PAGES then return end

local IN = {
  FRAME = "InspectFrame",
  -- Item panel rows, as the paper doll reads: left side, right side, weapons.
  COLUMNS = { "left1", "left2", "right1", "right2", "weapons" },
  active = false,
  -- What was last read of the inspected player.
  cache = {},
  CAPTURE_INTERVAL = 0.5,
  -- The client's window stays up and is left alone until it hides.
  held = false,
  opens = 0,
  errors = 0,
}
CH.inspect = IN

-- The client's window ------------------------------------------------------------------

function IN.Frame()
  return getglobal(IN.FRAME)
end

function IN.Shown()
  local frame = IN.Frame()
  if not frame or type(frame.IsShown) ~= "function" then return false end
  local ok, shown = pcall(frame.IsShown, frame)
  return ok and shown and shown ~= 0 and true or false
end

function IN.Unit()
  local frame = IN.Frame()
  local unit = frame and frame.unit
  if type(unit) == "string" and unit ~= "" then return unit end
  return "target"
end

function IN.Name(unit)
  local ok, name = CH.Call("UnitName", unit)
  if ok and type(name) == "string" and name ~= "" then return name end
  return nil
end

-- Kept data -------------------------------------------------------------------------

-- True while the unit still answers for the inspected player.
function IN.Live()
  if not IN.active or IN.Name(CH.unit) ~= IN.name then return false end
  local ok, visible = CH.Call("UnitIsVisible", CH.unit)
  if not ok then return true end
  return visible and visible ~= 0 and true or false
end

-- A value the client no longer gives leaves the last one in place.
function IN.Keep(key, value)
  if value ~= nil then IN.cache[key] = value end
  return IN.cache[key]
end

function IN.Identity(who)
  local kept = IN.cache.who or {}
  IN.cache.who = kept
  if IN.Live() then
    local key, value
    for key, value in pairs(who) do
      if value ~= "" and value ~= 0 then kept[key] = value end
    end
  end
  return {
    name = kept.name or "", level = kept.level or 0, race = kept.race or "",
    class = kept.class or "", classToken = kept.classToken, faction = kept.faction,
    raceToken = kept.raceToken,
  }
end

function IN.Guild(unit)
  if IN.Live() then
    local ok, guild, rank = CH.Call("GetGuildInfo", unit)
    if ok and type(guild) == "string" and guild ~= "" then
      IN.cache.guild, IN.cache.guildRank = guild, type(rank) == "string" and rank or ""
    end
  end
  return IN.cache.guild, IN.cache.guildRank
end

-- Reads everything once a tick, so a page not opened yet is kept too.
function IN.Capture()
  IN.name = IN.name or IN.Name(CH.unit)
  if not IN.Live() then return end
  CH.Identity()
  IN.Guild(CH.unit)
  local c
  for c = 1, table.getn(IN.COLUMNS) do
    local list = CH.SLOTS[IN.COLUMNS[c]]
    local r
    for r = 1, table.getn(list) do
      local data = list[r] ~= "AmmoSlot" and CH.ReadSlot(list[r])
      if data then IN.Link(CH.unit, data.id) end
    end
  end
  if CH.characterPages then IN.HonorSections() end
end

-- The kept link answers out of range; SetInventoryItem needs the player.
function IN.SetTooltip(tooltip, id)
  local link = IN.cache["link" .. id]
  local _, _, item = string.find(link or "", "(item:[%-%d:]+)")
  if item and type(tooltip.SetHyperlink) == "function" and pcall(tooltip.SetHyperlink, tooltip, item) then return end
  pcall(tooltip.SetInventoryItem, tooltip, CH.unit, id)
end

-- Concealing ------------------------------------------------------------------------

-- Asked again each tick: the client may lay its window out after showing it.
function IN.Conceal(concealed)
  local frame = IN.Frame()
  if not frame or type(frame.SetAlpha) ~= "function" then return end
  if concealed then
    if not IN.nativeAlpha then
      local ok, alpha = pcall(frame.GetAlpha, frame)
      IN.nativeAlpha = ok and tonumber(alpha) or 1
    end
    pcall(frame.SetAlpha, frame, 0)
    frame.uuiScreenGuardOff = true -- core/screenguard.lua leaves it off screen
    if not IN.nativePoints then IN.nativePoints = M.merchant.ReadPoints(frame) end
    local ok, left = pcall(frame.GetLeft, frame)
    if ok and tonumber(left) and left >= (tonumber(UIParent:GetWidth()) or 0) then return end
    pcall(frame.ClearAllPoints, frame)
    pcall(frame.SetPoint, frame, "TOPLEFT", UIParent, "TOPRIGHT", 1000, 0)
  else
    frame.uuiScreenGuardOff = nil
    if IN.nativeAlpha then
      pcall(frame.SetAlpha, frame, IN.nativeAlpha)
      IN.nativeAlpha = nil
    end
    local points = IN.nativePoints
    IN.nativePoints = nil
    if not points or table.getn(points) == 0 then return end
    pcall(frame.ClearAllPoints, frame)
    local i
    for i = 1, table.getn(points) do
      local p = points[i]
      pcall(frame.SetPoint, frame, p[1], p[2] or UIParent, p[3], p[4], p[5])
    end
  end
end

-- Items ---------------------------------------------------------------------------

function IN.Link(unit, id)
  local link
  if IN.Live() then
    local ok, value = CH.Call("GetInventoryItemLink", unit, id)
    if ok and type(value) == "string" then link = value end
  end
  return IN.Keep("link" .. id, link)
end

function IN.Texture(unit, id)
  local texture
  if IN.Live() then
    local ok, value = CH.Call("GetInventoryItemTexture", unit, id)
    if ok then texture = value end
  end
  return IN.Keep("texture" .. id, texture)
end

-- GetInventoryItemQuality for another unit is not verified: the item's own
-- info is the fallback, as modules/inspect.lua reads it.
function IN.Quality(unit, id)
  if IN.Live() then
    local ok, quality = CH.Call("GetInventoryItemQuality", unit, id)
    quality = ok and tonumber(quality)
    if quality and quality >= 0 then return IN.Keep("quality" .. id, quality) end
  end
  local link = IN.Link(unit, id)
  if link then
    local _, _, item = string.find(link, "(item:[%-%d:]+)")
    local okInfo, _, _, value = CH.Call("GetItemInfo", item or link)
    if okInfo and tonumber(value) then return IN.Keep("quality" .. id, tonumber(value)) end
  end
  return IN.cache["quality" .. id]
end

function IN.ItemRows(unit)
  local rows = {}
  local c
  for c = 1, table.getn(IN.COLUMNS) do
    local list = CH.SLOTS[IN.COLUMNS[c]]
    local r
    for r = 1, table.getn(list) do
      local okSlot, id = CH.Call("GetInventorySlotInfo", list[r])
      local link = okSlot and tonumber(id) and list[r] ~= "AmmoSlot" and IN.Link(unit, id)
      if link then
        local _, _, name = string.find(link, "%[(.-)%]")
        if name then
          local quality = IN.Quality(unit, id)
          local color = CH.COLOR.value
          if quality and quality ~= 1 then
            local red, green, blue = CH.Client.GetItemQualityRGB(quality)
            if red then color = { red, green, blue } end
          end
          -- `tip` makes the row answer a tap (CH.StatAt).
          table.insert(rows, { label = name, value = "", labelColor = color, tip = true, slotId = id })
        end
      end
    end
  end
  return rows
end

function IN.Sections(unit)
  local sections = {}
  local U = UnrealUI
  local level = U and U.itemLevel and U.itemLevel.Average(IN.Link, unit)
  if level then
    table.insert(sections, { title = U.L("ITEMLEVEL_TITLE"),
      rows = { { label = U.L("ITEMLEVEL_AVERAGE"), value = tostring(level) } } })
  end
  local guild, rank = IN.Guild(unit)
  if guild then
    table.insert(sections, { title = CH.L("INSPECT_GUILD"),
      rows = { { label = guild, value = rank, labelColor = CH.COLOR.value } } })
  end
  local rows = IN.ItemRows(unit)
  if table.getn(rows) == 0 then rows = { { label = CH.L("INSPECT_NOTHING"), value = "" } } end
  table.insert(sections, { title = CH.L("INSPECT_EQUIPMENT"), rows = rows })
  return sections
end

-- Item panel (in Quick View's place) ------------------------------------------------

function IN:Build(ch, content)
  local panel = ch.Client.CreateMobileJournalPanel(CH.NAME .. "InspectList", content, 1)
  if not panel then return false end
  panel.frame = ch.Client.BuildMobileJournalFrame(panel, "BORDER", "Content_Tile")
  panel.titles, panel.rules, panel.rows, panel.icons = {}, {}, {}, {}
  ch:BuildStatScroll(panel, "Inspect")
  if panel.tap then panel.tap.uuiAction = "inspectItem" end
  ch.Client.HideObject(panel)
  self.panel = panel
  return true
end

function IN:Layout(ch, x0, width, height)
  local spec, panel = CH.SPEC, self.panel
  local panelHeight = height - spec.QUICK_TOP * 2
  CH.At(panel, x0, spec.QUICK_TOP, width, panelHeight, ch.content)
  ch.Client.LayMobileJournalFrame(panel.frame, panel, CH.S(ch.Client.MOBILE_JOURNAL.FRAME_UNIT))
  panel.list:Lay(0, spec.CLIP_INSET, width, panelHeight - spec.CLIP_INSET * 2, panel)
  panel.width, panel.height = width, panelHeight
  if panel.tap then CH.At(panel.tap, 0, 0, width - spec.STAT_BAR_TAP, panelHeight, panel) end
end

function IN:Show(ch, shown)
  CH.Show(self.panel, shown)
end

function IN:Draw(ch)
  ch:DrawColumns({ self.panel }, { IN.Sections(CH.unit) }, self.panel.width)
end

function IN:Step()
  self.panel.list:Step()
end

-- A second tap on the same row closes it.
function IN:ShowItemTooltip(column)
  local hit = CH.StatAt(column)
  local key = hit and "item:" .. hit.data.slotId
  local same = key and key == CH.tooltipSlot
  CH:HideTooltip()
  local tooltip = getglobal("GameTooltip")
  if not hit or same or not tooltip or type(tooltip.SetInventoryItem) ~= "function" then return end
  pcall(tooltip.SetOwner, tooltip, column.tap, "ANCHOR_LEFT")
  IN.SetTooltip(tooltip, hit.data.slotId)
  if type(tooltip.Show) == "function" then pcall(tooltip.Show, tooltip) end
  CH.tooltipSlot = key
end

-- Honor --------------------------------------------------------------------------

-- CH.PAGES.honor's columns for the inspected player. The values are zero until
-- HasInspectHonorData; the request does nothing while one is in flight.
function IN.HonorSections()
  local pages, L = CH.characterPages, CH.L
  local waiting = { { { title = L("SECTION_RANK"), rows = { { label = L("INSPECT_HONOR_WAIT"), value = "" } } } }, {}, {} }
  if not IN.Live() then return IN.cache.honor or waiting end
  local _, ready = CH.Call("HasInspectHonorData")
  if not pages.Flag(ready) then
    CH.Call("RequestInspectHonorData")
    return IN.cache.honor or waiting
  end
  local ok, todayHK, todayDK, yesterdayHK, yesterdayHonor, weekHK, weekHonor,
    lastHK, lastHonor, lastStanding, lifeHK, lifeDK, highest = CH.Call("GetInspectHonorData")
  if not ok then todayHK = nil end

  local _, rank = CH.Call("UnitPVPRank", CH.unit)
  local rankName, rankNumber = pages.RankName(rank, CH.unit)
  local rankRows = { { label = L("HONOR_RANK"), value = rankName or L("HONOR_NO_RANK") } }
  if rankName then
    local okProgress, progress = CH.Call("GetInspectPVPRankProgress")
    if okProgress and tonumber(progress) then
      table.insert(rankRows, { label = L("HONOR_PROGRESS"),
        value = math.floor(math.max(0, math.min(1, progress)) * 100) .. "%" })
    end
  end
  table.insert(rankRows, { label = L("HONOR_HIGHEST"),
    value = pages.RankName(highest, CH.unit) or L("HONOR_NO_RANK") })

  local Kills = pages.Kills
  IN.cache.honor = {
    { { title = L("SECTION_RANK"), rows = rankRows,
        icon = rankNumber and rankNumber > 0 and pages.ART.badge .. string.format("%02d", rankNumber) or nil },
      { title = L("SECTION_LIFETIME"), rows = Kills(lifeHK, lifeDK) } },
    { { title = L("SECTION_TODAY"), rows = Kills(todayHK, todayDK) },
      { title = L("SECTION_YESTERDAY"), rows = Kills(yesterdayHK, false, yesterdayHonor) } },
    { { title = L("SECTION_THIS_WEEK"), rows = Kills(weekHK, false, weekHonor) },
      { title = L("SECTION_LAST_WEEK"), rows = Kills(lastHK, false, lastHonor, tonumber(lastStanding) or 0) } },
  }
  return IN.cache.honor
end

-- Open and close -----------------------------------------------------------------

-- True when the fullscreen window took the inspect over.
function IN:Start()
  if CH.shown then CH:Close() end
  if not CH:EnsureBuilt() or not self.built then return false end
  CH.unit = IN.Unit()
  self.name = IN.Name(CH.unit)
  self.cache, self.capturedAt = {}, nil
  self.ownRotation, CH.rotation = CH.rotation, 0
  self.active = true
  self.panel.list:Reset()
  if not CH:Open() then return false end
  self.opens = self.opens + 1
  IN.Conceal(true)
  return true
end

-- CH:Close while inspecting: the window reads the player again and the
-- client's window goes too.
function IN.Leave()
  CH.unit = "player"
  CH.rotation = IN.ownRotation or 0
  IN.active = false
  IN.cache, IN.name = {}, nil
  local frame = IN.Frame()
  if IN.Shown() then
    if not CH.Call("HideUIPanel", frame) then pcall(frame.Hide, frame) end
  end
  IN.held = IN.Shown()
  IN.Conceal(false)
end

-- While inspecting, only this window's Close ends it, and it stays on the
-- player it opened on.
function IN:Tick()
  local shown = IN.Shown()
  if not shown then self.held = false end
  if self.active then
    if shown then IN.Conceal(true) end
    local now = CH.Client.Now() or 0
    if now - (self.capturedAt or 0) >= IN.CAPTURE_INTERVAL then
      self.capturedAt = now
      IN.Capture()
    end
  elseif shown and not self.held then
    local ok, started = pcall(self.Start, self)
    if not ok or not started then
      -- The client's own window takes over.
      if CH.unit ~= "player" then pcall(CH.Close, CH) end
      CH.unit, self.active, self.held = "player", false, true
      IN.Conceal(false)
      self.failure = not ok and tostring(started) or CH.buildError
      M.Print("inspect: " .. tostring(self.failure))
    end
  end
end

IN.ticker = CreateFrame("Frame")
IN.ticker:SetScript("OnUpdate", function()
  if not pcall(IN.Tick, IN) then IN.errors = IN.errors + 1 end
end)
