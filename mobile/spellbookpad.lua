-- unrealUI :: mobile/spellbookpad.lua
--
-- Mobile client: the Spellbook's lower right section while a controller is the
-- input in use (user request 2026-12-13). In place of the touch fan and its
-- page numbers: the selected spell's shortcut as button glyphs, the pad bar's
-- pages (none held, LT, RT, RB, LT + RT) and a picture of the chosen one, where
-- the spell's slot has a gold rim. Assign (or Y on any spell) opens the
-- press-the-shortcut screen, the other button opens it to clear shortcuts
-- (padassign.lua). Touch brings the fan back (spellbook.lua SB:DrawAssign).
-- LB / RB step the tabs, or the pages once a spell is chosen with A (or the
-- focus is in the section); their glyphs sit on the ends of that row.
--
-- Positions are the Spellbook's design units. Everything is a method or field
-- of SB, made the first time a controller opens the book.

if not UnrealUIMobile or not UnrealUIMobile.spellbook or not UnrealUIMobile.padAssign then return end

local M = UnrealUIMobile
local SB = M.spellbook
local PA = M.padAssign
local Client = M.questJournal.Client

SB.PAD = {
  pages = { 0, 1, 2, 3, 4 },
  chipTop = 82, chipHeight = 54, chipGap = 10, chipGlyph = 66,
  crossTop = 142, crossBottom = 4,
  width = 377, height = 100,   -- one page in pad bar units, glyphs included
  titleSize = 32, textSize = 25, shortcutGlyph = 66,
  shoulder = 66, shoulderRoom = 56,  -- LB / RB, and their room beside the chips
}

local function S(value)
  return value * (SB.s or 1)
end

local function Show(object, shown)
  if not object then return end
  if shown then Client.ShowObject(object) else Client.HideObject(object) end
end

local function Fit(label, text, size, limit, color)
  Client.SizeMobileJournalLabel(label, S(size))
  local width = Client.FitMobileJournalLabel(label, text, S(limit))
  Client.SetMapDrawerColor(label, Client.MOBILE_JOURNAL.COLOR[color])
  return width / (SB.s or 1)
end

-- Not on the Pet tab (autocast) or for a slot picked in Edit Mode.
function SB:PadMode()
  return PA.Wanted() and self.tab ~= "pet" and not self.pick
end

function SB:BuildPad()
  local pad = self.pad
  if pad and pad.s == self.s and pad.width == self.innerWidth and pad.height == self.assignHeight then
    return pad
  end
  -- Another screen size: made again for it.
  if pad then pad.root:Hide() end
  local bags = M.bags
  if not bags.built then pcall(bags.Build) end
  local spec = SB.PAD
  local root = CreateFrame("Frame", nil, self.assign)
  root:SetAllPoints(self.assign)
  root:SetFrameLevel(self.assign:GetFrameLevel() + 1)
  root:EnableMouse(false)
  pad = { root = root, s = self.s, width = self.innerWidth, height = self.assignHeight, chips = {} }
  pad.text = Client.AddMobileJournalLabel(root, "GameFontHighlight")
  pad.combos = { PA.Combo(root, S(spec.shortcutGlyph), 22), PA.Combo(root, S(spec.shortcutGlyph), 22) }

  local left = SB.SPEC.ASSIGN_X
  local count = table.getn(spec.pages)
  left = left + spec.shoulderRoom
  local width = (self.innerWidth - left * 2 - spec.chipGap * (count - 1)) / count
  local n
  for n = 1, count do
    local page = spec.pages[n]
    local chip = self:FacedButton("PadPage" .. page, root, "Tab_Normal", "padpage")
    chip.uuiSubject = page
    chip.uuiPadNoA = true -- the focus alone shows its page (SB:PadFollow)
    Client.PlaceMapDrawerObject(chip, "TOPLEFT", root, "TOPLEFT",
      S(left + (n - 1) * (width + spec.chipGap)), -S(spec.chipTop))
    Client.SetObjectSize(chip, S(width), S(spec.chipHeight))
    chip.combo = PA.Combo(chip, S(spec.chipGlyph), 20)
    chip.combo.frame:SetPoint("CENTER", chip, "CENTER", 0, 0)
    pad.chips[n] = chip
  end

  left = SB.SPEC.ASSIGN_X
  local area = CreateFrame("Frame", nil, root)
  area:SetPoint("TOPLEFT", root, "TOPLEFT", 0, -S(spec.crossTop))
  area:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, S(spec.crossBottom))
  area:EnableMouse(false)
  local room = self.assignHeight - spec.crossTop - spec.crossBottom
  local c = math.min(room / spec.height, (self.innerWidth - left * 2) / spec.width)
  pad.cross = PA.Cross(area, S(c), self.padPage or 1)
  self.pad = pad
  return pad
end

function SB:HidePad()
  if not self.padShown then return end
  self.padShown = false
  self.pad.root:Hide()
  Show(self.slotText, true)
  Show(self.hintText, true)
