# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

BALauncher is a Flutter desktop launcher for **Blue Archive JP** (Yostar). It is a migration of an older Electron launcher (kept under `.legacy_electron/` as reference, ignored by Git) to Flutter, targeting Windows primarily and Linux (via Proton) secondarily.

- Dart SDK: `^3.11.4`
- App version is tracked in `pubspec.yaml` under `version:` and surfaced through `package_info_plus`.
- The fixed window size is `1280 x 734` (`mainWindowWidth` / `mainWindowHeight` in `lib/src/constants.dart`); `WindowService` enforces this and disables resize/maximize.

## Common Commands

Setup and development (PowerShell on Windows; bash on Linux):

```bash
flutter pub get          # install Dart/Flutter dependencies
flutter analyze          # static analysis (uses package:flutter_lints)
flutter test             # run the full test suite under test/
flutter test test/launcher_controller_test.dart   # run a single test file
flutter test --plain-name 'startGame queues required update dialog'   # run a single named test
flutter build windows    # build the Windows desktop app
flutter build linux      # build the Linux desktop app (Proton-aware)
```

There is no separate lint command — `flutter analyze` reads `analysis_options.yaml` (which includes `package:flutter_lints/flutter.yaml`).

## High-Level Architecture

The runtime composes a single `LauncherController` from independent services in `lib/main.dart`. All state lives on the controller; the UI is a `ChangeNotifier`-driven `MaterialApp` that re-renders via `AnimatedBuilder`.

```
main()
  └─ LogService → SettingsStore → ProxyService → LauncherApi
                                             ├─ ManifestService
                                             ├─ GameService (uses HostPlatform, ProcessService)
                                             ├─ ProtonService (Linux-only)
                                             ├─ DownloadService (uses LauncherApi + ManifestService)
                                             └─ UpdateService (auto_updater feed)
       └─ LauncherController ────────────┐
       └─ WindowService (window_manager + tray_manager)
                                          ▼
                                     LauncherApp (UI)
```

### Layering (`lib/src/`)

- `constants.dart` — game tag, paths, asset names, API base URL, **`launcherAuthSalt`**, CDN host pair (`originalCdnHost` → `replacementCdnHost`), window dimensions.
- `models/launcher_models.dart` — all enums (`LauncherView`, `DownloadState`, `ProgressStage`, `LauncherErrorKind`, `ProtonProvider`, …) and DTOs (`GameInfo`, `ClientInfo`, `BannerItem`, `ProtonRelease`/`ProtonInstall`, `DownloadTask`, `LauncherDialogRequest`, etc.). UI and services share these.
- `services/`
  - `launcher_api.dart` — Dio client to `https://api-launcher-jp.yo-star.com`. Adds an MD5-based `Authorization` header built from `launcherAuthorization()` (`utils/hash_utils.dart`) using `launcherAuthSalt` + the request body + the app version. Routes all sockets through `ProxyService.findProxy`. `setCdnSource` toggles whether CDN URLs from the server are rewritten via `_replaceCdn` (original → localized host).
  - `proxy_service.dart` — Reads Windows registry (`reg query …\Internet Settings`) on a 5s timer when in `system` mode; falls back to env vars (`HTTPS_PROXY`/`HTTP_PROXY`/`NO_PROXY`) on Linux. Returns `PROXY host:port` / `DIRECT` strings for `HttpClient.findProxy`.
  - `manifest_service.dart` — Reads/writes the local `manifest.json`, computes diffs (`needDownload` / `needDelete`), and runs CRC64 hash checks against `ManifestFile` entries.
  - `download_service.dart` — Streams game files (Dio, up to `maxConcurrentDownloads = 10`), pause/resume via a set of `CancelToken`s plus a `_stopped` flag. Failures throw `DownloadAborted` (user pause) or `DownloadFailure(LauncherErrorKind, …)` so the controller can surface specific error dialogs.
  - `game_service.dart` — Default install path resolution (`<exe_dir>/../YostarGames/BlueArchive_JP` on Windows; `~/Games/YostarGames/BlueArchive_JP` on Linux), directory chooser, `checkGame` (validates `game-launcher-config.json` matches `gameTag`), `startGame` (Windows: `Process.start` the `.exe`; Linux: launch through Proton).
  - `proton_service.dart` — **Linux-only** (`supported => Platform.isLinux`). Lists/downloads Proton releases from two providers (`dwproton`, `proton-ge-custom`), verifies SHA-512 against the published checksum, extracts via the system `tar` (`process_service.dart`), writes a `.balauncher-proton.json` marker per install, detects `umu-run` via `which`, and constructs `ProtonLaunchConfig` for `GameService`.
  - `settings_store.dart` — Thin wrapper over `shared_preferences`. Persists download path, paused `DownloadTask`, proxy/CDN/effects/close-choice settings, Proton selection/local-path/prefix-path, and a base64 background-image cache keyed by CRC.
  - `window_service.dart` — Bootstraps `windowManager` (hidden title bar, fixed size, `setPreventClose(true)`) and `trayManager` (icon, "Show Launcher" / "Exit Launcher" menu).
  - `update_service.dart` — `auto_updater` feed URL config; `configured` guards `checkForUpdates`. The feed URL is **not set in source** — `UpdateService.configure()` is called with no arg in `main.dart`, so launcher self-update is disabled by default.
  - `host_platform.dart`, `process_service.dart`, `log_service.dart` — Thin seams (mocked in tests). `LogService` writes to `<appSupport>/logs/running.log` and never throws.
