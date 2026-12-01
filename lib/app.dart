import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/theme/app_theme.dart';
import 'features/auth/login_screen.dart';
import 'features/shell/home_shell.dart';
import 'services.dart';

class BlogApp extends StatelessWidget {
  const BlogApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FmCoral 博客',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      builder: (context, child) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
            statusBarBrightness: dark ? Brightness.dark : Brightness.light,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarDividerColor: Colors.transparent,
            systemNavigationBarIconBrightness: dark
                ? Brightness.light
                : Brightness.dark,
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const SessionGate(),
    );
  }
}

class SessionGate extends StatefulWidget {
  const SessionGate({super.key});

  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> {
  final _sessions = SessionStore();
  final _api = BlogApi();
  Map<String, dynamic>? _session;
  DraftStore? _drafts;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final session = await _sessions.read();
      if (session != null) {
        _api.token = session['token'] as String;
        try {
          session['user'] = await _api.map('me');
        } on ApiException catch (e) {
          if ([401, 403].contains(e.status)) {
            await _sessions.clear();
            _api.token = null;
            if (mounted) setState(() => _loading = false);
            return;
          }
        }
        await _accept(session);
      }
    } catch (_) {
      _error = '暂时无法读取本机数据，请重试';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _accept(Map<String, dynamic> session) async {
    final drafts = await DraftStore.open(
      ((session['user'] as Map)['id'] as num).toInt(),
    );
    await _sessions.save(session);
    _api.token = session['token'] as String;
    if (mounted) {
      setState(() {
        _session = session;
        _drafts = drafts;
        _loading = false;
        _error = null;
      });
    }
  }

  Future<void> _logout() async {
    try {
      await _api.call('logout', body: {});
    } catch (_) {
      /* Sign-out also works offline. */
    }
    await _sessions.clear();
    _api.token = null;
    if (mounted) {
      setState(() {
        _session = null;
        _drafts = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 20),
                SizedBox(
                  width: 160,
                  child: FilledButton(
                    onPressed: () {
                      setState(() {
                        _error = null;
                        _loading = true;
                      });
                      _restore();
                    },
                    child: const Text('重试'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (_session == null) return LoginScreen(api: _api, onLogin: _accept);
    return HomeShell(
      api: _api,
      drafts: _drafts!,
      user: Map<String, dynamic>.from(_session!['user'] as Map),
      onLogout: _logout,
    );
  }
}
