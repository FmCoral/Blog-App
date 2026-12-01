#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

// 引擎自动写入：被滤镜处理的背景纹理尺寸（设备像素）。请勿在 Dart 侧赋值。
uniform vec2 uSize;

// 玻璃在纹理里的位置与尺寸（设备像素）。引擎给的是整屏背景，光凭 uSize
// 推不出胶囊在哪，所以由 Dart 侧量出全局位置传进来。
uniform vec2 uOrigin;
uniform vec2 uShapeSize;

// —— 形状 ——
uniform float uRadius;      // 圆角半径，px
uniform float uBevel;       // 斜面宽度，px：边缘折射向内衰减的深度
uniform float uRefraction;  // 边缘最大折射位移，px（正数向玻璃内侧弯）
uniform float uDispersion;  // 色散强度：红蓝取样位移的比例
uniform float uFrost;       // 霜化取样半径，px

// —— 着色 ——
uniform vec4 uTint;   // 玻璃底色，直通 alpha
uniform vec4 uLight;  // 顶部受光、底部受光、细边高光、底部内阴影
uniform float uHairline;  // 细边宽度，px

// 细边压暗：浅色背景上只有暗边才能把轮廓勾出来。
uniform float uHairlineDark;

// 调试：>0.5 时输出纹素坐标，用来核对引擎给的坐标系与 y 朝向。
uniform float uDebug;

uniform sampler2D uTexture;

out vec4 fragColor;

// 圆角矩形有向距离：内部为负，外部为正。
float sdRoundRect(vec2 p, vec2 halfSize, float r) {
  vec2 q = abs(p) - halfSize + r;
  return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

// 按像素坐标取样；GLES 后端的纹理是自下而上的，需要翻转 y。
vec3 sampleAt(vec2 px) {
  vec2 uv = px / uSize;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(uTexture, clamp(uv, vec2(0.0), vec2(1.0))).rgb;
}

// 两环 16 点的霜化平均：radius 约等于等效高斯 sigma。
vec3 frostAt(vec2 px, float radius) {
  if (radius < 0.5) {
    return sampleAt(px);
  }
  vec3 sum = sampleAt(px);
  float weight = 1.0;
  for (int i = 0; i < 8; i++) {
    float a = float(i) * 0.7853982;
    sum += sampleAt(px + vec2(cos(a), sin(a)) * radius);
    weight += 1.0;
  }
  for (int i = 0; i < 8; i++) {
    float a = float(i) * 0.7853982 + 0.3926991;
    sum += sampleAt(px + vec2(cos(a), sin(a)) * radius * 2.0) * 0.6;
    weight += 0.6;
  }
  return sum / weight;
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 local = frag - uOrigin;
  if (uDebug > 0.5) {
    // 调试：形状中心为 (0.5,0.5)，四周按到边的比例渐变，越界处为纯色。
    fragColor = vec4(local.x / uShapeSize.x, local.y / uShapeSize.y, 0.0, 1.0);
    return;
  }
  vec2 halfSize = uShapeSize * 0.5;
  vec2 p = local - halfSize;
  float radius = min(uRadius, min(halfSize.x, halfSize.y));
  float distance = sdRoundRect(p, halfSize, radius);
  float inside = -distance;

  // 边缘法线：SDF 的数值梯度，指向玻璃外侧。
  float e = 1.0;
  vec2 normal = normalize(
    vec2(
      sdRoundRect(p + vec2(e, 0.0), halfSize, radius) -
        sdRoundRect(p - vec2(e, 0.0), halfSize, radius),
      sdRoundRect(p + vec2(0.0, e), halfSize, radius) -
        sdRoundRect(p - vec2(0.0, e), halfSize, radius)
    ) +
    vec2(1e-6)
  );

  // 斜面：0 在玻璃边缘，1 在斜面以内的平面区。
  float bevel = max(uBevel, 0.001);
  float band = clamp(inside / bevel, 0.0, 1.0);
  // 越靠边弯得越狠，向内迅速收平——这就是「厚玻璃把背后压弯」的来源。
  float bend = uRefraction * pow(1.0 - band, 2.0);

  vec2 base = frag + normal * bend;
  vec3 color = frostAt(base, uFrost);

  // 色散：红、蓝在折射方向上错开，边缘出现彩色反光。
  // 按亮度衰减：纯白背景下错开只会出现难看的青色毛边，只有真正有内容的地方才该有色散。
  if (uDispersion > 0.001 && abs(bend) > 0.001) {
    float lum = dot(color, vec3(0.299, 0.587, 0.114));
    float detail = 1.0 - clamp(lum, 0.0, 1.0);
    vec2 spread =
        normal * (bend * uDispersion + 0.5 * uDispersion) * detail;
    color = vec3(
      sampleAt(base + spread).r,
      color.g,
      sampleAt(base - spread).b
    );
  }

  // 底色：玻璃本身的薄雾，不是纯白片。
  color = mix(color, uTint.rgb, uTint.a);

  float up = clamp(-normal.y, 0.0, 1.0);
  float down = clamp(normal.y, 0.0, 1.0);

  // 斜面受光：顶部一条亮带，底部反射地面的一点微光。
  float brace = 1.0 - smoothstep(0.0, bevel, inside);
  color += vec3(uLight.x * brace * (0.25 + 0.75 * up));
  color += vec3(uLight.y * brace * down);

  // 底部内阴影：玻璃下沿更厚，压暗一点做出厚度。
  color *= 1.0 - uLight.w * brace * down;

  // 细边：上沿亮、下沿暗。浅色背景上靠这条线勾出玻璃轮廓。
  float hairline = 1.0 - smoothstep(0.0, max(uHairline, 0.5), inside);
  color += vec3(uLight.z * hairline * (0.2 + 0.8 * up));
  color *= 1.0 - uHairlineDark * hairline * (0.3 + 0.7 * down);

  fragColor = vec4(color, 1.0);
}
