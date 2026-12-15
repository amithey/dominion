# DOMINION performance and stability checks

Run from the repository root with the Godot 4.7.2 console build in .local-tools/godot. Use the same machine, power profile and screen settings for both revisions. Run the timed suites serially with other heavy tasks closed.

## Focused regressions

```powershell
& ./native/run-tests.ps1 -Only 'save-integrity-check,save-location-check,match-release-check,gameplay-state-audit'
& ./native/run-tests.ps1 -Only 'grass-profile,fog-paint-check,model-reuse-check,audit-nature'
```

The runner prints a JSON report path and keeps each suite's output and error logs in the run directory. Use -Only with comma-separated script names without the .gd extension. Without -Only the existing full suite runs. Graphics checks require -WindowedChecks.

## Timing

```powershell
& ./native/run-tests.ps1 -Only 'performance-check'
& ./native/run-tests.ps1 -Only 'performance-check' -WindowedChecks
```

The headless run tests simulation and loading. The windowed run also measures 1,000 rendered frames after 60 warm-up frames in a 1280 × 800 battle. The test fixes the initial random seed to 412. Timing and the number of steps completed while loading may still vary. Compare the printed unit counts and repeat runs before attributing a change to code.

* P99 is the frame time at the 99th percentile. Lower is better.
* 1% low uses the mean time of the slowest ten frames. At this sample size 0.1% low represents just one frame.
* Static memory is Godot's own monitor. It excludes some driver and operating system allocations.
* The manual simulation steps use 1/15 second of game time. Their durations are CPU costs, not measured FPS. The profiler has nested timers, so summing all entries double-counts work.
* The fog test compares CPU image data on every update. Its timings cover only that task.
* The grass fixture checks 80,000 normals, instance counts and a layout fingerprint. Run it on the pinned engine version before changing expected values.

Keep failed timing budgets visible in the report. Inspect script and shader errors even when all numerical thresholds pass.
