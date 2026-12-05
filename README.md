# DOMINION — native PC strategy game

[![Tests](https://github.com/amithey/dominion/actions/workflows/tests.yml/badge.svg)](https://github.com/amithey/dominion/actions/workflows/tests.yml)

DOMINION is a real-time strategy game of nations for Windows: cities, supply, research, diplomacy, espionage and war.
It is built with Godot 4.7 in `native/godot`. Steam is the intended distribution target; this repository does not claim a
published Steam release.

**Current version: 1.0.10 ALPHA.** Playable start to finish, but little tested: expect rough edges.

## Play

Download `DOMINION-Setup.exe` from the [latest release](https://github.com/amithey/dominion/releases) and run it.
Windows may warn about an unrecognised publisher, because the installer is not code-signed yet. Releases are alpha
pre-releases on GitHub, and the download link on the portfolio points at the latest one.

The main menu shows the installed version. Saves and settings are kept in `%APPDATA%\DOMINION`; saves from earlier
versions load. Press F1 for controls and F11 to switch between a window and full screen. Campaigns can continue after
victory or defeat. If something goes wrong, use **Report a problem** (About, Esc menu or F1).

From a source checkout on Windows, double-click `Start-Game.bat`, or run `dist/DOMINION.exe` after a release build.

## What is new in 1.0.10 ALPHA

- **Stability & save/load safety:** fixed freed-node crashes when saving or stepping carrier/airbase flight logic after
  a parent carrier or base is destroyed; fixed save-restore `game_time` ordering and full naval-navigation / cache reset
  on `clear_match()`.
- **Gameplay, AI & missile fixes:** anti-radiation missiles now lock only onto hostile emitters (never neutral/allied
  SAMs), detect `shortRangeSAM`/`counterBatteryRadar`/`ewVehicle`, and silence surviving emitters for 30 s; rival AI
  respects Era 1–5 research/programme gates instead of unlocking future units at Regional tech, while fielding its full
  combat roster.
- **Visual-dynamics & physics fidelity:** bound and synced `Turret_LOD1` and `Radar_LOD1` across all 803 unit models so
  turrets and radars articulate smoothly at default RTS camera zoom; fixed `orca` XLUUV submergence and removed surface
  foam wakes on submarines; restored authored gun rest pitch, aircraft land crash `Wreck` swaps and sea sinking, carrier
  return roll leveling, rotorcraft/tracked audio mapping, and `game_time`-locked soft-pause determinism.
- **Blender 5.2 3D assets (45 models):** repaired 20 drone/UAV `.glb` models (removed corrupt orphan GLTF nodes and
  oversized hubs swallowing small propellers) and added 25 new `.glb` models covering `supplyTruck` (10 national trucks),
  `raider` (B-21), `sixthGen` (6 fighters), `wingman` (4 CCAs), `orca` (2 XLUUVs), and `railgunShip` (2 warships).
- **Performance & cleanup:** pooled selection rings, cached shadow meshes, repaired LOD0 distance culling, cached
  operating-cost lookups, skipped dead `.glb` material overrides, and cleaned up unreachable code across 8 scripts.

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
  and `native/godot/tools/alpha-check.gd`.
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
