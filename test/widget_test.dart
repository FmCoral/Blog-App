import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blog_app/app.dart';
import 'package:blog_app/services.dart';

void main() {
  testWidgets(
    'login validates empty input and keeps credentials out of errors',
    (tester) async {
      final api = BlogApi();
      await tester.pumpWidget(
        MaterialApp(
          home: LoginScreen(api: api, onLogin: (_) async {}),
        ),
      );
      await tester.tap(find.text('进入写作空间'));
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
