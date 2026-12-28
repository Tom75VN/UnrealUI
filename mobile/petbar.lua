-- unrealUI :: mobile/petbar.lua
--
-- Mobile client: the pet bar and the stance bar (hunter aspects, warrior
-- stances, ...) as round buttons on an outer arc around the movement stick,
-- outside the page buttons (user request 2026-12-02: the client's square pet
-- and stance buttons overlapped page buttons 2-3).
--
-- Mirrors the spell arc (mobile/hudarc.lua, mobile/roundbuttons.lua): stick =
-- big button, page buttons = inner ring, pet / stance buttons = outer rings.
-- Only buttons with an action are placed: pet slots first, then stances,
-- counter-clockwise from the bottom, each ring's group centred on
-- centreAngle. A ring is kept above the XP bar and below the chat; what does
-- not fit goes on a second ring further out, and the buttons shrink if even
-- two rings are not enough.
--
-- Pet buttons are the stock PetActionButton1-10 (moved by name, emulator
-- 2026-12-02); stances are the stock ShapeshiftButton1-10 (diag 2026-12-03).
-- The squares that stayed put were the client's toggles: the pet one
-- (pet.FindToggle) and ShapeshiftMobileButton (pet.StyleStanceToggle).
-- The native layout found on first use is kept in UnrealUIDiagDB.mobilePet.
-- Pet spells are cast by the native buttons only (CastPetAction is protected,
-- modules/petbar.lua), so the buttons are moved and reskinned, never replaced.
-- Never moved in combat: a pet called in combat stays at the client's spot
-- until it ends.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local round = M.roundButtons
if not round or not round.Build then return end

local pet = {}
M.petBar = pet

pet.count = 10              -- buttons per bar
-- Shares of the stick's width, like mobile/pagebuttons.lua.
-- Button width in UIParent units: the HUD's small spell slot (hudarc.lua
-- smallSize 92, screen 768 high), about 48 dp on a phone, the usual touch
-- target (user request 2026-12-03: 0.30 of the stick was too small).
pet.size = 92
pet.minRatio = 0.8          -- smallest width, of pet.size, when many must fit
pet.ringGapShare = 0.06     -- page button rim to pet button rim
pet.gapShare = 0.03         -- between buttons, and between rings
pet.rings = 2
-- Degrees, 0 = right of the stick, counter-clockwise.
pet.firstAngle = -40
pet.lastAngle = 80
pet.centreAngle = 20        -- thumb's natural sweep, right of page 3
pet.bottomMargin = 26       -- UIParent units kept free above the screen bottom (XP bar)
pet.chatMargin = 6          -- below the chat window
pet.haloShare = 0.62        -- disc radius in qa-active-halo (quickactions.lua)
pet.haloPath = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\qa-active-halo"
pet.period = 0.5
pet.settle = 3
pet.settlePeriod = 0.1
pet.settleUntil = 0
pet.state = {}

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Call(object, method, a, b, c, d, e)
  local fn = object and M.Method(object, method)
  if not fn then return false end
  local ok, r1, r2, r3, r4, r5 = pcall(fn, object, a, b, c, d, e)
  if ok then return true, r1, r2, r3, r4, r5 end
  return false
end

local function Num(object, method)
  local ok, v = Call(object, method)
  v = ok and tonumber(v) or nil
  if v and v > 0 then return v end
  return nil
end

local function Locked()
  if type(InCombatLockdown) ~= "function" then return false end
  local ok, locked = pcall(InCombatLockdown)
  return ok and locked and true or false
end

-- Each bar's info: icon path, autocast allowed, autocast on, usable; nil for
-- an empty slot.
local function PetInfo(i)
  if type(GetPetActionInfo) ~= "function" then return nil end
  local ok, name, _, tex, isToken, _, allowed, enabled = pcall(GetPetActionInfo, i)
  if not ok or not name then return nil end
  if isToken and type(tex) == "string" then tex = Global(tex) or tex end
  -- One read per ApplyAll pass (pet.usable), not one per button per call.
  local usable = pet.usable
  if usable == nil then
    usable = true
    if type(GetPetActionsUsable) == "function" then
      local okU, value = pcall(GetPetActionsUsable)
      usable = not okU or (value and true or false)
    end
    if pet.busy then pet.usable = usable end
  end
  return tex or "", allowed, enabled, usable
end

-- GetShapeshiftFormInfo(id) -> texture, name, isActive, isCastable
-- (modules/stancebar.lua, documented, not runtime-verified).
local function StanceInfo(i)
  if type(GetShapeshiftFormInfo) ~= "function" then return nil end
  if type(GetNumShapeshiftForms) == "function" then
    local okN, forms = pcall(GetNumShapeshiftForms)
    if okN and tonumber(forms) and i > tonumber(forms) then return nil end
  end
  local ok, tex, name, _, castable = pcall(GetShapeshiftFormInfo, i)
  if not ok or not tex then return nil end
  return tex, false, false, castable and true or false
end

pet.bars = {
  { prefix = "PetActionButton", info = PetInfo, update = "PetActionBar_Update",
    frame = "PetActionBarFrame" },
  { prefix = "ShapeshiftButton", info = StanceInfo, update = "ShapeshiftBar_Update",
    frame = "ShapeshiftBarFrame" },
}

