# Realistic hits, building damage and explosions (2026-12-24)

Asked for: realistic effects in the style of Defilade; when a building is hit, pieces fall from it and the damage is
where it was really hit.

## What happens now

- **A round meets the wall.** Guns and guided weapons aim at a point on the building's real surface
  (`building_wounds.gd` `aim`, a ray against the model's triangles), and burst there. Bombs and shells that fall come
  from above. Trees, posts and signs do not stop a round.
- **A hole where it struck.** Up to eight per building, sized by the weapon and the damage, with a broken lip, cracks,
  soot and a dark inside with floor slabs (`building_wound.gdshader`). The new edge glows for a moment. Small arms only
  pit the wall. A second hit on the same place widens the hole.
- **Pieces fall from it** (`debris.gd`): chunks, slabs with bars, bricks, beams and sheet metal, by what the wall is made
  of. They are thrown along the shot, tumble, bounce, raise dust where they land, and rubble stays under the hole.
- **Fire and smoke come out of the holes**, not out of the middle of the building.
- **It comes down.** A destroyed building falls from the top over a couple of seconds into a heap of rubble in dust, in
  place of being squashed flat.
- **Repairs close the holes** as strength returns. Saved games keep them.
- **Explosions**: a new film for bursts off the ground, sixteen rendered smoke puffs, a dust ring from the shock wave,
  real sunk craters, flashes along the barrel, shorter light, smoke that follows the light of the day.

## Limits kept

Eight wounds a building, 540 pieces in the air or on the ground at once, wounded walls dressed at most three buildings a
physics step. An aim costs about 0.05 ms and a shell on a building about 0.6 ms. The holes are for the eye: strength and
damage figures are as they were.

Each wounded wall has its own material, because the engine's per-instance uniforms run out at 4,096 meshes, which an
ordinary match passes. The buffer is also raised in `project.godot` (it was already overflowing).

## Tools

- `tools/building-wounds-check.gd`: the test (aim, hole, pieces, repair, save, collapse, cost).
- `tools/building-damage-view.gd`: films single shots on a small stage, in seconds, also without a graphics card.
- `tools/battle-damage-view.gd`: films the same fight in a real match, to compare two versions.
- `native/tools/fx/*.py`, `native/tools/models/blender/build_debris.py`: make the art (Blender; all of it our own).
