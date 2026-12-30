# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

Church Presenter — a multiplatform Flutter app (Android/iOS/macOS/Windows/Linux) for presenting song lyrics, Bible verses, and images to a congregation. The controlling device runs an embedded HTTP/WebSocket server; a separate display (browser, projector laptop, etc.) connects to it and renders whatever the controller broadcasts.

This project uses FVM — Flutter SDK version is pinned in `.fvmrc` (currently 3.41.4). Prefix Flutter/Dart commands with `fvm` (e.g. `fvm flutter run`) if the FVM-managed SDK differs from the globally active one.

## Common commands

```bash
fvm flutter pub get                 # install dependencies
fvm flutter run                     # run on a connected device/simulator
fvm flutter run -d macos            # run on a specific platform
fvm flutter analyze                 # static analysis (uses analysis_options.yaml -> flutter_lints)
fvm flutter test                    # run tests (test/ covers the home screen, celebrations, presets and shared sheets)
fvm flutter test test/some_test.dart --plain-name "test name"   # run a single test
fvm flutter build apk / ios / macos / web   # platform builds
```

There is no CI for the app, and `test/` covers only the home screen, starting the presenter from other screens, Bible references and files, celebrations, background presets, the Songs side bar and search, Tanglish spellings, the `present.local` name and the shared bottom sheets — verify other changes by running the app rather than relying on `flutter test`.

## Architecture

### Global singleton services, not DI

`lib/main.dart` constructs a handful of app-lifetime singleton services at the top level (`globalPresenterConfig`, `globalBackgroundService`, `globalImageService`, `globalSongSyncController`, `globalServerService`) and wires them into a `MultiProvider`. Screens read them via `context.watch/read<T>()` (provider package) or by receiving them directly as constructor args from `HomeScreen`. There is no separate DI container — new cross-cutting state should follow this same global-singleton-plus-ChangeNotifier pattern rather than introducing a new state-management approach.

### Broadcast/presenter system (the core feature)

