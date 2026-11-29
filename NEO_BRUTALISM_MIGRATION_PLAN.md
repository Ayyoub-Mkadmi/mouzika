# Mouzika Neo-Brutalist Frontend Migration Plan

**Status:** Planning only — no application source has been changed.  
**Audit basis:** Repository inspection on 2026-11-28. This plan describes the Flutter project at `mouzika/` (the workspace contains the project one directory below its outer folder).

## Executive summary

Mouzika is a Flutter music-search and local-library app, not a conventional streaming catalog. Its active shell has three persistent tabs—Search, Library, and Playlists—with an always-available, expandable player panel. Search combines recent local tracks, recommendations, and playlists; results can be played or downloaded into the local library. Local tracks can be organized into playlists and played as a sequence. Playback is owned by shared audio services and continues independently of screen navigation.

The migration has two coordinated objectives: **replace the visual system** and **improve identified usability friction without rewriting navigation, data, or playback**. Centralize visual decisions in Flutter themes/tokens and a small set of shared primitives, then migrate the shell and each actual journey. Keep the existing persisted light/dark preference, tab retention, route pushes, local file actions, remote search/download paths, and audio streams. Do not invent album, artist, favorite, profile, authentication, or full queue screens as part of this migration.

## 1. Current frontend architecture

### Application and navigation

- [`lib/main.dart`](lib/main.dart) initializes Firebase, the saved theme, background audio, and Hive, then creates the `MaterialApp` and its light/dark themes. The app enters [`HomeNavigation`](lib/screens/home_navigation.dart).
- [`lib/screens/home_navigation.dart`](lib/screens/home_navigation.dart) owns the app bar, persisted theme toggle, three-item bottom navigation, an `IndexedStack` (preserving tab state), and `SlidingUpPanel`. It layers the 65 px collapsed mini-player and expanded Now Playing screen over the tab content.
- Navigation is imperative (`Navigator.push` / `MaterialPageRoute`); there is no declared named-route table or separate router.
- [`lib/providers/theme_provider.dart`](lib/providers/theme_provider.dart) persists the light/dark choice in SharedPreferences. [`lib/providers/music_player_provider.dart`](lib/providers/music_player_provider.dart) is registered at app startup, but the inspected visible screens use the shared audio manager/streams for playback rather than this provider.

### State, data and playback boundaries

- [`lib/providers/music_player_provider.dart`](lib/providers/music_player_provider.dart) and [`lib/widgets/panel_state_provider.dart`](lib/widgets/panel_state_provider.dart) are state plumbing, not design components.
- [`lib/models/track.dart`](lib/models/track.dart) stores downloaded-track metadata in Hive; [`lib/models/playlist.dart`](lib/models/playlist.dart) stores playlist names and song references; [`lib/models/video_result.dart`](lib/models/video_result.dart) models search/recommendation results with title, channel, thumbnail and duration.
- Search results come through the existing search services; recommendations are loaded separately. Search input is debounced, late requests are invalidated, pagination is incremental, and the Search tab is kept alive.
- Downloaded MP3s and artwork are local files. Track records and recent-play IDs use Hive; serialized playlists, theme choice and API-key selection use SharedPreferences. The API-key selection screen reads its options from Firebase.
- Playback is coordinated by [`lib/services/audio_player_manager.dart`](lib/services/audio_player_manager.dart), `audio_service`/`just_audio`, and related playback services. UI listens to player/media/position/volume streams. Do not replace these with widget-local state as part of a restyle.
- The collapsed mini-player shows current/loading media, play/pause, progress and an “Up next” title when available. The expanded player has artwork, title/artist metadata, play/pause, previous/next, seek, time, and volume. A queue sheet is available only for local-playlist playback; this is not a general queue manager.

### Screen inventory and actual journeys

| Surface | Current purpose and interactions |
|---|---|
| Search / discovery — [`lib/screens/search_screen.dart`](lib/screens/search_screen.dart) | Search field; empty-library welcome action that focuses the field; home sections for Recently Played, Recommended For You, and Your Playlists; query results with load-more, retry, play and download. |
| Search result — [`lib/widgets/search_result_item.dart`](lib/widgets/search_result_item.dart) | Thumbnail/duration, title/channel, play, download/downloaded state, stream-loading state and inline download progress. |
| Recommendations — [`lib/widgets/recommendations_section.dart`](lib/widgets/recommendations_section.dart) | Horizontal recommendations, shimmer/loading, retryable error, refresh, play-on-tap and a long-press action sheet for play/download. A grid-card helper exists but is not called by the inspected screen. |
| Recently played / playlist rails — [`lib/widgets/recently_played_section.dart`](lib/widgets/recently_played_section.dart), [`lib/widgets/playlists_section.dart`](lib/widgets/playlists_section.dart) | Horizontal artwork cards; recent items start local playback; playlist cards open playlist details. |
| Music Library — [`lib/screens/music_library_screen.dart`](lib/screens/music_library_screen.dart) | Local MP3 list, artwork fallback, play, add-to-playlist sheet, swipe-to-delete with confirmation, and loading/empty states. |
| Playlists — [`lib/screens/playlist_screen.dart`](lib/screens/playlist_screen.dart) | Playlist list, create dialog/FAB, detail navigation, swipe-to-delete and confirmation/empty/loading states. |
| Playlist details — [`lib/screens/playlist_details_screen.dart`](lib/screens/playlist_details_screen.dart) | Local song list, add songs, play one/play all, remove-from-playlist confirmation, and empty/loading states. |
| Song picker — [`lib/screens/song_picker_screen.dart`](lib/screens/song_picker_screen.dart) | Select local downloaded songs and return the selection to playlist details. |
| Now Playing — [`lib/screens/now_playing_screen.dart`](lib/screens/now_playing_screen.dart) | Expanded persistent player, responsive artwork sizing, full/compact controls, seek and volume; local-playlist queue sheet; loading/error/no-media states. |
| Mini-player — [`lib/widgets/mini_player_widget.dart`](lib/widgets/mini_player_widget.dart) | Persistent collapsed player and stream-preparation state, including progress and play/pause. |
| API key settings — [`lib/screens/api_key_settings_screen.dart`](lib/screens/api_key_settings_screen.dart) | Fetch/refresh selectable download API keys, save selection, and show loading/error/empty states. Search opens it after a four-tap gesture; it is not exposed as a regular settings tab. |

