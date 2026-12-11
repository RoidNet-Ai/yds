import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/strings.dart';
import '../../core/l10n/text_direction.dart';

class GlossaryTerm {
  const GlossaryTerm(this.term, this.def, this.termAr, this.defAr);
  final String term;
  final String def;
  final String termAr;
  final String defAr;
}

/// Bundled with the app, so it works offline.
final glossaryProvider = FutureProvider<List<GlossaryTerm>>((ref) async {
  final raw = await rootBundle.loadString('assets/glossary.json');
  final list = jsonDecode(raw) as List<dynamic>;
  return [
    for (final e in list)
      GlossaryTerm(
        e['term'] as String,
        e['def'] as String,
        (e['termAr'] as String?) ?? '',
        (e['defAr'] as String?) ?? '',
      ),
  ];
});

class GlossaryPage extends ConsumerStatefulWidget {
  const GlossaryPage({super.key});

  @override
  ConsumerState<GlossaryPage> createState() => _GlossaryPageState();
}

class _GlossaryPageState extends ConsumerState<GlossaryPage> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    final terms = ref.watch(glossaryProvider).value ?? const <GlossaryTerm>[];
    final q = _q.trim().toLowerCase();
    final shown = terms.where((t) {
      if (q.isEmpty) return true;
      return t.term.toLowerCase().contains(q) ||
          t.def.toLowerCase().contains(q) ||
          t.termAr.contains(q) ||
          t.defAr.contains(q);
    }).toList();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('glossaryTitle'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              key: const Key('glossary_search'),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: context.tr('glossarySearch'),
                border: const OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Expanded(
            child: shown.isEmpty
                ? Center(child: Text(context.tr('glossaryEmpty')))
                : ListView.builder(
                    itemCount: shown.length,
                    itemBuilder: (_, i) {
                      final t = shown[i];
                      final title = ar && t.termAr.isNotEmpty
                          ? t.termAr
                          : t.term;
                      final def = ar && t.defAr.isNotEmpty ? t.defAr : t.def;
                      return ListTile(
                          title: Text(isolateRun(title, Directionality.of(context))),
                          subtitle:
                              Text(isolateRun(def, Directionality.of(context))));
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
