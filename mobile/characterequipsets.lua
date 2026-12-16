-- unrealUI :: mobile/characterequipsets.lua
--
-- Mobile client: the desktop Equipment Manager in the Character window (user
-- request 2026-12-16). A "Gear Sets" header button beside Transmogrify puts
-- this panel in Quick View's place, the paper doll staying beside it.
--   Sets:   one tile per set and "New Set"; a tap selects (again: deselects),
--           a double tap equips, with Equip, Save, Edit set and Delete under.
--   Slot:   every gear slot carries the desktop's arrow; a tap on the slot or
--           its arrow lists, in the panel, what the desktop flyout does
--           (modules/characterflyout.lua): ignore the slot while a set is
--           selected or being made, place in bags, and the carried items that
--           fit, a tapped one with its tooltip and comparison before "Equip".
--           Ignored slots wear the desktop's mark.
--   Editor: name, Okay / Cancel on top (the phone keyboard covers the lower
--           half) and the finger-scrolled icon grid.
--
-- The store and the swap are the desktop's (modules/equipmentsets.lua), its
-- strings too (EQUIPSET_*); only the strings of this screen alone are mobile
-- ones. The name box is a scriptless EditBox, polled (widgets.editbox_focus_crash).
--
-- Not yet verified on mobile: the whole screen in game.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile or not UnrealUI then return end

local GS = {
  M = UnrealUIMobile,
  U = UnrealUI,
  CH = UnrealUIMobile.character,
  -- Design units (Client.MOBILE_JOURNAL: 941-high screen).
  SPEC = {
    -- Header button, left of Transmogrify (or in its place).
    HEAD_WIDTH = 280, HEAD_HEIGHT = 68, HEAD_SIZE = 30, HEAD_GAP = 16, CREST_ROOM = 58,
    PAD = 20, TITLE_Y = 46, TITLE_SIZE = 40, RULE_Y = 82, RULE = 24,
    -- Tiles: two columns under the rule.
    TILES_TOP = 106, TILE_PITCH = 76, TILE_GAP = 8, COLUMN_GAP = 10,
    TILE_ICON = 48, TILE_ICON_X = 10, TILE_TEXT_X = 68, TILE_SIZE = 24, TILE_CHECK = 26,
    INFO_HEIGHT = 66, INFO_SIZE = 22,
    BUTTON_HEIGHT = 62, BUTTON_GAP = 10, BUTTON_SIZE = 27, BOTTOM = 24,
    -- Editor.
    FIELD_TOP = 94, FIELD_HEIGHT = 64, FIELD_PAD = 18, FIELD_SIZE = 28,
    PICK_TOP = 170, ICONS_TOP = 248, ICON = 76, ICON_PITCH = 94, MARK = 9,
    BAR_WIDTH = 14,
    -- Slot view rows.
    ROW_HEIGHT = 84, ROW_PITCH = 92, ROW_ICON = 60, ROW_ICON_X = 14, ROW_TEXT_X = 88, ROW_SIZE = 25,
    -- Slot arrow, as shares of the slot's side; MARK_SHARE: the ignored mark.
    ARROW_SHORT = 0.36, ARROW_LONG = 0.78, ARROW_TUCK = 0.45, MARK_SHARE = 0.92,
  },
  DOUBLE = 0.45, -- seconds between the two taps of a double tap
  SPECIAL_ART = { intoBags = "intoBags", ignore = "ignoreSlot", unignore = "unignore" },
  WHOLE = { 0, 1, 0, 1 },
}
if not GS.CH then return end
GS.M.gearSets = GS
GS.CH.gearSets = GS

GS.TILES = 11 -- ES.MAX_SETS and the New Set tile

function GS.Sets()
  return GS.U.EquipmentSets
end

function GS.Bags()
  local bw = GS.M.bags
  if not bw then return nil end
  if not bw.built and not pcall(bw.Build) then return nil end
  return bw.k and bw or nil
end

function GS.Say(text)
  local frame = GS.M.G("UIErrorsFrame")
  if frame then pcall(frame.AddMessage, frame, text, 1, 0.82, 0, 1) end
  GS.M.Print(text)
end

function GS.Color(name)
  return GS.CH.Client.MOBILE_JOURNAL.COLOR[name]
end

-- State ---------------------------------------------------------------------------

function GS.Visible()
  local CH = GS.CH
  return GS.open and GS.built and CH.page == "character" and CH.Mine() and true or false
end

-- Whether a tap on a gear slot leaves it out of the set.
function GS.Ignoring()
  return GS.Visible() and (GS.selected ~= nil or GS.editing ~= nil)
end

function GS.Unfocus()
  if GS.edit then pcall(GS.edit.ClearFocus, GS.edit) end
end

function GS.Art()
  return GS.U.media.modernWow.equipmentManager
end

-- The arrows and ignored marks on the paper doll's slots.
function GS.PaintSlots()
  local CH, spec, ES = GS.CH, GS.SPEC, GS.Sets()
  if not ES then return end
  local slots = CH.slots or {}
  local shown, ignoring = GS.Visible(), GS.Ignoring()
  local art = GS.Art()
  local grow = CH.dollGrow or 1
  local side, gap = CH.SPEC.SLOT * grow, CH.SPEC.SLOT_GAP * grow
  local short, long = side * spec.ARROW_SHORT, side * spec.ARROW_LONG
  local n
  for n = 1, table.getn(slots) do
    local slot = slots[n]
    if slot then
      local data = slot.uuiData
      local managed = data and ES.IS_SLOT[data.id] and true or false
      local mark, arrow = slot.uuiGearMark, slot.uuiGearArrow
      if mark then
        local marked = ignoring and managed and ES.IsIgnored(data.id)
        if marked then
          local size = side * spec.MARK_SHARE
          CH.At(mark, (side - size) / 2, (side - size) / 2, size, size, slot)
        end
        CH.Show(mark, marked)
      end
      if arrow then
        CH.Show(arrow, shown and managed)
        if shown and managed then
          local cells, open = art.popout, GS.slot == slot
          if slot.uuiColumn == "weapons" then
            CH.At(arrow, (side - long) / 2, side - short * spec.ARROW_TUCK, long, short, slot)
            CH.SetTexture(arrow.art, art.texture.popout,
              open and cells.vertical.openNormal or cells.vertical.normal)
          else
            CH.At(arrow, side + gap - short, (side - long) / 2, short, long, slot)
            CH.SetTexture(arrow.art, art.texture.popoutSide,
              open and cells.horizontal.openNormal or cells.horizontal.normal)
          end
          CH.Cover(arrow.art, arrow)
        end
      end
    end
  end
