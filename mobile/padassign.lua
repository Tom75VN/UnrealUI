-- unrealUI :: mobile/padassign.lua
--
-- Mobile client: giving a spell, macro or item a controller shortcut by
-- pressing that shortcut (user request 2026-12-13). Y on a spell, macro, bag
-- item or worn item, or its "Add to action bar" button while the controller is
-- the input in use, opens a screen with every slot of the pad bar: the pages
-- held with LT, RT, RB and LT + RT, and the D-pad's own four. With nothing held
-- the D-pad moves from page to page and A opens one (user report 2026-12-13:
-- moving between pages filled the D-pad's slots instead); then a slot button
-- puts the thing there, and the window behind comes back on the same element.
-- Holding a trigger still lights its page and takes the button at once.
--
-- On an opened page every button with a slot there is that slot, so LB goes
-- back (B too where it has none). B before that cancels; X takes back the last
-- change where it is no slot. A finger may tap a slot instead.
--
-- The same screen clears shortcuts (spec.clear: the Spellbook's "Clear a
-- shortcut"); it then stays open until B.
--
-- Who places what stays with the windows: they pass PA.Start the spec of the
-- touch picker (barpicker.lua BP.Start, which hands over to this one while the
-- controller is in use), whose onPick(action) fills the slot.
--
-- The client's pad cursor would press the window behind with A. Meanwhile the
-- client is told that no window is open (GamepadCursor_GetWindows), so its
-- cursor is off. The screen closes only once every button is up, so the press
-- that chose a slot never reaches the window either.
--
-- The slot drawing (PA.Cross, PA.Combo) is also the Spellbook's
-- (spellbookpad.lua).
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile or not UnrealUI or not UnrealUIMobile.gamepadBar then return end

local PA = {
  M = UnrealUIMobile,
  U = UnrealUI,
  bar = UnrealUIMobile.gamepadBar,
  -- Over the faded bag (TOOLTIP 100, bags.lua), under popups.
  strata = "TOOLTIP", level = 300,
  -- Reference units (bags.lua bw.k: 1500 x 800 is the smallest screen).
  headerTop = 14, headerWidth = 1420, headerHeight = 92, icon = 68,
  cardWidth = 700, cardHeight = 206, gapX = 20, gapY = 14, cardsTop = 120,
  cross = 1.75,          -- reference units per pad bar unit
  holdGlyph = 76, titleSize = 27, nameSize = 22, noteSize = 19,
  dim = 0.96, faded = 0.3,
  confirm = 0.7,         -- s the result shows before the screen closes
  giveUp = 3,            -- s, when a release never came
  noteTime = 3,
  escapeTime = 0.3,      -- s after closing that a B press still counts as used
  ids = {},              -- action slot -> what it holds (PA.Read)
  down = {},
  holdIds = { LT = true, RT = true, RB = true, LB = true },
  cards = {}, buttons = {},
  -- The D-pad over the cards, 1 2 / 3 4 / 0, wrapping. `sel` is the card under
  -- it, `side` the column left for the bottom one.
  sel = 1, side = 1,
  moves = {
    DL = { [0] = 3, 2, 1, 4, 3 },
    DR = { [0] = 4, 2, 1, 4, 3 },
    DU = { [0] = 3, 0, 0, 1, 2 },
    DD = { [0] = 1, 3, 4, 0, 0 },
  },
}
PA.M.padAssign = PA

function PA.Debug(text)
  if type(PA.U.Debug) == "function" then PA.U.Debug("pad assign: " .. tostring(text)) end
end

-- The controller is the input in use.
function PA.Wanted()
  return PA.bar.bound and PA.bar.active and true or false
end

function PA.Active()
  return PA.spec ~= nil
end

-- Slots ----------------------------------------------------------------------
--
-- A slot is a page (1-4 as bar.holds, 0 with nothing held) and an index of
-- bar.layout.

function PA.Action(page, index)
  return PA.bar.ViewSlot(page, index)
end

-- The page carries the main actions in place of that button's slot (setting
-- "Main actions page"): drawn greyed, assignable to nothing, its presses and
-- taps ignored. Never on the page of nothing held (there they are slots, or
-- not shown at all without the setting).
function PA.Taken(page, index)
  local bar = PA.bar
  return page > 0 and page == bar.BasicView()
    and bar.M.gamepadBinds.Moved(bar.layout[index].id) and true or false
end

-- Whether B and X are free on the open page: no slot, no main action. Only the
-- D-pad's page without the setting (B goes back, X takes the change back).
function PA.Plain(open)
  return open == 0 and PA.bar.BasicView() == 0
end

function PA.IndexOf(id)
  local layout = PA.bar.layout
  local n
  for n = 1, table.getn(layout) do
    if layout[n].id == id then return n end
  end
  return nil
end

function PA.Texture(action)
  local ok, path = PA.M.CallGlobal("GetActionTexture", action)
  if ok and type(path) == "string" and path ~= "" then return path end
  return nil
end

-- What slot `action` holds, or nil: { macro } or { name, rank }, read from the
-- slot's tooltip as the Spellbook does (spellbook.lua SB.RebuildBars).
function PA.Read(action)
  if not action then return nil end
  local known = PA.ids[action]
  if known ~= nil then return known or nil end
  PA.ids[action] = false
  local ok, has = PA.M.CallGlobal("HasAction", action)
  if not ok or not has then return nil end
  local id = { texture = PA.Texture(action) }
  local _, macro = PA.M.CallGlobal("GetActionText", action)
  if type(macro) == "string" and macro ~= "" then
    id.macro = macro
  else
    local tip = PA.M.spellbook and PA.M.spellbook.Scanner()
    if tip then
      pcall(tip.ClearLines, tip)
      pcall(tip.SetOwner, tip, PA.M.G("WorldFrame") or UIParent, "ANCHOR_NONE")
      if pcall(tip.SetAction, tip, action) then
        id.name = PA.Line(tip, "TextLeft1")
        id.rank = PA.Line(tip, "TextRight1")
      end
      pcall(tip.Hide, tip)
    end
  end
  PA.ids[action] = id
  return id
end

function PA.Line(tip, part)
  local line = PA.M.G(tip:GetName() .. part)
  if not line or not line:IsShown() then return nil end
  local text = line:GetText()
  if type(text) == "string" and text ~= "" then return text end
  return nil
end

function PA.Forget()
  PA.ids = {}
  PA.stale = true
end

-- Both are the same spell (an unread rank counts as the same), macro or item.
function PA.Same(a, b)
  if not a or not b then return false end
  if a.macro or b.macro then return a.macro == b.macro end
  if not a.name or not b.name then return false end
  if string.lower(a.name) ~= string.lower(b.name) then return false end
  return (a.rank or "") == "" or (b.rank or "") == "" or a.rank == b.rank
end

-- The slots holding `what`, in page order, as { page, index }.
function PA.Where(what)
  local list = {}
  if not what then return list end
  local page, n
  for page = 0, PA.bar.pages do
    for n = 1, table.getn(PA.bar.layout) do
      local action = PA.Action(page, n)
      if action and PA.Same(PA.Read(action), what) then
        table.insert(list, { page = page, index = n })
      end
    end
  end
  return list
end

-- What a picker spec is about: the item its link names, else the macro.
function PA.What(spec)
  if spec.what then return spec.what end
  if type(spec.link) ~= "string" then return nil end
  local _, _, item = string.find(spec.link, "|h%[(.-)%]|h")
  if item then return { name = item } end
  return { macro = spec.link }
end

-- A function that lifts `id` onto the cursor again (Undo), or nil when it is
-- no longer the player's.
function PA.Lifter(id)
  local M = PA.M
  local n, bag
  if id.macro then
    for n = 1, 36 do
      local ok, name = M.CallGlobal("GetMacroInfo", n)
      if ok and name == id.macro then
        return function() M.CallGlobal("PickupMacro", n) end
      end
    end
    return nil
  end
  if not id.name then return nil end
  local book = M.spellbook and M.spellbook.BookType() or "spell"
  local last, found = nil, 0
  for n = 1, 1024 do
    local ok, name, rank = M.CallGlobal("GetSpellName", n, book)
    if not ok or not name then break end
    if PA.Same(id, { name = name, rank = rank }) then last, found = n, found + 1 end
  end
  -- Its rank was not read and there are several: another one could come back.
  if found > 1 then return nil end
  if last then
    return function() M.CallGlobal("PickupSpell", last, book) end
  end
  local tag = "[" .. id.name .. "]"
  for bag = 0, 4 do
    for n = 1, M.ContainerSlotCount(bag) or 0 do
      local link = M.ContainerSlotLink(bag, n)
      if type(link) == "string" and string.find(link, tag, 1, true) then
        local fromBag, fromSlot = bag, n
        return function() M.PickupContainerSlot(fromBag, fromSlot) end
      end
    end
  end
  for n = 1, 19 do
    local ok, link = M.CallGlobal("GetInventoryItemLink", "player", n)
    if ok and type(link) == "string" and string.find(link, tag, 1, true) then
      local worn = n
      return function() M.CallGlobal("PickupInventoryItem", worn) end
    end
  end
  return nil
end

-- Drawing: one cross of slots, one shortcut --------------------------------------

function PA.Sized(tex, size)
  tex:SetWidth(size)
  tex:SetHeight(size)
end

-- The slots of `page` around the middle of `frame`, `c` frame units per pad
-- bar unit. `onTap(page, index)` nil: a picture that takes no finger.
function PA.Cross(frame, c, page, onTap)
  local bar = PA.bar
  local cross = { slots = {}, c = c, page = page }
  local base = frame:GetFrameLevel()
  cross.rims = CreateFrame("Frame", nil, frame)
  cross.rims:SetAllPoints(frame)
  cross.rims:SetFrameLevel(base + 3)
  cross.rims:EnableMouse(false)
  cross.tips = CreateFrame("Frame", nil, frame)
  cross.tips:SetAllPoints(frame)
  cross.tips:SetFrameLevel(base + 4)
  cross.tips:EnableMouse(false)
  local n
  for n = 1, table.getn(bar.layout) do
    local spec = bar.layout[n]
    local index = n
    local slot = CreateFrame("Button", nil, frame)
    slot:SetFrameLevel(base + 2)
    slot.spec = spec
    slot.uuiPadSkip = true
    PA.Sized(slot, spec.size * c)
    if onTap then
      slot:EnableMouse(true)
      pcall(slot.RegisterForClicks, slot, "LeftButtonUp")
      slot:SetScript("OnClick", function() onTap(cross.page, index) end)
    else
      slot:EnableMouse(false)
    end
    slot.empty = slot:CreateTexture(nil, "BACKGROUND")
    slot.empty:SetAllPoints(slot)
    if spec.round then
      slot.icon = { path = false,
        regions = bar.Strips(slot, slot, spec.size * bar.iconShare * c) }
    else
      local icon = slot:CreateTexture(nil, "ARTWORK")
      icon:SetPoint("TOPLEFT", slot, "TOPLEFT", 3 * c, -3 * c)
      icon:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -3 * c, 3 * c)
      icon.uuiCoord = { 0.08, 0.92, 0.08, 0.92 }
      slot.icon = { path = false, regions = { icon } }
    end
    slot.rim = cross.rims:CreateTexture(nil, "ARTWORK")
    slot.rim:SetPoint("CENTER", slot, "CENTER", 0, 0)
    slot.glyph = cross.tips:CreateTexture(nil, "OVERLAY")
    PA.Sized(slot.glyph, 32 * c)
    local corner = spec.round and spec.size * 0.43 or spec.size / 2 + 1
    slot.glyph:SetPoint("CENTER", slot, "CENTER", corner * c, corner * c)
    cross.slots[n] = slot
  end
  PA.Arrange(cross)
  return cross
