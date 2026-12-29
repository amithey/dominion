# DOMINION — native PC strategy game

[![Tests](https://github.com/amithey/dominion/actions/workflows/tests.yml/badge.svg)](https://github.com/amithey/dominion/actions/workflows/tests.yml)

DOMINION is a real-time strategy game of nations for Windows: cities, supply, research, diplomacy, espionage and war.
It is built with Godot 4.7 in `native/godot`. Steam is the intended distribution target; this repository does not claim a
published Steam release.

**Current version: 1.3.0 ALPHA.** Playable start to finish, but little tested: expect rough edges.

## Play

Download `DOMINION-Launcher-Setup.exe` (2 MB) from the [latest release](https://github.com/amithey/dominion/releases) and
run it once. The launcher downloads the game, and from then on only what changed in each new version. `DOMINION-Setup.exe`
holds the launcher and the whole game, for a computer without a good connection. (Releases up to 1.4.0 have no launcher:
there, take `DOMINION-Setup.exe`.) How it works: [native/launcher/README.md](native/launcher/README.md).
Windows may warn about an unrecognised publisher, because the installer is not code-signed yet. Releases are alpha
pre-releases on GitHub, and the download link on the portfolio points at the latest one.

The main menu shows the installed version. Saves and settings are kept in `%APPDATA%\DOMINION`; saves from earlier
versions load. Press F1 for controls and F11 to switch between a window and full screen. Campaigns can continue after
victory or defeat. If something goes wrong, use **Report a problem** (About, Esc menu or F1).

From a source checkout on Windows, double-click `Start-Game.bat`, or run `dist/DOMINION.exe` after a release build.

## What is new in 1.3.0 ALPHA

- **A country from the start:** a capital, cities and villages under their real names, joined by roads, with people who
  move, pay taxes and flee. Regions with a budget of their own, and mayors who build. If the capital falls, the
  government goes on from another city. New Game can still start from scratch.
- **Every nation as in life:** all 31 nations have the units, weapons and buildings the real ones have, no more and no
  less, and their own flags.
- **A world with reasons:** wars need a cause. Quarrels grow over borders, ore and deeds, and can be talked over. A
  limited operation is not a war.
- **Rivals that use the whole game:** they besiege towns, land troops, raid, sanction, threaten and make terms, also
  among themselves.
- **Missiles, drones and aircraft as in life:** reach, speed and flight path by type, interceptors that can miss,
  fuel, tankers, forward bases and evasive turns.
- **Prices and squads:** every nation has a market of its own, and a soldier is trained as a whole squad.
- **National projects:** 191 of them, six or seven for each nation, with loans, delays and audits. Rebuild towns and
  send aid when money piles up.
- **The high command:** generals for the posts that run a war; whom you choose matters.
- **Fewer messages:** urgent ones open a card, the rest join one icon a subject.
- **Faster:** new graphics levels and lighter battles, measured on a real graphics card.
- **Fixes:** a crash on the first start, and a match that stood still after an order to fire at the ground.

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
