import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yds/core/l10n/strings.dart';

/// No ad-free claims anywhere: the app shows ads and Pro must never be
/// sold as removing them. Covers every locale string, README and store copy.
final _claims = RegExp(
  r'remove ads|ad[- ]?free|ads[- ]free|without ads|no ads|hide (the )?(banner|ads)|'
  r'reklams[ıi]z|reklamlar[ıi] kald[ıi]r|reklam yok|'
  r'sin anuncios|sin publicidad|quitar (los )?anuncios|eliminar (los )?anuncios|'
  r'بدون إعلانات|إزالة الإعلانات|إلغاء الإعلانات|بلا إعلانات|بدون اعلانات|'
  r'विज्ञापन[- ]?मुक्त|बिना विज्ञापन|विज्ञापन हटाएं|विज्ञापन हटाएँ|'
  r'tanpa iklan|bebas iklan|hapus iklan|'
  r'بغیر اشتہار|اشتہارات ہٹائیں|اشتہارات سے پاک',
  caseSensitive: false,
);

void main() {
  test('no ad-free claims in any locale string', () {
    for (final loc in Strings.table.entries) {
      for (final e in loc.value.entries) {
        expect(_claims.hasMatch(e.value), isFalse,
            reason: '${loc.key}/${e.key} makes an ad-free claim');
      }
    }
  });

  test('no ad-free claims in README or store copy', () {
    final files = <File>[File('README.md')];
    final store = Directory('store');
    if (store.existsSync()) {
      files.addAll(store
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.md') || f.path.endsWith('.txt')));
    }
    for (final f in files.where((f) => f.existsSync())) {
      expect(_claims.hasMatch(f.readAsStringSync()), isFalse,
          reason: '${f.path} makes an ad-free claim');
    }
  });
}