end

-- The D-pad's four alone stand in the middle; a whole page, and the D-pad's
-- with A X Y B (main actions on a page), is centred on the bar's two ends.
-- Which slots show depends on the page and the setting, so both are the key.
function PA.Arrange(cross)
  local bar, c = PA.bar, cross.c
  local basic = bar.BasicView()
  local alone = cross.page == 0 and basic == 0
  local shift = alone and 75 or (bar.reach.left - bar.reach.right) / 2
  if cross.shift == shift and cross.shown == cross.page and cross.basic == basic then return end
  cross.shift, cross.shown, cross.basic = shift, cross.page, basic
  local n
  for n = 1, table.getn(cross.slots) do
    local slot = cross.slots[n]
    local shown = PA.Action(cross.page, n) ~= nil or PA.Taken(cross.page, n)
    slot:ClearAllPoints()
    slot:SetPoint("CENTER", cross.rims, "CENTER", (slot.spec.x + shift) * c, slot.spec.y * c)
    if shown then
      slot:Show()
      slot.rim:Show()
      slot.glyph:Show()
    else
      slot:Hide()
      slot.rim:Hide()
      slot.glyph:Hide()
    end
  end
end

-- Icons, the gold rim of every slot that holds `what` (or is `mark`), glyphs.
function PA.PaintCross(cross, what, mark)
  local bar = PA.bar
  PA.Arrange(cross)
  local family = bar.family or bar.GlyphStyle() or "xbox"
  local n
  for n = 1, table.getn(cross.slots) do
    local slot = cross.slots[n]
    local action = PA.Action(cross.page, n)
    local taken = not action and PA.Taken(cross.page, n)
    if taken ~= (slot.uuiTaken or false) then
      -- A main action: dim, and no mouse (nothing to assign there).
      slot.uuiTaken = taken
      slot:SetAlpha(taken and PA.faded or 1)
      slot.rim:SetAlpha(taken and PA.faded or 1)
      slot.glyph:SetAlpha(taken and 0.55 or 1)
    end
    if taken then
      bar.SetIcon(slot.icon, bar.TEXTURES .. bar.takenIcons[slot.spec.id])
      if slot.state ~= "border" then
        slot.state = "border"
        local size = slot.spec.size * cross.c
        PA.Sized(slot.rim, size)
        bar.SlotArt(slot.rim, (slot.spec.round and bar.slotArt.round or bar.slotArt.square).border)
      end
      PA.Family(slot, family)
    elseif action then
      bar.SetIcon(slot.icon, PA.Texture(action))
      local state = (mark == n or (what and PA.Same(PA.Read(action), what)))
        and "selected" or "border"
      if state ~= slot.state then
        slot.state = state
        local size = slot.spec.size * cross.c
        PA.Sized(slot.rim, state == "selected" and size * 80 / 64 or size)
        bar.SlotArt(slot.rim, (slot.spec.round and bar.slotArt.round or bar.slotArt.square)[state])
      end
      PA.Family(slot, family)
    end
  end
