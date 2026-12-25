# The look of the buildings (2026-12-25)

The buildings a player places now look used and built for a purpose, in the realistic style of the rest of the game.

- **Weather and use.** `godot/shaders/weathering.gdshaderinc` puts rain streaks, splashed earth, rust, sun-bleached paint,
  felt roofs, sheet-metal seams, moss, wet and snow on every wall. `building.gdshader` uses it for whole walls and
  `building_wound.gdshader` for broken ones. How much each material role gets is in `AGE` in `scripts/building_models.gd`.
  Glass, lamps and flags keep a standard material.
- **`BModels.plain(material)`** gives the standard material behind a weathered one. Code that reads a wall's colour or
  textures (wounds, fires, building sites) must go through it.
- **Models.** `tools/models/blender/bl_plant.py` holds the shared plant: tanks, columns, pipe racks, galleries, headframes,
  rooftop units, gate houses. Refinery, chip fab, mines, oil well and solar farm are rebuilt; barracks, factory, power
  plant, warehouse, laboratory, water works and strategic complex are improved.
- **Every other building.** The second round covers all the rest: military, harbours and transport, offices, leisure, worship
  and the civic buildings in all seven regional styles. `bl_dress.py` holds what they share: felt roofs with parapets and
  machinery (`deck`), downpipes, quoins, cornices, rows of windows on the sides and back (`windows`), curtain walls, lettered
  signs (`sign`), hedges and beds, iron railings, razor wire, banks and rock, swept tile roofs. Windows, columns, pediments and
  roofs in `bl_civic.py` are richer for every building that uses them. Colours are pulled towards faded paint in `bl_kit.py`.
- **New models:** the fishing platform (`build_fishing_platform.py`) and the four field works (`build_fortification.py`: trench,
  dugout, hedgehog, anti-tank ditch), which were plain boxes built in code. That code stays as a fallback.
- **Rebuild the models:** `python3 tools/models/blender/build_places_all.py [key ...]` (pip `bpy`, about 45 s for all 151;
  homes excluded), then `godot --headless --import`. New glb files need `git add -f` with their `.import`.
- **Pictures** (Vulkan, with xvfb): `tools/building-look-views.gd` (small stage, under a minute; `snow` and `wet` modes) and
  `tools/building-match-views.gd` (a base in a real match, about 3 minutes).
- **Cost:** 14.6% longer frames than before both rounds, summed over eight views on the software renderer (9.5% after the first).
  The models hold 1.7 times the triangles of the first round. Not measured on a real graphics card.
