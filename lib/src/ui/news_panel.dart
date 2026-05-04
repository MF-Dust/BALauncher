import 'package:flutter/material.dart';

import '../controller/launcher_controller.dart';
import '../models/launcher_models.dart';
import 'launcher_theme.dart';

class NewsPanel extends StatelessWidget {
  const NewsPanel({super.key, required this.controller});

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
        color: LauncherTheme.bgDarkPanel,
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
            child: Stack(
              children: [
                _TabBackgroundIndicator(
                  categories: categories,
                  selectedLabel: selectedLabel,
                ),
                ListView.builder(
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
                        child: AnimatedDefaultTextStyle(
                          duration: LauncherTheme.durationFast,
                          style: LauncherTheme.themeData.textTheme.labelMedium!.copyWith(
                            color: isSelected ? Colors.black : Colors.white,
                          ),
                          child: Text(
                            category.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final item in selectedCategory.items)
                      _NewsItemWidget(
                        title: item.title,
                        date: item.date,
                        linkUrl: item.linkUrl,
                        onTap: item.linkUrl.isEmpty
                            ? null
                            : () => controller.openExternalUrl(item.linkUrl),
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

class _TabBackgroundIndicator extends StatelessWidget {
  const _TabBackgroundIndicator({
    required this.categories,
    required this.selectedLabel,
  });

  final List<NewsCategory> categories;
  final String selectedLabel;

  @override
  Widget build(BuildContext context) {
    int selectedIndex = categories.indexWhere((c) => c.label == selectedLabel);
    if (selectedIndex < 0) selectedIndex = 0;

    // Approximate width of each tab. In a real app we'd measure them,
    // but for simplicity here we assume they are roughly equal or we just position by index.
    // Given the previous code had `padding: horizontal 20` and text width, let's assume ~72px per tab.
    const double tabWidth = 72.0;

    return AnimatedPositioned(
      duration: LauncherTheme.durationNormal,
      curve: Curves.easeOutCubic,
      left: selectedIndex * tabWidth,
      top: 0,
      bottom: 0,
      width: tabWidth,
      child: Container(
        decoration: BoxDecoration(
          color: LauncherTheme.secondaryActive,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );
  }
}

class _NewsItemWidget extends StatefulWidget {
  const _NewsItemWidget({
    required this.title,
    required this.date,
    required this.linkUrl,
    required this.onTap,
  });

  final String title;
  final String date;
  final String linkUrl;
  final VoidCallback? onTap;

  @override
  State<_NewsItemWidget> createState() => _NewsItemWidgetState();
}

class _NewsItemWidgetState extends State<_NewsItemWidget> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: widget.onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: LauncherTheme.durationFast,
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            color: _hover ? Colors.white.withValues(alpha: 0.1) : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: AnimatedDefaultTextStyle(
                  duration: LauncherTheme.durationFast,
                  style: LauncherTheme.themeData.textTheme.bodyMedium!.copyWith(
                    color: _hover ? LauncherTheme.secondaryHover : Colors.white,
                  ),
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              SizedBox(
                width: 80,
                child: Text(
                  widget.date,
                  textAlign: TextAlign.right,
                  style: LauncherTheme.textNum.copyWith(
                    color: Colors.white.withValues(alpha: 0.6),
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
