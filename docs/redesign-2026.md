# Lune redesign 2026

This redesign is a steer for the lead, not a spec. Take the recommended default on each decision tag, and polish beyond the prototype.

Design proposal for review, 3 December 2026. This PR contains design files only. Implementation, builds, signing, and release work wait for approval.

Open the [clickable prototype](prototype/index.html). Its index covers 51 screens and states. Each has [light and dark PNGs](prototype/screens), named `<screen>-<appearance>.png`. Start with **01 Card decision**, then **02 Albums**. The Mac window scales to fit a 390 px phone. **Zoom in** lets you inspect it at full size and pan. The surrounding review controls stay at phone size. This is a Mac app viewed on a phone, not a proposed iPhone app.

## Start with the app that exists

The proposal follows `Lune/App/ContentView.swift`, `Lune/App/LuneApp.swift`, and every screen under `Lune/Views/`. Source inspection covered the library, playlists, search, queue, players, onboarding, certificate prompts, and all four Settings tabs. The existing app has a 900 by 600 minimum window, a native split sidebar, and a playback bar inset beneath the content. Expanded and full players are overlays. Full player owns native full screen. Queue already uses a sheet and drag handles. PiP and a menu bar player already exist.

The current visual system uses system typography, system grouped backgrounds, rounded controls, translucent player panels, gradients on genre tiles, and artwork shadows. Direction H replaces that presentation while keeping the existing actions. This Linux review did not run or screenshot the native app. The PNGs show the browser prototype, not a verified SwiftUI implementation.

The format follows the Meterkat and Makeable `docs-redesign-2026` proposals. The brand reference is sahilsaleem.com's `docs/redesign/design.md`, especially its colour tokens, typography, fills, radii, and hard shadow. This document is an explanation of the proposal, not an implementation specification.

## Brand choices

Lune owns black `#111111`. Music already brings colour through album artwork. A black primary action and selected sidebar row give that artwork room, and match the approved icon. Cobalt, pink, lime, and amber remain the family palette, not competing navigation accents. The sample covers use family colours as invented artwork only.

The approved `public/icons/apps/lune.svg` from the brand repository is embedded unchanged in the prototype. It has a black tile, white crescent, pink dot, and small `S.` mark. It is already approved, so there is no new icon decision. Native icon asset production and mask checks belong to implementation. Do not redraw the glyph or relocate the signature in this review.

| Role | Light | Dark |
| --- | --- | --- |
| Content ground | Pure white `#FFFFFF` | Black `#111111` |
| Main text | Black `#111111` | White `#FFFFFF` |
| Secondary text | `#555555` | `#BDBDBD` |
| Control and alert fills | `#F0F0F0` | `#242424` |
| Primary action | Black with white text | Black with white text |
| Selected navigation | Black with white text | White with black text |
| Keyboard focus | Cobalt `#1F35C9` | Lime `#C6E33A` |

White is the ground in every light-mode screen. Image-led content has no container. Native controls and alerts may use neutral fills. Cream and off-white grounds do not appear. Dark mode follows the system in the eventual app. The prototype theme button is a review control, not a proposal for another Settings preference. Full player keeps its existing dark listening space in both appearances. Amber and lime always use black ink. Pink is reserved for marks, highlights, and small accents, never a primary button fill. Black on pink passes AA at about 5.4:1, but the large fill can vibrate, so primary buttons use black with white text in both themes.

Headings use Archivo at width 62 and weight 900, starting at 38 pt for a library heading and 26 pt for a smaller heading. Regular-width Archivo at 14 pt handles app content, with 12 pt metadata. No words use a handwritten face. Notes use regular Archivo. There are no eyebrow labels above headings or sections. Fold meaningful context into headings or body copy. Hand-drawn SVG strokes may decorate a heading, but must not carry essential information. The approved icon retains its supplied signature artwork unchanged. macOS owns menu fonts, title bars, alerts, keyboard conventions, and media controls. In implementation, bundle licensed fonts, keep system fallbacks, and let long or non-Latin names wrap in a regular-width face. Do not stretch rendered text to imitate condensation.

