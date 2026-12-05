-- unrealUI :: mobile/settingsbagcategories.lua
--
-- Mobile client: the desktop's custom category editor (modules/
-- bagcustomcategories.lua) as rows of the touch settings window's Bags
-- category (user request, 2026-12-05). Same store and rules
-- (core/itemcustomcategory.lua), so a category made on either client shows
-- on both.
--
-- Every row writes at once (`immediate`), as the desktop editor does. Menus
-- are pagers here; the desktop's item drop box becomes a pager over the
-- carried items plus an Add button, beside the item ID field.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile or not UnrealUI then return end
local SD = UnrealUIMobile.settingsData
if not SD then return end

local CR = { pick = 1, typedId = "", PRIORITY_STEP = 5 }
SD.customCategories = CR

function CR.Engine()
  return SD.M.customCategories
end

-- A desktop tip whose "\n" breaks are for the desktop's unwrapped tooltip.
function CR.Flat(key)
  local text = string.gsub(SD.UL(key), "\n", " ")
  return text
end

-- The picked category; the first one when the pick is gone.
function CR.Selected(CC)
  local list = CC.Store().list
  local first
  local i
  for i = 1, table.getn(list) do
    local cat = list[i]
    if CC.Normalise(cat) then
      if cat.id == CR.selected then return cat end
      first = first or cat
    end
  end
  CR.selected = first and first.id or nil
  return first
end

function CR.Edit(CC, fn)
  local cat = CR.Selected(CC)
  if not cat then return end
  fn(cat)
  CC.Changed()
end

function CR.ItemName(CC, id)
  local info = CC.Info("item:" .. id .. ":0:0:0")
  return info and info.name or ("#" .. id)
end

