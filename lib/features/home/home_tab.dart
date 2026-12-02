import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/glass/glass.dart';
import '../../core/theme/app_tokens.dart';

/// 博客首页：直接嵌入网页，保留滚动位置。
class HomeTab extends StatefulWidget {
  const HomeTab({super.key, required this.url});

  final String url;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> with AutomaticKeepAliveClientMixin {
  late final WebViewController _controller;
  bool _loading = true;
  int _progress = 0;
  String? _error;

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
            if (mounted) {
              setState(() {
                _loading = true;
                _progress = 0;
                _error = null;
              });
            }
          },
          onProgress: (value) {
            if (!mounted || value == _progress) return;
            setState(() {
              _progress = value;
              // 进度到 100% 就撤掉遮罩，避免个别外部资源卡住时一直转圈。
              if (value >= 100) _loading = false;
            });
            if (value >= 100) _padForNav();
          },
          onPageFinished: (_) {
            if (!mounted) return;
            setState(() => _loading = false);
            _padForNav();
          },
          onWebResourceError: (error) {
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
  }

  Future<void> _reload() async {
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
    return SafeArea(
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