Use no container for album, artist, playlist, and other image-led tiles. The image edge defines the tile. Put the title and subtitle directly below, with no panel, surrounding padding box, outline, or fill. Spacing groups the items. Reserve filled surfaces for groups that need them, such as alerts and sheets. Screen 01 compares the same album with no container, a filled block, and a white card with a 2px `#111111` edge and `8px 8px 0 #111111` shadow. No container is the default. The filled and outlined content-card treatments appear only in that comparison. No coloured left-edge stripes or thin outlined rounded boxes. Inputs are neutral filled controls. Production controls may retain a native boundary where macOS needs it for usability.

Spacing follows an 8-unit rhythm, with 24 to 32 pt between major groups and 12 pt from an image to its title. Content tiles have no outer padding. Native control shapes win over decorative brand shapes. Keep album titles and track names regular width. Only short headings use the condensed face.

## Screens and states

The names in the first column match prototype index entries. Every row has a PNG in both appearances. Index-only error examples are review fixtures, not additional production navigation.

| Prototype screens | What changes and why |
| --- | --- |
| 01 Card decision | Compare the exact same album with no container, a filled block, and the H outline with hard shadow. No container is the default. The artwork edge defines the tile, and labels sit directly underneath. D2 is labelled here. |
| 02 Albums, 03 Album list | Keep Albums as the initial selection. Preserve search, grid and list, genre filter, and name, artist, and year sorting from `AlbumGridView.swift`. Remove container fills, padding boxes, and decorative shadows from tiles. Group artwork and labels through spacing. D1 labels the product accent. |
| 04 Artists, 05 Artist drawer | Keep artist search, grid and list, and sorting. Put an artist's albums in a drawer over the library. Names stay regular width. This changes the current pushed detail presentation, not the information available. D3. |
| 06 Album drawer | Keep cover, artist, year, tracks, Play, enqueue, favorite, and add-to-playlist actions. Open it over the current collection instead of navigating to another page. A top-left Back action returns to the collection. Done remains a secondary close action when Play is the primary. D3. |
| 07 Songs | Preserve title, artist, album, and duration sorting, search, enqueue, favorites, and playlist actions from `SongListView.swift`. Use unboxed rows with spacing and type hierarchy. The track action sheet demonstrates the secondary commands. |
| 08 Genres, 09 Genre drawer | Keep name and song-count sorting, grid and list, and the albums within each genre. Keep genre artwork as the tile edge, with labels below and no surrounding panel. Genre albums open in a drawer. D3. |
| 10 Favorites, 11 Empty favorites | Keep the searchable, sortable starred-song list and Shuffle. Empty copy explains how to populate it. It does not imply a connection failure. |
| 12 Playlist, 13 Playlist error | Keep sidebar playlists, Play, Add to queue, and view-only sorting. The source uses server order by default and has no playlist track-reordering action. Do not add one. Keep duplicate track positions distinct. Details use a drawer, and a failed fetch offers Try again. D3. |
| 14 Search, 15 Search empty | Keep the current artist, album, and song groups and the empty search prompt from `SearchView.swift`. A global Search command remains in the native app's existing command system. This prototype exposes Search in the review index. Typing in the empty example opens populated results. |
| 16 Loading library | Preserve loading placeholders rather than showing an empty collection while data arrives. Use neutral blocks with no decorative outline. Respect Reduce Motion when implementing shimmer. |
| 17 Queue, 18 Empty queue | Keep the existing sheet, track selection, reorder handles, Clear, and Done. Move Done to a stable bottom footer. Clear produces the empty state. Queue order remains separate from the library. D4. |
| 19 Track actions | Represent the existing row context commands in a popover or sheet above the collection. Keep Play now, Add to queue, Favorite, and the existing playlist choices. The prototype uses one invented playlist. Native right-click and keyboard menus stay available. |
| 20 Expanded player, 21 Vinyl player | Keep the existing expanded overlay, artwork and record choices, format badge, seek, shuffle, previous, play and pause, next, repeat, volume, lyrics, PiP, and full-screen action. Remove decorative translucent edges. Black and white controls let the artwork lead. D5. |
| 22 Lyrics, 23 No lyrics | Keep the optional lyrics panel. A current line has contrasting text, not a coloured left stripe. The displayed lyrics are invented text for layout review. Missing lyrics get a plain message, never fabricated lyrics. |
| 24 Full player | Keep native full screen, its dark presentation, artwork or vinyl, lyrics, transport, and Escape back to expanded player. The prototype draws the destination but cannot enter native macOS full screen. D5. |
| 25 Not playing | Keep the library usable before a track is selected. The bar says Not playing and invites a selection. Production transport availability must continue to follow the playback engine. |
| 26 Picture in picture, 27 Menu bar player | Keep the existing small player windows. The menu bar popover retains track, artist, seek, and transport. PiP retains compact transport and close. Do not turn either into another library or add a new mini-player product. D5. |
| 28 Connect, 29 Connecting, 30 Connection error | Keep the one-screen server URL, username, and password form. Pin Connect to the bottom. Show progress and an actionable error without adding setup pages. Implementation keeps today's validation and credential handling. The prototype uses reserved example data. D6. |
| 31 Certificate trust, 32 Certificate changed | Preserve separate first-trust and changed-certificate warnings. Retain host, SHA-256 fingerprint, comparison guidance, Cancel, and Trust and connect. Use a native alert in the app. Trust must still pin only the exact certificate for that host. D6. |
| 33 Server settings, 34 Connection tested | Keep local and remote URLs, username, password, trusted certificates, Forget, Test connection, and Save. Test reports a result separately from Save. Pin the action footer. Do not alter the current restore-after-test behaviour. D6. |
| 35 Playback settings | Keep local and remote format and bitrate pickers, Menu bar player, and Hide main window when entering PiP. These controls apply immediately today. Do not add a misleading Save button. A Done footer closes the presentation. D6. |
| 36 Cache settings, 37 Cleared cache | Keep size limits, stored byte count, and Clear cache. The cleared state shows zero bytes after clearing track and image caches. The mock action only changes sample data. D6. |
| 38 Last.fm sign in, 39 Last.fm authorize, 40 Last.fm auth error, 41 Last.fm connected | Keep the existing browser authorization followed by Finish connecting. Keep Cancel, retryable errors, Disconnect, and the scrobbling toggle. Disable scrobbling until an account exists. Primary flow buttons share the bottom footer. D6. |
| 42 Recent scrobbles, 43 Top tracks, 44 Top artists, 45 Top albums | Keep the four current Last.fm tabs and existing time periods on ranked views. Use regular-width names and unboxed rows, without inventing a dashboard score. Existing library matching remains responsible for playable results. D7. |
| 46 No scrobbles, 47 Last.fm error | Show an empty history separately from a failed request. Keep retry and service-provided error detail in the app. These specimens must never make unavailable data look like zero plays. D7. |
| 48 App menu, 49 About Lune | Add a native About Lune window from the Lune app menu, plus an About Lune link in Settings. The content order is app icon and name, version and build, one plain description, linked creator credit, Privacy policy, Send feedback by email, Open-source licences, and the GitHub mark with an external arrow. Privacy policy opens the published policy, https://sahilsaleem.com/apps/lune/privacy, in the browser. Send feedback opens an email to support@sahilsaleem.com. D8. |
| 50 Privacy policy, 51 Open-source licences | Screen 50 stands in for the published policy at https://sahilsaleem.com/apps/lune/privacy, which the app opens in the browser. Show the repository GPL-3.0 licence and proposed Archivo font notice. Return to About without losing the library. |

