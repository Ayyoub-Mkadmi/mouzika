# Repeatable Android performance validation

## Conditions and measurement rules

Use the same phone, network, audio output, build mode, song IDs, and cache state for every comparison. Run at least five trials per case and report median and p95 with raw trial values. Record device model, Android version, app commit, network type and signal, date, battery saver state, and whether the song is downloaded or cached. A debug APK is useful for functional checks; use the same release or profile build for latency comparisons.

**Audible startup** is the interval from the user's tap to the first audible output, measured with a synchronized tap/audio recording or loopback capture. Player `playing`, position advancement, and source readiness are separate proxies and must be labeled as such. The existing `tool/device_audio_performance_check.dart` measures source readiness and position, not audible startup.

## Device capture

From PowerShell in the Flutter project directory, with Android SDK platform tools installed:

```powershell
$adb = Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe'
& $adb devices -l
& $adb shell am force-stop com.example.mouzika
& $adb shell am start -W -n com.example.mouzika/.MainActivity
& $adb shell dumpsys meminfo com.example.mouzika
& $adb shell dumpsys cpuinfo | Select-String 'com.example.mouzika'
& $adb shell run-as com.example.mouzika du -k cache files
```

For a warm launch, press Home and repeat `am start -W` without force stopping. Save `am start -W` `TotalTime` and `WaitTime`; these measure Activity startup, not visible home content. For an end to end startup, screen record or capture first meaningful home render with a synchronized clock. Use `adb logcat -c` before each trial and export `adb logcat -d -v threadtime` after it. Redact credentials and URLs from shared logs.

## Scenario matrix

| Scenario | Start condition | Measure |
| --- | --- | --- |
| Cold and warm startup | Force stop vs Home; same cache | Activity launch and first useful home render |
| Local, cached remote, uncached remote tap | Same track and output; controlled cache state | Tap to audible, source resolution, player preparation separately |
| Next track | Two known playable queue entries | Last audible sample of A to first of B; note local/remote mix |
| Search, discovery, artwork | Same query/home state | Tap to useful result, cover render, request count |
| Download | Same file, uncached, stable network | Tap to playable file, bytes/time, failure state |
| Long session | At least 60 minutes, mixed queue, navigation and background/foreground | Interruptions, queue order, PSS/CPU every 5 minutes, storage, subscriptions/log errors |

Capture network request duration and resolver duration separately from player preparation and audible startup. Compare cold and warm cache trials only within the same category. Check that combined temporary/history audio remains at or below 500 MiB after each completed operation; explicit user downloads are outside that budget. Inspect `.part` files after cancellation and restart.

## Current execution

On 2026-11-29, `adb devices -l` returned no connected devices in this workspace. No new physical-device scenario or audible latency trial was executed for the current changes. The earlier installed APK and isolated source-ready timings belong to a previous revision and are not a comparable baseline.