end

function GS.HideTip()
  if GS.tip then
    pcall(GS.tip.Hide, GS.tip)
    GS.tip = nil
  end
  if GS.comparing then
    GS.comparing = nil
    GS.M.compare.panel.Hide()
  end
end

function GS.DropSlot()
  if not GS.slot then return end
  GS.slot, GS.slotId, GS.pick, GS.listKey = nil, nil, nil, nil
  GS.HideTip()
  GS.CH:SelectSlot(nil)
end

function GS.Leave()
  if not GS.open then return end
  GS.DropSlot()
  GS.kept = GS.selected
  GS.open, GS.selected, GS.editing = false, nil, nil
  GS.Unfocus()
  GS.PaintSlots()
  local ES = GS.Sets()
  if ES then ES.ClearIgnored() end
end

-- Build ---------------------------------------------------------------------------

function GS.Faced(name, parent, family, action)
  local button = GS.CH:FacedButton(name, parent, family, action)
  return button
end

function GS.LayFaced(button, owner, x, y, width, height)
  local CH = GS.CH
  CH.At(button, x, y, width, height, owner)
  CH.Client.PlaceMobileJournalSlices(button.slices, button, CH.S(height))
  CH.Pin(button.label, "CENTER", button, "CENTER", 0, 0)
  button.uuiWidth, button.uuiHeight = width, height
end

function GS.DrawFaced(button, family, text, off, color)
  local CH = GS.CH
  local Client = CH.Client
  if off then family = "Button_Dark" end
  if Client.SetMobileJournalSlicesFamily(button.slices, family) then
    Client.PlaceMobileJournalSlices(button.slices, button, CH.S(button.uuiHeight))
  end
  button.uuiOff = off
  color = off and GS.Color("muted") or color
    or GS.Color(family == "Button_Gold" and "dark" or "cream")
  CH.Fit(button.label, text, GS.SPEC.BUTTON_SIZE, button.uuiWidth - 24, color)
end

function GS.BuildTile(n)
  local CH = GS.CH
  local tile = GS.Faced("GearTile" .. n, GS.browse, "Row_Normal", "gearTile")
  if not tile then error("gear set tile") end
  tile.uuiSubject = n
  tile.icon = CH.Texture(tile, "ARTWORK")
  tile.check = CH.Client.AddMobileJournalArt(tile, "OVERLAY", "Status_Green_Check")
  return tile
end

function GS.CreateIconRow(_, n, body)
  local row = CreateFrame("Frame", nil, body)
  row.buttons = {}
  local column
  for column = 1, GS.columns do
    local button = GS.CH.Button("GearIcon" .. n .. "x" .. column, row)
    button.uuiAction = "gearIcon"
    button.icon = GS.CH.Texture(button, "ARTWORK")
    row.buttons[column] = button
  end
  return row
end

function GS.MarkIcon(button)
  local macro = GS.M.macro
  if macro and macro.Mark then
    macro.Mark(button, button, button.uuiSubject ~= nil and button.uuiSubject == GS.icon)
  end
end

function GS.DrawIconRow(row, item)
  local CH, spec = GS.CH, GS.SPEC
  CH.At(row, 0, item.top, GS.columns * spec.ICON_PITCH, spec.ICON_PITCH, GS.icons.body)
  local column
  for column = 1, GS.columns do
    local button = row.buttons[column]
    local name = GS.iconList[item.first + column - 1]
    button.uuiSubject = name
    if name then
      CH.At(button, spec.MARK + (column - 1) * spec.ICON_PITCH, spec.MARK, spec.ICON, spec.ICON, row)
      CH.Cover(button.icon, button)
      CH.Client.SetMobileJournalIcon(button.icon, GS.Sets().IconPath(name))
      button:Show()
    else
      button:Hide()
    end
    GS.MarkIcon(button)
  end
end

-- A row mostly out of view takes no tap from the buttons above it.
function GS.GuardIcons()
  local list = GS.icons
  local n, row, column
  for n, row in pairs(list.used) do
    local item = list.items[n]
    local centre = item.top + item.height / 2
    local inside = centre >= list.offset and centre <= list.offset + list.view
    for column = 1, GS.columns do row.buttons[column]:EnableMouse(inside) end
  end
end

function GS.DrawIconBar()
  local list, spec = GS.icons, GS.SPEC
  if not GS.width then return end
  GS.GuardIcons()
  GS.bar:Draw("TOPLEFT", GS.width - spec.PAD - spec.BAR_WIDTH / 2, spec.ICONS_TOP,
    list.view, list.offset, list.max, list.view, list.content)
end

function GS.CreateSlotRow(_, n, body)
  local row = GS.Faced("GearSlotRow" .. n, body, "Row_Normal", "gearRow")
  if not row then return nil end
  row.icon = GS.CH.Texture(row, "ARTWORK")
  return row
end

function GS.EntryKey(entry)
  return entry.special or (entry.bag .. ":" .. entry.slot .. ":" .. entry.link)
end

function GS.EntryText(entry)
  if entry.special then
    return GS.U.L("EQUIPFLYOUT_" .. string.upper(entry.special)), GS.Color("cream")
  end
  local _, _, name = string.find(entry.link, "%[(.-)%]")
  local _, _, id = string.find(entry.link, "item:(%d+)")
  local ok, _, _, quality = pcall(GetItemInfo, tonumber(id))
  local color = ok and GS.CH.QualityColor(tonumber(quality)) or GS.Color("cream")
  return name or "", color