-- Native layout before any change, once per bar that has an action, for the
-- next frame-name check.
function pet.Diagnose(bar)
  if bar.logged then return end
  local any
  local i
  -- A character with no pet or stance never logs: nothing is read or built.
  for i = 1, pet.count do
    if bar.info(i) then any = true; break end
  end
  if not any then return end
  any = nil
  local log = { buttons = {} }
  for i = 1, pet.count do
    local name = bar.prefix .. i
    local button = Global(name)
    local entry = { exists = button and true or false, action = bar.info(i) and true or false }
    if button then
      local _, shown = Call(button, "IsShown")
      local okP, point, rel, relPoint, x, y = Call(button, "GetPoint", 1)
      local relName
      if okP and rel then _, relName = Call(rel, "GetName") end
      entry.shown = shown and true or false
      entry.width = Num(button, "GetWidth")
      entry.scale = Num(button, "GetScale")
      entry.point = okP and { point, relName or "?", relPoint, x, y } or nil
      -- Native centre and width in screen pixels, read before any move.
      local _, cx, cy = Call(button, "GetCenter")
      local eff = Num(button, "GetEffectiveScale")
      if tonumber(cx) and tonumber(cy) and eff and entry.width then
        entry.screen = { cx * eff, cy * eff, entry.width * eff }
      end
      entry.regions = {}
      local _, suffix
      for _, suffix in ipairs({ "Icon", "AutoCastable", "AutoCast", "Shine",
        "Cooldown", "HotKey", "Count", "Flash", "Border" }) do
        if Global(name .. suffix) then table.insert(entry.regions, suffix) end
      end
      if entry.action then any = true end
    end
    log.buttons[i] = entry
  end
  if not any then return end
  bar.logged = true
  bar.native = {}
  for i = 1, pet.count do
    bar.native[i] = log.buttons[i].screen
  end
  local _, barShown = Call(Global(bar.frame), "IsShown")
  log.barShown = barShown and true or false
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  UnrealUIDiagDB.mobilePet = UnrealUIDiagDB.mobilePet or {}
  UnrealUIDiagDB.mobilePet[bar.prefix] = log
end

-- The client's square pet toggle (pet portrait with "...", user screenshots
-- 2026-12-02): it opens a second row holding the pet's spells and stances
-- (PetActionButton4, 8-10 sat one row above 1-3, invisible until opened). Its
-- name is unknown, so it is found by place: the visible frame of a pet
-- button's size centred where that second row starts, above PetActionButton1
-- (native layout in UnrealUIDiagDB.mobilePet). Retried every few seconds until
-- found; candidates are kept in UnrealUIDiagDB.mobilePetScan.
pet.toggleTries = 0
pet.toggleNext = 0

local function Children(holder)
  local ok, list = pcall(function() return { holder:GetChildren() } end)
  return ok and list or {}
end

function pet.FindToggle()
  if pet.toggle then return pet.toggle end
  local bar = pet.bars[1]
  local native = bar.native
  local first = native and native[1]
  if not first or GetTime() < pet.toggleNext then return nil end
  -- Only a scan with a pet out counts: a character that gets its pet later
  -- (any level, any time) must still find the toggle. After 30 scans it
  -- keeps looking, every 30 s.
  local _, petShown = Call(Global("PetActionButton1"), "IsVisible")
  if not petShown then return nil end
  pet.toggleTries = pet.toggleTries + 1
  pet.toggleNext = GetTime() + (pet.toggleTries >= 30 and 30 or 2)

  local w = first[3]
  local rowY
  local i
  for i = 2, pet.count do
    local entry = native[i]
    if entry and math.abs(entry[2] - first[2]) > w / 2 then rowY = entry[2]; break end
  end
  local tx, ty = first[1], rowY or (first[2] + w * 1.17)

  local holders = {}
  local _, parent = Call(Global("PetActionButton1"), "GetParent")
  local _, grand = Call(parent, "GetParent")
  local _, h
  for _, h in ipairs({ parent, grand, Global("PetActionBarFrame"), WorldFrame, UIParent }) do
    holders[table.getn(holders) + 1] = h
  end
  local seen, best, bestDist = {}, nil, nil
  local log = { target = { tx, ty, w }, near = {} }
  for _, h in ipairs(holders) do
    if h and not seen[h] then
      seen[h] = true
      local _, f
      for _, f in ipairs(Children(h)) do
        local _, name = Call(f, "GetName")
        local skip = type(name) == "string" and (string.find(name, "^PetActionButton%d+$")
          or string.find(name, "^ActionBarPageButton") or string.find(name, "^UnrealUI"))
        local _, visible = Call(f, "IsVisible")
        if not skip and visible then
          local _, cx, cy = Call(f, "GetCenter")
          local eff = Num(f, "GetEffectiveScale")
          local fw = Num(f, "GetWidth")
          if tonumber(cx) and tonumber(cy) and eff and fw then
            local dx, dy = cx * eff - tx, cy * eff - ty
            local dist = math.sqrt(dx * dx + dy * dy)
            local size = fw * eff
            if dist < w * 2 then
              table.insert(log.near, { name = name or "?", dist = dist, size = size })
            end
            if dist < w / 2 and size > w * 0.5 and size < w * 1.8
              and (not bestDist or dist < bestDist) then
              best, bestDist = f, dist
            end
          end
        end
      end
    end
  end
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  UnrealUIDiagDB.mobilePetScan = log
  if best then
    pet.toggle = best
    local _, name = Call(best, "GetName")
    log.found = name or "?"
    if type(hooksecurefunc) == "function" then
      pcall(hooksecurefunc, best, "SetPoint", function()
        if not pet.busy then pet.Apply() end
      end)
    end
  end
  return best
end

-- The client's square stance toggle (user screenshots 2026-12-03: it stayed
-- over page button 2 with the current stance's icon). Diag
-- (UnrealUIDiagDB.mobilePet, emulator 2026-12-03): ShapeshiftButton1-10 are
-- anchored CENTER to ShapeshiftMobileButton, ~112 units above it, the same
-- toggle-opens-a-row layout as the pet bar. It is put on the arc in front of
-- the stance buttons and drawn round with the current stance's icon. Its own
-- art lives on a child frame, so the walk that hides the client's art (Hide
-- only: knowledge widgets.region_walk_wrapper_hide_honoured_setalpha_ignored)
-- never meets it and can run every tick.
pet.stanceToggleName = "ShapeshiftMobileButton"