### Current UI and styling assessment

- The only central visual configuration is the pair of `ThemeData.light/dark().copyWith(...)` blocks and a purple primary (`#6646F9`) in `main.dart`. The theme provider only controls the saved light/dark boolean.
- Styling is otherwise per-widget: frequent `GoogleFonts.poppins`, direct `Colors.*`, explicit `BoxDecoration`, inline gradients, radii, shadows and text styles. There is no centralized spacing, typography, border, shadow or component-token layer.
- Common patterns are reimplemented with variations: section headings, track/playlist tiles, action buttons, empty/loading/error panels, dialogs, bottom sheets, and artwork fallbacks. For example, cards use rounded corners from 4 to 20 px, soft blurred shadows, gradients and differing padding; the search field uses a 30 px pill.
- The overall language is polished, rounded, soft-shadowed purple with some green/red status actions. The light and dark surfaces are manually chosen in many screens, so theme parity and consistent color semantics are difficult to enforce.
- Interactive states exist but are not systematically shared: stream/download progress and disabled previous/next controls are visible; recommendations shimmer and retry; library and playlist pages have loading/empty states; dialogs confirm destructive actions. Some icon-only controls have tooltips, but the audit found little explicit `Semantics`/focus treatment and no consistent visible keyboard-focus style.
- Album artwork is already an important element: network search/recommendation thumbnails, saved local thumbnails, recently played/playlist art, and current media artwork. The declared Flutter asset is the bundled MP3, not a shipped artwork/font library.
- Existing animated list entry, tap scaling, fades and player artwork transitions contribute to the current feel. A recent work-log entry reports an unresolved Impeller inherited-opacity warning during animation; do not add broad animation effects without checking it.

### Features explicitly not present in the inspected UI

No album detail, artist detail, favorites/likes collection, user profile, authentication screens, standard settings hub, or general-purpose queue-management screen was found. Channel names are result metadata, not artist routes. The local-library list is not a separate Favorites screen. The migration must not imply these features exist or add them incidentally.

## 2. UX audit and experience improvement

This is a **source-based heuristic audit**, not evidence from moderated usability sessions or analytics. The code shows available actions and UI states, but does not establish how often users encounter each issue. Validate the highest-impact friction points with task walkthroughs before making changes that alter navigation or product behavior.

### User-facing friction found

| Finding | Evidence in the current UI | UX opportunity |
|---|---|---|
| Tab destinations are less discoverable when inactive. | `HomeNavigation` displays the selected tab's label, but inactive destinations are icon-only. | Keep all three destination names visible, or provide an equally clear accessible label and selected treatment without increasing navigation steps. |
| Recommendation download is hidden behind a gesture. | Tapping a recommendation plays it; downloading requires long-pressing, then selecting Download from a sheet. Search results expose a download icon directly. | Make the same existing Download action visible on recommendation cards (for example, an overflow/action button); keep long-press optional, not the only path. |
| Play has two competing tap targets in each search result. | The result row itself plays and a separate play icon also calls play. | Retain one obvious primary play affordance for the row and a clearly separate download action; avoid overlapping gesture regions. |
| Key player state is present but terse in the collapsed player. | The mini-player shows title, optional Up Next and play/pause; artist is not shown there. Search results dim the active item and show a spinner, while the mini-player reports connection/download phases. | Preserve persistent track identification; use a compact artist line when space permits, clear labels for buffering/downloading/paused/playing, and accessible names/state announcements. Do not add a queue feature to achieve this. |
| Downloaded status relies mostly on an icon. | Search results show a green check when downloaded; the library itself contains downloaded/local files. | Pair the check with a text/semantic “Downloaded” state where space allows, and make the library's local-only scope clear. |
| Playlist creation can fail silently from the user's perspective. | An empty playlist name closes the Create dialog without creating a playlist or showing validation. | Keep the dialog open, focus the field and show a concise inline required-name message. This is a UI-level correction to an existing form, not a new playlist capability. |
| Playlist removal advertises an undo that does not undo. | After removal, the snackbar's UNDO action only tells the user to add the track again. | Do not promise undo unless it actually restores the track at its former position. Decide whether to implement a real in-session undo or remove/rename the misleading action; test either choice. |
| Song-picker selection and loading are under-explained. | The picker has a check action without a selected-count label; `_songs` starts empty while loading and there is no explicit loading/error state. | Show selection count/clear submit feedback and distinct loading, genuinely empty and recoverable failure states. Keep returned paths and selection behavior unchanged. |
| Destructive gestures are not self-discoverable. | Song and playlist deletion/removal use swipe, then confirmation; there is no visible explanation before the gesture. | Retain confirmation, provide an accessible alternative/action label, and use consistent, explicit “Delete permanently” vs. “Remove from playlist” copy. Do not make a single swipe destructive without confirmation. |
| Some icon actions have small hit areas and weak accessible naming. | Search-result action buttons are 32 px and library action controls are 40 px; explicit `Semantics` and focus styling are sparse. | Set at least 48×48 logical-pixel targets, add semantic labels/value/state and visible keyboard focus; do not rely on color, long-press or haptics alone. |
| Remote availability and settings access are inconsistent. | Search and recommendations have separate failure treatment; no app-wide offline status exists. API-key selection is reached through an undocumented four-tap gesture, and its title is French while its body is English. | Make each remote failure recoverable and distinguish it from empty content. Decide whether the key screen is an internal/admin utility or user-facing configuration before changing its entry point; normalize its language only after product locale is confirmed. |
| Large local libraries may block the interface during file enumeration. | Library and picker use synchronous `listSync()` enumeration inside their load flow. | Measure on representative library sizes. If stalls are observed, schedule an explicit performance follow-up (isolate/asynchronous enumeration) rather than hiding it with a loading animation or changing file behavior during the visual migration. |

