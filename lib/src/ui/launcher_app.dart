import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:window_manager/window_manager.dart';

import '../constants.dart';
import '../controller/launcher_controller.dart';
import '../models/launcher_models.dart';

const _yellow = Color(0xffffdd1f);
const _yellowHover = Color(0xffffe75f);
const _yellowActive = Color(0xffffd000);
const _textPrimary = Color(0xff313233);
const _textSecondary = Color(0xff7f7f7f);

class LauncherApp extends StatelessWidget {
  const LauncherApp({
    super.key,
    required this.controller,
    required this.onExit,
  });

  final LauncherController controller;
  final Future<void> Function() onExit;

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
          secondary: _yellow,
          surface: const Color(0xfff7f9fc),
        ),
      ),
      home: _LauncherShell(controller: controller, onExit: onExit),
    );
  }
}

class _LauncherShell extends StatefulWidget {
  const _LauncherShell({required this.controller, required this.onExit});

  final LauncherController controller;
  final Future<void> Function() onExit;

  @override
  State<_LauncherShell> createState() => _LauncherShellState();
}

class _LauncherShellState extends State<_LauncherShell> with WindowListener {
  LauncherController get controller => widget.controller;
  int? _lastDialogId;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    controller.addListener(_showControllerDialog);
  }

  @override
  void dispose() {
    controller.removeListener(_showControllerDialog);
    windowManager.removeListener(this);
    super.dispose();
  }

  void _showControllerDialog() {
    final request = controller.dialogRequest;
    if (!mounted || request == null || request.id == _lastDialogId) return;
    _lastDialogId = request.id;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final action = await _showLauncherDialog(context, request);
      if (!mounted) return;
      if (action == LauncherDialogAction.exitLauncher) {
        await widget.onExit();
      } else {
        await controller.handleDialogAction(action);
      }
    });
  }

  @override
  Future<void> onWindowClose() async {
    if (controller.busy) {
      final action = await _showLauncherDialog(
        context,
        LauncherDialogRequest(
          id: -1,
          title: '关闭启动器？',
          content: controller.protonTask.active
              ? '当前 Proton 安装将会取消。'
              : '当前任务将会暂停。',
          confirmText: '关闭',
          cancelText: '取消',
          closeable: false,
        ),
      );
      if (action != LauncherDialogAction.none) return;
      if (controller.task.active) await controller.pauseDownload();
      if (controller.protonTask.active) await controller.cancelProtonInstall();
    }
    await _closeByPreference();
  }

  Future<void> _closeByPreference() async {
    if (controller.closeChoice == 'exit') {
      await widget.onExit();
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
          body: Stack(
            children: [
              Positioned.fill(child: _Background(controller: controller)),
              Positioned(
                left: 0,
                top: 0,
                right: 0,
                child: _Header(controller: controller),
              ),
              if (controller.initializing)
                const Positioned.fill(child: _LoadingView())
              else
                Positioned.fill(
                  top: 56,
                  child: _Content(controller: controller),
                ),
            ],
          ),
        );
      },
    );
  }
}

Future<LauncherDialogAction> _showLauncherDialog(
  BuildContext context,
  LauncherDialogRequest request,
) async {
  final result = await showDialog<LauncherDialogAction>(
    context: context,
    barrierDismissible: request.closeable,
    builder: (_) => _LauncherMessageDialog(request: request),
  );
  return result ?? request.closeAction;
}

class _LauncherMessageDialog extends StatelessWidget {
  const _LauncherMessageDialog({required this.request});

  final LauncherDialogRequest request;