-- Icon of the active form, else of the first one; whether a form is active;
-- that form's index (hudcooldown.lua reads its cooldown).
function pet.StanceToggleIcon()
  if type(GetShapeshiftFormInfo) ~= "function" then return nil end
  local first
  local i
  for i = 1, pet.count do
    local ok, tex, _, active = pcall(GetShapeshiftFormInfo, i)
    if not ok or not tex or tex == "" then break end
    if active then return tex, true, i end
    first = first or tex
  end
  return first, false, first and 1 or nil
end

-- One form only (a rogue's Stealth): the toggle casts it, no row to open
-- (user request 2026-12-09: two taps for one choice). CastShapeshiftForm is
-- documented "Not protected" (modules/stancebar.lua uses it on desktop);
-- pressing the active form cancels it, as the native Stealth toggle does.
function pet.SingleStance()
  if type(GetNumShapeshiftForms) ~= "function" then return false end
  local ok, forms = pcall(GetNumShapeshiftForms)
  return ok and tonumber(forms) == 1
end

function pet.StanceCastButton(frame, st)
  local cast = st.cast
  if not cast then
    cast = CreateFrame("Button", nil, frame)
    cast:SetAllPoints(frame)
    local _, level = Call(frame, "GetFrameLevel")
    if tonumber(level) then Call(cast, "SetFrameLevel", level + 3) end
    Call(cast, "RegisterForClicks", "LeftButtonUp")
    cast:SetScript("OnClick", function()
      if type(CastShapeshiftForm) == "function" then pcall(CastShapeshiftForm, 1) end
    end)
    st.cast = cast
  end
  local U = UnrealUI
  local editing = U and U.IsUnlocked and U.IsUnlocked()
  local single = pet.SingleStance() and not editing and not pet.StanceHidden()
  local _, shown = Call(cast, "IsShown")
  if single and not shown then cast:Show()
  elseif not single and shown then cast:Hide() end
  return pet.SingleStance()
end

-- The square border left around a round toggle (stance: user screenshot
-- 2026-12-03; pet: 2026-12-08) moved with it, so it is a frame of its own, as on the quick
-- action slots (quickactions.lua: unnamed sibling Frame, one UI-Quickslot2
-- texture, same centre). Hidden: a quickslot-art child of the toggle, and,
-- among the parent's children, a plain Frame of the toggle's size on its
-- centre whose texture is quickslot art. The parent walk stops once one is
-- found (then only re-hidden) or after a few tries; what was near is kept in
-- UnrealUIDiagDB.mobileStanceBezel / mobilePetBezel.
pet.stanceArtName = "UnrealUIMobileStanceToggleArt"
pet.stanceBezel = { tries = 0, log = "mobileStanceBezel" }
pet.toggleBezel = { tries = 0, log = "mobilePetBezel" }

local function IsQuickslotFrame(f)
  local _, kind = Call(f, "GetObjectType")
  if kind ~= "Frame" then return false end
  local ok, regions = pcall(function() return { f:GetRegions() } end)
  if not ok or table.getn(regions) == 0 or table.getn(regions) > 2 then return false end
  local _, region
  for _, region in ipairs(regions) do
    local _, path = Call(region, "GetTexture")
    if type(path) == "string" and string.find(string.lower(path), "quickslot", 1, true) then
      return true
    end
  end
  return false
end

function pet.HideBezel(frame, state)
  -- Only quickslot art: ShapeshiftButton1-10 may be the toggle's children.
  local _, child
  for _, child in ipairs(Children(frame)) do
    local _, name = Call(child, "GetName")
    local _, shown = Call(child, "IsShown")
    if shown and name ~= pet.stanceArtName and IsQuickslotFrame(child) then
      Call(child, "Hide")
    end
  end

  local bezel = state.frame
  if bezel then
    local _, shown = Call(bezel, "IsShown")
    if shown then Call(bezel, "Hide") end
    return
  end
  -- Counted only while the toggle shows (a class learns its first stance or
  -- form at any level); after 10 walks it keeps looking every 30 s.
  local _, toggleShown = Call(frame, "IsVisible")
  if not toggleShown then return end
  if GetTime() < (state.next or 0) then return end
  state.tries = state.tries + 1
  if state.tries >= 10 then state.next = GetTime() + 30 end
  local _, bx, by = Call(frame, "GetCenter")
  local beff = Num(frame, "GetEffectiveScale")
  local bw = Num(frame, "GetWidth")
  if not tonumber(bx) or not beff or not bw then return end
  bx, by, bw = bx * beff, by * beff, bw * beff
  local log = { near = {} }
  local _, parent = Call(frame, "GetParent")
  local _, own = Call(frame, "GetName")
  for _, child in ipairs(Children(parent)) do
    local _, name = Call(child, "GetName")
    local _, cx, cy = Call(child, "GetCenter")
    local eff = Num(child, "GetEffectiveScale")
    local w = Num(child, "GetWidth")
    if child ~= frame and (not own or name ~= own) and tonumber(cx) and tonumber(cy) and eff and w then
      cx, cy, w = cx * eff, cy * eff, w * eff
      if math.abs(cx - bx) < bw * 0.2 and math.abs(cy - by) < bw * 0.2 then
        local quick = IsQuickslotFrame(child)
        table.insert(log.near, { name = name or "?", w = w, quick = quick })
        -- Up to 3x: the toggle is shrunk onto the arc while its bezel keeps
        -- the client's size (warrior, emulator 2026-12-03: 97.6 wide, refused
        -- at 1.8x, so the square stayed).
        if quick and w > bw * 0.7 and w < bw * 3 then
          state.frame = child
          Call(child, "Hide")
          log.found = name or "?"
        end
      end
    end
  end
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  UnrealUIDiagDB[state.log] = log
end

