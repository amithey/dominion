# Cities live on electricity (2027-01-01)

Amit asked for an electricity system: stations that make it, lines that carry it, and a city that cannot work as a city when it
has none or hangs on no line. Until now power was one national number that could not be cut off from anybody.

## The rules

- Every town (capital, city, village) has wires of its own. **Power lines** join towns; joined towns make one grid, fed by all its
  power stations. A town that no line joins to a station is **dark**.
- The capital's old municipal station gives the first 160 MW. They too need a line to get out of the capital.
- A new town lives on the builders' generators for 120 seconds. Then it needs a line or a station of its own.
- **A dark city** stands still: no taxes, factories, research or training; nobody moves in and people are angry. Its hospital, fire
  station, barracks, airfield and defences run at half on generators. A dark **village** works at half: it lived before electricity.
  A solar farm keeps the light on in what stands close to it. A dark town does not count towards a victory by towns.
- **A shortage** (more needed than made): districts take turns, down to 35% of their work. Hospitals, barracks and government go last.
- **Lines** cost $8 and 1 iron a hex, three times that under water, half to mend. Roads are built separately. Shells, bombs and
  missiles bring pylons down. A town that is taken takes its lines with it.
- **Stations**: power plant 140 MW, open from the Founding Era (was the Industrial one; the Industrial goal is now 250 MW, was 45);
  solar farm 65 MW by day and 25 by night; nuclear reactor 280 MW, for you only while there is uranium. A nation that has no reactor in life has none here
  (`real_nations.gd`, unchanged).
- **Fuel** of a power plant is what makes most of that country's electricity in life: gas (0.05 a second), oil (0.03), coal ($0.25) or
  water (free, 120 MW, a quarter less in summer). An empty store buys at 1.6 times the market price; with no money the station stops.
- **Rivals** follow the same rules for lines, darkness and shortage: they earn less, mend and build lines, and build a station when short. They do not pay for
  fuel by the unit.
- A nation that begins with a whole country begins with lines along its roads. So does an older save.

## Where the player sees it

Build list > Transport > Power line (from hex to hex); a dark town's card, at the Battle and the Region level, has **Power line**, one press for the cheapest line; What needs
you says which town is dark and sells the line there and then; the town's card has a Power tile; F4 draws live lines yellow and fallen ones
red; at night a dark town has no street lamps and no windows.

## What was looked up and what was chosen

The fuels come from Our World in Data, energy data set (github.com/owid/energy-data), the largest of coal, gas, oil and hydro in the newest
row, 2024 or 2025. The Saudi row is old, so gas was chosen for it. Wind, solar and nuclear shares were not used: they have buildings of
their own. Every other number here (prices, MW, seconds, percentages) is a choice of the game's, not a fact.

## For new work

- Code: `scripts/power_grid.gd` (`world.power_grid`; `world.grid` is the units' search grid). `homefront.gd` counts and sets
  `b.power` (0 to 1) on every building. What a building gives must be multiplied by it.
- A building that needs nothing from the grid goes in `homefront.OWN_POWER`; one with generators in `power_grid.GENERATORS`.
- A new nation needs a row in `power_grid.FUEL`.
- A test that founds towns without lines and is not about electricity can set `world.power_grid.asleep = true`.
- Check: `tools/electricity-check.gd` (20 s). Pictures: `tools/electricity-views.gd` (Vulkan, about 4 minutes).
- Not measured: the balance of whole matches with electricity, and the look on a real graphics card.
