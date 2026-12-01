import 'package:flutter/material.dart';

/// 液态玻璃参数集。
///
/// Flutter 的 [BackdropFilter] 只能模糊，没有 iOS 的 vibrancy + 折射，
/// 因此用「背景增饱和提亮 + 上亮下暗的渐变填充 + 亮暗双描边 + 双层阴影」
/// 撑起玻璃质感；[GlassOptics] 额外走 fragment shader 做真实折射。
@immutable
class GlassSpec {
  const GlassSpec({
    required this.blurSigma,
    required this.vibrancy,
    required this.brightness,
    required this.tint,
    required this.tintOpacity,
    required this.highlightOpacity,
    required this.borderOpacity,
    required this.shadowOpacity,
    required this.shadowBlur,
    required this.shadowOffset,
    required this.ambientShadowOpacity,
    required this.innerShadowOpacity,
    required this.innerShadowSigma,
    required this.sheenOpacity,
  });

  /// 背景模糊强度（逻辑像素）。默认 16，超过 24 在低端机明显掉帧。
  final double blurSigma;

  /// 背景饱和度增益，模拟 iOS 玻璃的 vibrancy。1.0 表示不处理。
  final double vibrancy;

  /// 背景亮度偏移（-1~1），浅色玻璃下提亮背景让底下的内容更通透。
  final double brightness;

  /// 玻璃底色，浅色用白、深色用近黑。
  final Color tint;

  /// 顶部填充不透明度，向下会衰减到约一半，形成上亮下暗的厚度感。
  final double tintOpacity;

  /// 亮描边（左上受光）不透明度。
  final double highlightOpacity;

  /// 暗描边（右下背光）不透明度，浅色背景下勾勒轮廓。
  final double borderOpacity;

  /// 主阴影（落地投影）不透明度与模糊半径。
  final double shadowOpacity;
  final double shadowBlur;
  final Offset shadowOffset;

  /// 环境阴影，紧贴玻璃边缘的一圈柔光，增加悬浮感。
  final double ambientShadowOpacity;

  /// 内阴影：沿内边缘向内的暗部，模拟玻璃厚度。
  final double innerShadowOpacity;
  final double innerShadowSigma;

  /// 对角光晕强度。
  final double sheenOpacity;

  static const GlassSpec light = GlassSpec(
    blurSigma: 16,
    vibrancy: 1.3,
    brightness: 0.03,
    tint: Color(0xFFFFFFFF),
    tintOpacity: 0.52,
    highlightOpacity: 0.55,
    borderOpacity: 0.06,
    shadowOpacity: 0.12,
    shadowBlur: 26,
    shadowOffset: Offset(0, 10),
    ambientShadowOpacity: 0.05,
    innerShadowOpacity: 0.10,
    innerShadowSigma: 6,
    sheenOpacity: 0.22,
  );

  static const GlassSpec dark = GlassSpec(
    blurSigma: 16,
    vibrancy: 1.15,
    brightness: -0.02,
    tint: Color(0xFF1E1E1E),
    tintOpacity: 0.50,
    highlightOpacity: 0.26,
    borderOpacity: 0.18,
    shadowOpacity: 0.38,
    shadowBlur: 26,
    shadowOffset: Offset(0, 10),
    ambientShadowOpacity: 0.18,
    innerShadowOpacity: 0.22,
    innerShadowSigma: 6,
    sheenOpacity: 0.12,
  );

  /// 按当前主题亮度取默认参数。
  static GlassSpec of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;

  GlassSpec copyWith({
    double? blurSigma,
    double? vibrancy,
    double? brightness,
    Color? tint,
    double? tintOpacity,
    double? highlightOpacity,
    double? borderOpacity,
    double? shadowOpacity,
    double? shadowBlur,
    Offset? shadowOffset,
    double? ambientShadowOpacity,
    double? innerShadowOpacity,
    double? innerShadowSigma,
    double? sheenOpacity,
  }) {
    return GlassSpec(
      blurSigma: blurSigma ?? this.blurSigma,
      vibrancy: vibrancy ?? this.vibrancy,
      brightness: brightness ?? this.brightness,
      tint: tint ?? this.tint,
      tintOpacity: tintOpacity ?? this.tintOpacity,
      highlightOpacity: highlightOpacity ?? this.highlightOpacity,
      borderOpacity: borderOpacity ?? this.borderOpacity,
      shadowOpacity: shadowOpacity ?? this.shadowOpacity,
      shadowBlur: shadowBlur ?? this.shadowBlur,
      shadowOffset: shadowOffset ?? this.shadowOffset,
      ambientShadowOpacity: ambientShadowOpacity ?? this.ambientShadowOpacity,
      innerShadowOpacity: innerShadowOpacity ?? this.innerShadowOpacity,
      innerShadowSigma: innerShadowSigma ?? this.innerShadowSigma,
      sheenOpacity: sheenOpacity ?? this.sheenOpacity,
    );
  }
}

/// 按压与状态动画的统一节奏。
class GlassMotion {
  const GlassMotion._();

  static const Duration press = Duration(milliseconds: 160);
  static const Duration release = Duration(milliseconds: 280);
  static const Duration state = Duration(milliseconds: 220);

  /// 按下时的缩放。
  static const double pressedScale = 0.97;

  /// 按下时高光/阴影的增量，与 [press] 进度线性相乘。
  static const double pressHighlightDelta = 0.20;
  static const double pressShadowDelta = 0.22;
  static const double pressInnerShadowDelta = 0.12;
}
