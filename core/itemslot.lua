-- unrealUI :: core/itemslot.lua
--
-- The shared container item-slot component: one styled button that draws a
-- (bag, slot) pair, used by modules/bags.lua and modules/bank.lua. The bag
-- frame owned this code first; it moved here the moment a second window needed
-- the same slot, per .claude/rules/unreal-ui-design.md ("add the smallest
-- central reusable component first").
--
-- knowledge.json / bags.container_api_contract_unverified is INCONCLUSIVE:
-- GetContainerNumSlots, GetContainerItemInfo, GetContainerItemLink,
-- ContainerFrameItemButtonTemplate, SetItemButton*, ContainerFrame_UpdateCooldown
-- and GetItemInfo have no compact behavior record on this client. Per the
-- UnrealPfUI evidence-gap fallback every one of them defaults to what
-- UnrealPfUI/modules/bags.lua demonstrably does on this same client --
-- WORKING_SOURCE only, never runtime verified. Every call stays inside pcall
-- and every result is treated as optional.

if not UnrealUI or UnrealUI.mobile then return end -- mobile: see core/init.lua
local U = UnrealUI
local M = U.media

-- ---------------------------------------------------------------------------
-- Quality colour
-- ---------------------------------------------------------------------------
function U.ItemQualityColor(quality)
  quality = tonumber(quality)
  if not quality then return nil end

  local stock = U.G("ITEM_QUALITY_COLORS")
  if type(stock) == "table" and type(stock[quality]) == "table" then
    local c = stock[quality]
    if tonumber(c.r) and tonumber(c.g) and tonumber(c.b) then
      return { c.r, c.g, c.b }
    end
  end

  return M.quality[quality]
end

function U.ItemQualityBorderColor(quality)
  quality = tonumber(quality)
  if not quality then return nil end
  return (M.qualityBorder and M.qualityBorder[quality]) or U.ItemQualityColor(quality)
end

-- Quality colour for an item the caller can name with a link.
--
-- GetItemInfo's documented third return is the 0-6 quality index, and it
-- accepts an item id or an item string / hyperlink -- never a display name
-- (documentation.json / global:Item:GetItemInfo). It "returns no values if the
-- item is not in the local cache", which falls through to nil here rather than
-- to a wrong colour.
function U.ItemLinkQualityColor(link)
  if type(link) ~= "string" and type(link) ~= "number" then return nil end

  local ok, _, _, quality = pcall(GetItemInfo, link)
  if not ok then return nil end
  return U.ItemQualityColor(quality)
end

-- Rarity colour for one quest reward, shared by the Quest Log ("log") and the
-- quest-giver window ("giver") under every theme.
--
-- The colour rule deliberately matches UnrealQuest's QuestRewardColors, which
-- also tints the giver's completion window: GetItemQualityColor(quality) from
-- the info getter first, so both addons write the same value and never fight
-- over the region. Only when that yields nothing -- quality -1 is documented
-- for non-equippable quest-log rewards, and an uncached item reports no
-- quality -- does the reward's link supply it through GetItemInfo.
-- Every getter is DOCUMENTED_NOT_RUNTIME_VERIFIED here, so each is pcall'd
-- and a miss returns nil, leaving the caller's own colour in place.
local QUEST_REWARD_INFO = {
  log = { link = "GetQuestLogItemLink",
          choice = "GetQuestLogChoiceInfo", reward = "GetQuestLogRewardInfo" },
  giver = { link = "GetQuestItemLink", info = "GetQuestItemInfo" },
}

function U.QuestRewardColor(source, itemType, index)
  local api = QUEST_REWARD_INFO[source]
  index = tonumber(index)
  if not api or (itemType ~= "choice" and itemType ~= "reward")
     or not index or index < 1 then
    return nil
  end

  -- Both getter families return name, texture, count, quality.
  local ok, name, texture, count, quality
  if api.info then
    local fn = U.G(api.info)
    if type(fn) == "function" then
      ok, name, texture, count, quality = pcall(fn, itemType, index)
    end
  else
    local fn = U.G(api[itemType])
    if type(fn) == "function" then
      ok, name, texture, count, quality = pcall(fn, index)
    end
  end

  quality = ok and tonumber(quality) or nil
  if quality and quality >= 0 then
    if M.qualityText and M.qualityText[quality] then
      return M.qualityText[quality]
    end
    local colorFn = U.G("GetItemQualityColor")
    if type(colorFn) == "function" then
      local colorOk, r, g, b = pcall(colorFn, quality)
      if colorOk and tonumber(r) and tonumber(g) and tonumber(b) then
        return { r, g, b }
      end
    end
    local stock = U.ItemQualityColor(quality)
    if stock then return stock end
  end

  local linkFn = U.G(api.link)
  if type(linkFn) ~= "function" then return nil end
  local linkOk, link = pcall(linkFn, itemType, index)
  if not linkOk then return nil end
  return U.ItemLinkQualityColor(link)
end

-- Narrows one native quest item slot (QuestItemTemplate: QuestDetailItemN,
-- QuestRewardItemN, QuestLogItemN, ...) to `width`, once. The name box
-- texture (<slot>NameFrame) and the name text have fixed native widths, so
-- they shrink by the same amount as the slot; the icon keeps its size. Used by
-- the Modern WoW quest-giver window and Quest Log, whose parchment pages are
-- narrower than the 300-wide page the native two-column grid was laid out for
-- (user reports, 2026-09-19). Returns true once the slot is at or under width.
function U.FitQuestItemSlot(name, width)
  local button = U.G(name)
  width = tonumber(width)
  if not button or not width then return false end
  if button.uuiQuestItemFitted then return true end

  local okW, native = pcall(button.GetWidth, button)
  native = okW and tonumber(native) or 0
  if native <= 0 then return false end
  button.uuiQuestItemFitted = true
  if native <= width then return true end

  local delta = native - width
  pcall(button.SetWidth, button, width)
  local nameFrame, title = U.G(name .. "NameFrame"), U.G(name .. "Name")
  local parts = { nameFrame, title }
  local i
  for i = 1, table.getn(parts) do
    local part = parts[i]
    if part then
      local ok, partWidth = pcall(part.GetWidth, part)
      partWidth = ok and tonumber(partWidth) or 0
      if partWidth > delta then pcall(part.SetWidth, part, partWidth - delta) end
    end
  end

  -- The name FontString's native anchor only fixes its top and width, sized
  -- for the stock (wider) column; a long reward name that now wraps to a
  -- second line at this narrower width draws past that native single-line
  -- height into whatever the client anchors below the slot -- the reward's
  -- taught-spell "You will learn:" line, when the guaranteed item is the last
  -- one in the row (USER_CONFIRMED_INGAME). Same fix as modules/questlog.lua's
  -- StyleQuestItems (knowledge.json / questlog.reward_item_name_overflows_
  -- resized_cell): add the missing bottom anchor to box wrapped text inside
  -- the slot's own full height instead of past it. The native top anchor is
  -- left untouched -- this design keeps the icon at its native position.
  if title then
    pcall(title.SetPoint, title, "BOTTOMRIGHT", button, "BOTTOMRIGHT", -5, 4)
  end
  return true
end

-- Tints a reward button's Name FontString. The button's own identity is used
-- ("choice"/"reward" in button.type, 1-based index in GetID()) -- the same pair
-- its native OnEnter feeds the tooltip -- so a translated name still resolves.
-- `position` is the button's 1-based slot number, used only when a build
-- leaves button.type unset: the client fills choice buttons first, then the
-- guaranteed rewards restart their own index after them.
-- Returns true when a colour was written; otherwise the region is untouched.
function U.ColorQuestRewardName(button, region, source, position)
  if not button or not region or not region.SetTextColor then return false end

  local itemType, index = button.type, nil
  if itemType then
    local idOk, id = false, nil
    if button.GetID then idOk, id = pcall(button.GetID, button) end
    if not idOk then return false end
    index = id
  else
    position = tonumber(position)
    local countFn = U.G(source == "log" and "GetNumQuestLogChoices"
                        or "GetNumQuestChoices")
    if not position or type(countFn) ~= "function" then return false end
    local countOk, choices = pcall(countFn)
    choices = countOk and tonumber(choices) or 0
    if position <= choices then
      itemType, index = "choice", position
    else
      itemType, index = "reward", position - choices
    end
  end

  local color = U.QuestRewardColor(source, itemType, index)
  if not color then return false end
  return pcall(region.SetTextColor, region, color[1], color[2], color[3], 1)
         and true or false
end

-- The client's documented GetItemInfo tuple puts the item class fifth, after
-- minLevel (documentation.json / global:Item:GetItemInfo; documented, not
-- runtime verified). Read the native tuple directly, without pfUI's adapter.
local function IsQuestItem(bag, slot)
  local ok, link = pcall(GetContainerItemLink, bag, slot)
  if not ok or not link then return false end

  local infoOk, _, _, _, _, itemType = pcall(GetItemInfo, link)
  return infoOk and itemType == "Quest"
end

-- The border rule that removes the white outline: only quality above the limit
-- earns its colour, everything else gets a dim neutral edge.
function U.ItemSlotBorderColor(bag, slot, texture, quality)
  if not texture then return M.slotBorder.empty end
  if IsQuestItem(bag, slot) then return M.slotBorder.quest end
  if tonumber(quality) and quality > M.qualityLimit then
    return U.ItemQualityColor(quality) or M.slotBorder.plain
  end
  return M.slotBorder.plain
end

local function SameGearColor(a, b)
  if not a or not b then return false end
  local i
  for i = 1, 3 do
    if math.abs((tonumber(a[i]) or 0) - (tonumber(b[i]) or 0)) > 0.01 then
      return false
    end
  end
  return true
end

function U.GearBorderIsRare(color)
  return color and not SameGearColor(color, M.slotBorder.empty)
         and not SameGearColor(color, M.slotBorder.plain) or false
end

local function PositionGearGlow(button, glow, grow)
  local widthOk, width = pcall(button.GetWidth, button)
  local heightOk, height = pcall(button.GetHeight, button)
  width, height = tonumber(width), tonumber(height)
  pcall(function()
    glow:ClearAllPoints()
    if widthOk and heightOk and width and height then
      glow:SetWidth(width + grow)
      glow:SetHeight(height + grow)
      glow:SetPoint("CENTER", button, "CENTER", 0, 0)
    else
      glow:SetAllPoints(button)
    end
  end)
end

-- The quality-coloured frame glow shared by Modern WoW gear slots and the
-- Classic Character/Inspect slots. Common and empty slots retain their theme's
-- neutral/native frame; only uncommon-or-better gear receives semantic color.
function U.SetGearQualityGlow(button, color)
  if not button then return nil end

  local glow = button.uuiGearQualityGlow
  local boost = button.uuiGearRareBoost
  if not glow and button.CreateTexture then
    local ok, texture = pcall(button.CreateTexture, button, nil, "OVERLAY")
    if ok and texture then
      glow = texture
      button.uuiGearQualityGlow = glow
      pcall(glow.SetTexture, glow, M.gearQualityGlow.texture)
      pcall(glow.SetBlendMode, glow, M.gearQualityGlow.blend or "BLEND")
      pcall(glow.Hide, glow)
    end
  end
  if not glow then return nil end

  if not U.GearBorderIsRare(color) then
    pcall(glow.Hide, glow)
    if boost then pcall(boost.Hide, boost) end
    return glow
  end

  local boostToken = M.gearQualityGlow.rareBoost
  local rareBlue = boostToken and M.qualityBorder and
                   SameGearColor(color, M.qualityBorder[3])

  local grow = tonumber(M.gearQualityGlow.grow) or 0
  local alpha = color[4] or M.gearQualityGlow.alpha
  if rareBlue and M.gearQualityGlow.rareAlpha then
    alpha = M.gearQualityGlow.rareAlpha
  end
  PositionGearGlow(button, glow, grow)
  U.SetColor(glow, color[1], color[2], color[3], alpha)
  pcall(glow.Show, glow)

  if rareBlue and not boost and button.CreateTexture then
    local ok, texture = pcall(button.CreateTexture, button, nil, "OVERLAY")
    if ok and texture then
      boost = texture
      button.uuiGearRareBoost = boost
      pcall(boost.SetTexture, boost, M.gearQualityGlow.texture)
      pcall(boost.SetBlendMode, boost, boostToken.blend or "ADD")
    end
  end
  if boost then
    if rareBlue then
      local boostColor = boostToken.color or color
      PositionGearGlow(button, boost, tonumber(boostToken.grow) or grow)
      U.SetColor(boost, boostColor[1], boostColor[2], boostColor[3],
                 boostColor[4] or 1)
      pcall(boost.Show, boost)
    else
      pcall(boost.Hide, boost)
    end
  end
  return glow
end

-- The same glow driven from a raw quality index, for a themed item button that
-- is not a gear slot (the Modern WoW loot rows). Colour and threshold follow
-- the Modern WoW Character slots exactly: above M.qualityLimit the themed
-- border colour, otherwise the plain border, which hides the glow.
function U.SetItemQualityGlow(button, quality)
  quality = tonumber(quality)
  local color = M.slotBorder.plain
  if quality and quality > M.qualityLimit then
    color = U.ItemQualityBorderColor(quality) or M.slotBorder.plain
  end
  return U.SetGearQualityGlow(button, color)
end

-- ---------------------------------------------------------------------------
-- Styling
--
-- The stock art is stripped the way pfUI strips it: the button's own
-- NormalTexture is the white slot ring, so it is cleared through the named
-- region as well as the setter (rendering.native_texture_strip_requires_alpha
-- says a native region can survive Hide() and SetTexture alone).
-- ---------------------------------------------------------------------------
-- The count region this component drives.
--
-- The player-bag template's stock Count region draws correctly, so retain it.
-- The bank template's region produced no visible count, so main-pane counts are
-- placed on a raised child frame instead, using the same proven text-layer
-- pattern as action-bar cooldown text and unit-frame labels. Keeping the bank
-- button template itself preserves its native click, drag and tooltip logic.
--
-- That layer is measured correct -- shown, opaque, anchored -- but the main
-- pane still shows no quantity, because this client supplies none: probe
-- bankslotcount found GetContainerItemInfo(-1, slot) returning count 0 for
-- every occupied slot, including single items that answer 1 in a carried bag,
-- and GetInventoryItemCount answering 0 for the bank inventory slots. The
-- native bank window has the same gap with no addon loaded. Purchased bank
-- bags 5..10 are ordinary containers and report counts normally. See
-- knowledge.json / bank.stack_count_region_not_visible. The value the layer is
-- given for the main pane is derived in modules/bankcount.lua, which answers
-- nil rather than a quantity it cannot stand behind.
local function EnsureSlotCount(button, name, restyle, raised)
  local region = U.G(name .. "Count")

  if raised then
    U.HideRegion(region)

    local layer = CreateFrame("Frame", nil, button)
    pcall(layer.SetAllPoints, layer, button)
    pcall(layer.EnableMouse, layer, false)
    local levelOk, level = pcall(button.GetFrameLevel, button)
    if levelOk and tonumber(level) then
      pcall(layer.SetFrameLevel, layer, level + 10)
    end

    button.uuiCountLayer = layer

    -- Matched to the stock region rather than styled independently, so the
    -- main pane's quantity is the same glyph in the same place as the one a
    -- carried bag and a purchased bank bag draw. Those keep the client's own
    -- NumberFontNormal at its native height: the restyle below asks for
    -- M.fontSize.small and this client does not apply it to a stock region,
    -- so a label built from the shared token would be visibly smaller than
    -- every neighbouring slot.
    --
    -- The font is therefore copied from this button's own stock region -- three
    -- scalars read once at binding, never a retained native object -- and
    -- applied directly instead of through U.SetFont, which would enrol the
    -- label in the addon font system that the stock regions sit outside of and
    -- let the two drift apart on the next font change.
    local countFont, countSize, countFlags
    if region then
      local fontOk, path, height, flags = pcall(region.GetFont, region)
      if fontOk and type(path) == "string" and path ~= "" then
        countFont, countSize, countFlags = path, tonumber(height), flags
      end
    end

    local created, label = pcall(layer.CreateFontString, layer, nil, "OVERLAY",
                                 "NumberFontNormal")
    if not created or not label then
      created, label = pcall(layer.CreateFontString, layer, nil, "OVERLAY")
    end
    button.uuiCount = (created and label) or nil

    if button.uuiCount then
      if countFont and countSize then
        -- Flags round-trip from GetFont, so a value this client reports but
        -- will not accept back falls through to the plain two-argument form
        -- and finally to whatever NumberFontNormal already gave the label.
        local ok = pcall(button.uuiCount.SetFont, button.uuiCount,
                         countFont, countSize, countFlags)
        if not ok then
          pcall(button.uuiCount.SetFont, button.uuiCount, countFont, countSize)
        end
      end
      pcall(button.uuiCount.SetTextColor, button.uuiCount,
            M.Unpack(M.color.text))
      pcall(function()
        button.uuiCount:SetPoint("BOTTOMRIGHT", layer, "BOTTOMRIGHT", -3, 3)
      end)
    end
  elseif region then
    button.uuiCount = region
    if restyle then
      -- A previous style pass may have taken the region out of the render.
      pcall(region.SetAlpha, region, 1)
      U.SetFont(region, M.fontSize.small)
      pcall(region.SetTextColor, region, M.Unpack(M.color.text))
      -- fonts.stretched_justification_ignored: the stock region is stretched
      -- across the button and justified into its corner, which is the pattern
      -- that record says can be ignored here. Anchor it to the one corner.
      pcall(function()
        region:ClearAllPoints()
        region:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -3, 3)
      end)
      pcall(region.SetJustifyH, region, "RIGHT")
    end
  else
    button.uuiCount = U.CreateLabel(button, {
      size = M.fontSize.small,
      color = M.color.text,
      inherits = "GameFontNormalSmall",
    })
    if button.uuiCount then
      pcall(function()
        button.uuiCount:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -3, 3)
      end)
    end
  end

  if button.uuiCount then pcall(button.uuiCount.Hide, button.uuiCount) end