### Core user journeys

| Journey / goal | Current interaction sequence | Friction / risk | Recommended experience and expected behavior after migration |
|---|---|---|---|
| Discover and search | Open Search; type at least three characters and wait for debounce, or submit; scroll results/recommendations. | Inactive tab labels are hidden; recommendation rails have no visible route to download; first-time empty welcome is the main discovery affordance. | Keep the three destinations self-identifying; make search entry, recommendation refresh and play/download affordances visually distinct. Search remains the same service and timing; users can identify the next action without learning a hidden gesture. |
| Play a search result | Tap the result row or its play icon; loading is reflected in the result and persistent mini-player; tap mini-player to expand. | Redundant play targets can be ambiguous; stream loading may take time, so progress and currently selected title must remain legible. | One clear row-level play action; immediate selected/loading feedback with track title; no stale item shown as current. Playback continues into the mini-player and opening it does not restart playback. |
| Download a track | Tap Download in a result row; watch progress; receive success/failure snackbar; find the saved item under Library. | Recommendation download requires long-press plus sheet; downloaded check is icon-only; slow/failed transfer should not look complete. | Provide a visible equivalent download action in both result and recommendation contexts; show labeled progress, explicit success/error and a text/semantic downloaded state. The action still saves to the existing local library. |
| Find downloaded music | Select Library tab and choose a local track or its play control. | Library has a static empty state; icon-only inactive navigation can obscure where local files live. | Label Library clearly and state that it contains saved local tracks; retain artwork/title fallback and distinguish empty from loading/error. A selected item starts the existing local playback sequence. |
| Create/manage playlists | Select Playlists; use FAB or empty-state CTA; enter a name; open a playlist; use detail actions. | Empty names close silently; create affordance placement differs between empty and populated state. | Keep Create Playlist in a predictable location in both states; inline validation prevents silent dismissal. Success feedback confirms creation; the playlist list and detail route remain unchanged. |
| Add/remove tracks from a playlist | From Library, use add-to-playlist sheet and select a playlist; or open details → Add Songs → select files → check action. Remove by swipe and confirmation. | Add paths differ by entry point; picker does not show selection count; the removal snackbar's Undo is misleading. | Use consistent playlist naming and explicit already-added/selected feedback; show selected count and confirm completion. Make removal copy unambiguous and make Undo truthful or omit it. No storage format changes. |
| Play a track or playlist | Tap a playlist row's play control, or use the playlist-detail Play All FAB; local files form playback sequence. | Play targets and list row behavior should be distinguishable; deleted/missing files need clear recovery feedback. | Keep the track title and artwork visible, disable unavailable controls clearly, explain missing-file errors and retain the current local sequence. Do not change queue semantics. |
| Control from the mini-player | Current/loading player appears at bottom; tap the strip to expand; tap its play/pause control to toggle. | A whole-strip tap and nested control must remain separate; current title can truncate and status needs to distinguish pause from buffering. | Artwork/title opens Now Playing; the labeled play/pause control only toggles playback. Show title (and artist if available/space allows), a concise state and progress without blocking navigation. |
| Use expanded Now Playing | Tap/drag the panel; use play/pause, previous/next, seek, volume and, for local playlists only, the queue sheet. | Compact layout below 360 px omits ±10 s controls; remote queue is not exposed as a list; affordances/disabled states must stay predictable. | Preserve familiar control order and available states; make disabled previous/next and buffering visible and announced. Artwork remains dominant, seeking remains usable, and drag/tap transitions do not interrupt audio. Do not invent remote queue controls. |

### Interaction and feedback contract

| Gesture/state | Consistent rule |
|---|---|
| Tap | One primary action per surface. Tapping the result/card plays only where its label/whole-row behavior makes that expectation clear; nested download/add controls perform only their own action. |
| Long-press | Optional shortcut only. Never the sole way to find an important existing action such as Download. Provide accessible alternatives for touch and keyboard users. |
| Swipe | Reveal a labeled Delete or Remove action; require the existing confirmation before destructive work; distinguish removing from a playlist from deleting a local file permanently. |
| Drag | Dragging the player panel expands/collapses it; do not add reorder/rearrangement behavior without product approval. Preserve tap-to-open as an alternative. |
| Pressed/focused/selected | Tactile pressed offset/shadow for pointer/touch; visible focus ring for keyboard; selected/playing state includes icon/text/semantics, not color alone. Haptics remain supplementary. |
| Disabled/loading | Explain why previous/next or submit is unavailable where useful. Show a spinner/progress plus readable label; do not let an old track appear to be the new selection while loading. |
| Success/error | Use one consistent, accessible snackbar/inline pattern with concise outcome and a recovery action when possible. Keep errors distinct from empty results; avoid success-colored feedback for incomplete downloads. |
| Motion/haptics | Short, interruptible transitions; avoid repeated motion; honor reduced motion. Keep existing selection/delete haptics only when they reinforce a completed action. |