-- Distinct carried items not in `cat`'s list yet, by name.
function CR.Carried(CC, cat)
  local M = SD.M
  local listed, seen, out = {}, {}, {}
  local i, bag, slot
  for i = 1, table.getn(cat.items) do listed[cat.items[i]] = true end
  for bag = 0, 4 do
    for slot = 1, M.ContainerSlotCount(bag) do
      local link = M.ContainerSlotLink(bag, slot)
      local id = link and M.ItemLinkId(link)
      if id and not listed[id] and not seen[id] then
        seen[id] = true
        local info = CC.Info(link)
        table.insert(out, { id = id, name = info and info.name or ("#" .. id) })
      end
    end
  end
  table.sort(out, function(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
  end)
  return out
end

function CR.IndexOf(options, value)
  local i
  for i = 1, table.getn(options) do
    if options[i].value == value then return i end
  end
  return 1
end

-- A pager over `options` ({ text, value }); set(value) on a step.
function CR.ValuePager(options, current, set)
  local count = table.getn(options)
  if count == 0 then return nil end
  local index = CR.IndexOf(options, current)
  return {
    kind = "pager", immediate = true, min = 1, max = count, step = 1,
    title = options[index].text or "",
    get = function() return index end,
    set = function(value)
      local option = options[math.floor(tonumber(value) or 1)]
      if option then set(option.value) end
    end,
  }
end

-- Section, selector and New --------------------------------------------------------

function CR.HeadRows(CC, items, cat)
  local list = CC.Store().list
  local options = {}
  local i
  for i = 1, table.getn(list) do
    if CC.Normalise(list[i]) then
      table.insert(options, { value = list[i].id, text = CC.DisplayName(list[i]) })
    end
  end
  table.insert(items, { kind = "section", text = SD.UL("SETTINGS_CUSTOMCAT_TITLE") })
  if table.getn(options) > 0 then
    table.insert(items, {
      kind = "choice", style = "segments", columns = 3, key = "cc.pick", immediate = true,
      title = SD.L("SET_CC_CATEGORY"), desc = SD.UL("SETTINGS_CUSTOMCAT_HINT"),
      options = options,
      get = function() return cat and cat.id end,
      set = function(value)
        CR.selected = value
        CR.pick = 1
      end,
    })
  else
    table.insert(items, { kind = "info", title = SD.UL("CUSTOMCAT_NONE"),
                          desc = SD.UL("SETTINGS_CUSTOMCAT_HINT") })
  end
  table.insert(items, {
    kind = "action", title = SD.L("SET_CC_NEW"),
    desc = SD.L("SET_CC_NEW_DESC", CC.MAX_CATEGORIES),
    button = SD.UL("CUSTOMCAT_NEW"), enabled = CC.CanCreate(),
    run = function()
      local id = CC.Create()
      if id then CR.selected, CR.pick = id, 1 end
    end,
  })
end

-- The picked category: copy, delete, name, priority, match ---------------------------

function CR.CategoryRows(CC, items, cat)
  local id = cat.id
  table.insert(items, {
    kind = "action", title = SD.L("SET_CC_COPY"), button = SD.UL("CUSTOMCAT_COPY"),
    enabled = CC.CanCreate(),
    run = function()
      local source = CC.Find(id)
      local copy = source and CC.Create(source)
      if copy then CR.selected, CR.pick = copy, 1 end
    end,
  })
  table.insert(items, {
    kind = "action", title = SD.L("SET_CC_DELETE"), button = SD.UL("CUSTOMCAT_DELETE"),
    danger = true,
    confirm = { text = SD.UL("CUSTOMCAT_DELETE_CONFIRM", CC.DisplayName(cat)) },
    run = function()
      if CR.selected == id then CR.selected = nil end
      CC.Remove(id)
    end,
  })
  table.insert(items, {
    kind = "input", key = "cc.name." .. id,
    title = SD.UL("CUSTOMCAT_NAME"), hint = SD.UL("CUSTOMCAT_NAME"),
    get = function() return cat.name end,
    set = function(text)
      local clean = CC.CleanText(text)
      CR.Edit(CC, function(edited) edited.name = clean end)
    end,
  })
  table.insert(items, {
    kind = "stepper", key = "cc.priority." .. id, immediate = true,
    min = CR.PRIORITY_STEP, max = 100, step = CR.PRIORITY_STEP,
    title = SD.UL("CUSTOMCAT_PRIORITY"), desc = CR.Flat("CUSTOMCAT_PRIORITY_TIP"),
    get = function() return cat.priority end,
    set = function(value)
      value = math.max(1, math.min(100, math.floor(tonumber(value) or 50)))
      CR.Edit(CC, function(edited) edited.priority = value end)
    end,
  })
  table.insert(items, {
    kind = "choice", style = "segments", key = "cc.mode." .. id, immediate = true,
    title = SD.UL("CUSTOMCAT_MATCH"), desc = CR.Flat("CUSTOMCAT_MATCH_TIP"),
    options = {
      { value = "all", text = SD.UL("CUSTOMCAT_MATCH_ALL") },
      { value = "any", text = SD.UL("CUSTOMCAT_MATCH_ANY") },
    },
    get = function() return cat.mode end,
    set = function(value)
      CR.Edit(CC, function(edited) edited.mode = value == "any" and "any" or "all" end)
    end,
  })
end

-- Rules ----------------------------------------------------------------------------

-- The rule's value row(s): a field for text and numbers, pagers for menus.
function CR.ValueRows(CC, items, cat, index, rule)
  local kind = CC.kindById[rule.kind]
  local valueKind = kind and kind.value
  if not valueKind then return end
  local function Set(fn)
    CR.Edit(CC, function(edited)
      if edited.rules[index] then fn(edited.rules[index]) end
    end)
  end
  if valueKind == "text" or valueKind == "number" then
    table.insert(items, {
      kind = "input", key = "cc.rule." .. cat.id .. "." .. index .. "." .. rule.kind,
      title = SD.UL(kind.label),
      hint = valueKind == "number" and SD.L("SET_CC_NUMBER") or SD.UL("CUSTOMCAT_VALUE"),
      get = function() return rule.text end,
      set = function(text)
        local clean = CC.CleanText(text)
        Set(function(edited) edited.text = clean end)
      end,
    })
    return
  end
  local options
  if valueKind == "type" or valueKind == "subtype" then
    options = CC.TypeItems(rule.value)
  else
    options = CC.ValueItems(valueKind)
  end
  local pager = CR.ValuePager(options, rule.value, function(value)
    Set(function(edited)
      edited.value = value
      if valueKind == "subtype" then
        local subs = CC.SubtypeItems(value)
        edited.value2 = subs[1] and subs[1].value or nil
      end
    end)
  end)
  if pager then table.insert(items, pager) end
  if valueKind == "subtype" then
    pager = CR.ValuePager(CC.SubtypeItems(rule.value, rule.value2), rule.value2,
      function(value) Set(function(edited) edited.value2 = value end) end)
    if pager then table.insert(items, pager) end
  end
end

function CR.RuleRows(CC, items, cat)
  table.insert(items, { kind = "section", text = SD.UL("CUSTOMCAT_RULES") })
  table.insert(items, { kind = "info", title = SD.UL("CUSTOMCAT_RULES"),
                        desc = CR.Flat("CUSTOMCAT_RULES_TIP") })
  local kinds = {}
  local i
  for i = 1, table.getn(CC.kinds) do
    kinds[i] = { value = CC.kinds[i].id, text = SD.UL(CC.kinds[i].label) }
  end
  for i = 1, table.getn(cat.rules) do
    local index, rule = i, cat.rules[i]
    table.insert(items, { kind = "section", text = SD.L("SET_CC_RULE", index) })
    table.insert(items, CR.ValuePager(kinds, rule.kind, function(value)
      CR.Edit(CC, function(edited)
        local old = edited.rules[index]
        if not old or old.kind == value then return end
        local fresh = CC.DefaultRule(value)
        fresh.negate = old.negate
        edited.rules[index] = fresh
      end)
    end))
    CR.ValueRows(CC, items, cat, index, rule)
    table.insert(items, {
      kind = "toggle", key = "cc.not." .. cat.id .. "." .. index, immediate = true,
      title = SD.UL("CUSTOMCAT_NOT"), desc = SD.L("SET_CC_NOT_DESC"),
      get = function() return rule.negate and true or false end,
      set = function(value)
        CR.Edit(CC, function(edited)
          if edited.rules[index] then edited.rules[index].negate = value and true or false end
        end)
      end,
    })
    table.insert(items, {
      kind = "action", title = SD.L("SET_CC_REMOVE_RULE"), button = SD.L("SET_CC_REMOVE"),
      run = function()
        CR.Edit(CC, function(edited) table.remove(edited.rules, index) end)
      end,
    })
  end
  table.insert(items, {
    kind = "action", title = SD.UL("CUSTOMCAT_ADD_RULE"), button = SD.L("SET_CC_ADD"),
    enabled = table.getn(cat.rules) < CC.MAX_RULES,
    run = function()
      CR.Edit(CC, function(edited)
        if table.getn(edited.rules) < CC.MAX_RULES then
          table.insert(edited.rules, CC.DefaultRule("name"))
        end
      end)
    end,
  })
end

-- Items ----------------------------------------------------------------------------

function CR.ItemRows(CC, items, cat)
  table.insert(items, { kind = "section", text = SD.UL("CUSTOMCAT_ITEMS") })
  table.insert(items, { kind = "info", title = SD.UL("CUSTOMCAT_ITEMS"),
                        desc = SD.L("SET_CC_ITEMS_DESC") })
  local i
  for i = 1, table.getn(cat.items) do
    local itemId = cat.items[i]
    table.insert(items, {
      kind = "action", title = CR.ItemName(CC, itemId), desc = SD.L("SET_CC_ITEM_ID", itemId),
      button = SD.L("SET_CC_REMOVE"),
      run = function()
        CR.Edit(CC, function(edited)
          local k
          for k = table.getn(edited.items), 1, -1 do
            if edited.items[k] == itemId then table.remove(edited.items, k) end
          end
        end)
      end,
    })
  end

  local full = table.getn(cat.items) >= CC.MAX_ITEMS
  local carried = CR.Carried(CC, cat)
  local count = table.getn(carried)
  if count == 0 then
    table.insert(items, { kind = "info", title = SD.L("SET_CC_PICK_NONE") })
  else
    if CR.pick > count then CR.pick = count end
    if CR.pick < 1 then CR.pick = 1 end
    local picked = carried[CR.pick]
    table.insert(items, {
      kind = "pager", immediate = true, min = 1, max = count, step = 1,
      title = picked.name,
      get = function() return CR.pick end,
      set = function(value) CR.pick = math.floor(tonumber(value) or 1) end,
    })
    table.insert(items, {
      kind = "action", title = SD.L("SET_CC_ADD_BAG"), button = SD.L("SET_CC_ADD"),
      enabled = not full,
      run = function()
        CR.Edit(CC, function(edited) CC.AddItemTo(edited, picked.id) end)
      end,
    })
  end

  table.insert(items, {
    kind = "input", key = "cc.itemid",
    title = SD.UL("CUSTOMCAT_ITEM_ID"), hint = SD.UL("CUSTOMCAT_ITEM_ID"),
    get = function() return CR.typedId end,
    set = function(text) CR.typedId = type(text) == "string" and text or "" end,
  })
  local typed = tonumber(CR.typedId)
  table.insert(items, {
    kind = "action", title = SD.UL("CUSTOMCAT_ADD_ID"), button = SD.L("SET_CC_ADD"),
    enabled = typed ~= nil and typed > 0 and not full,
    run = function()
      local id = tonumber(CR.typedId)
      CR.typedId = ""
      if id then CR.Edit(CC, function(edited) CC.AddItemTo(edited, id) end) end
    end,
  })
end

-- Appended to the Bags category's rows (mobile/settingsdata.lua, SD.BagItems).
function SD.CustomCategoryRows(items)
  local CC = CR.Engine()
  if not CC then return end
  local cat = CR.Selected(CC)
  CR.HeadRows(CC, items, cat)
  if not cat then return end
  CR.CategoryRows(CC, items, cat)
  CR.RuleRows(CC, items, cat)
  CR.ItemRows(CC, items, cat)
end
