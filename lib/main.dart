import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'src/controller/launcher_controller.dart';
import 'src/services/download_service.dart';
import 'src/services/game_service.dart';
import 'src/services/launcher_api.dart';
import 'src/services/log_service.dart';
import 'src/services/manifest_service.dart';
import 'src/services/proton_service.dart';
import 'src/services/proxy_service.dart';
import 'src/services/settings_store.dart';
import 'src/services/update_service.dart';
import 'src/services/window_service.dart';
import 'src/ui/launcher_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Don't try to fetch fonts from fonts.google.com at runtime — the launcher
  // may run offline and Windows has solid CJK fallbacks built in. Bundling
  // the font asset later is a strict improvement, but the runtime fetch path
  // produced visible glyph swap on cold start.
  GoogleFonts.config.allowRuntimeFetching = false;

  final logger = await LogService.create();
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    logger.error('flutter', details.exception, details.stack);
  };
  PlatformDispatcher.instance.onError = (error, stackTrace) {
    logger.error('platform', error, stackTrace);
    return true;
  };

  final settings = await SettingsStore.create();
  final proxyService = ProxyService();
  final api = LauncherApi(proxyService);
  final manifestService = ManifestService();
  final gameService = GameService(api: api, manifestService: manifestService);
  final protonService = ProtonService();
  final downloadService = DownloadService(
    api: api,
    manifestService: manifestService,
    logger: logger,
  );
  final updateService = UpdateService();
  await updateService.configure();

  final controller = LauncherController(
    settings: settings,
    proxyService: proxyService,
    api: api,
    gameService: gameService,
    downloadService: downloadService,
    protonService: protonService,
    updateService: updateService,
    logger: logger,
  );

  late final WindowService windowService;
  windowService = WindowService(
    onShow: () => windowService.show(),
    onExit: () async {
      if (controller.task.active) {
        await controller.pauseDownload();
      }
      await windowService.destroy();
    },
  );
  await windowService.initialize();

  runApp(LauncherApp(controller: controller, windowService: windowService));
  await controller.initialize();
}
