# A clean screen (2027-01-01)

**The request (Amit):** some things exist in two formats, left from the old game (espionage, and many more), and some screens flicker and are hard to control. Too many panels hide the game. The three modes of the game must be clearly apart. Claude reads the three modes as the three levels: Battle, Region and World.

## Flicker

The cause: windows with living figures threw their rows away and made them again, up to 26 times in 4 seconds. A button could vanish under the mouse, and a list jumped back to its top. Eight of 30 windows did this.

Now a window is written on a spare page, and only what differs is changed on the screen (`live.gd`). `tools/steady-check.gd` opens 30 windows while time runs at 4x, and counts rows rebuilt, moved or blinking. It finds none.

## One place for each thing

| Subject | Before | Now |
|---|---|---|
| Spies | The Intel window, and a Secrets page on the card of a nation | Intel only. "Spy on it" on the card opens Intel at that nation |
| A nation | One card in the Diplomacy window, a different one in World Affairs | The same card in both (`world_view.nation_card()`). At the World level the key G folds and opens the panel, and no second one opens |
| Agreements, gifts, peace | Quick buttons, and the talks | The talks. At war the page Demand becomes Peace |
| Money and taxes | Budget window, Cabinet tiles, a page of the government | Budget only |
| What waits for an answer | Three lists: What needs you, a bar of matters, cards of messages | What needs you (`needs_list.gd`) |
| Idle workers | A button of their own, and a row in What needs you | The row |
| "Cabinet" | Two different screens had this name | The screen is Overview, the page of the government is Ministers |
| A town at the Region level | The building card and the town card | The town card, with Buy land on it |

## Fewer panels over the land

- The briefing column at the left of every window is gone. It repeated figures of the strip and of the window.
- The squads, your divisions and the government start folded: a title, opened by a click. The Diplomacy panel folds too.
- What needs you has rows half as high. Beside another card it shows the most urgent thing only.
- **F7, or the button over the small map: clear view.** Only the strip, the keys, the land and the small map stay. Live attack alerts still come.

## Which level am I in

- Each level has its colour: green, blue, gold. It is the colour of a thin frame round the land and of every lit button.
- The name stands over the level switch at all times: "Battle level", "Region level", "World level".
- On entering a level, a sign names it and says what is done there. It stays longer the first time.
- The wheel never stops between two levels, where the screen used to show some of each (`world_view.step()`).

## The land stays in sight

Amit, later the same day: menus must not cover the whole game, and no two screens may hold the same subject.

- **Overview** (Tab) covered the whole screen and repeated the treasury, the army, research, relations, borders and spies, each of which has a
  window. It is now a window at the left like the others, and holds only what has no other home: the paths to victory, the people, world
  news, and trade deals with the investments of the towns.
- **Research** covered the whole screen. It now leaves the right third: the land, the small map and what needs you.
- `tools/room-check.gd` opens 27 windows, cards and bars and counts what share of the screen shows the land. At 1280x720: 76% with nothing
  open, about half or more with units chosen, 38% or more beside a window, 24% beside the research tree (before: 21% for Overview, 6% for research). It also prints
  every button that stands in more than one window.

## Checks and pictures

`steady-check.gd`, `zoom-interface-check.gd` (levels, clear view, one place for each thing), `menus-check.gd`. Pictures: `tools/clean-views.gd`.

Not done: a match played by hand, and a real graphics card.
