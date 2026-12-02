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
                _error = null;
              });
            }
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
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
      child: Column(
        children: [
          if (_loading)
            LinearProgressIndicator(
              minHeight: 2,
              color: colors.brand,
              backgroundColor: colors.border,
            ),
          Expanded(
            child: _error == null
                ? WebViewWidget(controller: _controller)
                : Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.page),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.cloud_off_rounded,
                            size: 32,
                            color: colors.danger,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            '网页暂时打不开：$_error',
                            textAlign: TextAlign.center,
                            style: AppText.body.copyWith(color: colors.text),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          FilledButton(
                            onPressed: _reload,
                            child: const Text('重新加载'),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
          // 给悬浮玻璃导航让出位置，网页底部内容不被遮住。
          SizedBox(
            height:
                MediaQuery.paddingOf(context).bottom +
                GlassBottomNav.contentInset,
          ),
        ],
      ),
    );
  }
}
