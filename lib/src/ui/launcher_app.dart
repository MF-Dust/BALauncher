import 'dart:io';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../constants.dart';
import '../controller/launcher_controller.dart';
import '../services/window_service.dart';
import 'banner_carousel.dart';
import 'bottom_views.dart';
import 'common_widgets.dart';
import 'launcher_dialog.dart';
import 'launcher_theme.dart';
import 'news_panel.dart';
import 'settings_dialog.dart';
import 'social_panel.dart';

class LauncherApp extends StatelessWidget {
  const LauncherApp({
    super.key,
    required this.controller,
    required this.windowService,
  });

  final LauncherController controller;
  final WindowService windowService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: appTitle,
      theme: LauncherTheme.themeData,
      home: _LauncherShell(
        controller: controller,
        windowService: windowService,
      ),
    );
  }
}

class _LauncherShell extends StatefulWidget {
  const _LauncherShell({required this.controller, required this.windowService});

  final LauncherController controller;
  final WindowService windowService;

  @override
  State<_LauncherShell> createState() => _LauncherShellState();
}

class _LauncherShellState extends State<_LauncherShell> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChange);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChange);
    super.dispose();
  }

  void _onControllerChange() {
    if (widget.controller.dialogRequest != null) {
      final req = widget.controller.dialogRequest!;
      widget.controller.dialogRequest = null;
      showLauncherDialog(context, req).then((action) {
        widget.controller.handleDialogAction(action);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: AnimatedBuilder(
          animation: widget.controller,
          builder: (context, _) {
            return Stack(
              children: [
                _Background(controller: widget.controller),
                if (widget.controller.initializing)
                  const _LoadingView()
                else
                  Column(
                    children: [
                      _Header(
                        controller: widget.controller,
                        windowService: widget.windowService,
                      ),
                      Expanded(
                        child: _Content(controller: widget.controller),
                      ),
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Background extends StatelessWidget {
  const _Background({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    final bytes = controller.backgroundImageBytes;
    final fallbackAsset = controller.reduceEffects ? fallbackUpdateBackgroundAsset : backgroundAsset;
    return Positioned.fill(
      child: bytes != null && bytes.isNotEmpty
          ? Image.memory(
              bytes,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (context, error, stackTrace) => Image.asset(fallbackAsset, fit: BoxFit.cover),
            )
          : Image.asset(fallbackAsset, fit: BoxFit.cover),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.controller, required this.windowService});

  final LauncherController controller;
  final WindowService windowService;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) {
        // Hidden title bar — let the user drag the window from the header strip.
        windowManager.startDragging();
      },
      child: Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0xb3000000),
              const Color(0x66000000),
              Colors.transparent,
            ],
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const SizedBox.shrink(),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                HeaderButton(
                  icon: Icons.settings,
                  onPressed: () => showSettingsDialog(context, controller),
                ),
                const SizedBox(width: 24),
                HeaderButton(
                  icon: Icons.remove,
                  onPressed: windowService.minimize,
                ),
                const SizedBox(width: 24),
                HeaderButton(
                  icon: Icons.close,
                  isClose: true,
                  onPressed: () {
                    if (controller.closeChoice == 'exit') {
                      windowService.destroy();
                      exit(0);
                    } else {
                      windowService.hide();
                    }
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BannerCarousel(controller: controller),
                if (controller.newsCategories.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  NewsPanel(controller: controller),
                ]
              ],
            ),
          ),
        ),
        Positioned(
          right: 24,
          top: 0,
          child: SocialPanel(controller: controller),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: BottomViews(controller: controller),
        ),
      ],
    );
  }
}

class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Container(
        color: LauncherTheme.bgSurface,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [

              const SizedBox(
                width: 32,
                height: 32,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: LauncherTheme.primary,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                '正在加载资源...',
                style: TextStyle(
                  color: LauncherTheme.textSecondary,
                  fontSize: 14,
                ),
              )
            ],
          ),
        ),
      ),
    );
  }
}
