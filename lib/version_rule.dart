// One rule for comparing app versions, in one place.
//
// The numbering restarted at 0.0.1, so a plain numeric comparison stopped being
// the whole story: 0.0.1 is the newest build in the world, and 1.3.47 is a build
// from a generation that was left behind. Every comparison in the app goes
// through this file, so the forced-update screen, the update window and the
// "new version" notification can never disagree about which build is newer.
//
// The trick is rank, not arithmetic: 0.x ranks above every 1.x, so a device on
// 0.0.1 is never held by a send that names 1.3.48, while a device on 1.3.47 is
// held by a send that names 0.0.1 - that send is the migration.

/// The numbers in a version string: "1.3.47+166" reads as [1, 3, 47]. Empty
/// when there is nothing readable in it.
List<int> versionNumbers(String v) {
  final core = v.split('+').first.split('-').first.trim();
  if (core.isEmpty) return const [];
  final out = <int>[];
  for (final part in core.split('.')) {
    final n = int.tryParse(part.trim());
    if (n == null) return const [];
    out.add(n);
  }
  return out;
}

/// Which generation a version belongs to: 2 for 0.x, the numbering that
/// restarted, and 1 for everything else. These ranks are what let 0.0.1 sit
/// above 1.3.47 without pretending that zero is a bigger number than one.
int generationRank(List<int> v) => v.isNotEmpty && v[0] == 0 ? 2 : 1;

/// Compares two version strings by number: 1 when [a] is newer, -1 when it is
/// older, 0 when they are the same, and null when either side cannot be read as
/// numbers at all.
int? compareVersionStrings(String a, String b) {
  final left = versionNumbers(a);
  final right = versionNumbers(b);
  if (left.isEmpty || right.isEmpty) return null;
  for (var i = 0; i < 3; i++) {
    final l = i < left.length ? left[i] : 0;
    final r = i < right.length ? right[i] : 0;
    if (l != r) return l > r ? 1 : -1;
  }
  return 0;
}

/// True when [own] is the version a send named, or past it: the state that ends
/// a forced update.
///
/// A device on a newer generation is never held by a send from an older one, and
/// a device on an older generation is held by a send from the newer one - that
/// is the migration. Within one generation the numbers decide, and a copy that
/// is ahead of the named version counts as done. When either side cannot be read
/// as numbers the two are compared as text, which is how an odd value behaved
/// before this rule existed.
bool isAtOrPast(String wanted, String own) {
  final w = versionNumbers(wanted);
  final o = versionNumbers(own);
  if (w.isEmpty || o.isEmpty) return wanted.trim() == own.trim();
  final wg = generationRank(w);
  final og = generationRank(o);
  if (og != wg) return og > wg;
  // own at or past wanted: the arguments go to the comparison the right way
  // round, which is the one thing a rule like this gets wrong.
  return compareVersionStrings(own, wanted)! >= 0;
}

/// True when [candidate] is genuinely newer than [current]: a newer generation
/// always is, an older one never is, and within one generation the numbers
/// decide. An unreadable side is never "newer", so a stale or missing number can
/// never raise a notice.
bool isNewer(String candidate, String current) {
  final c = versionNumbers(candidate);
  final n = versionNumbers(current);
  if (c.isEmpty || n.isEmpty) return false;
  final cg = generationRank(c);
  final ng = generationRank(n);
  if (cg != ng) return cg > ng;
  return compareVersionStrings(candidate, current)! > 0;
}

/// True when [a] and [b] belong to the same generation of numbering.
bool sameGeneration(String a, String b) {
  final x = versionNumbers(a);
  final y = versionNumbers(b);
  if (x.isEmpty || y.isEmpty) return false;
  return generationRank(x) == generationRank(y);
}

/// True when [candidate] is newer than [current] *and* from the same
/// generation: the test for anything that offers an update to a device.
///
/// A release from another generation is never offered - not the old 1.3.x to a
/// device that already moved to 0.0.x, and not 0.0.1 to a device still on
/// 1.3.x. Moving a device across generations is a decision somebody makes, and
/// it has its own path: the counter on the forced-update screen.
bool isNewerWithinGeneration(String candidate, String current) {
  if (!sameGeneration(candidate, current)) return false;
  final c = compareVersionStrings(candidate, current);
  return c != null && c > 0;
}
