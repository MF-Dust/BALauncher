import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../constants.dart';
import '../controller/launcher_controller.dart';
import '../models/launcher_models.dart';

class LauncherApp extends StatelessWidget {
  const LauncherApp({super.key, required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: appTitle,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xff2f87d8),
          primary: const Color(0xff2379c8),
          secondary: const Color(0xffffc857),
          surface: const Color(0xfff7f9fc),
        ),
        fontFamily: 'Segoe UI',
      ),
      home: _LauncherShell(controller: controller),
    );
  }
}

class _LauncherShell extends StatefulWidget {
  const _LauncherShell({required this.controller});

  final LauncherController controller;

  @override
  State<_LauncherShell> createState() => _LauncherShellState();
}

class _LauncherShellState extends State<_LauncherShell> with WindowListener {
  LauncherController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    controller.addListener(_showStatusMessage);
  }

  @override
  void dispose() {
    controller.removeListener(_showStatusMessage);
    windowManager.removeListener(this);
    super.dispose();
  }

  void _showStatusMessage() {
    final message = controller.statusMessage;
    if (!mounted || message.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || controller.statusMessage.isEmpty) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(controller.statusMessage)));
      controller.clearStatusMessage();
    });
  }

  @override
  Future<void> onWindowClose() async {
    if (controller.busy) {
      final close = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Close launcher?'),
          content: const Text('The current operation will pause.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Close'),
            ),
          ],
        ),
      );
      if (close != true) return;
      await controller.pauseDownload();
    }
    if (controller.closeChoice == 'exit') {
      await windowManager.destroy();
    } else {
      await windowManager.hide();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: Colors.transparent,
          body: SizedBox.expand(
            child: Stack(
              children: [
                Positioned.fill(child: _Background(controller: controller)),
                Positioned.fill(
                  child: Column(
                    children: [
                      _Header(controller: controller),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(34, 10, 34, 28),
                          child: controller.initializing
                              ? const _LoadingView()
                              : _Content(controller: controller),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Background extends StatelessWidget {
  const _Background({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.backgroundImage.startsWith('data:')) {
      return Image.memory(
        UriData.parse(controller.backgroundImage).contentAsBytes(),
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) =>
            Image.asset(backgroundAsset, fit: BoxFit.cover),
      );
    }
    return Image.asset(backgroundAsset, fit: BoxFit.cover);
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) => windowManager.startDragging(),
      child: SizedBox(
        height: 58,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            children: [
              const Text(
                'ブルアカ',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  shadows: [Shadow(color: Colors.black45, blurRadius: 6)],
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Settings',
                color: Colors.white,
                onPressed: () => _showSettings(context, controller),
                icon: const Icon(Icons.settings),
              ),
              IconButton(
                tooltip: 'Minimize',
                color: Colors.white,
                onPressed: windowManager.minimize,
                icon: const Icon(Icons.remove),
              ),
              IconButton(
                tooltip: 'Close',
                color: Colors.white,
                onPressed: windowManager.close,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showSettings(
    BuildContext context,
    LauncherController controller,
  ) {
    return showDialog<void>(
      context: context,
      builder: (_) => _SettingsDialog(controller: controller),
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
        Align(
          alignment: Alignment.topLeft,
          child: _NewsPanel(controller: controller),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: _SocialPanel(controller: controller),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: switch (controller.view) {
            LauncherView.menu => _MenuView(controller: controller),
            LauncherView.download => _DownloadView(controller: controller),
            LauncherView.progress => _ProgressView(controller: controller),
            LauncherView.control => _ControlView(controller: controller),
          },
        ),
      ],
    );
  }
}

class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: SizedBox(
        width: 56,
        height: 56,
        child: CircularProgressIndicator(color: Colors.white),
      ),
    );
  }
}

class _MenuView extends StatelessWidget {
  const _MenuView({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      width: 1060,
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Need ${controller.gameSize}    Available ${controller.freeSpace}',
                  style: const TextStyle(
                    color: Color(0xff53637a),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 14),
                InkWell(
                  onTap: () => controller.chooseInstallPath(),
                  child: Container(
                    height: 58,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    decoration: BoxDecoration(
                      color: const Color(0xffedf3fb),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xffc8d7ea)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.folder, color: Color(0xff2379c8)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            controller.gamePath,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                        const Text('Change'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: controller.selectInstalledGame,
                  icon: const Icon(Icons.search),
                  label: const Text('Select installed game'),
                ),
              ],
            ),
          ),
          const SizedBox(width: 28),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              fixedSize: const Size(210, 56),
              backgroundColor: const Color(0xffffc857),
              foregroundColor: const Color(0xff463200),
            ),
            onPressed: () => controller.startDownload(repair: false),
            icon: const Icon(Icons.download),
            label: const Text('Install'),
          ),
        ],
      ),
    );
  }
}

