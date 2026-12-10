/// A question explanation carries its Turkish vocabulary gloss in the source
/// text: "enhance = artırmak, geliştirmek. The treatment improved the rate."
///
/// A reader whose language has no gloss of its own must not be shown the
/// Turkish one, so the gloss is dropped rather than left in a language they
/// did not choose. Turkish readers keep it: it is their language.
library;

final _turkishLetters = RegExp('[çğışöüÇĞİŞÖÜ]');
final _firstSentence = RegExp(r'^([^.]*\.)\s*(.*)$', dotAll: true);

/// [text] without a leading Turkish gloss, when it has one.
String withoutForeignGloss(String text) {
  final m = _firstSentence.firstMatch(text);
  if (m == null) return text;
  final head = m.group(1)!;
  final rest = m.group(2)!;
  if (!head.contains('=') || !_turkishLetters.hasMatch(head)) return text;
  if (rest.trim().isEmpty) return text;
  return rest;
}

/// The explanation a reader in [lang] should see: the translated text when
/// there is one, else the source text with a foreign gloss removed unless
/// [lang] is the gloss language.
String explanationFor({
  required String lang,
  required String? translated,
  required String source,
}) {
  if (translated != null) return translated;
  if (lang == 'tr') return source;
  return withoutForeignGloss(source);
}
