import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'core/glass/glass_shader.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // shader 失败只降级成模糊玻璃，不影响启动。
  await GlassShader.load();
  runApp(const BlogApp());
}
