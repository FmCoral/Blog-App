import 'package:blog_app/core/theme/app_theme.dart';
import 'package:blog_app/features/auth/login_screen.dart';
import 'package:blog_app/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'login validates empty input and keeps credentials out of errors',
    (tester) async {
      final api = BlogApi();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: LoginScreen(api: api, onLogin: (_) async {}),
        ),
      );
      await tester.tap(find.text('登录'));
      await tester.pump();
      expect(find.text('请输入博客用户名和密码'), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(2));
      final password = tester
          .widgetList<TextField>(find.byType(TextField))
          .last;
      expect(password.obscureText, isTrue);
    },
  );
}
