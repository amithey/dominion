# Field works: going in, and taking them down (2026-12-28)

Amit's report: a soldier who sets up a trench, a mine or the like cannot clear it away, so it only gets in the way; and soldiers cannot get inside.

What was found: both orders existed. Troops counted as inside, but the model of a trench came up to a soldier's knees, up to three
squads (27 men) were put into the same four metres, and only the leaders stood there: the rest stood round it on the grass.
Clearing was a button called "Clear Fort" that had to be clicked twice, removed everything within 16 m at once, and
explained itself as taking down a building.

## Inside

- Trenches and bunkers are 1.7 times the size: the bank covers a soldier to the chest, a stretch is 6.7 m, and it lies along the slope.
- Room is counted in men: a trench 10 (one squad, or two gun teams), a bunker 20. Before: 3 and 4 units, whatever their size.
- Every man has his own place in the trench (`fortifications.seat_at`). They keep low, and stand up to fire. In a bunker they are out of sight and
  their number stands over the roof.
- Digging makes as many stretches as the men need; a line has its stretches end to end. Squads sent to one stretch share out along the line.
- With troops chosen, the mouse over a trench says "Right-click to go in" and how much room there is.

## Taking down (`field_works.gd`, `field_work_card.gd`)

- "Take down" on a selection of troops: click one work, or drag across several. All of yours: trenches, bunkers, hedgehogs, ditches, minefields.
- Soldiers, workers, the minelayer and the mine clearer can do it. It takes 80% of the building time, 6 seconds for a minefield; up to three squads
  quicken it. Half the price comes back, 85% if it was never finished. Another order stops it, and a save keeps it.
- A click on a work opens a card beside it: Send a squad in, Come out, Take down. The nearest free squad within 200 m goes.
- The enemy's works are still for the mine clearer (breaching) and for the drill "Clear".

Room, times, the 1.7 and the 200 m are Claude's choices. Prices, health and the cover they give did not change.

Checks: `tools/field-works-check.gd`, `tools/fortifications-check.gd`. Pictures: `tools/field-works-views.gd`.
