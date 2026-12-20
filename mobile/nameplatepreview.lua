-- unrealUI :: mobile/nameplatepreview.lua
--
-- Mobile client: the live nameplate preview in the touch settings window's
-- footer, left of Cancel, on the Nameplates page (user request 2026-12-03).
-- Two placeholder plates -- a friendly player and the current target --
-- drawn by the real builder (mobile/nameplates.lua np.Build) and option
-- code (mobile/nameplateparts.lua), as desktop's U.CreateNameplatePreview
-- does, so the preview cannot drift from the world. They draw with the
-- values staged in the window, before Apply (np.override), and are scaled
-- together to fit the box, standing on one baseline.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile or not UnrealUIMobile.nameplates then return end

local np = UnrealUIMobile.nameplates

np.PREVIEW_GAP = 24       -- plate units between the two plates
np.PREVIEW_GUILD = 14     -- plate units a guild line takes under the bar

function np.PreviewText(key, fallback)
  local U = UnrealUI
  if U and type(U.L) == "function" then
    local ok, text = pcall(U.L, key)
    if ok and type(text) == "string" and text ~= key then return text end
  end
  return fallback
end

-- Placeholder roles (desktop style.BuildPreview): what a real plate reads
-- from the client.
function np.PreviewRoles()
  local ok, level = pcall(UnitLevel, "player")
  level = ok and tonumber(level) or 10
  return {
    {
      name = np.PreviewText("NP_PREVIEW_PLAYER_NAME", "Aldren"),
      level = tostring(level), kind = "FRIENDLY_UNIT", player = true,
      fraction = 1, class = "PALADIN",
      guild = np.PreviewText("NP_PREVIEW_GUILD", "Dawn Wardens"), ownGuild = true,
    },
    {
      target = true,
      name = np.PreviewText("NP_PREVIEW_TARGET_NAME", "Mountain Bandit Captain"),
      level = tostring(level + 3), kind = "ENEMY", player = false,
      fraction = 0.62, total = 2240, raid = 8, combo = 3,
      auras = {
        { texture = "Interface\\Icons\\Spell_Shadow_ShadowWordPain", count = 0, kind = "Magic",
          mine = true, elapsed = 6, duration = 18 },
        { texture = "Interface\\Icons\\Ability_Gouge", count = 2, kind = "none",
          elapsed = 3, duration = 4 },
      },
      cast = { spell = "Shadow Bolt", icon = "Interface\\Icons\\Spell_Shadow_ShadowBolt",
               length = 2.5 },
    },
  }
end

-- Plate units the role takes around its bar's bottom centre, zoom included:
-- left, right, up, down.
function np.PreviewExtent(overlay, role, cfg)
  local zoom = 1
  if role.target and cfg.targetZoom then zoom = 1 + (tonumber(cfg.targetZoomPercent) or 0) / 100 end
  local half = overlay.width / 2
  local levelReach = np.LevelReach(overlay)
  local left, right = half, half + levelReach
  -- A long name wraps to two lines: measure it.
  local nameHeight = cfg.nameSize
  local ok, measured = pcall(overlay.name.GetStringHeight, overlay.name)
  if ok and tonumber(measured) and measured > nameHeight then nameHeight = measured end
  local up = overlay.height + nameHeight + 4
  local down = 0

  if cfg.raidIcon and role.raid then
    local size = cfg.raidIconSize
    if cfg.raidIconPos == "TOP" then
      up = math.max(up, overlay.height + cfg.nameSize + 4 + size + cfg.raidIconY)
    elseif cfg.raidIconPos == "RIGHT" then
      right = math.max(right, half + 4 + size + cfg.raidIconX + levelReach)
    else
      left = math.max(left, half + 4 + size - cfg.raidIconX)
    end
  end

  local auraDown = 0
  if role.target and cfg.showAuras and role.auras then
    local art = overlay.auras and overlay.auras.art
    local size = art and art.size or 18
    local reach = (tonumber(cfg.auraGap) or 0) + size
    if cfg.auraPosition == "BOTTOMLEFT" or cfg.auraPosition == "BOTTOMRIGHT" then
      auraDown = reach
    else
      up = math.max(up, overlay.height + reach)
    end
  end
  if role.target and cfg.attachTargetCast and overlay.castHeight then
    down = down + (overlay.castGap or 2) + overlay.castHeight
  end
  if cfg.showGuild and role.guild then down = down + np.PREVIEW_GUILD end
  if role.target and np.ComboEnabled(cfg) and (role.combo or 0) > 0 then
    down = down + np.COMBO_GAP + cfg.comboSize
  end
  down = math.max(down, auraDown)
  if role.target and cfg.showDistance then
    local size = cfg.healthTextSize
    local reach = size * 4.5 + 4
    local x, y = tonumber(cfg.distanceX) or 0, tonumber(cfg.distanceY) or 0
    local pos = cfg.distancePos
    if pos == "LEFT" then
      left = math.max(left, half + reach - x)
    elseif pos == "RIGHT" then
      right = math.max(right, half + reach + x + levelReach)
    elseif pos == "TOP" then
      local clear = cfg.nameSize + 4
      if cfg.showAuras and role.auras and
         (cfg.auraPosition == "TOPLEFT" or cfg.auraPosition == "TOPRIGHT") then
        local art = overlay.auras and overlay.auras.art
        clear = math.max(clear, (tonumber(cfg.auraGap) or 0) + (art and art.size or 18) + 4)
      end
      up = math.max(up, overlay.height + clear + size + y)
    elseif pos == "BOTTOM" then
      down = down + size + 2 - y
    end
  end
  return left * zoom, right * zoom, up * zoom, down * zoom
