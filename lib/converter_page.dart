import 'package:flutter/material.dart';

import 'account_scope.dart';
import 'theme.dart';
import 'strings.dart';
import 'units.dart';

class ConverterPage extends StatefulWidget {
  const ConverterPage({super.key});

  @override
  State<ConverterPage> createState() => _ConverterPageState();
}

class _ConverterPageState extends State<ConverterPage> {
  /// The converter's own language. English by default, whatever the app is
  /// set to: the tool is a sheet of engineering units and the app's language
  /// has nothing to say about it. Kept on the device, so it comes back the
  /// way he left it.
  bool _ar = false;
  static const String _langKey = 'ms_converter_ar';

  Future<void> _loadLanguage() async {
    try {
      final saved = await AccountScope.getBool(_langKey);
      if (saved != null && mounted) setState(() => _ar = saved);
    } catch (_) {}
  }

  Future<void> _toggleLanguage() async {
    setState(() => _ar = !_ar);
    try {
      await AccountScope.setBool(_langKey, _ar);
    } catch (_) {}
  }

  bool _loading = true;
  Category? _cat;
  Unit? _from;
  Unit? _to;
  final TextEditingController _ctrl = TextEditingController(text: '1');

  @override
  void initState() {
    super.initState();
    _load();
    _loadLanguage();
  }

  /// Sensible starting pair per category (bar -> psi, C -> F, m -> ft ...).
  static const Map<String, List<String>> _defaults = {
    'pressure': ['bar', 'psi'],
    'temperature': ['c', 'f'],
    'length': ['m', 'ft'],
    'flow_volume': ['m3h', 'cfm'],
    'area': ['m2', 'ft2'],
  };

  Unit _pick(Category c, int index) {
    final ids = _defaults[c.id];
    if (ids != null && ids.length > index) {
      for (final u in c.units) {
        if (u.id == ids[index]) return u;
      }
    }
    return c.units[index.clamp(0, c.units.length - 1)];
  }

  Future<void> _load() async {
    await UnitsRepo.load();
    final cats = UnitsRepo.categories;
    final cat = cats.firstWhere(
      (c) => c.id == 'pressure',
      orElse: () => cats.first,
    );
    setState(() {
      _cat = cat;
      _from = _pick(cat, 0);
      _to = _pick(cat, 1);
      _loading = false;
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _pickCategory() async {
    final picked = await showModalBottomSheet<Category>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _CategorySheet(cats: UnitsRepo.categories, ar: _ar),
    );
    if (picked != null && mounted) _selectCategory(picked);
  }

  /// The chosen category decides the starting pair, so the strip and the sheet
  /// land on the same state.
  void _selectCategory(Category picked) {
    setState(() {
      _cat = picked;
      _from = _pick(picked, 0);
      _to = _pick(picked, 1);
    });
  }

  /// The units of the current category that are not on the card right now.
  List<Unit> _remainingUnits(Category cat) => cat.units
      .where((u) => u.id != _from?.id && u.id != _to?.id)
      .toList();

  Future<void> _pickRemaining() async {
    final cat = _cat;
    if (cat == null) return;
    final exclude = <String>{
      if (_from != null) _from!.id,
      if (_to != null) _to!.id,
    };
    final picked = await showModalBottomSheet<Unit>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _UnitSheet(cat: cat, current: _to, exclude: exclude, ar: _ar),
    );
    if (picked != null && mounted) setState(() => _to = picked);
  }

  Future<void> _pickUnit({required bool isFrom}) async {
    final cat = _cat;
    if (cat == null) return;
    final picked = await showModalBottomSheet<Unit>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _UnitSheet(cat: cat, current: isFrom ? _from : _to, ar: _ar),
    );
    if (picked != null && mounted) {
      setState(() {
        if (isFrom) {
          _from = picked;
        } else {
          _to = picked;
        }
      });
    }
  }

  void _swap() {
    setState(() {
      final f = _from;
      _from = _to;
      _to = f;
    });
  }

  /// Result text for a given target unit.
  String _resultFor(Unit target, S s) {
    final cat = _cat;
    final from = _from;
    if (cat == null || from == null) return '';
    if (cat.isNumbers) {
      final out = convertNumber(
        _ctrl.text,
        from.radix ?? 10,
        target.radix ?? 10,
      );
      return out.isEmpty ? '—' : out;
    }
    final v = double.tryParse(_ctrl.text.trim().replaceAll(',', '.'));
    if (v == null) return '—';
    return formatNumber(convert(cat, from, target, v));
  }