end

function GS.DrawSlotRow(row, item, _, body)
  local CH, spec = GS.CH, GS.SPEC
  local entry = item.entry
  local Client = CH.Client
  row.uuiSubject = entry
  GS.LayFaced(row, body, 0, item.top, GS.rowWidth, spec.ROW_HEIGHT)
  local selected = GS.pick ~= nil and GS.EntryKey(entry) == GS.EntryKey(GS.pick)
  Client.SetMobileJournalSlicesFamily(row.slices, selected and "Row_Selected" or "Row_Normal")
  Client.PlaceMobileJournalSlices(row.slices, row, CH.S(spec.ROW_HEIGHT))
  CH.At(row.icon, spec.ROW_ICON_X, (spec.ROW_HEIGHT - spec.ROW_ICON) / 2, spec.ROW_ICON, spec.ROW_ICON, row)
  if entry.special then
    CH.SetTexture(row.icon, GS.Art().texture[GS.SPECIAL_ART[entry.special]], GS.WHOLE)
  else
    local texture = GS.M.ContainerSlotInfo(entry.bag, entry.slot)
    -- Past CH.SetTexture: a pooled row's next special art must be set again.
    row.icon.uuiKey = nil
    Client.SetMobileJournalIcon(row.icon, texture or GS.Sets().IconPath(nil))
  end
  CH.Show(row.icon, true)
  local text, color = GS.EntryText(entry)
  CH.Pin(row.label, "LEFT", row, "LEFT", spec.ROW_TEXT_X, 0)
  CH.Fit(row.label, text, spec.ROW_SIZE, GS.rowWidth - spec.ROW_TEXT_X - 16, color)
end

function GS.DrawRowBar()
  local list, spec = GS.rows, GS.SPEC
  if not GS.width then return end
  GS.rowBar:Draw("TOPLEFT", GS.width - spec.PAD - spec.BAR_WIDTH / 2, spec.TILES_TOP,
    list.view, list.offset, list.max, list.view, list.content)
end

function GS:Build(CH, content)
  local Client = CH.Client
  local ES = GS.Sets()
  if not ES or not GS.M.scroll then return false end

  local button = GS.Faced("GearSets", CH.root, "Button_Dark", "gearSets")
  if not button then return false end
  button.uuiHeight = GS.SPEC.HEAD_HEIGHT
  Client.HideObject(button)
  GS.button = button

  local panel = Client.CreateMobileJournalPanel(CH.NAME .. "GearSetsPanel", content, 1)
  if not panel then return false end
  Client.HideObject(panel)
  GS.panel = panel
  GS.frame = Client.BuildMobileJournalFrame(panel, "BORDER", "Content_Tile")

  local browse = Client.CreateMobileJournalPanel(CH.NAME .. "GearSetsList", panel, 1)
  if not browse then return false end
  GS.browse = browse
  GS.title = CH.Label(browse, "GameFontNormalLarge")
  GS.rule = CH.Texture(browse, "ARTWORK", CH.ART.divider)
  GS.info = CH.Label(browse)
  GS.hint = CH.Label(browse)
  GS.tiles = {}
  local n
  for n = 1, GS.TILES do GS.tiles[n] = GS.BuildTile(n) end
  GS.equip = GS.Faced("GearEquip", browse, "Button_Gold", "gearEquip")
  GS.save = GS.Faced("GearSave", browse, "Button_Dark", "gearSave")
  GS.rename = GS.Faced("GearEdit", browse, "Button_Dark", "gearEdit")
  GS.delete = GS.Faced("GearDelete", browse, "Button_Dark", "gearDelete")
  if not (GS.equip and GS.save and GS.rename and GS.delete) then return false end

  local editor = Client.CreateMobileJournalPanel(CH.NAME .. "GearSetsEditor", panel, 1)
  if not editor then return false end
  Client.HideObject(editor)
  GS.editor = editor
  -- The controller's B (windowpad.lua).
  editor.uuiPadModal = function() GS.CancelEditor() end
  GS.editTitle = CH.Label(editor, "GameFontNormalLarge")
  GS.field = Client.CreateMobileJournalPanel(CH.NAME .. "GearSetsField", editor, 1)
  if not GS.field then return false end
  GS.fieldSlices = Client.BuildMobileJournalSlices(GS.field, "BORDER", "Field")
  local ok, edit = pcall(CreateFrame, "EditBox", CH.NAME .. "GearSetsName", GS.field)
  if not ok or not edit then return false end
  pcall(edit.SetAutoFocus, edit, false)
  pcall(edit.SetMaxLetters, edit, ES.MAX_NAME)
  pcall(edit.ClearFocus, edit)
  edit.uuiPadArt = GS.field
  GS.edit = edit
  GS.placeholder = CH.Label(GS.field)
  GS.okay = GS.Faced("GearOkay", editor, "Button_Gold", "gearOkay")
  GS.cancel = GS.Faced("GearCancel", editor, "Button_Dark", "gearCancel")
  if not (GS.okay and GS.cancel) then return false end
  GS.icons = GS.M.scroll.NewList({
    owner = editor,
    scale = function() return CH.S(1) end,
    create = GS.CreateIconRow,
    draw = GS.DrawIconRow,
    moved = function() GS.DrawIconBar() end,
  })
  GS.bar = GS.M.scroll.NewBar({
    owner = editor,
    scale = function() return CH.S(1) end,
    width = GS.SPEC.BAR_WIDTH,
    glide = function(distance) GS.icons:Glide(distance) end,
    step = GS.SPEC.ICON_PITCH * 2,
  })

  local flyout = Client.CreateMobileJournalPanel(CH.NAME .. "GearSetsSlot", panel, 1)
  if not flyout then return false end
  Client.HideObject(flyout)
  GS.flyout = flyout
  -- The controller's B (windowpad.lua).
  flyout.uuiPadModal = function()
    GS.DropSlot()
    GS.Redraw()
  end
  GS.slotTitle = CH.Label(flyout, "GameFontNormalLarge")
  GS.slotRule = CH.Texture(flyout, "ARTWORK", CH.ART.divider)
  GS.slotEmpty = CH.Label(flyout)
  GS.slotEquip = GS.Faced("GearSlotEquip", flyout, "Button_Gold", "gearSlotEquip")
  GS.slotBack = GS.Faced("GearSlotBack", flyout, "Button_Dark", "gearSlotBack")
  if not (GS.slotEquip and GS.slotBack) then return false end
  GS.rows = GS.M.scroll.NewList({
    owner = flyout,
    scale = function() return CH.S(1) end,
    create = GS.CreateSlotRow,
    draw = GS.DrawSlotRow,
    moved = function() GS.DrawRowBar() end,
  })
  GS.rowBar = GS.M.scroll.NewBar({
    owner = flyout,
    scale = function() return CH.S(1) end,
    width = GS.SPEC.BAR_WIDTH,
    glide = function(distance) GS.rows:Glide(distance) end,
    step = GS.SPEC.ROW_PITCH * 2,
  })

  local slots = CH.slots or {}
  for n = 1, table.getn(slots) do
    local slot = slots[n]
    if slot and slot.uuiSubject ~= "AmmoSlot" then
      slot.uuiGearMark = CH.Texture(slot, "OVERLAY", GS.Art().texture.ignoredMark)
      Client.HideObject(slot.uuiGearMark)
      local arrow = CH.Button("GearArrow" .. n, CH.doll)
      if arrow then
        arrow.uuiAction, arrow.uuiSubject = "gearArrow", slot
        -- The controller's A on the slot itself opens the same list.
        arrow.uuiPadSkip = true
        arrow.art = CH.Texture(arrow, "ARTWORK")
        Client.RaiseMobileJournalObject(arrow, CH.doll, 5)
        Client.HideObject(arrow)
        slot.uuiGearArrow = arrow
      end
    end
  end

  ES.OnChange(function() CH.dirty = true end)
  GS.built = true
  return true
