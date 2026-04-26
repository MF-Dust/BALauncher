import 'dart:async';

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
        height: 56,
        child: Padding(
          padding: const EdgeInsets.only(right: 16),
          child: Row(
            children: [
              const Spacer(),
              Container(
                height: 24,
                margin: const EdgeInsets.symmetric(vertical: 14),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: const Color(0x75000000), // rgba(0, 0, 0, 0.46)
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _HeaderButton(
                      icon: Icons.settings,
                      onPressed: () => _showSettings(context, controller),
                    ),
                    _HeaderButton(
                      icon: Icons.remove,
                      onPressed: windowManager.minimize,
                    ),
                    _HeaderButton(
                      icon: Icons.close,
                      onPressed: windowManager.close,
                      isClose: true,
                    ),
                  ],
                ),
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
        Positioned(
          left: 10,
          top: 92,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _BannerCarousel(controller: controller),
              const SizedBox(height: 12),
              _NewsPanel(controller: controller),
            ],
          ),
        ),
        Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.only(top: 6, right: 6),
            child: _SocialPanel(controller: controller),
          ),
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
    return Container(
      width: double.infinity,
      height: 132,
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      decoration: const BoxDecoration(
        color: Colors.white,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Need ${controller.gameSize}    Available ${controller.freeSpace}',
                      style: const TextStyle(
                        color: Color(0xff7f7f7f),
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    InkWell(
                      onTap: controller.selectInstalledGame,
                      child: const Text(
                        'Select installed game',
                        style: TextStyle(
                          color: Color(0xff7f7f7f),
                          fontSize: 14,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xfff7f8fa),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 16),
                      const Text(
                        'Choose Path',
                        style: TextStyle(
                          color: Color(0xff313233),
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          controller.gamePath,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xff7f7f7f),
                            fontSize: 14,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => controller.chooseInstallPath(),
                        child: const Text(
                          'Change',
                          style: TextStyle(
                            color: Color(0xff313233),
                            fontWeight: FontWeight.w500,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 25),
          SizedBox(
            width: 150,
            height: 68,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xffffdd1f),
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
                textStyle: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w400,
                ),
              ),
              onPressed: () => controller.startDownload(repair: false),
              child: const Text('Install'),
            ),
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
    return Container(
      width: double.infinity,
      height: 165,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Color(0x74000000), // rgba(0, 0, 0, 0.455)
            Color(0xA8000000), // rgba(0, 0, 0, 0.66)
          ],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(24, 29, 24, 32),
      child: Stack(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              _ImageButton(
                asset: _siteHover ? siteButtonHoverAsset : siteButtonAsset,
                onHover: (value) => setState(() => _siteHover = value),
                onTap: controller.openOfficialWebsite,
              ),
              const SizedBox(width: 20),
              _ImageButton(
                asset: _startHover ? startButtonHoverAsset : startButtonAsset,
                onHover: (value) => setState(() => _startHover = value),
                onTap: controller.startGame,
              ),
            ],
          ),
          Positioned(
            right: 16,
            bottom: 0,
            child: Text(
              'Version ${controller.gameVersion}',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.5),
                fontSize: 14,
                fontWeight: FontWeight.w400,
              ),
            ),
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
    return Container(
      width: double.infinity,
      height: 132,
      padding: const EdgeInsets.fromLTRB(40, 24, 40, 20),
      decoration: const BoxDecoration(
        color: Colors.white,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Downloading game resources ${progress.progress}% (${progress.downloadedSize}/${progress.totalSize})',
            style: const TextStyle(
              color: Color(0xff313233),
              fontSize: 16,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: [
                    _ProgressBar(progress: progress.progress.toDouble()),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Speed ${progress.speed}    Remaining ${progress.remaining}',
                          style: const TextStyle(
                            color: Color(0xff7f7f7f),
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          'Version ${controller.gameVersion}',
                          style: const TextStyle(
                            color: Color(0xff7f7f7f),
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              _ActionIcon(
                onTap: controller.task.state == DownloadState.paused
                    ? controller.resumeDownload
                    : controller.pauseDownload,
                icon: controller.task.state == DownloadState.paused
                    ? Icons.play_arrow
                    : Icons.pause,
              ),
            ],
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
    return Container(
      width: double.infinity,
      height: 132,
      padding: const EdgeInsets.fromLTRB(40, 24, 40, 20),
      decoration: const BoxDecoration(
        color: Colors.white,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_stageLabel(progress.stage)} ${progress.progress < 0 ? '' : '(${progress.progress.toStringAsFixed(1)}%)'}',
            style: const TextStyle(
              color: Color(0xff313233),
              fontSize: 16,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: [
                    _ProgressBar(progress: progress.progress.clamp(0, 100)),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          progress.speed.isNotEmpty
                              ? 'Extract Speed ${progress.speed}    Remaining ${progress.remaining}'
                              : '',
                          style: const TextStyle(
                            color: Color(0xff7f7f7f),
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          'Version ${controller.gameVersion}',
                          style: const TextStyle(
                            color: Color(0xff7f7f7f),
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Color(0xffa5a8b3),
                ),
              ),
            ],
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
    if (controller.newsCategories.isEmpty) return const SizedBox.shrink();

    final categories = controller.newsCategories;
    final selectedLabel = controller.selectedNewsCategory;
    final selectedCategory = categories.firstWhere(
      (c) => c.label == selectedLabel,
      orElse: () => categories.first,
    );

    return Container(
      width: 460,
      height: 144,
      decoration: BoxDecoration(
        color: const Color(0x80000000), // rgba(0, 0, 0, 0.5)
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        children: [
          Container(
            height: 36,
            padding: const EdgeInsets.all(4),
            decoration: const BoxDecoration(
              color: Color(0x66000000), // rgba(0, 0, 0, 0.4)
              borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
            ),
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              itemBuilder: (context, index) {
                final category = categories[index];
                final isSelected = category.label == selectedLabel;
                return InkWell(
                  onTap: () => controller.selectNewsCategory(category.label),
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    decoration: BoxDecoration(
                      color: isSelected ? const Color(0xffffdd1f) : Colors.transparent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      category.label,
                      style: TextStyle(
                        color: isSelected ? Colors.black : Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final item in selectedCategory.items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: () => controller.openExternalUrl(item.linkUrl),
                                child: Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 20),
                            Text(
                              item.date,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.6),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerCarousel extends StatefulWidget {
  const _BannerCarousel({required this.controller});

  final LauncherController controller;

  @override
  State<_BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<_BannerCarousel> {
  late final PageController _pageController;
  Timer? _timer;
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (widget.controller.banners.isEmpty) return;
      final next = (_currentPage + 1) % widget.controller.banners.length;
      _pageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banners = widget.controller.banners;
    if (banners.isEmpty) return const SizedBox.shrink();

    return Container(
      width: 460,
      height: 220,
      decoration: BoxDecoration(
        color: const Color(0xffd8d8d8),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0x99ffdd1f)),
      ),
      child: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            onPageChanged: (page) => setState(() => _currentPage = page),
            itemCount: banners.length,
            itemBuilder: (context, index) {
              final banner = banners[index];
              return InkWell(
                onTap: () => widget.controller.openExternalUrl(banner.linkUrl),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Image.network(
                    banner.imageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => const Center(
                      child: Icon(Icons.broken_image, color: Colors.grey),
                    ),
                  ),
                ),
              );
            },
          ),
          Positioned(
            bottom: 8,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (int i = 0; i < banners.length; i++)
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _currentPage == i
                          ? const Color(0xffffdd1f)
                          : Colors.white.withValues(alpha: 0.5),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SocialPanel extends StatelessWidget {
  const _SocialPanel({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.socialLinks.isEmpty) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final item in controller.socialLinks.take(5))
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _SocialIconButton(
              onTap: () => controller.openExternalUrl(item.url),
              channel: item.channel,
            ),
          ),
      ],
    );
  }
}

class _SocialIconButton extends StatefulWidget {
  const _SocialIconButton({required this.onTap, required this.channel});

  final VoidCallback onTap;
  final String channel;

  @override
  State<_SocialIconButton> createState() => _SocialIconButtonState();
}

class _SocialIconButtonState extends State<_SocialIconButton> {
  bool _isHover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHover = true),
      onExit: (_) => setState(() => _isHover = false),
      child: InkWell(
        onTap: widget.onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: _isHover
                  ? const Color(0xffdec774)
                  : const Color(0x99dec774),
              width: 1,
            ),
          ),
          child: Icon(
            _getIcon(widget.channel),
            color: Colors.white,
            size: 24,
          ),
        ),
      ),
    );
  }

  IconData _getIcon(String channel) {
    if (channel.contains('Twitter') || channel.contains('X')) return Icons.close;
    if (channel.contains('YouTube')) return Icons.play_arrow;
    return Icons.headset;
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



class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 8,
      decoration: BoxDecoration(
        color: const Color(0xffebedf1),
        borderRadius: BorderRadius.circular(4),
      ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: (MediaQuery.of(context).size.width - 124) * (progress / 100),
              height: 8,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xffffdd1f), Color(0xffffea7a)],
                ),
                borderRadius: BorderRadius.circular(4),
              ),
            );
          },
        ),
    );
  }
}

