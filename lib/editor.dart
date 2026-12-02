import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/glass/glass.dart';
import 'core/theme/app_tokens.dart';
import 'core/widgets/app_widgets.dart';
import 'models.dart';
import 'services.dart';

class EditorScreen extends StatefulWidget {
  const EditorScreen({
    super.key,
    required this.api,
    required this.store,
    required this.loginOnly,
    this.canEditAll = false,
    this.draft,
    this.postId,
  }) : assert(draft != null || postId != null);

  /// 打开已有本地草稿时直接传入；只给 [postId] 时页面内自行拉取详情。
  final Draft? draft;
  final int? postId;
  final BlogApi api;
  final DraftStore store;
  final bool loginOnly;

  /// 能直接发布、管理全部文章的账号，才看得到「待审核」这个内部状态。
  final bool canEditAll;
  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen>
    with WidgetsBindingObserver {
  late Draft d;
  late final _title = TextEditingController(text: d.title);
  late final _text = TextEditingController(text: d.text);
  final _bodyFocus = FocusNode();
  Timer? _autosave;
  bool _preview = false,
      _sending = false,
      _uploading = false,
      _allowPop = false;
  bool _loading = false;
  bool _applyingRemote = false;
  String? _loadError;
  bool _conflict = false;
  double _uploadProgress = 0;
  String _saveHint = '本地自动保存';
  List<Map<String, dynamic>> _categories = [];
  List<String> _suggestedTags = [];
  String? _taxonomyError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    d = widget.draft?.copy() ?? Draft();
    _title.addListener(_changed);
    _text.addListener(_changed);
    if (widget.draft == null) {
      _loading = true;
      _loadPost();
    }
    _loadTaxonomy();
  }

