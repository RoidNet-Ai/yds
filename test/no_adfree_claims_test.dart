import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Rule (RoidNet-Agent-Rule, rules/ads-and-monetization.md): the free tier
// shows ads and "Remove all ads" is listed among the Pro benefits in every
// language. What is banned is "ad-free" wording and promises that there are
// no ads. The allowed Pro-benefit phrases are stripped before matching.
void main() {
  final allowed = RegExp(
    r'remove all ads|tüm reklamları kaldır|إزالة جميع الإعلانات|إزالة كل الإعلانات|'
    r'supprimer toutes les publicités|hapus semua iklan|semua iklan dihapus|'
    r'tüm reklamları kaldırma|সব বিজ্ঞাপন সরান|সব বিজ্ঞাপন সরিয়ে ফেলুন|'
    r'تمام اشتہارات ہٹائیں|eliminar todos los anuncios|remover todos os anúncios',
    caseSensitive: false,
  );
  final claim = RegExp(
    r'ad[\s-]?free|without ads|no ads|zero ads|ads[\s-]?removal|hide (the )?(banner|ads)|block ads|'
    r'بدون إعلانات|بلا إعلانات|خالٍ من الإعلانات|إخفاء الإعلانات|'
    r'sin anuncios|libre de anuncios|sem (an[uú]ncios|propaganda)|'
    r'reklams[ıi]z|reklam yok|sans publicit|tanpa iklan|বিজ্ঞাপন[- ]?মুক্ত|'
    r'विज्ञापन[- ]?(मुक्त|हटा)|बिना विज्ञापन',
    caseSensitive: false,
  );

  test('no ad-free claims in code, store text or docs', () {
    final hits = <String>[];
    void scan(File f) {
      if (!RegExp(r'\.(dart|txt|md|json|yaml|arb|py)$').hasMatch(f.path)) {
        return;
      }
      if (f.path.contains('questions/') || f.path.contains('tool/')) return;
      var text = f.readAsStringSync();
      if (f.path.endsWith('.dart')) {
        text = text
            .split('\n')
            .where((l) => !l.trimLeft().startsWith('//'))
            .join('\n');
      }
      text = text.replaceAll(allowed, '');
      for (final m in claim.allMatches(text)) {
        hits.add('${f.path}: ${m.group(0)}');
      }
    }

    for (final dir in ['lib', 'fastlane', 'assets', 'store']) {
      final d = Directory(dir);
      if (!d.existsSync()) continue;
      d.listSync(recursive: true).whereType<File>().forEach(scan);
    }
    final readme = File('README.md');
    if (readme.existsSync()) scan(readme);
    expect(hits, isEmpty);
  });
}
