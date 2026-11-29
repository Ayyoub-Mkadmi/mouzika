# Mouzika architectural implementation status

Updated 2026-11-29. This is a continuation of the prior implementation, not a claim of Spotify-level completeness.

## Implemented and tested

- `PlaybackCoordinator` owns selection and the app queue. `AudioPlayerManager` remains the single native `just_audio` engine; `AutoPlayService` is a compatibility facade. Search, discovery, recommendations, history, likes, downloads, and playlists route through the coordinator. Local-file playlists enter the same editable queue as remote tracks. `PlaybackSource` carries a canonical `TrackId`, metadata, and optional local location; distinct `QueueEntry` IDs permit duplicates. The mini and full player read the same player's media item.
- `DeferredAudioSource` chooses a valid download, history/cache file, or fresh remote URL when playback requests bytes. It refreshes rejected/expired URLs and resumes a failed remote range from the last delivered offset with one bounded retry. Transient resolution failures retry once. A failed queue item exposes Retry and Skip while preserving the remaining queue. Tests simulate queued URL expiry, midstream expiry, transient resolution failure, local playback, and permanent failure.
- One `AudioStorageManager` accounts for temporary and retained history audio under the 500 MiB evictable budget. It serializes reservations and eviction, protects current/next playback IDs and in-flight transfers, rejects capacity overruns, releases failed reservations, removes abandoned `.part` files on startup, and leaves explicit downloads outside managed directories. Transfers reject bytes beyond declared length before publishing. Tests cover competing reservations, final-size growth, failed transfer cleanup, active-source protection, startup reconciliation, and explicit-download isolation.
- `PlaylistRepository` serializes writes and checks per-playlist versions. A stale screen edit raises `PlaylistConflictException`; the detail screen reloads the latest snapshot and asks the user to retry. Writes preserve a previous valid snapshot; malformed current data is backed up and recovered. Tests cover concurrent edits, track deletion during editing, migration, and malformed-snapshot recovery.
- Earlier work remains: canonical downloaded-track migration with untouched legacy backup; editable playlists; likes and library search/sort; Tunisian discovery collections with bounded search reuse; retained listening history; explicit downloads.
- A `CatalogProvider` interface defines verified artist, album, and track entities independently of playback. No unverified entity is persisted as a saved album or followed artist.

## Implemented but not physically verified

- Mixed local/remote queue transitions, native shuffle/repeat ordering, duplicates, background navigation, and mini/full player synchronization have only code inspection and deterministic model tests for this revision. No current APK session was exercised on hardware.
- The latest debug APK built successfully. ADB showed no connected device on 2026-11-29, so this revision was not installed or manually played. The prior Samsung SM-G990E installation belongs to an earlier revision.

## Partially implemented and remaining risks

- Queue metadata can be resumed after restart, including remaining local entries when their paths still exist. Exact position, shuffle order, and loop mode are not restored. Local identity is persisted by path; moving an imported file can create a new ID.
- Remote URL recovery is bounded and tested at the byte-source layer, but a real-device decoder/transition test remains. An unavailable local-only file cannot fall back to a remote URL without a YouTube identity. A remote item whose download appears later is rechecked at request time.
- The cache cap covers completed managed files plus reservations. Explicit downloads are outside the cap, though their current path uses a temporary cached copy and can fail to reserve at the 500 MiB limit. Offline-history retention is best effort when a second copy cannot be reserved. `.part` bytes are represented by their reservation under tested declared-size conditions; external writes to managed directories are reconciled later. Playback-source protection covers current and next, not every seek target.
- Playlist conflict handling reloads the latest detail screen state rather than merging edits. SharedPreferences is not a transactional database: the previous snapshot supports malformed/interrupted-write recovery, but arbitrary storage-layer power loss is not proven atomic. Write-failure injection and a two-screen widget test remain.
- Native player behavior is not injected behind a fake-player interface; queue tests verify ordering and serialization, not every `just_audio` transition. Physical mixed-queue regression remains required.

## Catalog provider decision and external dependency

MusicBrainz offers canonical artist, recording, release, and release-group IDs, but its public API requires an identifying User-Agent and at most one request per second. Noncommercial API use is free; commercial use needs an agreement. Core data is CC0, while supplementary data has different terms. Cover Art Archive provides release-group art, but images carry their own rights and may be missing. YouTube video metadata supplies title/channel details, not a verified recording or album ID. MusicBrainz can hold some recording-to-YouTube URL relationships, but coverage for arbitrary Mouzika results is unproven. No provider was integrated and no artist/album pages, saved albums, or followed artists were fabricated. Discovery themes remain collections. Sources: [MusicBrainz API](https://musicbrainz.org/doc/MusicBrainz_API), [rate limits](https://musicbrainz.org/doc/MusicBrainz_API/Rate_Limiting), [data licenses](https://musicbrainz.org/doc/About/Data_License), [Cover Art Archive API](https://musicbrainz.org/doc/Cover_Art_Archive/API), [cover art rights](https://musicbrainz.org/doc/Cover_Art_Archive), [YouTube video resource](https://developers.google.com/youtube/data/reference/rest/v3/videos).

## Performance evidence and procedure

No comparable before/after tap-to-audible, transition-gap, search, discovery, artwork, download, or long-session measurements were collected. `adb devices -l` returned no devices. Previous source-readiness timings are not audible latency or a current baseline. [PERFORMANCE_VALIDATION.md](PERFORMANCE_VALIDATION.md) defines repeatable trials, device capture, network/application separation, and a 60-minute session. Current performance result: **unmeasured**.

## Validation commands and results

| Command | Result |
| --- | --- |
| `flutter test --no-pub` | 45 tests passed, including new source, storage, playlist, and identity tests. |
| `dart analyze lib` | No errors; 4 warnings and 88 informational lints (92 issues total). Nonzero exit due to lints. |
| `flutter build apk --debug --no-pub` | Succeeded. Gradle warns Kotlin 1.8.22 support will end in a future Flutter version. |
| `adb devices -l` | No device listed; hardware validation unavailable. |

## Next verification gates

1. Connect the Android phone, install the new APK over existing data, and exercise local-to-remote-to-local transitions, duplicates, downloads, retry/skip, navigation, background/foreground, and restart recovery.
2. Run `PERFORMANCE_VALIDATION.md` with synchronized audible capture and a sustained mixed session; compare only equivalent trials.
3. Add native player integration and persistence write-failure tests before stronger reliability claims.
4. Decide whether a licensed catalog source with verified video-to-recording coverage is available; only then implement entity screens and saved/followed entities through `CatalogProvider`.
