import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import 'glass_shader.dart';
import 'glass_tokens.dart';
import 'liquid_glass.dart';

/// 底部导航项。
class GlassNavItem {
  const GlassNavItem({
    required this.icon,
    required this.label,
    this.activeIcon,
  });

  final IconData icon;
  final IconData? activeIcon;
  final String label;
}

/// 悬浮胶囊玻璃底栏。
///
/// 整条玻璃胶囊 + 一个随选中项滑动的高光「镜头」，按下时整条下压、
/// 图标回弹并触发轻震动。
class GlassBottomNav extends StatefulWidget {
  const GlassBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
    this.spec,
    this.margin = const EdgeInsets.fromLTRB(20, 0, 20, 12),
    this.itemWidth = 100,
  });

  final List<GlassNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final GlassSpec? spec;
  final EdgeInsets margin;

  /// 单个导航项的宽度；胶囊总宽 = 项数 × 该值，超出可用宽度时收缩。
  final double itemWidth;

  /// 底栏本体加默认下边距占用的高度，不含系统安全区。
  ///
  /// 可滚动页面给内容底部预留
  /// `MediaQuery.paddingOf(context).bottom + GlassBottomNav.contentInset`。
  static const double contentInset = 98;

  static const double _barHeight = 68;
  static const double _barPadding = 4;

  @override
  State<GlassBottomNav> createState() => _GlassBottomNavState();
}