end

function U.StyleItemSlot(button, name, raisedCount)
  if not button then return end
  local edge = U.BorderSize()

  local classic = type(U.ThemeStyleUsesNativeChrome) == "function" and
                  U.ThemeStyleUsesNativeChrome()
  button.uuiClassicItemSlot = classic and true or false

  if classic then
    -- The button was created from the client's real container/bag-slot
    -- template. Its NormalTexture keeps the stock button's original 32px
    -- geometry, which becomes a second small square inside UnrealUI's larger
    -- unified slot. Remove only that redundant layer; highlight, pushed, icon,
    -- count, click/drag and tooltip behavior remain owned by the template.
    pcall(button.SetNormalTexture, button, "")
    U.HideRegion(U.G(name .. "NormalTexture"))
    -- The Classic slot face is painted at BACKGROUND (CLASSIC_FACE_LAYER in
    -- modules/actionbar.lua) because this client's face art is not clear
    -- through the middle and dims an icon it covers. Pin the item icon to
    -- BORDER rather than trusting the container template to declare it there:
    -- BORDER is above the face and still below the template's ARTWORK count,
    -- so the stack number stays readable. Vanilla's own ItemButtonTemplate
    -- already uses BORDER, so this is a no-op wherever that holds here.
    local slotIcon = U.G(name .. "IconTexture")
    if slotIcon then pcall(slotIcon.SetDrawLayer, slotIcon, "BORDER") end
    -- Classic keeps the template's own count exactly where the client puts
    -- it; only its value is driven, from U.UpdateItemSlot.
    EnsureSlotCount(button, name, false, raisedCount)
    U.CreateBackdrop(button, {
      background = { 0, 0, 0, 0 },
      border = M.slotBorder.plain,
    })
    return
  end

  pcall(button.SetNormalTexture, button, "")
  U.HideRegion(U.G(name .. "NormalTexture"))

  U.CreateBackdrop(button, {
    background = { 0.10, 0.10, 0.10, 0.60 },
    border = M.color.border,
  })

  local icon = U.G(name .. "IconTexture")
  if icon then
    pcall(icon.SetTexCoord, icon, 0.08, 0.92, 0.08, 0.92)
    pcall(function()
      icon:ClearAllPoints()
      icon:SetPoint("TOPLEFT", button, "TOPLEFT", edge, -edge)
      icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -edge, edge)
    end)
  end

  EnsureSlotCount(button, name, true, raisedCount)

  local hlOk, highlight = pcall(button.GetHighlightTexture, button)
  if hlOk and highlight then
    pcall(highlight.SetTexture, highlight, 0.5, 0.5, 0.5, 0.4)
  end

  local pushOk, pushed = pcall(button.GetPushedTexture, button)
  if pushOk and pushed then
    pcall(pushed.SetTexture, pushed, 0.5, 0.5, 0.5, 0.4)
  end