end

-- The slot's button glyph and empty art of the pad family drawn now.
function PA.Family(slot, family)
  if slot.family == family then return end
  local bar = PA.bar
  slot.family = family
  bar.Glyph(slot.glyph, slot.spec.id)
  if slot.spec.stick then
    bar.SlotArt(slot.empty, bar.blank)
  elseif slot.spec.round then
    bar.SlotArt(slot.empty, bar.emptyFace[family][slot.spec.id])
  else
    bar.SlotArt(slot.empty, bar.emptyDpad[slot.spec.id])
  end
end

-- A row of button glyphs with "+" between them, from its frame's left edge.
function PA.Combo(parent, size, fontSize)
  local frame = CreateFrame("Frame", nil, parent)
  frame:SetHeight(size)
  frame:SetWidth(1)
  frame:EnableMouse(false)
  frame:Hide()
  return { frame = frame, size = size, fontSize = fontSize, glyphs = {}, plus = {} }
end

-- Shows `ids`; returns the row's width.
function PA.SetCombo(combo, ids)
  local count = ids and table.getn(ids) or 0
  local size = combo.size
  local x = 0
  local n
  for n = 1, math.max(count, table.getn(combo.glyphs)) do
    local glyph, plus = combo.glyphs[n], combo.plus[n]
    if n <= count then
      if not glyph then
        glyph = combo.frame:CreateTexture(nil, "ARTWORK")
        PA.Sized(glyph, size)
        combo.glyphs[n] = glyph
        if n > 1 then
          plus = PA.M.bags.Text(combo.frame, combo.fontSize, PA.M.bags.light, "CENTER")
          plus:SetText("+")
          combo.plus[n] = plus
        end
      end
      if plus then
        plus:ClearAllPoints()
        plus:SetPoint("CENTER", combo.frame, "LEFT", x + size * 0.14, 0)
        plus:Show()
        x = x + size * 0.28
      end
      glyph:ClearAllPoints()
      glyph:SetPoint("LEFT", combo.frame, "LEFT", x, 0)
      PA.bar.Glyph(glyph, ids[n])
      glyph:Show()
      x = x + size
    else
      if glyph then glyph:Hide() end
      if plus then plus:Hide() end
    end
  end
  combo.frame:SetWidth(math.max(x, 1))
  if count > 0 then combo.frame:Show() else combo.frame:Hide() end
  return x
