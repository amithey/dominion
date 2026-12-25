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
- **Rebuild the models:** `python3 tools/models/blender/build_places_all.py [key ...]` (pip `bpy`, about 40 s for all 146;
  homes excluded), then `godot --headless --import`.
- **Pictures** (Vulkan, with xvfb): `tools/building-look-views.gd` (small stage, under a minute; `snow` and `wet` modes) and
  `tools/building-match-views.gd` (a base in a real match, about 3 minutes).
- **Cost:** 9.5% longer frames than before in eight views on the software renderer. Not measured on a real graphics card.