-- Once, before anything is changed: the toggle's art, for the next check
-- (UnrealUIDiagDB.mobileStanceToggle).
function pet.LogStanceToggle(frame)
  local log = { regions = {}, children = {}, state = {} }
  local _, kind = Call(frame, "GetObjectType")
  log.kind = kind
  local ok, regions = pcall(function() return { frame:GetRegions() } end)
  local _, r
  if ok then
    for _, r in ipairs(regions) do
      local _, rk = Call(r, "GetObjectType")
      local _, path = Call(r, "GetTexture")
      local _, name = Call(r, "GetName")
      table.insert(log.regions, { kind = rk, name = name, path = path })
    end
  end
  for _, r in ipairs(Children(frame)) do
    local _, name = Call(r, "GetName")
    table.insert(log.children, name or "?")
  end
  for _, kind in ipairs({ "Normal", "Pushed", "Checked", "Highlight", "Disabled" }) do
    local _, tex = Call(frame, "Get" .. kind .. "Texture")
    local _, path = Call(tex, "GetTexture")
    log.state[kind] = path or false
  end
  local _, parent = Call(frame, "GetParent")
  local _, parentName = Call(parent, "GetName")
  log.parent = parentName
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  UnrealUIDiagDB.mobileStanceToggle = log
end

function pet.StyleStanceToggle(frame)
  -- Before the art and cast button, which take their level from it.
  if M.hudArc then M.hudArc.Lift(frame) end
  local st = pet.stanceToggleState
  if not st or st.frame ~= frame then
    local art = CreateFrame("Frame", pet.stanceArtName, frame)
    art:SetAllPoints(frame)
    art:EnableMouse(false)
    local _, level = Call(frame, "GetFrameLevel")
    if tonumber(level) then Call(art, "SetFrameLevel", level + 2) end
    st = { frame = frame, art = art, strips = {}, inDisc = {}, disc = round.stripDisc,
      view = round.ringView, plain = true }   -- not an action slot: no tint
    local n
    for n = 1, round.strips do
      st.strips[n] = art:CreateTexture(nil, "BACKGROUND")
    end
    st.ring = art:CreateTexture(nil, "ARTWORK")
    st.ring:SetTexture(round.ringPath)
    st.ring:SetPoint("CENTER", frame, "CENTER", 0, 0)
    st.dots = art:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    st.dots:SetText("...")
    pet.stanceToggleState = st
  end

  -- Parked off screen too: on each tap the client shows its square icon
  -- (Mobile_mobileIcon) again for a frame before this walk hides it
  -- (emulator burst capture 2026-12-10).
  local ok, regions = pcall(function() return { frame:GetRegions() } end)
  if ok then
    local _, region
    for _, region in ipairs(regions) do round.Park(region) end
  end
  -- The square border stayed after the walk (user screenshot 2026-12-03):
  -- a Button shows its state art again on every state change, so it is
  -- cleared through the setters, as pet.Style does, and the getters'
  -- objects are hidden too.
  if not st.logged then
    st.logged = true
    pet.LogStanceToggle(frame)
  end
  local _, kind
  for _, kind in ipairs({ "Normal", "Pushed", "Checked", "Disabled" }) do
    Call(frame, "Set" .. kind .. "Texture", "")
    local _, tex = Call(frame, "Get" .. kind .. "Texture")
    Call(tex, "SetAlpha", 0)
    Call(tex, "Hide")
  end
  pet.HideBezel(frame, pet.stanceBezel)

  -- "Show stance bar" off: the art frame does not take the toggle's alpha
  -- (rendering.parent_alpha_not_propagated), so it is hidden itself; in Edit
  -- Mode the icon is dimmed, as the aspect bar's.
  local hidden = pet.StanceHidden()
  local _, artShown = Call(st.art, "IsShown")
  if hidden and artShown then st.art:Hide()
  elseif not hidden and not artShown then st.art:Show() end
  local dim = pet.StanceOff() and 0.4 or 1
  if st.dim ~= dim then
    st.dim = dim
    round.Color(st, dim, dim, dim)
  end

  round.Layout(frame, st)
  -- No menu behind a lone form: no "..." either.
  if pet.StanceCastButton(frame, st) then st.dots:Hide() else st.dots:Show() end
  local width = Num(frame, "GetWidth")
  if width and width ~= st.dotsFor then
    st.dotsFor = width
    st.dots:ClearAllPoints()
    st.dots:SetPoint("BOTTOM", frame, "BOTTOM", 0, width * 0.14)
  end
  local tex = pet.StanceToggleIcon()
  if tex ~= st.path or st.size ~= st.pathSize then
    st.path, st.pathSize = tex, st.size
    local n
    for n = 1, round.strips do
      local strip = st.strips[n]
      if tex and st.inDisc[n] then
        strip:SetTexture(tex)
        strip:Show()
      else
        strip:Hide()
      end
    end
  end
end

-- /uui petcast: draws the pet spells that allow autocast as if it were on
-- (halo and sparkles), without casting or toggling anything. This session
-- only. The sparkles are the client's autocast particle model, drawn on a
-- Model of our own over the client's slot for it (knowledge
-- rendering.model_m2_spell_fx_in_ui: it ignores SetAlpha, Hide works).
pet.sparkleModel = "Interface\\Buttons\\UI-AutoCastButton.mdx"
pet.sparkles = {}   -- button name -> our Model

function pet.Sparkle(name, on)
  local model = pet.sparkles[name]
  if not on then
    if model then Call(model, "Hide") end
    return
  end
  if not model then
    local button = Global(name)
    local ok, made = pcall(CreateFrame, "Model", nil, button)
    if not ok or not made then return end
    model = made
    pet.sparkles[name] = model
    pcall(model.SetAllPoints, model, Global(name .. "AutoCast") or button)
    pcall(model.SetModel, model, pet.sparkleModel)
  end
  Call(model, "Show")
end

function pet.Simulate(name, path, allowed, enabled)
  local on = (pet.simulate and path and allowed) and true or false
  pet.Sparkle(name, on)
  return on or enabled
end

