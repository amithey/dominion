# Nuclear and tactical weapons: storage, launch and burst

Code: `godot/scripts/nuclear_ops.gd` (rules), `nuclear_fx.gd` (looks), `strategic_strip.gd` (the strip and the rings on the
ground), `wmd.gd` (contamination, incidents, the UN). Check: `tools/nuclear-ops-check.gd`. Pictures: `tools/nuclear-views.gd`.

**Storage.** Up to four of a building's weapons are shown: on cradles beside it, or, in a Missile Silo, one standing in the open
shaft. A store destroyed with nuclear or chemical weapons inside leaves contamination.

**Transport.** Shipments between buildings go by lorry with the missile on it, or by air over water. Enemies within 17 m that
outnumber the guards within 24 m stop a lorry; after six seconds it is lost and its cargo spills.

**Launch.** The crew counts down first and the launch can be called off, which returns the weapon to its store.

| Launcher | Count |
|---|---|
| Building | 8 s |
| Ship or submarine | 6 s |
| Tactical nuke, neutron bomb | 4 s |
| Automatic retaliation | 3 s |
| Aircraft | none |

A launcher lost during the count takes the weapon with it.

**Burst.** Chosen on the strip or with B while aiming. The default is an air burst.

| | Ground | Air |
|---|---|---|
| Reach | 1 | 1.25 |
| Damage | 1 | 0.9 |
| Against bunkers, silos, magazines | 1 | 0.35 of it |
| Fallout strength | 1 | 0.2 |
| Fallout time | 1 | 0.5 |

Rivals burst on the ground against hardened targets and in the air against everything else.

**The blast.** Everything within 22% of the reach is struck at once. The front then travels outward, so distant targets are hit
later. Infantry in the open burn out to 1.3 times the reach. Woods inside 72% are gone and the ground stays burnt.

**Warnings.** The strip shows what the armed weapon would hit (including your own), your countdowns, and incoming weapons with
owner, target and time left. All numbers here are first values, not tuned in long matches.
