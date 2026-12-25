/// One line in the bell. Everything that happens in the app that he should
/// know about lands here: a new update, a tool he has not opened yet, and any
/// plain message. Tapping a notice takes him to the place it is about.
enum NoticeKind { update, tool, section, general }

class AppNotice {
  AppNotice({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    this.toolId,
    this.updateAvailable = false,
    int? createdAt,
  }) : createdAt = createdAt ?? DateTime.now().millisecondsSinceEpoch;

  final String id;
  final NoticeKind kind;
  final String title;
  final String body;

  /// For a tool notice: which tool to open when it is tapped.
  final String? toolId;

  /// For an update notice: whether the update is still waiting to be installed.
  bool updateAvailable;

  /// When it arrived, so the list can say how fresh it is. A notice written by
  /// an older build has no time and shows none.
  final int createdAt;

  bool read = false;

  /// Written to the account's own store, so the bell survives a close.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'kind': kind.name,
        'title': title,
        'body': body,
        if (toolId != null) 'toolId': toolId,
        'updateAvailable': updateAvailable,
        'read': read,
        'createdAt': createdAt,
      };

  static AppNotice? fromJson(Map<String, dynamic> m) {
    final id = m['id'];
    if (id is! String || id.isEmpty) return null;
    final kind = NoticeKind.values.firstWhere(
      (k) => k.name == m['kind'],
      orElse: () => NoticeKind.general,
    );
    return AppNotice(
      id: id,
      kind: kind,
      title: (m['title'] as String?) ?? '',
      body: (m['body'] as String?) ?? '',
      toolId: m['toolId'] as String?,
      updateAvailable: m['updateAvailable'] == true,
      createdAt: (m['createdAt'] as num?)?.toInt() ?? 0,
    )..read = m['read'] == true;
  }
}
