import 'package:flutter/material.dart';

import 'main.dart' show AppScope;
import 'theme.dart';
import 'strings.dart';
import 'units.dart';

class ConverterPage extends StatefulWidget {
  const ConverterPage({super.key});

  @override
  State<ConverterPage> createState() => _ConverterPageState();
}

class _ConverterPageState extends State<ConverterPage> {
  bool _loading = true;
  Category? _cat;
  Unit? _from;
  Unit? _to;
  final TextEditingController _ctrl = TextEditingController(text: '1');

  @override
  void initState() {
    super.initState();
    _load();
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
      builder: (_) => _CategorySheet(cats: UnitsRepo.categories),
    );
    if (picked != null && mounted) {
      setState(() {
        _cat = picked;
        _from = _pick(picked, 0);
        _to = _pick(picked, 1);
      });
    }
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
      builder: (_) => _UnitSheet(cat: cat, current: isFrom ? _from : _to),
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
    final state = AppScope.of(context);
    final s = S(state.ar);
    final theme = Theme.of(context);
    final cat = _cat;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(
            Directionality.of(context) == TextDirection.rtl
                ? Icons.arrow_forward_rounded
                : Icons.arrow_back_rounded,
          ),
          onPressed: () => Navigator.of(context).pop(),
          tooltip: s.back,
        ),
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
                cat.name(s.ar),
                style: TextStyle(
                  fontSize: 11.5,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _pickCategory,
            icon: const Icon(Icons.grid_view_rounded, size: 21),
            tooltip: s.categories,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                    children: [
                      _inputCard(s, theme),
                      const SizedBox(height: 14),
                      _allUnitsCard(s, theme),
                    ],
                  ),
                ),
              ],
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

  Widget _allUnitsCard(S s, ThemeData theme) {
    final cat = _cat;
    final from = _from;
    if (cat == null || from == null) return const SizedBox.shrink();
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Text(
              s.allUnits,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
          ...cat.units.map((u) {
            final isTarget = u.id == _to?.id;
            return InkWell(
              onTap: () => setState(() => _to = u),
              child: Container(
                color: isTarget ? kBlue.withValues(alpha: 0.08) : null,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        u.name(s.ar),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      _resultFor(u, s),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: isTarget ? kBlue : theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 58,
                      child: Text(
                        u.abbr.isNotEmpty ? u.abbr : '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.45),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

class _CategorySheet extends StatefulWidget {
  const _CategorySheet({required this.cats});

  final List<Category> cats;

  @override
  State<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<_CategorySheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S(state.ar);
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
  const _UnitSheet({required this.cat, required this.current});

  final Category cat;
  final Unit? current;

  @override
  State<_UnitSheet> createState() => _UnitSheetState();
}

class _UnitSheetState extends State<_UnitSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S(state.ar);
    final theme = Theme.of(context);
    final list = widget.cat.units.where((u) {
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