end

-- Layout --------------------------------------------------------------------------

-- In Quick View's place (character.lua CH:LayoutQuick).
function GS:Layout(CH, x0, width, height)
  local spec, Client = GS.SPEC, CH.Client
  local panel = GS.panel
  height = math.max(CH.SPEC.QUICK_HEIGHT, height - CH.SPEC.QUICK_TOP * 2)
  GS.width, GS.height = width, height
  CH.At(panel, x0, CH.SPEC.QUICK_TOP, width, height, CH.content)
  Client.LayMobileJournalFrame(GS.frame, panel, CH.S(Client.MOBILE_JOURNAL.FRAME_UNIT))

  local browse = GS.browse
  CH.At(browse, 0, 0, width, height, panel)
  CH.Pin(GS.title, "CENTER", browse, "TOPLEFT", width / 2, -spec.TITLE_Y)
  CH.At(GS.rule, spec.PAD, spec.RULE_Y, width - spec.PAD * 2, spec.RULE, browse)
  local buttonsTop = height - spec.BOTTOM - spec.BUTTON_HEIGHT * 2 - spec.BUTTON_GAP
  local infoTop = buttonsTop - spec.INFO_HEIGHT
  local rows = math.ceil(GS.TILES / 2)
  local pitch = math.min(spec.TILE_PITCH, (infoTop - spec.TILES_TOP) / rows)
  local tileWidth = (width - spec.PAD * 2 - spec.COLUMN_GAP) / 2
  local tileHeight = pitch - spec.TILE_GAP
  GS.tileWidth = tileWidth
  local icon = math.min(spec.TILE_ICON, tileHeight - 10)
  local n
  for n = 1, GS.TILES do
    local tile = GS.tiles[n]
    local row = math.floor((n - 1) / 2)
    local column = n - 1 - row * 2
    GS.LayFaced(tile, browse, spec.PAD + column * (tileWidth + spec.COLUMN_GAP),
      spec.TILES_TOP + row * pitch, tileWidth, tileHeight)
    CH.At(tile.icon, spec.TILE_ICON_X, (tileHeight - icon) / 2, icon, icon, tile)
    CH.At(tile.check, tileWidth - spec.TILE_CHECK - 4, 2, spec.TILE_CHECK, spec.TILE_CHECK, tile)
  end
  CH.Pin(GS.info, "CENTER", browse, "TOPLEFT", width / 2, -(infoTop + 18))
  CH.Pin(GS.hint, "CENTER", browse, "TOPLEFT", width / 2, -(infoTop + 46))
  local half = (width - spec.PAD * 2 - spec.BUTTON_GAP) / 2
  local right = spec.PAD + half + spec.BUTTON_GAP
  local second = buttonsTop + spec.BUTTON_HEIGHT + spec.BUTTON_GAP
  GS.LayFaced(GS.equip, browse, spec.PAD, buttonsTop, half, spec.BUTTON_HEIGHT)
  GS.LayFaced(GS.save, browse, right, buttonsTop, half, spec.BUTTON_HEIGHT)
  GS.LayFaced(GS.rename, browse, spec.PAD, second, half, spec.BUTTON_HEIGHT)
  GS.LayFaced(GS.delete, browse, right, second, half, spec.BUTTON_HEIGHT)

  local flyout = GS.flyout
  CH.At(flyout, 0, 0, width, height, panel)
  CH.Pin(GS.slotTitle, "CENTER", flyout, "TOPLEFT", width / 2, -spec.TITLE_Y)
  CH.At(GS.slotRule, spec.PAD, spec.RULE_Y, width - spec.PAD * 2, spec.RULE, flyout)
  local foot = height - spec.BOTTOM - spec.BUTTON_HEIGHT
  GS.LayFaced(GS.slotEquip, flyout, spec.PAD, foot, half, spec.BUTTON_HEIGHT)
  GS.LayFaced(GS.slotBack, flyout, right, foot, half, spec.BUTTON_HEIGHT)
  CH.Pin(GS.slotEmpty, "CENTER", flyout, "TOPLEFT", width / 2, -(foot - 34))
  GS.rowWidth = width - spec.PAD * 2 - spec.BAR_WIDTH - 10
  GS.rows:Lay(spec.PAD, spec.TILES_TOP, GS.rowWidth, foot - 64 - spec.TILES_TOP, flyout)
  GS.listKey = nil

  local editor = GS.editor
  CH.At(editor, 0, 0, width, height, panel)
  CH.Pin(GS.editTitle, "CENTER", editor, "TOPLEFT", width / 2, -spec.TITLE_Y)
  local fieldWidth = width - spec.PAD * 2
  CH.At(GS.field, spec.PAD, spec.FIELD_TOP, fieldWidth, spec.FIELD_HEIGHT, editor)
  Client.PlaceMobileJournalSlices(GS.fieldSlices, GS.field, CH.S(spec.FIELD_HEIGHT))
  -- A single line is drawn at the top of its own height.
  local top = (spec.FIELD_HEIGHT - spec.FIELD_SIZE) / 2
  CH.At(GS.edit, spec.FIELD_PAD, top, fieldWidth - spec.FIELD_PAD * 2,
    spec.FIELD_HEIGHT - top, GS.field)
  local bw = GS.Bags()
  if bw then bw.EditFont(GS.edit, math.floor(CH.S(spec.FIELD_SIZE) + 0.5)) end
  CH.Pin(GS.placeholder, "LEFT", GS.field, "LEFT", spec.FIELD_PAD, 0)
  GS.LayFaced(GS.okay, editor, spec.PAD, spec.PICK_TOP, half, spec.BUTTON_HEIGHT)
  GS.LayFaced(GS.cancel, editor, right, spec.PICK_TOP, half, spec.BUTTON_HEIGHT)
  local room = width - spec.PAD * 2 - spec.BAR_WIDTH - 10
  -- Counted once: the rows keep the number of buttons they were built with.
  if not GS.columns then
    GS.columns = math.max(1, math.floor((room - spec.MARK * 2) / spec.ICON_PITCH))
  end
  GS.icons:Lay(spec.PAD, spec.ICONS_TOP, GS.columns * spec.ICON_PITCH + spec.MARK,
    height - spec.ICONS_TOP - spec.BOTTOM, editor)
