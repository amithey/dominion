# Speed and graphics levels (25 December 2026)

Measured with `tools/speed-census.gd` on one grown match (184 units, a town, a base), 1280x800, Vulkan on a software renderer. Draw calls and
triangles carry over to any computer. **Frame times do not**: they only rank the views and levels. No real graphics card has been measured yet.

## What was slow and what changed

| | before | after |
|---|---|---|
| draw calls, battle | 3,927 | 909 |
| draw calls, map seen from the theatre | 2,550 | 996 |
| draw calls, street | 2,766 | 864 |
| shadow triangles, battle | 1.16 M | 0.59 M |
| shadow triangles, theatre | 479,000 | 12,000 |
| worst stall when the wheel crosses into another zoom level | 509-920 ms | 27-49 ms |

- **Units** were 30 to 200 separate pieces each. `import/weld_unit.gd` welds everything that moves together when a model is imported, and keeps each
  piece's paint role in a vertex channel (`scripts/welded.gd`, `shaders/roles.gdshaderinc`). The look is unchanged.
- **Land and sea** are cut into tiles (`scripts/tiles.gd`), so that what is off screen, and its shadow, is not drawn.
- **Changing zoom level** rebuilt the interface theme once per style; it now does so once in all (`scripts/ui_theme.gd`).

A new unit model needs `import_script/path="res://import/weld_unit.gd"` in its `.glb.import` file. `tools/weld-check.gd` fails without it.

## Levels (`scripts/graphics_levels.gd`)

Frame time on the software renderer, for comparison between levels only:

| | Ultra | High | Balanced | Low | Minimum |
|---|---|---|---|---|---|
| battle | 3,310 ms | 2,468 | 1,560 | 749 | 598 |
| theatre | 1,917 ms | 1,764 | 1,239 | 605 | 613 |

Ultra is what High used to be. High leaves out bounced light. Low now also drops the land's own shadow, draws a simpler ground and coarser distant
models; Minimum is new. Every level has a ceiling on the pixels it draws, so a 4K screen does not cost four times as much. The interface is always
drawn at full resolution. Some runs shared the processor, so take differences under a fifth as noise.

## Automatic choice (`scripts/graphics_auto.gd`)

The first level comes from the kind and name of the graphics chip. In play, two readings in a row (2.5 s each) slower than 40 frames a second drop a
level, if the graphics card is what holds the game up; the player is told, and that level is not tried again on the same computer and screen. A card with
much time to spare gets one level more in the next match. Picking a level by hand turns this off. The thresholds are first guesses.

Checks: `tools/graphics-levels-check.gd`, `tools/weld-check.gd`.

## First measurement on a real graphics card (28 December 2026)

GeForce GTX 1650 (4 GB), Ryzen 7 3800XT, 1920x1080, all open work joined, `tools/speed-census.gd` with the size as its sixth argument.
Drawing only (the simulation stands still), milliseconds a frame:

| | Ultra | High | Balanced | Low | Minimum |
|---|---|---|---|---|---|
| town | 26 | 20 | 11 | 13 | 6 |
| street | 26 | 24 | 17 | 20 | 17 |
| base | 20 | 18 | 10 | 7 | 5 |
| battle, about 1,000 men | 35 | 33 | 27 | 20 | 16 |
| theatre | 22 | 20 | 11 | 10 | 8 |

The men of the squads cast their shadows with their full bodies, four times over: 9.9 million triangles in the battle. They now have a light body
for the shadow (2.2 million). The battle takes 18 ms on Balanced and 16 on Low; High is held up by what is seen, not by shadows (32 ms).
