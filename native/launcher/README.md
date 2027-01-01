# The DOMINION launcher

A small Windows program (WPF on .NET Framework 4.7.2, which Windows 10 and 11 have) that a player installs once. It shows
what is new, brings the game up to date by downloading only what changed, mends damaged files and starts the game.

## How an update works

1. The build cuts the game into pieces of about 20 KB, where the content says so (`core/Chunks.cs`), and packs every
   different piece once into `update.pack`. `update.index` lists the pieces of each file, `update.json` names the version.
2. The launcher asks GitHub for the public releases and takes the newest one that carries these three files.
3. It cuts the game that is installed in the same way, copies the pieces it already has, and fetches the others from
   `update.pack` with range requests (six at a time; a cut line goes on where it stopped).
4. The new files are put together in `.update`, checked whole (SHA-256), and only then change places with the old ones.
   The installed game keeps working until that moment, also after a power failure.

So a player goes from any version to any other in one step, also from a game that the old installers put there, and "Check the
game files" is the same work with every file read again.

Measured: 1.3.0 to 1.4.0 is 46 MB instead of the 677 MB installer. Nearly all of that is the random numbers Godot gave to
1,200 unchanged models; `godot/tools/steady-scenes.gd` removes them, from the first version built with it.

## No playing past an update

While an update is out and not installed there is no way to start the game from the launcher: not while it looks for one, not
after CANCEL, and not when the update fails. A launcher that has stood open for five minutes looks again when PLAY is pressed.
Only without a connection, when nobody can know of an update, the installed game can be played.
So a published release that cannot be installed stops every player: publish only what the Release build has checked.

## Releasing

Run the **Release build** workflow as before. The draft now also holds `update.json`, `update.index`, `update.pack`,
`DOMINION-Launcher.exe` and `DOMINION-Launcher-Setup.exe`. **Publishing the draft is what sends the update out**; nobody
sees a draft. All files of a release must stay together under these names.

- Test version: give the workflow a number in `test`. The tag becomes `v<version>-test<n>`, and once published only
  launchers with "Get test versions" switched on offer it. It is still a public page on GitHub.
- A change of the launcher needs a higher `<Version>` in `app/Launcher.csproj`; launchers then replace themselves first.
- Do not change the figures in `Cutter` or the name of a file lightly: the next update would be a full download. When the
  form of `update.index` changes, raise `KnownFormat`, and the launcher in the same release must know it.

## Where things are

- The game: the folder of the launcher, or `%LOCALAPPDATA%\Programs\DOMINION` when that one cannot be written to.
- Settings, log and the last list of versions: `%LOCALAPPDATA%\DOMINION Launcher`.
- `core/` the engine, `app/` the window, `pack/` the tool that makes update files (`dominion-pack`), and its checks.

## Checks

- `dotnet run --project native/launcher/pack -- test`: the engine, on any system.
- `native/launcher/check.ps1`: the built launcher on Windows, with pictures of the window (workflow `launcher.yml`).
- `release.yml`: the small installer, a full install, a repair and an update from the newest published version, with the real game.
- Try a build by hand: `DOMINION-Launcher.exe --source dist\update --dir C:\some\folder`.

The launcher is not code-signed, so Windows may warn at the first start, as it does for the installer.