end

-- The buttons of a slot: what is held, then the slot's own.
function PA.Ids(page, index)
  local ids = {}
  local holds = PA.bar.holdGlyphs[page]
  local n
  for n = 1, holds and table.getn(holds) or 0 do table.insert(ids, holds[n]) end
  table.insert(ids, PA.bar.layout[index].id)
  return ids
end

-- The screen -------------------------------------------------------------------

-- A dark button with a pad glyph in front of its text.
function PA.KeyButton(parent, id, label, width, onClick)
  local bw = PA.M.bags
  local b = bw.Button(parent, width, 60, label, "ActionBar", onClick)
  local side = PA.bar.GlyphSide()
  PA.Sized(b.icon, side)
  -- The room bw.Button leaves before the text, then the text laid out again.
  b.iconSize = side / bw.k
  b.SetText(label)
  b.uuiPadSkip = true
  b.uuiId = id
  return b
end

function PA.Build()
  if PA.veil then return true end
  local bw = PA.M.bags
  if not bw then return false end
  if not bw.built then pcall(bw.Build) end
  local k = bw.k
  if not k then return false end
  PA.k = k
  local veil = CreateFrame("Button", "UnrealUIMobilePadAssign", UIParent)
  veil:SetFrameStrata(PA.strata)
  veil:SetFrameLevel(PA.level)
  veil:SetAllPoints(UIParent)
  veil:EnableMouse(true)
  veil.uuiPadSkip = true
  veil:Hide()
  local dark = veil:CreateTexture(nil, "BACKGROUND")
  dark:SetTexture("Interface\\Buttons\\WHITE8X8")
  dark:SetAllPoints(veil)
  dark:SetVertexColor(0, 0, 0, PA.dim)
  veil:SetScript("OnUpdate", function() PA.Guard(PA.Tick) end)
  PA.veil = veil

  local header = CreateFrame("Frame", nil, veil)
  header:SetFrameLevel(PA.level + 2)
  header:SetWidth(PA.headerWidth * k)
  header:SetHeight(PA.headerHeight * k)
  header:SetPoint("TOP", veil, "TOP", 0, -PA.headerTop * k)
  bw.Frame(header, bw.smallUnit)
  PA.face = bw.Texture(header, "BORDER", bw.art .. "ItemSlot", PA.icon)
  PA.face:SetPoint("LEFT", header, "LEFT", 16 * k, 0)
  PA.art = header:CreateTexture(nil, "ARTWORK")
  PA.art:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  PA.art:SetPoint("TOPLEFT", PA.face, "TOPLEFT", 4 * k, -4 * k)
  PA.art:SetPoint("BOTTOMRIGHT", PA.face, "BOTTOMRIGHT", -4 * k, 4 * k)
  PA.title = bw.Text(header, PA.titleSize, bw.gold)
  PA.name = bw.Text(header, PA.nameSize, bw.light)
  PA.result = PA.Combo(header, 60 * k, PA.titleSize)
  PA.result.frame:SetPoint("LEFT", PA.title, "RIGHT", 14 * k, 0)
  PA.cancel = PA.KeyButton(header, "B", PA.M.L("COMMON_CANCEL"), 210, function()
    if PA.open then PA.Guard(PA.Open, nil) else PA.Guard(PA.Stop) end
  end)
  PA.cancel:SetPoint("RIGHT", header, "RIGHT", -18 * k, 0)
  PA.back = PA.KeyButton(header, "X", PA.M.L("PAD_ASSIGN_UNDO"), 210,
    function() PA.Guard(PA.Undo) end)
  PA.back:SetPoint("RIGHT", PA.cancel, "LEFT", -14 * k, 0)
  -- Left of the buttons, right of the icon.
  PA.room = (PA.headerWidth - PA.icon - 210 * 2 - 100) * k

  local page
  for page = 0, PA.bar.pages do PA.cards[page] = PA.Card(page) end
  -- The A that opens the card under the D-pad, over its glow.
  PA.mark = CreateFrame("Frame", nil, veil)
  PA.mark:SetFrameLevel(PA.level + 12)
  PA.markTex = PA.mark:CreateTexture(nil, "OVERLAY")
  PA.Sized(PA.markTex, PA.bar.GlyphSide())
  PA.glow = PA.M.padGlow and PA.M.padGlow.NewPanel(veil, bw.smallUnit * k)
  return true
end

