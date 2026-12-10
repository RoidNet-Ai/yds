import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One vocabulary gloss: the English term a question turns on, and its meaning
/// in the reader's language. Data, not prose - the renderer draws it as its own
/// line, so nothing has to be parsed back out of the explanation.
class GlossEntry {
  const GlossEntry({required this.term, required this.gloss});

  final String term;
  final String gloss;

  factory GlossEntry.fromJson(Map<String, dynamic> json) => GlossEntry(
        term: json['term'] as String,
        gloss: json['gloss'] as String,
      );
}

/// Glosses by question id for [lang], from `assets/questions/i18n/<lang>.json`.
/// An absent or empty file means the reader's language has no glosses yet.
final glossProvider = FutureProvider.family<Map<String, GlossEntry>, String>(
  (ref, lang) async {
    try {
      final raw = await rootBundle.loadString('assets/questions/i18n/$lang.json');
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map(
        (k, v) => MapEntry(k, GlossEntry.fromJson(v as Map<String, dynamic>)),
      );
    } catch (_) {
      return const {};
    }
  },
);
