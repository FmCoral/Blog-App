import 'package:flutter/material.dart';

import '../../core/glass/glass.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_widgets.dart';
import '../../models.dart';
import '../../services.dart';

/// 本地草稿箱：按账号隔离，离线可用。
class DraftsTab extends StatefulWidget {
  const DraftsTab({
    super.key,
    required this.drafts,
    required this.onOpenDraft,
    required this.onNewPost,
  });

  final DraftStore drafts;
  final Future<void> Function(Draft draft) onOpenDraft;
  final Future<void> Function() onNewPost;

  @override
  State<DraftsTab> createState() => _DraftsTabState();
}

class _DraftsTabState extends State<DraftsTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  Future<void> _delete(Draft draft) async {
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
    if (yes != true) return;
    try {
      await widget.drafts.remove(draft.localId);
    } catch (e) {
      if (mounted) showMessage(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return SafeArea(
      bottom: false,
      child: AnimatedBuilder(
        animation: widget.drafts,
        builder: (context, _) {
          final items = widget.drafts.items;
          return ListView(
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
                title: '本地草稿',
                subtitle: items.isEmpty ? '离线也能继续写' : '${items.length} 篇待完成',
                actions: [
                  GlassIconButton(
                    icon: Icons.add_rounded,
                    tooltip: '写文章',
                    onTap: widget.onNewPost,
                  ),
                ],
              ),
              if (items.isEmpty)
                const EmptyState(
                  icon: Icons.inventory_2_outlined,
                  title: '这里还没有草稿',
                  subtitle: '写作内容会自动保存在这台手机上。',
                ),
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const SizedBox(height: AppSpacing.md),
                _DraftCard(
                  draft: items[i],
                  onTap: () => widget.onOpenDraft(items[i]),
                  onDelete: () => _delete(items[i]),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _DraftCard extends StatelessWidget {
  const _DraftCard({
    required this.draft,
    required this.onTap,
    required this.onDelete,
  });

  final Draft draft;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final state = draft.pending != null
        ? '待确认同步'
        : draft.dirty
        ? '仅本地保存'
        : '已同步';
    return SectionCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.card,
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  draft.title.isEmpty ? '未命名草稿' : draft.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.sectionTitle.copyWith(
                    color: colors.text,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '$state · ${displayDate(draft.updated)}',
                  style: AppText.caption.copyWith(color: colors.textMuted),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: '删除本地草稿',
            onPressed: onDelete,
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 20,
              color: colors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
