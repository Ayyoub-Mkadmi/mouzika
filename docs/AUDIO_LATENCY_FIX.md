# Audio startup and download investigation

Updated: 2026-11-29. **Core phone acceptance passed; normal app restored.**

## Latest verified result

### Performance tuning follow-up

The isolated phone benchmark bypassed saved songs and used fresh temporary files, preserving the user's library. Same 5,500,539-byte track on the same phone:

| Metric | Sequential transfer run | Three-request transfer run |
| --- | --- | --- |
| Metadata resolution | 1,985 ms | 1,794 ms |
| Uncached remote source ready, including metadata | 2,410 ms | 5,124 ms |
| Complete audio transfer to validated cache file | 56,928 ms | 17,889 ms |
| Remote playback and seek to 120 seconds | Passed | Passed |
| Downloaded-file playback and seek to 120 seconds | Passed | Passed |

Audio transfer was approximately **3.18× faster (68.6% less time)** in this paired run. The two startup checks both use the updated streaming reader; they are not an A/B comparison of reader implementations. Network/source variation remains visible, and these are samples rather than p95 claims. Transfer timings exclude metadata, thumbnail retrieval, and library copying; do not directly compare them to the earlier 66.6-second complete save pipeline below.

Implemented:
- Playback consumes validated range headers and streams bytes immediately instead of buffering a complete 256 KB range first. Truncation/overrun still fails; incomplete downloads remain unpublished.
- Explicit downloads fetch at most three 256 KB ranges per batch, observe every request failure, validate each range, and emit batches in byte order. Buffered audio is bounded to roughly 768 KB per download batch, excluding HTTP overhead.
- Downloads reuse a recent signed URL already resolved for playback, refreshing once if denied/expired. No forced extra metadata round trip.
- 22 regression tests pass, including early-byte delivery, seek ranges, bounded concurrency, ordering, and failed-batch rejection. Targeted reader/resolver analysis: no issues.
- Skipping the watch-page metadata request failed the host probe and is not enabled. A 1 MB range was accepted but much slower in the host probe, so range size remains 256 KB.

Benchmark entrypoint: `tool/device_audio_performance_check.dart`. It stops playback before measuring transfer, uses only a unique temporary directory, verifies saved playback/late seeking, cleans up its own files, and must be replaced with the normal app afterward.

### Earlier complete save acceptance

Samsung SM-G990E, profile build, `Daft Punk - Instant Crush`, one measured run:

| Check | Result |
| --- | --- |
| Remote source resolution | 4,888 ms |
| Source ready and play requested, including resolution | 6,872 ms |
| Playback position advances | Passed |
| Seek to 120 seconds, then position advances | Passed |
| Download and Hive save | 66,615 ms; 5,500,539 bytes |
| Saved file reused by resolver | `file:` URI |
| Local source ready | 90 ms |
| Local playback position advances | Passed |

Playback readiness is not a measured acoustic first-sound timestamp. These are single samples, not p50/p95. Download succeeds but remains slow. The diagnostic paused audio afterward.

## Confirmed causes and constraints