end

-- Square Modern WoW container face used by the bag family
-- (modules/bagdesign.lua), under modern-wow and, when the bag design is on,
-- classic-wow. The underlying item button remains the interaction owner; this
-- only replaces its flat fill with the dark-grey slot face and lays the thin
-- grey rim above the icon. Quality edges, counts, cooldowns and native button
-- states remain; hover/pressed take the shared grey wash in both themes.
-- Item slots wear WoW Forever's frames (M.modernWow.bags.itemSlot); `header`
-- marks an icon-row button, which keeps the slot face and rim.
function U.StyleModernWowContainerSlot(button, size, header)
  if not button then return false end
  if U.GetActiveThemeStyle() ~= "modern-wow" and
     not (type(U.ModernWowBagFamilyActive) == "function" and
          U.ModernWowBagFamilyActive()) then
    return false
  end

  local token = M.modernWow and M.modernWow.bags and M.modernWow.bags.slot
  if not token or not token.background or not token.frame then return false end
  local forever = not header and M.modernWow.bags.itemSlot or nil

  local state = button.uuiModernWowContainerSlot
  if type(state) ~= "table" then
    local okBackground, background =
      pcall(button.CreateTexture, button, nil, "BACKGROUND")
    -- ARTWORK keeps the rim over the native item icon but below the shared
    -- OVERLAY quality edges, count and favourite marker.
    local okFrame, rim = pcall(button.CreateTexture, button, nil, "ARTWORK")
    if not okBackground or not okFrame or not background or not rim then
      return false
    end

    if forever then
      local fill = forever.fill
      pcall(background.SetTexture, background, M.texture.plain)
      pcall(background.SetVertexColor, background, fill[1], fill[2], fill[3],
            fill[4])
      pcall(rim.SetTexture, rim, forever.texture)
    else
      pcall(background.SetTexture, background, token.background)
      pcall(rim.SetTexture, rim, token.frame)
      local c = token.frameColor
      if c then pcall(rim.SetVertexColor, rim, c[1], c[2], c[3], c[4] or 1) end
    end
    state = { background = background, frame = rim, forever = forever }
    button.uuiModernWowContainerSlot = state
  end

  size = tonumber(size)
  if not size and button.GetWidth then
    local ok, value = pcall(button.GetWidth, button)
    if ok then size = tonumber(value) end
  end
  size = size or M.slot.size
  local bed, rim = size + (token.grow or 0), size + (token.grow or 0)
  if state.forever then
    -- The fill stays inside the frame's chamfered corners.
    bed, rim = size - 2, size * state.forever.border
  end

  pcall(function()
    for texture, side in pairs({ [state.background] = bed,
                                 [state.frame] = rim }) do
      texture:ClearAllPoints()
      texture:SetWidth(side)
      texture:SetHeight(side)
      texture:SetPoint("CENTER", button, "CENTER", 0, 0)
      texture:Show()
    end
  end)

  -- Classic's item styling keeps the template's stock hover art; give both
  -- themes the same grey wash U.StyleItemSlot uses for modern slots.
  local hlOk, highlight = pcall(button.GetHighlightTexture, button)
  if hlOk and highlight then
    pcall(highlight.SetTexture, highlight, 0.5, 0.5, 0.5, 0.4)
  end
  local pushOk, pushed = pcall(button.GetPushedTexture, button)
  if pushOk and pushed then
    pcall(pushed.SetTexture, pushed, 0.5, 0.5, 0.5, 0.4)
  end

  -- Keep the explicit quality outline, but make the old flat bed transparent.
  U.SetBackgroundColor(button, 0, 0, 0, 0)
  return true
