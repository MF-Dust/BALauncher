import 'dart:async';

import 'package:flutter/material.dart';

import '../controller/launcher_controller.dart';
import 'launcher_theme.dart';

class BannerCarousel extends StatefulWidget {
  const BannerCarousel({super.key, required this.controller});

  final LauncherController controller;

  @override
  State<BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<BannerCarousel> {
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
  void didUpdateWidget(covariant BannerCarousel oldWidget) {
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
      duration: LauncherTheme.durationSlow,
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
                          loadingBuilder: (context, child, loadingProgress) {
                            if (loadingProgress == null) return child;
                            return _ShimmerPlaceholder();
                          },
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
            if (banners.length > 1) ...[
              _BannerNavButton(left: true, onTap: () => _go(-1), visible: _hover),
              _BannerNavButton(left: false, onTap: () => _go(1), visible: _hover),
              Positioned(
                bottom: 8,
                left: 0,
                right: 0,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    banners.length,
                    (index) => AnimatedContainer(
                      duration: LauncherTheme.durationFast,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: _currentPage == index ? 16 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: _currentPage == index
                            ? LauncherTheme.secondary
                            : Colors.white.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(3),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 2,
                            offset: Offset(0, 1),
                          )
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BannerNavButton extends StatelessWidget {
  const _BannerNavButton({required this.left, required this.onTap, required this.visible});

  final bool left;
  final VoidCallback onTap;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left ? 0 : null,
      right: left ? null : 0,
      top: 0,
      bottom: 0,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1.0 : 0.0,
          duration: LauncherTheme.durationFast,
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
        ),
      ),
    );
  }
}

class _ShimmerPlaceholder extends StatefulWidget {
  @override
  State<_ShimmerPlaceholder> createState() => _ShimmerPlaceholderState();
}

class _ShimmerPlaceholderState extends State<_ShimmerPlaceholder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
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
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              stops: [
                _controller.value - 0.3,
                _controller.value,
                _controller.value + 0.3,
              ],
              colors: const [
                Color(0xffeeeeee),
                Color(0xfff5f5f5),
                Color(0xffeeeeee),
              ],
            ),
          ),
        );
      },
    );
  }
}