-- Returns the new state, how many pet slots allow autocast and whether a pet
-- is out. Off by default and never saved: nothing is drawn until the command
-- runs, and a reload ends it.
function pet.ToggleSimulate()
  pet.simulate = not pet.simulate
  local count, i = 0, nil
  for i = 1, pet.count do
    local _, allowed = PetInfo(i)
    if allowed then count = count + 1 end
  end
  pet.Apply()
  local hasPet = false
  if type(UnitExists) == "function" then
    local ok, exists = pcall(UnitExists, "pet")
    hasPet = ok and exists and true or false
  end
  return pet.simulate, count, hasPet
end

-- Round icon, round state art and the autocast halo; safe in combat (own
-- textures and state art only).
function pet.Style(bar, i)
  local name = bar.prefix .. i
  local button = Global(name)
  if not button then return end
  local st = round.state[name] or round.Build(button, name)
  -- Pet and stance buttons are not action slots: their tint is set below, and
  -- round.Watch must not replace it with some action slot's.
  st.plain = true
  round.Layout(button, st)

  local path, allowed, enabled, usable = bar.info(i)
  enabled = pet.Simulate(name, path, allowed, enabled)
  round.Park(Global(name .. "Icon"))   -- Hide alone let it flash square
  Call(Global(name .. "HotKey"), "Hide")
  Call(button, "SetNormalTexture", "")
  -- Square autocast art (corner brackets, sparkles on a square path): the
  -- halo below shows the state instead.
  Call(Global(name .. "AutoCastable"), "SetAlpha", 0)
  Call(Global(name .. "AutoCast"), "SetAlpha", 0)
  Call(Global(name .. "Shine"), "SetAlpha", 0)

  local ps = pet.state[name]
  if not ps then
    ps = {}
    pet.state[name] = ps
    round.burst.Install(name)
  end

  -- Strips are set again only when the icon or the button size changed.
  if path == "" then path = nil end
  if path ~= ps.path or st.size ~= ps.size then
    ps.path, ps.size = path, st.size
    local n
    for n = 1, round.strips do
      local tex = st.strips[n]
      if path and st.inDisc[n] then
        tex:SetTexture(path)
        tex:Show()
      else
        tex:Hide()
      end
    end
  end
  usable = usable and true or false
  if usable ~= ps.usable then
    ps.usable = usable
    if usable then
      round.Color(st, 1, 1, 1)
    else
      round.Color(st, 0.4, 0.4, 0.4)
    end
  end

  if path and allowed and enabled then
    if not ps.halo then
      ps.halo = button:CreateTexture(nil, "BORDER")
      ps.halo:SetTexture(pet.haloPath)
      ps.halo:SetPoint("CENTER", button, "CENTER", 0, 0)
    end
    local width = Num(button, "GetWidth")
    if width and width ~= ps.haloFor then
      ps.haloFor = width
      local disc = width * round.iconShare * round.ringDisc
      ps.halo:SetWidth(disc / pet.haloShare)
      ps.halo:SetHeight(disc / pet.haloShare)
    end
    ps.halo:Show()
  elseif ps.halo then
    ps.halo:Hide()
  end
end

local function Clamp(v)
  if v < -1 then return -1 end
  if v > 1 then return 1 end
  return v
end

-- Allowed angles (radians) on a ring: centre above the XP bar margin, top
-- below the chat window.
function pet.Limits(sy, radius, size, chatBottom)
  local lo = math.rad(pet.firstAngle)
  local hi = math.rad(pet.lastAngle)
  local low = math.asin(Clamp((pet.bottomMargin + size / 2 - sy) / radius))
  if low > lo then lo = low end
  if chatBottom then
    local high = math.asin(Clamp((chatBottom - pet.chatMargin - size / 2 - sy) / radius))
    if high < hi then hi = high end
  end
  return lo, hi
end

-- Rings for n buttons around a stick at (sx, sy): a list of
-- { radius, start, step, take } plus the button width, all UIParent units.
-- sw sizes the gaps; outer is the stick's drawn width.
function pet.Fit(n, sy, sw, outer, chatBottom)
  local pages = M.pageButtons
  local pageGap = pages and pages.gapShare or 0.15
  local pageSize = pages and pages.sizeShare or 0.32
  local edge = outer * 0.5 + sw * (pageGap + pageSize + pet.ringGapShare)
  local gap = sw * pet.gapShare
  local arc = M.hudArc
  local full = arc and arc.smallSize or pet.size
  local least = full * pet.minRatio
  local size = full
  local rings
  local k
  for k = 1, 5 do
    rings = {}
    local left = n
    local radius = edge + size / 2
    local r
    for r = 1, pet.rings do
      if left <= 0 then break end
      local lo, hi = pet.Limits(sy, radius, size, chatBottom)
      local step = 2 * math.asin(Clamp((size + gap) / (2 * radius)))
      local cap = 1
      if hi > lo and step > 0 then cap = math.floor((hi - lo) / step + 0.0001) + 1 end
      local take = left
      if take > cap and r < pet.rings then take = cap end
      local total = (take - 1) * step
      local start = math.rad(pet.centreAngle) - total / 2
      if start + total > hi then start = hi - total end
      if start < lo then start = lo end
      table.insert(rings, { radius = radius, start = start, step = step, take = take,
        fits = take <= cap })
      left = left - take
      radius = radius + size + gap
    end
    local last = rings[table.getn(rings)]
    if (last and last.fits) or size <= least + 0.01 then break end
    size = math.max(least, size * 0.9)
  end
  return rings, size
end