end

-- Drawing -------------------------------------------------------------------------

-- Every refresh of the window, on any page.
function GS:DrawButton(CH)
  local button = GS.button
  local available = CH.Mine()
  CH.Show(button, available)
  if not available then return end
  local spec, journal = GS.SPEC, CH.Client.MOBILE_JOURNAL
  local right = CH.W - journal.CLOSE_RIGHT - journal.CLOSE_WIDTH - CH.SPEC.TRANSMOG_GAP
  if CH.TransmogAvailable() then right = right - CH.SPEC.TRANSMOG_WIDTH - spec.HEAD_GAP end
  local width = math.min(spec.HEAD_WIDTH, right - CH.W / 2 - spec.CREST_ROOM)
  GS.LayFaced(button, CH.root, right - width, journal.CLOSE_TOP + (journal.CLOSE_HEIGHT - spec.HEAD_HEIGHT) / 2,
    width, spec.HEAD_HEIGHT)
  button.uuiPadShortcut = button.uuiPadShortcut or { id = "BACK", point = "LEFT" }
  button.uuiPadShortcut.x, button.uuiPadShortcut.size = CH.S(-8), CH.S(CH.SPEC.PAD_GLYPH)
  local on = GS.Visible()
  CH.Client.SetMobileJournalSlicesFamily(button.slices, on and "Button_Gold" or "Button_Dark")
  CH.Client.PlaceMobileJournalSlices(button.slices, button, CH.S(spec.HEAD_HEIGHT))
  CH.Fit(button.label, GS.M.L("MOBILE_CHARACTER_SETS"), spec.HEAD_SIZE, width - 36,
    GS.Color(on and "dark" or "tabSelected"))
end

function GS.DrawTile(n, sets)
  local CH, spec = GS.CH, GS.SPEC
  local tile = GS.tiles[n]
  local ES = GS.Sets()
  local set = sets[n]
  local count = table.getn(sets)
  local new = not set and n == count + 1 and count < ES.MAX_SETS
  CH.Show(tile, set ~= nil or new)
  if not set and not new then return end
  local selected = set ~= nil and set == GS.selected
  local Client = CH.Client
  Client.SetMobileJournalSlicesFamily(tile.slices, selected and "Row_Selected" or "Row_Normal")
  Client.PlaceMobileJournalSlices(tile.slices, tile, CH.S(tile.uuiHeight))
  CH.Show(tile.icon, set ~= nil)
  if set then
    local info = ES.Info(set)
    Client.SetMobileJournalIcon(tile.icon, ES.SetIcon(set))
    CH.Show(tile.check, info.isEquipped)
    CH.Pin(tile.label, "LEFT", tile, "LEFT", spec.TILE_TEXT_X, 0)
    CH.Fit(tile.label, set.name, spec.TILE_SIZE, GS.tileWidth - spec.TILE_TEXT_X - 14,
      GS.Color(info.missing > 0 and "failed" or (selected and "tabSelected" or "cream")))
  else
    CH.Show(tile.check, false)
    CH.Pin(tile.label, "CENTER", tile, "CENTER", 0, 0)
    CH.Fit(tile.label, "+ " .. GS.U.L("EQUIPSET_NEW"), spec.TILE_SIZE, GS.tileWidth - 24,
      GS.Color("done"))
  end
end

function GS.CanSave(info)
  local set, ES = GS.selected, GS.Sets()
  if not info.isEquipped then return true end
  local i
  for i = 1, table.getn(ES.ORDER) do
    local slot = ES.ORDER[i]
    if (set.items[slot] == nil) ~= ES.IsIgnored(slot) then return true end
  end
  return false
