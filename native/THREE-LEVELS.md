# Three levels of play

The mouse wheel moves between three levels, and the interface and the decisions change with it. Design: written with Amit on 2026-12-24. All numbers are first guesses.

| Level | Camera | You are | Panels (`scripts/`) |
|---|---|---|---|
| Battle | up to 240 m | a squad leader | `zoom_battle.gd`: squads (behind a button), six orders with three trays, close minimap |
| Region | up to the world blend | a general | `zoom_theatre.gd`: your divisions, command table, town or province card |
| World | beyond | a head of government | `zoom_world.gd`: government desk (folded at first) and the Diplomacy panel with one card for each nation. What waits for an answer stands in What needs you only (CLEAN-SCREEN-2027-01-01.md) |

`zoom_interface.gd` (`hud.zoom_ui`) picks the level with 4% slack, shows and hides panels and owns the keys. The strip of figures and the rail of screens are the same at every level (CLARITY-2026-12-28.md). `zoom_ground.gd` draws on the land: cover, drill plans, division plans, capture rings. `zoom_panel.gd` is the shared panel. Do not give a new panel a fixed place without adding it to `boxes()` in `tools/zoom-interface-check.gd`, which checks for overlaps on four screen sizes.

## Systems

| Script | `world.` | What it holds |
|---|---|---|
| `combat_drills.gd` | `drills` | state words, cover positions, five drills, rules of fire, broken parts, abandoned vehicles, full retreat, veterans' specialities |
| `towns.gd` | `towns` | towns that change hands with their buildings, provinces, land that is cut off, occupation policies, local truces |
| `town_hall.gd` | `towns.hall` | four groups of residents, mayors, decrees, requests and promises |
| `divisions.gd` | `divisions` | divisions, orders, plans that gain strength while prepared, organisation, supply, encirclement, surrender |
| `home_politics.gd` | `politics` | six blocs, ministers, laws in three readings, budget, elections, coups |
| `standoffs.gd` | `standoffs` | influence, credibility, crises, war score, peace terms, guarantees, red lines, sanctions, loans |
| `national_policies.gd` | (`power_effects`) | sanctions, export controls and national powers that stay in force until lifted |
| `spy_rings.gd` | `rings` | sources, operations in three stages, evidence, moles, double agents |
| `close_quarters.gd` | `quarters` | walls by side and floor, ammunition, facing lines, a unit led by hand |
| `projection.gd` | `reach` | divisions by sea and air, bases abroad, blockades |
| `joint_command.gd` | `joint` | allied divisions under your orders |

They are listed in `world.LEVEL_SYSTEMS`, which makes, updates, saves and restores them in that order. Each has `capture()` and `restore()`; an older save without them opens with fresh ones. Rivals use all of them.

- Politics can be switched off in New Game (`match_config.politics = false`). The rest still works.
- In the defence and front line modes towns cannot be taken (`towns.enabled()`).
- Checks of other systems run with towns and politics asleep (`tools/test_kit.gd`, `quiet`), unless they keep `"levels"`.

## Keys

| Key | Battle | Region |
|---|---|---|
| Q | Suppress | Attack |
| E | Advance in turns | Defend |
| R | Assault | Hold line |
| F | Flank | Encircle |
| C | Clear building (or trench) | Raid |
| N | Rules of fire | Reserve |
| P | Full retreat | Withdraw |
| [ | Change ammunition | By sea |
| ] | Lead one unit by hand | By air |
| Enter | | Execute the plans |

They act only with troops or a division chosen. Every older key still works.

## The nine later parts

| Part | Where | How it works |
|---|---|---|
| Damage by side and floor | `close_quarters.gd` | a building has walls on four sides and floors; an open one gives no cover and lets fire in. Right-click a wall to aim at it, choose the floor on the garrison card |
| A unit by hand | `close_quarters.gd` | `]` or Lead: WASD drives, left button fires, right click or Esc hands it back. A shot beyond its range falls short, in line |
| Facing line | `close_quarters.gd` | hold and drag the right button: the men spread along the line and face away from where they came |
| Ammunition | `close_quarters.gd`, `ROUNDS` | `[`: AP or HE, airburst or smoke, tandem or bunker buster |
| Clearing trenches | `combat_drills.gd` | Clear building (C) on a trench goes through every trench linked to it |
| Division by sea or air | `projection.gd` | Region `[` and `]`: boards, crosses, lands. Ships keep to the water (`world.sea_lanes()`), and what can reach them on the way costs men |
| Bases abroad | `projection.gd` | asked for in the dossier, Forces page. Supplies, heals, receives lifts, opens the land; a host that cools gives notice |
| Joint command | `joint_command.gd` | part of an ally's army among your divisions, with its faith in you |
| Blockade | `projection.gd` | warships off a coast: income down, sea trade shut, weight in a crisis and at the peace table |

A division at sea or in the air has `d.lift` and no units on the map: code that walks `divisions.all` must allow for that. Rivals use lifts, bases and blockades too.

## Checks

`combat-drills-check.gd`, `theatre-check.gd`, `close-quarters-check.gd`, `reach-check.gd`, `zoom-interface-check.gd`; pictures with `three-levels-views.gd`.
