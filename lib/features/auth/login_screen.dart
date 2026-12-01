import 'package:flutter/material.dart';

import '../../core/theme/app_tokens.dart';
import '../../services.dart';

/// 登录页：与 HUNAU-Booking 一致的大字品牌 + 极简表单。
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.api, required this.onLogin});

  final BlogApi api;
  final Future<void> Function(Map<String, dynamic>) onLogin;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _name = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _visible = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_busy) return;
    if (_name.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = '请输入博客用户名和密码');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onLogin(
        await widget.api.login(_name.text.trim(), _password.text),
      );
      _password.clear();
    } catch (e) {
      if (mounted) {
        setState(() => _error = _friendly(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendly(Object error) {
    if (error is ApiException && error.status == 0) {
      return '无法连接博客，请检查网络';
    }
    return error.toString();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final labelStyle = AppText.caption.copyWith(
      color: colors.textMuted,
      fontWeight: FontWeight.w500,
    );
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xxl,
              vertical: AppSpacing.xxl,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: AppSpacing.xxl),
                    Text(
                      'FM CORAL',
                      textAlign: TextAlign.center,
                      style: AppText.caption.copyWith(
                        color: colors.brandText,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 6,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      '记录，即刻发布。',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 26,
                        height: 1.3,
                        letterSpacing: -0.5,
                        fontWeight: FontWeight.w700,
                        color: colors.text,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      '登录 Typecho 博客，继续写你的文章。',
                      textAlign: TextAlign.center,
                      style: AppText.caption.copyWith(color: colors.textMuted),
                    ),
                    const SizedBox(height: 36),
                    Text('用户名', style: labelStyle),
                    const SizedBox(height: AppSpacing.sm),
                    TextField(
                      controller: _name,
                      enabled: !_busy,
                      autofillHints: const [AutofillHints.username],
                      textInputAction: TextInputAction.next,
                      style: AppText.body.copyWith(color: colors.text),
                      decoration: const InputDecoration(
                        hintText: '博客用户名',
                        prefixIcon: Icon(
                          Icons.person_outline_rounded,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text('密码', style: labelStyle),
                    const SizedBox(height: AppSpacing.sm),
                    TextField(
                      controller: _password,
                      enabled: !_busy,
                      obscureText: !_visible,
                      autofillHints: const [AutofillHints.password],
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _login(),
                      style: AppText.body.copyWith(color: colors.text),
                      decoration: InputDecoration(
                        hintText: '登录密码',
                        prefixIcon: const Icon(
                          Icons.lock_outline_rounded,
                          size: 20,
                        ),
                        suffixIcon: IconButton(
                          tooltip: _visible ? '隐藏密码' : '显示密码',
                          onPressed: () => setState(() => _visible = !_visible),
                          icon: Icon(
                            _visible
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.md),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              size: 16,
                              color: colors.danger,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _error!,
                                style: AppText.caption.copyWith(
                                  color: colors.danger,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: AppSpacing.xxl),
                    ElevatedButton(
                      onPressed: _busy ? null : _login,
                      child: _busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('登录'),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Text(
                      'blog.fmcoral.com',
                      textAlign: TextAlign.center,
                      style: AppText.caption.copyWith(
                        color: colors.textMuted,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
