import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'src/controller/launcher_controller.dart';
import 'src/services/download_service.dart';
import 'src/services/game_service.dart';
import 'src/services/launcher_api.dart';
import 'src/services/manifest_service.dart';
import 'src/services/proxy_service.dart';
import 'src/services/settings_store.dart';
import 'src/services/update_service.dart';
import 'src/services/window_service.dart';
import 'src/ui/launcher_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final settings = await SettingsStore.create();
  final proxyService = ProxyService();
  final api = LauncherApi(proxyService);
  final manifestService = ManifestService();
  final gameService = GameService(api: api, manifestService: manifestService);
  final downloadService = DownloadService(
    api: api,
    manifestService: manifestService,
  );
  final updateService = UpdateService();
  await updateService.configure();

  final controller = LauncherController(
    settings: settings,
    proxyService: proxyService,
    api: api,
    gameService: gameService,
    downloadService: downloadService,
    updateService: updateService,
  );

  late final WindowService windowService;
  windowService = WindowService(
    onShow: () => windowService.show(),
    onExit: () => windowManager.close(),
  );
  await windowService.initialize();

  runApp(LauncherApp(controller: controller));
  await controller.initialize();
}