### Change classification and approval boundary

| Category | Examples | Plan |
|---|---|---|
| Visual-only; no action changes | Tokens, contrast, typography, outlines, hard shadows, artwork framing, spacing, focus/pressed styling. | Implement within the design-system phases. |
| UX improvements within existing features | Persistent tab labels, visible Download on recommendation cards, one clear play affordance, truthful playback/download state, form validation, selected count, explicit loading/empty/error states, larger targets, accessible labels, truthful destructive feedback. | Include in screen phases; preserve existing service/data contracts and test expected behavior. |
| Product/IA or new-feature decisions | Promote hidden API-key screen into a standard Settings route, add favorites/likes, albums/artists/profile/authentication, add search filters, add remote queue inspection/reordering, add new playback modes. | Document separately; do not implement without product-owner approval. A real undo action should also be explicitly accepted before adding behavior beyond the currently advertised stub. |

## 3. Proposed Mouzika visual direction

### Concept: “Independent record-store sleeve”

Treat Mouzika like an editorial record-store listening station: warm paper, dense black ink, one loud violet brand signal and small, deliberate bursts of acid yellow. Let square artwork and strong record-label typography do most of the expressive work. The app should feel tactile and collectible, not like a generic colored-card dashboard. Use the same visual rules in both themes; invert the paper/ink relationship rather than inventing a separate dark identity.

### Palette proposal

| Token | Light | Dark | Intended use |
|---|---|---|---|
| `canvas` | `#F5F0E6` | `#17151A` | Main screen background |
| `surface` | `#FFFDF7` | `#242128` | Cards, sheets and dialogs |
| `ink` | `#17151A` | `#F5F0E6` | Main text and outlines |
| `mutedInk` | `#5D5860` | `#B8B1BE` | Supporting copy/icons |
| `brandViolet` | `#6646F9` | `#9B88FF` | Existing Mouzika identity, primary action/selected accents |
| `acid` | `#E8FF4A` | `#DFFF45` | Active/featured markers and selected states; use ink foreground |
| `orange` | `#FF7138` | `#FF8758` | Occasional editorial accent or non-destructive progress marker |
| `danger` | `#B42318` | `#FF766C` | Destructive actions and errors only |
| `success` | `#176B45` | `#64D49A` | Downloaded/complete state only |

Keep violet as the recognizable brand color; use acid as a punctuating highlight, not a second background everywhere. Do not use color alone to convey play/loading/error/selection. Verify all text and icon combinations against WCAG AA (4.5:1 normal text, 3:1 large text and meaningful controls); retain ink-on-acid and test violet foreground combinations before shipping.

### Typography

- Display/headline: a bundled, licensed **Barlow Condensed** bold face for screen titles and large Now Playing metadata. Use uppercase selectively, with compact leading and restrained tracking.
- Interface/body: a bundled, licensed **DM Sans** regular/medium/bold family for song titles, labels, metadata, form copy and controls. Keep song/artist text mixed-case and readable.
- Suggested scale in Flutter logical pixels: display 32/36, screen title 26/30, section title 20/24, card/title 16/20, body 14/20, label 12/16, metadata 11/14. Respect system text scaling; allow wrapping/scrolling rather than clipping titles.
- `google_fonts` is already declared, but runtime font fetching is a poor offline guarantee. Prefer bundling the selected licensed font files and declaring font families in `pubspec.yaml`; do not add a font package. Confirm bundle size and offline fallback during implementation.

### Shape, layout and interaction rules

- Use square corners for the system’s panels/cards and artwork. Allow only a small 2–4 px corner treatment on inputs or compact utility controls where it improves usability; reserve circles for genuinely round controls such as play and progress rings. Avoid the current broad range of pill surfaces.
- Outline high-priority cards, fields, buttons and dialogs with a consistent 2 px ink border; use 3 px for the featured Now Playing frame or selected emphasis. Avoid outlining every text/icon.
- Replace soft ambient shadows with a single hard offset shadow (typically 4 px right/down, no blur; 6 px for the hero). Use it on a small number of tactile surfaces. Pressed state shifts the shadow toward zero and translates the surface by 2–3 px; selected state uses an explicit accent fill/border.
- Use a 4 px spacing base: 4, 8, 12, 16, 24, 32, 40, 56. Give sections clear 24–32 px separation; keep dense result rows compact and predictable. Use 16 px minimum screen gutters and adapt to width/safe areas.
- Keep artwork square and prominent, with a crisp frame and a small caption/metadata treatment. Never obscure its center with decoration. Preserve source-specific thumbnail loading and local artwork fallback.
- Use quick, restrained feedback (roughly 100–180 ms) for press/selection; avoid continuous animation and large fades/scales. Respect reduced-motion settings. Keep playback feedback immediate and standard.

## 4. Design-system specification

Create a small shared Flutter design foundation before screen-by-screen styling. Proposed additions:

- `lib/theme/mouzika_tokens.dart` — palette, spacing, border widths, corner radii, shadow offsets, type scale and motion durations.
- `lib/theme/mouzika_theme.dart` — light/dark `ThemeData`, `ColorScheme`, typography, app bar, navigation, button, input, dialog, bottom-sheet, FAB, slider, progress, snackbar and focus styling.
- `lib/widgets/design_system/mouzika_button.dart` — primary, secondary/outlined, destructive and icon-button styles; compact/regular sizes; disabled/loading states and minimum 48×48 interactive targets.
- `lib/widgets/design_system/mouzika_card.dart` — outlined, flat and featured card treatments, with no business or playback logic.
- `lib/widgets/design_system/mouzika_section_heading.dart` — reusable title/optional action row.
- `lib/widgets/design_system/track_artwork.dart` — common square network/local artwork frame and fallback; preserve existing image-source behavior.
- Build on Flutter Material controls and existing dependencies. Add a primitive only where an audited pattern is genuinely shared; do not build a parallel design framework.

