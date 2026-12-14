import 'package:flutter_test/flutter_test.dart';
import 'package:yds/core/l10n/gloss_text.dart';

void main() {
  const source =
      'enhance = artırmak, geliştirmek. The treatment improved the rate.';

  test('an Arabic reader does not see the Turkish gloss', () {
    expect(
      explanationFor(lang: 'ar', translated: null, source: source),
      'The treatment improved the rate.',
    );
  });

  test('an English reader does not see the Turkish gloss either', () {
    expect(
      explanationFor(lang: 'en', translated: null, source: source),
      'The treatment improved the rate.',
    );
  });

  test('a Turkish reader keeps it', () {
    expect(
      explanationFor(lang: 'tr', translated: null, source: source),
      source,
    );
  });

  test('a translated explanation wins over the source', () {
    expect(
      explanationFor(lang: 'ar', translated: 'يعزز.', source: source),
      'يعزز.',
    );
  });

  test('an explanation with no gloss is untouched', () {
    const plain = 'Past perfect: the lecture started before our arrival.';
    for (final l in ['ar', 'en', 'tr']) {
      expect(explanationFor(lang: l, translated: null, source: plain), plain);
    }
  });

  test('a Turkish sentence that is not a gloss is untouched', () {
    const prose = 'Bu soru geçmiş zamanı ölçer. Doğru cevap C şıkkıdır.';
    expect(explanationFor(lang: 'ar', translated: null, source: prose), prose);
  });
}
