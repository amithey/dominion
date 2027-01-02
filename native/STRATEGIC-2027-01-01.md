# Where each missile is fired from (2027-01-01)

Amit asked: missiles that are not strategic can be fired from any place that allows firing; strategic weapons, nuclear or hypersonic,
only from their base at home or after they have been moved. This replaces the table of launchers by nation for the kinds below.

| Kind | Leaves from |
|---|---|
| Cruise, microwave (HPM), anti-ship | missile silo, warship, submarine, strike aircraft |
| Ballistic | missile silo, warship, submarine (too heavy for an aircraft) |
| Tactical, cluster | all of the first row, and a rocket launcher in the field (HIMARS, MLRS, heavy rockets) |
| Hypersonic | the silo it lies in, a bomber it was moved to, or a ship or submarine that fires it in life (SEA-LAUNCH-2027-01-01.md) |
| Nuclear | the Strategic Complex or silo it lies in, a bomber it was moved to, or a ship or submarine that fires it in life (SEA-LAUNCH-2027-01-01.md) |
| Chemical, biological | as before: from where they lie |

Anti-radiation and bunker missiles, and what each nation owns at all, have not changed.

- **Ordinary missiles** lie in the shared reserve (tactical ones now too) and leave at once. A silo or a ship fires before an aircraft
  is sent. One can still be kept in a place of your choosing.
- **Strategic weapons** never enter the reserve. Each lies somewhere, the Missiles window says where, and it cannot be fired from a
  depot or from the road. "Move, then fire" gives both orders at once; the missile still makes the journey.
- **Rivals** follow the same table, with two simplifications: their hypersonic missiles leave from silos and ships but not bombers, and their jets are
  not taken off the front to fire what a silo can fire.
- **Older saves:** hypersonic missiles wait for a place under Storage; tactical ones without a place join the reserve.

Claude's choices, not Amit's: the exact launchers in the table, chemical and biological weapons staying guarded, bombers and ships
counting as launchers a strategic weapon can be moved to, and "Move, then fire" as one button.

Code: `ANYWHERE` in `scripts/arsenal_catalog.gd`, `local_weapon`, `before` and `whereabouts` in `scripts/missiles.gd`.
Checks: `tools/strike-check.gd`.
