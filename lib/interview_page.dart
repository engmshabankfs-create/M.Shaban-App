import 'package:flutter/material.dart';
import 'account_scope.dart';
import 'interview_data.dart';
import 'main.dart' show AppScope;
import 'strings.dart';
import 'theme.dart';

/// Starred questions are kept on the device, apart from the tool favourites.
const String _favKey = 'ms_iq_favs';

Future<Set<String>> _loadFavs() async {
  try {
    return (await AccountScope.getStringList(_favKey) ?? const []).toSet();
  } catch (_) {
    return <String>{};
  }
}

Future<void> _saveFavs(Set<String> favs) async {
  try {
    await AccountScope.setStringList(_favKey, favs.toList());
  } catch (_) {}
}

/// The interview section's first screen: a search field, then one card per
/// category with the number of questions inside it.
class InterviewPage extends StatefulWidget {
  const InterviewPage({super.key});

  @override
  State<InterviewPage> createState() => _InterviewPageState();
}

class _InterviewPageState extends State<InterviewPage> {
  InterviewBank _bank = InterviewBank.empty;
  bool _loaded = false;
  String _term = '';
  Set<String> _favs = {};

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    final bank = await InterviewBank.load();
    final favs = await _loadFavs();
    if (!mounted) return;
    setState(() {
      _bank = bank;
      _favs = favs;
      _loaded = true;
    });
  }

  Future<void> _toggleFav(String id) async {
    setState(() {
      if (!_favs.remove(id)) _favs.add(id);
    });
    await _saveFavs(_favs);
  }

  void _openCategory(String id) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => InterviewQuestionsPage(
          bank: _bank,
          categoryId: id,
          favorites: _favs,
          onToggleFavorite: _toggleFav,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S(state.ar);
    final c = AppColors(state.dark);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final matches = _bank.matching(_term);

    return Scaffold(
      backgroundColor: c.page,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TopBar(
                title: s.interview, subtitle: s.interviewSub, c: c, rtl: rtl),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: _SearchField(
                hint: s.iqSearch,
                c: c,
                rtl: rtl,
                onChanged: (v) => setState(() => _term = v),
              ),
            ),
            Expanded(
              child: !_loaded
                  ? const Center(
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : _term.trim().isNotEmpty
                      ? (matches.isEmpty
                          ? _Empty(
                              title: s.iqNoMatch, body: s.iqEmptyBody, c: c)
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                              itemCount: matches.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, i) {
                                final q = matches[i];
                                return _QuestionCard(
                                  question: q,
                                  categoryName:
                                      _bank.categoryName(q.category, state.ar),
                                  s: s,
                                  c: c,
                                  rtl: rtl,
                                  favorite: _favs.contains(q.id),
                                  onStar: () => _toggleFav(q.id),
                                );
                              },
                            ))
                      : _bank.categories.isEmpty
                          ? _Empty(title: s.iqEmpty, body: s.iqEmptyBody, c: c)
                          : ListView(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                              children: [
                                for (final cat in _bank.categories)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: _CategoryCard(
                                      title: cat.name(state.ar),
                                      count: s.iqCount(_bank.countFor(cat.id)),
                                      c: c,
                                      onTap: () => _openCategory(cat.id),
                                    ),
                                  ),
                              ],
                            ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One category's questions, with a chip row to move between categories and a
/// search field of its own. Every question carries an "answer" button: the
/// answer shows under it and hides again on a second tap.
class InterviewQuestionsPage extends StatefulWidget {
  const InterviewQuestionsPage({
    super.key,
    required this.bank,
    required this.categoryId,
    required this.favorites,
    required this.onToggleFavorite,
  });

  final InterviewBank bank;
  final String categoryId;
  final Set<String> favorites;
  final void Function(String id) onToggleFavorite;

  @override
  State<InterviewQuestionsPage> createState() => _InterviewQuestionsPageState();
}

class _InterviewQuestionsPageState extends State<InterviewQuestionsPage> {
  late String _categoryId = widget.categoryId;
  String _term = '';

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S(state.ar);
    final c = AppColors(state.dark);
    final rtl = Directionality.of(context) == TextDirection.rtl;

    final all = widget.bank.inCategory(_categoryId);
    final t = _term.trim().toLowerCase();
    final list = t.isEmpty
        ? all
        : all.where((q) => q.haystack.toLowerCase().contains(t)).toList();

    return Scaffold(
      backgroundColor: c.page,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TopBar(
              title: widget.bank.categoryName(_categoryId, state.ar),
              subtitle: s.iqCount(all.length),
              c: c,
              rtl: rtl,
            ),
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final cat in widget.bank.categories)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: _Chip(
                        label: cat.name(state.ar),
                        selected: cat.id == _categoryId,
                        c: c,
                        onTap: () => setState(() {
                          _categoryId = cat.id;
                          _term = '';
                        }),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              child: _SearchField(
                hint: s.iqSearch,
                c: c,
                rtl: rtl,
                onChanged: (v) => setState(() => _term = v),
              ),
            ),
            Expanded(
              child: list.isEmpty
                  ? _Empty(
                      title: t.isEmpty ? s.iqEmpty : s.iqNoMatch,
                      body: s.iqEmptyBody,
                      c: c,
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        final q = list[i];
                        return _QuestionCard(
                          question: q,
                          categoryName: null,
                          s: s,
                          c: c,
                          rtl: rtl,
                          favorite: widget.favorites.contains(q.id),
                          onStar: () => setState(() {
                            widget.onToggleFavorite(q.id);
                          }),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.subtitle,
    required this.c,
    required this.rtl,
  });

  final String title;
  final String subtitle;
  final AppColors c;
  final bool rtl;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 2, 16, 2),
      // The way back at the far left, like every other screen.
      child: Row(
        textDirection: rtl ? TextDirection.ltr : TextDirection.rtl,
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: Icon(
              rtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
              size: 30,
              color: c.text,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment:
                  rtl ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  textAlign: rtl ? TextAlign.right : TextAlign.left,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: c.text,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  textAlign: rtl ? TextAlign.right : TextAlign.left,
                  style: TextStyle(fontSize: 11.5, color: c.secondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.hint,
    required this.c,
    required this.rtl,
    required this.onChanged,
  });

  final String hint;
  final AppColors c;
  final bool rtl;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.separator),
      ),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Icon(Icons.search_rounded, size: 20, color: c.secondary),
          ),
          Expanded(
            child: TextField(
              onChanged: onChanged,
              textAlign: rtl ? TextAlign.right : TextAlign.left,
              style: TextStyle(fontSize: 13.5, color: c.text),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: hint,
                hintStyle: TextStyle(fontSize: 13.5, color: c.secondary),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.title,
    required this.count,
    required this.c,
    required this.onTap,
  });

  final String title;
  final String count;
  final AppColors c;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Material(
      color: c.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.separator),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: c.text,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      count,
                      style: TextStyle(fontSize: 11.5, color: c.secondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: c.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                    rtl
                        ? Icons.keyboard_arrow_right_rounded
                        : Icons.keyboard_arrow_left_rounded,
                    size: 22,
                    color: c.accent),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.c,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final AppColors c;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: selected ? c.accent : c.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? c.accent : c.separator),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? Colors.white : c.text,
          ),
        ),
      ),
    );
  }
}

