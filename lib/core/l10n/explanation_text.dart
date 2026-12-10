import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/question.dart';
import 'gloss_text.dart';
import 'text_direction.dart';

/// Translated explanations by question id, per language. English is the
/// source text stored in the question itself; assets/questions/i18n/ LANG .json
/// carries the translations (this app's differentiator: Arabic explanations).
final explanationsProvider = FutureProvider.family<Map<String, String>, String>(
  (ref, lang) async {
    if (lang == 'en') return const {};
    try {
      final raw = await rootBundle.loadString(
        'assets/questions/i18n/$lang.json',
      );
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map((k, v) => MapEntry(k, v as String));
    } catch (_) {
      return const {};
    }
  },
);

/// The explanation in the app language when a translation exists, else English.
class ExplanationText extends ConsumerWidget {
  const ExplanationText(this.question, {super.key, this.style});
  final Question question;
  final TextStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = Localizations.localeOf(context).languageCode;
    final map = ref.watch(explanationsProvider(lang)).value ?? const {};
    final body = explanationFor(
      lang: lang,
      translated: map[question.id],
      source: question.explanation,
    );
    // An English explanation on an Arabic screen keeps its full stop at the
    // end only when the run is isolated from the right-to-left paragraph.
    return Text(isolateRun(body, Directionality.of(context)), style: style);
  }
}