Component rules:

| Component | System behavior |
|---|---|
| Buttons | Solid violet/ink primary with high-contrast label, outlined secondary, text/quiet tertiary, red destructive. Acid can mark a featured action with ink text. Distinct enabled, pressed, focused and disabled states; never use color as the only state cue. |
| Inputs | Square/near-square surface, 2 px border, label/hint/error/help slots, strong 3 px focus ring, clear button with an accessible label. Keep search debounce, submit, clear and focus callbacks unchanged. |
| Cards and rows | Outlined and mostly flat; artwork/card hit region stays independent of nested download/play actions. Expose pressed/focus/selected/loading feedback. No extra card hierarchy where a simple divider is clearer. |
| Artwork | Stable square crop and dimensions, explicit loading/error fallback, cache and keys unchanged. Use a frame/accent plate, not a gradient over every image. |
| Dialogs/sheets | Ink outline, hard shadow, square form; preserve confirmations, cancel paths, safe areas, scrollability and each existing callback. Use destructive styling only for delete/remove. |
| Navigation | Selected tab keeps both icon and label visible/understandable with clear focus. Preserve three destinations, `IndexedStack`, theme toggle and mini-player relationship. |
| Player controls | Minimum 48 px targets, familiar play/pause/skip/seek/volume affordances, clear buffering/disabled states and stable progress/time labels. Artwork leads the expanded player. |
| States | Shared visual grammar for loading, retryable error, empty, offline/unavailable, download progress, downloaded, selected and disabled. Keep state-specific existing behavior and wording unless copy changes are separately approved. |

## 5. Screen-by-screen migration strategy

| Screen/flow | Neo-Brutalist treatment and migration scope | Existing behavior to preserve |
|---|---|---|
| App shell and tabs | Paper/ink scaffold, editorial screen title, compact theme control, three clear tabs with selected block marker; dock the mini-player as a framed player strip. | `IndexedStack`, tab selection, tab animation, haptics, system-bar styling, theme persistence, panel sizing and current source/loading detection. |
| Search landing/discovery | A clear search masthead; one intentional featured recommendation treatment; consistently sized recently-played and playlist artwork rails. Avoid turning each section into a different colored card. | Search focus from welcome CTA, recommendation refresh/cache fallback, recent local playback, playlist-detail push, scroll/state retention. |
| Search results | Dense, legible rows with artwork-first crop, title/channel hierarchy, a clear duration marker and separate play/download controls. Use explicit outlines for focus and selected/loading states. | 3-character threshold, 350 ms debounce, immediate stale-query invalidation, retryable pagination, deduplication, play ownership, download progress/completion and downloaded indicator. |
| Search welcome/loading/empty/error | Reuse a compact icon/artwork treatment and button/state components; error includes a clear retry; empty result provides the existing return-to-home action. | Existing callbacks, focus behavior, loading visibility, retry and no-results distinction. |
| Recommendations | Editorial square art tiles and a restrained section action. Shimmer remains static/low-cost or is simplified to a non-animated placeholder if reduced motion is enabled. Long-press sheet gets the shared sheet/action style. | Async refresh, retained cached results on failure/empty response, initial shimmer/error chip, tap-to-play and long-press play/download. Do not activate the currently unused grid helper without a product need. |
| Music Library | Local track row with square artwork, title and secondary local label; visually distinct play/add actions. Swipe delete remains a secondary gesture with visible confirmation before file removal. | Filesystem scan, metadata/fallback title, play sequence, playlist add sheet, delete confirmation and its file/artwork/Hive/playlist/recent side effects, loading/empty states. |
| Playlists list | Clear list cards with first-track artwork where available, playlist name/count, add action, and a destructive swipe confirmation styled consistently. | Create dialog, FAB and empty-state create CTA, list/detail routing, persisted playlist data, deletion flow and loading state. |
| Playlist details | Playlist title and song rows with crisp artwork, visible add/play-all controls and a clear remove-from-playlist treatment. | Picker route/selection return, add deduplication, single/all local playback, remove confirmation, file-existence filtering, parent update callback and empty/loading states. |
| Song picker | High-contrast selectable local rows with visible selected check, clear submit action, and empty state. | Filesystem contents, title lookup, multi-selection and returned selected paths. |
| Mini-player / loading player | Compact framed dock: square cover, title/up-next, play/pause and a single progress affordance. Loading gets a clearly labeled phase and progress, not competing spinner decoration. | 65 px shell constraint unless safely adjusted with its parent; stream-loading-before-audio behavior, progress, media item, play/pause and opening the same panel. |
| Expanded Now Playing | Treat as the signature music surface: dominant artwork in a sharp ink frame, asymmetric but stable metadata/control composition, violet play control and acid as a small live/active marker. Keep transport controls visually familiar and uncluttered; seek/volume remain distinct. | Same media stream and metadata, local/network art fallback, responsive artwork clamp, compact controls below 360 px, buffering, prev/next, ±10 s where available, seek/time, volume, local-only queue sheet and loading/error/no-track states. |
| API key settings | Apply form, dropdown, refresh, disabled/loading, empty and error styles consistently; use sober settings treatment rather than discovery colors. | Hidden four-tap entry, Firebase fetch, persisted value/name, refresh and selection behavior. Do not expose secrets in UI or alter contracts. |

