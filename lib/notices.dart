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
  });

  final String id;
  final NoticeKind kind;
  final String title;
  final String body;

  /// For a tool notice: which tool to open when it is tapped.
  final String? toolId;

  /// For an update notice: whether the update is still waiting to be installed.
  bool updateAvailable;

  bool read = false;
}