-- Scale to `size` UIParent units wide, centre at (x, y) from the screen's
-- bottom-left, or from the centre of `anchor` (petbarmove.lua).
function pet.Place(button, size, x, y, uiEff, anchor)
  local width = Num(button, "GetWidth")
  local scale = Num(button, "GetScale")
  local eff = Num(button, "GetEffectiveScale")
  if not width or not scale or not eff then return end
  local want = size * uiEff / (width * eff / scale)
  if math.abs(scale - want) > 0.001 then
    Call(button, "SetScale", want)
    eff = eff / scale * want
    round.Relayout(button)
  end
  local r = eff / uiEff
  local ox, oy = x / r, y / r
  local target = anchor or UIParent
  local corner = anchor and "CENTER" or "BOTTOMLEFT"
  local okN, count = Call(button, "GetNumPoints")
  if okN and count == 1 then
    local ok, point, rel, relPoint, px, py = Call(button, "GetPoint", 1)
    -- GetPoint may hand the relative frame back by name.
    if anchor and type(rel) == "string" then
      local _, own = Call(anchor, "GetName")
      if rel == own then rel = anchor end
    end
    if ok and point == "CENTER" and rel == target and relPoint == corner
      and math.abs((px or 0) - ox) < 0.5 and math.abs((py or 0) - oy) < 0.5 then
      return
    end
  end
  Call(button, "ClearAllPoints")
  Call(button, "SetPoint", "CENTER", target, corner, ox, oy)
end

-- Bottom of the chat window, UIParent units, when it is shown.
function pet.ChatBottom()
  local chat = M.chat
  local frame = Global("ChatFrame1")
  if not chat or not chat.Rect or not frame then return nil end
  local _, shown = Call(frame, "IsVisible")
  if not shown then return nil end
  local rect = chat.Rect(frame)
  return rect and rect.bottom or nil
end

-- Pet buttons of the client's always-open first row (same native height as
-- PetActionButton1); true for all when the native layout is unknown.
function pet.FirstRow(i)
  local native = pet.bars[1].native
  local first, entry = native and native[1], native and native[i]
  if not first or not entry then return true end
  return math.abs(entry[2] - first[2]) < first[3] / 2
end

-- Order along the arc: pet first row, the pet toggle, the pet's second row
-- (shows when the toggle opens it), the stance toggle, then stances.
-- A shown button with no action is made invisible and moved off screen, so
-- an empty slot neither shows nor catches taps on the HUD.
pet.zeroed = {}

function pet.Zero(button)
  if not button then return end
  local _, shown = Call(button, "IsShown")
  if not shown then return end
  pet.zeroed[button] = true
  Call(button, "SetAlpha", 0)
  Call(button, "ClearAllPoints")
  Call(button, "SetPoint", "TOPRIGHT", UIParent, "BOTTOMLEFT", -50, -50)
end

-- The stance buttons are kept off the HUD ("Show stance bar" off, outside
-- Edit Mode); true also dims the menu button in Edit Mode.
-- With a controller the gamepad bar replaces the arc: no stance bar either.
function pet.StanceOff()
  local pad = M.gamepadBar
  if pad and pad.active then return true end
  local mv = M.stanceMove
  return mv and mv.Enabled and not mv.Enabled() or false
end

function pet.StanceHidden()
  if not pet.StanceOff() then return false end
  local U = UnrealUI
  return not (U and U.IsUnlocked and U.IsUnlocked())
end

-- With a controller the pad bar replaces the arc (user request 2026-12-15):
-- the pet row, its menu button and the stance toggle go off screen, as an empty
-- slot does. The pad bar shows the pet itself (gamepadbar.lua pet strip, and
-- the LB + LT layer). Edit Mode keeps them so their movers still work. Moved
-- in combat too, as the other touch buttons are (movesHud).
function pet.PadHidden()
  local pad = M.gamepadBar
  if not (pad and pad.active) then return false end
  local U = UnrealUI
  if U and U.IsUnlocked and U.IsUnlocked() then return false end
  return not Locked() or pad.movesHud and true or false
end

function pet.HideForPad()
  local b, i
  for b = 1, table.getn(pet.bars) do
    for i = 1, pet.count do
      pet.Zero(Global(pet.bars[b].prefix .. i))
    end
  end
  pet.Zero(pet.FindToggle())
  pet.Zero(Global(pet.stanceToggleName))
end