  @override
  Widget build(BuildContext context) {
    final s = S(_ar);
    final theme = Theme.of(context);
    final cat = _cat;

    // The tool's direction follows its own language, not the app's.
    return Directionality(
      textDirection: _ar ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
      // The bar reads left to right so the way back is the first thing on the
      // left; the language switch stays at the other end.
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: Directionality(
        textDirection: _ar ? TextDirection.ltr : TextDirection.rtl,
        child: AppBar(
        leading: IconButton(
          icon: Icon(
            Directionality.of(context) == TextDirection.rtl
                ? Icons.chevron_right_rounded
                : Icons.chevron_left_rounded,
            size: 30,
          ),
          onPressed: () => Navigator.of(context).pop(),
          tooltip: s.back,
        ),
        actions: [
          // The tool's own language switch. It changes this screen only: the
          // app's language stays exactly as he set it.
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: TextButton.icon(
              onPressed: _toggleLanguage,
              icon: const Icon(Icons.translate_rounded, size: 17),
              label: Text(
                _ar ? 'English' : 'العربية',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              s.converterTitle,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            if (cat != null)
              Text(
                '${cat.name(_ar)} · ${cat.units.length} ${s.unitsCount}',
                style: TextStyle(
                  fontSize: 11.5,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
          ],
        ),
      ),
      ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                _categoryStrip(s, theme),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                    children: [
                      _inputCard(s, theme),
                      const SizedBox(height: 14),
                      _remainingRow(s, theme),
                    ],
                  ),
                ),
              ],
            ),
      ),
    );
  }

  Widget _inputCard(S s, ThemeData theme) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        children: [
          _unitRow(s: s, theme: theme, isFrom: true),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(child: Divider(color: theme.dividerColor)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Material(
                    color: kBlue.withValues(alpha: 0.14),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _swap,
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(Icons.swap_vert_rounded,
                            size: 20, color: kBlue),
                      ),
                    ),
                  ),
                ),
                Expanded(child: Divider(color: theme.dividerColor)),
              ],
            ),
          ),
          _unitRow(s: s, theme: theme, isFrom: false),
        ],
      ),
    );
  }

  Widget _unitRow({
    required S s,
    required ThemeData theme,
    required bool isFrom,
  }) {
    final unit = isFrom ? _from : _to;
    final label = isFrom ? s.from : s.to;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 44,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
            ),
          ),
        ),
        Expanded(
          child: isFrom
              ? TextField(
                  controller: _ctrl,
                  keyboardType: (_cat?.isNumbers ?? false)
                      ? TextInputType.text
                      : const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: InputDecoration(
                    hintText: s.enterValue,
                    hintStyle: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color:
                          theme.colorScheme.onSurface.withValues(alpha: 0.35),
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  onChanged: (_) => setState(() {}),
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    _resultFor(unit ?? _from!, s),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: kBlue,
                    ),
                  ),
                ),
        ),
        const SizedBox(width: 8),
        Material(
          color: theme.colorScheme.onSurface.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _pickUnit(isFrom: isFrom),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 96),
                    child: Text(
                      unit == null
                          ? ''
                          : (unit.abbr.isNotEmpty ? unit.abbr : unit.name(s.ar)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.expand_more_rounded,
                    size: 17,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The chips on the strip: the current category first, then the ones he
  /// reaches for most, then the rest as they come. The selected chip is
  /// therefore always the first one under his thumb.
  List<Category> _stripCategories() {
    final all = UnitsRepo.categories;
    final byId = {for (final c in all) c.id: c};
    final out = <Category>[];
    void add(String? id) {
      final c = id == null ? null : byId[id];
      if (c != null && !out.contains(c)) out.add(c);
    }

    add(_cat?.id);
    for (final id in const [
      'pressure',
      'temperature',
      'length',
      'area',
      'volume',
      'flow_volume',
    ]) {
      add(id);
    }
    for (final c in all) {
      if (!out.contains(c)) out.add(c);
    }
    return out;
  }

  /// The category strip, open with the screen: the current category is
  /// selected, and "كل الفئات" opens the full list.
  Widget _categoryStrip(S s, ThemeData theme) {
    final cats = _stripCategories();
    final onSurface = theme.colorScheme.onSurface;
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Row(
              children: [
                Text(
                  s.categoryLabel,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: onSurface,
                  ),
                ),
                const Spacer(),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: _pickCategory,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 2, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.grid_view_rounded,
                            size: 16, color: kBlue),
                        const SizedBox(width: 5),
                        Text(
                          s.allCategories,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: kBlue,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 35,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: cats.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final cat = cats[i];
                final selected = cat.id == _cat?.id;
                return Material(
                  color: selected
                      ? kBlue
                      : onSurface.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(18),
                  elevation: 0,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => _selectCategory(cat),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Center(
                        widthFactor: 1,
                        child: Text(
                          cat.name(s.ar),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w600,
                            color: selected
                                ? Colors.white
                                : onSurface.withValues(alpha: 0.8),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  /// One row instead of the long table: the rest of this category's units,
  /// opened only when he wants them.
  Widget _remainingRow(S s, ThemeData theme) {
    final cat = _cat;
    if (cat == null) return const SizedBox.shrink();
    final remaining = _remainingUnits(cat).length;
    if (remaining == 0) return const SizedBox.shrink();
    final onSurface = theme.colorScheme.onSurface;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final align = rtl ? TextAlign.right : TextAlign.left;
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: _pickRemaining,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Row(
              children: [
                Icon(
                  rtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
                  size: 22,
                  color: onSurface.withValues(alpha: 0.45),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        s.remainingUnitsTitle(cat.name(s.ar)),
                        textAlign: align,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: onSurface,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        s.remainingUnitsHint(remaining),
                        textAlign: align,
                        style: TextStyle(
                          fontSize: 11,
                          color: onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CategorySheet extends StatefulWidget {
  const _CategorySheet({required this.cats, required this.ar});

  final List<Category> cats;
  final bool ar;

  @override
  State<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<_CategorySheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final s = S(widget.ar);
    final theme = Theme.of(context);
    final list = widget.cats.where((c) {
      if (_q.trim().isEmpty) return true;
      final q = _q.trim().toLowerCase();
      return c.en.toLowerCase().contains(q) || c.ar.contains(_q.trim());
    }).toList();

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.78,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.dividerColor,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  Text(
                    s.categories,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${widget.cats.length}',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: TextField(
                decoration: InputDecoration(
                  hintText: s.searchCategory,
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  isDense: true,
                  filled: true,
                  fillColor: theme.colorScheme.onSurface.withValues(alpha: 0.05),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (v) => setState(() => _q = v),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final c = list[i];
                  return ListTile(
                    leading: Text(c.icon, style: const TextStyle(fontSize: 20)),
                    title: Text(
                      c.name(s.ar),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${c.units.length} ${s.unitsCount}',
                      style: TextStyle(
                        fontSize: 11,
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                    onTap: () => Navigator.of(context).pop(c),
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

class _UnitSheet extends StatefulWidget {
  const _UnitSheet({
    required this.cat,
    required this.current,
    required this.ar,
    this.exclude = const <String>{},
  });

  final Category cat;
  final Unit? current;
  final bool ar;

  /// Units left out of the list (the pair already on the card).
  final Set<String> exclude;

  @override
  State<_UnitSheet> createState() => _UnitSheetState();
}

class _UnitSheetState extends State<_UnitSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final s = S(widget.ar);
    final theme = Theme.of(context);
    final list = widget.cat.units.where((u) {
      if (widget.exclude.contains(u.id)) return false;
      if (_q.trim().isEmpty) return true;
      final q = _q.trim().toLowerCase();
      return u.en.toLowerCase().contains(q) ||
          u.ar.contains(_q.trim()) ||
          u.abbr.toLowerCase().contains(q);
    }).toList();

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.dividerColor,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  Text(
                    widget.cat.name(s.ar),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: TextField(
                decoration: InputDecoration(
                  hintText: s.searchUnit,
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  isDense: true,
                  filled: true,
                  fillColor: theme.colorScheme.onSurface.withValues(alpha: 0.05),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (v) => setState(() => _q = v),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final u = list[i];
                  final sel = u.id == widget.current?.id;
                  return ListTile(
                    title: Text(
                      u.name(s.ar),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    subtitle: u.abbr.isEmpty
                        ? null
                        : Text(
                            u.abbr,
                            style: TextStyle(
                              fontSize: 11,
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.5),
                            ),
                          ),
                    trailing: sel
                        ? const Icon(Icons.check_rounded,
                            size: 18, color: kBlue)
                        : null,
                    onTap: () => Navigator.of(context).pop(u),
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
