import 'dart:convert';
import 'dart:io';

import 'package:blog_app/models.dart';
import 'package:blog_app/services.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeApi extends BlogApi {
  final List<Map<String, dynamic>> received = [];
  final List<Object> responses = [];
  @override
  Future<Map<String, dynamic>> map(
    String op, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? body,
  }) async {
    received.add(jsonDecode(jsonEncode(body)) as Map<String, dynamic>);
    final response = responses.removeAt(0);
    if (response is Exception) throw response;
    return response as Map<String, dynamic>;
  }
}

Map<String, dynamic> result(int id, String version, String text) => {
  'id': id,
  'version': version,
  'title': '中文标题',
  'text': text,
  'markdown': true,
  'status': 'draft',
  'visibility': 'login_only',
  'password': '',
  'allowComment': true,
  'categories': [1],
  'tags': ['测试'],
  'fields': {
    'unknown': [
      'json',
      {'x': 1},
    ],
  },
  'attachments': [],
};

void main() {
  late Directory directory;
  late DraftStore store;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('blog-drafts-test');
    store = DraftStore(directory);
    await store.load();
  });
  tearDown(() async {
    await directory.delete(recursive: true);
  });

  test(
    'rapid autosaves survive reopening with Unicode and typed fields',
    () async {
      final draft = Draft()
        ..title = '草稿🌱'
        ..text = '第一版'
        ..fields = {
          'private_field': ['int', 7],
        };
      final first = store.put(draft);
      draft.text = '最后一版\n**中文**';
      final last = store.put(draft);
      await Future.wait([first, last]);
      final reopened = DraftStore(directory);
      await reopened.load();
      expect(reopened.items.single.text, '最后一版\n**中文**');
      expect(reopened.items.single.fields['private_field'], ['int', 7]);
    },
  );

  test(
    'lost create response replays the original request before saving new edits',
    () async {
      final api = FakeApi();
      final draft = Draft()
        ..title = '中文标题'
        ..text = '原始正文';
      api.responses.add(ApiException('timeout'));
      await expectLater(
        store.sync(api, draft, 'draft'),
        throwsA(isA<ApiException>()),
      );
      final firstKey = draft.pending!['requestKey'];
      draft.text = '离线继续编辑';
      api.responses.addAll([
        result(91, 'v1', '原始正文'),
        result(91, 'v2', '离线继续编辑'),
      ]);
      await store.sync(api, draft, 'draft');
      expect(api.received[1]['requestKey'], firstKey);
      expect(api.received[1]['text'], '原始正文');
      expect(api.received[2]['id'], 91);
      expect(api.received[2]['version'], 'v1');
      expect(api.received[2]['text'], '离线继续编辑');
      expect(draft.pending, isNull);
      expect(draft.fields['unknown'], [
        'json',
        {'x': 1},
      ]);
    },
  );

  test(
    'conflict clears retry receipt while preserving local content and version',
    () async {
      final api = FakeApi()..responses.add(ApiException('conflict', 409));
      final draft = Draft()
        ..id = 91
        ..version = 'old'
        ..title = '本地标题'
        ..text = '保留这些文字';
      await expectLater(
        store.sync(api, draft, 'draft'),
        throwsA(isA<ApiException>()),
      );
      expect(draft.pending, isNull);
      expect(draft.version, 'old');
      final reopened = DraftStore(directory);
      await reopened.load();
      expect(reopened.items.single.text, '保留这些文字');
    },
  );

  test(
    'draft sync keeps login-only visibility in request and result',
    () async {
      final api = FakeApi()..responses.add(result(92, 'v1', '正文'));
      final draft = Draft()
        ..title = '中文标题'
        ..text = '正文'
        ..visibility = 'login_only';
      await store.sync(api, draft, 'draft');
      expect(api.received.single['visibility'], 'login_only');
      expect(draft.visibility, 'login_only');
      expect(draft.status, 'draft');
    },
  );
}
