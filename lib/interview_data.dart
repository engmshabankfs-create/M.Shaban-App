import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// One heading on the interview screen (general mechanical, HVAC, fire,
/// plumbing). The order in the file is the order on the screen.
class InterviewCategory {
  final String id;
  final String ar;
  final String en;

  const InterviewCategory({required this.id, required this.ar, required this.en});

  String name(bool arabic) => arabic ? ar : en;
}

/// One question and its answer, filed under a category id.
class InterviewQuestion {
  final String id;
  final String category;
  final String q;
  final String a;

  const InterviewQuestion({
    required this.id,
    required this.category,
    required this.q,
    required this.a,
  });

  /// Everything the search field looks at: the question and its answer.
  String get haystack => '$q $a';
}

/// The whole bank, read from the bundled file so new questions are a content
/// change, not a code change.
class InterviewBank {
  final List<InterviewCategory> categories;
  final List<InterviewQuestion> questions;

  const InterviewBank({required this.categories, required this.questions});

  static const empty = InterviewBank(categories: [], questions: []);

  static Future<InterviewBank> load() async {
    try {
      final raw = await rootBundle.loadString('assets/interview.json');
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final cats = <InterviewCategory>[];
      final qs = <InterviewQuestion>[];

      // The content file keeps each category's questions inside it; a flat
      // "questions" list is also accepted so either shape loads.
      for (final item in (map['categories'] as List? ?? const [])) {
        final m = item as Map<String, dynamic>;
        final id = '${m['id']}';
        cats.add(InterviewCategory(
          id: id,
          ar: '${m['title_ar'] ?? m['ar'] ?? m['title_en'] ?? m['en'] ?? ''}',
          en: '${m['title_en'] ?? m['en'] ?? m['title_ar'] ?? m['ar'] ?? ''}',
        ));
        for (final qItem in (m['questions'] as List? ?? const [])) {
          final qm = qItem as Map<String, dynamic>;
          qs.add(InterviewQuestion(
            id: '${qm['id']}',
            category: '${qm['category'] ?? id}',
            q: '${qm['q'] ?? ''}',
            a: '${qm['a'] ?? ''}',
          ));
        }
      }

      for (final item in (map['questions'] as List? ?? const [])) {
        final m = item as Map<String, dynamic>;
        qs.add(InterviewQuestion(
          id: '${m['id']}',
          category: '${m['category'] ?? ''}',
          q: '${m['q'] ?? ''}',
          a: '${m['a'] ?? ''}',
        ));
      }

      return InterviewBank(categories: cats, questions: qs);
    } catch (_) {
      return empty;
    }
  }

  int countFor(String categoryId) =>
      questions.where((q) => q.category == categoryId).length;

  List<InterviewQuestion> inCategory(String categoryId) =>
      questions.where((q) => q.category == categoryId).toList();

  /// Questions whose text or answer contains the term.
  List<InterviewQuestion> matching(String term) {
    final t = term.trim().toLowerCase();
    if (t.isEmpty) return const [];
    return questions
        .where((q) => q.haystack.toLowerCase().contains(t))
        .toList();
  }

  String categoryName(String id, bool arabic) {
    for (final c in categories) {
      if (c.id == id) return c.name(arabic);
    }
    return '';
  }
}
