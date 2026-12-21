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

## Third read, 21 December 2026 (a third reader, full table)

The table now holds 270 keys in en and 270 in ar (it was 260 when the pass above
was written). All 270 pairs were read again, key by key.

Strings changed: 11 Arabic. Ten are the same defect the earlier pass began to fix
and did not finish - a count with its noun dropped - plus two dropped claims and
one idiom.

Counts with no noun, so the reader sees a bare number:

- `planSuggested` read الهدف اليومي المقترح: {n} for "Suggested daily goal: {n}
  questions". Now عدد الأسئلة المقترحة يوميًا: {n}.
- `settingsDailyGoalSub` read {n} يوميًا for "{n} questions per day". Now عدد
  الأسئلة يوميًا: {n}.
- `goalPlan` read {n} يوميًا تغطي كل الأسئلة ({total}) في نحو {days} for "{n}
  questions a day covers all {total} questions in about {days} days" - both
  numbers bare. Now عدد الأسئلة اليومي {n} يغطي كل الأسئلة ({total}) في نحو
  {days} يومًا.
- `planDaysLeft` read متبقٍ {n} for "{n} days left" and `examResumeBody` ended
  متبقي نحو {min} for "about {min} min left". Now أيام متبقية: {n} and متبقي نحو
  {min} دقيقة.
- `homeOfBank` read تمت الإجابة عن {done} من {total} for "{done} of {total}
  questions answered". Now من أصل {total} سؤالًا.
- `planReminderBody` read هدف اليوم: {n} for "Today's goal: {n} questions". Now
  هدف اليوم: {n} من الأسئلة.

The phrasing with عدد and أيام متبقية is the same device the earlier pass used,
and for the same reason: "عدد الأسئلة: 5" is right at one, two, five and forty
where "{n} سؤالًا" is wrong at one and at five.

Dropped claims, both about the app's own selling point:

- `welcomeSub` said وكل إجابة مشروحة for "every answer explained with its Turkish
  meaning" - the Turkish meaning, which is the whole promise of the app, was
  missing. Now بمعناها التركي.
- `tagline` said "with Turkish meanings and mini tests" in English and left the
  Turkish meanings out in Arabic. Added.

Idiom and title:

- `statsWorstCategory` read يحتاج عملًا for "Needs work" - a calque that says the
  topic needs a job. Now يحتاج تحسينًا.
- `welcomeTitle` read تحضّر لامتحان YDS, an instruction, for the title "YDS
  Vocabulary Prep". Now تحضير مفردات YDS.

Left alone: the app name drops YÖKDİL in Arabic, as recorded above; `disclaimerBody`
opens with the Turkish in-app name (YDS Kelime) where the English opens with
"YDS & YÖKDİL" - the next sentence names YÖKDİL in both languages, so nothing is
lost.

## How much was looked at (third read)

270 of 270 keys, pair by key. The content glosses (`assets/questions/i18n/ar.json`,
540 glosses) and `assets/glossary.json` (24 pairs) were not re-read in this pass -
the earlier pass checked them structurally and sampled them, and that is still the
limit. No UI string is outside the table.

Gates, run here on Flutter 3.50.3: `flutter analyze --no-fatal-infos` reports no
issues. `flutter test` did not finish in this environment: with 16 parallel
workers the Dart compiler crashed loading `test/null_extra_test.dart` ("The Dart
compiler exited unexpectedly"), which is the toolchain running out of room, not a
test result - that file passes on its own in five seconds. The full suite is
still to be run on a machine with more memory, and this is declared as a gap
rather than reported as green.

## A class half-fixed looks done

Read the strings as a class, not one at a time. Three classes have bitten this
audit four separate times: a count with its noun dropped ("{n}" where the English
says "{n} questions"), one label for two different actions, and one thing named
two ways in the same app. When you fix one member of a class, find every other
member in the same file before you close the app - the next reader will not
re-open it, and a half-fixed class reads exactly like a finished one. In this
fleet the count strings are the ones most often left half-fixed: check every
string whose English contains a number.

## Third read, continued: the 540 glosses

Provenance first, because it changes what "verified" can mean here. `ar.json` is
not a machine translation of a source text and not inherited from a dictionary:
it is one hand-written gloss per question, keyed by question id, with its own
rules in `assets/questions/i18n/README.md` (nine words maximum, Arabic required,
no Latin the term does not name) and a guard, `test/gloss_asset_test.dart`, that
enforces them. So each gloss was written for its own question. What this pass can
check is that the gloss gives the meaning the question turns on - not that it
matches an authoritative Arabic dictionary, which nobody has compared it to.

All 540 glosses were read, term and gloss together. Then, because a gloss can be
right as a phrase and wrong for its sentence, 30 were drawn at random and checked
against their question and its key. All 30 fit, including the ones where a word
has several senses: `layout` in "the layout of the old quarter" (تخطيط), `field`
as a verb (يتلقّى), `measured` as a person's manner (متّزن), `outstanding` as a
performance (بارز).

Strings changed: 2, both the same defect - a gloss that repeated its own verb
instead of adding anything.

- `v061` protect: يحمي، يحمي من -> يحمي، يقي من
- `v281` halt: يوقف، يوقف التقدّم -> يوقف، يعطّل الحركة

A mechanical sweep over all 540 found no other gloss that repeats its own first
word, and the five pairs that share a gloss text are real synonyms (exceptional /
phenomenal, raise / hike, confluence / junction, proclaimed / declared, Despite /
in spite of).

## How much was looked at (now complete for this app)

UI: 270 of 270 keys. Content: 540 of 540 glosses read, 30 of them cross-checked
against their question and key; `assets/glossary.json` (24 term/definition pairs)
was not re-read in this pass and stands on the earlier spot-read. Nothing in this
app is unread except those 24 pairs.

Gates: `flutter analyze --no-fatal-infos` no issues. `flutter test` was run in two
halves at three workers - 41 and 46 tests, all passing, 3 skipped. The whole suite
in one command still crashes the Dart compiler in this environment; that is
written up separately in `docs/dart-compiler-crash.md`.

## A note on the base, for the next agent

The push for the gloss pass was rejected because `origin/main` moved while the
reading was going on: a commit pinning Flutter to 3.50.3 in both workflows landed
at a56eef0 between the fetch and the push. The change was re-cut on the new base
rather than forced, which is why the base sha in that commit message is a56eef0
and not the commit the work started from. The base in this repo can move under a
reader; fetch again before committing and do not force a push.