-- One page: its trigger glyphs at the top middle, between the two halves. The
-- D-pad's own four are the last row.
function PA.Card(page)
  local bw, k = PA.M.bags, PA.k
  local card = CreateFrame("Frame", nil, PA.veil)
  card:SetFrameLevel(PA.level + 2)
  card:SetWidth(PA.cardWidth * k)
  card:SetHeight(PA.cardHeight * k)
  local row = page == 0 and 2 or math.floor((page - 1) / 2)
  local side = page == 0 and 0 or (page == 1 or page == 3) and -1 or 1
  card:SetPoint("TOP", PA.veil, "TOP", side * (PA.cardWidth + PA.gapX) / 2 * k,
    -(PA.cardsTop + row * (PA.cardHeight + PA.gapY)) * k)
  bw.Frame(card, bw.smallUnit)
  card.cross = PA.Cross(card, PA.cross * k, page, function(p, index)
    PA.Guard(PA.Pick, p, index)
  end)
  card.note = bw.Text(card, PA.noteSize, bw.dim, "CENTER")
  if page == 0 then
    PA.LayNote(card)
  else
    card.hold = PA.Combo(card, PA.holdGlyph * k, 22)
    card.hold.frame:SetPoint("TOP", card, "TOP", 0, -4 * k)
    card.note:SetPoint("BOTTOM", card, "BOTTOM", 0, 16 * k)
  end
  return card
end

-- "Nothing held": left of the D-pad's four, or above the eight slots once the
-- main actions are on a page.
function PA.LayNote(card)
  local mode = PA.bar.BasicView() == 0
  if card.alone == mode then return end
  card.alone = mode
  local k = PA.k
  card.note:ClearAllPoints()
  if mode then
    card.note:SetPoint("LEFT", card, "LEFT", 28 * k, 0)
    PA.M.bags.FitText(card.note, PA.M.L("PAD_ASSIGN_ALONE"), 200 * k)
  else
    card.note:SetPoint("TOP", card, "TOP", 0, -6 * k)
    PA.M.bags.FitText(card.note, PA.M.L("PAD_ASSIGN_ALONE"), 400 * k)
  end
end

function PA.Guard(fn, a, b)
  local ok, why = pcall(fn, a, b)
  if not ok then PA.Debug(why) end
end

-- `key` in the header's first line, with the buttons of a slot after it.
function PA.Say(key, page, index)
  local bw, k = PA.M.bags, PA.k
  local width = PA.SetCombo(PA.result, index and PA.Ids(page, index) or nil)
  bw.FitText(PA.title, PA.M.L(key), PA.room - width - 20 * k)
  PA.sayAt = index and GetTime() or nil
end

function PA.Ask()
  PA.Say(not PA.open and "PAD_ASSIGN_PAGE"
    or PA.spec.clear and "PAD_ASSIGN_CLEAR_TITLE" or "PAD_ASSIGN_TITLE")
end

function PA.Paint()
  local page
  local mark = PA.done
  for page = 0, PA.bar.pages do
    local card = PA.cards[page]
    PA.PaintCross(card.cross, PA.what, mark and mark.page == page and mark.index or nil)
    if card.hold then PA.SetCombo(card.hold, PA.bar.holdGlyphs[page]) end
  end
  -- LT's page is the stance's own bar while in one (hudextra.lua).
  local extra = PA.M.hudExtra
  local stance = extra and extra.StanceBase() and true or false
  if stance ~= PA.stance then
    PA.stance = stance
    PA.M.bags.FitText(PA.cards[1].note, stance and PA.M.L("PAD_ASSIGN_STANCE") or "", 150 * PA.k)
  end
  local open = PA.open
  -- Whether the open page has a slot or a main action on B and X.
  local taken = open ~= nil and not PA.Plain(open)
  PA.cancel.SetText(PA.M.L(open and "PAD_ASSIGN_BACK"
    or PA.spec.clear and "MAILBOX_CLOSE" or "COMMON_CANCEL"))
  PA.bar.Glyph(PA.cancel.icon, taken and "LB" or "B")
  PA.bar.Glyph(PA.back.icon, "X")
  if not taken and PA.CanUndo() then PA.back:Show() else PA.back:Hide() end
end