  @override
  void dispose() {
    _autosave?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _title.dispose();
    _text.dispose();
    _bodyFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _persist().catchError((Object _) {});
    }
  }

  Future<void> _loadTaxonomy() async {
    try {
      final data = await widget.api.map('taxonomy');
      if (mounted) {
        setState(() {
          _categories = (data['categories'] as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _suggestedTags = (data['tags'] as List)
              .map((e) => (e as Map)['name'] as String)
              .toList();
          _taxonomyError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _taxonomyError = e.toString());
    }
  }

  Future<void> _loadPost() async {
    try {
      final data = await widget.api.map('post', query: {'id': widget.postId});
      if (!mounted) return;
      final loaded = Draft()..adopt(data);
      _applyingRemote = true;
      setState(() {
        d = loaded;
        _title.text = loaded.title;
        _text.text = loaded.text;
        _saveHint = '已加载服务器内容';
        _loading = false;
        _loadError = null;
      });
      _applyingRemote = false;
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = e.toString();
        });
      }
    }
  }

  void _changed() {
    if (_applyingRemote) return;
    d.title = _title.text;
    d.text = _text.text;
    d.dirty = true;
    d.updated = DateTime.now();
    _autosave?.cancel();
    if (mounted) setState(() => _saveHint = '正在保存到本机…');
    _autosave = Timer(
      const Duration(milliseconds: 400),
      () => _persist().catchError((Object _) {}),
    );
  }

  /// 表单字段标题：固定在输入框上方的小字，不在框内浮动。
  Widget _fieldLabel(String text) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Text(
      text,
      style: AppText.caption.copyWith(
        color: context.colors.textMuted,
        fontWeight: FontWeight.w500,
      ),
    ),
  );

  /// 统一的输入框样式：白底、细边、焦点变绿。
  InputDecoration _field({Widget? suffix}) {
    final colors = context.colors;
    final border = OutlineInputBorder(
      borderRadius: AppRadius.innerAll,
      borderSide: BorderSide(color: colors.border),
    );
    return InputDecoration(
      isDense: true,
      filled: true,
      fillColor: colors.surface,
      suffixIcon: suffix,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 14,
      ),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: colors.brand, width: 1.5),
      ),
    );
  }

  Future<void> _persist() async {
    _autosave?.cancel();
    // 只是打开看一眼、没有改动时不留本地副本，避免草稿箱越攒越多。
    if (!d.dirty && d.pending == null) return;
    if (d.title.isEmpty &&
        d.text.isEmpty &&
        d.id == null &&
        d.fields.isEmpty &&
        d.pending == null) {
      return;
    }
    try {
      await widget.store.put(d);
      if (mounted) {
        setState(() => _saveHint = '本机已保存 · ${displayDate(d.updated)}');
      }
    } catch (_) {
      if (mounted) setState(() => _saveHint = '本地保存失败，请释放存储后重试');
      rethrow;
    }
  }

  Future<void> _leave() async {
    if (_sending || _uploading) {
      showMessage(context, '请等待当前操作完成');
      return;
    }
    try {
      await _persist();
      if (!mounted) return;
      setState(() => _allowPop = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context);
      });
    } catch (_) {
      if (mounted) showMessage(context, '草稿还未保存成功，请先释放存储后重试');
    }
  }

  void _insert(String prefix, [String suffix = '']) {
    final selection = _text.selection;
    final start = selection.isValid ? selection.start : _text.text.length;
    final end = selection.isValid ? selection.end : start;
    final selected = _text.text.substring(start, end);
    _text.value = TextEditingValue(
      text: _text.text.replaceRange(start, end, '$prefix$selected$suffix'),
      selection: TextSelection.collapsed(
        offset: start + prefix.length + selected.length,
      ),
    );
    _bodyFocus.requestFocus();
  }

  Future<void> _link() async {
    final url = TextEditingController(text: 'https://');
    final label = TextEditingController(text: '链接文字');
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('插入链接'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: label,
              decoration: const InputDecoration(labelText: '文字'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: url,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: '网址'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final uri = Uri.tryParse(url.text.trim());
              if (uri == null ||
                  !['https', 'http'].contains(uri.scheme) ||
                  uri.host.isEmpty) {
                showMessage(ctx, '请输入完整的 https:// 网址');
                return;
              }
              Navigator.pop(ctx, '[${label.text}](${uri.toString()})');
            },
            child: const Text('插入'),
          ),
        ],
      ),
    );
    // Dialog routes finish their reverse animation before controllers are released.
    if (result != null && mounted) _insert(result);
  }

  Future<void> _image({bool asCover = false}) async {
    if (_sending || _uploading) return;
    try {
      await _persist();
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2400,
        imageQuality: 88,
      );
      if (image == null || !mounted) return;
      setState(() {
        _uploading = true;
        _uploadProgress = 0;
      });
      final upload = await widget.api.upload(
        image.path,
        onProgress: (sent, total) {
          if (mounted && total > 0) {
            setState(() => _uploadProgress = sent / total);
          }
        },
      );
      if (!mounted) return;
      d.attachments.add((upload['id'] as num).toInt());
      if (asCover) {
        d.setField('banner', upload['url'] as String);
        _changed();
      } else {
        _insert('\n![图片](${upload['url']})\n');
      }
      await _persist();
    } catch (e) {
      if (mounted) showMessage(context, e);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save(String action) async {
    if (_sending || _uploading) return;
    if (d.title.trim().isEmpty) {
      showMessage(context, '先给文章起个标题');
      return;
    }
    FocusScope.of(context).unfocus();
    if (action == 'publish') {
      final names = _categories
          .where((c) => d.categories.contains(int.parse(c['mid'].toString())))
          .map((c) => c['name'])
          .join('、');
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            d.id != null && d.status != 'draft' ? '更新这篇文章？' : '发布这篇文章？',
          ),
          content: Text(
            '${d.title}\n\n可见性：${visibilityLabels[d.visibility] ?? d.visibility}\n分类：${names.isEmpty ? '博客默认分类' : names}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('再看看'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确认发布'),
            ),
          ],
        ),
      );
      if (yes != true || !mounted) return;
    }
    setState(() => _sending = true);
    try {
      await _persist();
      await widget.store.sync(widget.api, d, action);
      if (!mounted) return;
      setState(() {
        _conflict = false;
        _saveHint = action == 'publish' ? '已发布到博客' : '已保存到服务端草稿';
      });
      showMessage(context, action == 'publish' ? '文章已发布' : '草稿已同步到博客');
      if (action == 'publish') {
        await widget.store.remove(d.localId);
        if (!mounted) return;
        setState(() => _allowPop = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.pop(context);
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _conflict = e.status == 409);
        showMessage(context, e);
      }
    } catch (_) {
      if (mounted) showMessage(context, '同步未完成，本地内容已保留，请重试');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _serverCopy() async {
    try {
      await _persist();
      final copy = Draft()
        ..adopt(await widget.api.map('post', query: {'id': d.id}));
      if (!mounted) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => EditorScreen(
            draft: copy,
            api: widget.api,
            store: widget.store,
            loginOnly: widget.loginOnly,
          ),
        ),
      );
    } catch (e) {
      if (mounted) showMessage(context, e);
    }
  }

  Future<void> _settings() async {
    FocusScope.of(context).unfocus();
    final tags = TextEditingController(text: d.tags.join(', '));
    final excerpt = TextEditingController(text: d.field('excerpt'));
    final banner = TextEditingController(text: d.field('banner'));
    final password = TextEditingController(text: d.password);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, sheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            MediaQuery.viewInsetsOf(ctx).bottom + 20,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * .82,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        '发布设置',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('完成'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    '分类',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  if (_taxonomyError != null)
                    TextButton(
                      onPressed: () async {
                        await _loadTaxonomy();
                        if (ctx.mounted) sheetState(() {});
                      },
                      child: const Text('分类加载失败，点此重试'),
                    ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _categories.map((c) {
                      final id = int.parse(c['mid'].toString());
                      return FilterChip(
                        label: Text(c['name'] as String),
                        selected: d.categories.contains(id),
                        onSelected: (selected) {
                          sheetState(() {
                            if (selected) {
                              d.categories.add(id);
                            } else {
                              d.categories.remove(id);
                            }
                          });
                          _changed();
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  _fieldLabel('标签'),
                  TextField(
                    controller: tags,
                    decoration: _field(),
                    onChanged: (value) {
                      d.tags = value
                          .split(RegExp('[,，]'))
                          .map((v) => v.trim())
                          .where((v) => v.isNotEmpty)
                          .toList();
                      _changed();
                    },
                  ),
                  if (_suggestedTags.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _suggestedTags
                            .take(12)
                            .map(
                              (tag) => ActionChip(
                                label: Text(tag),
                                onPressed: () {
                                  if (!d.tags.contains(tag)) {
                                    d.tags.add(tag);
                                    tags.text = d.tags.join(', ');
                                    _changed();
                                  }
                                },
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  const SizedBox(height: 18),
                  _fieldLabel('可见性'),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: visibilityLabels.entries
                        .where(
                          (e) =>
                              e.key != 'draft' &&
                              (widget.canEditAll || e.key != 'waiting') &&
                              (widget.loginOnly || e.key != 'login_only'),
                        )
                        .map(
                          (e) => ChoiceChip(
                            label: Text(e.value),
                            selected: d.visibility == e.key,
                            onSelected: (_) {
                              sheetState(() => d.visibility = e.key);
                              _changed();
                            },
                          ),
                        )
                        .toList(),
                  ),
                  if (d.visibility == 'password')
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _fieldLabel('文章访问密码'),
                          TextField(
                            controller: password,
                            decoration: _field(),
                            onChanged: (value) {
                              d.password = value;
                              _changed();
                            },
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 18),
                  _fieldLabel('文章摘要（可选）'),
                  TextField(
                    controller: excerpt,
                    maxLines: 3,
                    decoration: _field(),
                    onChanged: (value) {
                      d.setField('excerpt', value);
                      _changed();
                    },
                  ),
                  const SizedBox(height: 18),
                  _fieldLabel('封面图片 URL（可选）'),
                  TextField(
                    controller: banner,
                    keyboardType: TextInputType.url,
                    decoration: _field(
                      suffix: IconButton(
                        tooltip: '从相册上传封面',
                        icon: const Icon(Icons.photo_library_outlined),
                        onPressed: _uploading
                            ? null
                            : () async {
                                await _image(asCover: true);
                                if (ctx.mounted) {
                                  sheetState(
                                    () => banner.text = d.field('banner'),
                                  );
                                }
                              },
                      ),
                    ),
                    onChanged: (value) {
                      d.setField('banner', value);
                      _changed();
                    },
                  ),
                  const SizedBox(height: 18),
                  _fieldLabel('正文主图样式'),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: const {'0': '显示在顶部', '1': '显示在顶部并模糊', '2': '不显示'}
                        .entries
                        .map(
                          (e) => ChoiceChip(
                            label: Text(e.value),
                            selected:
                                ([
                                      '0',
                                      '1',
                                      '2',
                                    ].contains(d.field('bannerStyle'))
                                    ? d.field('bannerStyle')
                                    : '0') ==
                                e.key,
                            onSelected: (_) {
                              sheetState(
                                () => d.setField('bannerStyle', e.key),
                              );
                              _changed();
                            },
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 18),
                  _fieldLabel('列表封面样式'),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: const {'1': '显示在标题上方', '2': '作为标题背景', '0': '不显示'}
                        .entries
                        .map(
                          (e) => ChoiceChip(
                            label: Text(e.value),
                            selected:
                                ([
                                      '0',
                                      '1',
                                      '2',
                                    ].contains(d.field('bannerascover'))
                                    ? d.field('bannerascover')
                                    : '1') ==
                                e.key,
                            onSelected: (_) {
                              sheetState(
                                () => d.setField('bannerascover', e.key),
                              );
                              _changed();
                            },
                          ),
                        )
                        .toList(),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('允许评论'),
                    value: d.allowComment,
                    onChanged: (value) {
                      sheetState(() => d.allowComment = value);
                      _changed();
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await _persist();
  }

  /// 只在页内等待详情，避免列表点击时先卡在上一页。
  Widget _loadingView(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: '返回',
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('文章', style: TextStyle(fontSize: 18)),
      ),
      body: Center(
        child: _loadError == null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: colors.brand),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    '正在加载文章…',
                    style: AppText.caption.copyWith(color: colors.textMuted),
                  ),
                ],
              )
            : Padding(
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
                      _loadError!,
                      textAlign: TextAlign.center,
                      style: AppText.body.copyWith(color: colors.text),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    FilledButton(
                      onPressed: () {
                        setState(() {
                          _loading = true;
                          _loadError = null;
                        });
                        _loadPost();
                      },
                      child: const Text('重试'),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _loadError != null) return _loadingView(context);
    final colors = context.colors;
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: '保存并返回',
            onPressed: _leave,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: Text(
            d.id == null ? '写文章' : '编辑文章',
            style: const TextStyle(fontSize: 18),
          ),
          actionsPadding: const EdgeInsets.only(right: 12),
          actions: [
            GlassIconButton(
              icon: _preview ? Icons.edit_outlined : Icons.visibility_outlined,
              tooltip: _preview ? '继续编辑' : '预览',
              onTap: () {
                FocusScope.of(context).unfocus();
                setState(() => _preview = !_preview);
              },
            ),
            const SizedBox(width: 8),
            GlassIconButton(
              icon: Icons.tune_rounded,
              tooltip: '发布设置',
              onTap: _sending || _uploading ? null : _settings,
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.cloud_done_outlined,
                      size: 15,
                      color: _saveHint.contains('失败')
                          ? colors.danger
                          : colors.brand,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        _saveHint,
                        style: AppText.caption.copyWith(
                          color: colors.textMuted,
                        ),
                        maxLines: 2,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${_text.text.runes.length} 字',
                      style: AppText.caption.copyWith(color: colors.textMuted),
                    ),
                  ],
                ),
              ),
              if (!d.markdown)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '这篇文章保留 HTML 原文，保存时保持原格式。',
                      style: AppText.caption.copyWith(color: colors.brandText),
                    ),
                  ),
                ),
              if (_conflict)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: SectionCard(
                    padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
                    child: Row(
                      children: [
                        Icon(
                          Icons.sync_problem_rounded,
                          size: 18,
                          color: colors.warning,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '本地内容已保留，请对照服务器版本合并后再保存。',
                            style: AppText.caption.copyWith(color: colors.text),
                          ),
                        ),
                        TextButton(
                          onPressed: _serverCopy,
                          child: const Text('服务器副本'),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_uploading)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: _uploadProgress,
                      minHeight: 3,
                    ),
                  ),
                ),
              Expanded(
                child: _preview
                    ? Markdown(
                        data: '# ${_title.text}\n\n${_text.text}',
                        selectable: true,
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                        styleSheet: MarkdownStyleSheet.fromTheme(
                          Theme.of(context),
                        ),
                        onTapLink: (_, href, _) {
                          final uri = Uri.tryParse(href ?? '');
                          if (uri != null &&
                              ['http', 'https'].contains(uri.scheme)) {
                            launchUrl(
                              uri,
                              mode: LaunchMode.externalApplication,
                            );
                          }
                        },
                      )
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: _fieldLabel('标题'),
                            ),
                            TextField(
                              controller: _title,
                              readOnly: _sending,
                              maxLines: null,
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w700,
                                height: 1.35,
                                color: colors.text,
                              ),
                              decoration: const InputDecoration(
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding: EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                              ),
                            ),
                            const Divider(height: 1),
                            _fieldLabel('正文'),
                            Expanded(
                              child: TextField(
                                controller: _text,
                                readOnly: _sending,
                                focusNode: _bodyFocus,
                                expands: true,
                                maxLines: null,
                                minLines: null,
                                textAlignVertical: TextAlignVertical.top,
                                keyboardType: TextInputType.multiline,
                                style: TextStyle(
                                  fontSize: 16,
                                  height: 1.9,
                                  color: colors.text,
                                ),
                                decoration: const InputDecoration(
                                  filled: false,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  contentPadding: EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
              if (!_preview) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: SectionCard(
                    padding: EdgeInsets.zero,
                    child: SizedBox(
                      height: 48,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        children: [
                          _tool('标题', Icons.title, () => _insert('\n## ')),
                          _tool(
                            '加粗',
                            Icons.format_bold,
                            () => _insert('**', '**'),
                          ),
                          _tool(
                            '斜体',
                            Icons.format_italic,
                            () => _insert('*', '*'),
                          ),
                          _tool(
                            '列表',
                            Icons.format_list_bulleted,
                            () => _insert('\n- '),
                          ),
                          _tool(
                            '引用',
                            Icons.format_quote,
                            () => _insert('\n> '),
                          ),
                          _tool(
                            '代码',
                            Icons.code,
                            () => _insert('\n```\n', '\n```\n'),
                          ),
                          _tool('链接', Icons.link, _link),
                          _tool('插入图片', Icons.image_outlined, _image),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _sending || _uploading
                            ? null
                            : () => _save('draft'),
                        child: const Text('保存草稿'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: _sending || _uploading
                            ? null
                            : () => _save('publish'),
                        child: _sending
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                d.id != null && d.status != 'draft'
                                    ? '更新文章'
                                    : '发布文章',
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tool(String tooltip, IconData icon, VoidCallback tap) => IconButton(
    tooltip: tooltip,
    onPressed: _sending || _uploading ? null : tap,
    padding: EdgeInsets.zero,
    style: IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    constraints: const BoxConstraints.tightFor(width: 42, height: 48),
    icon: Icon(icon, size: 20, color: context.colors.textMuted),
  );
}
