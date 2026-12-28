# A hundred matches, each played differently (2026-12-28)

Played on the four works of the day joined (PRs 45, 46, 47, 48): 100 matches, 17 hours of play, 31 nations, 19 maps, three levels, ten ways to play
(builder, battle groups, field works, navy, air, missiles, diplomat, secrets, saver with a load in the middle, and one that presses any button).
The tester gives orders and asks later whether they came true, looks for units and sites that stand still, reads every text on the screen, looks for
panels that overlap, compares a match before and after a load, and collects the engine's errors.

    python3 native/godot/tools/hundred_matches.py run OUT            # all hundred, about an hour and a half on four cores
    python3 native/godot/tools/hundred_matches.py run OUT --only 5,31 --endless
    python3 native/godot/tools/hundred_matches.py report OUT

Pictures: the tool under a display with `shots=40` (seconds between them).

## Found and mended
- Workers were sent to a great national work, which has its own contractors, and stood there for good; ordinary sites stayed at 0%.
- A ship sent to a lake, or behind a land bridge, waited for ever without a word. She now says there is no route and is free.
- Troops ordered to the edge of the map walked over it; ships could be launched with half the hull in the land at the edge.
- After a load with a town's card open: a script error on every frame (13 of the 100 matches).
- PAUSED, the guide, the missile strip, the rules of a match and the words of a lens lay over each other at the top centre. They stand in a column now.
- Marks of units were drawn over the guide. The desk of matters ran under the small map. The unit card lay over open windows. A town's card lay over the guide.
- "What needs you" ran off the screen with a long nation name; long names were cut without a sign.
- A window could stretch past the bottom of the screen, empty below.
- Words: "1 of 0 ready", "1 units", "You's conduct", "conduct: its conduct", "taxi_in".

Check: tools/hundred-fixes-check.gd (~15 s).

## Seen and left
- Aircraft circle a little past the edge of the map near bases there; ships may sail round the land there. Meant so.
- Units without fuel stand still. Meant so.
- Houses, sight and the crews of a digging squad settle again after a load: small differences, nothing lost.
- `material_storage.cpp:264` comes only from the engine without a display; not looked into further.

## What it does not say
- Difficulty: most plans were given money and stores so that everything could be tried, so their wins say nothing. A treasury over the
  reserve with three towns and four services wins in five minutes, by the rules in victory.gd.
- No real graphics card, no sound, no hand on the mouse.
