# Mouzika improvement plan

Scope: client experience, playback, storage, discovery, and existing source access. Status: [work log](WORK_LOG.md).

## Phase 1: correctness (implemented; device validation incomplete)
- Isolate search sessions and discard stale results/pagination.
- Serialize source replacement; only the latest selection may start playback.
- Invalidate autoplay when switching sessions; correct queued-track metadata.
- Make cache publication atomic; deduplicate transfers; preserve playlist paths.
- Await local source loading; dispose all player subscriptions.
- Fix loading visibility, panel state propagation, and welcome search focus.
- Gate: regression suite passes AND real-device source/player failures are understood.

## Phase 2: responsiveness (audio path implemented; broader profiling remains)
- See [audio latency fix](AUDIO_LATENCY_FIX.md): progressive range playback and complete M4A save/replay passed on the phone. Cold readiness 6.872 s, local readiness 90 ms, download 66.615 s in one sample; transfer performance remains a priority.
- Follow-up: paired phone audio-transfer benchmark improved from 56.928 s sequential to 17.889 s with three bounded concurrent requests. New uncached readiness samples: 2.410/5.124 s. These transfer-only timings are distinct from full save-pipeline timing. 22 tests pass; multi-song/network percentile profiling remains.
- Measure source resolution, first byte, transfer completion, player readiness, playback position, and buffering independently.
- Validate remote source format, range/seek support, expiry, and first-byte behavior before progressive playback.
- Source order: saved download -> validated cache -> compatible remote source -> full-download fallback.
- Foreground playback priority; bounded next-track prefetch; cancellation of obsolete transfers where safe.
- Overall search/retry deadlines; small validated fallback policy; cached queries and refresh without blanking results.
- Early startup shell; defer optional initialization; recovery UI for failed startup services.
- Bound disposable cache size; protect active/queued audio; keep permanent downloads separate.
- Gate: before/after profile measurements on a defined phone/network, including slow/offline conditions.

## Phase 3: UX and data model
- Home / Search / Library navigation; playlists inside Library; preserve navigation state.
- Consistent typography, spacing, artwork, controls, loading/error/empty states; retain purple identity.
- Unified local/remote queue: play next, append, remove, reorder, shuffle, repeat.
- Persist queue/position/preferences and restore paused after restart.
- Library search/sort/filters; discoverable settings and storage management.
- Stable track-ID playlist membership with migration; one observable repository across screens.
- Download queue with cancel/retry and truthful progress; metadata updates immediately reflected everywhere.
- Accurate recently played history; local recommendation signals from listening/skips/likes, not autoplay-generated searches.
- Preserve non-Latin text; stable discovery refresh; retain cached recommendations on failure.
- Gate: core journeys pass on narrow screens, large text, RTL, offline, and both themes.

## Phase 4: release confidence
- Calls, headphones, Bluetooth, background playback, notification controls, process restart.
- Accessible labels/touch targets/contrast/reduced motion; visible navigation labels.
- Asynchronous indexed file access; scoped widget rebuilds; sized/cached artwork; bundled fonts.
- Resolve exposed embedded credential model; do not claim client-bundled shared secrets are secure.
- Remove obsolete audio implementation only after ownership and feature parity are confirmed.
- Update deprecated APIs/dependencies separately from correctness work.
- Repeatable device regression checks and performance baselines; no broad changes without relevant tests.

## Proposed targets (not measured guarantees)
| Metric | Initial target |
| --- | --- |
| Visible tap response | <=100 ms |
| Saved/cached playback | p95 <=500 ms |
| Uncached playback on defined good network | p95 <=3 s, source permitting |
| Cached search | <=200 ms |
| Network search on defined good network | p95 <=2 s |
| Cold launch to useful local UI | p95 <=2 s |
| Rendering | Match refresh budget (~16.7 ms at 60 Hz) |
| Correctness | No stale search updates or wrong-track playback in regression scenarios |

Player-ready events and advancing position do not independently prove audible output. Verify sound on the device.

## Discovery and library update (2026-11-29)
- Start screen offers rotating Tunisian song discovery and two album exploration picks. One recommendation slot uses search, saved-track, and listening signals. Picks stay stable for 12 hours and the Tunisian themes rotate daily. Album chips fetch a short playable track list on demand.
- Playback preparation uses one quiet mini-player state; the duplicate clicked-track spinner is removed.
- Library subscribes to Hive track changes and reloads files when a download completes, without an app restart.
- 22 existing tests passed; targeted analyzer found no errors, with existing warnings. Phone visual and download refresh verification remain to be done.

## Tunisian discovery and offline history (2026-11-29)
- Discovery row now has eight rotating neo-brutalist cards: Tunisian rap, mezoued/chaabi, modern, classics, Arabic pop, indie/alternative, malouf/heritage, and dance/electronic. Opening a card searches a short track list; the cards remain visible even if personalized results fail. These are search themes, not verified album catalog records.
- The recommendation download affordance is now a square bordered control matching theme tokens and a minimum 48 px target.
- History is a fourth tab. It records listening metadata persistently and shows offline availability. Playback tries explicitly downloaded files, then validated history audio, then temporary cache, then remote audio.
- A background download starts eight seconds after a selected remote song begins. Complete audio is validated and atomically copied into the 500 MiB history cache. Cache reconciliation measures file sizes on disk and removes the least recently listened files while skipping the active song and pending copies. Explicit downloads are outside this cache and never evicted. The ten newest history entries have priority, but an unusually large set of ten songs cannot be guaranteed under the hard 500 MiB limit.
- Storage uses files, not in-memory song buffers. History metadata lives in a small Hive box; audio is read from disk. Interrupted copies retain only temporary `.part` files until cleanup.
- Automated regression suite passed 22 tests before the last playback hook; targeted analyzer found no errors and one existing unused-method warning. Profile APK built and installed; History tab rendered on the connected phone. End-to-end offline replay and eviction at the 500 MiB boundary are not yet device-verified.

## Artwork and compact discovery update (2026-11-29)
- Explore Tunisian sounds uses a four-column grid with compact cover tiles. Each cover is fetched from the first track in that theme's search results; image loading uses the existing cached artwork widget. This is a representative track image, not verified album artwork. Theme searches can fail; the card falls back to an album glyph.
- History rows show cached network artwork from saved playback metadata, retaining a known cover when a later event lacks one. Existing entries without artwork use the video's standard thumbnail URL.
- Playlist rows on the main Playlists tab and Discover use the first saved song's local cover, with a network thumbnail fallback from its video ID. Empty playlists keep the neutral placeholder.
- Recommended track download controls moved below the image as labelled neo-brutalist actions. The horizontal card strip grew to avoid clipping; the artwork stays clear.
- 22 tests passed and targeted analyzer found no errors. Profile build/phone visual check pending.

## Compact artwork follow-up (2026-11-29)
- Explore now uses four cover tiles per row on the tested Samsung phone. Each theme uses the first result thumbnail with a fallback glyph. These are representative tracks rather than canonical album covers.
- History rows use retained video cover metadata or the video thumbnail fallback. Main playlist cards and Discover playlist previews use the first saved track cover, with local image preferred and network fallback.
- Save offline moved out of the image into a labelled acid-colored action under each recommendation. This preserves album art visibility and matches the neo-brutalist theme.
- 22 tests passed; targeted analyzer has no errors. Profile APK built and installed. Phone screenshot confirmed four covers across and the revised save control; old history records may need a fresh playback to gain retained cover metadata.
