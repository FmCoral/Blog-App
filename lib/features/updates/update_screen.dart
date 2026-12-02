import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_widgets.dart';
import '../../updates.dart';

/// 检查更新页。
///
/// [UpdateScreen.check]：进入页面后由页面自己发起请求，展示检查中 / 失败 /
/// 已是最新 / 有新版本；[UpdateScreen.release]：直接展示启动检查已拿到的版本。
class UpdateScreen extends StatefulWidget {
  const UpdateScreen.check({super.key}) : release = null;

  const UpdateScreen.release(Release this.release, {super.key});

  final Release? release;

  @override
  State<UpdateScreen> createState() => _UpdateScreenState();
}

class _UpdateScreenState extends State<UpdateScreen> {
  final _service = UpdateService();
  late Release? _release = widget.release;
  bool _checking = false;
  String? _error;
  String _current = '';

  @override
  void initState() {
    super.initState();
    _loadCurrentVersion();
    if (_release == null) {
      _checking = true;
      _check();
    }
  }

  Future<void> _loadCurrentVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (mounted) setState(() => _current = info.version);
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final release = await _service.check();
      if (!mounted) return;
      setState(() {
        _checking = false;
        _release = release;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _checking = false;
        _error = e is FormatException ? e.message : '检查更新失败，请检查网络后重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: '返回',
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('检查更新', style: TextStyle(fontSize: 18)),
      ),
      body: SafeArea(child: _body(context)),
    );
  }

  Widget _body(BuildContext context) {
    final colors = context.colors;
    if (_checking) {
      return _status(title: '正在检查更新…');
    }
    if (_error != null) {
      return _status(
        icon: Icons.cloud_off_rounded,
        title: '检查更新失败',
        caption: _error,
        retry: true,
      );
    }
    final release = _release;
    if (release == null) {
      return _status(
        icon: Icons.check_circle_outline_rounded,
        iconColor: colors.brand,
        title: '已是最新版本',
        caption: _current.isEmpty ? null : '当前版本 $_current',
        retry: true,
      );
    }
    return _available(context, release);
  }

  Widget _status({
    IconData? icon,
    Color? iconColor,
    required String title,
    String? caption,
    bool retry = false,
  }) {
    final colors = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon == null)
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: colors.brand,
                ),
              )
            else
              Icon(icon, size: 38, color: iconColor ?? colors.textMuted),
            const SizedBox(height: AppSpacing.lg),
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppText.sectionTitle.copyWith(color: colors.text),
            ),
            if (caption != null && caption.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                caption,
                textAlign: TextAlign.center,
                style: AppText.caption.copyWith(color: colors.textMuted),
              ),
            ],
            if (retry) ...[
              const SizedBox(height: AppSpacing.xl),
              OutlinedButton(onPressed: _check, child: const Text('重新检查')),
            ],
          ],
        ),
      ),
    );
  }

  Widget _available(BuildContext context, Release release) {
    final colors = context.colors;
    final notes = release.notes.trim();
    final size = (release.size / 1024 / 1024).toStringAsFixed(1);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.page,
        AppSpacing.xxl,
      ),
      children: [
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.system_update_rounded,
                    size: 20,
                    color: colors.brand,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    '发现新版本 ${release.version}',
                    style: AppText.sectionTitle.copyWith(color: colors.text),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                [
                  if (_current.isNotEmpty) '当前版本 $_current',
                  '安装包 $size MB',
                ].join(' · '),
                style: AppText.caption.copyWith(color: colors.textMuted),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                '更新内容',
                style: AppText.bodyDense.copyWith(
                  color: colors.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              if (notes.isEmpty)
                Text(
                  '更新体验与问题修复。',
                  style: AppText.bodyDense.copyWith(color: colors.textMuted),
                )
              else
                MarkdownBody(
                  data: notes,
                  selectable: true,
                  styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context))
                      .copyWith(
                        p: AppText.bodyDense.copyWith(color: colors.text),
                        h1: AppText.sectionTitle.copyWith(color: colors.text),
                        h2: AppText.sectionTitle.copyWith(color: colors.text),
                        h3: AppText.bodyDense.copyWith(
                          color: colors.text,
                          fontWeight: FontWeight.w600,
                        ),
                        listBullet: AppText.bodyDense.copyWith(
                          color: colors.textMuted,
                        ),
                        a: AppText.bodyDense.copyWith(color: colors.brand),
                      ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        FilledButton(
          onPressed: () => showUpdateDownloadDialog(context, _service, release),
          child: const Text('下载并安装'),
        ),
      ],
    );
  }
}