The sidebar stays native in implementation. Shuffle all, Artists, Albums, Songs, Genres, Favorites, Last.fm, and existing playlists keep their roles. Settings remains a native separate window with the existing four tabs. The prototype shows it above the library to keep context visible on a phone. Album, artist, genre, and playlist detail drawers are the proposed presentation change. Nested details replace the contents of the same drawer, with the original library behind it.

## Interaction and access

Back is navigation at the top left, using a chevron and Back label or the native macOS control. Never put Back in a bottom action row. Only the forward or primary flow action stays pinned at the bottom. Each screen has one primary action with black fill and white text. Cancel, Skip, and other secondary actions are plain text. Primary flow buttons span the available width and all action labels stay on one line. Scrolling stops above the footer, just as library scrolling already stops above the playback bar. Transport stays fixed in its existing bottom area. Native window title-bar controls retain their macOS placement.

The prototype demonstrates navigation, theme, fit and zoom, local search filtering, sample sorting and genre filtering, favorite feedback, play and pause, queue insertion, queue handle reordering, connection progress, certificate choices, cache clearing, and the Last.fm authorization steps. Queue handles support pointer dragging and a keyboard alternative. Press Space on the source handle, focus a destination handle, then press Enter. No up or down reorder arrows.

Several actions intentionally give simulated feedback. Skip, shuffle, repeat, Save, and add-to-playlist do not perform engine or server work. Search uses static results, sort changes sample order, authorization does not open a real browser, and lyrics do not synchronize with audio. Runtime errors are reachable through the index so every proposal can be reviewed without manufacturing a network failure. The index and decision badges are review chrome only.

