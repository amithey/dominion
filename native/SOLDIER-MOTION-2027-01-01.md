# How soldiers and hulls move and fall (2027-01-01)

Amit asked for better physics and better movement of the soldiers. This changes only what is seen: squad health, orders, routes, hits and
saves work as before. (Two small exceptions, both for vehicles: a wreck may come to rest a few metres further on, and a tank loses some
speed for a moment when it breaks a tree.)

## Soldiers
- **On the march** the men follow the leader's own tracks in two files, so a squad goes round a corner as a column and does not swing like
  a board. They set off one after another, keep their own pace, and run to catch up.
- **Fighting** they spread into a line. Under fire in the open they lie down, and in a long fight one in four does. Getting down and
  getting up are clips of their own.
- **Obstacles:** they go round standing hulls and trees, keep clear of one another, and leap out of the way of a hull coming at them.
- **Blasts** throw them in an arc, turning over; they bounce, slide, lie dazed and get up. Those further off only drop flat.
- **Deaths:** over backwards, round on the side or on the face, by where the round came from and by whether the man was running.
- **New clips:** walk with the weapon, low run, looking about, getting down, firing prone, thrown, two more deaths. Between clips the limbs
  pass over in about a fifth of a second. The steps of each gait match the ground covered.

## Hulls
- A vehicle destroyed while moving rolls on and stops (`Motion.coast`); its fire starts where it stops.
- Each wheel follows the ground under it (`RunningGear.ride`, at most 13 cm of travel).
- Tanks push trees over in the direction they drive and flatten bushes (`RunningGear.break_through`), with a jolt and less speed.
- Boulders no longer topple like trees in a blast.

## Where it lives
| What | File |
|---|---|
| The men of a squad | `scripts/squad_figures.gd` |
| The leader's clips | `scripts/gait.gd` |
| Blasts on bodies, wrecks | `scripts/motion.gd` |
| Wheels, trees | `scripts/running_gear.gd`, `scripts/blasts.gd` |
| The clips | `tools/models/blender/build_infantry.py` (pip bpy), then `godot --import` |

A new clip for squads needs a row in `SHEET` in `squad_figures.gd`. Trees and bushes are told apart by the metas `stands` and `bush`
that env_trees.gd, env_rocks.gd and env_ground.gd put on their MultiMeshes.

## Cost
Men further than 48 m from the camera think every other frame, and a squad at rest every fifth; in between each goes on as he was going.
With 60 squads (about 480 men) in view `_process` takes about 6 ms a frame on the cloud machine, against about 4 before. A kind of soldier
first seen in the middle of a match is now baked a pose or so a frame (2 ms) instead of all at once; it took 108 ms at once before.
Not measured on a real graphics card.

## Checks
`tools/squad-motion-check.gd` (new) and `tools/movement-feel-check.gd`, both now in run-tests.ps1. Film: `tools/movement-film.gd -- <folder>
march fight shells wood wreck` under xvfb. All distances, speeds and times are first guesses, to be tuned after play.
