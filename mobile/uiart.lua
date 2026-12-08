-- unrealUI :: mobile/uiart.lua
--
-- Mobile client: the shared bronze chrome of every mobile window (quest
-- journal, Spellbook, Talents, Social, Settings, Inventory, Merchant...), one
-- copy in media/Textures/Mobile/ui (ATTRIBUTION.md there). A piece name
-- (Client.MOBILE_JOURNAL SLICES / PIECES, mobile/bags.lua bw.slices) maps to
-- its file here; every window goes through Path, never a copy of the files.
-- File names are lowercase (Android paths are case-sensitive) and start with
-- "mobile-": the client resolves addon textures by basename
-- (textures.addon_paths_resolved_by_basename), so they must stay unique.
-- "mobile-quest-" marks the pieces only the quest journal draws.

if not UnrealUIMobile then return end

local art = {}
UnrealUIMobile.uiArt = art

art.PATH = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\ui\\"
art.BAGS_PATH = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\bags\\"

-- Piece: file name, without extension.
art.FILES = {
  Art_Fade = "mobile-quest-art-fade",
  Button_Dark_L = "mobile-button-dark-l",
  Button_Dark_M = "mobile-button-dark-m", -- 512x128; full-width UVs, 96px art height.
  Button_Dark_R = "mobile-button-dark-r",
  Button_Gold_L = "mobile-button-gold-l",
  Button_Gold_M = "mobile-button-gold-m",
  Button_Gold_R = "mobile-button-gold-r",
  Content_Tile = "mobile-content-tile",
  Description_Divider = "mobile-heading-divider",
  Divider_V = "mobile-divider-vertical",
  Header_Background = "mobile-header-band",
  Header_Count_Arrow = "mobile-header-count-arrow",
  Header_Emblem = "mobile-quest-emblem",
  Header_Separator = "mobile-header-separator",
  List_Tile = "mobile-list-tile",
  Menu_Pointer = "mobile-menu-pointer",
  Menu_Share = "mobile-quest-menu-share",
  More = "mobile-more-button",
  More_Active = "mobile-more-button-active",
  Objective_L = "mobile-quest-objective-l",
  Objective_M = "mobile-quest-objective-m",
  Objective_R = "mobile-quest-objective-r",
  Objective_Target = "mobile-target-mark",
  Row_Normal_L = "mobile-row-normal-l",
  Row_Normal_M = "mobile-row-normal-m",
  Row_Normal_R = "mobile-row-normal-r",
  Row_Selected_L = "mobile-row-selected-l",
  Row_Selected_M = "mobile-row-selected-m",
  Row_Selected_R = "mobile-row-selected-r",
  Search = "mobile-search-button",
  Section_L = "mobile-section-l",
  Section_M = "mobile-section-m",
  Section_R = "mobile-section-r",
  Status_Green_L = "mobile-status-green-l",
  Status_Green_M = "mobile-status-green-m",
  Status_Green_R = "mobile-status-green-r",
  Status_Green_Check = "mobile-status-check",
  Tab_Normal_L = "mobile-tab-normal-l",
  Tab_Normal_M = "mobile-tab-normal-m",
  Tab_Normal_R = "mobile-tab-normal-r",
  Tab_Selected_L = "mobile-tab-selected-l",
  Tab_Selected_M = "mobile-tab-selected-m",
  Tab_Selected_R = "mobile-tab-selected-r",
}

-- The close button of every mobile window: the square red X, its normal cell
-- (299..418 x 529..641) of modern-wow's 128RedButton sheet (512x2048), drawn
-- straight from that sheet (user request, 2026-12-04), no copy here.
-- Path, left, right, top, bottom, sheet width, sheet height: the cell format
-- of Client.MOBILE_JOURNAL.SHARED, which uses this table as its Close.
art.CLOSE = {
  "Interface\\AddOns\\unrealUI\\media\\Textures\\modern-wow\\buttons\\128RedButton",
  299, 418, 529, 641, 512, 2048,
}

-- Puts the close X on `texture`.
function art.SetClose(texture)
  local c = art.CLOSE
  texture:SetTexture(c[1])
  texture:SetTexCoord(c[2] / c[6], c[3] / c[6], c[4] / c[7], c[5] / c[7])
end

-- Full texture path of `piece`, or nil for a piece with no file here.
function art.Path(piece)
  if piece == "Menu_Abandon" then return art.BAGS_PATH .. "Icon_Trash" end
  local file = art.FILES[piece]
  if file then return art.PATH .. file end
  return nil
end