Albums, artist profiles, favorites, user profiles, authentication and a full remote queue are **not migration screens**. If product work later adds them, define separate requirements and routes first.

## 6. Phased, dependency-aware roadmap

### Phase 0 — Baseline, UX audit and acceptance capture (heuristic audit completed; validation remains)

- **Objective:** Record current journeys, usability friction, theme behavior, state variants and player regressions before changing UI.
- **Files:** This plan; existing `test/` suite; the screens/widgets listed above.
- **Dependencies:** None.
- **Tasks:** Walk through each journey in the table above against the actual screens; record steps, ambiguous targets, discoverability, error recovery and accessibility gaps. Separate visual changes, existing-feature UX improvements and product decisions. Capture Search, Library, playlist dialog/detail/picker, collapsed/loading/expanded player in light and dark themes; record viewport sizes and the known Impeller opacity log. Validate high-priority friction in task walkthroughs before any product/IA change.
- **Risk:** Source inspection is heuristic, not user research; service/device variability can be mistaken for UX friction or a UI regression.
- **Validation / done:** Each core journey has a current sequence, evidence-based friction, rationale, recommendation and expected post-migration behavior. Capture repeatable screenshots and current limitations; do not claim measured usability or performance without measurement.

### Phase 1 — Tokens, themes and reusable primitives

- **Objective:** Centralize the new design decisions before migrating individual pages.
- **Files:** Add `lib/theme/mouzika_tokens.dart`, `lib/theme/mouzika_theme.dart`, the focused `lib/widgets/design_system/` primitives above; update `lib/main.dart`; inspect `pubspec.yaml` only if bundling font assets.
- **Dependencies:** Phase 0 baseline.
- **Tasks:** Implement both themes and component themes; persist and restore current light/dark choice unchanged; define focus, disabled and pressed styles; add only shared primitives needed by audited screens.
- **Risks:** Theme rebuild can affect large `IndexedStack` trees; bundled fonts affect package size; direct inline styles remain until migrated.
- **Validation / done:** Theme switching still persists through restart; primitives pass contrast, text-scale, disabled/focus and minimum-target checks; no player/provider/service changes.

### Phase 2 — Shared visual patterns and artwork

- **Objective:** Remove divergent styling at the lowest shared UI layer first.
- **Files:** Update `lib/widgets/search_bar_widget.dart`, `search_result_item.dart`, `search_state_widgets.dart`, `recently_played_section.dart`, `playlists_section.dart`, `recommendations_section.dart`, and `action_button_widget.dart` only if its usage is confirmed. Recheck `stream_loading_overlay.dart` before changing it: it is not referenced by inspected production UI.
- **Dependencies:** Phase 1 primitives.
- **Tasks:** Migrate artwork/fallbacks, headings, row/card actions, loading/error/empty states, progress display and recommendation sheet. Preserve Image.network/Image.file/cached-image choices and nested hit targets. Do not spend effort styling unused components unless a real call site is found.
- **Risks:** Gesture propagation changes can make play/download actions overlap; replacing image widgets can break local artwork or loading behavior.
- **Validation / done:** Existing callbacks and state variants work identically; keyboard focus is visible; long titles, missing artwork and download/stream progress remain legible.

### Phase 3 — App shell, discovery and search

- **Objective:** Establish the visual identity at the app entry point and primary journey.
- **Files:** `lib/screens/home_navigation.dart`, `lib/screens/search_screen.dart`, plus shared widgets migrated in Phase 2.
- **Dependencies:** Phases 1–2.
- **Tasks:** Restyle app bar, bottom navigation, tab transitions, discovery section spacing and search/results layout. Keep all tab destinations understandable when inactive; expose recommendation download consistently; remove redundant play affordance only if the row remains an obvious play target. Keep visual state tied to existing model/player streams; avoid changing route, list, query or async logic.
- **Risks:** Panel bounds, system insets, keyboard, mini-player padding and tab retention are coupled in `HomeNavigation`/`SearchScreen`.
- **Validation / done:** Search/welcome/clear/submit/pagination/retry/download/play and tab switching pass in both themes; users can distinguish play from download and find each tab without guessing; no lost query state or player interruption; layout works with keyboard and narrow width.

### Phase 4 — Library and playlist management

- **Objective:** Apply the system to local collection and playlist workflows.
- **Files:** `lib/screens/music_library_screen.dart`, `playlist_screen.dart`, `playlist_details_screen.dart`, `song_picker_screen.dart`.
- **Dependencies:** Phases 1–2; app shell from Phase 3 for end-to-end entry.
- **Tasks:** Migrate local track rows, playlist cards, dialogs, bottom sheets, FAB, empty/loading states, selection rows and destructive affordances. Add inline blank-name validation, selection count and actionable local-file failure feedback. For the misleading removal Undo, either make it truthful with explicit product acceptance or remove/rename the false promise. Do not rewrite file/Hive/SharedPreferences operations.
- **Risks:** Swipe confirmation and async deletion timing; dynamic text and safe areas in modal content.
- **Validation / done:** Downloaded local item plays; add-to-playlist, create/delete playlist, add/remove songs, picker return and play-all preserve behavior. Blank names do not fail silently; selection/removal outcomes are clear; confirm delete never accidentally plays or deletes the wrong item.

### Phase 5 — Persistent and expanded player

