# External 3D assets and textures

Everything in `assets/` is distributed under Creative Commons Zero (CC0 1.0 /
public domain) by its creators. `native/prepare-desktop.ps1` copies the files
the game uses into the Godot project.

- Quaternius, **Toon Shooter Game Kit** — `quaternius-characters/CharacterSoldier.glb`
  - https://poly.pizza/bundle/Toon-Shooter-Game-Kit-qraiSXoAru
- Quaternius, **Downtown City MegaKit (Standard)** — `quaternius-downtown/`
  - https://quaternius.com/packs/downtowncitymegakit.html
- Quaternius, **Farm Buildings Bundle** — `quaternius-farm/`
  - https://poly.pizza/bundle/Farm-Buildings-Bundle-ppbnhEfNEt
- Quaternius, **Animated Tanks Pack** — `quaternius-tanks/` (see its `LICENSE.txt`)
  - https://quaternius.com/packs/animatedtanks.html
- Kenney, **City Kit (Commercial)** — `kenney-city/` (see its `LICENSE.txt`)
  - https://kenney.nl/assets/city-kit-commercial
- Kenney, **Suburban Houses Pack** — `kenney-suburban/`
  - https://poly.pizza/bundle/Suburban-Houses-Pack-dZQwy8vcDv
- ambientCG, terrain textures — `../textures/terrain/` (see its `LICENSE.txt`)
  - https://ambientcg.com
- Poly Haven, architecture textures — `../textures/architecture/` (see its `LICENSE.txt`)
  - https://polyhaven.com

The downloaded materials were integrated and, where appropriate, optimized or
restyled for the game's RTS camera and physically based rendering pipeline.
The city kit's `Textures/colormap.png` palette was restored from Kenney's
official CC0 release.

## Sound recordings (CC0)

Used by `native/godot/tools/compose_battle.py` to build `native/godot/audio/battle/`:
The Free Firearm Sound Library (Ben Jaszczak and others), USC Optical Sound Effects Library (Craig Smith, University of Southern California; explosions, cannon, artillery, mortars), rubberduck's CC0 packs, Kenney **Impact Sounds**, Ben Burnes **Micro Pack: Chairmat**.
