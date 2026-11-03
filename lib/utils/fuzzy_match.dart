import 'dart:math';

/// Utility untuk pencarian fuzzy string matching dan toleransi typo (auto-correct).
class FuzzyMatch {
  /// Menghitung jarak Levenshtein antara dua string.
  static int levenshteinDistance(String s1, String s2) {
    if (s1 == s2) return 0;
    if (s1.isEmpty) return s2.length;
    if (s2.isEmpty) return s1.length;

    List<int> v0 = List<int>.generate(s2.length + 1, (i) => i);
    List<int> v1 = List<int>.filled(s2.length + 1, 0);

    for (int i = 0; i < s1.length; i++) {
      v1[0] = i + 1;
      for (int j = 0; j < s2.length; j++) {
        final cost = (s1.codeUnitAt(i) == s2.codeUnitAt(j)) ? 0 : 1;
        v1[j + 1] = min(
          v1[j] + 1, // insertion
          min(
            v0[j + 1] + 1, // deletion
            v0[j] + cost, // substitution
          ),
        );
      }
      for (int j = 0; j <= s2.length; j++) {
        v0[j] = v1[j];
      }
    }
    return v1[s2.length];
  }

  /// Membersihkan string: huruf kecil dan buang karakter non-alfanumerik.
  static String normalize(String s) {
    return s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  /// Menghitung skor kemiripan antara 0.0 (tidak mirip) sampai 1.0 (identik).
  static double score(String query, String target) {
    final q = query.trim().toLowerCase();
    final t = target.trim().toLowerCase();

    if (q.isEmpty || t.isEmpty) return 0.0;
    if (q == t) return 1.0;

    final nq = normalize(q);
    final nt = normalize(t);

    if (nq == nt) return 0.99;
    if (nt.startsWith(nq)) return 0.95;
    if (nt.contains(nq)) return 0.85;

    // Fuzzy matching menggunakan Levenshtein pada string yang dinormalisasi
    final dist = levenshteinDistance(nq, nt);
    final maxLen = max(nq.length, nt.length);
    if (maxLen == 0) return 1.0;

    double sim = 1.0 - (dist / maxLen);

    // Cek juga kemiripan per kata (token matching)
    final qTokens = q.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    final tTokens = t.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();

    for (final qToken in qTokens) {
      for (final tToken in tTokens) {
        final nqt = normalize(qToken);
        final ntt = normalize(tToken);
        if (nqt.isNotEmpty && ntt.isNotEmpty) {
          final tDist = levenshteinDistance(nqt, ntt);
          final tMax = max(nqt.length, ntt.length);
          final tokenSim = 1.0 - (tDist / tMax);
          if (tokenSim > sim) {
            sim = max(sim, tokenSim * 0.9);
          }
        }
      }
    }

    return sim;
  }

  /// Menyaring dan mengurutkan daftar nama seller berdasarkan kemiripan tertinggi.
  static List<String> rankMatches(
    String query,
    List<String> candidates, {
    double minScore = 0.45,
    int maxResults = 5,
  }) {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return [];

    final scored = <MapEntry<String, double>>[];
    for (final candidate in candidates) {
      final s = score(cleanQuery, candidate);
      if (s >= minScore) {
        scored.add(MapEntry(candidate, s));
      }
    }

    scored.sort((a, b) => b.value.compareTo(a.value));

    return scored.take(maxResults).map((e) => e.key).toList();
  }
}