-- Page of what is held now: 0 with nothing, nil with LB (never a slot's).
function PA.Held()
  local found = PA.bar.Modifiers()
  if PA.down.LB or string.find(found, "LB", 1, true) then return nil end
  local lt = PA.down.LT or string.find(found, "LT", 1, true)
  if lt and PA.down.RT then return 4 end
  if PA.down.RB then return 3 end
  if PA.down.RT then return 2 end
  if lt then return 1 end
  return 0
end

-- The page the slot buttons go to, held or opened, alone stays bright, in the
-- gold glow; before there is one, the glow and the A mark the D-pad's card.
function PA.PaintHold()
  local held = PA.done and PA.done.page or PA.Held()
  -- -1: none yet. nil: LB, never a slot's.
  local page = held
  if held == 0 and not PA.done then page = PA.open or -1 end
  local lit = page == -1 and PA.sel or page
  if page == PA.page and lit == PA.lit then return end
  PA.page, PA.lit = page, lit
  local n
  for n = 0, PA.bar.pages do
    PA.cards[n]:SetAlpha((page == -1 or page == n) and 1 or PA.faded)
  end
  if page == -1 then
    PA.markTex:ClearAllPoints()
    PA.markTex:SetPoint("CENTER", PA.cards[lit], "TOPLEFT", 34 * PA.k, -34 * PA.k)
    PA.bar.Glyph(PA.markTex, "A")
    PA.mark:Show()
  else
    PA.mark:Hide()
  end
  if not PA.glow then return end
  if lit then PA.glow:Attach(PA.cards[lit], 0) else PA.glow:Hide() end
end

-- Opens `page` to the slot buttons, or goes back to choosing (nil).
function PA.Open(page)
  if not PA.spec or PA.done then return end
  PA.open = page
  PA.Ask()
  PA.Paint()
  PA.PaintHold()
end

function PA.Move(id)
  local from = PA.sel
  local to = PA.moves[id][from]
  -- Up or down off the bottom card: back to the column it was left from.
  if from == 0 and (id == "DU" or id == "DD") and PA.side == 2 then to = to + 1 end
  if from > 0 then PA.side = (from == 2 or from == 4) and 2 or 1 end
  PA.sel = to
  PA.PaintHold()
end

-- Open and close ------------------------------------------------------------------

-- spec: as barpicker.lua BP.Start (texture, link, hide, onPick, onStop), and
-- name (the header's second line, else the link's), what ({ name, rank } or
-- { macro }, for the gold rims, else read from the link), clear (no subject:
-- empties the slots pressed).
function PA.Start(spec)
  if type(spec) ~= "table" or not PA.Build() then return false end
  if PA.spec then PA.Stop() end
  local bw, k = PA.M.bags, PA.k
  local windows = PA.M.windowPad
  PA.spec, PA.what = spec, not spec.clear and PA.What(spec) or nil
  PA.focus = windows and windows.focus or nil
  PA.returnTo = PA.MacroNode()
  PA.down, PA.done, PA.open, PA.leaving = {}, nil, nil, nil
  PA.page, PA.lit = false, false
  PA.Forget()
  PA.LayNote(PA.cards[0])
  PA.title:ClearAllPoints()
  PA.name:ClearAllPoints()
  if spec.clear then
    PA.face:Hide()
    PA.art:Hide()
    PA.name:SetText("")
    PA.title:SetPoint("LEFT", PA.face, "LEFT", 8 * k, 0)
  else
    PA.face:Show()
    PA.art:Show()
    PA.art:SetTexture(spec.texture)
    PA.title:SetPoint("TOPLEFT", PA.face, "TOPRIGHT", 16 * k, -3 * k)
    PA.name:SetPoint("BOTTOMLEFT", PA.face, "BOTTOMRIGHT", 16 * k, 3 * k)
    local name = spec.name
      or type(spec.link) == "string" and string.gsub(spec.link, "|H.-|h%[(.-)%]|h", "%1") or ""
    bw.FitText(PA.name, name, PA.room)
  end
  PA.Ask()
  PA.Paint()
  PA.PaintHold()
  PA.veil:Show()
  -- Its bindings (ctx.menu) and the glow under it at once.
  PA.bar.Turn(true)
  if windows then PA.Guard(windows.Update) end
  return true
end

function PA.Stop()
  local spec = PA.spec
  if not spec then return end
  PA.spec, PA.done, PA.leaving = nil, nil, nil
  PA.stoppedAt = GetTime()
  PA.veil:Hide()
  if PA.glow then PA.glow:Hide() end
  if spec.onStop then PA.Guard(spec.onStop) end
  -- The window behind goes on where it was.
  local windows = PA.M.windowPad
  if windows and PA.focus then windows.focus = PA.focus end
  PA.focus = nil
  PA.bar.Turn(true)
end

function PA.Tick()
  local spec = PA.spec
  if not spec then
    PA.veil:Hide()
    return
  end
  -- The window it came from closed: its item can no longer be placed.
  if spec.hide and not spec.hide:IsShown() then
    PA.Stop()
    return
  end
  local now = GetTime()
  if PA.leaving and now - PA.leaving >= PA.giveUp then
    PA.Stop()
    return
  end
  PA.PaintHold()
  if PA.stale then
    PA.stale = nil
    PA.Paint()
  end
  if PA.done then
    local since = now - PA.done.at
    if since >= PA.giveUp or (since >= PA.confirm and not next(PA.down) and PA.Held() == 0) then
      PA.Stop()
    end
  elseif PA.sayAt and now - PA.sayAt >= PA.noteTime then
    PA.Ask()
  end
end

-- Changes ------------------------------------------------------------------------

-- A slot's content as one text, "" when empty.
function PA.Key(id)
  if not id then return "" end
  return (id.macro and "m" or "a") .. tostring(id.macro or id.name) .. ":"
    .. tostring(id.rank) .. ":" .. tostring(id.texture)
end

function PA.Pick(page, index)
  local spec = PA.spec
  local action = PA.Action(page, index)
  if not spec or PA.done or not action then return end
  PA.ids[action] = nil
  local before = PA.Read(action)
  if spec.clear then
    if not before then return end
    PA.M.hudExtra.Clear(action)
  elseif PA.Same(before, PA.what) then
    -- Already there: nothing to change, the same answer.
    PA.Finish(page, index)
    return
  else
    spec.onPick(action)
  end
  PA.Forget()
  local after = PA.Key(PA.Read(action))
  if after == PA.Key(before) then
    PA.Say("PAD_ASSIGN_REFUSED", page, index)
    return
  end
  PA.undo = { action = action, page = page, index = index, before = before, after = after }
  if spec.clear then
    PA.Say("PAD_ASSIGN_CLEARED", page, index)
  else
    PA.Finish(page, index)
  end
end

function PA.Finish(page, index)
  PA.done = { page = page, index = index, at = GetTime() }
  PA.Say("PAD_ASSIGN_DONE", page, index)
  PA.Paint()
  PA.PaintHold()
end

-- The last change, while its slot still holds what it left there and what was
-- there before can be had again.
function PA.CanUndo()
  local undo = PA.undo
  if not undo or PA.done then return false end
  if PA.Key(PA.Read(undo.action)) ~= undo.after then return false end
  return not undo.before or PA.Lifter(undo.before) ~= nil
end

function PA.Undo()
  if not PA.CanUndo() then return end
  local M, undo = PA.M, PA.undo
  PA.undo = nil
  if undo.before then
    local lift = PA.Lifter(undo.before)
    M.CallGlobal("ClearCursor")
    lift()
    M.CallGlobal("PlaceAction", undo.action)
    M.CallGlobal("ClearCursor")
  else
    M.hudExtra.Clear(undo.action)
  end
  PA.Forget()
  PA.Say("PAD_ASSIGN_UNDONE", undo.page, undo.index)
end

-- Input --------------------------------------------------------------------------

-- Called by gamepadbar.lua for every press, before any window: all of them are
-- this screen's while it is open.
function PA.Handle(id, down)
  if not PA.spec then
    if id == "B" then return PA.JustLeft() end
    -- The Macro window is the client cursor's, not windowpad.lua's.
    local run = id == "Y" and down and PA.Subject(PA.MacroNode())
    if not run then return false end
    PA.down.Y = true
    PA.Guard(run)
    return true
  end
  PA.down[id] = down or nil
  if PA.leaving then
    if not down and id == "B" then PA.Guard(PA.Stop) end
    return true
  end
  if not down or PA.done then return true end
  if id == "LB" and PA.open then
    PA.Guard(PA.Open, nil)
  elseif not PA.holdIds[id] then
    PA.Guard(PA.Press, id)
  end
  return true
end

-- The client's Escape, its own reading of B: true when this screen used the
-- press (windowpad.lua WP.InnerClose), so the window behind stays open.
function PA.Escape()
  if not PA.spec then return PA.JustLeft() end
  if not PA.leaving and not PA.done and not PA.down.B then PA.Stop() end
  return true
end

function PA.JustLeft()
  return PA.stoppedAt ~= nil and GetTime() - PA.stoppedAt < PA.escapeTime
end

function PA.Press(id)
  local page = PA.Held()
  if not page then return end
  local index = PA.IndexOf(id)
  if page > 0 then
    -- A held page: its button, at once.
    if index then PA.Pick(page, index) end
    return
  end
  local open = PA.open
  if open and index and (PA.Action(open, index) or PA.Taken(open, index)) then
    -- A main action's button picks nothing (PA.Pick), and is no back or undo.
    PA.Pick(open, index)
  elseif id == "X" then
    PA.Undo()
  elseif id == "B" then
    -- Closing waits for the release: the same press is also the client's
    -- Escape (PA.Escape).
    if open then PA.Open(nil) else PA.leaving = GetTime() end
  elseif not open then
    if id == "A" then
      PA.Open(PA.sel)
    elseif PA.moves[id] then
      PA.Move(id)
    end
  end
end

-- What Y gives a shortcut to when `frame` has the pad focus in a window: a
-- function that opens the screen for it, or nil.
function PA.Subject(frame)
  if not frame or not PA.Wanted() then return nil end
  local M = PA.M
  local book, detail, worn, macros = M.spellbook, M.bags and M.bags.detail,
    M.characterItems, M.macro
  if book and book.shown then return book.PadSubject and book:PadSubject(frame) end
  if detail and detail.PadSubject then
    local run = detail.PadSubject(frame)
    if run then return run end
  end
  if worn and worn.PadSubject then
    local run = worn.PadSubject(frame)
    if run then return run end
  end
  return macros and macros.PadSubject and macros.PadSubject(frame) or nil
end

-- The element the client's cursor is on in the Macro window, or nil (the
-- window closed, or its name and icon popup or a question over it).
function PA.MacroNode()
  local macros, glow = PA.M.macro, PA.M.padGlow
  local root = macros and macros.page and macros.page.root
  if not root or not root:IsVisible() or not glow or not glow.node then return nil end
  local over = PA.M.G("UnrealUIMobileMacroPicker")
  if over and over:IsVisible() then return nil end
  local windows = PA.M.windowPad
  if windows and windows.Active() then return nil end
  return glow.node
