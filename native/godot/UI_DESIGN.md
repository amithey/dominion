# Dominion interface

One look for the whole game (`scripts/ui_theme.gd`): flat graphite plates with a hairline, nearly square corners, titles and buttons in
Fira Sans (titles, tabs and buttons semibold, never in capitals), Barlow Condensed only in narrow tiles and the strip, and one set of white silhouettes (`ui/icons`). Both fonts are under the
SIL Open Font License; the licence texts sit beside the font files.

- The frame never moves: the strip of figures above, the rail of screens down the left (`UI.RAIL`), and the map with the level switch and
  the lenses at the lower right (`UI.FOOT`). Panels begin at `UI.LEFT`, `UI.TOP`. No zoom level, window or amount moves, hides or adds a
  figure or a key; what has no room waits under More. `tools/clarity-check.gd` holds this.
- Every figure has its name beside it, and a click says what it is made of (`hud.why(key, under)`, `scripts/figures.gd`). A new figure needs
  a card there, and a new line in the economy goes through `economy._enter()`, so that the parts still add up.
- What asks for the player stands in "What needs you" (`scripts/needs_list.gd`): at most three, each a sentence with its reason and a button
  that does it.
- Six orders on the bar; a new order goes into a tray (`TRAYS` in `scripts/zoom_battle.gd`), not beside them.
- A screen or tab that means nothing in the first hour opens later (`scripts/openings.gd`).
- One word for one thing: Happiness (the people), Political support (the government's groups), Retreat, Region, Relations, Your divisions,
  Nuclear alert.
- The three zoom levels differ in the light only (`UI.set_level`): field green for the battle, map blue for the region, state gold for the
  world. Whatever is chosen, open or armed is filled or edged with it. Make such plates with `UI.lit`, so that they follow the level.
- Every order, drill, screen and tab is a `UI.tile`: a silhouette over one or two words, its key in the corner.
- Red and green keep their meaning (bad, good) and are never decoration. Nation colours belong to nations only.

- Main menu: cinematic council-table artwork, a stronger contrast veil, a clear
  primary action and quieter secondary navigation.
- Campaign setup: leader and doctrine on the left; map preview, rules and rival
  selectors on the right. Begin and Back live outside the scrolling body.
- Settings: persistent navigation footer, readable inset setting rows and
  high-contrast selected controls, including from the pause menu.
- Gameplay: a unified command dock with the active screen highlighted; shared
  frames across construction, selection, diplomacy, market and intelligence.
- Research: taller discovery cards with two-line names and brighter locked text.
- National profiles: expandable strengths and weaknesses in the nation picker
  and diplomacy cards, using the gameplay profile module when available.

Run `tools/interface-review.gd` with Godot to inspect all menu tabs and gameplay
panels. It checks campaign/footer bounds, expanded profile layout and active
navigation. With a graphical renderer it also writes `build/interface-*.png`.
The existing `--ui-test`, `tools/map-picker-check.gd` and
`tools/factions-check.gd` cover interaction and campaign selection behavior.

## Letters, budget, wheel (../READING-2026-12-29.md)

- Sizes go through `UI.px()`: nothing below 13. `UI.serif()` for titles, `UI.narrow()` only where a word must fit a tile.
- Text shown to the player goes through `hud._text` or `UI.calm()`, which take shouted capitals away.
- What the treasury gains is `budget.gd net()`, never `economy.rates.money`.
- With the pointer on a panel the wheel never reaches the camera (`world.over_interface()`).

## One place for each thing (2027-01-01)

Read `native/CLEAN-SCREEN-2027-01-01.md` before adding anything to the screen.

- A subject has one home. A nation is `world_view.nation_card()`, spies are the Intel window, money is the Budget window, and what waits for the player is a row in `needs_list.gd`. Another screen may open that home; it does not draw its own copy.
- A list with living figures is filled through `live.gd` (`Live.page()`, `Live.turn()`). Never free the rows and make them again on a timer.
- A new panel starts folded, and hides when `hud.clear_view` is on.
