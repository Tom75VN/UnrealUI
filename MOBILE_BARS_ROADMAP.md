# Mobile: same number of action bars for every class

Task in [ROADMAP.md](ROADMAP.md). Investigation of 2026-12-21; nothing built yet.

## Goal

Every class gets the same number of mobile action bars (Bar layout / "Add bar":
bars 3-5, 12 buttons each). Stances and forms keep working.

## Where the action slots go today

The client has 120 action slots (Vanilla layout: 6 pages of 12, then 4 bonus
pages of 12). The mobile HUD uses all of them:

| Slots | Use | Source |
| --- | --- | --- |
| 1-60 | HUD spell pages 1-6, 10 each (page 1 follows the stance) | `mobile/hudextra.lua` `PageSlot` |
| 61-72 | Bar 2 = HUD extra buttons | `mobile/hudpins.lua` |
| 73-84 | Bonus page 1 (stance / form) or a free bar | `mobile/hudbar.lua` `B.First` |
| 85-96 | Bonus page 2 or a free bar | same |
| 97-108 | Bonus page 3 or a free bar | same |
| 109-120 | Bonus page 4 or a free bar | same |

Bars 3-5 take the bonus pages the class does not use (`B.stanceUsed`, kept in
step with desktop `CLASS_RESERVED_PAGES` in `modules/actionbar.lua`).

## Bars per class

| Class | Bonus pages used | Free pages | Bars 3-5 available |
| --- | --- | --- | --- |
| Hunter, mage, paladin, priest, shaman, warlock | none | 73, 85, 97, 109 | 3 (one page spare) |
| Rogue | 73 (Stealth, measured) | 85, 97, 109 | 3 |
| Warrior | 73, 85, 97 (3 stances) | 109 | 1 |
| Druid | 73, 97, 109 (forms) | 85 | 1 |

- Warrior and druid page sets are WORKING_SOURCE (UnrealPfUI and stock
  offsets), not captured on this client. Druid page 85 may be Prowl's: to check.
- In a stance, HUD page 1 shows only 10 of the stance page's 12 slots: slots
  11-12 of each used stance page sit unused (6 slots for a warrior or druid).

## Why there is no room

- Warrior / druid: 60 + 12 + 36 (stances) + 12 (bar 3) = 120. Bars 4-5 need 24
  more slots; only 6 stray ones exist (stance slots 11-12).
- Slots above 120 do not exist in the Vanilla layout (not probed on this client).
- An addon cannot put a spell on slots above 72 with `PlaceAction`
  (`actionbars.addon_place_autoshot_empty_slot`); the Spellbook's own
  assignment path is what fills bars 3-5 today.
- `CastSpell` / `CastSpellByName` are protected; addon-held spells are cast with
  a `/cast` line (`RunMacroText`), as `mobile/swipeslots.lua` does.

## Options

### 1. Bars 4-5 held by the addon, warrior and druid only (recommended)

- Bars 4-5 store spell names per character (SavedVariables), as the swipe slots
  (`UnrealUIMobileDB.swipeSlots`), and cast with `/cast`.
- Chosen from the Spellbook (Assign / Clear Slot), as today's bars.
- Stances, forms and HUD page 1 are untouched.
- Limits: spells only (no items or macros unless `/use` is added), no native
  drag and drop onto the button, cooldown / range / usable read per spell.
- Other classes keep their action-slot bars.

### 2. Stances and forms held by the addon (user proposal)

- Stance page contents move to addon storage; slots 73-120 are freed, so 3
  real action-slot bars for every class.
- Large rework: HUD page 1 in a stance (`BonusActionButton1-8` are client
  buttons), slots 9-10 (`mobile/hudextra.lua`), pad bar page 1
  (`mobile/gamepadbar.lua`), Spellbook page 1, `core/autorank.lua`, swipe slots
  keyed by action slot, desktop bars 7-10 sharing the same storage.
- Migration: read the spells already in 73-120 into addon storage.
- Limits: spells only in forms, no items or macros. High risk.

## Owed before building

- [ ] User choice between option 1 and option 2.
- [ ] Capture the warrior and druid bonus offsets on this client (each stance,
      Prowl) to confirm their free page.
- [ ] Probe: `/cast` through `RunMacroText` in combat, in a form, on the
      Android client (option 1 and 2).
- [ ] Option 2 only: whether the client HUD's stance buttons can be covered or
      replaced without breaking the client's own swipe and paging.