end

-- Shows an item slot's rarity/state colour. Modern WoW container slots show
-- it the way the themed Character window does -- the shared quality glow
-- (blue fully opaque) with no flat outline; every other slot tints its flat
-- outline. Used by the bag, the bank and the saved-bank view alike.
--
-- `quality` is the item's 0-6 index when known. The glow is tuned against
-- the border palette (U.ItemQualityBorderColor), not the client's text
-- colours the flat outline uses: only that rare blue gets the Character
-- window's full-opacity pass and boost. Quest and empty colours pass through.
-- WoW Forever's quality frame: WhiteIconFrame over the button, tinted.
local function SetSlotQualityFrame(button, state, color)
  local frame = state.quality
  if not U.GearBorderIsRare(color) then
    if frame then pcall(frame.Hide, frame) end
    return
  end
  if not frame then
    local ok, texture = pcall(button.CreateTexture, button, nil, "OVERLAY")
    if not ok or not texture then return end
    pcall(texture.SetTexture, texture, state.forever.quality)
    pcall(texture.SetAllPoints, texture, button)
    state.quality, frame = texture, texture
  end
  U.SetColor(frame, color[1], color[2], color[3], 1)
  pcall(frame.Show, frame)
end

function U.SetItemSlotRarity(button, color, quality)
  if not button or not color then return end
  if button.uuiModernWowContainerSlot then
    quality = tonumber(quality)
    if quality and quality > M.qualityLimit and
       color ~= M.slotBorder.quest and U.GearBorderIsRare(color) then
      color = U.ItemQualityBorderColor(quality) or color
    end
    U.SetBorderColor(button, 0, 0, 0, 0)
    local state = button.uuiModernWowContainerSlot
    if state.forever then
      SetSlotQualityFrame(button, state, color)
    else
      U.SetGearQualityGlow(button, color)
    end
  else
    U.SetBorderColor(button, color[1], color[2], color[3], color[4] or 1)
  end
end

-- Equipped-bag controls use their explicit UnrealUI border as the complete
-- Modern hover state. Keep this opt-in so ordinary item slots retain their
-- existing hover fill, and leave Classic's native state artwork untouched.
function U.UseBorderOnlyItemSlotHover(button)
  if not button or U.ThemeStyleUsesNativeChrome() then return end

  local highlightOk, highlight = pcall(button.GetHighlightTexture, button)
  if highlightOk and highlight then U.HideRegion(highlight) end
  pcall(button.SetHighlightTexture, button, "")
end

-- ---------------------------------------------------------------------------
-- Creation
--
-- WORKING_SOURCE recipe from UnrealPfUI/modules/bags.lua: the parent frame
-- carries SetID(bag), the button is a stock item-button template with
-- SetID(slot), and the template's own OnClick/OnDrag/OnEnter scripts are left
-- untouched -- click, pickup and tooltip are whatever those do with the
-- (parent bag, own slot) identity. Bank container -1 uses the bank template,
-- which is the same distinction pfUI makes (its bags.lua:379).
-- ---------------------------------------------------------------------------
function U.ItemSlotTemplate(bag)
  if tonumber(bag) == -1 then return "BankItemButtonGenericTemplate" end
  return "ContainerFrameItemButtonTemplate"
end

-- Whether the bank template was found missing once already, so the fallback is
-- reported to the player one time instead of once per slot.
local bankTemplateReported = false

function U.HideItemCompare()
  local i
  for i = 1, 2 do
    local tooltip = U.G("ShoppingTooltip" .. i)
    if tooltip then pcall(tooltip.Hide, tooltip) end
  end
end

-- Shared comparison renderer for any hover surface that can identify the item
-- link. Bag slots, below, resolve it from their container coordinates; native
-- quest reward buttons resolve it through modules/itemprice.lua's guarded
-- quest-link adapter. Both paths render the same ShoppingTooltip frames.
function U.ShowItemCompare(link)
  U.HideItemCompare()

  local worn = U.compare.Worn(link)
  local anchor = U.G("GameTooltip")
  if not anchor then return end

  local previous = anchor
  local i
  for i = 1, table.getn(worn) do
    local inventorySlot, wornLink = worn[i].slot, worn[i].link
    local name = "ShoppingTooltip" .. i
    local tooltip = U.G(name)
    if tooltip and type(tooltip.SetInventoryItem) == "function" then
      -- Provisional anchor only: a frame has to be positioned before it can
      -- be populated and measured. modules/tooltip.lua does the real
      -- placement once every frame in this comparison is sized, because
      -- whether this chain fits to the left of the item tooltip at all
      -- depends on where the item tooltip ended up on screen.
      pcall(tooltip.SetOwner, tooltip, anchor, "ANCHOR_NONE")
      pcall(tooltip.ClearAllPoints, tooltip)
      pcall(tooltip.SetPoint, tooltip, "BOTTOMRIGHT", previous,
            "BOTTOMLEFT", -3, 0)

      local setOk, populated = pcall(tooltip.SetInventoryItem, tooltip,
                                     "player", inventorySlot)
      if setOk and populated then
        -- Rarity colour before the heading is inserted: the shift below
        -- copies each row's colour along with its text, so line 1's colour
        -- travels with the name to the row it ends up on.
        if type(U.ColorCompareTooltipItemName) == "function" then
          U.ColorCompareTooltipItemName(name, wornLink)
        end
        -- SetInventoryItem does not add CURRENTLY_EQUIPPED. modules/
        -- tooltip.lua inserts it as the tooltip's own first line, shifting
        -- the native item lines down rather than appending an addon row.
        if type(U.ShowCompareTooltipHeader) == "function" then
          pcall(U.ShowCompareTooltipHeader, tooltip, name)
        end
        -- modules/tooltip.lua owns ShoppingTooltip styling for every native
        -- and addon-driven comparison path.
        pcall(tooltip.Show, tooltip)
        previous = tooltip
      end
    end
  end

  -- Both frames are populated and sized, so the side they belong on can be
  -- decided against the item tooltip's actual position rather than assumed.
  if type(U.PositionItemCompare) == "function" then
    pcall(U.PositionItemCompare)
  end
end

local function ShowBagItemCompare(bag, slot)
  local linkOk, link = pcall(GetContainerItemLink, bag, slot)
  if not linkOk then link = nil end
  U.ShowItemCompare(link)
end

