-- unrealUI :: mobile/barpicker.lua
--
-- Mobile client: the player chooses the HUD action slot a bag item goes to
-- (user request 2026-12-08). The bag's "Add to action bar" (bagsdetail.lua
-- dt.AddToBar) fades the bag out, a banner at the top names the item, and
-- every action button the HUD shows gets a pulsing gold glow (padglow.lua)
-- with a tap catcher over it. A tap on one places the item there (what the
-- slot held is replaced); Cancel gives up. Both bring the bag back. A tap
-- anywhere else is taken and does nothing, so no spell is cast and the camera
-- does not turn while choosing.
--
-- The page buttons beside the stick work meanwhile: a tap keeps its page, with
-- or without "Tap to keep spell page" (pagebuttons.lua pages.SetPicking).
--
-- Targets: every shown HUD button with its action slot. The fan or bar 1
-- (ActionButton / BonusActionButton 1-10, slot from hudextra.lua PageSlot on
-- the held page), page 1's slots 9-10 (hudextra.lua), the extra buttons
-- (hudpins.lua) and bars 3-5 (hudbar.lua), which carry uuiSlot. Read again a
-- few times a second: the HUD may settle after the bag fades.
--
-- Catchers are placed in UIParent units from each button's centre, never
-- anchored to the client's buttons (protected frames).
--
-- The faded window (the bag, or a docked bag's owner) keeps its state: it is
-- faded by alpha, not hidden, because hiding the merchant window would end
-- the merchant interaction. If it closes meanwhile, the picker gives up.
--
-- Also used by the Macros window (macro.lua), which closes itself first (it
-- hides the HUD) and comes back through onStop.
--
-- With a controller in use the choosing is padassign.lua's: the player presses
-- the shortcut itself (user request 2026-12-13).
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local BP = {
  catchers = {},
  period = 0.25,              -- seconds between target reads
  -- Above every window: the faded one must not take a tap. The bag sits at
  -- TOOLTIP 100 (bags.lua bw.STRATA), its item panel up to 150.
  strata = "TOOLTIP", level = 300,
  -- Banner, in bag reference units (bags.lua bw.k).
  width = 820, height = 132, top = 24, icon = 84, pad = 22, gap = 16,
  buttonWidth = 200, buttonHeight = 60,
  titleSize = 26, nameSize = 21,
}
M.barPicker = BP

function BP.Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

function BP.Call(object, method, a, b)
  local fn = object and object[method]
  if not fn then return false end
  local ok, r1, r2 = pcall(fn, object, a, b)
  if ok then return true, r1, r2 end
  return false
end

-- Centre and width of a shown, opaque, on-screen `frame` in UIParent units,
-- or nil. In a stance the ActionButtons stay shown at alpha 0 under the
-- bonus buttons (hudarc.lua arc.LiftBonus).
function BP.Measure(frame)
  local _, visible = BP.Call(frame, "IsVisible")
  if not visible then return nil end
  local found, alpha = BP.Call(frame, "GetEffectiveAlpha")
  if not found then _, alpha = BP.Call(frame, "GetAlpha") end
  if tonumber(alpha) and tonumber(alpha) < 0.05 then return nil end
  local _, x, y = BP.Call(frame, "GetCenter")
  local _, w = BP.Call(frame, "GetWidth")
  local _, eff = BP.Call(frame, "GetEffectiveScale")
  local _, ui = BP.Call(UIParent, "GetEffectiveScale")
  x, y, w, eff, ui = tonumber(x), tonumber(y), tonumber(w), tonumber(eff), tonumber(ui)
  if not (x and y and w and eff and ui) or ui <= 0 then return nil end
  local r = eff / ui
  x, y, w = x * r, y * r, w * r
  local _, sw = BP.Call(UIParent, "GetWidth")
  local _, sh = BP.Call(UIParent, "GetHeight")
  sw, sh = tonumber(sw), tonumber(sh)
  -- Bar layout sends unused buttons far past the screen edge (hudarc.lua
  -- arc.away, 4000). Not UIParent's own size: the HUD is drawn past it, the
  -- fan's slot 10 at x 1405 with UIParent 1371 wide (MuMu probe 2026-12-08).
  if w < 4 or not sw or not sh or x < -sw * 0.25 or y < -sh * 0.25 or
     x > sw * 1.5 or y > sh * 1.5 then
    return nil
  end
  return x, y, w
end

function BP.Targets()
  local list, seen = {}, {}
  local function Add(frame, action)
    action = tonumber(action)
    if not frame or not action or seen[action] then return end
    local x, y, size = BP.Measure(frame)
    if not x then return end
    seen[action] = true
    table.insert(list, { x = x, y = y, size = size, action = action })
  end
  local arc, extra = M.hudArc, M.hudExtra
  local page = arc and arc.Page and arc.Page() or 1
  -- Page 1's slots 9-10 are hudextra.lua's buttons; the client's
  -- ActionButton9-10 under them are shown but not visible there.
  local own = {}
  local _, index, button
  if extra then
    for index, button in pairs(extra.buttons) do
      Add(button, button.uuiSlot)
      if page <= 1 then own[index] = true end
    end
  end
  local i
  for i = 1, 10 do
    if not own[i] then
      local action = extra and extra.PageSlot(page, i) or (page - 1) * 10 + i
      Add(BP.Global("BonusActionButton" .. i), action)
      Add(BP.Global("ActionButton" .. i), action)
    end
  end
  local pins = M.hudPins
  if pins then
    for _, button in pairs(pins.buttons) do Add(button, button.uuiSlot) end
  end
  local bar = M.hudBar
  if bar and bar.list then
    for _, button in ipairs(bar.list) do Add(button, button.uuiSlot) end
  end
  local pages = M.pageButtons
  if pages then
    for i = 1, table.getn(pages.names) do
      local x, y, size = BP.Measure(BP.Global(pages.names[i]))
      if x then
        table.insert(list, { x = x, y = y, size = size, page = pages.numbers[i] })
      end
    end
  end
  return list
end

function BP.Build()
  if BP.veil then return end
  local bw = M.bags
  local k = bw.k
  local veil = CreateFrame("Button", "UnrealUIMobileBarPicker", UIParent)
  veil:SetFrameStrata(BP.strata)
  veil:SetFrameLevel(BP.level)
  veil:SetAllPoints(UIParent)
  veil:EnableMouse(true)
  veil:Hide()
  veil:SetScript("OnUpdate", function() BP.Tick() end)
  BP.veil = veil

  local banner = CreateFrame("Frame", nil, veil)
  banner:SetFrameLevel(veil:GetFrameLevel() + 60)
  banner:SetWidth(BP.width * k)
  banner:SetHeight(BP.height * k)
  banner:SetPoint("TOP", UIParent, "TOP", 0, -BP.top * k)
  banner:EnableMouse(true)
  bw.Frame(banner, bw.smallUnit)
  local face = bw.Texture(banner, "BORDER", bw.art .. "ItemSlot", BP.icon)
  face:SetPoint("LEFT", banner, "LEFT", BP.pad * k, 0)
  BP.art = banner:CreateTexture(nil, "ARTWORK")
  BP.art:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  BP.art:SetPoint("TOPLEFT", face, "TOPLEFT", 5 * k, -5 * k)
  BP.art:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", -5 * k, 5 * k)
  BP.cancel = bw.Button(banner, BP.buttonWidth, BP.buttonHeight, M.L("COMMON_CANCEL"), nil,
                        function() BP.Stop() end)
  BP.cancel:SetPoint("RIGHT", banner, "RIGHT", -BP.pad * k, 0)
  BP.title = bw.Text(banner, BP.titleSize, bw.gold)
  BP.title:SetPoint("TOPLEFT", face, "TOPRIGHT", BP.gap * k, -8 * k)
  BP.name = bw.Text(banner, BP.nameSize, bw.light)
  BP.name:SetPoint("BOTTOMLEFT", face, "BOTTOMRIGHT", BP.gap * k, 8 * k)
  BP.room = (BP.width - BP.pad * 2 - BP.icon - BP.buttonWidth - BP.gap * 2) * k
end

function BP.Catcher(n)
  local c = BP.catchers[n]
  if c then return c end
  c = CreateFrame("Button", nil, BP.veil)
  c:SetFrameLevel(BP.veil:GetFrameLevel() + 20)
  c:EnableMouse(true)
  BP.Call(c, "RegisterForClicks", "LeftButtonUp")
  c:SetScript("OnClick", function() BP.Tap(c) end)
  if M.padGlow then c.glow = M.padGlow.New(c) end
  BP.catchers[n] = c
  return c
end

-- A page button turns the page and the choosing goes on; a slot ends it.
function BP.Tap(c)
  if not c.page then
    BP.Stop(c.action)
    return
  end
  M.pageButtons.Select(c.page)
  BP.Place()
end

function BP.HideCatcher(c)
  if c:IsShown() then c:Hide() end
  if c.glow then c.glow:Hide() end
end

-- One catcher over each target, with a glow on the slots; the rest hidden.
function BP.Place()
  local list = BP.Targets()
  local count = table.getn(list)
  local n
  for n = 1, count do
    local t, c = list[n], BP.Catcher(n)
    c.action, c.page = t.action, t.page
    local key = math.floor(t.x) .. ":" .. math.floor(t.y) .. ":" .. math.floor(t.size)
    if c.key ~= key then
      c.key = key
      c:ClearAllPoints()
      c:SetPoint("CENTER", UIParent, "BOTTOMLEFT", t.x, t.y)
      c:SetWidth(t.size)
      c:SetHeight(t.size)
    end
    if not c:IsShown() then c:Show() end
    if c.glow then
      if t.page then c.glow:Hide() else c.glow:Attach(c, 0) end
    end
  end
  for n = count + 1, table.getn(BP.catchers) do
    BP.HideCatcher(BP.catchers[n])
  end
end

function BP.Tick()
  local spec = BP.spec
  if not spec then return end
  if spec.hide and not spec.hide:IsShown() then
    BP.Stop()
    return
  end
  local now = GetTime()
  if BP.nextRead and now < BP.nextRead then return end
  BP.nextRead = now + BP.period
  BP.Place()
end

-- spec: texture, link, hide (the window faded meanwhile), onPick(action)
-- run once a slot is tapped, onStop() run when it ends either way. False when
-- the HUD is not up: nothing to pick.
function BP.Start(spec)
  local pad = M.padAssign
  if pad and pad.Wanted() then return pad.Start(spec) end
  local extra = M.hudExtra
  if type(spec) ~= "table" or not M.bags or not M.bags.k or
     not (extra and extra.HudVisible()) then
    return false
  end
  if BP.spec then BP.Stop() end
  BP.Build()
  BP.spec = spec
  BP.art:SetTexture(spec.texture)
  M.bags.FitText(BP.title, M.L("BAGS_BAR_PICK_TITLE"), BP.room)
  -- The link's own colour, without its brackets.
  local name = type(spec.link) == "string" and string.gsub(spec.link, "|H.-|h%[(.-)%]|h", "%1") or ""
  M.bags.FitText(BP.name, name, BP.room)
  if spec.hide then
    spec.alpha = spec.hide:GetAlpha()
    spec.hide:SetAlpha(0)
  end
  BP.nextRead = nil
  if M.pageButtons then M.pageButtons.SetPicking(true) end
  BP.veil:Show()
  BP.Place()
  return true
end

-- `action`: the slot tapped; nil gives up.
function BP.Stop(action)
  local spec = BP.spec
  if not spec then return end
  BP.spec = nil
  BP.veil:Hide()
  local n
  for n = 1, table.getn(BP.catchers) do BP.HideCatcher(BP.catchers[n]) end
  if spec.hide then pcall(spec.hide.SetAlpha, spec.hide, spec.alpha or 1) end
  if action and spec.onPick then pcall(spec.onPick, action) end
  if M.pageButtons then M.pageButtons.SetPicking(false) end
  if spec.onStop then pcall(spec.onStop) end
end

function BP.Active()
  return BP.spec ~= nil
end

