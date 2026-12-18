import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// One unit inside a category.
class Unit {
  final String id;
  final String en;
  final String ar;
  final String abbr;

  /// Factor to the category base unit. Null for units with a custom relation.
  final double? factor;

  /// Base for the number-systems category.
  final int? radix;

  /// True when this unit converts with its own formula (temperature, API, fuel...).
  final bool custom;

  const Unit({
    required this.id,
    required this.en,
    required this.ar,
    required this.abbr,
    this.factor,
    this.radix,
    this.custom = false,
  });

  String name(bool ar) => ar ? this.ar : en;

  factory Unit.fromJson(Map<String, dynamic> j) => Unit(
        id: j['id'] as String,
        en: j['en'] as String,
        ar: j['ar'] as String,
        abbr: (j['abbr'] as String?) ?? '',
        factor: (j['f'] as num?)?.toDouble(),
        radix: (j['radix'] as num?)?.toInt(),
        custom: j['custom'] == 1 || j['custom'] == true,
      );
}

/// One measurement category (50 of them, same set as the web tool).
class Category {
  final String id;
  final String en;
  final String ar;
  final String icon;
  final String type; // linear | number
  final List<Unit> units;

  const Category({
    required this.id,
    required this.en,
    required this.ar,
    required this.icon,
    required this.type,
    required this.units,
  });

  String name(bool ar) => ar ? this.ar : en;

  bool get isNumbers => type == 'number';

  factory Category.fromJson(Map<String, dynamic> j) => Category(
        id: j['id'] as String,
        en: j['en'] as String,
        ar: j['ar'] as String,
        icon: (j['icon'] as String?) ?? '',
        type: (j['type'] as String?) ?? 'linear',
        units: (j['units'] as List)
            .map((e) => Unit.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// Loads the unit database bundled in assets/units.json.
class UnitsRepo {
  static List<Category> categories = const [];
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    final raw = await rootBundle.loadString('assets/units.json');
    final map = jsonDecode(raw) as Map<String, dynamic>;
    categories = (map['categories'] as List)
        .map((e) => Category.fromJson(e as Map<String, dynamic>))
        .toList();
    _loaded = true;
  }

  static int get unitCount =>
      categories.fold(0, (sum, c) => sum + c.units.length);
}

/// Conversion to the category base unit.
double toBase(Category c, Unit u, double v) {
  switch ('${c.id}:${u.id}') {
    case 'temperature:c':
      return v + 273.15;
    case 'temperature:f':
      return (v - 32) * 5 / 9 + 273.15;
    case 'temperature:r':
      return v * 5 / 9;
    case 'temperature:re':
      return v * 1.25 + 273.15;
    case 'temperature:ro':
      return (v - 7.5) * 40 / 21 + 273.15;
    case 'temperature:de':
      return 373.15 - v * 2 / 3;
    case 'temperature:n':
      return v * 100 / 33 + 273.15;
    case 'density:api':
      return 141.5 / (v + 131.5) * 999.016;
    case 'fuel:l_100km':
      return v == 0 ? double.nan : 100 / v;
    case 'fuel:gal_100mi':
      return v == 0 ? double.nan : 235.214583 / v;
    case 'fuel:l_h':
      return v;
    case 'light:lm':
      return v;
    case 'concentration:mol_l':
      return v * 1000;
  }
  return v * (u.factor ?? 1);
}

/// Conversion back from the category base unit.
double fromBase(Category c, Unit u, double v) {
  switch ('${c.id}:${u.id}') {
    case 'temperature:c':
      return v - 273.15;
    case 'temperature:f':
      return (v - 273.15) * 9 / 5 + 32;
    case 'temperature:r':
      return v * 9 / 5;
    case 'temperature:re':
      return (v - 273.15) * 0.8;
    case 'temperature:ro':
      return (v - 273.15) * 21 / 40 + 7.5;
    case 'temperature:de':
      return (373.15 - v) * 1.5;
    case 'temperature:n':
      return (v - 273.15) * 33 / 100;
    case 'density:api':
      return 141.5 / (v / 999.016) - 131.5;
    case 'fuel:l_100km':
      return v == 0 ? double.nan : 100 / v;
    case 'fuel:gal_100mi':
      return v == 0 ? double.nan : 235.214583 / v;
    case 'fuel:l_h':
      return v;
    case 'light:lm':
      return v;
    case 'concentration:mol_l':
      return v / 1000;
  }
  return v / (u.factor ?? 1);
}

/// Converts [value] from [from] to [to] inside [c].
double convert(Category c, Unit from, Unit to, double value) {
  final base = toBase(c, from, value);
  return fromBase(c, to, base);
}

/// Number-systems conversion (bin / oct / dec / hex / base 32 / base 36).
String convertNumber(String input, int fromRadix, int toRadix) {
  final text = input.trim().toLowerCase();
  if (text.isEmpty) return '';
  final big = BigInt.tryParse(text, radix: fromRadix);
  if (big == null) return '';
  return big.toRadixString(toRadix).toUpperCase();
}

/// Human formatting: no trailing zeros, exponent only for very large / small.
String formatNumber(double v) {
  if (v.isNaN || v.isInfinite) return '—';
  if (v == 0) return '0';
  final a = v.abs();
  if (a >= 1e12 || a < 1e-7) {
    var s = v.toStringAsExponential(5);
    s = s.replaceFirst(RegExp(r'0+e'), 'e');
    return s;
  }
  var s = v.toStringAsFixed(6);
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    s = s.replaceFirst(RegExp(r'\.$'), '');
  }
  return s;
}