- **Objective:** Complete the signature Now Playing design without destabilizing playback.
- **Files:** `lib/widgets/mini_player_widget.dart`, `lib/screens/now_playing_screen.dart`, and the shell integration in `home_navigation.dart`.
- **Dependencies:** Phases 1–3; coordinate with Phase 4 where local playlists invoke playback.
- **Tasks:** Restyle compact, loading and expanded player surfaces; unify artwork, transport controls, progress/volume and local queue sheet. Ensure the current item and buffering/playing/paused state remain identifiable, title truncation is graceful, and strip-tap vs. play/pause hit regions are independent. Keep stream subscriptions, manager, keys, route/panel ownership and playback service untouched.
- **Risks:** Panel-open state, `ValueKey`-driven remounts, small-height layouts, text scaling and added animation can affect playback continuity or trigger existing Impeller issues.
- **Validation / done:** Track A→B rapid selection, local and remote playback, pause/resume, seek, volume, buffering, next/previous, panel expand/collapse, navigation, background controls and app resume stay consistent. Users can identify the active item and control without ambiguous tap targets. Confirm audible output on device; a moving progress bar alone is insufficient.

### Phase 6 — Settings and accessibility/responsive audit

- **Objective:** Finish secondary controls and harden every surface for accessibility and viewport variation.
- **Files:** `lib/screens/api_key_settings_screen.dart`; all migrated screens/widgets; theme/components; `pubspec.yaml` only if assets are added.
- **Dependencies:** Phases 1–5.
- **Tasks:** Apply form states to key selection; verify touch/focus targets, semantic labels, system text scaling, keyboard navigation, safe areas, reduced motion and desktop/web pointer hover where those platforms are supported.
- **Risks:** Small screens and large text can expose overflow in cards/dialogs/player controls; platform behavior differs across Flutter targets.
- **Validation / done:** No clipped controls at supported widths/text scales, all actions are accessible by keyboard/screen reader, destructive actions are clear, and contrast meets target combinations.

### Phase 7 — Regression, visual consistency and release polish

- **Objective:** Compare the migrated experience to the baseline and close regressions.
- **Files:** UI tests/goldens under `test/` (candidate additions: `test/mouzika_theme_test.dart`, `test/design_system_widgets_test.dart`, and screen goldens); existing test files remain unchanged unless UI behavior needs coverage.
- **Dependencies:** All previous phases.
- **Tasks:** Run analyzer and full tests; test both themes, missing artwork, empty/error/loading/disabled states, real playback, navigation, download progress, text scaling and representative Android plus other release-target platforms. Review every surface for rogue colors, radii, blurred shadows and inconsistent focus behavior.
- **Risks:** Golden differences from system fonts, device pixel ratio and image/network data; avoid treating baseline bugs as regressions or silently accepting new ones.
- **Validation / done:** Existing service/player/search/cache tests pass; focused widget/golden tests cover new shared UI states; device flows match baseline functionality; known Impeller warning is retested and accurately reported.

## 7. Affected files and explicit non-scope

### Existing UI files expected to change

- App integration: `lib/main.dart`, `lib/screens/home_navigation.dart`.
- Screens: `lib/screens/search_screen.dart`, `music_library_screen.dart`, `playlist_screen.dart`, `playlist_details_screen.dart`, `song_picker_screen.dart`, `now_playing_screen.dart`, `api_key_settings_screen.dart`.
- Shared widgets: `lib/widgets/search_bar_widget.dart`, `search_result_item.dart`, `search_state_widgets.dart`, `recently_played_section.dart`, `playlists_section.dart`, `recommendations_section.dart`, `mini_player_widget.dart`.
- Theme/provider: `lib/providers/theme_provider.dart` should normally need no behavioral change; update only if theme integration cannot use its existing `isDarkMode`/`toggleTheme` API.
- Candidate conditional file: `lib/widgets/action_button_widget.dart` is currently not referenced by the inspected `lib/` call sites. Confirm use before migrating or deleting.
- `lib/widgets/stream_loading_overlay.dart` is also currently not referenced by inspected production UI; the active stream loading UI is in the mini-player. Do not conflate them.

### Planned additions

- `lib/theme/mouzika_tokens.dart`
- `lib/theme/mouzika_theme.dart`
- Focused reusable components under `lib/widgets/design_system/`
- Focused UI/theme tests under `test/` after the visual foundation exists.
- `pubspec.yaml` and local font assets only if font files are bundled.

### Keep out of the styling diff

Unless a separately approved bug requires it, do not change `lib/services/` playback/search/download contracts, `lib/backend/`, models or serialization, Firebase/API behavior, provider ownership, Hive/SharedPreferences schemas, Android/iOS/native audio configuration, or the test-only device diagnostic entrypoint. In particular, do not change `AudioPlayerManager`, `SlidingUpPanel` state ownership, search invalidation/pagination, playlist persistence or downloaded-file operations to achieve a visual effect.

## 8. Risks and mitigation

| Risk | Mitigation |
|---|---|
| Inline `GoogleFonts.poppins`, direct colors, gradients and radii bypass the theme. | Migrate by shared surface in phases; use a final search/review for remaining styling literals instead of a risky global replacement. |
| Theme changes rebuild the preserved tab tree or remount player widgets. | Keep current provider/panel ownership, stream subscriptions and keys; verify playing audio during light/dark toggles and tab changes. |
| Art varies in brightness and network/local availability. | Keep crop, source selection, cache and fallback logic; test text/control contrast against art and place controls on stable surfaces. |
| Neo-brutalist density harms readability or larger text. | Apply strong geometry mainly to containers, preserve line-height/gutters, permit wrapping/scrolling, test large system text and small widths. |
| Search, download, delete and nested actions regress due to gesture restyling. | Preserve gesture boundaries and callbacks; add focused widget tests for independent play/download and confirm/cancel actions. |
| Current panel sizing/keyboard/safe-area behavior becomes clipped. | Treat shell geometry as an integration concern; validate on a narrow phone, short viewport, keyboard-open, and any supported desktop/web layout. |
| Added font/network/animation work affects offline startup or performance. | Bundle licensed fonts; add no package dependency; avoid blur/continuous animation; test reduced motion and offline launch. |
| Existing Impeller inherited-opacity warning gets obscured by new animation. | Keep motion restrained; capture and compare device logs; isolate regressions rather than disabling renderer behavior blindly. |
| Heuristic UX findings may not match real user expectations. | Validate priority findings with task-based walkthroughs; label source-based hypotheses as hypotheses and get product approval for navigation/behavior changes. |
| Requested product areas do not exist. | Keep albums/artists/favorites/profile/auth/full queue explicitly out of scope; propose them only as future independent work. |

