import 'package:flutter/material.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../constants.dart';

class WindowService with TrayListener {
  WindowService({required this.onShow, required this.onExit});

  final Future<void> Function() onShow;
  final Future<void> Function() onExit;

  Future<void> initialize() async {
    await windowManager.ensureInitialized();
    await windowManager.setPreventClose(true);
    await windowManager.setIcon(trayIconAsset);
    await windowManager.waitUntilReadyToShow(
      const WindowOptions(
        size: Size(mainWindowWidth, mainWindowHeight),
        minimumSize: Size(mainWindowWidth, mainWindowHeight),
        maximumSize: Size(mainWindowWidth, mainWindowHeight),
        center: true,
        title: appTitle,
        titleBarStyle: TitleBarStyle.hidden,
        backgroundColor: Colors.transparent,
      ),
      () async {
        await windowManager.show();
        await windowManager.focus();
      },
    );
    await windowManager.setResizable(false);
    await windowManager.setMaximizable(false);
    trayManager.addListener(this);
    await trayManager.setIcon(trayIconAsset);
    await trayManager.setToolTip('ブルアカ');
    await trayManager.setContextMenu(
      Menu(
        items: [
          MenuItem(label: 'Show Launcher', onClick: (_) => onShow()),
          MenuItem.separator(),
          MenuItem(label: 'Exit Launcher', onClick: (_) => onExit()),
        ],
      ),
    );
  }

  Future<void> show() async {
    await windowManager.show();
    if (await windowManager.isMinimized()) await windowManager.restore();
    await windowManager.focus();
    await windowManager.center();
  }

  Future<void> hide() => windowManager.hide();
  Future<void> minimize() => windowManager.minimize();
  Future<void> destroy() async {
    trayManager.removeListener(this);
    await trayManager.destroy();
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
  }

  @override
  void onTrayIconMouseDown() {
    onShow();
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }
}