- `ServerService` (`lib/services/server_service.dart`) runs a `shelf`-based HTTP server on port 8901 with a `/api/ws` WebSocket endpoint. Any number of display clients can connect. It also serves `GET /` (the display page), `/api/background`, and `/api/image/<path>` (arbitrary local file paths read off disk and streamed to displays).
- Controller screens call `serverService.sendMessage(content, messageType, metadata)` to broadcast. `messageType` is one of `'text'`, `'image'`, `'bible'`, or `'celebration'`; `metadata` carries type-specific fields (e.g. `imagePath`, `book`).
- Every broadcast payload has the same shape — `config` (presenter colors/font/size), `background`, `imageConfig`, `type`, `content`, `metadata`, `overlay`, `burst` — so the display client is fully stateless and just re-renders whatever it receives, including on initial connect. `ServerService` caches the last-sent values and replays them to any client that connects or reconnects mid-service.
- `overlay` is the canvas layer and is tracked *separately* from `type`/`content`: drawing over a verse must not clobber the verse underneath. `sendOverlay()` deliberately skips `notifyListeners()` and logging because it fires at ~30Hz while a stroke is in progress.
- `burst` (`{id, kind}`, usually null) fires a one-off effect such as confetti over whatever is showing. `sendBurst()` sends it once and never caches it, so a display that reconnects doesn't replay it; displays ignore an `id` they have already fired.
- `assets/presenter/web/index.html` is the reference display client: a static HTML/JS page served at `/` by the same shelf server and also usable standalone in any browser pointed at the controller's LAN IP. When changing the WebSocket message contract, update both `ServerService` (producer) and `index.html` (consumer) together — plus `lib/views/features/presenter/screens/presenter_screen.dart` and `present_image_screen.dart`, the in-app Flutter equivalents of the same renderer.
- The display page must work on a network without internet: its scripts, scenes and slide font (Baloo Thambi 2, OFL, also the app's preview font) sit beside `index.html` and are served by `ServerService`. A new file there needs a route and a `pubspec.yaml` entry. Only `?mode=cast` loads anything from outside (the Cast SDK).
- The server binds `anyIPv4`, so it is reachable on every interface — but most of those addresses are useless to the congregation's display. `_ipScore`/`_rankIps` rank interfaces so a real LAN adapter on a private range sorts first, and VPN tunnels, Tailscale's CGNAT range, VM bridges, AirDrop, and cellular sort last. The phone's own hotspot sorts first, though its adapter is named like a virtual one (`isOwnHotspot()`). Nothing is dropped; the UI surfaces the top pick and hides the rest. Fixing "the URL doesn't work" bugs usually means adjusting these prefix lists, not the server itself.
- Every screen that presents can also start the server, always through `startPresenter()` (`lib/views/widgets/start_presenter.dart`), which says where to open the display. Songs and the Bible have a Start button in `BroadcastControlBar`, because a tap there may only be reading; Images, Canvas, Celebrations and Show on the home screen start it by themselves.
- `WakelockPlus` is enabled while the server runs so the controlling device's screen doesn't sleep mid-service.

### The fixed name (`present.local`)

`LocalNameService` (`lib/services/local_name_service.dart`) makes `http://present.local:8901` lead to this device while the server runs, because a phone's hotspot gets a new IP all the time. It listens to `ServerService`, which knows nothing about it, and checks the addresses every 10 seconds, so a hotspot switched on later or a new IP keeps the name.

- It is only an extra. Some displays can't open `.local` names, so the IP address must stay on screen, and nothing may wait for the name.
- iOS and macOS publish it through the system (`apple_name_publisher.dart`, `dns_sd.h` over `dart:ffi`), because multicast from the app itself needs an entitlement from Apple. The web build gets a stub, as it has no `dart:ffi`.
- Android, Windows and Linux answer for themselves (`mdns_responder.dart`, messages in `lib/utils/mdns_message.dart`). Android also needs `MulticastLockController.kt`, or it drops the questions. A question about IPv6 must be answered too, or browsers wait several seconds.
- A second presenter on the same network becomes `present-2.local`, so a display never shows the wrong one.
- `present` is only the default. `changeDisplayName()` (Settings, and the pencil on Presenter) saves another name in SharedPreferences and switches to it at once; `cleanName()` makes anything typed fit for an address.

### Other display outputs (all reuse `index.html`)

- **Second screen (HDMI / USB-C / AirPlay):** native code puts the display page full-screen on an attached screen instead of mirroring the controller — `ios/Runner/ExternalDisplay.swift` (external-display scene roles in `Info.plist`) and `android/.../ExternalDisplayController.kt` (an Android `Presentation`). Each loads `http://127.0.0.1:8901/`, shows a waiting page until the server is up, and `ExternalDisplayService` starts the server when a screen connects.
- **Google Cast (Chromecast / Google TV):** `CastService` (`lib/services/cast_service.dart`, `flutter_chrome_cast`, Android/iOS only). The receiver is `index.html?mode=cast`, hosted on GitHub Pages by `.github/workflows/cast-receiver.yml`. That HTTPS page may not open the controller's plain-HTTP WebSocket or `/api/image` URLs, so `CastService` subscribes to `ServerService.addPayloadListener` and relays each payload over the Cast namespace instead: `state` (the normal payload, image paths swapped for asset ids), `asset` (images downscaled to 1920px, base64, sent once per session), and `part` (any message over the ~64KB Cast limit, split). The receiver sends `ready` when it (re)loads, which makes the sender resend everything. Settings live in `lib/config/cast_config.dart`; the Cast button stays hidden until `kCastReceiverAppId` is set. The message contract therefore has *two* transports — keep `renderPayload()` in `index.html` transport-agnostic.
- **iOS Cast SDK pin:** `flutter_chrome_cast` 1.5.x declares iOS 15, but SwiftPM resolves `SRGSSR/google-cast-sdk` to the newest release, and 4.8.6+ requires iOS 16. `Package.resolved` (both copies under `ios/`) pins 4.8.4, the last iOS 15 release — don't let Xcode "update to latest" there unless the iOS minimum is raised to 16.

### Home screen

`lib/views/features/home_screen.dart`, with its widgets in `lib/views/features/home/widgets/`: a search box, then the tools and the recent songs and verses (side by side from 600px wide), with `LiveBar` along the bottom: a small picture and the name of what displays show, and one button that is Start, Clear or, once nothing is showing, Stop. Tapping the rest of it opens Presenter, which has the addresses.

- `LiveSlideView` is a small Flutter copy of `renderPayload()` in `index.html`; change both together. Celebrations come from `CelebrationService.liveSlide`, the slide as it was presented rather than as it has been edited since.
- `QuickSearchService` backs the search box. `parseBibleReference()` and `matchBibleBooks()` (`lib/utils/bible_reference.dart`) read "John 3:16" or "யோவான் 3" in either language; songs match on title, Tanglish title or lyrics. A verse has a Show button, but a song only opens, because it has to be stepped through.
- `QuickSearchService.recentItems()` merges `bible_verse_history` and `song_history` by time. `ViewSongScreen` saves each song it opens, so a new way to open a synced song must pass its `remoteId`.
- Android closes the app when Back is pressed here, and the server goes with it, so while presenting `_onBack()` asks first. The phone's Home button leaves everything running.
- `sqflite` has no Windows or Linux support, so there is no database on those. `QuickSearchService` treats that as "nothing found", so Bible search and presenting still work.
- `ServerService` notifies when a display connects as well as when one leaves, which the "Live on 2 screens" label relies on.

### Celebrations and background presets

`CelebrationService` (`lib/services/celebration_service.dart`) holds one editable slide per occasion (birthday, Christmas, …), saved in SharedPreferences. Editing never touches displays; `present()` sends the slide (starting the server if needed) and `stop()` restores whatever it covered.

- "My slides" are copies saved under a name (`saveAs()`). Edits to them are kept as they are made, so the editor shows Save only for an occasion and then moves on to the copy. Each is a `CelebrationOccasion` with its own id, so presenting and editing work the same for both.
- `lib/models/background_preset.dart` lists the ready-made backgrounds: **scenes** (SVGs in `assets/presenter/web/scenes/`, 1280×720, drawn by both the web page and `flutter_svg`) and **colours** (gradients). `BackgroundService.setPreset()` puts one behind songs and verses; celebration slides carry their own in `metadata.background`. Colours the user saves are `BackgroundPreset.custom()`, listed by `BackgroundService.customPresets` and offered in both places; the id holds the colour (`custom-1e3a8a`), so no lookup is needed. To add a scene, add the SVG (`[a-z]+.svg`, no outside links) and an entry in `kScenePresets`.
- Presets carry their own text area, text colours and effect palette. `CelebrationSlide.toMetadata()` resolves all of it, so the display page needs no copy of the presets.
- Effects are drawn twice: `assets/presenter/web/celebration.js` for displays and `lib/views/features/celebrations/utils/effect_system.dart` for the in-app preview. Change both together. The JS avoids recent syntax because it also runs in old Android WebViews and on Chromecast.
- `metadata.playId` changes on every `present()`; displays play the text entrance once per id, not on each re-broadcast.
- Ready-made slide words follow the Bible language; once the user types, `updateText()` writes the same words for every language, so there is no language switch on these screens.
- Names start empty for birthdays, anniversaries and baptisms on purpose, so a sample name can't reach the congregation.

### Canvas overlay

`CanvasOverlayService` (`lib/services/canvas_overlay_service.dart`) backs a drawable annotation layer over the live slide — freehand strokes plus placed/resizable images, with a shared undo/redo timeline.

- **All coordinates are normalised 0–1**, never pixels, so the controller and every display render identically at any resolution. The controller letterboxes its drawing area to `kCanvasAspectRatio` (`letterbox()`) so normalised coordinates never stretch.
- Erasing removes whole strokes from a list rather than compositing pixels — strokes stay the single source of truth, so an erase survives a resize repaint and undoes as one step.
- Strokes are decimated while drawing (`_minPointDistance`) and simplified with Ramer–Douglas–Peucker on commit, which is what keeps the broadcast payload small enough to stream live.
- The service knows nothing about `ServerService` — the screen owns broadcasting. Keep it that way: it means the overlay works with the server stopped.
- `toPayload()` is the wire format; selection handles are excluded on purpose since they are controller-only chrome the congregation must never see.

### Images

Picked images go through `ImageCompressionService` before being stored or served. Every connected display fetches these over LAN, so the resolution cap (`_maxDimension`) matters far more than encoder quality. Compression is best-effort by design — it returns the *original* file when it would skip, fail, or produce a larger result, so callers can treat the result as "the file to use" without null handling. Never let it block presenting.

### Persistence: SQLite (structured data) + SharedPreferences (settings)

- `DatabaseHelper` (`lib/db/database_helper.dart`) is a singleton wrapping `sqflite`. Schema is managed via `onCreate`/`onUpgrade` with a manually incremented `version` (currently 8) — when changing schema, add an `if (oldVersion < N)` branch in `_upgradeDB` rather than editing existing migration steps, and bump `version`. Existing installs never re-run `onCreate`, so any table added there needs a matching migration branch.
- Tables: `songs`, `song_lists`, `list_songs` (many-to-many join), `bible_verse_history`, `song_history`, plus the sync tables below.
- Simple user preferences (presenter colors/fonts, background image path/display type, theme) live in `SharedPreferences` via each respective `ChangeNotifier` service, not in SQLite.

### Song sync (CDN import pipeline)

Tamil Christian song lyrics are pulled from a static CDN (`SongSyncService`, `lib/services/song_sync_service.dart`) rather than a normal REST API:
- A master index (`sync_song_index` table) maps remote song IDs to titles and "buckets" (`bucket = floor(id / 50)`).
- Full lyrics live in per-bucket blobs at `/caches/{sha256(bucketNumber)}.cs.song`, each a gzip+base64-encoded JSON map keyed by `id % 50`.
- `SongSyncController` (`lib/controllers/song_sync_controller.dart`) orchestrates: fetch index → diff against local `sync_song_detail` → compute only the missing buckets → fetch and upsert, exposing progress via `SyncStatus`/`SyncStats` for the UI. Sync is resumable/idempotent — only missing songs are re-fetched, and only the `sync_meta.last_synced_at` timestamp is written on a fully successful run.
- These CDN-synced songs are read-only reference content, separate from user-authored songs in the `songs` table.

### Tanglish search

The CDN has Tamil titles only, so `tanglishSounds()` (`lib/utils/tanglish.dart`) makes a simplified sound spelling for both the title and what the user types: "kanneer", "kannir" and கண்ணீர் all give "kanir". It is only for matching, never for showing.

- `tanglishKey()` of every title is saved in the `tanglish` column of `songs` and `sync_song_detail`: the title as one word, then word by word, then only the consonants. `toMap()` in both models fills it in, so any new way of saving a song must go through it.
- When the letters, the rules or the layout of the key change, raise `kTanglishVersion`: `DatabaseHelper` then makes all the saved keys again the next time the app opens. No schema change is needed.
- `TitleSearch` (`lib/db/title_search.dart`) writes the SQL for every title search, in Tamil as well as Tanglish. Every word has to be in the title, in any order. If nothing matches, `TitleSearch.close()` compares only the consonants, and the screens call the result "Closest songs".
- **A song must not leave the list while its name is being typed.** A rule that changes the letters before it ("kanne" is "kane", "kannee" is "kani") needs its letter in `_nextLetters`, so the half word matches both. Prefer rules that add a letter to ones that drop it.
- Add the spelling that prompted a rule to `test/tanglish_test.dart`, which also types it letter by letter.
- The screens search on every letter through `LatestOnly` (`lib/utils/latest_only.dart`) rather than waiting for a pause: one search runs at a time, and the next takes the latest text.

### Web song import (scraping, separate from CDN sync)

`WebSearchService` (`lib/services/web_search_service.dart`) is a second, independent import path: it scrapes DuckDuckGo's HTML endpoint, unwraps the `uddg` redirect parameter, then tries an ordered list of CSS selectors against each result page to extract lyrics. Expect this to be brittle — it depends on third-party markup. `searchTitles()` returns immediately for the UI; `fetchLyrics()` pulls a single page on demand. `_cleanLyrics`/`_isValidLyrics` truncate at known site boilerplate and reject junk; when a site starts leaking navigation text into imports, extend those stop-word lists.

### Presenting songs

Song content is free-form text split into slides by `parseSongSections()` (`lib/views/features/songs/utils/song_section_parser.dart`): blank-line-delimited, falling back to per-line splitting when there are no blank lines. `stripEnglishOnlyLinesIfTamil()` drops ASCII-only lines when the content contains Tamil — web-scraped lyrics routinely interleave a transliteration the congregation doesn't want projected. `SectionBroadcastController` handles stepping through those sections and pushing each to `ServerService`.

### Bible content

Each Bible book is a separate bundled asset (`assets/bible/<language>/<BookName>.json`), and each language folder is one entry in `pubspec.yaml`'s `flutter.assets`. `assets/bible/Books.json` lists the books with both names and is shared. `BibleService` lazily unpacks and caches one book on first access rather than loading the whole Bible at startup — when adding new translations/books, follow the same per-book-file convention and remember to register a new folder in `pubspec.yaml`.

The books are readable JSON in the project but gzip in the app: `pubspec.yaml` lists `tool/pack_asset` as their asset transformer, which Flutter runs on each file while it builds. There is nothing to run by hand after changing a book. It adds about 10 seconds to a build, only when an asset has changed. A new language folder needs the same `transformers` entry, as `BibleService` expects gzip.

There are two translations: Tamil (`assets/bible/ta/<BookName>.json`) and English KJV (`assets/bible/en/<BookName>.json`). Both use the same layout and *identical* chapter/verse numbering (checked when the KJV files were generated), so `BibleService.getVerses(..., language:)` only swaps the asset path, and chapter counts always come from the Tamil file. `BibleLanguageService` (`globalBibleLanguage`) holds the quick-switch choice in SharedPreferences; Bible screens listen to it, and switching re-sends a live verse so the projector changes language too.

### Feature module layout

`lib/views/features/<feature>/screens/`, `.../widgets/`, and `.../utils/` group UI by feature (bible, songs, backgrounds, presenter, present-image, canvas). Shared cross-feature widgets live in `lib/views/widgets/`. Services in `lib/services/` are the state/logic layer; screens should stay thin and delegate to services rather than holding business logic directly.

### UI conventions

- Theming is centralised in `main.dart`: Material 3, a `deepPurple` seeded `ColorScheme`, and Poppins via `google_fonts`. In particular `_buildInputDecorationTheme` styles every input — don't set per-field `border`/`filled`/`fillColor` on a `TextField`, or it will drift from the rest of the app.
- Never use `AlertDialog`/`showDialog`: every question or picker is a bottom sheet. Reuse `confirmAction()` (`confirm_sheet.dart`), `showNameSheet()`, `showColorPickerSheet()` and `ListSheet` in `lib/views/widgets/`.
- Icons come from the `hugeicons` package rather than Material icons.
