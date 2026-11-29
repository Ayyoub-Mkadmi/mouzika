# Device verification

Run from the Flutter project directory. Current evidence and outstanding failures: [work log](WORK_LOG.md).

## Local validation
```powershell
flutter --no-version-check --suppress-analytics test --no-pub
flutter --no-version-check --suppress-analytics analyze --no-pub --no-fatal-infos --no-fatal-warnings
git diff --check
```
Analyzer flags permit existing notices; inspect output and report errors/warnings separately.

## Normal app
```powershell
flutter --no-version-check --suppress-analytics devices
$deviceId = 'REPLACE_WITH_CONNECTED_PHONE_ID'
flutter --no-version-check --suppress-analytics run -d $deviceId --profile --no-pub
```
- Confirm startup, welcome search focus, search results, clear-query behavior, and pagination retry.
- Tap track A then B rapidly: only B should own pending playback/loading status.
- Confirm failures dismiss loading and offer retry. Record exact app-specific error, not credentials.
- Test playing local audio while remote selection/prefetch is pending.
- Do not uninstall/clear app data to work around signing or storage problems without review.

## Isolate native playback from the audio provider
```powershell
flutter --no-version-check --suppress-analytics run -d $deviceId --profile --no-pub -t tool/device_playback_check.dart
```
This explicit diagnostic entrypoint boots the app and plays the bundled MP3. It checks source loading, advancing position, pause, seek, and resume, then logs `MOUZIKA_DEVICE_CHECK` with the result. It leaves playback active briefly for background checks and then pauses. It does not save a song to the library or use the conversion provider.

- Confirm sound manually; position advancement alone is insufficient.
- During the initial automatic checks, do not change tracks or press playback controls.
- After a passed log, background the app and verify media controls; return to Now Playing and check consistency.
- The reported `source_ready_ms` is a bundled-source preparation sample, NOT remote startup latency or a p95.
- Always restore the normal entrypoint afterward:
```powershell
flutter --no-version-check --suppress-analytics run -d $deviceId --profile --no-pub -t lib/main.dart
```

## Narrow log collection
Use `adb -s <device> shell pidof com.example.mouzika` to identify the process, then `adb -s <device> logcat -d --pid=<pid> -s flutter:I AndroidRuntime:E`. Keep only relevant playback/error lines. Do not dump unrelated phone logs, API headers, or preferences.

## Approval history
An earlier phone command was not executed because automatic approval review hit its usage limit. A later normal retry was approved and device work resumed. If this recurs, wait for service recovery or request user guidance; do not circumvent the check.

## Remote audio regression (2026-11-29)

Latest evidence: [AUDIO_LATENCY_FIX.md](AUDIO_LATENCY_FIX.md). Explicit diagnostic:

```powershell
$env:DEBUG = '' # Prevent Gradle command echo, including encoded build configuration.
flutter build apk --profile --target-platform android-arm64 --no-pub -t tool/device_remote_audio_check.dart --dart-define-from-file=.local/provider-keys.json
adb install -r build/app/outputs/flutter-apk/app-profile.apk
adb shell am start -n com.example.mouzika/.MainActivity
```

This diagnostic plays a named song, seeks to 120 seconds, saves it in the library, verifies local replay, and pauses. Existing saved copies make subsequent runs local; do not label those timings cold remote startup. Read only this app's PID logs for `MOUZIKA_REMOTE_CHECK`. Restore `-t lib/main.dart` afterward. Provider configuration is local and Git-ignored; never paste keys or signed media URLs into reports.
