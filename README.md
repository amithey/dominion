# DOMINION — native PC strategy game

[![Tests](https://github.com/amithey/dominion/actions/workflows/tests.yml/badge.svg)](https://github.com/amithey/dominion/actions/workflows/tests.yml)

DOMINION is a real-time strategy game of nations for Windows: cities, supply, research, diplomacy, espionage and war.
It is built with Godot 4.7 in `native/godot`. Steam is the intended distribution target; this repository does not claim a
published Steam release.

**Current version: 1.1.0 ALPHA.** Playable start to finish, but little tested: expect rough edges.

## Play

Download `DOMINION-Setup.exe` from the [latest release](https://github.com/amithey/dominion/releases) and run it.
Windows may warn about an unrecognised publisher, because the installer is not code-signed yet. Releases are alpha
pre-releases on GitHub, and the download link on the portfolio points at the latest one.

The main menu shows the installed version. Saves and settings are kept in `%APPDATA%\DOMINION`; saves from earlier
versions load. Press F1 for controls and F11 to switch between a window and full screen. Campaigns can continue after
victory or defeat. If something goes wrong, use **Report a problem** (About, Esc menu or F1).

From a source checkout on Windows, double-click `Start-Game.bat`, or run `dist/DOMINION.exe` after a release build.

## What is new in 1.1.0 ALPHA

- **From one soldier to the whole world:** the mouse wheel (or `Z`) runs without a break from a single battle to a
  political world map, with army counters that take orders, nation plates, and a World Affairs panel for talks, treaties
  and war. New map: The Old World, 2,400 m with 13 starts from London to Tokyo.
- **Buildings break where they are hit:** holes, cracks, falling pieces, smoke and fire at the place of impact, collapse
  into rubble, and repairs that close the holes. New explosions, craters and debris.
- **Construction sites:** plans, excavation, scaffolding and a crane; turn a building while placing it, drag defence
  lines, and send workers to repair together.
- **Smarter soldiers and more command:** cover, pinning, rescue of the wounded and surrender; unit groups, routes, smoke,
  falling back, armour facing and broken tracks.
- **Supply lorries** to escort and ambush in wartime, and two new match types: **Defence** and **Front line**.
- **A new look:** camouflage, wear and mud on vehicles, rebuilt soldiers, lasting tracks, real tree crowns, tall-grass
  fields, whole snow and warmer light.
- **Living Earth and sound:** climate-aware land, changing weather, wildlife, photo mode, an adaptive score, and nearby
  sounds given priority.
- **Fixes:** workers no longer stick beside parked vehicles, wheels no longer sink into the ground, howitzers and rocket
  launchers fire from the turret, and rival aircraft without a base run out of fuel.

Earlier versions are described in [native/README.md](native/README.md) and on the
[releases page](https://github.com/amithey/dominion/releases).

## Develop and validate

Read [native/README.md](native/README.md) and [native/HANDOFF.md](native/HANDOFF.md) for the engine, build requirements
and implementation details.

- Native source: `native/godot`.
- Prepare assets: `native/prepare-desktop.ps1` copies the CC0 art from `assets/` into the Godot project.
- Checks: `native/run-tests.ps1` (Windows, PowerShell); `-Quick` runs the quick suite, `-Exported` checks the built executable.
- Continuous integration: [.github/workflows/tests.yml](.github/workflows/tests.yml) runs `run-tests.ps1 -Quick` with
  headless Godot on six parallel Windows machines for every push to `main` and every pull request.
- Release build: `native/build-windows.ps1` builds the committed source and the installer; `native/verify-release.ps1`
  checks the result. Each release bumps the version in `native/godot/project.godot`, `native/godot/export_presets.cfg`
  and `native/godot/tools/alpha-check.gd`, and adds `native/release-notes/<version>.md`. The **Release build** workflow
  ([release.yml](.github/workflows/release.yml), run by hand) does the same on GitHub and leaves a draft pre-release.
- Latest audit: [FIXES-AUDIT-2026-11-18.md](native/FIXES-AUDIT-2026-11-18.md) (earlier: [customer review round 5](native/CUSTOMER-REVIEW-ROUND-5-2026-10-30.md),
  [1.0 alpha report](native/ALPHA-1.0-REPORT.md)).

The game began as a browser prototype; that version is retired and no longer in the repository (it is in the git
history up to the commit that removed it).

## Licence

DOMINION is proprietary: copyright (c) 2026 Amit Heymans, all rights reserved (see [LICENSE](LICENSE)). The source is
public for reference; copying, modifying or redistributing it needs written permission. Official builds may be
installed and played for personal use. Versions released before 26 November 2026 (up to 1.0.8 ALPHA) were under
the MIT License, which still applies to those versions.

Third-party work keeps its own licence. The Godot Engine is MIT-licensed. The art in `assets/` (Kenney, Quaternius,
ambientCG, Poly Haven) is CC0 / public domain, with the details in [assets/models/EXTERNAL_ASSETS.md](assets/models/EXTERNAL_ASSETS.md)
and the licence files beside each pack. The Cinzel and Fira Sans fonts are under the SIL Open Font License 1.1
(`native/godot/ui/fonts`). The installer ships [THIRD-PARTY-NOTICES.txt](native/installer/THIRD-PARTY-NOTICES.txt).
Everything else (vehicles, ships, aircraft, effects, sounds, portraits and the interface) is original to DOMINION, made
in code, in Blender or with image generation.