function U.CreateItemSlot(parent, name, bag, slot)
  local template = U.ItemSlotTemplate(bag)

  local ok, button = pcall(CreateFrame, "Button", name, parent, template)

  -- The bank template has no compact record on this client at all (see
  -- knowledge.json / bank.api_contract_unverified). If it is not there, the
  -- container template is: it is what every bag slot in this addon already
  -- runs on, and Vanilla's container API addresses the bank as container -1
  -- like any other bag. Degrading to it keeps the window usable instead of
  -- drawing an empty grid.
  if (not ok or not button) and template ~= "ContainerFrameItemButtonTemplate" then
    if not bankTemplateReported then
      bankTemplateReported = true
      U.Print(U.L("BANK_SLOT_TEMPLATE_FALLBACK", template))
    end
    template = "ContainerFrameItemButtonTemplate"
    ok, button = pcall(CreateFrame, "Button", name, parent, template)
  end

  if not ok or not button then
    U.Error("itemslot: " .. template .. " unavailable; slot " ..
            bag .. "/" .. slot .. " not created")
    return nil
  end

  button:SetID(slot)
  -- Empty-stack default for the stock stack-split path, in case the button is
  -- clicked before U.UpdateItemSlot has run on it for the first time.
  button.count = 0
  U.StyleItemSlot(button, name,
                  template == "BankItemButtonGenericTemplate")

  -- The stock template owns the primary item tooltip. These post-hooks run
  -- after it has populated GameTooltip, then place the equipped counterpart(s)
  -- to its left. They preserve the template's click, pickup and drag behavior.
  -- modules/itemprice.lua places its owned price panel after the stock tooltip
  -- is populated. It identifies the item from this button rather than from the
  -- tooltip because replacing a GameTooltip method does not persist on this
  -- client (see that file).
  U.PostHookScript(button, "OnEnter", function()
    -- The slot's own quality index, not a link: GetContainerItemInfo already
    -- reports it and needs no item-cache row to do so.
    if type(U.ColorTooltipItemName) == "function" then
      local _, _, _, quality = U.ContainerSlotInfo(bag, slot)
      U.ColorTooltipItemName(nil, quality)
    end
    if type(U.ShowItemPrice) == "function" then U.ShowItemPrice(bag, slot) end
    ShowBagItemCompare(bag, slot)
  end)
  U.PostHookScript(button, "OnLeave", function()
    if type(U.ClearTooltipItemName) == "function" then
      U.ClearTooltipItemName()
    end
    if type(U.HideItemPrice) == "function" then U.HideItemPrice() end
    U.HideItemCompare()
  end)

  -- ContainerFrame_UpdateCooldown resolves the cooldown by frame name. The
  -- container template ships one; the bank template does not, so it gets the
  -- same child under the name that function looks for (pfUI does the same).
  if template == "BankItemButtonGenericTemplate" and
     not U.G(name .. "Cooldown") then
    pcall(function()
      local cd = CreateFrame("Model", name .. "Cooldown", button,
                             "CooldownFrameTemplate")
      cd:SetAllPoints(button)
    end)
  end

  return button
end

