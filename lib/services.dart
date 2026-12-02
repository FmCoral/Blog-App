import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'models.dart';

class ApiException implements Exception {
  ApiException(this.message, [this.status = 0]);
  final String message;
  final int status;
  @override
  String toString() => message;
}

class BlogApi {
  BlogApi({Dio? client})
    : dio =
          client ??
          Dio(
            BaseOptions(
              baseUrl: 'https://blog.fmcoral.com/index.php/action/blog-app',
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 60),
              sendTimeout: const Duration(seconds: 60),
              headers: {
                'Accept': 'application/json',
                'User-Agent': 'FmCoralBlog/1.0 Android',
              },
            ),
          );

  final Dio dio;
  String? token;

  Future<dynamic> call(
    String op, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
  }) async {
    try {
      final response = await dio.request<dynamic>(
        '',
        data: body,
        queryParameters: {'op': op, ...?query},
        options: Options(
          method: body == null ? 'GET' : 'POST',
          headers: {if (token != null) 'Authorization': 'Bearer $token'},
        ),
      );
      return _data(response);
    } on DioException catch (e) {
      if (e.response?.data is Map) {
        throw ApiException(
          (e.response!.data as Map)['error']?.toString() ?? '请求失败',
          e.response?.statusCode ?? 0,
        );
      }
      if (e.response?.statusCode == 403) {
        throw ApiException('站点暂时拒绝了连接，请稍后重试', 403);
      }
      if (e.type == DioExceptionType.cancel) throw ApiException('操作已取消');
      throw ApiException(
        e.response == null ? '连接未完成，请检查网络后重试。本地草稿已保留。' : '博客返回异常，请稍后重试',
        e.response?.statusCode ?? 0,
      );
    }
  }

  dynamic _data(Response<dynamic> response) {
    final body = response.data;
    if (body is! Map || !body.containsKey('data')) {
      throw ApiException('博客接口响应无效');
    }
    if (body['error'] != null) {
      throw ApiException(body['error'].toString(), response.statusCode ?? 0);
    }
    return body['data'];
  }

  Future<Map<String, dynamic>> login(String name, String password) async =>
      Map<String, dynamic>.from(
        await call('login', body: {'username': name, 'password': password})
            as Map,
      );

  Future<Map<String, dynamic>> map(
    String op, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? body,
  }) async => Map<String, dynamic>.from(
    await call(op, query: query, body: body) as Map,
  );

  Future<Map<String, dynamic>> upload(
    String path, {
    void Function(int, int)? onProgress,
  }) async {
    try {
      final response = await dio.post<dynamic>(
        '',
        queryParameters: {'op': 'upload'},
        data: FormData.fromMap({
          'file': await MultipartFile.fromFile(path),
          'requestKey': newKey(),
        }),
        options: Options(headers: {'Authorization': 'Bearer $token'}),
        onSendProgress: onProgress,
      );
      return Map<String, dynamic>.from(_data(response) as Map);
    } on DioException catch (e) {
      throw ApiException(
        e.response?.data is Map
            ? (e.response!.data as Map)['error']?.toString() ?? '上传失败'
            : '图片上传未完成，请检查网络后重试',
        e.response?.statusCode ?? 0,
      );
    }
  }
}

class SessionStore {
  static const _storage = FlutterSecureStorage();
  Future<Map<String, dynamic>?> read() async {
    final raw = await _storage.read(key: 'blog_session');
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> save(Map<String, dynamic> session) =>
      _storage.write(key: 'blog_session', value: jsonEncode(session));
  Future<void> clear() => _storage.delete(key: 'blog_session');
}

class DraftStore extends ChangeNotifier {
  DraftStore(this.directory);
  final Directory directory;
  final Map<String, Draft> _drafts = {};
  Future<void> _writes = Future.value();

  static Future<DraftStore> open(int uid) async {
    final root = await getApplicationSupportDirectory();
    final store = DraftStore(Directory('${root.path}/drafts/$uid'));
    await store.load();
    return store;
  }

  /// 草稿箱只显示还没同步或改动未落盘的内容，未改动的服务器副本不占位置。
  List<Draft> get items =>
      _drafts.values
          .where((d) => d.dirty || d.pending != null)
          .map((d) => d.copy())
          .toList()
        ..sort((a, b) => b.updated.compareTo(a.updated));
  Draft? forPost(int id) {
    for (final d in items) {
      if (d.id == id) return d;
    }
    return null;
  }

  Future<void> load() async {
    await directory.create(recursive: true);
    for (final item in directory.listSync().whereType<File>()) {
      if (!item.path.endsWith('.json')) continue;
      // Never delete an unreadable draft; leave it available for recovery.
      try {
        final draft = Draft.fromJson(
          jsonDecode(await item.readAsString()) as Map<String, dynamic>,
        );
        _drafts[draft.localId] = draft;
      } catch (_) {
        /* A corrupt file must not prevent opening other drafts. */
      }
    }
  }

  Future<void> put(Draft draft) {
    final snapshot = draft.copy();
    _drafts[snapshot.localId] = snapshot;
    final operation = _writes.then((_) async {
      final target = File('${directory.path}/${snapshot.localId}.json');
      final temporary = File('${target.path}.tmp');
      await temporary.writeAsString(jsonEncode(snapshot.toJson()), flush: true);
      await temporary.rename(target.path);
    });
    _writes = operation.catchError((Object _) {});
    notifyListeners();
    return operation;
  }

  Future<void> remove(String id) async {
    await _writes;
    final target = File('${directory.path}/$id.json');
    if (await target.exists()) await target.delete();
    _drafts.remove(id);
    notifyListeners();
  }

  Future<Map<String, dynamic>> sync(
    BlogApi api,
    Draft draft,
    String action,
  ) async {
    // Replay the exact persisted request first if its response was lost.
    if (draft.pending != null) {
      late final Map<String, dynamic> previous;
      try {
        previous = await api.map('save', body: draft.pending!);
      } on ApiException catch (e) {
        if ([400, 401, 403, 404, 409, 413, 422, 429].contains(e.status)) {
          draft.pending = null;
          await put(draft);
        }
        rethrow;
      }
      draft.adopt(previous, content: false);
      draft.pending = null;
      await put(draft);
    }
    final body = <String, dynamic>{
      ...draft.body(action),
      'requestKey': newKey(),
    };
    draft.pending = jsonDecode(jsonEncode(body)) as Map<String, dynamic>;
    await put(draft);
    try {
      final result = await api.map('save', body: body);
      draft.adopt(result);
      draft.pending = null;
      await put(draft);
      return result;
    } on ApiException catch (e) {
      // Known server rejection: retrying this receipt cannot succeed.
      if ([400, 401, 403, 404, 409, 413, 422, 429].contains(e.status)) {
        draft.pending = null;
        await put(draft);
      }
      rethrow;
    }
  }
}