function pet.Layout()
  if pet.PadHidden() then
    pet.HideForPad()
    return
  end
  local stick = M.moveStick
  if Locked() or not stick or not stick.Geometry then return end
  local sx, sy, sw, outer = stick.Geometry()
  local uiEff = Num(UIParent, "GetEffectiveScale")
  if not sx or not sw or sw <= 0 or not uiEff then return end

  local placed, later, stances = {}, {}, {}
  local b, i
  for b = 1, table.getn(pet.bars) do
    local bar = pet.bars[b]
    for i = 1, pet.count do
      local button = Global(bar.prefix .. i)
      if button then
        local _, shown = Call(button, "IsShown")
        if bar.info(i) then
          if shown then
            if b > 1 then
              table.insert(stances, button)
            elseif pet.FirstRow(i) then
              table.insert(placed, button)
            else
              table.insert(later, button)
            end
          end
          if pet.zeroed[button] then
            pet.zeroed[button] = nil
            Call(button, "SetAlpha", 1)
          end
        elseif shown then
          pet.zeroed[button] = true
          Call(button, "SetAlpha", 0)
          Call(button, "ClearAllPoints")
          Call(button, "SetPoint", "TOPRIGHT", UIParent, "BOTTOMLEFT", -50, -50)
        end
      end
    end
  end
  local toggle = pet.FindToggle()
  -- Back from the pad bar: the toggle was made invisible and parked.
  if toggle and pet.zeroed[toggle] then
    pet.zeroed[toggle] = nil
    Call(toggle, "SetAlpha", 1)
  end
  if toggle and table.getn(placed) > 0 then
    local _, shown = Call(toggle, "IsShown")
    if shown then table.insert(placed, toggle) end
  end
  for i = 1, table.getn(later) do
    table.insert(placed, later[i])
  end
  -- Placed on their Edit Mode anchors: the arc is left to the stances.
  local move = M.petMove
  if move and move.Layout(sx, sy, sw, outer, uiEff) then placed = {} end
  local stanceItems = {}
  local stanceToggle = Global(pet.stanceToggleName)
  -- "Show stance bar" off (stancemove.lua): off the HUD, as an empty slot;
  -- Edit Mode keeps the menu button so the option can be turned back on.
  local stanceOff = pet.StanceHidden()
  -- A hunter has no stances: the aspect bar (aspectbar.lua) is its toggle and
  -- buttons. The client's empty stance toggle takes no slot then, or the Edit
  -- Mode anchor sat on that blank spot, one step off the aspect toggle (user
  -- screenshot 2026-12-11).
  local aspects = M.aspectBar and M.aspectBar.Items()
  if aspects and table.getn(stances) == 0 then stanceOff = true end
  if stanceOff then
    pet.Zero(stanceToggle)
    for i = 1, table.getn(stances) do pet.Zero(stances[i]) end
    stances = {}
  elseif stanceToggle and pet.zeroed[stanceToggle] then
    pet.zeroed[stanceToggle] = nil
    Call(stanceToggle, "SetAlpha", 1)
  end
  if stanceToggle and not stanceOff then
    local _, shown = Call(stanceToggle, "IsShown")
    if shown then table.insert(stanceItems, stanceToggle) end
  end
  for i = 1, table.getn(stances) do
    table.insert(stanceItems, stances[i])
  end
  -- The aspects are placed like any other stance.
  if aspects then
    for i = 1, table.getn(aspects) do
      table.insert(stanceItems, aspects[i])
    end
  end
  -- Placed on their Edit Mode anchor (stancemove.lua): the arc leaves them out.
  local stanceMove = M.stanceMove
  if stanceMove and stanceMove.Layout(sx, sy, sw, outer, uiEff, stanceItems) then
    stanceItems = {}
  end
  for i = 1, table.getn(stanceItems) do
    table.insert(placed, stanceItems[i])
  end
  local n = table.getn(placed)
  if n == 0 then return end

  local rings, size = pet.Fit(n, sy, sw, outer, pet.ChatBottom())
  local index = 1
  local r
  for r = 1, table.getn(rings) do
    local ring = rings[r]
    for i = 1, ring.take do
      local angle = ring.start + (i - 1) * ring.step
      pet.Place(placed[index], size, sx + ring.radius * math.cos(angle),
        sy + ring.radius * math.sin(angle), uiEff)
      index = index + 1
    end
  end
end

-- The toggle in the spell buttons' look (user request 2026-12-02): its own
-- art (square pet portrait, "...") is made invisible every tick, never hidden,
-- and the pet's family icon is drawn round under the same rim, with "..."
-- kept on top so it still reads as "more".
pet.toggleIcon = "Interface\\Icons\\Ability_Hunter_BeastTaming"

function pet.ToggleIcon()
  if type(GetPetIcon) == "function" then
    local ok, path = pcall(GetPetIcon)
    if ok and type(path) == "string" and path ~= "" then return path end
  end
  return pet.toggleIcon
end

function pet.StyleToggle(toggle)
  if M.hudArc then M.hudArc.Lift(toggle) end
  local st = pet.toggleState
  if not st or st.frame ~= toggle then
    st = { frame = toggle, strips = {}, inDisc = {}, disc = round.stripDisc,
      view = round.ringView, own = {}, plain = true }   -- no action slot tint
    local n
    for n = 1, round.strips do
      st.strips[n] = toggle:CreateTexture(nil, "BACKGROUND")
      st.own[st.strips[n]] = true
    end
    st.ring = toggle:CreateTexture(nil, "ARTWORK")
    st.ring:SetTexture(round.ringPath)
    st.ring:SetPoint("CENTER", toggle, "CENTER", 0, 0)
    st.own[st.ring] = true
    st.dots = toggle:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    st.dots:SetText("...")
    st.own[st.dots] = true
    pet.toggleState = st
  end

  local ok, regions = pcall(function() return { toggle:GetRegions() } end)
  if ok then
    local _, region
    for _, region in ipairs(regions) do
      -- Parked off screen too, as the stance toggle's: a tap there showed
      -- the client's square icon for a frame (emulator 2026-12-10).
      if not st.own[region] then
        Call(region, "SetAlpha", 0)
        round.Park(region, true)
      end
    end
  end
  -- Child frames too, except any that holds a pet or stance button (the
  -- second row could live inside the toggle).
  if not st.keep then
    st.keep = {}
    local b, i
    for b = 1, table.getn(pet.bars) do
      for i = 1, pet.count do
        local _, up = Call(Global(pet.bars[b].prefix .. i), "GetParent")
        local depth = 0
        while up and depth < 8 do
          st.keep[up] = true
          _, up = Call(up, "GetParent")
          depth = depth + 1
        end
      end
    end
  end
  local _, child
  for _, child in ipairs(Children(toggle)) do
    local _, name = Call(child, "GetName")
    local button = type(name) == "string"
      and (string.find(name, "^PetActionButton") or string.find(name, "^ShapeshiftButton"))
    if not button and not st.keep[child] then Call(child, "SetAlpha", 0) end
  end

  pet.HideBezel(toggle, pet.toggleBezel)

  -- The other slots' press burst (user request 2026-12-08). Its frame is a
  -- child of the toggle, so the walk above may have just faded it.
  local _, toggleName = Call(toggle, "GetName")
  if toggleName then
    round.burst.Install(toggleName)
    local burst = round.burst.state[toggleName]
    if burst and burst.frame then Call(burst.frame, "SetAlpha", 1) end
  end

  round.Layout(toggle, st)
  local width = Num(toggle, "GetWidth")
  if width and width ~= st.dotsFor then
    st.dotsFor = width
    st.dots:ClearAllPoints()
    st.dots:SetPoint("BOTTOM", toggle, "BOTTOM", 0, width * 0.14)
  end
  local path = pet.ToggleIcon()
  if path ~= st.path or st.size ~= st.pathSize then
    st.path, st.pathSize = path, st.size
    local n
    for n = 1, round.strips do
      local tex = st.strips[n]
      if st.inDisc[n] then
        tex:SetTexture(path)
        tex:Show()
      else
        tex:Hide()
      end
    end
  end