end

-- "Shortcut" and its buttons at the right end of the title line, the first two
-- when the spell is in more slots.
function SB:DrawPadShortcut(pad, places)
  local spec = SB.PAD
  local count = math.min(table.getn(places), 2)
  local x = self.innerWidth - SB.SPEC.ASSIGN_X
  local y = SB.SPEC.ASSIGN_TITLE_Y + 18
  local n
  for n = 2, 1, -1 do
    local combo = pad.combos[n]
    local place = n <= count and places[n] or nil
    local width = PA.SetCombo(combo, place and PA.Ids(place.page, place.index) or nil) / (self.s or 1)
    if place then
      x = x - width
      Client.PlaceMapDrawerObject(combo.frame, "LEFT", pad.root, "TOPLEFT", S(x), -S(y))
      x = x - 18
    end
  end
  Fit(pad.text, M.L(count > 0 and "PAD_BOOK_SHORTCUT" or "PAD_BOOK_NONE"), spec.textSize, 280, "muted")
  Client.PlaceMapDrawerObject(pad.text, "RIGHT", pad.root, "TOPLEFT", S(x), -S(y))
end

function SB:DrawPad(spell)
  local pad = self:BuildPad()
  local journal, spec = SB.SPEC, SB.PAD
  local what = spell and not spell.passive and { name = spell.name, rank = spell.rank } or nil
  local hidden = { self.pageText, self.slotText, self.hintText, self.arcPanel, self.editButton,
    self.brackets }
  local n
  for n = 1, 6 do Show(hidden[n], false) end
  for n = 1, SB.PAGES do Show(self.pageButtons[n], false) end
  self.bracketKey = nil
  self.padShown = true
  pad.root:Show()

  -- A newly chosen spell shows the page it is on.
  local places = PA.Where(what)
  local key = spell and spell.index or 0
  local first = places[1] and places[1].page .. ":" .. places[1].index or ""
  if key ~= self.padSpell or first ~= self.padFirst then
    self.padSpell, self.padFirst = key, first
    if places[1] then self.padPage = places[1].page end
  end
  local page = self.padPage or 1

  Fit(self.assignTitle, M.L("PAD_BOOK_TITLE"), spec.titleSize, self.innerWidth * 0.46, "heading")
  self:DrawPadShortcut(pad, places)
  for n = 1, table.getn(pad.chips) do
    local chip = pad.chips[n]
    local id = chip.uuiSubject
    Client.SetMobileJournalSlicesFamily(chip.slices, id == page and "Tab_Selected" or "Tab_Normal")
    Client.PlaceMobileJournalSlices(chip.slices, chip, S(spec.chipHeight))
    PA.SetCombo(chip.combo, id == 0 and { "DPAD" } or M.gamepadBar.holdGlyphs[id])
  end
  pad.cross.page = page
  PA.PaintCross(pad.cross, what)

  local gold = what and 1 or 0.55
  Client.PlaceMapDrawerObject(self.assignButton, "TOPLEFT", self.root, "TOPLEFT",
    S(self.actionX), -S(self.buttonsTop))
  Show(self.assignButton, true)
  Show(self.clearButton, true)
  Fit(self.assignButton.label, M.L("PAD_BOOK_ASSIGN"), journal.ACTION_SIZE, self.actionWidth - 110, "dark")
  Client.SetMapDrawerColor(self.assignButton.slices.L, { gold, gold, gold })
  Client.SetMapDrawerColor(self.assignButton.slices.M, { gold, gold, gold })
  Client.SetMapDrawerColor(self.assignButton.slices.R, { gold, gold, gold })
  Fit(self.clearButton.label, M.L("PAD_BOOK_CLEAR"), journal.ACTION_SIZE - 4, self.actionWidth - 50, "cream")
end

-- Presses of this section; true when the press was one (spellbook.lua SB:OnTap).
function SB:PadTap(action, subject)
  if not self.padShown then return false end
  if action == "padpage" then
    self.padPage = subject
    self.dirty = true
    self:Refresh()
  elseif action == "assign" then
    self:PadAssign(self.selected)
  elseif action == "clear" then
    PA.Start({ clear = true })
  else
    return false
  end
  return true
end

-- Whether LB / RB step the shortcut pages with the focus on `focus`: anywhere
-- in the section, or on the spell chosen with A. Elsewhere they step the tabs.
function SB:PadOnShortcuts(focus)
  if not self.padShown or not focus then return false end
  if M.dialogPad.Under(focus, self.pad.root) or M.dialogPad.Under(focus, self.assignButton)
      or M.dialogPad.Under(focus, self.clearButton) then
    return true
  end
  local spell = focus.uuiAction == "spell" and focus.uuiSubject
  return spell and not spell.passive and spell.index == self.padPicked or false
end

