import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import 'glass_tokens.dart';
import 'liquid_glass.dart';

/// 小尺寸按钮用实心白面，不走背景模糊：44dp 的玻璃在真机上会露出
/// 半透明填充和投影的接缝，反而显得脏。
GlassSpec _buttonSpec(BuildContext context, GlassSpec? override) {
  if (override != null) return override;
  final dark = Theme.of(context).brightness == Brightness.dark;
  return GlassSpec.of(context).copyWith(
    tint: dark ? const Color(0xFF1D2027) : Colors.white,
    tintOpacity: 1,
    highlightOpacity: 0,
    borderOpacity: dark ? 0.10 : 0.06,
    shadowOpacity: 0.05,
    shadowBlur: 12,
    shadowOffset: const Offset(0, 3),
    ambientShadowOpacity: 0,
    innerShadowOpacity: 0,
    sheenOpacity: 0,
  );
}

/// 玻璃图标按钮：44×44，圆角 12，可带轻提示。
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.tooltip,
    this.size = 44,
    this.iconSize = 22,
    this.color,
    this.spec,
    this.badge,
    this.circular = false,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final double size;
  final double iconSize;
  final Color? color;
  final GlassSpec? spec;
  final Widget? badge;
  final bool circular;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget button = LiquidGlass(
      spec: _buttonSpec(context, spec),
      enableBlur: false,
      borderRadius: BorderRadius.circular(
        circular ? size / 2 : AppRadius.inner,
      ),
      width: size,
      height: size,
      onTap: onTap,
      // LiquidGlass 里非定位子组件会落在左上角，这里撑满再居中。
      child: SizedBox.expand(
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(icon, size: iconSize, color: color ?? colors.text),
            if (badge != null) Positioned(top: 8, right: 8, child: badge!),
          ],
        ),
      ),
    );
    if (tooltip != null) {
      button = Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}

/// 玻璃文字按钮：胶囊，常用于次要操作。
class GlassButton extends StatelessWidget {
  const GlassButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.height = 40,
    this.color,
    this.spec,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final double height;
  final Color? color;
  final GlassSpec? spec;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fg = color ?? colors.text;
    return LiquidGlass(
      spec: _buttonSpec(context, spec),
      enableBlur: false,
      borderRadius: BorderRadius.circular(height / 2),
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      height: height,
      child: SizedBox.expand(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: fg),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: AppText.caption.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
