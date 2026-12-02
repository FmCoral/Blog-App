import 'dart:async';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/glass/glass.dart';
import '../../core/theme/app_tokens.dart';

/// 博客首页：直接嵌入网页，保留滚动位置。
///
/// 首页不在前台超过 [idleTimeout] 后把网页换成空白页：站点首页带持续动画，
/// 常驻会在后台一直占 CPU；回到首页再重新加载，静态资源走 WebView 的 HTTP 缓存。
class HomeTab extends StatefulWidget {
  const HomeTab({
    super.key,
    required this.url,
    this.active = true,
    this.idleTimeout = const Duration(seconds: 30),
  });

  final String url;

  /// 首页是否为当前可见的页面。
  final bool active;

  /// 离开前台多久后卸载网页。
  final Duration idleTimeout;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> with AutomaticKeepAliveClientMixin {
  static final Uri _blank = Uri.parse('about:blank');

  late final WebViewController _controller;
  Timer? _idle;
  bool _loading = true;
  int _progress = 0;
  String? _error;

  /// 网页已卸载到空白页，等待回到前台再加载。
  bool _paused = false;

  /// 卸载前记下的滚动位置，回来加载完再滚回去。
  double _scrollY = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (!mounted) return;
            setState(() {
              _loading = true;
              _progress = 0;
              _error = null;
            });
          },
          onProgress: (value) {
            if (!mounted || _paused || value == _progress) return;
            setState(() {
              _progress = value;
              // 进度到 100% 就撤掉遮罩，避免个别外部资源卡住时一直转圈。
              if (value >= 100) _loading = false;
            });
            if (value >= 100) _padForNav();
          },
          onPageFinished: (_) {
            if (!mounted || _paused) return;
            setState(() => _loading = false);
            _padForNav();
            _restoreScroll();
          },
          onWebResourceError: (error) {
            if (_paused) return;
            if (error.isForMainFrame != false && mounted) {
              setState(() {
                _loading = false;
                _error = error.description;
              });
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
    if (!widget.active) _startIdleTimer();
  }

  @override
  void didUpdateWidget(HomeTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active == widget.active) return;
    if (widget.active) {
      _idle?.cancel();
      _idle = null;
      if (_paused) _resume();
    } else {
      _startIdleTimer();
    }
  }

  @override
  void dispose() {
    _idle?.cancel();
    super.dispose();
  }

  void _startIdleTimer() {
    _idle?.cancel();
    _idle = Timer(widget.idleTimeout, () {
      _idle = null;
      _pause();
    });
  }

  /// 卸载网页：记下滚动位置后切到空白页，停掉站点的动画和定时器。
  Future<void> _pause() async {
    if (_paused || !mounted) return;
    _paused = true;
    try {
      _scrollY = (await _controller.getScrollPosition()).dy;
    } catch (_) {
      // 拿不到滚动位置就从头开始，不影响卸载。
    }
    if (!mounted) return;
    setState(() {
      _loading = true;
      _progress = 0;
      _error = null;
    });
    await _controller.loadRequest(_blank);
  }

  /// 回到前台：重新加载首页，静态资源直接命中 WebView 缓存。
  Future<void> _resume() async {
    if (!_paused) return;
    _paused = false;
    setState(() {
      _loading = true;
      _progress = 0;
      _error = null;
    });
    await _controller.loadRequest(Uri.parse(widget.url));
  }

  /// 加载完成后滚回上次的位置；位置只用一次，页内跳转不该被拉回去。
  Future<void> _restoreScroll() async {
    final y = _scrollY;
    _scrollY = 0;
    if (y <= 0) return;
    // 等页面布局撑开再滚，否则此时还没有那么高，会滚不到位。
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (!mounted || _paused) return;
    await _controller.scrollTo(0, y.round());
  }

  Future<void> _reload() async {
    _scrollY = 0;
    setState(() {
      _loading = true;
      _progress = 0;
      _error = null;
    });
    await _controller.loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colors = context.colors;
    // 首页不在前台时关掉动画：离屏的转圈也会一直请求新帧，把整页重绘拖满 CPU。
    return TickerMode(
      enabled: widget.active,
      child: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Positioned.fill(
              child: _error == null
                  ? WebViewWidget(controller: _controller)
                  : _errorView(context),
            ),
            // 网页首次渲染前先盖一层加载提示，避免只看到一片空白。
            if (_error == null && _loading)
              Positioned.fill(
                child: ColoredBox(
                  color: colors.bg,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: colors.brand),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          _progress > 0 ? '正在加载博客… $_progress%' : '正在加载博客…',
                          style: AppText.caption.copyWith(
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 网页铺满整屏，底部给悬浮导航补一段内边距，滚动到底时内容不被遮住。
  void _padForNav() {
    final inset =
        GlassBottomNav.contentInset + MediaQuery.paddingOf(context).bottom;
    _controller.runJavaScript(
      "(function(){var s=document.getElementById('fmcoral-nav-space');"
      "if(!s){s=document.createElement('style');s.id='fmcoral-nav-space';"
      "document.head.appendChild(s);}"
      "s.textContent='body{padding-bottom:${inset}px !important}';})();",
    );
  }

  Widget _errorView(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.page),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 32, color: colors.danger),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '网页暂时打不开：$_error',
              textAlign: TextAlign.center,
              style: AppText.body.copyWith(color: colors.text),
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(onPressed: _reload, child: const Text('重新加载')),
          ],
        ),
      ),
    );
  }
}
