import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/units.dart';

/// Checks the Dart conversion maths against values produced by the web tool
/// (the same unit database and formulas), so the app cannot drift from it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await UnitsRepo.load();
  });

  test('unit database is complete', () {
    expect(UnitsRepo.categories.length, 50);
    expect(UnitsRepo.unitCount, 576);
  });

  test('linear conversions match the web tool', () {
    final raw = jsonDecode(
      File('test/fixtures_conversions.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final rows = raw['linear'] as List;
    var checked = 0;
    final failures = <String>[];

    for (final row in rows) {
      final r = row as List;
      final catId = r[0] as String;
      final cat = UnitsRepo.categories.firstWhere((c) => c.id == catId);
      final from = cat.units.firstWhere((u) => u.id == r[1]);
      final to = cat.units.firstWhere((u) => u.id == r[2]);
      final value = (r[3] as num).toDouble();
      final expected = (r[4] as num).toDouble();
      final got = convert(cat, from, to, value);
      final diff = (got - expected).abs();
      final tol = expected.abs() * 1e-9 + 1e-12;
      if (diff > tol) {
        failures.add('$catId ${from.id}->${to.id} $value: '
            'expected $expected, got $got');
      }
      checked++;
    }

    expect(failures.take(10).toList(), isEmpty);
    expect(checked, greaterThan(1000));
  });

  test('number systems match the web tool', () {
    final raw = jsonDecode(
      File('test/fixtures_conversions.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    for (final row in raw['numbers'] as List) {
      final r = row as List;
      final out = convertNumber(
        r[0] as String,
        (r[1] as num).toInt(),
        (r[2] as num).toInt(),
      );
      expect(out, (r[3] as String).toUpperCase());
    }
  });

  test('spot checks', () {
    Category cat(String id) =>
        UnitsRepo.categories.firstWhere((c) => c.id == id);
    Unit unit(Category c, String id) =>
        c.units.firstWhere((u) => u.id == id);

    final temp = cat('temperature');
    expect(
      convert(temp, unit(temp, 'c'), unit(temp, 'f'), 100),
      closeTo(212, 1e-9),
    );
    expect(
      convert(temp, unit(temp, 'f'), unit(temp, 'c'), 32),
      closeTo(0, 1e-9),
    );

    final pressure = cat('pressure');
    expect(
      convert(pressure, unit(pressure, 'bar'), unit(pressure, 'psi'), 1),
      closeTo(14.5037738, 1e-6),
    );

    final length = cat('length');
    expect(
      convert(length, unit(length, 'm'), unit(length, 'ft'), 1),
      closeTo(3.280839895, 1e-8),
    );

    final flow = cat('flow_volume');
    expect(
      convert(flow, unit(flow, 'm3h'), unit(flow, 'cfm'), 1),
      closeTo(0.588577779, 1e-8),
    );
  });
}