- Existing playback waits for the RapidAPI MP3 conversion and complete download before giving the player a local file. Earlier phone checks observed 45-second provider timeouts.
- Supplied ScrapingAnt key is valid; usage endpoint returned HTTP 200, Free subscription.
- ScrapingAnt rejects public YouTube requests with HTTP 422: this domain is not allowed on the Free subscription. A proxy key alone cannot fix this restriction. No upgrade/purchase was made.
- Do not forward RapidAPI credentials through ScrapingAnt. Automatic review rejected that probe; it was not executed.
- Direct YouTube manifest resolved in 1.857 seconds on host in one sample; a 1 KB audio range returned HTTP 206. This is not phone startup latency or a percentile.
- First phone diagnostic: manifest 5.977 seconds, native playback HTTP 403. Progressive playback is therefore not yet accepted as working.
- Host follow-up: small explicit ranges work for MP4 tags 139/140 and WebM tags 249/251 with library user-agent; full/open-ended requests have returned 403. Investigating exact request requirements.
- Consecutive 64 KB ranges succeeded; a 1 MB range failed. Added `AudioRangeReader` and `RangedAudioSource` with bounded requests, exact byte-range/length checks, seek offsets, and client cleanup.
- Second phone diagnostic (superseded Android profile): metadata 2.512 seconds; remote source ready 3.450 seconds; playback advancement and seek passed. Download stage failed after 5.020 seconds. A fresh-URL retry was subsequently tested and did not remove the old profile's byte cap.
- Further complete-transfer checks exposed an old Android-profile byte cap: header and query ranges both failed around 458 KB. A short successful playback check did not establish full-track support. Refreshing the URL did not fix this cap.
- Current upstream VISIONOS extraction profile completed host transfers with both 64 KB and 256 KB ranges. The app now uses that profile and 256 KB bounded ranges. The latest phone acceptance above passed, including a seek beyond the old cap and full-file saving.

## Changes under validation

- Configured ScrapingAnt HTTPS transport for public YouTube metadata only, preserving POST bodies, target status and UTF-8, serialized for Free-plan concurrency. No unrelated credentials permitted; subscription denial cooldown.
- Replaced public CORS fallback chain with direct access plus configured ScrapingAnt fallback.
- Progressive range-backed playback, bounded short-lived manifest URL cache; explicit downloads retain complete-file validation and atomic publication. Signed URL and size are cached together; a denied/expired download URL is refreshed at most once.
- Original M4A downloads, MP3/M4A library and playlist-picker support, preserved Hive field/path compatibility.
- Optional thumbnail write failure no longer fails an otherwise saved download; actionable download messages.
- Credentials stored only in ignored `.local/provider-keys.json`; build configuration uses `--dart-define-from-file=.local/provider-keys.json`. Build configuration is not a secure secret vault for distributed APKs.

## Validation

- 19 tests passed, including proxy request semantics, credential rejection, serialized requests, partial-file rejection, M4A reuse, bounded contiguous ranges, seek offsets, and rejected/truncated range responses.
- Last full analyzer checkpoint: 0 errors, 5 existing warnings, 60 infos. Final targeted analysis of resolver/downloader: no issues. Existing style/migration changes remain present.
- First diagnostic APK: Flutter attachment failed; launched using adb instead. Later builds used build/install/launch without attaching. Final diagnostic passed as detailed above.
- Diagnostic entrypoint: `tool/device_remote_audio_check.dart`. It plays, seeks, saves one named song, checks file reuse/local replay, and pauses. **Restore the normal `lib/main.dart` build before finishing.**
- Local transient scripts/output are under ignored `.local/`. Set process `DEBUG` empty before Gradle builds to avoid command echo of encoded Dart defines.

## Remaining work

1. Normal entrypoint was restored and the saved song was confirmed in Library. Final rebuild includes a cache-initialization safeguard so simultaneous first requests share one cache instance.
2. Continue measuring multiple songs/networks and startup percentiles. The follow-up improved audio transfer to 17.9 seconds in the paired benchmark; remote readiness was 2.4/5.1 seconds. Metadata and network variability remain the main startup work.
3. Broader coverage: restrictions/live videos, weak networks, long sessions, interruption recovery, and source expiry while queued. Direct-source compatibility can change upstream.
4. ScrapingAnt remains a configured fallback but cannot access YouTube on this Free subscription. No payment or subscription change was made. Existing converter-key settings are now labelled legacy because direct playback/downloads do not use those keys.

## Upstream references

- [Extraction profile definitions](https://github.com/yt-dlp/yt-dlp/blob/master/yt_dlp/extractor/youtube/_base.py)
- [Reported bounded-range requirement and Android byte caps](https://github.com/philippe44/LMS-YouTube/issues/90)
- [ScrapingAnt request format](https://docs.scrapingant.com/request-response-format)
- [ScrapingAnt error handling](https://docs.scrapingant.com/errors)
