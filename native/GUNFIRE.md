# Guns, rockets and missiles in flight

What a weapon does where it lands is in [FIREPOWER-PHYSICS.md](FIREPOWER-PHYSICS.md). This is everything before that:
the muzzle, the round on its way, and what it does to the thing it strikes in the first instant.

## Files (native/godot)

| File | What it holds |
|---|---|
| `scripts/ordnance.gd` | The tables. `GUNS`: rounds in a burst, rate, speed, tracer, flash, sound, recoil. `FLIGHTS`: the path a missile, rocket, shell, bomb or torpedo flies, its motor, its smoke, its body. `GUN_OF`: which unit has which gun |
| `scripts/gunfire.gd` (`effects.shots`) | What is seen: muzzle flashes, volleys, strikes on earth, water, armour, walls and men, ricochets, backblast, trails, foam, decoy flares |
| `scripts/shot_fields.gd` (`effects.shots.air`) | Three MultiMeshes that hold every streak (1,536), every puff (3,072) and every length of a motor's trail (1,024). The shaders move them, so the processor touches a round once, when it is fired |
| `shaders/fx_streak`, `fx_puff`, `fx_ribbon`, `fx_plume` | Tracers and sparks, smoke and dust, the unbroken trail of a motor, its flame |
| `scripts/missiles.gd`, `scripts/missile_paths.gd` | The same for the missiles of the silo: see `MISSILES-2026-12-26.md`. Nuclear ones have their own look |

## How it behaves

- **A burst is one shot of the rules.** `gun.hits` rounds of a burst carry its damage between them, each where it lands;
  the others are only seen. A miss flies on past the target or falls short of it.
- **Tracers** burn green for armies with Soviet or Chinese ammunition, orange for the rest (`Ordnance.GREEN`).
- **Rounds clear the ground** between the gun and the mark; a shell glances off the frontal plate of a tank at times
  (it is seen and heard; the damage is the damage model's).
- **Flights gather speed.** An anti-tank missile climbs and dives onto the roof, a surface-to-air missile leaves its
  tube upward and turns, an anti-ship missile skims the sea, an aircraft's missile drops off its rail before it lights.
  When the motor is burnt out the smoke ends and the round coasts.
- **Aircraft with a crew throw flares** at a missile. They are for show: whether it hits was decided at the launch.

## A new weapon

A gun: a row in `GUNS`, and its unit in `GUN_OF`. A vehicle's gun needs `hits`, `burst` (a munition of `firepower.gd`)
and `kick`. Anything that flies: a row in `FLIGHTS`, passed as `opts.flight` to `effects.projectile`
(`world.gd _flight_of` chooses it). A new sound: `tools/make-sounds.gd -- guns`, then a row in `sound_priority.gd`.

## Tools

- `tools/gunfire-check.gd` (~15 s): fires every armed unit and checks the tables, the paths, the damage of a burst,
  the trails, and that nothing is left in the air.
- `tools/gunfire-views.gd -- <folder> [scene ...]`: photographs fifteen scenes in a real match. Judge it in Forward+
  (a software Vulkan will do): the OpenGL renderer runs out of instance uniforms and loses the filmed explosions.

## Filmed explosions and trails (2026-12-29)

- The films `assets/art/fx/fx_sim_*` (high explosive twice, burning fuel, a burst in the air, dust, a smoke column) are our own
  fluid simulation: `tools/fx/blast_sim.cpp`, run and packed by `tools/fx/make_blast_films.py` (about four minutes a film).
  They hold light from the left, light from the right, heat and opacity, not colours, so `shaders/fx_blast.gdshader` lights
  the smoke from where the sun stands now and the fire glows at night.
- A trail is lengths of ribbon (`shot_fields.ribbon`, laid by `gunfire.trail`) with a few loose puffs at its side. `fade`
  thins it as the motor burns out. A missile that leaves from near the ground trails from the ground itself.
- Films, puffs and ribbons have render priority 1: the sea, craters and burnt ground are see-through too and would cover them.
- From Low up (Forward+ only) the simulated bursts are not films but **bodies** in the world: the same simulation kept in three
  dimensions (`tools/fx/make_blast_volumes.py` -> `fx_vol_*.png`, 64 cells a side, 32 moments, about 8 MB of video memory each)
  and marched through by `shaders/fx_volume.gdshader`, so they are right from every side, stop at the ground and shade themselves.
- Ten of them, by munition (`effects.VOLUMES`): artillery (two), tank shell and rockets, missile and shaped charge, bomb, grenade
  and bomblet, fuel, a burst in the air, dust, the smoke column. A new one is a kind in `blast_sim.cpp` (main), a row in `KINDS`
  and in `VOLUMES`, and its film in `FILM_OF`.
- They **flow**: `fx_way_*.png` holds how far everything has come since the moment before, and the shader carries both moments,
  and the billows, along it instead of fading one into the other. The billows also push the smoke about (`ragged`), or the puffs
  are as round as balloons.
- Tuned on 2026-12-30 beside Defilade's own Steam pictures and clips: a glare first (`fx_glare.gdshader`), then a crown of thin
  earth spikes lit from its foot (`ember`), golden fire, and a hard difference between the sunny and the shaded side.
- One body a burst, at most 14 / 7 / 3 at a time (High / Balanced / Low); past that, and on Minimum, the films play. Balanced and
  Low look at one moment instead of two (`quick`).
- What a burst does to its surroundings (`blasts._reach_out`, seen only, harm stays in `firepower.gd`): a wave bends grass, crops
  and trees (`blast_wind.gdshaderinc`, four `blast_*` shader globals), close trees fall over (never across a vehicle or a building), vehicles rock, walls shed dust,
  the fire lights the ground and the smoke shades it.
- The bodies' box sizes are in `fx_vol_boxes.json`: `export_presets.cfg` has to name that folder or the released game lacks it.
- `tools/blast-film.gd -- <folder>` films bursts in a real match with the camera going round them. Packed 3D textures are slow on
  the software renderer: for long films set `compress/mode=3` in `fx_vol_*` and `fx_way_*.png.import`, and back to 2 before committing.
- `tools/blast-stage.gd` photographs every burst and trail on a small stage in seconds, without a match.
