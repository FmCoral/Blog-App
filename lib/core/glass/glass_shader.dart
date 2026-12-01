import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// 玻璃折射滤镜（`shaders/glass.frag`）。
///
/// 把背景像素按圆角斜面弯曲、再错开红蓝做出色散。Flutter 没有内置折射滤镜，
/// 但 `ImageFilter.shader` 能把 [BackdropFilter] 拿到的背景交给自定义 fragment
/// shader 采样，效果等价，只是少了整层抓帧的开销。
///
/// 引擎会把输入纹理的尺寸写进 shader 的第一个 `vec2`，并自动把背景绑定到
/// 第一个 `sampler2D`，因此 Dart 侧只写下标 2 之后的 uniform。
class GlassShader {
  const GlassShader._();

  static const String _asset = 'shaders/glass.frag';

  /// 排查用：打开后玻璃不画折射，只输出纹素坐标。
  static bool debugCoordinates = false;

  static ui.FragmentProgram? _program;
  static bool _failed = false;

  /// 在 `runApp` 之前调用一次；失败只降级、不抛异常。
  static Future<void> load() async {
    if (_program != null || _failed) return;
    try {
      _program = await ui.FragmentProgram.fromAsset(_asset);
    } catch (_) {
      _failed = true;
    }
  }

  /// 当前设备是否能用 shader 折射（需要 Impeller）。
  static bool get isAvailable =>
      _program != null && ui.ImageFilter.isShaderFilterSupported;

  /// 造一块可复用的 shader；同一块玻璃只创建一次，改参数时重写 uniform。
  static ui.FragmentShader? createShader() {
    final program = _program;
    if (program == null || !ui.ImageFilter.isShaderFilterSupported) {
      return null;
    }
    return program.fragmentShader();
  }

  /// 写入形状/光学参数并返回滤镜。长度单位是逻辑像素，内部乘 [dpr]。
  ///
  /// [origin] 与 [size] 是玻璃在屏幕上的位置和尺寸（逻辑像素）：引擎交给
  /// shader 的是整屏背景，必须靠这两个值把圆角形状放到正确的地方。
  static ui.ImageFilter filter({
    required ui.FragmentShader shader,
    required double dpr,
    required Offset origin,
    required Size size,
    required double radius,
    required double bevel,
    required double refraction,
    required double dispersion,
    required double frost,
    required Color tint,
    required double tintOpacity,
    required double topLight,
    required double bottomLight,
    required double hairlineLight,
    required double innerShadow,
    required double hairlineWidth,
    required double hairlineDark,
    double debug = 0,
  }) {
    // 下标 0/1 是引擎写入的纹理尺寸，不能覆盖。
    shader.setFloat(2, origin.dx * dpr);
    shader.setFloat(3, origin.dy * dpr);
    shader.setFloat(4, size.width * dpr);
    shader.setFloat(5, size.height * dpr);

    shader.setFloat(6, radius * dpr);
    shader.setFloat(7, bevel * dpr);
    shader.setFloat(8, refraction * dpr);
    shader.setFloat(9, dispersion);
    shader.setFloat(10, frost * dpr);

    shader.setFloat(11, tint.r);
    shader.setFloat(12, tint.g);
    shader.setFloat(13, tint.b);
    shader.setFloat(14, tintOpacity);

    shader.setFloat(15, topLight);
    shader.setFloat(16, bottomLight);
    shader.setFloat(17, hairlineLight);
    shader.setFloat(18, innerShadow);
    shader.setFloat(19, hairlineWidth * dpr);
    shader.setFloat(20, hairlineDark);
    shader.setFloat(21, debug);

    return ui.ImageFilter.shader(shader);
  }
}

/// 玻璃光学参数：交给 shader 的斜面与镜边。
@immutable
class GlassOptics {
  const GlassOptics({
    this.bevel = 18,
    this.refraction = 12,
    this.dispersion = 0.4,
    this.frost = 10,
    this.tint = const Color(0xFFF4F4F4),
    this.tintOpacity = 0.42,
    this.topLight = 0.30,
    this.bottomLight = 0.06,
    this.hairlineLight = 0.55,
    this.hairlineDark = 0.08,
    this.innerShadow = 0.10,
    this.hairlineWidth = 1.0,
  });

  /// 斜面宽度：边缘向内多少像素内发生弯曲。
  final double bevel;

  /// 边缘最大折射位移，越大背景被压得越狠。
  final double refraction;

  /// 色散强度，取折射位移的比例。
  final double dispersion;

  /// 霜化取样半径（等效高斯 sigma）。
  final double frost;

  /// 玻璃底色与不透明度。
  final Color tint;
  final double tintOpacity;

  /// 斜面受光：顶部、底部。
  final double topLight;
  final double bottomLight;

  /// 最外圈细边高光。
  final double hairlineLight;
  final double hairlineWidth;

  /// 细边压暗：浅色背景上靠暗边勾轮廓。
  final double hairlineDark;

  /// 底部内阴影，做出厚度。
  final double innerShadow;
}