class _ControlView extends StatefulWidget {
  const _ControlView({required this.controller});

  final LauncherController controller;

  @override
  State<_ControlView> createState() => _ControlViewState();
}

class _ControlViewState extends State<_ControlView> {
  var _siteHover = false;
  var _startHover = false;

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return SizedBox(
      width: 330,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text('Version ${controller.gameVersion}'),
          ),
          const SizedBox(height: 14),
          _ImageButton(
            asset: _siteHover ? siteButtonHoverAsset : siteButtonAsset,
            onHover: (value) => setState(() => _siteHover = value),
            onTap: controller.openOfficialWebsite,
          ),
          const SizedBox(height: 12),
          _ImageButton(
            asset: _startHover ? startButtonHoverAsset : startButtonAsset,
            onHover: (value) => setState(() => _startHover = value),
            onTap: controller.startGame,
          ),
        ],
      ),
    );
  }
}

class _DownloadView extends StatelessWidget {
  const _DownloadView({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    final progress = controller.downloadProgress;
    return _Panel(
      width: 900,
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Downloading game resources ${progress.progress}% (${progress.downloadedSize}/${progress.totalSize})',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                LinearProgressIndicator(value: progress.progress / 100),
                const SizedBox(height: 10),
                Text(
                  'Speed ${progress.speed}    Remaining ${progress.remaining}    Version ${controller.gameVersion}',
                ),
              ],
            ),
          ),
          const SizedBox(width: 24),
          IconButton.filled(
            tooltip: controller.task.state == DownloadState.paused
                ? 'Resume'
                : 'Pause',
            onPressed: controller.task.state == DownloadState.paused
                ? controller.resumeDownload
                : controller.pauseDownload,
            icon: Icon(
              controller.task.state == DownloadState.paused
                  ? Icons.play_arrow
                  : Icons.pause,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressView extends StatelessWidget {
  const _ProgressView({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    final progress = controller.installProgress;
    return _Panel(
      width: 900,
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_stageLabel(progress.stage)} ${progress.progress < 0 ? '' : '(${progress.progress.toStringAsFixed(1)}%)'}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                LinearProgressIndicator(
                  value: progress.progress < 0
                      ? null
                      : progress.progress.clamp(0, 100) / 100,
                ),
                const SizedBox(height: 10),
                Text('Version ${controller.gameVersion}'),
              ],
            ),
          ),
          const SizedBox(width: 24),
          const SizedBox(
            width: 34,
            height: 34,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
        ],
      ),
    );
  }

  String _stageLabel(ProgressStage stage) {
    return switch (stage) {
      ProgressStage.updateTips => 'Preparing update',
      ProgressStage.updateCheck => 'Checking resources',
      ProgressStage.repairCheck => 'Repair checking',
      ProgressStage.repairConfirm => 'Repair ready',
      ProgressStage.checkGame => 'Verifying files',
      ProgressStage.installGame => 'Installing',
      ProgressStage.done => 'Done',
      ProgressStage.error => 'Error',
      ProgressStage.idle => 'Working',
    };
  }
}