  @override
  Widget build(BuildContext context) {
    final isNotice = request.style == LauncherDialogStyle.notice;
    final width = isNotice ? 610.0 : 400.0;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: Stack(
        children: [
          Container(
            width: width,
            padding: EdgeInsets.fromLTRB(24, isNotice ? 24 : 32, 24, 24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
            ),
            child: isNotice ? _noticeBody(context) : _messageBody(context),
          ),
          if (request.closeable)
            Positioned(
              right: 8,
              top: 8,
              child: IconButton(
                tooltip: '关闭',
                onPressed: () => Navigator.pop(context, request.closeAction),
                icon: const Icon(Icons.close, size: 20),
              ),
            ),
        ],
      ),
    );
  }

  Widget _noticeBody(BuildContext context) {
    return Stack(
      children: [
        Positioned(
          top: -24,
          right: -24,
          child: Opacity(
            opacity: 0.95,
            child: Image.asset(notificationAsset, width: 180),
          ),
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: _yellow,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Icon(Icons.campaign, color: Colors.black),
                ),
                const SizedBox(width: 20),
                Text(
                  request.title,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    color: Colors.black,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              constraints: const BoxConstraints(minHeight: 200, maxHeight: 328),
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xfff8f8fa),
                borderRadius: BorderRadius.circular(4),
              ),
              child: SingleChildScrollView(
                child: Text(
                  request.content,
                  style: const TextStyle(
                    color: Color(0xff868686),
                    fontSize: 14,
                    height: 1.55,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: _YellowButton(
                onPressed: () => Navigator.pop(context, request.confirmAction),
                child: Text(request.confirmText),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _messageBody(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: request.style == LauncherDialogStyle.mini ? 28 : 46,
          height: request.style == LauncherDialogStyle.mini ? 28 : 46,
          decoration: BoxDecoration(
            color: _yellow,
            borderRadius: BorderRadius.circular(
              request.style == LauncherDialogStyle.mini ? 2 : 4,
            ),
          ),
          child: const Icon(Icons.info, color: Color(0xff675700), size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                request.title,
                style: const TextStyle(
                  fontSize: 16,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                request.content,
                style: const TextStyle(
                  color: Color(0xff6a6a6a),
                  fontSize: 12,
                  height: 1.35,
                ),
              ),
              if (request.highlightContent.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0x1fe84a4a),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    request.highlightContent,
                    style: const TextStyle(
                      color: Color(0xffe84a4a),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (request.cancelText != null)
                    _SecondaryButton(
                      onPressed: () =>
                          Navigator.pop(context, request.cancelAction),
                      child: Text(request.cancelText!),
                    ),
                  if (request.cancelText != null) const SizedBox(width: 16),
                  _YellowButton(
                    onPressed: () =>
                        Navigator.pop(context, request.confirmAction),
                    child: Text(request.confirmText),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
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
                  color: const Color(0x75000000),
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
      barrierDismissible: true,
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
          left: 44,
          top: 94,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _BannerCarousel(controller: controller),
              if (controller.banners.isNotEmpty &&
                  controller.newsCategories.isNotEmpty)
                const SizedBox(height: 12),
              _NewsPanel(controller: controller),
            ],
          ),
        ),
        Positioned(
          right: 40,
          top: 6,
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
    return Container(
      width: double.infinity,
      height: 132,
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
      decoration: const BoxDecoration(color: Colors.white),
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
                    Expanded(
                      child: Text(
                        '需要空间 ${controller.gameSize}    可用空间 ${controller.freeSpace}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _textSecondary,
                          fontSize: 14,
                          height: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    _LinkText(
                      text: '选择已安装游戏',
                      onTap: controller.selectInstalledGame,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                InkWell(
                  mouseCursor: SystemMouseCursors.click,
                  onTap: () => controller.chooseInstallPath(),
                  child: Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xfff7f8fa),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      children: [
                        const Text(
                          '选择路径',
                          style: TextStyle(color: _textPrimary, fontSize: 14),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            controller.gamePath.isEmpty
                                ? '选择路径'
                                : controller.gamePath,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _textSecondary,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        const Text(
                          '更改',
                          style: TextStyle(
                            color: _textPrimary,
                            fontWeight: FontWeight.w500,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 25),
          SizedBox(
            width: 150,
            height: 68,
            child: _YellowButton(
              onPressed: () => controller.startDownload(repair: false),
              textStyle: const TextStyle(fontSize: 20),
              child: const Text('安装'),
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
          stops: [0, 0.33, 1],
          colors: [Colors.transparent, Color(0x74000000), Color(0xa8000000)],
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
            bottom: -20,
            child: Text(
              '版本 ${controller.gameVersion}',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.5),
                fontSize: 14,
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
    final loading = controller.task.state == DownloadState.loading;
    return Container(
      width: double.infinity,
      height: 132,
      padding: const EdgeInsets.fromLTRB(40, 32, 40, 22),
      decoration: const BoxDecoration(color: Colors.white),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            loading
                ? '正在准备下载资源'
                : '正在下载游戏资源 ${progress.progress}% (${progress.downloadedSize}/${progress.totalSize})',
            style: const TextStyle(color: _textPrimary, fontSize: 16),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: [
                    _ProgressBar(
                      progress: progress.progress.toDouble(),
                      striped: controller.task.active,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '速度 ${progress.speed}    剩余时间 ${progress.remaining}',
                          style: const TextStyle(
                            color: _textSecondary,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          '版本 ${controller.gameVersion}',
                          style: const TextStyle(
                            color: _textSecondary,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              if (loading)
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xffa5a8b3),
                  ),
                )
              else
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
      padding: const EdgeInsets.fromLTRB(40, 32, 40, 22),
      decoration: const BoxDecoration(color: Colors.white),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_stageLabel(progress.stage)} ${progress.progress <= 0 ? '' : '(${progress.progress.toStringAsFixed(2)}%)'}',
            style: const TextStyle(color: _textPrimary, fontSize: 16),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: [
                    _ProgressBar(
                      progress: progress.progress.clamp(0, 100),
                      striped: progress.stage != ProgressStage.done,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          progress.speed.isNotEmpty
                              ? '解压速度 ${progress.speed}    剩余时间 ${progress.remaining}'
                              : '',
                          style: const TextStyle(
                            color: _textSecondary,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          '版本 ${controller.gameVersion}',
                          style: const TextStyle(
                            color: _textSecondary,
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
    if (controller.uninstalling) return '正在卸载，请稍候';
    return switch (stage) {
      ProgressStage.updateTips => '正在获取更新信息',
      ProgressStage.updateCheck => '正在检查更新文件',
      ProgressStage.repairCheck => '正在检查本地资源',
      ProgressStage.repairConfirm => '正在确认修复文件',
      ProgressStage.checkGame => '正在校验文件',
      ProgressStage.installGame => '正在安装游戏',
      ProgressStage.done => '完成',
      ProgressStage.error => '错误',
      ProgressStage.idle => '处理中',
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
        color: const Color(0x80000000),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        children: [
          Container(
            height: 36,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0x66000000),
              borderRadius: BorderRadius.circular(4),
            ),
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              itemBuilder: (context, index) {
                final category = categories[index];
                final isSelected = category.label == selectedLabel;
                return InkWell(
                  mouseCursor: SystemMouseCursors.click,
                  onTap: () => controller.selectNewsCategory(category.label),
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    decoration: BoxDecoration(
                      color: isSelected ? _yellowActive : Colors.transparent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      category.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isSelected ? Colors.black : Colors.white,
                        fontSize: 16,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final item in selectedCategory.items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: InkWell(
                                mouseCursor: item.linkUrl.isEmpty
                                    ? SystemMouseCursors.basic
                                    : SystemMouseCursors.click,
                                onTap: item.linkUrl.isEmpty
                                    ? null
                                    : () => controller.openExternalUrl(
                                        item.linkUrl,
                                      ),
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
                            const SizedBox(width: 29),
                            SizedBox(
                              width: 80,
                              child: Text(
                                item.date,
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.6),
                                  fontSize: 13,
                                ),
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
  bool _hover = false;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant _BannerCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller.bannerLoop != widget.controller.bannerLoop ||
        oldWidget.controller.bannerInterval !=
            widget.controller.bannerInterval ||
        oldWidget.controller.banners.length !=
            widget.controller.banners.length) {
      _startTimer();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    if (!widget.controller.bannerLoop || widget.controller.banners.length < 2) {
      return;
    }
    _timer = Timer.periodic(widget.controller.bannerInterval, (_) => _go(1));
  }

  void _go(int delta) {
    final banners = widget.controller.banners;
    if (banners.isEmpty || !_pageController.hasClients) return;
    final next = (_currentPage + delta) % banners.length;
    _pageController.animateToPage(
      next < 0 ? banners.length - 1 : next,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
    );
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
    final only = widget.controller.newsCategories.isEmpty;

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: SizedBox(
        width: only ? 585 : 460,
        height: only ? 356 : 220,
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xffd8d8d8),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0x99ffdd1f)),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: PageView.builder(
                    controller: _pageController,
                    onPageChanged: (page) =>
                        setState(() => _currentPage = page),
                    itemCount: banners.length,
                    itemBuilder: (context, index) {
                      final banner = banners[index];
                      return InkWell(
                        mouseCursor: banner.linkUrl.isEmpty
                            ? SystemMouseCursors.basic
                            : SystemMouseCursors.click,
                        onTap: banner.linkUrl.isEmpty
                            ? null
                            : () => widget.controller.openExternalUrl(
                                banner.linkUrl,
                              ),
                        child: Image.network(
                          banner.imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              const Center(
                                child: Icon(
                                  Icons.broken_image,
                                  color: Colors.grey,
                                ),
                              ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
            if (_hover && banners.length > 1) ...[
              _BannerNavButton(left: true, onTap: () => _go(-1)),
              _BannerNavButton(left: false, onTap: () => _go(1)),
            ],
          ],
        ),
      ),
    );
  }
}

class _BannerNavButton extends StatelessWidget {
  const _BannerNavButton({required this.left, required this.onTap});

  final bool left;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left ? 0 : null,
      right: left ? null : 0,
      top: 0,
      bottom: 0,
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        child: Container(
          width: 80,
          alignment: left ? Alignment.centerLeft : Alignment.centerRight,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: left ? Alignment.centerLeft : Alignment.centerRight,
              end: left ? Alignment.centerRight : Alignment.centerLeft,
              colors: const [Color(0x80000000), Colors.transparent],
            ),
          ),
          child: Icon(
            left ? Icons.chevron_left : Icons.chevron_right,
            color: Colors.white.withValues(alpha: 0.75),
            size: 32,
          ),
        ),
      ),
    );
  }
}

class _SocialPanel extends StatelessWidget {
  const _SocialPanel({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    final links = [
      ...controller.socialLinks,
      if (controller.supportContact.enabled)
        SocialLink(
          channel: 'Support',
          url: controller.supportContact.launchUrl,
        ),
    ];
    if (links.isEmpty) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < links.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _SocialIconButton(
              item: links[i],
              index: i,
              onTap: () => controller.openExternalUrl(links[i].url),
            ),
          ),
      ],
    );
  }
}

class _SocialIconButton extends StatefulWidget {
  const _SocialIconButton({
    required this.item,
    required this.index,
    required this.onTap,
  });

  final SocialLink item;
  final int index;
  final VoidCallback onTap;

  @override
  State<_SocialIconButton> createState() => _SocialIconButtonState();
}

class _SocialIconButtonState extends State<_SocialIconButton> {
  bool _isHover = false;

  @override
  Widget build(BuildContext context) {
    final hasQr = widget.item.qrUrl.isNotEmpty;
    final iconAsset = _getIconAsset(widget.item.channel);
    return MouseRegion(
      cursor: widget.item.url.isNotEmpty || hasQr
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _isHover = true),
      onExit: (_) => setState(() => _isHover = false),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          InkWell(
            key: ValueKey('social-icon-${widget.item.channel}'),
            mouseCursor: widget.item.url.isNotEmpty || hasQr
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            onTap: widget.item.url.isEmpty ? null : widget.onTap,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: _isHover
                      ? const Color(0xffdec774)
                      : const Color(0x99dec774),
                ),
              ),
              child: iconAsset == null
                  ? Icon(
                      _getFallbackIcon(widget.item.channel),
                      color: Colors.white,
                      size: 22,
                    )
                  : SvgPicture.asset(iconAsset, width: 34, height: 34),
            ),
          ),
          if (_isHover && hasQr)
            Positioned(
              right: 52,
              top: -4.0 - widget.index * 10,
              child: Row(
                children: [
                  Container(
                    width: 160,
                    height: 160,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Image.network(
                      widget.item.qrUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => const Icon(
                        Icons.qr_code,
                        color: Color(0xff8a8a8a),
                        size: 72,
                      ),
                    ),
                  ),
                  const _QrArrow(),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String? _getIconAsset(String channel) {
    final lower = channel.toLowerCase();
    if (lower.contains('youtube')) return mediaYoutubeAsset;
    if (lower == 'x' || lower.contains('twitter')) return mediaXAsset;
    if (lower.contains('support') ||
        lower.contains('contact') ||
        lower.contains('客服')) {
      return mediaReportAsset;
    }
    return null;
  }

  IconData _getFallbackIcon(String channel) {
    final lower = channel.toLowerCase();
    if (lower.contains('cafe')) return Icons.local_cafe;
    if (lower.contains('discord') || lower.contains('reddit')) {
      return Icons.forum;
    }
    if (lower.contains('support') || lower.contains('contact')) {
      return Icons.support_agent;
    }
    return Icons.public;
  }
}

class _QrArrow extends StatelessWidget {
  const _QrArrow();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: const Size(12, 18), painter: _QrArrowPainter());
  }
}

class _QrArrowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, size.height / 2)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SettingsDialog extends StatefulWidget {
  const _SettingsDialog({required this.controller});

  final LauncherController controller;

  @override
  State<_SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<_SettingsDialog> {
  late var _closeChoice = widget.controller.closeChoice;
  late var _proxy = widget.controller.proxyMode;
  late var _cdnSource = widget.controller.cdnSource;
  late var _protonProvider = widget.controller.protonProvider;
  String? _selectedProtonReleaseId;

  LauncherController get controller => widget.controller;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          return Container(
            width: 692,
            constraints: const BoxConstraints(maxHeight: 690),
            padding: const EdgeInsets.fromLTRB(40, 32, 30, 26),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Text(
                      '设置',
                      style: TextStyle(
                        color: Colors.black,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close, color: Color(0xff656565)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(right: 10),
                    child: Column(
                      children: [
                        _SettingsItem(
                          icon: Icons.info,
                          title: '当前游戏版本',
                          content: controller.hasGame
                              ? controller.gameUpdateAvailable
                                    ? '${controller.gameVersion}（最新：${controller.latestGameVersion}）'
                                    : controller.gameVersion
                              : '-',
                          operation: _YellowButton(
                            onPressed:
                                controller.gameUpdateAvailable &&
                                    !controller.busy
                                ? () {
                                    Navigator.pop(context);
                                    controller.startDownload(repair: false);
                                  }
                                : null,
                            child: const Text('更新游戏'),
                          ),
                        ),
                        _SettingsItem(
                          icon: Icons.power_settings_new,
                          title: '关闭行为',
                          contentWidget: SegmentedButton<String>(
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(
                                value: 'minimize',
                                label: Text('最小化到托盘'),
                              ),
                              ButtonSegment(
                                value: 'exit',
                                label: Text('退出启动器'),
                              ),
                            ],
                            selected: {_closeChoice},
                            onSelectionChanged: (value) {
                              setState(() => _closeChoice = value.single);
                              controller.setCloseChoice(_closeChoice);
                            },
                          ),
                        ),
                        _SettingsItem(
                          icon: Icons.dns,
                          title: '代理',
                          contentWidget: SegmentedButton<ProxyMode>(
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(
                                value: ProxyMode.direct,
                                label: Text('直连'),
                              ),
                              ButtonSegment(
                                value: ProxyMode.system,
                                label: Text('系统代理'),
                              ),
                            ],
                            selected: {_proxy},
                            onSelectionChanged: (value) {
                              setState(() => _proxy = value.single);
                              controller.setProxyMode(_proxy);
                            },
                          ),
                          bottom: '代理设置会在重新启动游戏客户端后生效。',
                        ),
                        _SettingsItem(
                          icon: Icons.cloud_download,
                          title: '资源来源',
                          contentWidget: SegmentedButton<CdnSource>(
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(
                                value: CdnSource.original,
                                label: Text('原版资源'),
                              ),
                              ButtonSegment(
                                value: CdnSource.localized,
                                label: Text('汉化资源'),
                              ),
                            ],
                            selected: {_cdnSource},
                            onSelectionChanged: controller.busy
                                ? null
                                : (value) {
                                    setState(() => _cdnSource = value.single);
                                    controller.setCdnSource(_cdnSource);
                                  },
                          ),
                          bottom: '切换资源来源后，需要重新下载或修复游戏才能生效。',
                        ),
                        _SettingsItem(
                          icon: Icons.folder,
                          title: '游戏启动路径',
                          content: '如果未检测到游戏，请选择路径。',
                          bottomWidget: Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  mouseCursor: controller.hasGame
                                      ? SystemMouseCursors.basic
                                      : SystemMouseCursors.click,
                                  onTap: controller.hasGame
                                      ? null
                                      : () => controller.chooseInstallPath(
                                          fillSuffix: false,
                                        ),
                                  child: Container(
                                    height: 40,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            controller.gamePath.isEmpty
                                                ? '--'
                                                : controller.gamePath,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: _textSecondary,
                                              fontSize: 14,
                                            ),
                                          ),
                                        ),
                                        if (!controller.hasGame)
                                          const Text(
                                            '更改路径',
                                            style: TextStyle(
                                              color: _textPrimary,
                                              decoration:
                                                  TextDecoration.underline,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              if (controller.hasGame) ...[
                                const SizedBox(width: 24),
                                _LinkText(
                                  text: '卸载游戏',
                                  color: const Color(0xffd02c2c),
                                  onTap: () => _confirmUninstall(context),
                                ),
                              ],
                            ],
                          ),
                        ),
                        _SettingsItem(
                          icon: Icons.build,
                          title: '修复',
                          content: '如果游戏无法正常运行，请执行完整修复。',
                          operation: _YellowButton(
                            onPressed: controller.hasGame && !controller.busy
                                ? () => _confirmRepair(context)
                                : null,
                            child: const Text('完整修复'),
                          ),
                          bottom: '修复可能需要较长时间，期间请尽量避免运行其他占用磁盘的任务。',
                        ),
                        _SettingsItem(
                          icon: Icons.sports_esports,
                          title: 'Proton（Linux）',
                          contentWidget: _buildProtonSettings(context),
                        ),
                        if (controller.aboutEnabled)
                          _SettingsItem(
                            icon: Icons.article,
                            title: '关于',
                            contentWidget: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 16,
                                  children: [
                                    if (controller.aboutProtocol.isNotEmpty)
                                      _LinkText(
                                        text: '用户协议',
                                        color: const Color(0xff3a7cff),
                                        onTap: () => controller.openExternalUrl(
                                          controller.aboutProtocol,
                                        ),
                                      ),
                                    if (controller.aboutPrivacy.isNotEmpty)
                                      _LinkText(
                                        text: '隐私政策',
                                        color: const Color(0xff3a7cff),
                                        onTap: () => controller.openExternalUrl(
                                          controller.aboutPrivacy,
                                        ),
                                      ),
                                  ],
                                ),
                                if (controller.aboutCopyright.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    controller.aboutCopyright,
                                    style: const TextStyle(
                                      color: Color(0xff868686),
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  children: [
                    TextButton(
                      onPressed: controller.checkLauncherUpdate,
                      child: const Text('检查启动器更新'),
                    ),
                    Text(
                      '当前启动器版本：${controller.clientVersion}',
                      style: const TextStyle(
                        color: Color(0xffaaaaaa),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildProtonSettings(BuildContext context) {
    if (!controller.protonSupported) {
      return const Text(
        'Proton 仅在 Linux 上可用。Windows 将继续使用原生方式启动游戏。',
        style: TextStyle(color: Color(0xff868686), fontSize: 14, height: 1.55),
      );
    }
    final installed = [
      ...controller.protonInstalls,
      if (controller.protonLocalPath.isNotEmpty)
        ProtonInstall.local(controller.protonLocalPath),
    ];
    final selectedInstall =
        installed.any((install) => install.id == controller.selectedProtonId)
        ? controller.selectedProtonId
        : null;
    final releases = _providerReleases();
    final release = _selectedRelease(releases);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          controller.umuAvailable
              ? 'UMU：已检测到 ${controller.umuPath}'
              : 'UMU：未检测到 umu-run，将使用直接 Proton 启动。',
          style: const TextStyle(color: Color(0xff868686), fontSize: 14),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            const SizedBox(
              width: 82,
              child: Text('当前版本', style: TextStyle(fontSize: 14)),
            ),
            Expanded(
              child: DropdownButton<String>(
                isExpanded: true,
                value: selectedInstall,
                hint: const Text('请选择 Proton'),
                items: [
                  for (final install in installed)
                    DropdownMenuItem(
                      value: install.id,
                      child: Text(install.displayName),
                    ),
                ],
                onChanged: installed.isEmpty
                    ? null
                    : (value) {
                        if (value != null) controller.selectProton(value);
                      },
              ),
            ),
            const SizedBox(width: 12),
            _YellowButton(
              onPressed: selectedInstall == null || controller.protonTask.active
                  ? null
                  : () {
                      final install = installed.firstWhere(
                        (item) => item.id == selectedInstall,
                      );
                      controller.removeProton(install);
                    },
              child: const Text('删除'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            const SizedBox(
              width: 82,
              child: Text('Prefix', style: TextStyle(fontSize: 14)),
            ),
            Expanded(
              child: Text(
                controller.protonPrefixPath.isEmpty
                    ? '--'
                    : controller.protonPrefixPath,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xff868686), fontSize: 14),
              ),
            ),
            const SizedBox(width: 12),
            _YellowButton(
              onPressed: controller.protonTask.active
                  ? null
                  : controller.chooseProtonPrefix,
              child: const Text('选择'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SegmentedButton<ProtonProvider>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(
              value: ProtonProvider.dwproton,
              label: Text('DWProton'),
            ),
            ButtonSegment(
              value: ProtonProvider.protonGe,
              label: Text('GE-Proton'),
            ),
            ButtonSegment(value: ProtonProvider.local, label: Text('本地')),
          ],
          selected: {_protonProvider},
          onSelectionChanged: (value) {
            setState(() {
              _protonProvider = value.single;
              _selectedProtonReleaseId = null;
            });
          },
        ),
        const SizedBox(height: 10),
        if (_protonProvider == ProtonProvider.local)
          _buildLocalProtonPicker()
        else
          Row(
            children: [
              Expanded(
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: release?.id,
                  hint: const Text('请先刷新版本列表'),
                  items: [
                    for (final item in releases)
                      DropdownMenuItem(
                        value: item.id,
                        child: Text(item.displayName),
                      ),
                  ],
                  onChanged: releases.isEmpty
                      ? null
                      : (value) =>
                            setState(() => _selectedProtonReleaseId = value),
                ),
              ),
              const SizedBox(width: 12),
              _YellowButton(
                onPressed: controller.protonTask.active
                    ? null
                    : () async {
                        await controller.refreshProtonReleases(_protonProvider);
                        if (!mounted) return;
                        setState(() {
                          _selectedProtonReleaseId = _providerReleases().isEmpty
                              ? null
                              : _providerReleases().first.id;
                        });
                      },
                child: const Text('刷新'),
              ),
              const SizedBox(width: 12),
              _YellowButton(
                onPressed: release == null || controller.protonTask.active
                    ? null
                    : () => controller.installProton(release),
                child: const Text('安装'),
              ),
            ],
          ),
        if (controller.protonTask.active) ...[
          const SizedBox(height: 10),
          Text(
            '${controller.protonTask.message} ${controller.protonTask.progress}%'
            '${controller.protonTask.speed.isEmpty ? '' : '  ${controller.protonTask.speed}'}',
            style: const TextStyle(color: Color(0xff868686), fontSize: 14),
          ),
        ],
      ],
    );
  }

  Widget _buildLocalProtonPicker() {
    return Row(
      children: [
        Expanded(
          child: Text(
            controller.protonLocalPath.isEmpty
                ? '--'
                : controller.protonLocalPath,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xff868686), fontSize: 14),
          ),
        ),
        const SizedBox(width: 12),
        _YellowButton(
          onPressed: controller.protonTask.active
              ? null
              : controller.chooseLocalProton,
          child: const Text('选择本地 Proton'),
        ),
      ],
    );
  }

  List<ProtonRelease> _providerReleases() {
    return controller.protonReleases
        .where((release) => release.provider == _protonProvider)
        .toList();
  }

  ProtonRelease? _selectedRelease(List<ProtonRelease> releases) {
    if (releases.isEmpty) return null;
    final selectedId = _selectedProtonReleaseId;
    if (selectedId != null) {
      for (final release in releases) {
        if (release.id == selectedId) return release;
      }
    }
    return releases.first;
  }

  Future<void> _confirmRepair(BuildContext context) async {
    final navigator = Navigator.of(context);
    final action = await _showLauncherDialog(
      context,
      const LauncherDialogRequest(
        id: -2,
        title: '提示',
        content: '修复过程可能需要较长时间，中断修复可能导致文件缺失或损坏。',
        confirmText: '确认',
        cancelText: '取消',
        closeable: false,
      ),
    );
    if (!mounted || action != LauncherDialogAction.none) return;
    navigator.pop();
    await controller.startDownload(repair: true);
  }

  Future<void> _confirmUninstall(BuildContext context) async {
    final navigator = Navigator.of(context);
    final action = await _showLauncherDialog(
      context,
      LauncherDialogRequest(
        id: -3,
        title: '卸载游戏？',
        content: '卸载后需要重新下载游戏内容。',
        style: LauncherDialogStyle.mini,
        confirmText: '卸载',
        cancelText: '取消',
        highlightContent: controller.gamePath,
        closeable: false,
      ),
    );
    if (!mounted || action != LauncherDialogAction.none) return;
    navigator.pop();
    await controller.uninstall();
  }
}

class _SettingsItem extends StatelessWidget {
  const _SettingsItem({
    required this.icon,
    required this.title,
    this.content = '',
    this.contentWidget,
    this.operation,
    this.bottom,
    this.bottomWidget,
  });

  final IconData icon;
  final String title;
  final String content;
  final Widget? contentWidget;
  final Widget? operation;
  final String? bottom;
  final Widget? bottomWidget;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(24, 24, 20, 24),
      decoration: BoxDecoration(
        color: const Color(0xfff8f8f8),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _yellow,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Icon(icon, color: const Color(0xff675700), size: 20),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.black,
                        fontSize: 14,
                        height: 1.55,
                      ),
                    ),
                    if (contentWidget != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: contentWidget,
                      )
                    else
                      Text(
                        content,
                        style: const TextStyle(
                          color: Color(0xff868686),
                          fontSize: 14,
                          height: 1.55,
                        ),
                      ),
                  ],
                ),
              ),
              if (operation != null) ...[const SizedBox(width: 24), operation!],
            ],
          ),
          if (bottom != null || bottomWidget != null) ...[
            const SizedBox(height: 8),
            bottomWidget ??
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x1affdd1f),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    bottom!,
                    style: const TextStyle(
                      color: Color(0xff868686),
                      fontSize: 14,
                      height: 1.55,
                    ),
                  ),
                ),
          ],
        ],
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.progress, this.striped = false});

  final double progress;
  final bool striped;

  @override
  Widget build(BuildContext context) {
    final value = (progress / 100).clamp(0.0, 1.0);
    return Container(
      width: double.infinity,
      height: striped ? 16 : 12,
      decoration: BoxDecoration(
        color: const Color(0xfff7f8fa),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: value,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0xffffe75f), _yellow],
            ),
            borderRadius: BorderRadius.circular(5),
          ),
          child: striped ? const _ProgressStripe() : const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _ProgressStripe extends StatefulWidget {
  const _ProgressStripe();

  @override
  State<_ProgressStripe> createState() => _ProgressStripeState();
}

class _ProgressStripeState extends State<_ProgressStripe>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return CustomPaint(
          painter: _StripePainter(offset: _controller.value * 32),
        );
      },
    );
  }
}