- `controller/launcher_controller.dart` — The single source of truth for UI state. Coordinates initialization (parallel `Future.wait` over free-space, Proton state, client info, game info, banner/news/media), download lifecycle (start/pause/resume + persisted `DownloadTask` recovery via `_sameTaskAsLatest`), game launch, Proton install/select/remove, dialog queueing (`_queueDialog`, `_queueError`, `_queueNeedUpdate`), and settings mutators. **All UI state changes go through `notifyListeners()` here.**
- `ui/` — `launcher_app.dart` is the shell (`_Background`, `_Header`, `_Content`, `_LoadingView`). `bottom_views.dart` switches between `menu` / `download` / `progress` / `control` views based on `controller.view`. Dialogs route through `launcher_dialog.dart` and are triggered when the controller sets `dialogRequest`; the shell consumes and clears it in `_onControllerChange`.
- `utils/` — `crc64.dart` (CRC64-ECMA, used by manifest hash checks), `hash_utils.dart` (MD5 helpers and the `launcherAuthorization` signer), `version_utils.dart` (`versionCompare` for dotted versions), `path_utils.dart` (`ensureGameInstallPath` appends `YostarGames/BlueArchive_JP` when missing), `formatters.dart` (`bytesToSize`, `secondsToReadable`).

### Key invariants & conventions

- **Auth signing**: every non-download request to `launcherApiBaseUrl` is signed with `md5(headJson + body + launcherAuthSalt)` where `head = {game_tag: 'BlueArchive_JP', time: <unix>, version: <appVersion>}`. The Dio interceptor in `LauncherApi` skips this only when `options.extra['download'] == true`.
- **CDN swap**: server-supplied URLs to `originalCdnHost` are rewritten to `replacementCdnHost` only when `cdnSource == CdnSource.localized` (the default). `setCdnSource` toggles this and persists via `SettingsStore`.
- **Game install path**: the launcher always normalizes user-selected directories so they end with `YostarGames/BlueArchive_JP` (`ensureGameInstallPath`). When validating, `GameService.resolveGameDirectory` accepts the parent (`YostarGames`) or the leaf (`BlueArchive_JP`).
- **Download recovery**: `LauncherController.initialize` resumes a saved `DownloadTask` only if its `version`/`basis` match the latest from `requestGameInfo` (`_sameTaskAsLatest`); otherwise the saved task is cleared. Pausing always persists state; resuming reads from `SettingsStore`.
- **Errors → dialogs**: services raise typed exceptions (`DownloadFailure`, `ProtonFailure`) carrying a `LauncherErrorKind`. The controller's `_queueError` maps each kind to a Chinese-language dialog with the right confirm/cancel actions (e.g. `retryDownload`, `updateGame`, `quickRepair`, `exitLauncher`). UI strings are Chinese — preserve them when editing.
- **Proton flow (Linux)**: `protonSupported` gates everything; UI always shows the Proton tab but disables it elsewhere. Install verifies SHA-512, extracts via system `tar` (so `tar` must be on PATH), prefers `umu-run` when detected, and falls back to invoking the Proton binary directly.
- **Logging discipline**: `LogService._write` swallows its own errors. Service catch-blocks log via `_logger?.error(...)` and then translate failures into `_queueError(...)`.

### Tests

Tests live in `test/` and use `flutter_test`. Patterns:

- `core_utils_test.dart` covers pure utilities (`versionCompare`, `bytesToSize`, CRC64, hash helpers).
- `launcher_models_test.dart` covers JSON parsers in `models/launcher_models.dart`.
- `download_service_test.dart`, `game_service_proton_test.dart`, `proton_service_test.dart` use temp directories plus `HostPlatform`/`ProcessService` fakes to exercise file I/O without real network or processes.
- `launcher_controller_test.dart` builds a `_ControllerFixture` with stub services (notably `_FakeLauncherApi` and `_FakeGameService`) to assert dialog/state transitions; mirror this fixture pattern when testing controller behavior.
- `launcher_app_widget_test.dart` uses `tester.pumpWidget(LauncherApp(...))` with a fake `WindowService`; call `_setLauncherSurface(tester)` so window-size assumptions hold.

`SharedPreferences.setMockInitialValues({})` is used to back `SettingsStore` in tests — call it before constructing the store.

## Linux-Specific Notes

- Game launching can use Proton from the settings dialog. `umu-run` is preferred when present on PATH; otherwise the launcher invokes the selected Proton binary directly.
- Proton archives are extracted via the system `tar` command — make sure it is available on the target system.

## Migration Reference

The old Electron app under `.legacy_electron/` is a read-only reference for the JP launcher's behavior (API shape, asset names, dialog copy). It is `.gitignore`d and must not be committed back. Do not edit code there expecting it to ship.
