# Battle groups and their commanders (2026-12-28)

The player's side of this was replaced on 2026-12-29: see DIVISIONS-2026-12-29.md. The research and the prices stand.

Amit did not understand what the "Field" generals were for, and asked for something like the commanders of Civilization: groups one can
buy as many of as one can pay for, each bringing a land, an air or a naval general. Before this, three generals at most stood in one
list, a general had to be put on a unit by hand, and his skills worked for whatever happened to stand within 50 metres.

## What was looked at

- Civilization VII has army, naval and air commanders. Nearby units fight better under them; they gain experience from the fighting of the
  troops around them and are promoted ([2K's own combat diary](https://2k.com/games/civilization/civ-vii/archive/dev-diary/combat/)).
- A United States carrier strike group: one carrier (the commander's flagship), one or two cruisers, two or three destroyers, up to two
  submarines and a supply ship, under a rear admiral ([Wikipedia](https://en.wikipedia.org/wiki/Carrier_Strike_Group)). About six to eight hulls: hence six ships.
- A brigade is three or more battalions, a carrier air wing about 72 aircraft in three or four squadrons
  ([CFR, 2006](https://www.cfr.org/backgrounder/modern-military-force-structures)). The 16 units on land and 8 aircraft are set by the size of the game's armies, not taken from a source.
- Amit's standing wish (2026-12-27): generals run the war; they do not send soldiers themselves. So a commander gives no orders.

## The rules (`scripts/generals.gd`)

| | |
|---|---|
| Price | $600 for the first group, $400 more for each group you already have, of any kind |
| Limit | none |
| Units a new commander can lead | 16 on land, 8 in the air, 6 at sea; a quarter more with each level |
| Candidates | three for each branch, new ones every five minutes, two skills each |
| Skills | for the units of the group only, however far away. One group for each unit |
| Levels | second at 8 kills by the group, third at 20: skills +25% each |
| Where he is | on land with the strongest unit, at sea on the flagship (a carrier first), in the air at an airfield |
| Losing that | killed half the time, otherwise wounded; two minutes without his skills |
| After a death | a deputy takes over the group: one of the same skills, level 1 |
| Nations | no naval groups without warships, no air groups without combat aircraft (`real_nations.gd` decides) |

- Weapons that are used once (kamikaze drones, explosive boats) belong to no group. On land only units that fight do.
- **Divisions** (the theatre level): a land group turned into a division keeps its commander, and men who join the division join the group
  while there is room. Each land group lets the staff run one more division.
- **Transports** keep the group of everyone aboard.
- **High command**: a commander of the second level can be promoted, and a deputy takes the group. There is no post for an admiral.
- **Rivals** begin with two groups as they did with two generals: one on land, one at sea or in the air where the nation has either.
  With three times the price in hand and half a group of loose units they buy another, at your price, and they fill their groups themselves.
  When a commander of theirs dies the group is broken up; below two groups they raise a new one, at most once in four minutes.
- Changed skills: Air Power counts for its air group, no longer for the whole air force. New: Air Superiority, Interdiction, Submarine Hunter, Coastal Assault.
- A reckless general of yours no longer sends half a division forward on his own. Rivals' still do.
- Older saves: a general becomes the commander of a group that holds the unit he rode with.

The window: Defence (K), tab Battle groups (now Divisions, `scripts/divisions_panel.gd`). Also a button in the theatre's order of battle.

Check: `tools/divisions-check.gd`. Pictures: `tools/divisions-views.gd`.

All prices, sizes and percentages are first guesses. The balance has not been measured over whole matches yet.