end

-- The dark rectangle behind the opened second row: the client's plate, sized
-- for its own square row, so it sits empty once the buttons are on the arc
-- (found on MuMu 2026-12-08: PetActionMorePlate < PetActionMoreFrame). Only
-- its regions are hidden, never the frame.
pet.plateName = "PetActionMorePlate"

function pet.HidePlate()
  local plate = Global(pet.plateName)
  if not plate then return end
  local ok, regions = pcall(function() return { plate:GetRegions() } end)
  if not ok then return end
  local _, region
  for _, region in ipairs(regions) do
    local _, shown = Call(region, "IsShown")
    if shown then Call(region, "Hide") end
  end
end

-- An empty slot off screen, already drawn empty: nothing to style. Showing it
-- asks for a pass (pet.Request).
function pet.Idle(bar, i)
  local name = bar.prefix .. i
  local ps = pet.state[name]
  if not ps or ps.path or bar.info(i) then return false end
  local _, visible = Call(Global(name), "IsVisible")
  return not visible
end

local function ApplyAll()
  pet.HidePlate()
  local b, i
  for b = 1, table.getn(pet.bars) do
    local bar = pet.bars[b]
    if Global(bar.prefix .. "1") then
      pet.Diagnose(bar)
      for i = 1, pet.count do
        if not pet.Idle(bar, i) then pet.Style(bar, i) end
      end
    end
  end
  pet.Layout()
  if pet.toggle then pet.StyleToggle(pet.toggle) end
  local stanceToggle = Global(pet.stanceToggleName)
  if stanceToggle then pet.StyleStanceToggle(stanceToggle) end
end

-- `busy` stops our own SetPoint / SetScale re-entering through the hooks.
function pet.Apply()
  if pet.busy then return end
  pet.busy = true
  pet.usable = nil
  local ok, err = pcall(ApplyAll)
  pet.busy = false
  pet.usable = nil
  if not ok and type(UnrealUIDiagDB) == "table" then
    UnrealUIDiagDB.mobilePetError = tostring(err)
  end
end

local function OnMoved()
  if not pet.busy then pet.Apply() end
end

-- As in hudarc.lua: a button showing asks for one pass on
-- the next frame. Every button's OnShow fires when the HUD comes back (an
-- NPC window closing), and each ran the whole layout, then re-placed the bar
-- every frame for pet.settle seconds.
pet.pending = false
function pet.Request()
  pet.pending = true
end

local function OnShown()
  pet.Request()
end

-- Same hooks as hudarc.lua: re-place right after a client SetPoint / SetScale
-- or OnShow, and re-skin after every native bar update.
function pet.Hook()
  if type(hooksecurefunc) ~= "function" then return end
  pet.buttonHooked = pet.buttonHooked or {}
  local b, i
  for b = 1, table.getn(pet.bars) do
    local bar = pet.bars[b]
    if not bar.hooked and type(Global(bar.update)) == "function" then
      bar.hooked = pcall(hooksecurefunc, bar.update, pet.Apply)
    end
    for i = 1, pet.count do
      local name = bar.prefix .. i
      local button = Global(name)
      if button and not pet.buttonHooked[name] then
        pet.buttonHooked[name] = true
        pcall(hooksecurefunc, button, "SetPoint", OnMoved)
        pcall(hooksecurefunc, button, "SetScale", OnMoved)
        Call(button, "HookScript", "OnShow", OnShown)
      end
    end
  end
  local plate = Global(pet.plateName)
  if plate and not pet.buttonHooked[pet.plateName] then
    pet.buttonHooked[pet.plateName] = true
    Call(plate, "HookScript", "OnShow", pet.HidePlate)
  end
  local stanceToggle = Global(pet.stanceToggleName)
  if stanceToggle and not pet.buttonHooked[pet.stanceToggleName] then
    pet.buttonHooked[pet.stanceToggleName] = true
    pcall(hooksecurefunc, stanceToggle, "SetPoint", OnMoved)
    pcall(hooksecurefunc, stanceToggle, "SetScale", OnMoved)
    Call(stanceToggle, "HookScript", "OnShow", OnShown)
  end
end

local driver = CreateFrame("Frame", nil, UIParent)
local elapsed = pet.period
local lastTick

local function Watch(event)
  pcall(driver.RegisterEvent, driver, event)
end
-- UNIT_PET, PET_BAR_* and the shapeshift events have no compact record on
-- this client (modules/petbar.lua, stancebar.lua): accelerators only, the
-- tick is the guarantee.
Watch("PLAYER_ENTERING_WORLD")
Watch("PLAYER_REGEN_ENABLED")
Watch("UI_SCALE_CHANGED")
Watch("DISPLAY_SIZE_CHANGED")
Watch("UNIT_PET")
Watch("PET_BAR_UPDATE")
Watch("UPDATE_SHAPESHIFT_FORMS")
Watch("UPDATE_SHAPESHIFT_FORM")
driver:SetScript("OnEvent", function()
  pet.settleUntil = GetTime() + pet.settle
  pet.Hook()
  pet.Apply()
end)
driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if lastTick then elapsed = elapsed + (now - lastTick) end
  lastTick = now
  -- Set in a loading event of a reload, where GetTime() reads 0 (knowledge.json
  -- / api.gettime_zero_at_entering_world): the settling starts now.
  if pet.settleUntil <= pet.settle then pet.settleUntil = now + pet.settle end
  -- Settling re-places at settlePeriod, not every frame: the SetPoint /
  -- SetScale / OnShow hooks already catch the client's own moves at once.
  local period = now < pet.settleUntil and pet.settlePeriod or pet.period
  if elapsed < period and not pet.pending then return end
  elapsed = 0
  pet.pending = false
  pet.Hook()
  pet.Apply()
end)
