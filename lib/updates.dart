import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'release_key.dart';

class Release {
  Release(this.data);
  final Map<String, dynamic> data;
  String get version => data['version'] as String;
  int get code => (data['code'] as num).toInt();
  String get notes => data['notes'] as String? ?? '';
  int get size => (data['size'] as num).toInt();
  String get url => data['url'] as String;
}

class UpdateService {
  UpdateService({Dio? client})
    : dio =
          client ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 90),
            ),
          );
  final Dio dio;
  static const native = MethodChannel('com.fmcoral.blog_app/install');

  static Future<Release> verify(
    Map<String, dynamic> envelope, {
    String publicKey = releasePublicKey,
  }) async {
    try {
      final payload = base64Decode(envelope['payload'] as String);
      final signature = Signature(
        base64Decode(envelope['signature'] as String),
        publicKey: SimplePublicKey(
          base64Decode(publicKey),
          type: KeyPairType.ed25519,
        ),
      );
      if (!await Ed25519().verify(payload, signature: signature)) {
        throw const FormatException();
      }
      final data = jsonDecode(utf8.decode(payload)) as Map<String, dynamic>;
      final uri = Uri.parse(data['url'] as String);
      if (uri.scheme != 'https' ||
          uri.host != 'apk.blog.fmcoral.com' ||
          uri.hasPort ||
          uri.userInfo.isNotEmpty ||
          !uri.path.startsWith('/android/releases/') ||
          !uri.path.endsWith('.apk') ||
          (data['code'] as num) < 1 ||
          (data['size'] as num) < 1 ||
          (data['size'] as num) > 512 * 1024 * 1024 ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(data['sha256'] as String)) {
        throw const FormatException();
      }
      return Release(data);
    } catch (_) {
      throw const FormatException('更新信息校验失败，请稍后重试');
    }
  }

  Future<Release?> check() async {
    try {
      final response = await dio.get<Map<String, dynamic>>(
        'https://apk.blog.fmcoral.com/android/latest.json',
        options: Options(headers: {'Cache-Control': 'no-cache'}),
      );
      final release = await verify(response.data!);
      final info = await PackageInfo.fromPlatform();
      if (release.code <= (int.tryParse(info.buildNumber) ?? 0)) return null;
      final sdk = await native.invokeMethod<int>('sdk') ?? 0;
      if (sdk < ((release.data['minSdk'] as num?)?.toInt() ?? 24)) {
        throw const FormatException('此版本需要更新的 Android 系统');
      }
      return release;
    } on DioException catch (e) {
      throw FormatException(
        e.response?.statusCode == 404 ? '暂未发布更新' : '暂时无法检查更新，请检查网络后重试',
      );
    }
  }

  Future<File> download(
    Release release,
    void Function(double) progress,
    CancelToken cancel,
  ) async {
    final directory = await getTemporaryDirectory();
    final file = File('${directory.path}/blog-update-${release.code}.apk');
    final partial = '${file.path}.part';
    try {
      await dio.download(
        release.url,
        partial,
        cancelToken: cancel,
        options: Options(followRedirects: false),
        onReceiveProgress: (received, total) {
          if (received > release.size) {
            cancel.cancel('更新包大小异常');
            return;
          }
          progress(received / release.size);
        },
      );
      final received = File(partial);
      final digest = await sha256.bind(received.openRead()).first;
      if (await received.length() != release.size ||
          digest.toString() != release.data['sha256']) {
        throw const FormatException('更新包校验失败，请重新下载');
      }
      return await received.rename(file.path);
    } catch (_) {
      final incomplete = File(partial);
      if (await incomplete.exists()) await incomplete.delete();
      rethrow;
    }
  }

  Future<bool> install(File apk) async =>
      await native.invokeMethod<bool>('install', {'path': apk.path}) ?? false;
}

Future<void> showUpdateDialog(
  BuildContext context,
  UpdateService service,
  Release release,
) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _UpdateDialog(service: service, release: release),
);

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.service, required this.release});
  final UpdateService service;
  final Release release;
  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _busy = false;
  double _progress = 0;
  String? _error;
  File? _apk;
  CancelToken? _cancel;
  @override
  void dispose() {
    _cancel?.cancel();
    super.dispose();
  }

  Future<void> _download() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _cancel = CancelToken();
      _apk ??= await widget.service.download(widget.release, (p) {
        if (mounted) setState(() => _progress = p);
      }, _cancel!);
      if (!mounted) return;
      final started = await widget.service.install(_apk!);
      if (mounted) {
        setState(
          () => _error = started
              ? '已打开系统安装界面，请确认安装。'
              : '请在系统设置中允许安装此来源，然后返回点击安装。',
        );
      }
    } on PlatformException catch (e) {
      if (mounted) setState(() => _error = e.message ?? '无法打开安装界面');
    } catch (_) {
      if (mounted) setState(() => _error = '下载或校验未完成，请重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: Text('发现新版本 ${widget.release.version}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.release.notes.isEmpty
                  ? '更新体验与问题修复。'
                  : widget.release.notes,
            ),
            const SizedBox(height: 16),
            Text(
              '安装包 ${(widget.release.size / 1024 / 1024).toStringAsFixed(1)} MB',
            ),
            if (_busy)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: LinearProgressIndicator(value: _progress),
              ),
            if (_busy)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('下载并校验中 ${(_progress * 100).toStringAsFixed(0)}%'),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            _cancel?.cancel();
            Navigator.pop(context);
          },
          child: Text(_busy ? '取消下载' : '稍后'),
        ),
        FilledButton(
          onPressed: _busy ? null : _download,
          child: Text(_apk == null ? '下载更新' : '安装更新'),
        ),
      ],
    ),
  );
}
