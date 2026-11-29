# Mouzika work log

Updated: 2026-11-28 (Europe/Paris). Read this first when resuming.

## Objective and constraints
- Improve app reliability, UI/UX, and perceived/actual latency using existing music sources.
- No distributed-system redesign or user-uploaded music platform.
- User authorized implementation and testing on the connected phone; preserve pre-existing edits.
- Keep this file concise and update it after meaningful changes. Details: [plan](IMPROVEMENT_PLAN.md), [device checks](DEVICE_CHECKS.md).

## Implemented
- Per-query search clients/cursors; background discovery cannot overwrite foreground pagination.
- Search generation guards, immediate invalidation on input changes, pagination deduplication and retry.
- Serialized player source changes with latest-selection ownership; stale failures suppressed.
- Autoplay checks session ownership after async work, bounds queue-ahead, and derives Up Next from queued audio.
- Local playback awaits source loading and invalidates pending autoplay.
- Versioned cache, temporary `.part` files, completion/MP3-header checks, atomic publication, shared transfers/progress.
- Saved downloads reused for playback; new filenames use video IDs; existing playlist file paths preserved.
- Metadata used for titles; metadata persistence awaited before reporting download success.
- Mini-player loading visibility, panel provider mismatch, and player subscription disposal fixed.
- Android main manifest explicitly declares INTERNET and FOREGROUND_SERVICE_MEDIA_PLAYBACK.
- Welcome search action now focuses the actual text field (verified on phone).

## Verified
- 13 regression tests passed again after the phone-test and adaptive artwork edits.
- Final full analysis (`lib`, `tool`, `test`): zero errors, 5 warnings, 131 informational notices. Warnings/deprecations remain; do not call the repository lint-clean.
- `git diff --check` passed after the phone-test edits.
- Samsung SM-G990E, Android 12/API 31: profile build installed and launched.
- Search returned real Daft Punk results; thumbnails and titles rendered.
- Rapid first/second track selection displayed the second track in the loading mini-player.
- Fixed welcome button opens keyboard: Android reported `mInputShown=true` after rebuilding.
- Remote playback succeeded on retry; Android reported an active playing session with Daft Punk metadata, and the user confirmed audible music.
- Bundled-audio diagnostic passed on phone: load, advancing position, pause, seek, resume. One source-ready sample: 345 ms (not p95 or remote latency).
- Background check: Android reported playing state 3 after Home, paused state 2 after media pause, then playing state 3 after media resume.
- Now Playing artwork height now adapts to available space. Visually verified on phone: title and artist remain visible above controls; cached Instant Crush playback resumed successfully.

## Not verified / blockers
- Final phone process logged repeated Impeller `Contents::SetInheritedOpacity ... CanAcceptOpacity returns false` errors during animation. UI rendered and playback worked; root cause is not isolated. Do not claim runtime logs are clean or disable the renderer blindly.
- Initial remote playback failed with retry snackbar; later retry succeeded. Autoplay candidates intermittently fail with a 45-second request timeout (confirmed app logs).
- A separate host probe to the existing audio endpoint returned HTTP 403, body `error code: 1010`. Different client/network: this does NOT prove the phone's cause or that the key is invalid.
- No representative latency baseline, uninterrupted long-session guarantee, or call/Bluetooth interruption checks yet.
- Uncached playback still requires the complete download. Progressive streaming is NOT enabled.
- Normal `lib/main.dart` profile build restored on phone after diagnostics; test audio paused and Flutter detached. Diagnostic entrypoint is not the installed app entrypoint.
- `main()` now returns `Future<void>` so diagnostic bootstrap can await initialization.
- Last approval failure: automatic approval service usage limit. It rejected execution of a new adb log-reading command before running it; not a safety determination. Do not bypass the approval service.
- Approval recovered on the next normal retry; new phone commands were approved. Earlier usage-limit failure is historical, not a current blocker.
- Targeted analysis of the diagnostic/main/search edits: zero errors, 2 existing unused-method warnings and 6 informational notices.

## Next work
1. Isolate the observed opacity/Impeller rendering errors with a minimal animation reproduction on this phone.
2. Investigate intermittent audio-provider request timeouts and instrument the playback phases.
3. Test source range/seek/expiry support before enabling progressive playback.
4. Profile startup, cached playback, search, and scrolling with repeatable samples.
5. Continue remaining plan items; call/Bluetooth interruptions, offline restart, and long sessions remain unverified.

## Useful locations
- Session ownership: `lib/services/playback_requests.dart`, `audio_player_manager.dart`, `auto_play_service.dart`.
- Search: `lib/services/api_service.dart`, `lib/backend/youtube_service.dart`, `lib/screens/search_screen.dart`.
- Files: `lib/services/audio_file_cache.dart`, `stream_resolver.dart`, `downloader.dart`.
- Tests: `test/audio_file_cache_test.dart`, `playback_requests_test.dart`, `search_session_test.dart`, `widget_test.dart`.
- Temporary phone screenshots/XML: `build/device-check/` (ignored by Git).
- Many working-tree changes predate this work; no reset, cleanup of unrelated changes, or commit was performed.

## Operational notes
- Flutter SDK: `C:\flutter`; direct Dart: `C:\flutter\bin\cache\dart-sdk\bin\dart.exe`.
- Flutter commands may need normal approval for SDK/cache/device access; restricted runs have stalled or hit permissions.
- First profile build took about 257 s; second about 79 s. These are BUILD durations, not app startup latency.
- Phone work is detached; do not reuse old Flutter session IDs. Discover the device again before new checks.
- Never print credentials from source, shared preferences, or provider headers.

## Active audio latency work (2026-11-29)
See [AUDIO_LATENCY_FIX.md](AUDIO_LATENCY_FIX.md) for evidence, changes, provider restriction, and outstanding phone acceptance checks. Work is not complete; diagnostic APK must be replaced with the normal entrypoint before finishing.

### Audio fix outcome
- Current upstream extraction profile replaces the obsolete Android profile; bounded-range streaming starts before complete download. ScrapingAnt Free subscription rejects YouTube (HTTP 422), so it cannot repair this by itself.
- Phone acceptance passed: remote ready 6.872 s; seek to 120 s; 5,500,539-byte download saved in 66.615 s; saved-file source ready 90 ms. One sample, not percentiles. Transfer latency remains a follow-up.
- 19 regression tests passed; full analyzer had no errors and 5 existing warnings. Saved M4A confirmed in normal app Library. See AUDIO_LATENCY_FIX.md for exact scope and source references.
- Final normal build includes a cache initialization concurrency safeguard; no unrelated style changes were reverted. No commit or subscription purchase was made.

### Performance tuning follow-up (2026-11-29)
- Playback now delivers incoming audio bytes without waiting for an entire range; explicit downloads use three bounded concurrent ranges, validated and emitted in order. Recent playback URLs are reused instead of forcibly resolving again.
- Isolated phone benchmark (same 5,500,539-byte file): sequential transfer 56,928 ms; concurrent transfer 17,889 ms. Both passed remote playback, seek to 120 s, and downloaded playback/late seek. Uncached source readiness 2,410 and 5,124 ms. Transfer timings exclude metadata/artwork/library copy; do not compare directly with prior 66.6 s full-pipeline timing.
- 22 tests passed; targeted reader/resolver analysis clean. Metadata watch-page skipping failed validation and was not enabled. Benchmark preserves library and removes only its unique temporary directory.
- Normal app restoration follows benchmark; see AUDIO_LATENCY_FIX.md for limitations and exact results.
- Final normal profile APK rebuilt, installed successfully, and launched after performance benchmarking. Audio benchmark is no longer the app entrypoint.