class _NewsPanel extends StatelessWidget {
  const _NewsPanel({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 360,
      child: FutureBuilder<Map<String, dynamic>>(
        future: controller.fetchBannerAndNews(),
        builder: (context, snapshot) {
          final news = _extractNews(snapshot.data);
          if (news.isEmpty) return const SizedBox.shrink();
          return _Panel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'News',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                for (final item in news.take(4))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Text(
                      item,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  List<String> _extractNews(Map<String, dynamic>? data) {
    if (data == null) return const [];
    final newsList = data['news_list'];
    if (newsList is Map && newsList['data'] is Map) {
      final groups = (newsList['data'] as Map)['news'];
      if (groups is List) {
        return groups
            .expand(
              (group) => (group is Map
                  ? group['rows'] as List<dynamic>? ?? const []
                  : const []),
            )
            .whereType<Map>()
            .map((item) => item['title']?.toString() ?? '')
            .where((title) => title.isNotEmpty)
            .toList();
      }
    }
    final notices = data['notice_list'];
    if (notices is List) {
      return notices
          .expand(
            (group) => group is Map
                ? group['notice_detail_list'] as List<dynamic>? ?? const []
                : const [],
          )
          .whereType<Map>()
          .map((item) => item['notice_title']?.toString() ?? '')
          .where((title) => title.isNotEmpty)
          .toList();
    }
    return const [];
  }
}

class _SocialPanel extends StatelessWidget {
  const _SocialPanel({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 52,
      child: FutureBuilder<Map<String, dynamic>>(
        future: controller.fetchMedia(),
        builder: (context, snapshot) {
          final list = snapshot.data?['social_media_resource_list'];
          if (list is! List || list.isEmpty) return const SizedBox.shrink();
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in list.take(5).whereType<Map>())
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: IconButton.filledTonal(
                    tooltip: item['social_media_channel']?.toString(),
                    onPressed: () {
                      final url = item['jump_url']?.toString();
                      if (url != null && url.isNotEmpty) {
                        controller.openExternalUrl(url);
                      }
                    },
                    icon: const Icon(Icons.public, size: 20),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SettingsDialog extends StatelessWidget {
  const _SettingsDialog({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    var closeChoice = controller.closeChoice;
    var proxy = controller.proxyMode;
    return StatefulBuilder(
      builder: (context, setState) {
        return AlertDialog(
          title: const Text('Settings'),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Current launcher version: ${controller.clientVersion}'),
                const SizedBox(height: 16),
                const Text('Proxy'),
                SegmentedButton<ProxyMode>(
                  segments: const [
                    ButtonSegment(
                      value: ProxyMode.direct,
                      label: Text('Direct'),
                    ),
                    ButtonSegment(
                      value: ProxyMode.system,
                      label: Text('System'),
                    ),
                  ],
                  selected: {proxy},
                  onSelectionChanged: (value) {
                    proxy = value.single;
                    setState(() {});
                    controller.setProxyMode(proxy);
                  },
                ),
                const SizedBox(height: 16),
                const Text('Close'),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'minimize', label: Text('Minimize')),
                    ButtonSegment(value: 'exit', label: Text('Exit')),
                  ],
                  selected: {closeChoice},
                  onSelectionChanged: (value) {
                    closeChoice = value.single;
                    setState(() {});
                    controller.setCloseChoice(closeChoice);
                  },
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        controller.gamePath,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: controller.hasGame
                          ? null
                          : () =>
                                controller.chooseInstallPath(fillSuffix: false),
                      icon: const Icon(Icons.folder_open),
                      label: const Text('Change'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () => controller.checkLauncherUpdate(),
              icon: const Icon(Icons.system_update),
              label: const Text('Update'),
            ),
            TextButton.icon(
              onPressed: controller.hasGame
                  ? () {
                      Navigator.pop(context);
                      controller.startDownload(repair: true);
                    }
                  : null,
              icon: const Icon(Icons.build),
              label: const Text('Repair'),
            ),
            TextButton.icon(
              onPressed: controller.hasGame
                  ? () {
                      Navigator.pop(context);
                      controller.uninstall();
                    }
                  : null,
              icon: const Icon(Icons.delete),
              label: const Text('Uninstall'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ],
        );
      },
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.width});

  final Widget child;
  final double? width;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _ImageButton extends StatelessWidget {
  const _ImageButton({
    required this.asset,
    required this.onTap,
    required this.onHover,
  });

  final String asset;
  final VoidCallback onTap;
  final ValueChanged<bool> onHover;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      child: GestureDetector(
        onTap: onTap,
        child: Image.asset(asset, width: 264, height: 72, fit: BoxFit.contain),
      ),
    );
  }
}
