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

## Phase 2: responsiveness (next, after source diagnosis)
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