end

function GS.DrawBrowse()
  local CH, spec, ES = GS.CH, GS.SPEC, GS.Sets()
  local L = GS.U.L
  CH.Fit(GS.title, GS.M.L("MOBILE_CHARACTER_SETS"), spec.TITLE_SIZE, GS.width - 56, CH.COLOR.gold)
  local sets = ES.Sets()
  local n
  for n = 1, GS.TILES do GS.DrawTile(n, sets) end
  local set = GS.selected
  local limit = GS.width - spec.PAD * 2
  local canEquip, canSave = false, false
  if set then
    local info = ES.Info(set)
    canEquip = not info.isEquipped and not ES.Running()
    canSave = GS.CanSave(info)
    local text
    if info.equipped > 0 then text = L("EQUIPSET_TIP_EQUIPPED", info.equipped) end
    if info.bags > 0 then
      text = (text and text .. ", " or "") .. L("EQUIPSET_TIP_BAGS", info.bags)
    end
    if info.missing > 0 then
      text = (text and text .. ", " or "") .. L("EQUIPSET_TIP_MISSING", info.missing)
    end
    CH.Fit(GS.info, text or "", spec.INFO_SIZE, limit, GS.Color(info.missing > 0 and "failed" or "cream"))
    CH.Fit(GS.hint, GS.M.L("MOBILE_CHARACTER_SETS_HINT_SLOTS"), spec.INFO_SIZE, limit, GS.Color("muted"))
  else
    CH.Fit(GS.info, GS.M.L("MOBILE_CHARACTER_SETS_HINT"), spec.INFO_SIZE, limit, GS.Color("muted"))
    CH.Fit(GS.hint, "", spec.INFO_SIZE, limit)
  end
  GS.DrawFaced(GS.equip, "Button_Gold", L("EQUIPSET_EQUIP"), not canEquip)
  GS.DrawFaced(GS.save, "Button_Dark", L("EQUIPSET_SAVE"), not canSave)
  GS.DrawFaced(GS.rename, "Button_Dark", L("EQUIPSET_EDIT"), not set)
  GS.DrawFaced(GS.delete, "Button_Dark", L("EQUIPSET_DELETE"), not set, set and GS.Color("danger"))
end

function GS.Typed()
  local ok, text = pcall(GS.edit.GetText, GS.edit)
  return ok and type(text) == "string" and text or ""
end

function GS.DrawEditor()
  local CH, spec = GS.CH, GS.SPEC
  local L = GS.U.L
  CH.Fit(GS.editTitle, L(GS.editing.set and "EQUIPSET_EDIT" or "EQUIPSET_NEW"),
    spec.TITLE_SIZE, GS.width - 56, CH.COLOR.gold)
  local typed = GS.Typed()
  GS.typed = typed
  CH.Show(GS.placeholder, typed == "")
  if typed == "" then
    CH.Fit(GS.placeholder, L("EQUIPSET_POPUP_PLACEHOLDER"), spec.FIELD_SIZE - 4,
      GS.width - spec.PAD * 2 - spec.FIELD_PAD * 2, GS.Color("muted"))
  end
  GS.DrawFaced(GS.okay, "Button_Gold", L("EQUIPSET_OKAY"), GS.Sets().CleanName(typed) == "")
  GS.DrawFaced(GS.cancel, "Button_Dark", GS.M.L("COMMON_CANCEL"), false)
end

-- The desktop flyout's entries (FL.Entries), ignore first.
function GS.Entries(id)
  local ES = GS.Sets()
  local list = {}
  if GS.Ignoring() then
    table.insert(list, { special = ES.IsIgnored(id) and "unignore" or "ignore" })
  end
  if ES.Equipped(id) then table.insert(list, { special = "intoBags" }) end
  local items = ES.ItemsForSlot(id)
  local i
  for i = 1, table.getn(items) do table.insert(list, items[i]) end
  return list
end

function GS.DrawSlotView()
  local CH, spec = GS.CH, GS.SPEC
  local name = GS.M.G(string.upper(GS.slot.uuiSubject))
  CH.Fit(GS.slotTitle, type(name) == "string" and name or GS.M.L("MOBILE_CHARACTER_SETS"),
    spec.TITLE_SIZE, GS.width - 56, CH.COLOR.gold)
  local entries = GS.Entries(GS.slotId)
  local items, keys, kept, carried = {}, {}, nil, false
  local i
  for i = 1, table.getn(entries) do
    local entry = entries[i]
    local key = GS.EntryKey(entry)
    keys[i] = key
    if GS.pick and key == GS.EntryKey(GS.pick) then kept = entry end
    if not entry.special then carried = true end
    items[i] = { kind = "row", top = (i - 1) * spec.ROW_PITCH, height = spec.ROW_HEIGHT, entry = entry }
  end
  if GS.pick and not kept then
    GS.pick = nil
    GS.HideTip()
  end
  local key = table.concat(keys, "|") .. "|" .. (GS.pick and GS.EntryKey(GS.pick) or "")
  if key ~= GS.listKey then
    GS.listKey = key
    GS.rows:Set(items, 1)
    GS.DrawRowBar()
  end
  CH.Fit(GS.slotEmpty, carried and "" or GS.M.L("MOBILE_CHARACTER_SWAP_NONE"),
    spec.INFO_SIZE, GS.width - spec.PAD * 2, GS.Color("muted"))
  GS.DrawFaced(GS.slotEquip, "Button_Gold", GS.U.L("EQUIPSET_EQUIP"), GS.pick == nil)
  GS.DrawFaced(GS.slotBack, "Button_Dark", GS.M.L("MOBILE_CHARACTER_BACK"), false)
end