class _HeaderButton extends StatefulWidget {
  const _HeaderButton({
    required this.icon,
    required this.onPressed,
    this.isClose = false,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final bool isClose;

  @override
  State<_HeaderButton> createState() => _HeaderButtonState();
}

class _HeaderButtonState extends State<_HeaderButton> {
  bool _isHover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHover = true),
      onExit: (_) => setState(() => _isHover = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: _isHover
                ? (widget.isClose ? const Color(0xffe84a4a) : const Color(0x75000000))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            widget.icon,
            color: Colors.white,
            size: 16,
          ),
        ),
      ),
    );
  }
}

class _ActionIcon extends StatefulWidget {
  const _ActionIcon({required this.onTap, required this.icon});

  final VoidCallback onTap;
  final IconData icon;

  @override
  State<_ActionIcon> createState() => _ActionIconState();
}

class _ActionIconState extends State<_ActionIcon> {
  bool _isHover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHover = true),
      onExit: (_) => setState(() => _isHover = false),
      child: InkWell(
        onTap: widget.onTap,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _isHover ? const Color(0xffdfe1e7) : const Color(0xffebedf1),
          ),
          child: Icon(
            widget.icon,
            color: const Color(0xffa5a8b3),
            size: 18,
          ),
        ),
      ),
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
