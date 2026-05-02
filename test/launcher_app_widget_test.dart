import 'dart:ui';

import 'package:balauncher/src/constants.dart';
import 'package:balauncher/src/controller/launcher_controller.dart';
import 'package:balauncher/src/models/launcher_models.dart';
import 'package:balauncher/src/services/download_service.dart';
import 'package:balauncher/src/services/game_service.dart';
import 'package:balauncher/src/services/launcher_api.dart';
import 'package:balauncher/src/services/manifest_service.dart';
import 'package:balauncher/src/services/proton_service.dart';
import 'package:balauncher/src/services/proxy_service.dart';
import 'package:balauncher/src/services/settings_store.dart';
import 'package:balauncher/src/services/update_service.dart';
import 'package:balauncher/src/services/window_service.dart';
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
      LauncherApp(controller: controller, windowService: _FakeWindowService()),
    );
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();

    expect(find.text('设置'), findsOneWidget);
    expect(find.text('当前游戏版本'), findsOneWidget);
    expect(find.text('关闭行为'), findsOneWidget);
    expect(find.text('代理'), findsOneWidget);
    expect(find.text('游戏启动路径'), findsOneWidget);
    expect(find.text('修复'), findsOneWidget);
    expect(find.text('Proton（Linux）'), findsOneWidget);
    expect(find.textContaining('Proton 仅在 Linux 上可用'), findsOneWidget);
    expect(find.text('关于'), findsOneWidget);
    expect(find.text('更新游戏'), findsOneWidget);
    expect(find.text('完整修复'), findsOneWidget);
  });

  testWidgets('notice dialog ignores outside taps when close is disabled', (
    tester,
  ) async {
    _setLauncherSurface(tester);
    final controller = await _testController()
      ..initializing = false;
    await tester.pumpWidget(
      LauncherApp(controller: controller, windowService: _FakeWindowService()),
    );

    controller.dialogRequest = const LauncherDialogRequest(
      id: 1,
      title: '公告',
      content: '固定公告',
      style: LauncherDialogStyle.notice,
      confirmText: '我已知晓',
      closeable: false,
    );
    controller.notifyListeners();
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('固定公告'), findsOneWidget);

    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();

    expect(find.text('固定公告'), findsOneWidget);
  });

  testWidgets('settings dialog shows linux proton controls', (tester) async {
    _setLauncherSurface(tester);
    final controller =
        await _testController(
            protonService: _FakeProtonService(supported: true),
          )
          ..initializing = false
          ..protonPrefixPath =
              '/home/test/.local/share/balauncher/prefixes/BlueArchive_JP'
          ..umuAvailable = false
          ..view = LauncherView.menu;

    await tester.pumpWidget(
      LauncherApp(controller: controller, windowService: _FakeWindowService()),
    );
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();

    expect(find.text('Proton（Linux）'), findsOneWidget);
    expect(find.text('DWProton'), findsOneWidget);
    expect(find.text('GE-Proton'), findsOneWidget);
    expect(find.text('本地'), findsOneWidget);
    expect(find.textContaining('未检测到 umu-run'), findsOneWidget);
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
      LauncherApp(controller: controller, windowService: _FakeWindowService()),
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
      LauncherApp(controller: controller, windowService: _FakeWindowService()),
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

Future<LauncherController> _testController({
  ProtonService? protonService,
}) async {
  SharedPreferences.setMockInitialValues({});
  final api = _FakeLauncherApi();
  return LauncherController(
    settings: await SettingsStore.create(),
    proxyService: ProxyService(),
    api: api,
    gameService: _FakeGameService(),
    downloadService: _FakeDownloadService(),
    protonService: protonService ?? _FakeProtonService(),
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

class _FakeProtonService extends ProtonService {
  _FakeProtonService({this.supported = false});

  @override
  final bool supported;

  @override
  Future<UmuStatus> detectUmu() async => const UmuStatus(available: false);
}

class _FakeUpdateService extends UpdateService {
  @override
  Future<bool> checkForUpdates() async => false;
}

class _FakeWindowService extends WindowService {
  _FakeWindowService() : super(onShow: () async {}, onExit: () async {});
}
