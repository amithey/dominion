# DOMINION — native PC strategy game

[![Tests](https://github.com/amithey/dominion/actions/workflows/tests.yml/badge.svg)](https://github.com/amithey/dominion/actions/workflows/tests.yml)

DOMINION is a real-time strategy game of nations for Windows: cities, supply, research, diplomacy, espionage and war.
It is built with Godot 4.7 in `native/godot`. Steam is the intended distribution target; this repository does not claim a
published Steam release.

**Current version: 1.2.0 ALPHA.** Playable start to finish, but little tested: expect rough edges.

## Play

Download `DOMINION-Setup.exe` from the [latest release](https://github.com/amithey/dominion/releases) and run it.
Windows may warn about an unrecognised publisher, because the installer is not code-signed yet. Releases are alpha
pre-releases on GitHub, and the download link on the portfolio points at the latest one.

The main menu shows the installed version. Saves and settings are kept in `%APPDATA%\DOMINION`; saves from earlier
versions load. Press F1 for controls and F11 to switch between a window and full screen. Campaigns can continue after
victory or defeat. If something goes wrong, use **Report a problem** (About, Esc menu or F1).

From a source checkout on Windows, double-click `Start-Game.bat`, or run `dist/DOMINION.exe` after a release build.

## What is new in 1.2.0 ALPHA

- **Three levels of command:** the interface changes with the mouse wheel. Close: squads, five battle drills and rules
  of fire. Middle: divisions, plans, towns that change hands with their buildings, occupation and mayors. Far: blocs,
  ministers, laws, elections, crises and peace terms. Politics can be switched off in New Game, and older hotkeys
  still work.
- **Policies that last:** sanctions, export controls and other national policies stay in force until they are lifted,
  for you and for rivals.
- **Units with weight:** tanks take time to turn and to stop, reverse with their front to the enemy, and steer round
  corners. Wheels and tracks turn, helicopters circle their target, and soldiers move in a loose string.
- **Real cities:** blocks of houses round courtyards in seven regional styles, streets that join from district to
  district, traffic, and lit windows and street lamps at night. In war, houses fall one by one, are rebuilt inside
  scaffolding, and troops take a town block by block.
- **Guns, rockets and missiles:** bursts with tracers, and a flight path, motor and smoke of its own for every
  missile, shell, bomb and torpedo. New strikes, ricochets, flares and sounds.
- **Nuclear and tactical weapons:** stores you can see, lorry shipments that can be ambushed, a launch countdown you
  can call off, air or ground bursts, warnings on screen, and a new mushroom cloud.
- **Day, night and seasons:** four days a year with sunrise, moonlight and morning mist. Snow comes down from the
  heights, leaves turn on the hills first, and lakes freeze in cold lands.
- **Every unit detailed:** plates, crew kit, commanders in their hatches, painted jets, weathered ships, and new
  robots.
- **Every building remade:** roofs, windows, signs and yards, with rain streaks, rust, moss and snow.
- **Steadier:** a damaged save is refused before the running match is touched, and memory is freed when a match ends.
- **Fixes:** rivals no longer stop short of a landing at sea, soldiers no longer give up a march at the corner of a
  lake, and tanks no longer circle in a street.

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
installed and played for personal use.

Third-party work keeps its own licence. The Godot Engine is MIT-licensed. The art in `assets/` (Kenney, Quaternius,
ambientCG, Poly Haven) is CC0 / public domain, with the details in [assets/models/EXTERNAL_ASSETS.md](assets/models/EXTERNAL_ASSETS.md)
and the licence files beside each pack. The names, places and
populations of real cities and villages (`native/godot/scripts/gazetteer.gd`) come from GeoNames (geonames.org), CC BY 4.0. The Cinzel and Fira Sans fonts are under the SIL Open Font License 1.1
(`native/godot/ui/fonts`). The installer ships [THIRD-PARTY-NOTICES.txt](native/installer/THIRD-PARTY-NOTICES.txt).
Everything else (vehicles, ships, aircraft, effects, sounds, portraits and the interface) is original to DOMINION, made
in code, in Blender or with image generation.
