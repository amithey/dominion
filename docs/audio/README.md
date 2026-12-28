# DOMINION native audio

Use Settings → Sound. Mix presets change eight relative levels and leave Master alone.
The two speech options start off. Unit responses use installed system voices. National
languages follows the player's nation with English fallback. Reports read English HUD
text. If no suitable voice exists, text and earcons still work. Speech bypasses the
Godot mixer and cannot appear in a Godot WAV capture.

## Playback

- scripts/audio.gd owns the listener, global buses, master limiter, existing one-shot
  effects, wind and surf. The original shared effects remain under audio/.
- scripts/soundscape.gd owns the new bank and groups nearby local sources every
  140 ms. A group is a bus, sound and 38-unit cell. The top 16 groups play at
  normal quality and 8 at low quality, in addition to the existing effect pool.
  Camera distance, group priority and panel focus affect the mix. Zooming out to
  270 removes local groups. Unit visibility uses the rendered node and fog rules.
  Buildings require current sight for rivals. Position-only effects check sight
  at the effect point. Stealth interactions still need live gameplay review.
- soundscape.gd TRIM holds the designed level of each bus, which is what 100% on a slider
  means. The score is mastered much louder than the local loops play, so check the balance
  with audio-balance-check after changing either.
- scripts/ambience.gd blends city, nature, crisis and strategic room ambience.
  Atlas uses frost, shore, water, vegetation and seasonal dusk cues. Seasonal
  dusk is an approximation. The water bed also covers open sea beneath surf.
- The score plays three 24-second stereo parts in sync. Horizon carries the
  harmony, Council adds tension, Frontier takes over during local battles.
  Important cues briefly lower music. Turning adaptive music off returns to Horizon.
- scripts/radio_lines.gd maps 31 country IDs to short selection and order phrases.
  The mappings are defaults for gameplay. Advisors use the existing report feed.
- No scene players or voice handles are serialized. Starting or restoring clears
  local playback, transient effects, queued speech and battle intensity.

## Reproduction and provenance

From native/godot run python tools/compose_audio.py with NumPy and SciPy, then
run Godot 4.7.2 with --headless --import. The 104 new PCM WAVs are synthesized
by the included generator from waveforms, seeded noise and an original score.
No external samples or voice recordings were bundled in this bank. Existing
assets retain their project provenance. Track WAV files and their .import files.
Loop points are set at playback. AUDIO_ASSET_MANIFEST.csv lists PCM checksums,
duration, channels, peaks and RMS. AUDIO_COVERAGE.csv lists the runtime profiles.

## Checks

Run each script with Godot --headless --script res://tools/<name>.gd.

| Script | What it measures |
| --- | --- |
| audit-audio | Bank, buses, presets, all unit movement profiles, flight states, removal, facility lookup, representative construction and repair, language keys, visibility, pooling and JSON reload |
| audio-balance-check | Recorded level of vehicles, footsteps, warnings, clicks and shots against the music |
| audio-overhaul-check | Existing effects, music transitions and ambience regression |
| capture-soundscape | A live match recorded to build/soundscape-preview.wav with movement, notices, a nearby effect and a deliberate mute at the end |

The audit writes build/audio-coverage.csv and build/audit/audio.txt. Copy the
coverage CSV here after changing definitions. Profiling with physical devices,
high unit counts and split speaker configurations remains open. The headless
test uses 100 co-located unit records to exercise grouping.

## Further work

Listen on speakers and headphones, test installed voices and review translations
with native speakers. Extend the shared sound families with model-specific
recordings, additional secondary actions, more terrain detail, longer musical
development, national themes and a dedicated radio and subtitles interface.
Current presets adjust levels. Night is a quieter mix. The current implementation
targets the native Godot game.