end

-- The client's cursor starts over at the Macro window's first tab after this
-- screen: back on the macro it was on, once it is up again.
function PA.Return()
  local node, windows = PA.returnTo, PA.M.windowPad
  if not node or PA.JustLeft() or not windows.CursorOn() then return end
  PA.returnTo = nil
  if PA.M.padGlow.node ~= node and node:IsVisible() then windows.Point(node) end
end

-- The button on screen that Y stands for, or nil.
function PA.Button()
  local M = PA.M
  local book, detail, worn, macros = M.spellbook, M.bags and M.bags.detail,
    M.characterItems, M.macro
  if book and book.shown then return book.padShown and book.assignButton or nil end
  local list = PA.buttons
  list[1] = detail and detail.toBar or false
  list[2] = worn and worn.toBar or false
  list[3] = macros and macros.toBar or false
  local n
  for n = 1, 3 do
    if list[n] and list[n]:IsVisible() then return list[n] end
  end
  return nil
end

-- The client's cursor: no window to walk while the screen is up. Arguments and
-- returns passed through otherwise (vararg FrameXML).
function PA.HookWindows()
  local original = PA.U.G("GamepadCursor_GetWindows")
  if PA.hooked or type(original) ~= "function" then return end
  PA.hooked = true
  PA.U.SetG("GamepadCursor_GetWindows", function(...)
    if PA.spec then return "" end
    return original(...)
  end)
