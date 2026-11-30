import 'dart:async';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'editor.dart';
import 'models.dart';
import 'services.dart';
import 'updates.dart';

const coralGreen = Color(0xFF246454);
const paper = Color(0xFFF6F5F0);

void showMessage(BuildContext context, Object message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message.toString()),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

class BlogApp extends StatelessWidget {
  const BlogApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'FmCoral 博客',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: coralGreen, surface: paper),
      scaffoldBackgroundColor: paper,
      appBarTheme: const AppBarTheme(
        backgroundColor: paper,
        scrolledUnderElevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFE2E5DC)),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 17,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: Colors.white,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
      ),
    ),
    home: const SessionGate(),
  );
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!),
              FilledButton(
                onPressed: () {
                  setState(() {
                    _error = null;
                    _loading = true;
                  });
                  _restore();
                },
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      );
    }
    if (_session == null) return LoginScreen(api: _api, onLogin: _accept);
    return HomeScreen(
      api: _api,
      drafts: _drafts!,
      user: Map<String, dynamic>.from(_session!['user'] as Map),
      onLogout: _logout,
    );
  }
}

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
  bool _busy = false, _visible = false;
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
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: coralGreen,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: const Icon(
                      Icons.edit_note_rounded,
                      color: Colors.white,
                      size: 40,
                    ),
                  ),
                  const SizedBox(height: 30),
                  const Text(
                    'FM CORAL  /  JOURNAL',
                    style: TextStyle(
                      color: coralGreen,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '随时记录，\n自在发布。',
                    style: TextStyle(
                      fontSize: 38,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                      letterSpacing: -1,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    '登录你的博客，让灵感成为下一篇文章。',
                    style: TextStyle(color: Color(0xFF6D756C), height: 1.7),
                  ),
                  const SizedBox(height: 32),
                  TextField(
                    controller: _name,
                    enabled: !_busy,
                    autofillHints: const [AutofillHints.username],
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: '用户名',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _password,
                    enabled: !_busy,
                    obscureText: !_visible,
                    autofillHints: const [AutofillHints.password],
                    onSubmitted: (_) => _login(),
                    decoration: InputDecoration(
                      labelText: '密码',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        tooltip: _visible ? '隐藏密码' : '显示密码',
                        onPressed: () => setState(() => _visible = !_visible),
                        icon: Icon(
                          _visible
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                      ),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: Color(0xFFAC3838)),
                      ),
                    ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _busy ? null : _login,
                      child: _busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('进入写作空间'),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Center(
                    child: Text(
                      'blog.fmcoral.com',
                      style: TextStyle(fontSize: 13, color: Color(0xFF7C857A)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.api,
    required this.drafts,
    required this.user,
    required this.onLogout,
  });
  final BlogApi api;
  final DraftStore drafts;
  final Map<String, dynamic> user;
  final Future<void> Function() onLogout;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _search = TextEditingController();
  final _updates = UpdateService();
  Timer? _debounce;
  int _tab = 0, _page = 0, _generation = 0;
  String _filter = 'all';
  List<Map<String, dynamic>> _posts = [];
  bool _loading = true, _more = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _checkUpdates(quiet: true),
    );
  }

  @override
  void dispose() {
    _search.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load({bool next = false}) async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = next ? _page + 1 : 1;
      final result = await widget.api.map(
        'posts',
        query: {'q': _search.text.trim(), 'status': _filter, 'page': page},
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        final items = (result['items'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _posts = next ? [..._posts, ...items] : items;
        _page = page;
        _more = result['hasMore'] as bool;
      });
    } catch (e) {
      if (mounted && generation == _generation) {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _open({Draft? draft, int? id}) async {
    try {
      if (draft == null && id != null) {
        final local = widget.drafts.forPost(id);
        if (local != null && (local.dirty || local.pending != null)) {
          if (!mounted) return;
          final resume = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('有未同步的本地草稿'),
              content: const Text('继续编辑本机内容，或打开服务器副本。本地草稿会保留在草稿箱。'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('打开服务器副本'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('继续本地草稿'),
                ),
              ],
            ),
          );
          if (resume == null) return;
          if (resume) draft = local;
        }
        draft ??= Draft()
          ..adopt(await widget.api.map('post', query: {'id': id}));
      }
      if (!mounted) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => EditorScreen(
            draft: draft ?? Draft(),
            api: widget.api,
            store: widget.drafts,
            loginOnly: widget.user['loginOnly'] == true,
          ),
        ),
      );
      if (mounted) _load();
    } catch (e) {
      if (mounted) showMessage(context, e);
    }
  }

  Future<void> _checkUpdates({bool quiet = false}) async {
    try {
      final release = await _updates.check();
      if (!mounted) return;
      if (release == null) {
        if (!quiet) showMessage(context, '当前已是最新版本');
        return;
      }
      await showUpdateDialog(context, _updates, release);
    } catch (e) {
      if (mounted && !quiet) showMessage(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text(
        'FmCoral',
        style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: -0.6),
      ),
      actions: [
        IconButton(
          tooltip: '打开博客',
          icon: const Icon(Icons.open_in_new_rounded),
          onPressed: () => launchUrl(
            Uri.parse('https://blog.fmcoral.com'),
            mode: LaunchMode.externalApplication,
          ),
        ),
        const SizedBox(width: 8),
      ],
    ),
    body: switch (_tab) {
      0 => _articles(),
      1 => _localDrafts(),
      _ => _settings(),
    },
    floatingActionButton: _tab == 2
        ? null
        : FloatingActionButton.extended(
            onPressed: () => _open(),
            backgroundColor: coralGreen,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add_rounded),
            label: const Text('写文章'),
          ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _tab,
      onDestinationSelected: (i) => setState(() => _tab = i),
      backgroundColor: paper,
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.article_outlined),
          selectedIcon: Icon(Icons.article_rounded),
          label: '文章',
        ),
        NavigationDestination(
          icon: Icon(Icons.inventory_2_outlined),
          selectedIcon: Icon(Icons.inventory_2_rounded),
          label: '本地草稿',
        ),
        NavigationDestination(icon: Icon(Icons.tune_rounded), label: '设置'),
      ],
    ),
  );
  Widget _articles() => RefreshIndicator(
    onRefresh: _load,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 100),
      children: [
        const Text(
          '你的文字，正在生长。',
          style: TextStyle(
            fontSize: 27,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.7,
          ),
        ),
        const SizedBox(height: 8),
        const Text('记录想法，也记录生活。', style: TextStyle(color: Color(0xFF6D756C))),
        const SizedBox(height: 24),
        TextField(
          controller: _search,
          decoration: const InputDecoration(
            hintText: '搜索文章标题',
            prefixIcon: Icon(Icons.search_rounded),
          ),
          onChanged: (_) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 400), _load);
          },
        ),
        const SizedBox(height: 18),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'all', label: Text('全部')),
            ButtonSegment(value: 'published', label: Text('已发布')),
            ButtonSegment(value: 'draft', label: Text('服务端草稿')),
          ],
          selected: {_filter},
          onSelectionChanged: (s) {
            setState(() => _filter = s.first);
            _load();
          },
        ),
        const SizedBox(height: 20),
        if (_error != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_error!),
                  TextButton.icon(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh),
                    label: const Text('重新加载'),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _tab = 1),
                    child: const Text('继续写本地草稿'),
                  ),
                ],
              ),
            ),
          ),
        if (_loading && _posts.isEmpty)
          const Padding(
            padding: EdgeInsets.all(48),
            child: Center(child: CircularProgressIndicator()),
          ),
        if (!_loading && _posts.isEmpty && _error == null)
          const EmptyState(
            icon: Icons.edit_note_rounded,
            title: '从一篇新文章开始',
            subtitle: '点右下角「写文章」，把灵感留下来。',
          ),
        ..._posts.map(
          (post) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => _open(id: (post['id'] as num).toInt()),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          StatusChip(
                            label: post['protected'] == true
                                ? '密码保护'
                                : visibilityLabels[post['status']] ??
                                      post['status'].toString(),
                          ),
                          if (post['hasRevision'] == true)
                            const Padding(
                              padding: EdgeInsets.only(left: 8),
                              child: Text(
                                '有草稿',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: coralGreen,
                                ),
                              ),
                            ),
                          const Spacer(),
                          Text(
                            displayDate(
                              DateTime.fromMillisecondsSinceEpoch(
                                (post['modified'] as num).toInt() * 1000,
                              ),
                            ),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF7C857A),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        post['title'] as String,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w600,
                          height: 1.45,
                        ),
                      ),
                      if ((post['excerpt'] as String).isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            post['excerpt'] as String,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF7C857A),
                              height: 1.65,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_more)
          OutlinedButton(
            onPressed: _loading ? null : () => _load(next: true),
            child: Text(_loading ? '加载中…' : '加载更多'),
          ),
      ],
    ),
  );
  Widget _localDrafts() => AnimatedBuilder(
    animation: widget.drafts,
    builder: (context, _) {
      final items = widget.drafts.items;
      return ListView(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 100),
        children: [
          const Text(
            '灵感暂存处',
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          const Text(
            '草稿保存在这台手机，离线也能继续写。',
            style: TextStyle(color: Color(0xFF6D756C)),
          ),
          const SizedBox(height: 24),
          if (items.isEmpty)
            const EmptyState(
              icon: Icons.inventory_2_outlined,
              title: '这里还没有草稿',
              subtitle: '写作内容会自动保存在这里。',
            ),
          ...items.map(
            (d) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10,
                  ),
                  title: Text(
                    d.title.isEmpty ? '未命名草稿' : d.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '${d.pending != null
                          ? '待确认同步'
                          : d.dirty
                          ? '仅本地保存'
                          : '已同步'} · ${displayDate(d.updated)}',
                    ),
                  ),
                  onTap: () => _open(draft: d),
                  trailing: IconButton(
                    tooltip: '删除本地草稿',
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () async {
                      final yes = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('删除本地草稿？'),
                          content: const Text('仅删除这台手机上的副本，服务器文章不受影响。'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('取消'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('删除'),
                            ),
                          ],
                        ),
                      );
                      if (yes == true) {
                        try {
                          await widget.drafts.remove(d.localId);
                        } catch (e) {
                          if (context.mounted) showMessage(context, e);
                        }
                      }
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
  Widget _settings() => ListView(
    padding: const EdgeInsets.all(22),
    children: [
      const Text(
        '写作空间',
        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 24),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Row(
            children: [
              const CircleAvatar(
                radius: 26,
                backgroundColor: Color(0xFFE8EFE7),
                child: Icon(Icons.person_outline, color: coralGreen),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.user['screenName'] as String,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    const Text(
                      'blog.fmcoral.com',
                      style: TextStyle(color: Color(0xFF7C857A)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      Card(
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.system_update_outlined),
              title: const Text('检查更新'),
              subtitle: FutureBuilder<PackageInfo>(
                future: PackageInfo.fromPlatform(),
                builder: (_, s) => Text('当前版本 ${s.data?.version ?? '…'}'),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _checkUpdates,
            ),
            const Divider(height: 1, indent: 56),
            ListTile(
              leading: const Icon(Icons.language_rounded),
              title: const Text('访问我的博客'),
              trailing: const Icon(Icons.open_in_new_rounded),
              onTap: () => launchUrl(
                Uri.parse('https://blog.fmcoral.com'),
                mode: LaunchMode.externalApplication,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 26),
      OutlinedButton.icon(
        icon: const Icon(Icons.logout_rounded),
        label: const Text('退出账号'),
        onPressed: () async {
          final yes = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('退出当前账号？'),
              content: const Text('本地草稿会保留，再次登录同一账号后可继续编辑。'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('退出'),
                ),
              ],
            ),
          );
          if (yes == true) {
            try {
              await widget.onLogout();
            } catch (e) {
              if (mounted) showMessage(context, e);
            }
          }
        },
      ),
      const SizedBox(height: 32),
      const Center(
        child: Text(
          'FM CORAL  /  WRITE YOUR DAYS',
          style: TextStyle(
            fontSize: 11,
            letterSpacing: 1.5,
            color: Color(0xFF8B9387),
          ),
        ),
      ),
    ],
  );
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label});
  final String label;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: const Color(0xFFEDF1E8),
      borderRadius: BorderRadius.circular(7),
    ),
    child: Text(
      label,
      style: const TextStyle(
        fontSize: 11,
        color: coralGreen,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });
  final IconData icon;
  final String title, subtitle;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 12),
    child: Column(
      children: [
        Icon(icon, size: 54, color: const Color(0xFF9DAE9A)),
        const SizedBox(height: 20),
        Text(
          title,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFF7C857A), height: 1.6),
        ),
      ],
    ),
  );
}
