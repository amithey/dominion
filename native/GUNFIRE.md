# Guns, rockets and missiles in flight

What a weapon does where it lands is in [FIREPOWER-PHYSICS.md](FIREPOWER-PHYSICS.md). This is everything before that:
the muzzle, the round on its way, and what it does to the thing it strikes in the first instant.

## Files (native/godot)

| File | What it holds |
|---|---|
| `scripts/ordnance.gd` | The tables. `GUNS`: rounds in a burst, rate, speed, tracer, flash, sound, recoil. `FLIGHTS`: the path a missile, rocket, shell, bomb or torpedo flies, its motor, its smoke, its body. `GUN_OF`: which unit has which gun |
| `scripts/gunfire.gd` (`effects.shots`) | What is seen: muzzle flashes, volleys, strikes on earth, water, armour, walls and men, ricochets, backblast, trails, foam, decoy flares |
| `scripts/shot_fields.gd` (`effects.shots.air`) | Two MultiMeshes that hold every streak (1,536) and every puff (3,072). The shaders move them, so the processor touches a round once, when it is fired |
| `shaders/fx_streak`, `fx_puff`, `fx_plume` | Tracers and sparks, smoke and dust, the flame of a motor |
| `scripts/missiles.gd` (`MOTORS`, from `_lift_off` down) | The same for the conventional missiles of the silo. Nuclear and special ones have their own look |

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