-- From CH:Refresh: the panel, and the gear slots' arrows and marks.
function GS:Refresh(CH)
  if not GS.built then return false end
  local ES = GS.Sets()
  if GS.selected and not ES.IndexOf(GS.selected) then
    GS.selected = nil
    ES.ClearIgnored()
  end
  local shown = GS.Visible()
  if not shown then GS.DropSlot() end
  CH.Show(GS.panel, shown)
  GS:DrawButton(CH)
  GS.PaintSlots()
  if not shown then return false end
  local slot = GS.slot ~= nil
  CH.Show(GS.browse, not slot and GS.editing == nil)
  CH.Show(GS.editor, not slot and GS.editing ~= nil)
  CH.Show(GS.flyout, slot)
  if slot then
    GS.DrawSlotView()
  elseif GS.editing then
    GS.DrawEditor()
  else
    GS.DrawBrowse()
  end
  return true
end

-- Every frame while the window is up.
function GS:Step()
  if not GS.Visible() then return end
  if GS.slot then
    GS.rows:Step()
    return
  end
  if not GS.editing then return end
  GS.icons:Step()
  if GS.Typed() ~= GS.typed then GS.DrawEditor() end
end

-- Actions -------------------------------------------------------------------------

function GS.Redraw()
  local CH = GS.CH
  CH.dirty = true
  CH:Refresh()
end

function GS.Select(set)
  local ES = GS.Sets()
  GS.selected = set
  if set then ES.IgnoreSlotsForSet(set) else ES.ClearIgnored() end
end

function GS.OpenEditor(set)
  local ES = GS.Sets()
  if set then
    ES.IgnoreSlotsForSet(set)
  else
    if ES.Count() >= ES.MAX_SETS then
      GS.Say(GS.U.L("EQUIPSET_TOO_MANY", ES.MAX_SETS))
      return
    end
    GS.selected = nil
    ES.IgnoreDefaults()
  end
  GS.editing = { set = set }
  GS.iconList = ES.AllIcons(set and set.icon)
  GS.icon = set and set.icon or GS.iconList[1]
  pcall(GS.edit.SetText, GS.edit, set and set.name or "")
  local spec = GS.SPEC
  local items, row = {}, nil
  for row = 1, math.ceil(table.getn(GS.iconList) / GS.columns) do
    items[row] = { kind = "row", top = (row - 1) * spec.ICON_PITCH, height = spec.ICON_PITCH,
      first = (row - 1) * GS.columns + 1 }
  end
  -- Shown first: the list draws into it.
  GS.CH.Show(GS.browse, false)
  GS.CH.Show(GS.editor, true)
  GS.icons:Reset(1)
  GS.icons:Set(items, 1)
  GS.DrawIconBar()
end

function GS.CancelEditor()
  if not GS.editing then return end
  GS.editing = nil
  GS.Unfocus()
  local ES = GS.Sets()
  if GS.selected then ES.IgnoreSlotsForSet(GS.selected) else ES.ClearIgnored() end
  GS.Redraw()
end

function GS.Confirm(text, accept, onAccept)
  local bw = GS.Bags()
  if not bw then return end
  -- The popup formats its text: a "%" in a set's name must be doubled.
  bw.Confirm("UNREALUI_MOBILE_GEAR_SETS", (string.gsub(text, "%%", "%%%%")), accept, onAccept)
end

function GS.Equip()
  local set, ES = GS.selected, GS.Sets()
  if not set or ES.Running() then return end
  local bw = GS.Bags()
  -- A waiting spell would go on the first item the swap picks up.
  if not bw or not bw.CanHandleBags() or bw.moving or bw.dragged or bw.Targeting() then return end
  ES.Equip(set, function() GS.CH.dirty = true end)
end

function GS.ConfirmSave()
  local set = GS.selected
  if not set then return end
  local L = GS.U.L
  GS.Confirm(L("EQUIPSET_SAVE_CONFIRM", set.name), L("EQUIPSET_SAVE"), function()
    if GS.selected ~= set then return end
    GS.Sets().Save(set)
    GS.Redraw()
  end)
end

function GS.ConfirmDelete()
  local set = GS.selected
  if not set then return end
  local L = GS.U.L
  GS.Confirm(L("EQUIPSET_DELETE_CONFIRM", set.name), L("EQUIPSET_DELETE"), function()
    GS.Sets().Delete(set)
    if GS.selected == set then GS.Select(nil) end
    GS.Redraw()
  end)
end

function GS.Okay()
  local editing, ES = GS.editing, GS.Sets()
  local L = GS.U.L
  local name = ES.CleanName(GS.Typed())
  if not editing or name == "" then return end
  local icon = GS.icon
  local existing = ES.FindByName(name)
  if existing and existing ~= editing.set then
    if editing.set then
      GS.Say(L("EQUIPSET_CANT_RENAME"))
      return
    end
    GS.Unfocus()
    GS.Confirm(L("EQUIPSET_OVERWRITE_CONFIRM", existing.name), L("EQUIPSET_SAVE"), function()
      if GS.editing ~= editing or not ES.IndexOf(existing) then return end
      ES.Save(existing, icon)
      GS.editing = nil
      GS.Select(existing)
      GS.Redraw()
    end)
    return
  end
  local set = editing.set
  if set then
    ES.Modify(set, name, icon)
  else
    set = ES.Create(name, icon)
    if not set then return end
  end
  GS.editing = nil
  GS.Unfocus()
  GS.Select(set)
  GS.Redraw()
end

-- A tap on a gear slot or its arrow; the same one again closes the list.
function GS.OpenSlot(slot)
  local data = slot and slot.uuiData
  if not data or not GS.Sets().IS_SLOT[data.id] then return false end
  local same = GS.slot == slot
  GS.CH:HideTooltip()
  GS.DropSlot()
  if same then return true end
  GS.Unfocus()
  GS.slot, GS.slotId = slot, data.id
  GS.rows:Reset(1)
  pcall(GS.CH.SelectSlot, GS.CH, slot)
  return true
end