class _GlassBottomNavState extends State<GlassBottomNav>
    with SingleTickerProviderStateMixin {
  bool _pressed = false;

  /// 切页果冻：0→1 期间做一段衰减振荡，整条胶囊先横向拉长、纵向压扁，
  /// 再回弹到位。
  late final AnimationController _jelly = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    value: 1,
  );

  @override
  void didUpdateWidget(GlassBottomNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      _jelly.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _jelly.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final glassSpec =
        widget.spec ??
        GlassSpec.of(context).copyWith(
          blurSigma: 30,
          vibrancy: 1.5,
          tintOpacity: 0,
          highlightOpacity: 0,
          borderOpacity: 0,
          shadowOpacity: dark ? 0 : 0.10,
          shadowBlur: 22,
          shadowOffset: const Offset(0, 8),
          ambientShadowOpacity: dark ? 0 : 0.04,
          innerShadowOpacity: 0,
          innerShadowSigma: 4,
          sheenOpacity: 0,
        );

    return SafeArea(
      top: false,
      minimum: widget.margin,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // 按项数收紧宽度：只放得下实际需要的那几格，最宽不超过可用宽度。
          final natural =
              widget.items.length * widget.itemWidth +
              GlassBottomNav._barPadding * 2;
          final width = natural < constraints.maxWidth
              ? natural
              : constraints.maxWidth;
          return Align(
            alignment: Alignment.center,
            heightFactor: 1,
            child: AnimatedScale(
              scale: _pressed ? 0.975 : 1,
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              child: AnimatedBuilder(
                animation: _jelly,
                builder: (context, child) {
                  final t = _jelly.value;
                  // 衰减振荡：sin 三个半周期，振幅按 (1-t) 收敛。
                  final k = math.sin(t * math.pi * 3) * (1 - t) * 0.05;
                  return Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.diagonal3Values(1 + k, 1 - k, 1),
                    child: child,
                  );
                },
                child: SizedBox(
                  width: width,
                  child: LiquidGlass(
                    spec: glassSpec,
                    // 整条底栏交给 shader 折射背景，而不是只做模糊。
                    optics: GlassOptics(
                      bevel: 18,
                      refraction: 12,
                      dispersion: 0,
                      frost: 14,
                      // 暗色下换成比页面略亮的深灰，并改用亮细边；
                      // 浅色下是白色 + 暗细边。
                      tint: dark ? const Color(0xFF313238) : Colors.white,
                      tintOpacity: dark ? 0.93 : 0.85,
                      topLight: 0,
                      bottomLight: 0,
                      hairlineLight: dark ? 0.05 : 0,
                      hairlineDark: dark ? 0 : 0.05,
                      innerShadow: 0,
                    ),
                    // 必须是高度的一半：给 999 会被 Skia 按 x/y 分别缩放成椭圆角。
                    borderRadius: BorderRadius.circular(
                      GlassBottomNav._barHeight / 2,
                    ),
                    padding: const EdgeInsets.all(GlassBottomNav._barPadding),
                    height: GlassBottomNav._barHeight,
                    child: Stack(
                      children: [
                        // 选中镜头：跟随选中项滑动，带一点回弹。
                        _SlidingLens(
                          index: widget.currentIndex,
                          count: widget.items.length,
                        ),
                        // 必须撑满整格，避免文字整体偏上。
                        Positioned.fill(
                          child: Row(
                            children: [
                              for (var i = 0; i < widget.items.length; i++)
                                Expanded(
                                  child: _GlassNavTab(
                                    item: widget.items[i],
                                    selected: i == widget.currentIndex,
                                    onTap: () => widget.onTap(i),
                                    onPressedChanged: (pressed) {
                                      if (_pressed != pressed) {
                                        setState(() => _pressed = pressed);
                                      }
                                    },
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
            ),
          );
        },
      ),
    );
  }
}

/// 玻璃镜头：中性白色药丸，横向弹性滑动。
class _SlidingLens extends StatefulWidget {
  const _SlidingLens({required this.index, required this.count});

  final int index;
  final int count;

  @override
  State<_SlidingLens> createState() => _SlidingLensState();
}

class _SlidingLensState extends State<_SlidingLens>
    with SingleTickerProviderStateMixin {
  late final AnimationController _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 480),
    value: 1,
  );
  late int _from = widget.index;

  @override
  void didUpdateWidget(_SlidingLens oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _from = oldWidget.index;
      _move.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cell = constraints.maxWidth / widget.count;
        return AnimatedBuilder(
          animation: _move,
          builder: (context, _) {
            final t = _move.value;
            // 果冻感：位置用过冲曲线（超出目标再弹回），
            // 滑动途中把药丸横向拉长，落位后再收回原宽。
            final eased = Curves.easeOutBack.transform(t);
            final pos = _from + (widget.index - _from) * eased;
            final stretch = math.sin(math.pi * t) * 16;
            final width = cell - 12 + stretch;
            return Stack(
              // 药丸滑动时会拉长并过冲，放开裁剪，交给外层胶囊的圆角去收。
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: (pos + 0.5) * cell - width / 2,
                  top: 0,
                  bottom: 0,
                  width: width,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      // 圆角取栏内高度的一半（30dp）才是真正的胶囊端。
                      borderRadius: BorderRadius.circular(
                        (GlassBottomNav._barHeight -
                                GlassBottomNav._barPadding * 2) /
                            2,
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: dark
                            ? const [Color(0xFF3E3F44), Color(0xFF3A3B40)]
                            : const [Color(0xFFEAEAEC), Color(0xFFE0E0E4)],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _GlassNavTab extends StatefulWidget {
  const _GlassNavTab({
    required this.item,
    required this.selected,
    required this.onTap,
    required this.onPressedChanged,
  });

  final GlassNavItem item;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<bool> onPressedChanged;

  @override
  State<_GlassNavTab> createState() => _GlassNavTabState();
}

class _GlassNavTabState extends State<_GlassNavTab> {
  bool _down = false;

  void _setDown(bool down) {
    if (_down == down) return;
    setState(() => _down = down);
    widget.onPressedChanged(down);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // 选中态用品牌绿，在白色胶囊上更清爽。
    final color = widget.selected ? colors.brand : colors.textMuted;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setDown(true),
      onTapUp: (_) => _setDown(false),
      onTapCancel: () => _setDown(false),
      onTap: () {
        HapticFeedback.selectionClick();
        widget.onTap();
      },
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedScale(
            scale: _down ? 1.14 : 1,
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOutCubic,
            child: Icon(
              widget.selected
                  ? (widget.item.activeIcon ?? widget.item.icon)
                  : widget.item.icon,
              size: 26,
              color: color,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            widget.item.label,
            style: TextStyle(
              fontSize: 10,
              height: 1.15,
              fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