end
PA.HookWindows()

PA.U.RegisterEvent("ACTIONBAR_SLOT_CHANGED", PA.Forget)
PA.U.RegisterEvent("UPDATE_BONUS_ACTIONBAR", PA.Forget)

-- Default shortcut ----------------------------------------------------------
--
-- D-pad Up only, the rest is the player's: a mount, the Hearthstone until there
-- is one. Offered once per character, the first time the controller is used;
-- never over an action, and never again once the player changes the slot.
-- UnrealUIMobileDB.padUp: nil not offered, "hearth" waiting for a mount, "done".

PA.defaultWait = 5   -- s in the world before the action slots are trusted

function PA.Has(name)
  local ok, value = PA.M.CallGlobal(name)
  return ok and value and value ~= 0 and true or false
end

function PA.IsHearthArt(texture)
  return texture ~= nil
    and string.find(string.lower(texture), "inv_misc_rune_01", 1, true) ~= nil
end

-- Warlock and Paladin summon theirs; other classes' Ability_Mount art is not a
-- mount (a Hunter's Aspects). The faster one first.
function PA.MountSpell()
  local M = PA.M
  local ok, _, class = M.CallGlobal("UnitClass", "player")
  if not ok or (class ~= "WARLOCK" and class ~= "PALADIN") then return nil end
  local book = M.spellbook and M.spellbook.BookType() or "spell"
  local slow, fast, n
  for n = 1, 1024 do
    local okName, name = M.CallGlobal("GetSpellName", n, book)
    if not okName or not name then break end
    local _, art = M.CallGlobal("GetSpellTexture", n, book)
    art = type(art) == "string" and string.lower(art) or ""
    if string.find(art, "ability_mount_", 1, true) then
      fast = n
    elseif string.find(art, "spell_nature_swiftness", 1, true) then
      slow = n
    end
  end
  local spell = fast or slow
  if not spell then return nil end
  return function() M.CallGlobal("PickupSpell", spell, book) end
end

-- Functions that lift a mount and the Hearthstone onto the cursor, or nil.
function PA.DefaultLifts()
  local M = PA.M
  local mount, hearth, bag, slot
  for bag = 0, 4 do
    for slot = 1, M.ContainerSlotCount(bag) or 0 do
      local link = M.ContainerSlotLink(bag, slot)
      if link then
        local art = M.ContainerSlotInfo(bag, slot)
        local fromBag, fromSlot = bag, slot
        local lift = function() M.PickupContainerSlot(fromBag, fromSlot) end
        if string.find(link, "item:6948:", 1, true) then
          hearth = lift
        elseif art and string.find(string.lower(art), "ability_mount_", 1, true) then
          mount = lift
        end
      end
    end
  end
  return mount or PA.MountSpell(), hearth
end

function PA.Default()
  local M = PA.M
  if not PA.worldAt then return end
  -- GetTime() reads 0 in the loading events of a reload (knowledge.json /
  -- api.gettime_zero_at_entering_world): the wait starts here instead.
  if PA.worldAt <= 0 then
    PA.worldAt = GetTime()
    return
  end
  if GetTime() - PA.worldAt < PA.defaultWait then return end
  if not PA.Wanted() or PA.spec then return end
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  local state = UnrealUIMobileDB.padUp
  if state == "done" then
    M.UnregisterUpdate("padDefault")
    return
  end
  -- Waiting for a mount: only after the bags or spells changed.
  if state == "hearth" and not PA.defaultDirty then return end
  if M.CursorHasItem() or PA.Has("CursorHasSpell") then return end
  PA.defaultDirty = false
  local action = M.gamepadBinds.dpad.DU
  local ok, has = M.CallGlobal("HasAction", action)
  if not ok then return end
  has = has and has ~= 0
  if state == "hearth" then
    if not has or not PA.IsHearthArt(PA.Texture(action)) then
      UnrealUIMobileDB.padUp = "done"
      return
    end
  elseif has then
    UnrealUIMobileDB.padUp = "done"
    return
  end
  local mount, hearth = PA.DefaultLifts()
  local lift = mount or (not state and hearth)
  if not lift then return end
  M.CallGlobal("ClearCursor")
  lift()
  M.CallGlobal("PlaceAction", action)
  M.CallGlobal("ClearCursor")
  local art = PA.Texture(action)
  if art then UnrealUIMobileDB.padUp = PA.IsHearthArt(art) and "hearth" or "done" end
end

function PA.DefaultDirty()
  PA.defaultDirty = true
end

PA.U.RegisterEvent("PLAYER_ENTERING_WORLD", function()
  PA.worldAt = GetTime()
  PA.defaultDirty = true
end)
PA.U.RegisterEvent("BAG_UPDATE", PA.DefaultDirty)
PA.U.RegisterEvent("SPELLS_CHANGED", PA.DefaultDirty)
PA.M.RegisterUpdate("padDefault", 3, PA.Default)