-- LB / RB from windowpad.lua; false leaves them to the tabs.
function SB:PadShoulder(focus, step)
  if not self.shown or not self:PadOnShortcuts(focus) then return false end
  local pages = SB.PAD.pages
  local count = table.getn(pages)
  local at = 1
  local n
  for n = 1, count do
    if pages[n] == (self.padPage or 1) then at = n end
  end
  at = at + step
  if at < 1 then at = count elseif at > count then at = 1 end
  self.padPage = pages[at]
  -- A focus on the chips goes with its page.
  local windows = M.windowPad
  if windows and focus and focus.uuiAction == "padpage" then
    self.padChip = self.pad.chips[at]
    windows.focus = self.padChip
  end
  self.dirty = true
  self:Refresh()
  return true
end

-- A page chip under the focus shows its page, without A (user request
-- 2026-12-14). Only as the focus arrives there, so LB / RB keep their page.
function SB:PadFollow(focus)
  local chip = focus and focus.uuiAction == "padpage" and focus or nil
  if chip == self.padChip then return end
  self.padChip = chip
  if chip then self:PadTap("padpage", chip.uuiSubject) end
end

-- The LB / RB glyphs, on a frame over the row's end buttons.
function SB:PlaceShoulders(first, last)
  local bar = M.gamepadBar
  local marks = self.shoulders
  if not marks then
    local frame = CreateFrame("Frame", nil, self.root)
    -- The pad glow's strata (padglow.lua): a lower one is drawn under it.
    frame:SetFrameStrata("TOOLTIP")
    frame:SetAllPoints(self.root)
    frame:EnableMouse(false)
    marks = { frame = frame, LB = frame:CreateTexture(nil, "OVERLAY"),
      RB = frame:CreateTexture(nil, "OVERLAY") }
    self.shoulders = marks
  end
  local tabs = not self.padShown or first ~= self.pad.chips[1]
  if marks.first ~= first or marks.last ~= last or marks.s ~= self.s then
    marks.first, marks.last, marks.s = first, last, self.s
    local size = S(SB.PAD.shoulder)
    -- Over the glow (its target's level + 6), under its A glyph (+ 8).
    marks.frame:SetFrameLevel(first:GetFrameLevel() + 7)
    marks.LB:SetWidth(size)
    marks.LB:SetHeight(size)
    marks.LB:ClearAllPoints()
    marks.RB:SetWidth(size)
    marks.RB:SetHeight(size)
    marks.RB:ClearAllPoints()
    -- On the end tabs' edges; beside the page chips, whose glyphs fill them.
    if tabs then
      marks.LB:SetPoint("CENTER", first, "LEFT", 0, 0)
      marks.RB:SetPoint("CENTER", last, "RIGHT", 0, 0)
    else
      marks.LB:SetPoint("RIGHT", first, "LEFT", 0, 0)
      marks.RB:SetPoint("LEFT", last, "RIGHT", 0, 0)
    end
  end
  if marks.family ~= bar.family then
    marks.family = bar.family
    bar.Glyph(marks.LB, "LB")
    bar.Glyph(marks.RB, "RB")
  end
  marks.frame:Show()
end

function SB:HideShoulders()
  if self.shoulders then self.shoulders.frame:Hide() end
end

-- Each pad update (windowpad.lua), with the focused element.
function SB:DrawShoulders(focus)
  self:PadFollow(focus)
  if not self.shown or not focus or not M.dialogPad.Under(focus, self.root) then
    self:HideShoulders()
    return
  end
  if self:PadOnShortcuts(focus) then
    local chips = self.pad.chips
    self:PlaceShoulders(chips[1], chips[table.getn(chips)])
    return
  end
  -- The tabs in use are the first buttons of the pool (SB:DrawTabs).
  local tabs = self.tabButtons
  local last
  local n = 1
  while tabs[n] and tabs[n]:IsShown() do
    last = tabs[n]
    n = n + 1
  end
  if not last or last == tabs[1] then
    self:HideShoulders()
    return
  end
  self:PlaceShoulders(tabs[1], last)
end

function SB:PadAssign(spell)
  if not spell or spell.passive or spell.book == SB.PetBook() then return end
  self.selected = spell
  self.dirty = true
  local name = spell.name
  if spell.rank and spell.rank ~= "" then name = name .. "  " .. spell.rank end
  PA.Start({
    texture = spell.icon, name = name, what = { name = spell.name, rank = spell.rank },
    onPick = function(action)
      M.CallGlobal("ClearCursor")
      M.CallGlobal("PickupSpell", spell.index, SB.BookType())
      M.CallGlobal("PlaceAction", action)
      M.CallGlobal("ClearCursor")
      SB.assigns = SB.assigns + 1
    end,
  })
end

-- Y: the spell in focus, else the selected one (padassign.lua PA.Subject).
function SB:PadSubject(frame)
  local spell = frame.uuiAction == "spell" and frame.uuiSubject or self.selected
  if not self.padShown or not spell or spell.passive then return nil end
  return function() SB:PadAssign(spell) end
end
