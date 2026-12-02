import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/glass/glass.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_widgets.dart';
import '../updates/update_screen.dart';

/// 设置页：账号、更新与站点入口。
class SettingsTab extends StatefulWidget {
  const SettingsTab({super.key, required this.user, required this.onLogout});

  final Map<String, dynamic> user;
  final Future<void> Function() onLogout;

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab>
    with AutomaticKeepAliveClientMixin {
  late final Future<PackageInfo> _info = PackageInfo.fromPlatform();

  @override
  bool get wantKeepAlive => true;

  Future<void> _confirmLogout() async {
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
    if (yes != true) return;
    try {
      await widget.onLogout();
    } catch (e) {
      if (mounted) showMessage(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colors = context.colors;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.page,
          0,
          AppSpacing.page,
          MediaQuery.paddingOf(context).bottom +
              GlassBottomNav.contentInset +
              AppSpacing.lg,
        ),
        children: [
          const PageHeader(title: '设置', subtitle: '账号与更新'),
          SectionCard(
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: colors.brand.withValues(alpha: 0.12),
                    borderRadius: AppRadius.innerAll,
                  ),
                  child: Icon(
                    Icons.person_outline_rounded,
                    color: colors.brandText,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.user['screenName']?.toString() ?? '未命名账号',
                        style: AppText.sectionTitle.copyWith(
                          color: colors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          widget.user['groupLabel']?.toString() ?? '',
                          'blog.fmcoral.com',
                        ].where((part) => part.isNotEmpty).join(' · '),
                        style: AppText.caption.copyWith(
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          SectionCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _SettingRow(
                  icon: Icons.system_update_alt_rounded,
                  title: '检查更新',
                  subtitle: FutureBuilder<PackageInfo>(
                    future: _info,
                    builder: (_, snapshot) =>
                        Text('当前版本 ${snapshot.data?.version ?? '…'}'),
                  ),
                  // 请求放在更新页里发起，页面自己展示检查中 / 失败 / 结果。
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const UpdateScreen.check(),
                    ),
                  ),
                ),
                const Divider(height: 1, indent: 48),
                _SettingRow(
                  icon: Icons.language_rounded,
                  title: '访问我的博客',
                  subtitle: const Text('在浏览器中打开'),
                  trailing: Icons.open_in_new_rounded,
                  onTap: () => launchUrl(
                    Uri.parse('https://blog.fmcoral.com'),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          OutlinedButton.icon(
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('退出账号'),
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.danger,
              side: BorderSide(color: colors.border),
            ),
            onPressed: _confirmLogout,
          ),
          const SizedBox(height: AppSpacing.xxl),
          Text(
            'FmCoral  /  WRITE YOUR DAYS',
            textAlign: TextAlign.center,
            style: AppText.caption.copyWith(
              color: colors.textMuted.withValues(alpha: 0.8),
              letterSpacing: 1.5,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing = Icons.chevron_right_rounded,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final Widget? subtitle;
  final IconData trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.card,
          vertical: AppSpacing.lg,
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: colors.textMuted),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppText.bodyDense.copyWith(
                      color: colors.text,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    DefaultTextStyle(
                      style: AppText.caption.copyWith(color: colors.textMuted),
                      child: subtitle!,
                    ),
                  ],
                ],
              ),
            ),
            Icon(trailing, size: 18, color: colors.textMuted),
          ],
        ),
      ),
    );
  }
}