-- Whether gear may move to or from slot `id` now.
function GS.CanMove(id)
  local ES, bw = GS.Sets(), GS.Bags()
  if ES.Running() or not bw then return false end
  -- A waiting spell would go on the first item picked up.
  if not bw.CanHandleBags() or bw.moving or bw.dragged or bw.Targeting() then return false end
  if GS.M.CursorHasItem() then
    GS.Say(GS.U.L("EQUIPSET_CURSOR_BUSY"))
    return false
  end
  local ok, combat = GS.M.CallGlobal("UnitAffectingCombat", "player")
  if ok and combat and combat ~= 0 and not ES.COMBAT[id] then
    GS.Say(GS.U.L("EQUIPSET_COMBAT_SLOT"))
    return false
  end
  return true
end

-- The item's tooltip over the paper doll, and what it replaces beside it.
function GS.ShowTip(entry)
  GS.HideTip()
  local M = GS.M
  local tip = M.G("GameTooltip")
  if not tip then return end
  pcall(tip.SetOwner, tip, GS.panel, "ANCHOR_NONE")
  pcall(tip.ClearAllPoints, tip)
  pcall(tip.SetPoint, tip, "TOPRIGHT", GS.panel, "TOPLEFT", -8, 0)
  if not pcall(tip.SetBagItem, tip, entry.bag, entry.slot) then return end
  pcall(tip.Show, tip)
  GS.tip = tip
  local cp = M.compare and M.compare.panel
  if not cp then return end
  local lines = {}
  local ok, count = pcall(tip.NumLines, tip)
  local i
  for i = 1, ok and tonumber(count) or 0 do
    local text = M.TooltipRegionText(M.G("GameTooltipTextLeft" .. i))
    if text then
      table.insert(lines, { text = text, right = M.TooltipRegionText(M.G("GameTooltipTextRight" .. i)) })
    end
  end
  if pcall(cp.Show, tip, entry.link, lines, false) then GS.comparing = true end
end

function GS.TapRow(entry)
  local ES, id = GS.Sets(), GS.slotId
  if not entry or not id then return end
  if entry.special == "ignore" or entry.special == "unignore" then
    ES.IgnoreSlot(id, entry.special == "ignore")
    GS.DropSlot()
  elseif entry.special == "intoBags" then
    if not GS.CanMove(id) then return end
    ES.Unequip(id)
    GS.DropSlot()
  elseif GS.pick and GS.EntryKey(GS.pick) == GS.EntryKey(entry) then
    GS.pick = nil
    GS.HideTip()
  else
    GS.pick = entry
    GS.ShowTip(entry)
  end
end

function GS.EquipPick()
  local entry, id = GS.pick, GS.slotId
  if not entry or not id or not GS.CanMove(id) then return end
  local M = GS.M
  if M.ContainerSlotLink(entry.bag, entry.slot) ~= entry.link then return end
  local _, _, locked = M.ContainerSlotInfo(entry.bag, entry.slot)
  if locked and locked ~= 0 then return end
  GS.DropSlot()
  -- characteritem.lua's move waits for a bind-on-equip question.
  local items = GS.CH.items
  if items and items.Place then
    items.Place({ bag = entry.bag, slot = entry.slot }, id)
  else
    GS.Sets().EquipFrom(id, entry)
  end
end

function GS.TapTile(n)
  local ES = GS.Sets()
  local set = ES.Sets()[n]
  if set then
    local now = GetTime()
    local again = GS.lastSet == set and now - GS.lastTap <= GS.DOUBLE
    GS.lastSet, GS.lastTap = set, now
    if again then
      GS.lastSet = nil
      GS.Select(set)
      if not ES.Info(set).isEquipped then GS.Equip() end
      return
    end
    GS.Select(set ~= GS.selected and set or nil)
  elseif n == ES.Count() + 1 then
    GS.OpenEditor(nil)
  end
end

-- From character.lua CH:OnTap: true when it took the tap.
function GS.OnTap(action, button)
  if not GS.built then return false end
  local CH = GS.CH
  if action == "tab" or action == "close" then
    GS.Leave()
    return false
  end
  if action == "slot" or action == "gearArrow" then
    if not GS.Visible() then return false end
    local slot = button
    if action == "gearArrow" then slot = button.uuiSubject end
    if not GS.OpenSlot(slot) then return false end
    GS.Redraw()
    return true
  end
  if action == "gearSets" then
    CH:HideTooltip()
    if GS.Visible() then
      GS.Leave()
    else
      CH.page = "character"
      GS.open = true
      -- The set that was selected when the panel closed, as on desktop.
      local ES = GS.Sets()
      if GS.kept and ES.IndexOf(GS.kept) then GS.Select(GS.kept) end
    end
    GS.Redraw()
    return true
  end
  if not GS.Visible() then return false end
  local off = button.uuiOff
  if action == "gearRow" then
    if GS.rows:TapBlocked() then return true end
    GS.TapRow(button.uuiSubject)
  elseif action == "gearSlotEquip" then
    if not off then GS.EquipPick() end
  elseif action == "gearSlotBack" then
    GS.DropSlot()
  elseif action == "gearTile" then
    CH:HideTooltip()
    GS.TapTile(button.uuiSubject)
  elseif action == "gearIcon" then
    if GS.icons:TapBlocked() or not button.uuiSubject then return true end
    GS.icon = button.uuiSubject
    GS.Unfocus()
    local _, row, column
    for _, row in pairs(GS.icons.used) do
      for column = 1, GS.columns do GS.MarkIcon(row.buttons[column]) end
    end
    return true
  elseif action == "gearEquip" then
    if not off then GS.Equip() end
  elseif action == "gearSave" then
    if not off then GS.ConfirmSave() end
    return true
  elseif action == "gearEdit" then
    if not off and GS.selected then GS.OpenEditor(GS.selected) end
  elseif action == "gearDelete" then
    if not off then GS.ConfirmDelete() end
    return true
  elseif action == "gearOkay" then
    if not off then GS.Okay() end
    return true
  elseif action == "gearCancel" then
    GS.CancelEditor()
    return true
  else
    return false
  end
  GS.Redraw()
  return true
end

if GS.U.EquipmentSets then GS.U.EquipmentSets.Say = GS.Say end
