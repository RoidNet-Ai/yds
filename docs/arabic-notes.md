# Arabic notes - YDS & YÖKDİL Vocab Prep

Read this before adding or changing an Arabic string in this app.

## What an audit found (20 December 2026)

Strings changed: 5 - 4 wrong word (a count with its noun dropped), 1 in the
support message.

Four count strings had lost their noun, and three of them are rendered on their
own as a card subtitle, so the reader saw bare numbers with nothing saying what
they counted:

- `practiceTileSub` read "{n}  ·  تم {a}/{n}  ·  {m}" for "{n} questions ·
  {a}/{n} done · {m} missed" - a reader saw "40 · تم 12/40 · 7" and had no way to
  know what the 7 was. Now عدد الأسئلة: {n} · تم {a}/{n} · أخطأت في {m}.
- `examQuestions` and `questionsCount` were each a bare "{n}" for "{n} questions".
  Now عدد الأسئلة: {n}.
- `homeStreak` read "سلسلة {n}" for "{n}-day streak" - a streak with no unit. Now
  أيام متتالية: {n}.

The phrasing avoids the Arabic count-form problem on purpose: "عدد الأسئلة: 5"
and "أيام متتالية: 5" are correct for one, two, five and forty, where "{n} سؤالًا"
is wrong at one and at five. This app does carry full Arabic count forms for the
keys that need them (`_arCountForms`), but a noun in the genitive after a number
is not one of the cases it can fix from a single string.

The fifth is in `lib/core/config/app_config.dart`, the prefilled WhatsApp message:
"خدمات تطوير التطبيقات مخصصة" left the adjective stranded with nothing to agree
with, and "أنا قادم من تطبيق" was a calque of "I am coming from the app". The same
sentence, identical to the letter, is in bedtimestories and collage.arabic - it is
per-app boilerplate, not a shared table, so it has to be fixed app by app.

## A trap this pass fell into twice

The table writes some entries across two lines. An extractor that reads one line
at a time reports those keys as missing, and a second pass that "adds them back"
breaks the build with duplicate keys - the analyzer catches it as
equal_keys_in_const_map. It happened here and in mileagetracker. The first pass on
this app reported five keys missing from Arabic and six missing from English; all
eleven were present, written across two lines. Nothing was missing and the edit
was reverted before it was committed. Parse these tables as Dart.

## How much was looked at

UI: 260 English keys and their 261 Arabic keys, all read (the extra Arabic key is
a count form). The Arabic and English tables are at parity - checked after the
false positive above, key by key.

Content: the questions themselves are English, as `questionsEnglishNote` says, so
the Arabic in this app's content is the gloss layer. `assets/questions/i18n/ar.json`
holds 540 glosses; checked structurally (none empty, every one carrying Arabic,
none with the term left untranslated) and spot-read, not read in full.
`assets/glossary.json` holds 24 termAr/defAr pairs; spot-read. Latin words inside
a gloss ("to", "ing") are deliberate - it is a grammar explanation about English.

## Digits: Latin, and the separator stays as the locale has it

This app used to write Arabic-Indic numerals inside Arabic strings (١٠, ٢٠) and
its `test/arabic_digits_test.dart` enforced that. The owner's rule of 15 December
2026 is the opposite and is fleet-wide: every screen, screenshot and store asset
shows 0-9. Applied here.

- 25 digit characters in the Arabic table and 6 in glossary.json are Latin now.
- The guard was inverted rather than deleted: it now fails on Arabic-Indic digits
  in Arabic text, with the same exemptions (URLs, {n} placeholders, interpolation,
  format specifiers). Deleting a guard because it points the wrong way leaves the
  next person with none.
- The decimal and thousands separators stay as the locale writes them - a comma in
  Turkish and Arabic is correct. The rule is about digit glyphs, not punctuation.
  Do not "fix" a comma to a point: that would be a new defect made while fixing an
  old one.
- The screenshots did not move: the numbers on those screens come from `intl` at
  runtime and were already Latin, so only literals changed.

## The three cross-string checks

One word for two things: none found. One thing with two names: none found -
التدريب is practice, الاختبار التجريبي is the mock, البنك is the question bank,
and the paywall keeps those three apart. Register: MSA throughout, no dialect.
The app name in Arabic ("YDS: مفردات وقواعد") drops YÖKDİL, but so does the
Turkish in-app name ("YDS Kelime ve Dil Bilgisi"), and the Arabic disclaimer does
name YDS, YÖKDİL and YDT - so that is the product's naming, not a translation
loss.

## How much was looked at

UI: 260 of 260 English keys against 261 Arabic, complete. Content: 540 glosses
checked structurally and sampled; 24 glossary pairs sampled.

Gates, run here: Flutter 3.50.3, `flutter analyze` no issues, `flutter test` 85
passed, 3 skipped. No l10n generation in this repo (the table is hand-written).