class _StripePainter extends CustomPainter {
  const _StripePainter({required this.offset});

  final double offset;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xffffea7a);
    for (var x = -32.0 - offset; x < size.width + 32; x += 32) {
      final path = Path()
        ..moveTo(x, size.height)
        ..lineTo(x + 16, 0)
        ..lineTo(x + 32, 0)
        ..lineTo(x + 16, size.height)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _StripePainter oldDelegate) =>
      oldDelegate.offset != offset;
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
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHover = true),
      onExit: (_) => setState(() => _isHover = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: _isHover
                ? (widget.isClose
                      ? const Color(0xffe84a4a)
                      : const Color(0x75000000))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(widget.icon, color: Colors.white, size: 16),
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
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHover = true),
      onExit: (_) => setState(() => _isHover = false),
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: widget.onTap,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _isHover ? const Color(0xffdfe1e7) : const Color(0xffebedf1),
          ),
          child: Icon(widget.icon, color: const Color(0xffa5a8b3), size: 18),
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
      cursor: SystemMouseCursors.click,
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      child: GestureDetector(
        onTap: onTap,
        child: Image.asset(asset, width: 264, height: 72, fit: BoxFit.contain),
      ),
    );
  }
}

class _YellowButton extends StatefulWidget {
  const _YellowButton({
    required this.onPressed,
    required this.child,
    this.textStyle,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final TextStyle? textStyle;

  @override
  State<_YellowButton> createState() => _YellowButtonState();
}

class _YellowButtonState extends State<_YellowButton> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final disabled = widget.onPressed == null;
    final color = disabled
        ? const Color(0xffe1e1e1)
        : _down
        ? _yellowActive
        : _hover
        ? _yellowHover
        : _yellow;
    return MouseRegion(
      cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() {
        _hover = false;
        _down = false;
      }),
      child: GestureDetector(
        onTapDown: disabled ? null : (_) => setState(() => _down = true),
        onTapUp: disabled ? null : (_) => setState(() => _down = false),
        onTapCancel: disabled ? null : () => setState(() => _down = false),
        onTap: widget.onPressed,
        child: Container(
          height: 40,
          constraints: const BoxConstraints(minWidth: 88),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(6),
          ),
          child: DefaultTextStyle(
            style: (widget.textStyle ?? const TextStyle(fontSize: 14)).copyWith(
              color: disabled ? const Color(0xff9f9f9f) : Colors.black,
              fontWeight: FontWeight.w400,
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _SecondaryButton extends StatelessWidget {
  const _SecondaryButton({required this.onPressed, required this.child});

  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        enabledMouseCursor: SystemMouseCursors.click,
        minimumSize: const Size(88, 40),
        foregroundColor: Colors.black,
        side: const BorderSide(color: Colors.black),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      child: child,
    );
  }
}

class _LinkText extends StatefulWidget {
  const _LinkText({
    required this.text,
    required this.onTap,
    this.color = _textSecondary,
  });

  final String text;
  final VoidCallback onTap;
  final Color color;

  @override
  State<_LinkText> createState() => _LinkTextState();
}

class _LinkTextState extends State<_LinkText> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Text(
          widget.text,
          style: TextStyle(
            color: _hover ? const Color(0xff3f3f3f) : widget.color,
            fontSize: 14,
            decoration: TextDecoration.underline,
          ),
        ),
      ),
    );
  }
}
