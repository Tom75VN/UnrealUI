# Shared mobile UI texture attribution

Shared chrome of every mobile window: one copy here, never duplicated per
window. `mobile/uiart.lua` maps each piece name to its file, e.g.
`Tab_Normal_L` -> `mobile-tab-normal-l.tga`, `Header_Background` ->
`mobile-header-band.tga`; `mobile-quest-*` files are drawn only by the quest
journal. The close X is not a file here: every window draws the red X cell
(299..418 x 529..641) of `../../modern-wow/buttons/128RedButton.tga`
(`mobile/uiart.lua` `CLOSE`);
`mobile-frame-border-*` is `mobile/frameborder.lua`.
`mobile-header-separator.tga` (`Header_Separator`, the gold line between a
header's title and subtitle, faded at both ends) is unrealUI's own, drawn by
`tools/make_mobile_header_separator.py`. Names are lowercase
(Android paths are case-sensitive) and unique (the client resolves addon
textures by basename). The tables below still use the piece names, and
their origin notes come from UnrealQuest, where these files are
`UQ_Journal_<piece>.tga`. Scrollbars, search bed, plus/minus and coins are not
copied: they draw unrealUI's own `modern-wow/ui`, `forever-wow/settings`,
`modern-wow/buttons` and `media/icons` files. Origin notes below come from
UnrealQuest.

These textures draw the fullscreen mobile quest journal
(`Quest/MobileJournal.lua`, "Mobile quest journal" in
`Compatibility/ClientAPI.lua`).

`tools/make_mobile_journal_art.py` copies them byte-for-byte from pandaQuest's
`media/Textures/Mobile/Journal` (32-bit RLE type-10 TGAs), renamed
`PQ_Mobile_Journal_` -> `UQ_Journal_`, except `Header_Background` and
`Header_Emblem`, which `tools/make_mobile_journal_header.py` builds (the custom
wide source under the imported header's rail lines; the imported emblem
without its square backing), and pandaQuest's `Backdrop`: the
quest page draws per-zone, dungeon, raid, class and profession art instead
(`media/Textures/QuestLog/{Zones,Dungeons,Raids,Classes,Profession}`,
`tools/make_journal_zone_art.py`), and pandaQuest's `Close` and
`Section_Collapse`: the close button is the red X of
`../../Support/unrealquest-support-button.tga`, a section's fold mark the
plus/minus glyph of `../../Tracker/plus-minus-button.tga`
(`Client.MOBILE_JOURNAL.SHARED`). The three `Section` slices are rebuilt from
one seamless `#src/UQ_Journal_Section_Source.png` master; its 512-pixel middle
keeps the grain detailed without mismatching the endcaps.
The `Frame` retains the imported rim but clears the corners' unused inner
quarters and the side rails' stray inner strips, allowing the panel's own fill
to continue beneath the curved corners without square or orphaned gold seams.
The three `Button_Gold` slices likewise come from the seamless
`#src/UQ_Journal_Button_Gold_Source.png` master, whose 512-pixel middle keeps
the gold face varied instead of stretching a 16-pixel band. `Menu_Share` is a
transparent 64px glyph written by `tools/make_mobile_journal_menu_icons.py`;
the bubble is drawn there. `Menu_Abandon` uses the shared mobile bags
`Icon_Trash` texture. `Menu_Pointer`, the
overflow menu's overhanging bottom piece, is drawn by
`tools/make_mobile_journal_menu_pointer.py`; the rectangle it attaches to is
the shared `Frame_*` nine-slice. `Art_Fade`, the dark fade over the bottom of
the page's header art, is drawn by `tools/make_mobile_journal_art_fade.py`.
`More_Active` is the active gold ellipsis control extracted from its supplied
reference by `tools/make_mobile_journal_more.py`, with a transparent exterior;
`More` remains the byte-for-byte pandaQuest original.

Dynamic-width controls are three files `_L`, `_M`, `_R`: the ends drawn at their
art width (scaled with the control's height), the middle stretched. Every
piece's art starts at the top-left of its power-of-two canvas; the art box of
each is `Client.MOBILE_JOURNAL.SLICES` / `PIECES`.

All three `Button_Dark` slices are built by `tools/make_mobile_button_dark.py`.
Original dark slices in `tools/art/mobile/button-dark-*-original.png` supply
the thin rim, alpha and subdued vertical shading. The gold face supplies
low-contrast grain across one continuous face, including both slice joins.
The pieces remain 64 / 512 / 64 pixels wide on 128px-high canvases.
Earlier generated dark masters are retained but no longer used by the builder.
Both renderers already sample the middle's full normalized width; their
slice dimensions describe endcaps and height, so no geometry change is needed.

| family | L / M / R art width | art height | canvas height |
| --- | --- | --- | --- |
| `Tab_Normal`, `Tab_Selected` | 32 / 16 / 32 | 59 | 64 |
| `Section` | 19 / 512 / 24 | 67 | 128 |
| `Row_Normal` | 32 / 16 / 32 | 76 | 128 |
| `Row_Selected` | 32 / 16 / 32 | 80 | 128 |
| `Objective` | 22 / 16 / 28 | 82 | 128 |
| `Button_Gold` | 64 / 512 / 64 | 96 | 128 |
| `Button_Dark` | 64 / 512 / 64 | 96 | 128 |
| `Status_Green` | 20 / 16 / 26 | 57 | 64 |

| file | canvas | art box | drawn as |
| --- | --- | --- | --- |
| `Frame_TL/TR/BL/BR` | 64x64 | 64 (58 for the right) x 64 | panel corners, half size |
| `Frame_T/B`, `Frame_L/R` | 256x32, 32x256 | whole (26 wide for R) | panel edges |
| `List_Tile`, `Content_Tile` | 256x128, 128x64 | whole | screen / list fill, quest page fill |
| `Header_Background` | 2048x128 | 2048x94 | continuous header band |
| `Header_Emblem` | 256x128 | 141x112 | book emblem, top left |
| `Header_Count_Arrow` | 32x64 | 32x39 | after the quest count |
| `Search` | 128x64 | 68x59 | search button |
| `Objective_Target` | 64x64 | 58x60 | followed-quest mark, objective box mark |
| `Status_Green_Check` | 64x64 | 53x46 | Ready to turn in |
| `Description_Divider` | 512x16 | whole | rule after a page heading |
| `Scroll_Top/Track/Thumb` | 32x64 / 32x256 / 32x512 | 30x64 / 30x256 / 30x304 | shipped, unused: the scrollbars and search bed draw the Modern WoW sheets in `../../Settings` |
| `More` | 128x128 | 95x96 | "..." button |
| `More_Active` | 128x128 | 95x96 | active "..." button |
| `Menu_Share`, `Menu_Abandon` | 64x64 | whole | overflow-menu action glyphs |
| `Art_Fade` | 16x64 | 16x62 | header art's bottom fade into the page |
| `Menu_Pointer` | 64x64 | whole | overflow-menu's downward pointer |
| `Divider_V` | | | shipped, unused |