-- ---------------------------------------------------------------------------
-- Favourite marker
--
-- The star modules/bagfavorites.lua puts on a marked bag item. It lives here
-- because it is item-slot chrome, not favourite bookkeeping: the same rule
-- that moved the count region and the rarity border into this shared
-- component (.claude/rules/unreal-ui-design.md, "add the smallest central
-- reusable component first").
--
-- Built on the raised-child-frame pattern EnsureSlotCount already uses above,
-- and that modules/unitframes.lua uses for its own leader star: a texture put
-- straight on the button competes with the template's icon and count for draw
-- order, whereas a child Frame at a higher frame level is the arrangement this
-- client has been confirmed to honour. Created on first use so a slot that is
-- never favourited costs nothing.
--
-- Accent-tinted, per the design system: a favourite is unrealUI's own
-- checked/marked state, not game-state information like quality or health.
-- ---------------------------------------------------------------------------
local FAVORITE_STAR_SIZE = 12

local function EnsureFavoriteStar(button)
  if button.uuiFavoriteStar then return button.uuiFavoriteStar end
  if type(button.GetFrameLevel) ~= "function" then return nil end

  local ok, layer = pcall(CreateFrame, "Frame", nil, button)
  if not ok or not layer then return nil end

  pcall(layer.SetWidth, layer, FAVORITE_STAR_SIZE)
  pcall(layer.SetHeight, layer, FAVORITE_STAR_SIZE)
  pcall(layer.EnableMouse, layer, false)
  -- Inside the slot's own top-right corner rather than straddling it: bag
  -- slots sit three units apart, so a star hanging outside would overlap the
  -- neighbouring item. Inset by the border width so it lands on the item icon
  -- and not on the slot's rarity outline, which is what the icon is inset by
  -- in U.StyleItemSlot above.
  local edge = U.BorderSize()
  pcall(layer.SetPoint, layer, "TOPRIGHT", button, "TOPRIGHT", -edge, -edge)

  local levelOk, level = pcall(button.GetFrameLevel, button)
  if levelOk and tonumber(level) then
    -- Above the raised count layer (+10) so the two cannot trade places; they
    -- occupy opposite corners, but the ordering should not depend on that.
    pcall(layer.SetFrameLevel, layer, level + 15)
  end

  local iconOk, icon = pcall(layer.CreateTexture, layer, nil, "OVERLAY")
  if not iconOk or not icon then return nil end

  pcall(icon.SetAllPoints, icon, layer)
  pcall(icon.SetTexture, icon, M.texture.favoriteIcon)
  U.SetColor(icon, M.color.accent[1], M.color.accent[2], M.color.accent[3], 1)

  pcall(layer.Hide, layer)
  button.uuiFavoriteStar = layer
  button.uuiFavoriteState = false
  return layer
end

-- `favorite` nil/false hides the star without building one, so the common case
-- of an unmarked slot never creates a frame.
function U.SetItemSlotFavorite(button, favorite)
  if not button then return end

  if not favorite then
    if button.uuiFavoriteStar and button.uuiFavoriteState ~= false then
      button.uuiFavoriteState = false
      pcall(button.uuiFavoriteStar.Hide, button.uuiFavoriteStar)
    end
    return
  end

  local layer = EnsureFavoriteStar(button)
  if not layer or button.uuiFavoriteState == true then return end

  button.uuiFavoriteState = true
  -- rendering.parent_alpha_not_propagated: show the layer explicitly rather
  -- than relying on the slot it hangs off.
  pcall(layer.SetAlpha, layer, 1)
  pcall(layer.Show, layer)
end

-- The tick on an item chosen for bulk send (core/bulkmail.lua): an accent wash
-- over the slot and an accent-filled checked square. Created on first use.
function U.SetItemSlotMailTick(button, ticked)
  if not button then return end
  local layer = button.uuiMailTick
  if not ticked then
    if layer then pcall(layer.Hide, layer) end
    return
  end
  if not layer then
    local ok
    ok, layer = pcall(CreateFrame, "Frame", nil, button)
    if not ok or not layer then return end
    pcall(layer.SetAllPoints, layer, button)
    pcall(layer.EnableMouse, layer, false)
    local levelOk, level = pcall(button.GetFrameLevel, button)
    if levelOk and tonumber(level) then
      pcall(layer.SetFrameLevel, layer, level + 16)
    end
    local accent = M.color.accent
    local wash = layer:CreateTexture(nil, "BACKGROUND")
    wash:SetTexture(M.texture.plain)
    wash:SetVertexColor(accent[1], accent[2], accent[3], 0.25)
    wash:SetAllPoints(layer)
    local box = layer:CreateTexture(nil, "ARTWORK")
    box:SetTexture(M.texture.plain)
    box:SetVertexColor(accent[1], accent[2], accent[3], 1)
    box:SetWidth(14)
    box:SetHeight(14)
    box:SetPoint("TOPLEFT", layer, "TOPLEFT", 1, -1)
    local check = layer:CreateTexture(nil, "OVERLAY")
    check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    check:SetWidth(18)
    check:SetHeight(18)
    check:SetPoint("CENTER", box, "CENTER", 0, 0)
    button.uuiMailTick = layer
  end
  pcall(layer.SetAlpha, layer, 1)
  pcall(layer.Show, layer)
end

-- Retail's junk-sale marker, shared by every bag theme. A raised child keeps
-- it above the stock item icon and themed slot rim without taking mouse input.
local function EnsureJunkCoin(button)
  if button.uuiJunkCoin then return button.uuiJunkCoin end
  local token = M.junkCoin
  if not token or not token.texture or
     type(button.GetFrameLevel) ~= "function" then return nil end

  local ok, layer = pcall(CreateFrame, "Frame", nil, button)
  if not ok or not layer then return nil end
  pcall(layer.EnableMouse, layer, false)

  local levelOk, level = pcall(button.GetFrameLevel, button)
  if levelOk and tonumber(level) then
    pcall(layer.SetFrameLevel, layer, level + 20)
  end

  local iconOk, icon = pcall(layer.CreateTexture, layer, nil, "OVERLAY")
  if not iconOk or not icon then return nil end
  pcall(icon.SetAllPoints, icon, layer)
  pcall(icon.SetTexture, icon, token.texture)

  pcall(layer.Hide, layer)
  button.uuiJunkCoin = layer
  button.uuiJunkCoinState = false
  return layer
end

local function SizeJunkCoin(button, layer)
  local token = M.junkCoin
  local size = M.slot.size
  local ok, width = pcall(button.GetWidth, button)
  width = ok and tonumber(width) or nil
  if width and width > 0 then size = width end
  local scale = size / token.sourceSlot

  pcall(layer.SetWidth, layer, token.width * scale)
  pcall(layer.SetHeight, layer, token.height * scale)
  pcall(layer.ClearAllPoints, layer)
  pcall(layer.SetPoint, layer, "TOPLEFT", button, "TOPLEFT",
        token.x * scale, token.y * scale)
end

function U.SetItemSlotJunk(button, junk)
  if not button then return end
  if not junk then
    if button.uuiJunkCoin and button.uuiJunkCoinState ~= false then
      button.uuiJunkCoinState = false
      pcall(button.uuiJunkCoin.Hide, button.uuiJunkCoin)
    end
    return
  end

  local layer = EnsureJunkCoin(button)
  if not layer then return end
  SizeJunkCoin(button, layer)
  if button.uuiJunkCoinState == true then return end

  button.uuiJunkCoinState = true
  pcall(layer.SetAlpha, layer, 1)
  pcall(layer.Show, layer)
end

-- A specialty bag's faded picture on its empty slot (U.BagGhostIcon). BORDER is
-- over every theme's slot face and under the rim, quality edges and count.
-- nil hides it; the region is built on the first slot that needs one.
function U.SetItemSlotGhost(button, texture)
  if not button or button.uuiGhostTexture == texture then return end

  local ghost = button.uuiGhost
  if not ghost then
    local ok, region = pcall(button.CreateTexture, button, nil, "BORDER")
    if not ok or not region then return end
    ghost = region
    local edge = U.BorderSize()
    pcall(ghost.SetPoint, ghost, "TOPLEFT", button, "TOPLEFT", edge, -edge)
    pcall(ghost.SetPoint, ghost, "BOTTOMRIGHT", button, "BOTTOMRIGHT",
          -edge, edge)
    pcall(ghost.SetTexCoord, ghost, 0.1, 0.9, 0.1, 0.9)
    button.uuiGhost = ghost
  end

  button.uuiGhostTexture = texture
  if texture then
    pcall(ghost.SetTexture, ghost, texture)
    U.StyleBagGhost(ghost, texture)
    pcall(ghost.Show, ghost)
  else
    pcall(ghost.Hide, ghost)
  end
end

-- ---------------------------------------------------------------------------
-- Quest-starter marker
--
-- ITEM_STARTS_QUEST is the client's localized tooltip line for an item that
-- begins a quest. Each distinct item link is scanned once through a private
-- tooltip, budgeted across ticks so opening a full merged bag never populates
-- dozens of tooltips in one frame. The result is immutable item metadata, so
-- the link is the cache key. Ported from pandaUI's core/itemslot.lua
-- (WORKING_SOURCE; ITEM_STARTS_QUEST has no compact record on this client, so
-- the English line is the fallback if the global is absent).
-- ---------------------------------------------------------------------------
local QS = {
  name = "UnrealUIQuestStarterScanner",
  update = "itemslot.quest-starter-scan",
  fallback = "Begins a Quest",
  maxLines = 30,
  retryLimit = 3,
  -- Capped like core/itemcategory.lua's IC.cache: starts over past the limit.
  cache = {},
  cacheCount = 0,
  cacheLimit = 4000,
  queued = {},
  queue = {},
  head = 1,
  tail = 0,
  running = false,
}

local function EnsureQuestStarterMark(button)
  if button.uuiQuestStarterMark then return button.uuiQuestStarterMark end
  local token = M.questStarter
  if not token or not token.texture or
     type(button.GetFrameLevel) ~= "function" then return nil end

  local ok, layer = pcall(CreateFrame, "Frame", nil, button)
  if not ok or not layer then return nil end
  pcall(layer.EnableMouse, layer, false)

  local levelOk, level = pcall(button.GetFrameLevel, button)
  if levelOk and tonumber(level) then
    -- Above the count, favourite and junk markers; never an input surface.
    pcall(layer.SetFrameLevel, layer, level + 25)
  end

  local iconOk, icon = pcall(layer.CreateTexture, layer, nil, "OVERLAY")
  if not iconOk or not icon then return nil end
  pcall(icon.SetAllPoints, icon, layer)
  pcall(icon.SetTexture, icon, token.texture)
  if token.texCoord then
    pcall(icon.SetTexCoord, icon, token.texCoord[1], token.texCoord[2],
          token.texCoord[3], token.texCoord[4])
  end

  pcall(layer.Hide, layer)
  button.uuiQuestStarterMark = layer
  button.uuiQuestStarterState = false
  return layer
end

local function SizeQuestStarterMark(button, layer)
  local token = M.questStarter
  local size = token.sourceSlot
  local ok, width = pcall(button.GetWidth, button)
  width = ok and tonumber(width) or nil
  if width and width > 0 then size = width end
  local scale = size / token.sourceSlot

  pcall(layer.SetWidth, layer, token.width * scale)
  pcall(layer.SetHeight, layer, token.height * scale)
  pcall(layer.ClearAllPoints, layer)
  pcall(layer.SetPoint, layer, "BOTTOMRIGHT", button, "BOTTOMRIGHT",
        -token.inset * scale, token.inset * scale)
end

function U.SetItemSlotQuestStarter(button, startsQuest)
  if not button then return end
  if not startsQuest then
    if button.uuiQuestStarterMark and button.uuiQuestStarterState ~= false then
      button.uuiQuestStarterState = false
      pcall(button.uuiQuestStarterMark.Hide, button.uuiQuestStarterMark)
    end
    return
  end

  local layer = EnsureQuestStarterMark(button)
  if not layer then return end
  SizeQuestStarterMark(button, layer)
  if button.uuiQuestStarterState == true then return end

  button.uuiQuestStarterState = true
  pcall(layer.SetAlpha, layer, 1)
  pcall(layer.Show, layer)
end

-- The bank's main slots are inventory slots (the same mapping
-- modules/bagcustomcategories.lua reads). nil means the tooltip had nothing
-- yet, so the scan is retried; false means a definitive "does not start one".
local function ReadQuestStarterLine(tip, bag, slot)
  local okSet
  if bag == -1 then
    local okSlot, invSlot = pcall(BankButtonIDToInvSlotID, slot)
    okSet = okSlot and invSlot and
            pcall(tip.SetInventoryItem, tip, "player", invSlot)
  else
    okSet = pcall(tip.SetBagItem, tip, bag, slot)
  end
  if not okSet then return nil end

  local countOk, count = pcall(tip.NumLines, tip)
  count = countOk and tonumber(count) or 0
  if count < 2 then return nil end
  if count > QS.maxLines then count = QS.maxLines end

  local starts = U.G("ITEM_STARTS_QUEST")
  if type(starts) ~= "string" or starts == "" then starts = QS.fallback end

  local line
  for line = 2, count do
    local text = U.TooltipRegionText(U.G(QS.name .. "TextLeft" .. line))
    if text and string.find(text, starts, 1, true) then return true end
  end
  return false