/// A question with its answer button. The answer stays hidden until the button
/// is pressed, and hides again on the next press.
class _QuestionCard extends StatefulWidget {
  const _QuestionCard({
    required this.question,
    required this.categoryName,
    required this.s,
    required this.c,
    required this.rtl,
    required this.favorite,
    required this.onStar,
  });

  final InterviewQuestion question;

  /// Shown above the question in search results; null inside a category.
  final String? categoryName;
  final S s;
  final AppColors c;
  final bool rtl;
  final bool favorite;
  final VoidCallback onStar;

  @override
  State<_QuestionCard> createState() => _QuestionCardState();
}

class _QuestionCardState extends State<_QuestionCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final hasAnswer = widget.question.a.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _open ? c.accent : c.separator),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: widget.rtl
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.start,
                  children: [
                    if (widget.categoryName != null) ...[
                      Text(
                        widget.categoryName!,
                        style: TextStyle(fontSize: 10.5, color: c.secondary),
                      ),
                      const SizedBox(height: 3),
                    ],
                    Text(
                      widget.question.q,
                      textAlign: widget.rtl ? TextAlign.right : TextAlign.left,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.6,
                        fontWeight: FontWeight.w700,
                        color: c.text,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: widget.onStar,
                iconSize: 20,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  widget.favorite
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  color: widget.favorite ? kAmber : c.secondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Align(
            alignment:
                widget.rtl ? Alignment.centerRight : Alignment.centerLeft,
            child: TextButton(
              onPressed:
                  hasAnswer ? () => setState(() => _open = !_open) : null,
              style: TextButton.styleFrom(
                backgroundColor:
                    _open ? c.accent : c.accent.withValues(alpha: 0.12),
                foregroundColor: _open ? Colors.white : c.accent,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                minimumSize: const Size(0, 34),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                _open ? widget.s.iqHide : widget.s.iqAnswer,
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          if (_open && hasAnswer) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: c.separator),
            const SizedBox(height: 10),
            Text(
              widget.question.a,
              textAlign: widget.rtl ? TextAlign.right : TextAlign.left,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.8,
                color: c.text.withValues(alpha: 0.86),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.title, required this.body, required this.c});

  final String title;
  final String body;
  final AppColors c;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 36),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.forum_outlined, size: 34, color: c.secondary),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: c.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, height: 1.7, color: c.secondary),
            ),
          ],
        ),
      ),
    );
  }
}
