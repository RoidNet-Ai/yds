import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/question.dart';
import 'gloss_asset.dart';
import 'gloss_text.dart';
import 'text_direction.dart';

/// The explanation, and the vocabulary gloss when the reader's language has
/// one. Glosses are data (`assets/questions/i18n/<lang>.json`, keyed by question
/// id) drawn as their own line, never parsed back out of the sentence.
class ExplanationText extends ConsumerWidget {
  const ExplanationText(this.question, {super.key, this.style});
  final Question question;
  final TextStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = Localizations.localeOf(context).languageCode;
    final glosses = ref.watch(glossProvider(lang)).value ?? const {};
    // Turkish readers keep the gloss that is written into the source text; for
    // everyone else the fallback strip removes it, and the gloss line below
    // carries the meaning in their own language instead.
    final body = explanationFor(
      lang: lang,
      translated: null,
      source: question.explanation,
    );
    final gloss = glosses[question.id];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(isolateRun(body, Directionality.of(context)), style: style),
        if (gloss != null) ...[
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              children: [
                // The English term is isolated so it stays left-to-right inside
                // a right-to-left line.
                TextSpan(
                  text: '\u2066${gloss.term}\u2069',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                TextSpan(text: '  ${gloss.gloss}'),
              ],
            ),
            style: (style ?? Theme.of(context).textTheme.bodyMedium)?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
      ],
    );
  }
}