end

local function StopQuestStarterScan()
  if not QS.running then return end
  QS.running = false
  U.UnregisterUpdate(QS.update)
end

local function ProcessQuestStarterScan()
  if QS.head > QS.tail then
    QS.head, QS.tail = 1, 0
    StopQuestStarterScan()
    return
  end

  local entry = QS.queue[QS.head]
  QS.queue[QS.head] = nil
  QS.head = QS.head + 1
  if not entry then return end
  QS.queued[entry.link] = nil

  local source
  local button
  for button in pairs(entry.buttons) do
    if button.uuiQuestStarterLink == entry.link then
      local current = U.ContainerSlotLink(button.uuiQuestStarterBag,
                                          button.uuiQuestStarterSlot)
      if current == entry.link then source = button break end
    end
  end

  local result
  if source then
    if not QS.scanner then
      QS.scanner = U.CreateScannerTooltip(QS.name, UIParent)
    end
    result = U.ScanWithTooltip(QS.scanner, ReadQuestStarterLine,
                               source.uuiQuestStarterBag,
                               source.uuiQuestStarterSlot)
  end

  if result ~= nil then
    if QS.cache[entry.link] == nil then
      if QS.cacheCount >= QS.cacheLimit then
        QS.cache, QS.cacheCount = {}, 0
      end
      QS.cacheCount = QS.cacheCount + 1
    end
    QS.cache[entry.link] = result and true or false
  elseif source and (entry.attempts or 0) + 1 < QS.retryLimit then
    entry.attempts = (entry.attempts or 0) + 1
    QS.tail = QS.tail + 1
    QS.queue[QS.tail] = entry
    QS.queued[entry.link] = entry
  end

  for button in pairs(entry.buttons) do
    if button.uuiQuestStarterLink == entry.link then
      U.SetItemSlotQuestStarter(button, result == true)
    end
  end

  if QS.head > QS.tail then
    QS.head, QS.tail = 1, 0
    StopQuestStarterScan()
  end
end

local function QueueQuestStarterScan(button, bag, slot, link)
  button.uuiQuestStarterBag = bag
  button.uuiQuestStarterSlot = slot
  button.uuiQuestStarterLink = link

  if type(link) ~= "string" or link == "" then
    U.SetItemSlotQuestStarter(button, false)
    return
  end

  local cached = QS.cache[link]
  if cached ~= nil then
    U.SetItemSlotQuestStarter(button, cached)
    return
  end

  U.SetItemSlotQuestStarter(button, false)
  local entry = QS.queued[link]
  if entry then
    entry.buttons[button] = true
    return
  end

  entry = { link = link, buttons = {} }
  entry.buttons[button] = true
  QS.tail = QS.tail + 1
  QS.queue[QS.tail] = entry
  QS.queued[link] = entry

  if not QS.running then
    QS.running = true
    U.RegisterUpdate(QS.update, 0, ProcessQuestStarterScan)
  end
end

-- ---------------------------------------------------------------------------
-- Gear advisor arrow
--
-- core/gearadvisor.lua decides; this draws its verdict as unrealQuest draws
-- its reward marks: a green arrow for an upgrade, a red downward arrow for
-- gear no better than what is worn, flush in the slot's bottom-right corner.
-- ---------------------------------------------------------------------------
local function EnsureGearMark(button)
  if button.uuiGearMark then return button.uuiGearMark end
  local token = M.gearAdvisor
  if not token or not token.texture or
     type(button.GetFrameLevel) ~= "function" then return nil end

  local ok, layer = pcall(CreateFrame, "Frame", nil, button)
  if not ok or not layer then return nil end
  pcall(layer.EnableMouse, layer, false)

  local levelOk, level = pcall(button.GetFrameLevel, button)
  if levelOk and tonumber(level) then
    pcall(layer.SetFrameLevel, layer, level + 25)
  end

  local iconOk, icon = pcall(layer.CreateTexture, layer, nil, "OVERLAY")
  if not iconOk or not icon then return nil end
  pcall(icon.SetAllPoints, icon, layer)
  pcall(icon.SetTexture, icon, token.texture)

  pcall(layer.Hide, layer)
  layer.uuiIcon = icon
  button.uuiGearMark = layer
  button.uuiGearState = false
  return layer
end

local function ApplyGearMark(button, verdict)
  local token = M.gearAdvisor
  local cell = verdict and token and token[verdict]
  if not cell then
    if button.uuiGearMark and button.uuiGearState ~= false then
      button.uuiGearState = false
      pcall(button.uuiGearMark.Hide, button.uuiGearMark)
    end
    return
  end

  local layer = EnsureGearMark(button)
  if not layer then return end
  local ok, width = pcall(button.GetWidth, button)
  width = ok and tonumber(width) or M.slot.size
  if width <= 0 then width = M.slot.size end
  if button.uuiGearSize ~= width then
    button.uuiGearSize = width
    local size = math.floor(width * token.share + 0.5)
    pcall(layer.SetWidth, layer, size)
    pcall(layer.SetHeight, layer, size)
    pcall(layer.ClearAllPoints, layer)
    pcall(layer.SetPoint, layer, "BOTTOMRIGHT", button, "BOTTOMRIGHT",
          -token.inset, token.inset)
  end
  if button.uuiGearState == verdict then return end

  button.uuiGearState = verdict
  pcall(layer.uuiIcon.SetTexCoord, layer.uuiIcon, cell[1], cell[2], cell[3], cell[4])
  pcall(layer.SetAlpha, layer, 1)
  pcall(layer.Show, layer)
end

-- Gear, talents or level changed: every open bag and bank slot redraws.
local function GearAdvisorChanged()
  if type(U.MarkBagsDirty) == "function" then U.MarkBagsDirty() end
  if type(U.MarkBankLayoutDirty) == "function" then U.MarkBankLayoutDirty() end
end

local function RequestGearMark(button, bag, slot, link)
  local advisor = U.gearAdvisor
  if not advisor then return end
  if not advisor.uuiItemSlotHooked then
    advisor.uuiItemSlotHooked = true
    advisor.OnChanged(GearAdvisorChanged)
  end
  advisor.Request(button, bag, slot, link, ApplyGearMark)
end

-- ---------------------------------------------------------------------------
-- Update
-- ---------------------------------------------------------------------------
function U.UpdateItemSlotCooldown(bag, button)
  if not button then return end
  local fn = U.G("ContainerFrame_UpdateCooldown")
  if type(fn) == "function" then pcall(fn, bag, button) end
end