## 9. Testing and validation strategy

1. **Before UI changes:** run existing tests and analyzer as the baseline; capture existing appearance and the current three-tab/player flows on a representative device. The work log records prior passing service tests and a prior unresolved Impeller opacity log; rerun rather than assuming these remain current.
2. **Automated regression:** retain `test/audio_file_cache_test.dart`, `test/playback_requests_test.dart`, `test/search_session_test.dart`, and `test/widget_test.dart`. These protect cache integrity, latest-selection playback ownership, query/pagination isolation and loading-state ownership; they do not substitute for screen tests.
3. **New focused widget tests:** cover theme values/restoration, button focus/disabled/loading states, search-field callback/focus behavior, result play vs. download action separation, artwork fallback, destructive dialog cancel/confirm, and player-control availability while buffering. Add tests only for changed behavior/components.
4. **Visual tests:** create deterministic goldens for shell, Search welcome/results/error, Library empty/populated, playlist dialog/list/detail, mini-player normal/loading, Now Playing with/without artwork, and API-key loading/error. Fix viewport, text scale, theme and fake data; avoid external network imagery in goldens.
5. **Device journey tests:** Search → play → collapse/expand player → change tabs; download → verify Library → add to playlist → play one/all; create/delete playlist; add/remove a song; pause/resume and background controls. Test remote failures/retry and offline local playback without modifying service behavior.
6. **Usability walkthroughs:** Ask representative listeners to complete first-use tasks without coaching: find and play a result, download and locate it, create a playlist, add/remove a track, and pause/expand/resume from the mini-player. Record completion, hesitation/mis-taps, recovery and perceived clarity before and after; do not claim improvement from visual inspection alone.
7. **Accessibility/responsive checks:** light/dark, narrow phone (<360 px), normal and large text scale, keyboard open, portrait/landscape where supported, screen reader semantics, keyboard focus/activation, minimum 48 px targets, reduced motion, WCAG AA contrast, safe areas, and RTL/non-Latin text rendering.
8. **Performance/platform checks:** no expensive blurred backdrops or repeated infinite motion; inspect image sizing/rebuilds and frame behavior. Verify release-supported Android/iOS and other declared Flutter targets as applicable. Report platform/device actually tested, not all project scaffolds as supported.
9. **Final gate:** `flutter test --no-pub`, `flutter analyze` (report warnings separately), `git diff --check`, goldens, usability walkthroughs, and device playback checks. Compare to Phase 0 baseline and report known existing limitations distinctly.

## 10. Recommended implementation order and acceptance criteria

**Order:** baseline and UX audit → product decisions for any IA changes → tokens/theme → shared primitives/artwork/state patterns → shell and Search → Library/Playlists/Picker → mini/expanded player → API-key settings treatment → accessibility/responsive sweep → usability validation → full regression and visual polish.

This order follows actual dependencies: establish the evidence and approval boundary first; themes feed all screens; shared states/artwork/actions are reused across Search and local collections; the shell owns the persistent player panel; the full player depends on stable shared controls and must be validated against working playback. API-key settings is secondary and its discoverability is a product/IA decision, not an assumed route change.

The migration is accepted only when:

- The app has one documented token source and all active screens use the shared light/dark component themes; styling literals are intentional, not accidental remnants.
- Existing navigation, theme persistence, search debounce/pagination/retry, downloads, local library, playlist edits, panel behavior and API-key selection work unchanged.
- Each core journey has a clear primary action, predictable feedback and recovery; existing actions are not hidden behind long-press alone, and no new user-facing flow adds unnecessary steps.
- Playlist creation does not silently dismiss invalid input; picker selection and destructive outcomes are clear; no UI advertises an undo that does not undo.
- Playback continues across tab navigation and panel transitions; controls and progress reflect the same audio service state; local-only queue limitations remain unchanged.
- Every implemented loading, empty, error, disabled, selected, focused, downloaded and playing state has a defined visual treatment and is exercised.
- Contrast, keyboard/screen-reader operation, touch targets, text scaling, reduced motion, safe areas and supported responsive layouts pass the checks above.
- Usability walkthroughs check task completion clarity, unnecessary interactions, navigation discoverability and error recovery; observed results—not design assumptions—support UX claims.
- Any new route, queue/favorites/catalog feature or other product-behavior change is separately approved before implementation.
- Automated tests/analyzer/goldens and real-device validation are reported with exact results and any outstanding warnings; no new dependencies are introduced solely for styling.

## Repository references inspected

- Project setup: `README.md`, `pubspec.yaml`, `analysis_options.yaml`, `lib/main.dart`
- Existing implementation/priorities: `docs/WORK_LOG.md`, `docs/IMPROVEMENT_PLAN.md`, `docs/DEVICE_CHECKS.md`
- Existing tests: `test/audio_file_cache_test.dart`, `test/playback_requests_test.dart`, `test/search_session_test.dart`, `test/widget_test.dart`
