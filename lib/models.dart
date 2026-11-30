import 'dart:convert';
import 'dart:math';

String newKey() {
  final random = Random.secure();
  return List.generate(
    24,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

const visibilityLabels = {
  'publish': '公开',
  'private': '私密',
  'hidden': '隐藏',
  'password': '密码保护',
  'login_only': '仅登录可见',
  'waiting': '待审核',
  'draft': '草稿',
};

class Draft {
  Draft({String? localId}) : localId = localId ?? newKey();

  final String localId;
  int? id;
  String title = '';
  String text = '';
  bool markdown = true;
  String version = '';
  String status = 'draft';
  String visibility = 'publish';
  String password = '';
  bool allowComment = true;
  List<int> categories = [];
  List<String> tags = [];
  Map<String, dynamic> fields = {};
  List<int> attachments = [];
  DateTime updated = DateTime.now();
  bool dirty = true;
  Map<String, dynamic>? pending;

  String field(String key) {
    final value = fields[key];
    return (value is List && value.length == 2 ? value[1] : value)
            ?.toString() ??
        '';
  }

  void setField(String key, String value) => fields[key] = ['str', value];

  Map<String, dynamic> body(String action) => {
    if (id != null) 'id': id,
    'title': title,
    'text': text,
    'markdown': markdown,
    'version': version,
    'action': action,
    'visibility': visibility,
    'password': password,
    'allowComment': allowComment,
    'categories': categories,
    'tags': tags,
    'fields': fields,
    'attachments': attachments,
  };

  void adopt(Map<String, dynamic> data, {bool content = true}) {
    id = (data['id'] as num).toInt();
    version = data['version'] as String;
    status = data['status'] as String;
    if (!content) return;
    title = data['title'] as String;
    text = data['text'] as String;
    markdown = data['markdown'] as bool;
    visibility = data['visibility'] as String;
    password = data['password'] as String? ?? '';
    allowComment = data['allowComment'] as bool;
    categories = (data['categories'] as List)
        .map((e) => (e as num).toInt())
        .toList();
    tags = List<String>.from(data['tags'] as List);
    fields = Map<String, dynamic>.from(data['fields'] as Map);
    attachments = (data['attachments'] as List)
        .map((e) => (e as num).toInt())
        .toList();
    dirty = false;
  }

  Map<String, dynamic> toJson() => {
    ...body('draft'),
    'localId': localId,
    'status': status,
    'updated': updated.toIso8601String(),
    'dirty': dirty,
    'pending': pending,
  };

  factory Draft.fromJson(Map<String, dynamic> data) {
    final d = Draft(localId: data['localId'] as String);
    d.id = (data['id'] as num?)?.toInt();
    d.title = data['title'] as String? ?? '';
    d.text = data['text'] as String? ?? '';
    d.markdown = data['markdown'] as bool? ?? true;
    d.version = data['version'] as String? ?? '';
    d.status = data['status'] as String? ?? 'draft';
    d.visibility = data['visibility'] as String? ?? 'publish';
    d.password = data['password'] as String? ?? '';
    d.allowComment = data['allowComment'] as bool? ?? true;
    d.categories = (data['categories'] as List? ?? [])
        .map((e) => (e as num).toInt())
        .toList();
    d.tags = List<String>.from(data['tags'] as List? ?? []);
    d.fields = Map<String, dynamic>.from(data['fields'] as Map? ?? {});
    d.attachments = (data['attachments'] as List? ?? [])
        .map((e) => (e as num).toInt())
        .toList();
    d.updated =
        DateTime.tryParse(data['updated'] as String? ?? '') ?? DateTime.now();
    d.dirty = data['dirty'] as bool? ?? true;
    d.pending = data['pending'] == null
        ? null
        : Map<String, dynamic>.from(data['pending'] as Map);
    return d;
  }

  Draft copy() =>
      Draft.fromJson(jsonDecode(jsonEncode(toJson())) as Map<String, dynamic>);
}

String displayDate(DateTime date) =>
    '${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')} '
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
