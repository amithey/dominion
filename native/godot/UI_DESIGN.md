# Dominion interface

One look for the whole game (`scripts/ui_theme.gd`): flat graphite plates with a hairline, nearly square corners, titles and buttons in
Barlow Condensed (titles in capitals), running text in Fira Sans, and one set of white silhouettes (`ui/icons`). Both fonts are under the
SIL Open Font License; the licence texts sit beside the font files.

- The frame never moves: the strip of figures above, the rail of screens down the left (`UI.RAIL`), and the map with the level switch and
  the lenses at the lower right (`UI.FOOT`). Panels begin at `UI.LEFT`, `UI.TOP`.
- The three zoom levels differ in the light only (`UI.set_level`): field green for the battle, map blue for the theatre, state gold for the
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
