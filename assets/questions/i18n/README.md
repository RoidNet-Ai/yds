# Arabic gloss file: how to write it

`ar.json` is a **gloss dictionary keyed by question id**, not a translation of
the question or of its options. Each entry is:

    "v181": { "term": "launch", "gloss": "يُطلق، يطرح في السوق" }

- `term` - the English word, or the grammar pattern, that the row turns on.
- `gloss` - its meaning in Arabic, drawn as its own line under the explanation.

The app reads exactly this shape (`lib/core/l10n/gloss_asset.dart`,
`GlossEntry{term, gloss}`). There is no per-option Arabic anywhere in this file;
do not add one here.

## Rules the guard enforces

`test/gloss_asset_test.dart` (`glossProblems()`) fails the build when:

1. `term` or `gloss` is empty.
2. `gloss` has no Arabic in it.
3. `gloss` is longer than **nine words** - it has to fit one line.
4. `gloss` uses Latin that the `term` does not name. A grammar term may name its
   own forms: `depend on` may gloss with "on", `interested in` with "in". Any
   other Latin means the gloss drifted into English.
5. A key is not a question id in the bank.

`test/widget_test.dart` and the release gate's G13 check the bank itself; every
question in the bank should have exactly one gloss, so a complete file is
540 entries for 540 questions.

## Register

Write the gloss as a **short Arabic clause** that gives the meaning:

    "term": "falsifying"   "gloss": "تزوير، تحريف"
    "term": "mind + V-ing" "gloss": "بعد mind يأتي الفعل بصيغة -ing"

Do not write a long grammar explanation. Earlier drafts of thirteen grammar rows
were written that way ("الماضي التام: حدث انتهى قبل حدث ماضٍ آخر؛ By the time +
past simple") and the guard rejected them: too long, and Latin the term did not
name. The corrected form is "الماضي التام: حدث انتهى قبل حدث ماضٍ آخر".

## Known class: grammar rows are labelled, not mismatched

On grammar rows the `term` is the pattern label rather than the literal text of
the key option, because the pattern is what the row teaches. A mechanical
comparison of `term` against the key option therefore flags these, and they are
correct as they stand - do not "fix" them into the literal option word:

    g015  at            / good at + V-ing
    g029  did she pass  / not only did she pass (inversion)
    g030  had we reached/ hardly had we reached (inversion)
    g031  than          / no sooner ... than
    g037  working       / mind + V-ing
    g038  answering     / avoid + V-ing
    g039  hearing       / look forward to + V-ing
    g040  to give up    / advise + object + to-infinitive
    v185  draws         / draw inspiration
    v204  took over     / take over
    v227  silent        / remain silent
    v265  common        / in common
    v292  eye           / an eye for detail
    v327  takes         / take seriously

## Adding a language

Copy the shape, not the wording: same key set as `ar.json` (one entry per
question), same register in the target language. A missing or empty file means
that language simply shows no gloss line, so a half-written file is worse than
none - finish the whole key set before committing.
