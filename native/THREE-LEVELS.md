# Three levels of play

The mouse wheel moves between three levels, and the interface and the decisions change with it. Design: written with Amit on 2026-12-24. All numbers are first guesses.

| Level | Camera | You are | Panels (`scripts/`) |
|---|---|---|---|
| Battle | up to 240 m | a squad leader | `zoom_battle.gd`: roster, command bar, close minimap |
| Theatre | up to the world blend | a general | `zoom_theatre.gd`: order of battle, command table, town or province card |
| World | beyond | a head of government | `zoom_world.gd`: government desk, dossier pages in World Affairs, matters that wait |

`zoom_interface.gd` (`hud.zoom_ui`) picks the level with 4% slack, shows and hides panels, the strip and the dock, and owns the keys. `zoom_ground.gd` draws on the land: cover, drill plans, division plans, capture rings. `zoom_panel.gd` is the shared panel. Do not give a new panel a fixed place without adding it to `boxes()` in `tools/zoom-interface-check.gd`, which checks for overlaps on four screen sizes.

## Systems

| Script | `world.` | What it holds |
|---|---|---|
| `combat_drills.gd` | `drills` | state words, cover positions, five drills, rules of fire, broken parts, abandoned vehicles, full retreat, veterans' specialities |
| `towns.gd` | `towns` | towns that change hands with their buildings, provinces, land that is cut off, occupation policies, local truces |
| `town_hall.gd` | `towns.hall` | four groups of residents, mayors, decrees, requests and promises |
| `divisions.gd` | `divisions` | divisions, orders, plans that gain strength while prepared, organisation, supply, encirclement, surrender |
| `home_politics.gd` | `politics` | six blocs, ministers, laws in three readings, budget, elections, coups |
| `standoffs.gd` | `standoffs` | influence, credibility, crises, war score, peace terms, guarantees, red lines, sanctions, loans |
| `spy_rings.gd` | `rings` | sources, operations in three stages, evidence, moles, double agents |

They are listed in `world.LEVEL_SYSTEMS`, which makes, updates, saves and restores them in that order. Each has `capture()` and `restore()`; an older save without them opens with fresh ones. Rivals use all of them.

- Politics can be switched off in New Game (`match_config.politics = false`). The rest still works.
- In the defence and front line modes towns cannot be taken (`towns.enabled()`).
- Checks of other systems run with towns and politics asleep (`tools/test_kit.gd`, `quiet`), unless they keep `"levels"`.

## Keys

| Key | Battle | Theatre |
|---|---|---|
| Q | Suppress | Attack |
| E | Bound | Defend |
| R | Assault | Hold line |
| F | Flank | Encircle |
| C | Breach | Raid |
| N | Rules of fire | Reserve |
| P | Full retreat | Withdraw |
| Enter | | Execute the plans |

They act only with troops or a division chosen. Every older key still works.

## Not built

Damage by side and floor of a building, taking direct control of a unit, a facing line drawn with the right button, choice of ammunition, a drill for clearing a trench system, moving whole divisions by sea or air, foreign bases, joint command with allies, naval blockade as a political tool.

## Checks

`combat-drills-check.gd`, `theatre-check.gd`, `zoom-interface-check.gd`; pictures with `three-levels-views.gd`.