end

-- One placeholder plate, as np.Refresh draws a world plate.
function np.RefreshPreviewPlate(overlay)
  local p = overlay.preview
  local cfg = np.Config()
  overlay.isTarget = p.target and true or false
  overlay:Show()
  overlay.name:SetText(np.ShortName(p.name) or "")
  overlay.level:SetText(p.level or "")
  local r, g, b = np.DifficultyColor(p.level)
  overlay.level:SetTextColor(r, g, b, 1)

  np.RefreshColors(overlay, p.kind, p.name)
  np.RefreshTotem(overlay, p.name)
  local fraction = p.fraction or 1
  local hideBar = np.HideHealth(overlay, p.kind, p.name, fraction < 1)
  np.RefreshText(overlay, hideBar and cfg.hideNameLevel and
                          np.HideByType(overlay, p.kind, p.name))
  if not hideBar then
    overlay.health:Show()
    np.SetFill(overlay, fraction)
    local text = ""
    if cfg.showHealthText then
      text = np.HealthText(p.total and p.total * fraction or nil, p.total, fraction * 100)
    end
    overlay.text:SetText(text)
  else
    overlay.health:Hide()
    overlay.text:SetText("")
  end

  local alpha = 1
  if cfg.fadeOthers and not overlay.isTarget then alpha = tonumber(cfg.otherAlpha) or 1 end
  overlay:SetAlpha(alpha)
  np.RefreshOutline(overlay, p.kind)
  local zoom = 1
  if overlay.isTarget and cfg.targetZoom then
    zoom = 1 + (tonumber(cfg.targetZoomPercent) or 0) / 100
  end
  overlay.zoom = zoom
  pcall(overlay.SetScale, overlay, overlay.baseScale * zoom)
  np.Anchor(overlay)
  np.SetLevel(overlay, overlay.isTarget)
  np.RefreshParts(overlay, p.name)
end

function np.DrawPreviewNow(host, state, width, height)
  local cfg = np.Config()
  local roles = state.roles
  local plates = state.plates
  local level = 1
  pcall(function() level = (host:GetFrameLevel() or 0) + 1 end)
  local extents = {}
  local total, up, down = 0, 0, 0
  local i
  for i = 1, table.getn(roles) do
    local overlay = plates[i]
    if not overlay then
      overlay = np.Build(host, { fontstrings = {}, textures = {} }, roles[i])
      plates[i] = overlay
    end
    overlay.baseLevel = level
    overlay.cache = {}
    overlay.zoom = 1
    np.Layout(overlay)
    overlay.name:SetText(np.ShortName(roles[i].name) or "")
    local l, r, u, d = np.PreviewExtent(overlay, roles[i], cfg)
    extents[i] = { l, r }
    total = total + l + r
    if u > up then up = u end
    if d > down then down = d end
  end
  total = total + np.PREVIEW_GAP * (table.getn(roles) - 1)
  if total <= 0 or up + down <= 0 then return end
  local fit = math.min(width / total, height / (up + down))
  -- Centred in the box (user request).
  local x = (width - total * fit) / 2
  local baseline = (height - (up + down) * fit) / 2 + down * fit
  for i = 1, table.getn(roles) do
    local overlay = plates[i]
    overlay.baseScale = fit
    overlay.previewX = x + extents[i][1] * fit
    overlay.previewY = baseline
    np.RefreshPreviewPlate(overlay)
    x = x + (extents[i][1] + extents[i][2] + np.PREVIEW_GAP) * fit
  end
end

-- Draws the preview into `host` (width x height in its own units) with the
-- option values `cfg` (the saved ones with the staged ones over them).
function np.DrawPreview(host, width, height, cfg)
  local state = host.uuiNpPreview
  if not state then
    state = { plates = {}, roles = np.PreviewRoles() }
    host.uuiNpPreview = state
  end
  state.cfg = cfg
  state.shown = true
  np.previewHost = host
  np.override = cfg
  local ok, err = pcall(np.DrawPreviewNow, host, state, width, height)
  np.override = nil
  if not ok then
    np.diag.failures = np.diag.failures + 1
    np.diag.lastFailure = "preview: " .. tostring(err)
  end
end

function np.HidePreview(host)
  local state = host and host.uuiNpPreview
  if not state then return end
  state.shown = false
  local i
  for i = 1, table.getn(state.plates) do state.plates[i]:Hide() end
end

-- Every frame while shown: the target's looping cast moves.
function np.TickPreview()
  local host = np.previewHost
  local state = host and host.uuiNpPreview
  if not state or not state.shown or not state.cfg then return end
  np.override = state.cfg
  local i
  for i = 1, table.getn(state.plates) do
    pcall(np.RefreshCast, state.plates[i])
  end
  np.override = nil
end
