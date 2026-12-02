import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/glass/glass.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_widgets.dart';
import '../../models.dart';
import '../../services.dart';

/// 文章列表：搜索 + 范围筛选 + 分页。
class ArticlesTab extends StatefulWidget {
  const ArticlesTab({
    super.key,
    required this.api,
    required this.revision,
    required this.canEditAll,
    required this.onOpenPost,
    required this.onNewPost,
    required this.onShowDrafts,
  });

  final BlogApi api;

  /// 外部写操作完成后自增，触发列表刷新。
  final int revision;

  /// 编辑及以上账号可以切换「所有」，低权限账号只有「我的」。
  final bool canEditAll;

  final Future<void> Function(int id) onOpenPost;
  final Future<void> Function() onNewPost;
  final VoidCallback onShowDrafts;

  @override
  State<ArticlesTab> createState() => _ArticlesTabState();
}

class _ArticlesTabState extends State<ArticlesTab>
    with AutomaticKeepAliveClientMixin {
  final _search = TextEditingController();
  Timer? _debounce;
  int _page = 0;
  int _generation = 0;
  String _scope = 'mine';
  List<Map<String, dynamic>> _posts = [];
  bool _loading = true;
  bool _more = false;
  String? _error;

  /// 按「范围 + 关键词」缓存已加载的列表，来回切换时先显示旧数据再静默刷新。
  final _postsCache = <String, List<Map<String, dynamic>>>{};
  final _pageCache = <String, int>{};
  final _moreCache = <String, bool>{};

  String _key(String scope) => '$scope|${_search.text.trim()}';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ArticlesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load({bool next = false}) async {
    final generation = ++_generation;
    final key = _key(_scope);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = next ? _page + 1 : 1;
      final result = await widget.api.map(
        'posts',
        query: {'q': _search.text.trim(), 'scope': _scope, 'page': page},
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        final items = (result['items'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _posts = next ? [..._posts, ...items] : items;
        _page = page;
        _more = result['hasMore'] as bool;
        _postsCache[key] = _posts;
        _pageCache[key] = _page;
        _moreCache[key] = _more;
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

  /// 换成缓存里的列表先显示；没有缓存就清空并转圈，避免旧列表一直挂着。
  void _showCached(String key) {
    final cached = _postsCache[key];
    setState(() {
      _posts = cached ?? [];
      _page = _pageCache[key] ?? 0;
      _more = _moreCache[key] ?? false;
      _loading = cached == null;
      _error = null;
    });
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _showCached(_key(_scope));
      _load();
    });
  }

  void _setScope(String value) {
    if (value == _scope) return;
    setState(() => _scope = value);
    _showCached(_key(_scope));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colors = context.colors;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: colors.brand,
        backgroundColor: colors.surface,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            AppSpacing.page,
            0,
            AppSpacing.page,
            MediaQuery.paddingOf(context).bottom +
                GlassBottomNav.contentInset +
                AppSpacing.lg,
          ),
          children: [
            PageHeader(
              title: '文章',
              subtitle: '${_posts.length}${_more ? '+' : ''} 篇 · 记录与发布',
              actions: [
                GlassIconButton(
                  icon: Icons.add_rounded,
                  tooltip: '写文章',
                  onTap: widget.onNewPost,
                ),
              ],
            ),
            GlassSearchBar(
              controller: _search,
              hint: '搜索文章标题',
              onChanged: _onSearchChanged,
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                GlassChip(
                  label: '我的',
                  selected: _scope == 'mine',
                  onTap: () => _setScope('mine'),
                ),
                if (widget.canEditAll) ...[
                  const SizedBox(width: AppSpacing.sm),
                  GlassChip(
                    label: '所有',
                    selected: _scope == 'all',
                    onTap: () => _setScope('all'),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            if (_error != null)
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.cloud_off_rounded,
                          size: 18,
                          color: colors.danger,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            _error!,
                            style: AppText.bodyDense.copyWith(
                              color: colors.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        TextButton(onPressed: _load, child: const Text('重新加载')),
                        TextButton(
                          onPressed: widget.onShowDrafts,
                          child: const Text('继续写本地草稿'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            if (_loading && _posts.isEmpty) const LoadingView(),
            if (!_loading && _posts.isEmpty && _error == null)
              const EmptyState(
                icon: Icons.article_outlined,
                title: '从一篇新文章开始',
                subtitle: '点右上角按钮写下第一篇，内容会先存在这台手机上。',
              ),
            for (var i = 0; i < _posts.length; i++) ...[
              if (i > 0) const SizedBox(height: AppSpacing.md),
              _ArticleCard(
                post: _posts[i],
                onTap: () =>
                    widget.onOpenPost((_posts[i]['id'] as num).toInt()),
              ),
            ],
            if (_more) ...[
              const SizedBox(height: AppSpacing.md),
              OutlinedButton(
                onPressed: _loading ? null : () => _load(next: true),
                child: Text(_loading ? '加载中…' : '加载更多'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ArticleCard extends StatelessWidget {
  const _ArticleCard({required this.post, required this.onTap});

  final Map<String, dynamic> post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final status = post['protected'] == true
        ? '密码保护'
        : visibilityLabels[post['status']] ?? post['status'].toString();
    final excerpt = (post['excerpt'] as String?) ?? '';
    return SectionCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusChip(label: status),
              if (post['hasRevision'] == true) ...[
                const SizedBox(width: 6),
                Text(
                  '有草稿',
                  style: AppText.caption.copyWith(
                    color: colors.brandText,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              const Spacer(),
              Text(
                displayDate(
                  DateTime.fromMillisecondsSinceEpoch(
                    (post['created'] ?? post['modified'] as num).toInt() * 1000,
                  ),
                ),
                style: AppText.caption.copyWith(color: colors.textMuted),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            post['title'] as String,
            style: AppText.sectionTitle.copyWith(
              color: colors.text,
              height: 1.5,
            ),
          ),
          if (excerpt.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              excerpt,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.caption.copyWith(
                color: colors.textMuted,
                height: 1.65,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
