import 'dart:ui';

import 'package:balauncher/src/constants.dart';
import 'package:balauncher/src/controller/launcher_controller.dart';
import 'package:balauncher/src/models/launcher_models.dart';
import 'package:balauncher/src/services/download_service.dart';
import 'package:balauncher/src/services/game_service.dart';
import 'package:balauncher/src/services/launcher_api.dart';
import 'package:balauncher/src/services/manifest_service.dart';
import 'package:balauncher/src/services/proxy_service.dart';
import 'package:balauncher/src/services/settings_store.dart';
import 'package:balauncher/src/services/update_service.dart';
import 'package:balauncher/src/ui/launcher_app.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('settings dialog exposes original grouped controls', (
    tester,
  ) async {
    _setLauncherSurface(tester);
    final controller = await _testController()
      ..initializing = false
      ..gameVersion = '1.0.0'
      ..latestGameVersion = '2.0.0'
      ..gamePath = r'C:\Games\YostarGames\BlueArchive_JP'
      ..aboutEnabled = true
      ..aboutPrivacy = 'https://example.test/privacy'
      ..aboutProtocol = 'https://example.test/agreement'
      ..view = LauncherView.control;

    await tester.pumpWidget(
      LauncherApp(controller: controller, onExit: () async {}),
    );
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Current game version'), findsOneWidget);
    expect(find.text('Close behavior'), findsOneWidget);
    expect(find.text('Proxy'), findsOneWidget);
    expect(find.text('Game launch path'), findsOneWidget);
    expect(find.text('Repair'), findsOneWidget);
    expect(find.text('About'), findsOneWidget);
    expect(find.text('Update Game'), findsOneWidget);
    expect(find.text('Full Repair'), findsOneWidget);
  });

  testWidgets('notice dialog ignores outside taps when close is disabled', (
    tester,
  ) async {
    _setLauncherSurface(tester);
    final controller = await _testController()
      ..initializing = false;
    await tester.pumpWidget(
      LauncherApp(controller: controller, onExit: () async {}),
    );

    controller.dialogRequest = const LauncherDialogRequest(
      id: 1,
      title: 'Announcement',
      content: 'Pinned notice',
      style: LauncherDialogStyle.notice,
      confirmText: 'I acknowledge',
      closeable: false,
    );
    controller.notifyListeners();
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('Pinned notice'), findsOneWidget);

    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();

    expect(find.text('Pinned notice'), findsOneWidget);
  });

  testWidgets('banner navigation appears on hover', (tester) async {
    _setLauncherSurface(tester);
    final controller = await _testController()
      ..initializing = false
      ..banners = const [
        BannerItem(imageUrl: 'https://example.test/one.png'),
        BannerItem(imageUrl: 'https://example.test/two.png'),
      ];

    await tester.pumpWidget(
      LauncherApp(controller: controller, onExit: () async {}),
    );
    await tester.pump();

    expect(find.byIcon(Icons.chevron_left), findsNothing);

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    await gesture.moveTo(tester.getCenter(find.byType(PageView)));
    await tester.pump();

    expect(find.byIcon(Icons.chevron_left), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);

    await gesture.removePointer();
  });

  testWidgets('social QR card appears on hover', (tester) async {
    _setLauncherSurface(tester);
    final controller = await _testController()
      ..initializing = false
      ..socialLinks = const [
        SocialLink(
          channel: 'YouTube',
          url: 'https://example.test/youtube',
          qrUrl: 'https://example.test/qr.png',
        ),
      ];

    await tester.pumpWidget(
      LauncherApp(controller: controller, onExit: () async {}),
    );
    await tester.pump();

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    await gesture.moveTo(
      tester.getCenter(find.byKey(const ValueKey('social-icon-YouTube'))),
    );
    await tester.pump();

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is NetworkImage &&
            (widget.image as NetworkImage).url == 'https://example.test/qr.png',
      ),
      findsOneWidget,
    );

    await gesture.removePointer();
  });
}

void _setLauncherSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1280, 734);
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<LauncherController> _testController() async {
  SharedPreferences.setMockInitialValues({});
  final api = _FakeLauncherApi();
  return LauncherController(
    settings: await SettingsStore.create(),
    proxyService: ProxyService(),
    api: api,
    gameService: _FakeGameService(),
    downloadService: _FakeDownloadService(),
    updateService: _FakeUpdateService(),
  );
}

class _FakeLauncherApi extends LauncherApi {
  _FakeLauncherApi() : _client = Dio(), super(ProxyService());

  final Dio _client;

  @override
  Dio get downloadClient => _client;

  @override
  Future<GameInfo> requestGameInfo() async {
    return const GameInfo(
      latestVersion: '2.0.0',
      latestFilePath: 'game.zip',
      lowestVersion: '1.0.0',
      startExeName: 'BlueArchive',
      startParams: [],
      decompressionSize: '1GB',
    );
  }
}

class _FakeGameService extends GameService {
  _FakeGameService()
    : super(api: _FakeLauncherApi(), manifestService: ManifestService());

  @override
  GameConfig checkGame(String gamePath) {
    return const GameConfig(
      tag: gameTag,
      version: '1.0.0',
      name: 'BlueArchive',
    );
  }
}

class _FakeDownloadService extends DownloadService {
  _FakeDownloadService()
    : super(api: _FakeLauncherApi(), manifestService: ManifestService());
}

class _FakeUpdateService extends UpdateService {
  @override
  Future<bool> checkForUpdates() async => false;
}