Implementation must keep keyboard focus within a modal, restore it on close, support Escape and native menu commands, expose selected and playing states to VoiceOver, and retain system media keys and Now Playing integration. Scale text before clipping it. Keep durations aligned with tabular figures and let long names wrap. Touch-friendly review controls do not replace the Mac's pointer and keyboard layout.

Black and white primary pairs have ample contrast. Final implementation must measure text at 4.5:1 and meaningful controls and focus marks at 3:1, including inactive, selected, and pressed states. Do not rely only on colour for errors or selections. The browser prototype has labelled controls and visible focus rings, but it does not prove native accessibility or keyboard behaviour.

## Decisions for Sahil

These are recommendations to accept or change in review, not questions blocking this PR.

1. **D1, product accent.** Use black for Lune, with black primary buttons and white text in both themes. Keep the approved crescent icon exactly. Review Albums in both themes.
2. **D2, card treatment.** Use no container by default. Screen 01 compares it with a filled block and the 2px black outline with hard offset shadow. Filled surfaces remain for groups that need them, such as alerts and sheets.
3. **D3, details.** Replace pushed album, artist, genre, and playlist details with drawers over the current collection. Keep the existing contents and actions. Nested selection reuses the drawer.
4. **D4, queue.** Keep the existing sheet and drag handles. Move Done into the bottom footer. Keep playlist server order and its existing view-only sorting.
5. **D5, players.** Keep the playback bar, expanded player, record choice, dark full player, PiP, and menu bar player. Apply H to the chrome while keeping platform transport and native full-screen behaviour.
6. **D6, forms and settings.** Keep one-screen server setup and the four current Settings tabs. Pin explicit flow actions at the bottom. Keep immediate playback and cache settings immediate, and preserve native certificate warnings.
7. **D7, Last.fm.** Keep the existing four stats tabs with a restrained list and artwork treatment. Preserve distinct empty, unavailable, and retry states instead of introducing new analytics.

8. **D8, About placement and destinations.** Add the standard native About Lune window under the Lune app menu and link it from Settings. Use the current source version 1.1, build 2, as the specimen. The description and creator link are ready for review. Feedback goes to support@sahilsaleem.com (Sahil's decision, 2026-12-05), not hello@. The privacy policy is published at https://sahilsaleem.com/apps/lune/privacy and the app opens it in the browser. Open-source licences includes the app licence and font notices. No support-payment link belongs in Lune.

## Verification and later implementation

The capture runner is [capture.cjs](prototype/capture.cjs). With Playwright available to Node and Chromium installed, run `node docs/prototype/capture.cjs`. `NODE_PATH` can point to an external Playwright installation. `PLAYWRIGHT_CHROMIUM_EXECUTABLE` can select an existing Chromium executable. Google Fonts needs a network connection for the intended typography. The rest of the prototype has inline CSS, JavaScript, icons, and artwork and can be opened as a local file. Offline, system fonts remain readable.

The runner captures each of the 51 states in light and dark, plus a 390 px phone index. It checks JavaScript errors, font availability, every index destination, phone fit, drawer return, search filtering, play and pause, keyboard queue reorder, the simulated connection path, both About entry points, and the required About link order. It also checks that image-led tiles have no background, padding, or border outside the three-option comparison. PNGs are browser design evidence only. Native layout, macOS material behaviour, media keys, live playback, certificate trust, server fallback, and real Last.fm authorization remain unproven by this work.

After design approval, implementation needs a separate scoped change and Mac verification. Preserve Keychain entries, UserDefaults keys, cache formats, Subsonic calls, scrobbling rules, certificate pinning, and saved display choices. No donation link belongs in this redesign. This PR stays open for design review.
