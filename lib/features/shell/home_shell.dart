import 'package:flutter/material.dart';

import '../../core/glass/glass.dart';
import '../../core/widgets/app_widgets.dart';
import '../../editor.dart';
import '../../models.dart';
import '../../services.dart';
import '../../updates.dart';
import '../articles/articles_tab.dart';
import '../drafts/drafts_tab.dart';
import '../home/home_tab.dart';
import '../settings/settings_tab.dart';
import '../updates/update_screen.dart';

/// 主壳：三页内容 + 悬浮流体玻璃底部导航。
class HomeShell extends StatefulWidget {
  const HomeShell({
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
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  final _pages = PageController();
  final _updates = UpdateService();
  int _index = 0;
  int _revision = 0;

  /// 编辑器盖在首页上时，首页也算不在前台（长时间写作时网页不必常驻）。
  bool _editing = false;

  /// App 退到后台（切走应用、锁屏）时首页同样不在前台。
  bool _background = false;

  static const _items = <GlassNavItem>[
    GlassNavItem(
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: '首页',
    ),
    GlassNavItem(
      icon: Icons.article_outlined,
      activeIcon: Icons.article_rounded,
      label: '文章',
    ),
    GlassNavItem(
      icon: Icons.inventory_2_outlined,
      activeIcon: Icons.inventory_2_rounded,
      label: '草稿',
    ),
    GlassNavItem(
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings_rounded,
      label: '设置',
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkUpdates());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pages.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final background = state != AppLifecycleState.resumed;
    if (background != _background) setState(() => _background = background);
  }

  void _goTo(int index) {
    if (index == _index) return;
    setState(() => _index = index);
    // 直接跳页：animateToPage 会途经中间页触发 onPageChanged，
    // 让选中胶囊先漂到中间再折返。过渡动画交给底栏镜头。
    _pages.jumpToPage(index);
  }

  bool _opening = false;

  Future<void> _open({Draft? draft, int? id}) async {
    if (_opening) return;
    _opening = true;
    try {
      // 先收起键盘，返回首页时搜索框不会重新获得焦点。
      FocusManager.instance.primaryFocus?.unfocus();
      // 没有指定草稿或文章就是新建，直接给一个空白草稿。
      if (draft == null && id == null) draft = Draft();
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
      }
      if (!mounted) return;
      // 立即进编辑器，由编辑器自己在页内加载详情并转圈。
      setState(() => _editing = true);
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => EditorScreen(
            api: widget.api,
            store: widget.drafts,
            loginOnly: widget.user['loginOnly'] == true,
            canEditAll: widget.user['canEditAll'] == true,
            draft: draft,
            postId: draft == null ? id : null,
          ),
        ),
      );
      if (mounted) setState(() => _revision++);
    } catch (e) {
      if (mounted) showMessage(context, e);
    } finally {
      _opening = false;
      if (mounted && _editing) setState(() => _editing = false);
    }
  }

  /// 启动时静默检查：只有发现新版本才提示，点击「查看」进入独立更新页。
  Future<void> _checkUpdates() async {
    try {
      final release = await _updates.check();
      if (!mounted || release == null) return;
      final navigator = Navigator.of(context);
      final messenger = ScaffoldMessenger.of(context);
      messenger.showSnackBar(
        SnackBar(
          content: Text('发现新版本 ${release.version}'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
          action: SnackBarAction(
            label: '查看',
            onPressed: () => navigator.push(
              MaterialPageRoute<void>(
                builder: (_) => UpdateScreen.release(release),
              ),
            ),
          ),
        ),
      );
    } catch (_) {
      // 自动检查失败不打扰用户。
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: PageView(
        controller: _pages,
        // 横向翻页和网页滚动会抢手势（斜着滑会被判成翻页），
        // 统一改成只能点底部导航切换，页面切换动画保留。
        physics: const NeverScrollableScrollPhysics(),
        onPageChanged: (index) => setState(() => _index = index),
        children: [
          HomeTab(
            url: 'https://blog.fmcoral.com',
            // 离开首页（或进编辑器、退到后台）后由首页自己延时卸载网页，省电省内存。
            active: _index == 0 && !_editing && !_background,
          ),
          ArticlesTab(
            api: widget.api,
            revision: _revision,
            // 旧会话里没有这个字段，默认按可管理全部处理；服务端仍会按权限过滤。
            canEditAll: widget.user['canEditAll'] != false,
            onOpenPost: (id) => _open(id: id),
            onNewPost: _open,
            onShowDrafts: () => _goTo(2),
          ),
          DraftsTab(
            drafts: widget.drafts,
            onOpenDraft: (draft) => _open(draft: draft),
            onNewPost: _open,
          ),
          SettingsTab(user: widget.user, onLogout: widget.onLogout),
        ],
      ),
      bottomNavigationBar: GlassBottomNav(
        items: _items,
        currentIndex: _index,
        onTap: _goTo,
      ),
    );
  }
}