function U.UpdateItemSlot(button, bag, slot)
  if not button then return end

  -- Through the shared reader rather than GetContainerItemInfo directly: an
  -- empty slot on this client answers with texture "" instead of nil (see
  -- core/compat.lua), which would give every empty slot an occupied slot's
  -- border colour and hand the stock texture setter a non-nil path.
  local texture, count, locked, quality = U.ContainerSlotInfo(bag, slot)

  pcall(SetItemButtonTexture, button, texture)
  pcall(SetItemButtonCount, button, count)
  pcall(SetItemButtonDesaturated, button, locked, 0.5, 0.5, 0.5)

  -- The stock shift-click stack-split path reads button.count directly
  -- (ContainerFrameItemButton_OnClick passes it to OpenStackSplitFrame, which
  -- compares it against 2 with no nil guard). SetItemButtonCount above is the
  -- call that would normally set it, but it is pcall'd and has no compact
  -- record on this client, so a missing or throwing helper leaves the field
  -- nil and shift-clicking a stack errors inside StackSplitFrame. Assign it
  -- here from the same GetContainerItemInfo result so the field is populated
  -- regardless of whether the helper works. Vanilla's helper stores 0 for an
  -- empty slot, so an absent count matches that rather than staying nil.
  button.count = tonumber(count) or 0

  -- The quantity is then written to the region directly rather than being left
  -- to SetItemButtonCount: that helper resolves the region by frame name and
  -- has no compact record on this client, while the region itself is the one
  -- UnrealPfUI demonstrably drives here. The explicit assignment above keeps
  -- button.count holding the value stock stack-split code reads.
  -- Vanilla shows a quantity only for a real stack, so a single item stays
  -- bare.
  if button.uuiCount then
    local n = tonumber(count)

    -- The main bank pane is the one surface this client reports no quantity
    -- for, so its number is derived instead -- see modules/bankcount.lua. It
    -- answers nil whenever the value is unknown, which leaves the slot bare
    -- rather than showing a number that could be wrong.
    if (not n or n < 2) and type(U.BankSlotStackCount) == "function" then
      n = U.BankSlotStackCount(bag, slot) or n
    end

    local text = (n and n > 1) and tostring(n) or ""
    pcall(button.uuiCount.SetText, button.uuiCount, text)
    if text == "" then
      pcall(button.uuiCount.Hide, button.uuiCount)
    else
      -- Set the final display state after the stock helper so the bank and
      -- player-bag templates receive the same visible stack-count treatment.
      pcall(button.uuiCount.SetAlpha, button.uuiCount, 1)
      pcall(button.uuiCount.Show, button.uuiCount)
    end
  end

  U.SetItemSlotRarity(button,
                      U.ItemSlotBorderColor(bag, slot, texture, quality),
                      quality)

  -- The Classic action-button face deliberately hides the flat backdrop, but
  -- U.SetBackdropShown also hides its four explicit edge textures. Restore
  -- only those edges after tinting them so bag (and shared bank) slots retain
  -- their rarity outline above the native face.
  if button.uuiClassicItemSlot then
    local i
    for i = 1, table.getn(button.uuiEdges or {}) do
      pcall(button.uuiEdges[i].Show, button.uuiEdges[i])
    end
  end

  local link = texture and U.ContainerSlotLink(bag, slot) or nil
  QueueQuestStarterScan(button, bag, slot, link)
  RequestGearMark(button, bag, slot, link)

  U.UpdateItemSlotCooldown(bag, button)
end

-- ---------------------------------------------------------------------------
-- Equipped-bag buttons
--
-- The four swappable bag slots, as a shared component. The recipe lived in
-- modules/bags.lua first and moved here the moment modules/bagbar.lua needed
-- the identical button, per rules/unreal-ui-design.md ("add the smallest
-- central reusable component first"). Only creation, identity and the pickup
-- fallback are shared: each window still styles and lays out its own row.
--
-- WORKING_SOURCE recipe from UnrealPfUI's CreateBagSlots -- a CheckButton on
-- BagSlotButtonTemplate -- with one correction pfUI does not make: the stock
-- template derives its inventory id in its own OnLoad, from the frame name and
-- XML id the client's own bag buttons are declared with, and a CreateFrame'd
-- button has neither. SetID below supplies the id the template reads back.
-- ---------------------------------------------------------------------------

-- Taking a bag back out of its slot.
--
-- Nothing available here can confirm the template's click and drag handlers
-- re-read the corrected id rather than something they kept from OnLoad --
-- query_compat.py has no record of BagSlotButtonTemplate at all, and the
-- client ships no FrameXML to read. Rather than guess at native template
-- internals, the stock scripts are kept and wrapped: they run first, and
-- UnrealUI only steps in when the cursor shows they moved nothing at all.
-- PickupBagFromSlot is documented for this client (OFFICIAL_CLIENT_DOCUMENTATION,
-- Container) and takes exactly the inventory slot 20-23 that
-- ContainerIDToInventoryID returns, so the fallback rests on no assumption the
-- template does not already make, and it is inert wherever the native path
-- already does the work.
--
-- The fallback covers taking a bag *out* and nothing else, which is the one
-- direction where an empty cursor before and after is unambiguous proof that
-- nothing happened. Putting a bag in is deliberately left entirely native: a
-- swap into an occupied slot leaves a different bag on the cursor, so "the
-- cursor still holds something" cannot tell a completed swap from a handler
-- that did nothing, and a fallback firing there would undo the swap it just
-- misread.
--
-- Only a left click falls back. A right click opens the bag rather than
-- unequipping it, and that path can reach a toggle that leaves the cursor
-- untouched -- which would otherwise look exactly like a handler that did
-- nothing.
--
-- A bag that still holds items stays put either way: PickupBagFromSlot itself
-- declines an occupied bag, which is the client's rule and not something this
-- wrapper tries to work around.
local function WrapBagSlotPickup(button, script, inventoryId, leftOnly)
  local original = button:GetScript(script)

  button:SetScript(script, function(a1, a2, a3, a4, a5, a6, a7, a8, a9)
    local hadItem = U.CursorHasItem()
    local mouseButton = U.MouseButton(a1, a2)

    if original then
      original(a1, a2, a3, a4, a5, a6, a7, a8, a9)
    end

    if hadItem or U.CursorHasItem() then return end
    if leftOnly and mouseButton and mouseButton ~= "LeftButton" then return end

    local pickup = U.G("PickupBagFromSlot")
    if type(pickup) == "function" then pcall(pickup, inventoryId) end
  end)
end

-- Creates one equipped-bag button for container id `bag` (1-4). Returns the
-- button, or nil when the client has no such template -- the caller decides
-- whether that is fatal for its row or simply means one fewer control.
--
-- The button carries `slot` (the container id) and `uuiInventoryId` (the
-- paper-doll slot), which is everything a caller needs to refresh or highlight
-- it without resolving either again.
function U.CreateBagSlotButton(parent, name, bag)
  local ok, button = pcall(CreateFrame, "CheckButton", name, parent,
                           "BagSlotButtonTemplate")
  if not ok or not button then
    U.Error("itemslot: BagSlotButtonTemplate unavailable; bag slot " ..
            tostring(bag) .. " not created")
    return nil
  end

  button.slot = bag

  local idOk, inventoryId = pcall(ContainerIDToInventoryID, bag)
  if idOk and tonumber(inventoryId) then
    pcall(button.SetID, button, inventoryId)
    button.uuiInventoryId = inventoryId
    if not button.uuiBagSlotFallback then
      button.uuiBagSlotFallback = true
      WrapBagSlotPickup(button, "OnClick", inventoryId, true)
      WrapBagSlotPickup(button, "OnDragStart", inventoryId, false)
    end
  end

  -- The template registers these in its own OnLoad. Repeating them is
  -- idempotent and costs nothing, and it means a button whose OnLoad gave up
  -- early -- on the id it could not resolve for a CreateFrame'd frame -- still
  -- receives the clicks and drags the wrappers above depend on.
  pcall(button.RegisterForClicks, button, "LeftButtonUp", "RightButtonUp")
  pcall(button.RegisterForDrag, button, "LeftButton")

  return button
end

-- The template's own bag picture is native button artwork, which
-- U.StyleItemSlot deliberately removes with the rest of the stock chrome.
-- Populating the item texture explicitly is also what makes a newly equipped
-- bag appear without recreating the row.
function U.RefreshBagSlotIcon(button)
  if not button or not button.uuiInventoryId then return nil end

  local texture
  local ok, value = pcall(GetInventoryItemTexture, "player",
                          button.uuiInventoryId)
  if ok then texture = value end

  pcall(SetItemButtonTexture, button, texture)
  return texture
end
