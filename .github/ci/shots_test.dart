import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';
// The app builds its widgets from package:material_ui, a re-hosted copy of the
// material library with its own Scaffold, InkWell, NavigationBar and the rest. A
// walker importing flutter/material.dart gets classes the app never builds, so
// every byType below finds nothing and falls back to pixels: that is how the
// Arabic tab walk came to treat the leftmost target as home in every repo.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:yds/main.dart' as app;

Future<void> pumpFor(WidgetTester t, int ms) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

const _go = [
  'next',
  'continue',
  'start',
  'get started',
  'begin',
  'done',
  "let's go",
  'ok',
  'got it',
  'accept',
  'ileri',
  'i\u0307leri',
  'devam',
  'ba\u015fla',
  'basla',
  'bitti',
  'tamam',
  'kabul',
  '\u0627\u0644\u062a\u0627\u0644\u064a',
  '\u0645\u062a\u0627\u0628\u0639\u0629',
  '\u0627\u0628\u062f\u0623',
  '\u062a\u0645',
  '\u0645\u0648\u0627\u0641\u0642',
];

// The shell's own tab bar, found by widget type: a card chevron sitting in the
// same bottom strip is never mistaken for a tab.
// Destination order in the widget tree is the logical order: index 0 is home
// in every locale. This used to sort the centres by dx and call the leftmost
// tab home. In an RTL shell the leftmost destination is the LAST one, usually
// settings, so the reset tap and the home scroll photographed settings and
// called it home.
List<Offset> navTargets(WidgetTester t) {
  final res = <Offset>[];
  for (final bar in find.byType(NavigationBar).evaluate()) {
    for (final e
        in find
            .descendant(
              of: find.byElementPredicate((x) => x == bar),
              matching: find.byType(NavigationDestination),
            )
            .evaluate()) {
      try {
        res.add(t.getCenter(find.byElementPredicate((x) => x == e)));
      } catch (_) {}
    }
  }
  // No geometry fallback: the element order is the app's own destination order,
  // which is logical order and is already correct in Arabic. A bar that cannot be
  // read here returns empty, and requireNavTargets() is what fails loudly.
  return res;
}

// The tab bar, or a loud stop. A finder that cannot resolve is a broken harness,
// not a screen without tabs, and it must never fall back to geometry: the pixel
// fallback is what let the leftmost target be read as home in Arabic, in every
// repo, for weeks.
List<Offset> requireNavTargets(WidgetTester t, String where) {
  final found = navTargets(t);
  if (found.length >= 2) return found;
  final texts = find
      .byType(Text)
      .evaluate()
      .map((e) => ((e.widget as Text).data ?? '').trim())
      .where((s) => s.isNotEmpty)
      .take(10)
      .join(' | ');
  throw StateError(
    '$where: the tab bar did not resolve - ${found.length} targets '
    'from ${find.byType(NavigationBar).evaluate().length} NavigationBar widgets; '
    'texts on screen: $texts',
  );
}

Offset? goButton(WidgetTester t) {
  Offset? best;
  for (final e in find.byType(Text).evaluate()) {
    final w = e.widget as Text;
    final s = (w.data ?? w.textSpan?.toPlainText() ?? '').trim().toLowerCase();
    if (s.isEmpty) continue;
    if (!(_go.contains(s) ||
        _go.any((k) => k.length > 3 && s.startsWith(k)) ||
        s.startsWith('start ') ||
        s.startsWith('ba\u015fla') ||
        s.startsWith('\u0627\u0628\u062f\u0623')))
      continue;
    try {
      final c = t.getCenter(find.byElementPredicate((x) => x == e));
      if (best == null || c.dy > best.dy) best = c;
    } catch (_) {}
  }
  if (best != null) return best;
  final size = t.view.physicalSize / t.view.devicePixelRatio;
  for (final e in find.byType(Text).evaluate()) {
    final w = e.widget as Text;
    final s = (w.data ?? '').trim().toLowerCase();
    if (s.isEmpty ||
        s == 'back' ||
        s == 'skip' ||
        s == 'geri' ||
        s.startsWith('skip'))
      continue;
    try {
      final c = t.getCenter(find.byElementPredicate((x) => x == e));
      if (c.dy > size.height * 0.85 &&
          c.dy < size.height - 4 &&
          (best == null || c.dx > best.dx))
        best = c;
    } catch (_) {}
  }
  return best;
}

Offset? closeIcon(WidgetTester t) {
  final size = t.view.physicalSize / t.view.devicePixelRatio;
  Offset? best;
  for (final e in find.byType(Icon).evaluate()) {
    final w = e.widget as Icon;
    if (w.icon != Icons.close && w.icon != Icons.cancel) continue;
    try {
      final c = t.getCenter(find.byElementPredicate((x) => x == e));
      if (c.dy < size.height * 0.25 && (best == null || c.dy < best.dy))
        best = c;
    } catch (_) {}
  }
  return best;
}

String pageSig(WidgetTester t) {
  final parts = <String>[];
  for (final e in find.byType(Text).evaluate().take(40)) {
    final w = e.widget as Text;
    final s = (w.data ?? w.textSpan?.toPlainText() ?? '').trim();
    if (s.isNotEmpty) parts.add(s);
  }
  return parts.join('|');
}

/// The label under the navigation destination nearest [at], or null.
String? navLabelAt(WidgetTester t, Offset at) {
  final size = t.view.physicalSize / t.view.devicePixelRatio;
  String? best;
  var bestD = double.infinity;
  for (final e in find.byType(Text).evaluate()) {
    final w = e.widget as Text;
    final s = (w.data ?? w.textSpan?.toPlainText() ?? '').trim();
    if (s.isEmpty || s.length > 24) continue;
    final ro = e.renderObject;
    if (ro is! RenderBox || !ro.hasSize) continue;
    final c = ro.localToGlobal(ro.size.center(Offset.zero));
    if (c.dy < size.height * 0.85) continue;
    final d = (c - at).distance;
    if (d < bestD) {
      bestD = d;
      best = s;
    }
  }
  return best;
}

/// The screen a frame belongs to, as a name two frames can be compared by.
String screenMarker(WidgetTester t, {Offset? at}) {
  final top = stackTop(t)?.top ?? '';
  final route = top.replaceFirst(RegExp(r'#[^#]*$'), '');
  if (at != null) {
    final label = navLabelAt(t, at);
    if (label != null && label.isNotEmpty) {
      return route.isEmpty ? 'tab:$label' : '$route :: tab:$label';
    }
  }
  final size = t.view.physicalSize / t.view.devicePixelRatio;
  final cutoff = size.height * 0.22;
  final looksNumeric = RegExp(r'^[0-9:.,/ %+-]+$');
  String title = '';
  var bestY = double.infinity;
  for (final e in find.byType(Text).evaluate().take(40)) {
    final w = e.widget as Text;
    final s = (w.data ?? w.textSpan?.toPlainText() ?? '').trim();
    if (s.length < 4 || looksNumeric.hasMatch(s)) continue;
    final ro = e.renderObject;
    if (ro is! RenderBox || !ro.hasSize) continue;
    final y = ro.localToGlobal(Offset.zero).dy;
    if (y > cutoff || y >= bestY) continue;
    bestY = y;
    title = s.length > 48 ? s.substring(0, 48) : s;
  }
  if (title.isEmpty) return route;
  return route.isEmpty ? title : '$route :: $title';
}

Offset? midRow(WidgetTester t) {
  final size = t.view.physicalSize / t.view.devicePixelRatio;
  Offset? best;
  var bestD = 1e9;
  for (final e in find.byType(Text).evaluate()) {
    final w = e.widget as Text;
    final s = (w.data ?? '').trim();
    if (s.length < 4) continue;
    try {
      final c = t.getCenter(find.byElementPredicate((x) => x == e));
      if (c.dy < size.height * 0.22 || c.dy > size.height * 0.85) continue;
      final d = (c.dy - size.height * 0.5).abs();
      if (d < bestD) {
        bestD = d;
        best = c;
      }
    } catch (_) {}
  }
  return best;
}

const _cta = [
  'mock exam',
  'exam simulator',
  'full exam',
  'practice test',
  'deneme s\u0131nav\u0131',
  'quick',
  'flashcards',
  'quiz',
  'study plan',
  '\u00e7al\u0131\u015fma plan\u0131',
];

Offset? ctaButton(WidgetTester t) {
  final size = t.view.physicalSize / t.view.devicePixelRatio;
  Offset? best;
  for (final e in find.byType(Text).evaluate()) {
    final w = e.widget as Text;
    final s = (w.data ?? '').trim().toLowerCase();
    if (s.isEmpty) continue;
    if (!_cta.any((k) => s.contains(k))) continue;
    try {
      final c = t.getCenter(find.byElementPredicate((x) => x == e));
      if (c.dy < size.height * 0.15 || c.dy > size.height * 0.9) continue;
      if (best == null || c.dy < best.dy) best = c;
    } catch (_) {}
  }
  return best;
}

// Where the navigation stack stands: how many routes are stacked, and which one is
// on top. Both, because neither alone is arrival. Depth alone misses a replace, which
// keeps the depth and swaps the screen. canPop alone is wrong at depth two: standing
// on a pushed screen, every push is canPop-true before and after the tap, so a correct
// tap read as no navigation and the screen behind it became unphotographable.
class StackTop {
  const StackTop(this.depth, this.top);
  final int depth;
  final String top;
  @override
  String toString() => 'depth $depth, top $top';
}

// The pages-based navigator's stack, or null when this navigator does not use the
// pages API. Null is not "no navigation": it means this walker cannot judge arrival
// here, and the caller records a named gap instead of guessing from a boolean that
// means something else.
// A stack top, from whichever navigator this app uses.
//
// The pages API is the clean read where it exists, but it is empty on a Navigator
// 1.0 app even while routes are pushed, and null here means "unmeasured", which the
// tap steps record as a gap. That is how one capture lost cta and detail with the
// taps having worked: the walker could not see the stack, so it blamed the app.
//
// When pages is empty the stack is read from the routes themselves. A route is on
// the stack while it is active, and the one on top is the current one, so counting
// the active routes is the depth and naming the current route is the top.
StackTop? stackTop(WidgetTester t) {
  final f = find.byType(Navigator);
  if (f.evaluate().isEmpty) return null;
  try {
    final pages = t.state<NavigatorState>(f.first).widget.pages;
    if (pages.isNotEmpty) {
      final last = pages.last;
      final name = last.name == null ? '' : ':${last.name}';
      final key = last.key == null ? '' : '#${last.key}';
      return StackTop(pages.length, '${last.runtimeType}$name$key');
    }
  } catch (_) {
    // A navigator that cannot be read here is not the end of it: the routes below
    // may still be visible.
  }
  try {
    final active = <Route<dynamic>>{};
    Route<dynamic>? current;
    for (final e in t.allElements) {
      // ModalRoute.of registers the element as a dependent of that route, and a
      // deactivated element is not a descendant of it any more: asking about one is
      // what made the canary throw a framework assertion during the next rebuild.
      if (!e.mounted) continue;
      Route<dynamic>? r;
      try {
        r = ModalRoute.of(e);
      } catch (_) {
        r = null;
      }
      if (r == null || !r.isActive) continue;
      active.add(r);
      if (r.isCurrent) current = r;
    }
    if (active.isEmpty || current == null) return null;
    // The route's own identity, not only its type and name: two pushes of the same
    // route type with no name are two different screens, and comparing type and name
    // alone reads the second one as no navigation at all - which is the defect this
    // fallback exists to fix, one level down.
    final name = current.settings.name == null
        ? ''
        : ':${current.settings.name}';
    return StackTop(
      active.length,
      '${current.runtimeType}$name#${current.hashCode}',
    );
  } catch (_) {
    return null;
  }
}

// Which arrival fact fired, or null when neither did. Pure, so the test suite can
// hold the cases: a push at depth one, a push from depth two, a replace that keeps
// the depth, and a tap that changed nothing.
String? arrivalReason(StackTop? before, StackTop? after) {
  if (before == null || after == null) return null;
  if (after.depth > before.depth)
    return 'depth ${before.depth} -> ${after.depth}';
  if (after.top != before.top)
    return 'the top of the stack changed to ${after.top}';
  return null;
}

/// Record a screen the walk cannot photograph, with the reason it cannot.
void _gap(
  String dirPath,
  String id,
  String why, {
  String reason = 'no-arrival',
}) {
  debugPrint('GAP $id: $why; no frame is named $id');
  File('$dirPath/manifest.txt').writeAsStringSync(
    '- $id#0 not-applicable:$reason\n',
    mode: FileMode.append,
  );
}

/// Bring the home screen back to the top of its own content.
///
/// The scroll step leaves the home screen part-way down, and a pop back to the shell
/// does not reset a ScrollController: the offset survives the route. Anything the
/// walker looks for above the fold - a call-to-action card, a primary button - is
/// invisible from there, and a step that looked anyway would name a gap the app does
/// not have. The pre-state is enforced rather than assumed: shell first, then offset
/// zero, and the step throws if it cannot get there.
Future<void> homeToTop(WidgetTester t, Offset homeTab) async {
  for (var i = 0; i < 4; i++) {
    final nav = navTargets(t);
    if (nav.isEmpty) break;
    if (nav.length >= 2) {
      await t.binding.handlePopRoute();
      await pumpFor(t, 1000);
      continue;
    }
    break;
  }
  final nav = navTargets(t);
  if (nav.isEmpty) {
    throw StateError(
      'the shell bar is not on screen, so the walk cannot return to the '
      'home screen at offset zero',
    );
  }
  await t.tapAt(homeTab);
  await pumpFor(t, 1200);
  for (var i = 0; i < 5; i++) {
    final sc = find.byType(Scrollable);
    if (sc.evaluate().isEmpty) return;
    double px;
    try {
      px = t.state<ScrollableState>(sc.first).position.pixels;
    } catch (_) {
      return;
    }
    if (px <= 0.5) return;
    await t.drag(sc.first, const Offset(0, 600));
    await pumpFor(t, 900);
  }
  throw StateError(
    'the home content would not return to offset zero, so any lookup '
    'from here would describe the walk position and not the app',
  );
}

void main() {
  final b = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('store shots', (t) async {
    const dirPath = String.fromEnvironment(
      'SHOT_DIR',
      defaultValue: '/tmp/shots/x',
    );
    // The language comes from the app's own setting, not the simulator locale,
    // so an Arabic pass really renders the Arabic UI.
    const shotLang = String.fromEnvironment('SHOT_LANG', defaultValue: 'en');
    Directory(dirPath).createSync(recursive: true);
    // flutter_test checks that the test left ErrorWidget.builder alone, and the
    // app sets it in main(). Save it here and put it back when the test ends.
    final savedErrorBuilder = ErrorWidget.builder;
    addTearDown(() => ErrorWidget.builder = savedErrorBuilder);
    // A retried run writes into the same directory, so the rows are kept in memory
    // and the file is rewritten whole on every frame. Appending to a file that
    // already holds an earlier pass is how a manifest ends up naming every screen
    // twice while only half of them exist as files.
    final manifestLines = <String>[];
    // Which device kind this set was drawn on. The verifier matches a set to a
    // table row by this line, and without it the whole set is unmeasurable: a
    // complete capture that nothing can compare, which is what happened on the
    // first dispatch. The workflow declares the kind because it booted the
    // simulator and cannot be wrong about it, and there is deliberately no
    // default here - a run that forgot to say which device writes no line at
    // all, and the verifier keeps refusing that set rather than filing it under
    // a guess.
    const shotKind = String.fromEnvironment('SHOT_KIND');
    File('$dirPath/manifest.txt')
        .writeAsStringSync(shotKind.isEmpty ? '' : '# kind: $shotKind\n');
    var n = 0;
    // Frames already captured in this pass, by their bytes. Two shots that
    // produce the same image are the same screen however the widget tree got
    // there, so the second is dropped instead of being written under a new id.
    final capturedBytes = <List<int>>[];
    var shotCalls = 0;
    bool sameAsEarlier(List<int> bytes) {
      for (final prev in capturedBytes) {
        if (prev.length != bytes.length) continue;
        var same = true;
        for (var i = 0; i < bytes.length; i++) {
          if (prev[i] != bytes[i]) {
            same = false;
            break;
          }
        }
        if (same) return true;
      }
      return false;
    }

    Future<bool> shot(String label, {Offset? at, String? expect}) async {
      // A screenshot taken too early can return the previous surface, so an
      // image that repeats an earlier frame is retried before it is dropped.
      for (var attempt = 0; attempt < 3; attempt++) {
        await b.convertFlutterSurfaceToImage();
        await t.pump();
        final bytes = await b.takeScreenshot('s${shotCalls++}');
        if (sameAsEarlier(bytes)) {
          debugPrint(
            'SKIP $label: identical to an earlier frame (try ${attempt + 1})',
          );
          await pumpFor(t, 800);
          continue;
        }
        capturedBytes.add(bytes);
        final p = '$dirPath/${(++n).toString().padLeft(2, '0')}.png';
        File(p).writeAsBytesSync(bytes);
        // The guard reads this: which screen each file is.
        final mk = screenMarker(t, at: at);
        if (expect != null && expect.isNotEmpty && !mk.contains(expect)) {
          throw StateError(
            'the step declared it was photographing "$expect" and the frame '
            'named $label is on "$mk": the marker and the tap disagree',
          );
        }
        manifestLines.add('$p $label#$n${mk.isEmpty ? '' : ' marker=$mk'}');
        File('$dirPath/manifest.txt')
            .writeAsStringSync('${manifestLines.join('\n')}\n');
        debugPrint('SHOT $n $label');
        return true;
      }
      return false;
    }

    // Screens already photographed. A screen captured under one id is never
    // photographed again under another, so a tap that lands in a nested flow
    // cannot fill the set with the same screen under different names.
    // The screen's text signature is a hint, not the decision: a screen whose
    // texts repeat is still photographed, and the image comparison above drops
    // it only when the pixels really are the same. Deciding on the text alone
    // skipped real screens and missed repeats at the same time.
    final seen = <String>{};
    final usedMarkers = <String, String>{};
    Future<bool> shotScreen(String label, {Offset? at, String? expect}) async {
      if (!seen.add(pageSig(t))) {
        debugPrint('NOTE $label: same text signature as an earlier screen');
      }
      final mk = screenMarker(t, at: at);
      final owner = usedMarkers[mk];
      if (mk.isNotEmpty && owner != null && owner != label) {
        _gap(
          dirPath,
          label,
          'the app draws $label on the same screen as $owner',
          reason: 'one-surface',
        );
        return true;
      }
      final ok = await shot(label, at: at, expect: expect);
      if (ok && mk.isNotEmpty) usedMarkers[mk] = label;
      return ok;
    }

    final sp = await SharedPreferences.getInstance();
    // Fixture: a plausible used device, for screenshots only. Never runs in a real install.
    final _n = DateTime.now();
    String _d(int ago) {
      final x = _n.subtract(Duration(days: ago));
      return '${x.year.toString().padLeft(4, '0')}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';
    }

    await sp.setString(
      'progress_v1',
      jsonEncode({
        'attempts': {
          'v001': 2,
          'v002': 2,
          'v003': 2,
          'v004': 2,
          'v005': 2,
          'v006': 2,
          'v007': 2,
          'v008': 2,
          'v009': 2,
          'v010': 2,
          'v011': 2,
          'v012': 2,
          'v013': 1,
          'v014': 1,
          'v015': 1,
          'v016': 1,
          'v017': 1,
          'v018': 1,
          'v019': 1,
          'v020': 1,
          'v021': 1,
          'v022': 1,
          'v023': 1,
          'v024': 1,
          'v025': 1,
          'v026': 1,
          'x001': 1,
          'x002': 1,
          'x003': 1,
          'x004': 1,
          'x005': 1,
          'x006': 1,
          'x007': 1,
          'x008': 1,
          'x009': 1,
          'x010': 1,
          'x011': 1,
          'x012': 1,
          'x013': 1,
          'v061': 1,
          'v062': 1,
          'v063': 1,
          'v064': 1,
          'v065': 1,
          'v066': 1,
          'v067': 1,
          'v068': 1,
          'v069': 1,
          'v070': 1,
          'v071': 1,
          'v072': 1,
          'v073': 1,
          'v074': 1,
          'v075': 1,
          'v076': 1,
          'v077': 1,
          'v078': 1,
          'v079': 1,
          'v080': 1,
          'v081': 1,
          'v082': 1,
          'v083': 1,
          'v084': 1,
          'v085': 1,
          'v086': 1,
          'v101': 1,
          'v102': 1,
          'v103': 1,
          'v104': 1,
          'v105': 1,
          'v106': 1,
          'v107': 1,
          'v108': 1,
          'v109': 1,
          'v110': 1,
          'v111': 1,
          'v112': 1,
          'v113': 1,
          'v114': 1,
          'v115': 1,
          'v116': 1,
          'v117': 1,
          'v118': 1,
          'v119': 1,
          'v120': 1,
          'v121': 1,
          'v122': 1,
          'v123': 1,
          'v124': 1,
          'v125': 1,
          'v126': 1,
          'v141': 1,
          'v142': 1,
          'v143': 1,
          'v144': 1,
          'v145': 1,
          'v146': 1,
          'v147': 1,
          'v148': 1,
          'v149': 1,
          'v150': 1,
          'v151': 1,
          'v152': 1,
          'v153': 1,
          'v154': 1,
          'v155': 1,
          'v156': 1,
          'v157': 1,
          'v158': 1,
          'v159': 1,
          'v160': 1,
          'v161': 1,
          'v162': 1,
          'v163': 1,
          'v164': 1,
          'v165': 1,
          'v166': 1,
          'v181': 1,
          'v182': 1,
          'v183': 1,
          'v184': 1,
          'v185': 1,
          'v186': 1,
          'v187': 1,
          'v188': 1,
          'v189': 1,
          'v190': 1,
          'v191': 1,
          'v192': 1,
          'v193': 1,
          'v194': 1,
          'v195': 1,
          'v196': 1,
          'v197': 1,
          'v198': 1,
          'v199': 1,
          'v200': 1,
          'v201': 1,
          'v202': 1,
          'v203': 1,
          'v204': 1,
          'v205': 1,
          'v206': 1,
          'v221': 1,
          'v222': 1,
          'v223': 1,
          'v224': 1,
          'v225': 1,
          'v226': 1,
          'v227': 1,
          'v228': 1,
          'v229': 1,
          'v230': 1,
          'v231': 1,
          'v232': 1,
          'v233': 1,
          'v234': 1,
          'v235': 1,
          'v236': 1,
          'v237': 1,
          'v238': 1,
          'v239': 1,
          'v240': 1,
          'v241': 1,
          'v242': 1,
          'v243': 1,
          'v244': 1,
          'v245': 1,
          'v246': 1,
          'v261': 1,
          'v262': 1,
          'v263': 1,
          'v264': 1,
          'v265': 1,
          'v266': 1,
          'v267': 1,
          'v268': 1,
          'v269': 1,
          'v270': 1,
          'v271': 1,
          'v272': 1,
          'v273': 1,
          'v274': 1,
          'v275': 1,
          'v276': 1,
          'v277': 1,
          'v278': 1,
          'v279': 1,
          'v280': 1,
          'v281': 1,
          'v282': 1,
          'v283': 1,
          'v284': 1,
          'v285': 1,
          'v286': 1,
          'v301': 1,
          'v302': 1,
          'v303': 1,
          'v304': 1,
          'v305': 1,
          'v306': 1,
          'v307': 1,
          'v308': 1,
          'v309': 1,
          'v310': 1,
          'v311': 1,
          'v312': 1,
          'v313': 1,
          'v314': 1,
          'v315': 1,
          'v316': 1,
          'v317': 1,
          'v318': 1,
          'v319': 1,
          'v320': 1,
          'v321': 1,
          'v322': 1,
          'v323': 1,
          'v324': 1,
          'v325': 1,
          'v326': 1,
          'v341': 1,
          'v342': 1,
          'v343': 1,
          'v344': 1,
          'v345': 1,
          'v346': 1,
          'v347': 1,
          'v348': 1,
          'v349': 1,
          'v350': 1,
          'v351': 1,
          'v352': 1,
          'v353': 1,
          'v354': 1,
          'v355': 1,
          'v356': 1,
          'v357': 1,
          'v358': 1,
          'v359': 1,
          'v360': 1,
          'v361': 1,
          'v362': 1,
          'v363': 1,
          'v364': 1,
          'v365': 1,
          'v366': 1,
          'v381': 1,
          'v382': 1,
          'v383': 1,
          'v384': 1,
          'v385': 1,
          'v386': 1,
          'v387': 1,
          'v388': 1,
          'v389': 1,
          'v390': 1,
          'v391': 1,
          'v392': 1,
          'v393': 1,
          'v394': 1,
          'v395': 1,
          'v396': 1,
          'v397': 1,
          'v398': 1,
          'v399': 1,
          'v400': 1,
          'v401': 1,
          'v402': 1,
          'v403': 1,
          'v404': 1,
          'v405': 1,
          'v406': 1,
          'v421': 1,
          'v422': 1,
          'v423': 1,
          'v424': 1,
          'v425': 1,
          'v426': 1,
          'v427': 1,
          'v428': 1,
          'v429': 1,
          'v430': 1,
          'v431': 1,
          'v432': 1,
          'v433': 1,
          'v434': 1,
          'v435': 1,
          'v436': 1,
          'v437': 1,
          'v438': 1,
          'v439': 1,
          'v440': 1,
          'v441': 1,
          'v442': 1,
          'v443': 1,
          'v444': 1,
          'v445': 1,
          'v446': 1,
          'v461': 1,
          'v462': 1,
          'v463': 1,
          'v464': 1,
          'v465': 1,
          'v466': 1,
          'v467': 1,
          'v468': 1,
          'v469': 1,
          'v470': 1,
          'v471': 1,
          'v472': 1,
          'v473': 1,
          'v474': 1,
          'v475': 1,
          'v476': 1,
          'v477': 1,
          'v478': 1,
          'v479': 1,
          'v480': 1,
          'v481': 1,
          'v482': 1,
          'v483': 1,
          'v484': 1,
          'v485': 1,
          'v486': 1,
          'g001': 1,
          'g002': 1,
          'g003': 1,
          'g004': 1,
          'g005': 1,
          'g006': 1,
          'g007': 1,
          'g008': 1,
          'g009': 1,
          'g010': 1,
          'g011': 1,
          'g012': 1,
          'g013': 1,
          'g014': 1,
          'g015': 1,
          'g016': 1,
          'g017': 1,
          'g018': 1,
          'g019': 1,
          'g020': 1,
          'g021': 1,
          'g022': 1,
          'g023': 1,
          'g024': 1,
          'g025': 1,
          'g026': 1,
        },
        'correct': {
          'v001': 1,
          'v002': 1,
          'v003': 1,
          'v004': 1,
          'v005': 1,
          'v006': 1,
          'v007': 1,
          'v008': 1,
          'v009': 1,
          'v010': 1,
          'v011': 1,
          'v012': 1,
          'v013': 1,
          'v014': 1,
          'v015': 1,
          'v016': 1,
          'v017': 1,
          'v018': 1,
          'v019': 1,
          'v020': 1,
          'v021': 1,
          'v022': 1,
          'v023': 1,
          'v024': 1,
          'v025': 1,
          'v026': 1,
          'x001': 1,
          'x002': 1,
          'x003': 1,
          'x004': 1,
          'x005': 1,
          'x006': 1,
          'x007': 1,
          'x008': 1,
          'x009': 1,
          'x010': 1,
          'x011': 1,
          'x012': 1,
          'x013': 1,
          'v061': 1,
          'v062': 1,
          'v063': 1,
          'v064': 1,
          'v065': 1,
          'v066': 1,
          'v067': 1,
          'v068': 1,
          'v069': 1,
          'v070': 1,
          'v071': 1,
          'v072': 1,
          'v073': 1,
          'v074': 1,
          'v075': 1,
          'v076': 1,
          'v077': 1,
          'v078': 1,
          'v079': 1,
          'v080': 1,
          'v081': 1,
          'v082': 1,
          'v083': 1,
          'v084': 1,
          'v085': 1,
          'v086': 1,
          'v101': 1,
          'v102': 1,
          'v103': 1,
          'v104': 1,
          'v105': 1,
          'v106': 1,
          'v107': 1,
          'v108': 1,
          'v109': 1,
          'v110': 1,
          'v111': 1,
          'v112': 1,
          'v113': 1,
          'v114': 1,
          'v115': 1,
          'v116': 1,
          'v117': 1,
          'v118': 0,
          'v119': 0,
          'v120': 0,
          'v121': 0,
          'v122': 0,
          'v123': 0,
          'v124': 0,
          'v125': 0,
          'v126': 0,
          'v141': 0,
          'v142': 0,
          'v143': 0,
          'v144': 0,
          'v145': 0,
          'v146': 0,
          'v147': 0,
          'v148': 0,
          'v149': 0,
          'v150': 1,
          'v151': 1,
          'v152': 1,
          'v153': 1,
          'v154': 1,
          'v155': 1,
          'v156': 1,
          'v157': 1,
          'v158': 1,
          'v159': 1,
          'v160': 1,
          'v161': 1,
          'v162': 1,
          'v163': 1,
          'v164': 1,
          'v165': 1,
          'v166': 1,
          'v181': 1,
          'v182': 1,
          'v183': 1,
          'v184': 1,
          'v185': 1,
          'v186': 1,
          'v187': 1,
          'v188': 1,
          'v189': 1,
          'v190': 1,
          'v191': 1,
          'v192': 1,
          'v193': 1,
          'v194': 1,
          'v195': 1,
          'v196': 1,
          'v197': 1,
          'v198': 1,
          'v199': 1,
          'v200': 1,
          'v201': 1,
          'v202': 1,
          'v203': 1,
          'v204': 1,
          'v205': 1,
          'v206': 1,
          'v221': 1,
          'v222': 1,
          'v223': 1,
          'v224': 1,
          'v225': 1,
          'v226': 1,
          'v227': 1,
          'v228': 1,
          'v229': 1,
          'v230': 1,
          'v231': 1,
          'v232': 1,
          'v233': 1,
          'v234': 1,
          'v235': 1,
          'v236': 1,
          'v237': 1,
          'v238': 1,
          'v239': 1,
          'v240': 1,
          'v241': 1,
          'v242': 1,
          'v243': 1,
          'v244': 1,
          'v245': 1,
          'v246': 1,
          'v261': 1,
          'v262': 1,
          'v263': 1,
          'v264': 1,
          'v265': 1,
          'v266': 1,
          'v267': 1,
          'v268': 1,
          'v269': 1,
          'v270': 1,
          'v271': 1,
          'v272': 1,
          'v273': 1,
          'v274': 0,
          'v275': 0,
          'v276': 0,
          'v277': 0,
          'v278': 0,
          'v279': 0,
          'v280': 0,
          'v281': 0,
          'v282': 0,
          'v283': 0,
          'v284': 0,
          'v285': 0,
          'v286': 0,
          'v301': 0,
          'v302': 0,
          'v303': 0,
          'v304': 0,
          'v305': 0,
          'v306': 1,
          'v307': 1,
          'v308': 1,
          'v309': 1,
          'v310': 1,
          'v311': 1,
          'v312': 1,
          'v313': 1,
          'v314': 1,
          'v315': 1,
          'v316': 1,
          'v317': 1,
          'v318': 1,
          'v319': 1,
          'v320': 1,
          'v321': 1,
          'v322': 1,
          'v323': 1,
          'v324': 1,
          'v325': 1,
          'v326': 1,
          'v341': 1,
          'v342': 1,
          'v343': 1,
          'v344': 1,
          'v345': 1,
          'v346': 1,
          'v347': 1,
          'v348': 1,
          'v349': 1,
          'v350': 1,
          'v351': 1,
          'v352': 1,
          'v353': 1,
          'v354': 1,
          'v355': 1,
          'v356': 1,
          'v357': 1,
          'v358': 1,
          'v359': 1,
          'v360': 1,
          'v361': 1,
          'v362': 1,
          'v363': 1,
          'v364': 1,
          'v365': 1,
          'v366': 1,
          'v381': 1,
          'v382': 1,
          'v383': 1,
          'v384': 1,
          'v385': 1,
          'v386': 1,
          'v387': 1,
          'v388': 1,
          'v389': 1,
          'v390': 1,
          'v391': 1,
          'v392': 1,
          'v393': 1,
          'v394': 1,
          'v395': 1,
          'v396': 1,
          'v397': 1,
          'v398': 1,
          'v399': 1,
          'v400': 1,
          'v401': 1,
          'v402': 1,
          'v403': 1,
          'v404': 1,
          'v405': 1,
          'v406': 1,
          'v421': 1,
          'v422': 1,
          'v423': 1,
          'v424': 1,
          'v425': 1,
          'v426': 1,
          'v427': 1,
          'v428': 1,
          'v429': 1,
          'v430': 0,
          'v431': 0,
          'v432': 0,
          'v433': 0,
          'v434': 0,
          'v435': 0,
          'v436': 0,
          'v437': 0,
          'v438': 0,
          'v439': 0,
          'v440': 0,
          'v441': 0,
          'v442': 0,
          'v443': 0,
          'v444': 0,
          'v445': 0,
          'v446': 0,
          'v461': 0,
          'v462': 1,
          'v463': 1,
          'v464': 1,
          'v465': 1,
          'v466': 1,
          'v467': 1,
          'v468': 1,
          'v469': 1,
          'v470': 1,
          'v471': 1,
          'v472': 1,
          'v473': 1,
          'v474': 1,
          'v475': 1,
          'v476': 1,
          'v477': 1,
          'v478': 1,
          'v479': 1,
          'v480': 1,
          'v481': 1,
          'v482': 1,
          'v483': 1,
          'v484': 1,
          'v485': 1,
          'v486': 1,
          'g001': 1,
          'g002': 1,
          'g003': 1,
          'g004': 1,
          'g005': 1,
          'g006': 1,
          'g007': 1,
          'g008': 1,
          'g009': 1,
          'g010': 1,
          'g011': 1,
          'g012': 1,
          'g013': 1,
          'g014': 1,
          'g015': 1,
          'g016': 1,
          'g017': 1,
          'g018': 1,
          'g019': 1,
          'g020': 1,
          'g021': 1,
          'g022': 1,
          'g023': 1,
          'g024': 1,
          'g025': 1,
          'g026': 1,
        },
        'missedStreak': {'v118': 1, 'v119': 1, 'v120': 1},
        'bookmarks': ['v021', 'v022', 'v023', 'v024', 'v025', 'v026'],
        'exams': [
          {
            'categoryId': 'vocab1',
            'correct': 17,
            'total': 20,
            'passed': true,
            'secondsUsed': 812,
            'dateIso': '${_d(1)}T19:20:00',
          },
          {
            'categoryId': 'vocab2',
            'correct': 18,
            'total': 20,
            'passed': true,
            'secondsUsed': 905,
            'dateIso': '${_d(3)}T20:05:00',
          },
          {
            'categoryId': 'vocab1',
            'correct': 15,
            'total': 20,
            'passed': true,
            'secondsUsed': 1020,
            'dateIso': '${_d(5)}T18:40:00',
          },
        ],
        'daily': {
          _d(0): 52,
          _d(1): 38,
          _d(2): 61,
          _d(3): 24,
          _d(4): 45,
          _d(5): 31,
          _d(6): 57,
        },
        'practiceDaily': {_d(0): 52, _d(1): 38},
        'themeCode': 'system',
        'dailyGoal': 30,
        'onboarded': true,
        'targetClass': 'A',
        'endorsements': <String>[],
        'disclaimerAccepted': true,
        'lastCategory': 'vocab1',
        'localeCode': shotLang,
        'testWindow': 'month',
        'firstPaywallShown': true,
        'resultPaywallShown': true,
        'welcomeShown': true,
      }),
    );
    await Future.any([
      app.main(),
      Future<void>.delayed(const Duration(seconds: 45)),
    ]);
    await pumpFor(t, 7000);

    for (var k = 0; k < 3; k++) {
      final c = closeIcon(t);
      if (c == null) break;
      debugPrint('STEP close');
      await t.tapAt(c);
      await pumpFor(t, 2000);
    }

    var steps = 0;
    while (steps < 12 && navTargets(t).length < 2) {
      final p = goButton(t);
      if (p == null) break;
      debugPrint('STEP go $steps');
      await t.tapAt(p);
      await pumpFor(t, 2500);
      steps++;
    }
    final tabs0 = navTargets(t);
    await shotScreen(
      'main',
      at: tabs0.isEmpty ? null : tabs0.first,
      expect: tabs0.isEmpty ? null : navLabelAt(t, tabs0.first),
    );
    final tabs = requireNavTargets(t, 'tabs');
    // The tab loop is only meaningful on the home screen. If onboarding never
    // finished, fail here instead of photographing the same screen four times.
    if (tabs.length < 2) {
      throw StateError(
        'home screen not reached: ${tabs.length} tabs after onboarding',
      );
    }
    debugPrint('STEP tabs ${tabs.length} lang=$shotLang');
    final home = tabs.first;
    var tabNo = 0;
    for (final p in tabs) {
      if (n >= 9) break;
      // Back to the home tab before every tab shot: a tap that lands in a nested
      // flow would otherwise leave the next tab shot photographing that flow.
      await t.tapAt(home);
      await pumpFor(t, 1500);
      await t.tapAt(p);
      await pumpFor(t, 2500);
      if (navTargets(t).length < 2) {
        // That tap opened a nested flow instead of switching tabs. Back out so
        // the next shot is not taken inside it.
        debugPrint('BACK tab${tabNo + 1}: left the shell');
        await t.binding.handlePopRoute();
        await pumpFor(t, 1500);
        continue;
      }
      final tabLabel = navLabelAt(t, p);
      if (await shotScreen('tab${tabNo + 1}', at: p, expect: tabLabel)) tabNo++;
    }
    await t.tapAt(home);
    await pumpFor(t, 2000);
    final sc = find.byType(Scrollable);
    var extent = 0.0;
    var before = 0.0;
    if (sc.evaluate().isNotEmpty) {
      try {
        final st = t.state<ScrollableState>(sc.first);
        extent = st.position.maxScrollExtent;
        before = st.position.pixels;
      } catch (_) {
        extent = -1;
      }
    }
    debugPrint('SCROLL extent=$extent before=$before');
    // The scroll step stays as a check and stops shipping a frame: the scrolled state is
    // the screen main already is. The assertion is on the offset, not the pixels.
    if (extent < 0) {
      throw StateError(
        'the capture could not read the scroll position on this device, so it '
        'cannot say whether this screen scrolls',
      );
    }
    if (extent == 0) {
      debugPrint('SCROLL fits: no content below the fold on this device');
    } else if (n < 9) {
      await t.drag(sc.first, const Offset(0, -420));
      await pumpFor(t, 1500);
      var after = before;
      try {
        after = t
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .pixels;
      } catch (_) {}
      final moved = after - before;
      debugPrint(
        'SCROLL extent=$extent before=$before after=$after moved=$moved',
      );
      if (moved < 24) {
        throw StateError(
          'the scroll drag moved the scrollable by $moved px, which is noise',
        );
      }
    }
    if (n < 9) {
      // Pre-state: shell, offset zero. The call-to-action sits above the fold.
      await homeToTop(t, home);
      final cta = ctaButton(t);
      if (cta != null) {
        debugPrint('STEP cta');
        final before = stackTop(t);
        await t.tapAt(cta);
        await pumpFor(t, 3000);
        final why = arrivalReason(before, stackTop(t));
        if (why != null) {
          debugPrint('ARRIVED $why');
          await shotScreen('cta');
        } else {
          _gap(
            dirPath,
            'cta',
            'the call-to-action tap pushed no route (the stack top did not change: $why)',
          );
        }
      }
    }
    if (n < 9) {
      // Pre-state: shell, offset zero, so a row tap starts from a list and a pushed
      // route is unambiguous.
      await homeToTop(t, home);
      final row = midRow(t);
      if (row != null) {
        debugPrint('STEP row');
        final before = stackTop(t);
        await t.tapAt(row);
        await pumpFor(t, 2500);
        final why = arrivalReason(before, stackTop(t));
        if (why != null) {
          debugPrint('ARRIVED $why');
          await shotScreen('detail');
        } else {
          _gap(
            dirPath,
            'detail',
            'the mid-list row pushed no route (the stack top did not change: $why)',
          );
        }
      }
    }

    // Leave the app on its shell, then prove the frames are on disk and exit. The
    // walk ending on a pushed route leaves flutter_test waiting for the app, and on
    // some apps that wait never returns: two passes finished their walk and the job
    // still died at its limit. Every frame is written by then, so the capture ends
    // here, and only after the manifest and the files agree.
    for (var i = 0; i < 4 && navTargets(t).length < 2; i++) {
      await t.binding.handlePopRoute();
      await pumpFor(t, 800);
    }
    final rows = File('$dirPath/manifest.txt')
        .readAsLinesSync()
        .where((l) => l.trim().isNotEmpty && !l.startsWith('-'))
        .toList();
    final missing = rows
        .map((l) => l.split(' ').first)
        .where((p) => !File(p).existsSync() || File(p).lengthSync() == 0)
        .toList();
    if (missing.isNotEmpty || rows.length != n) {
      throw StateError(
        'the capture took $n frames but ${rows.length} manifest rows '
        'name ${missing.length} missing or empty files: ${missing.join(", ")}',
      );
    }
    debugPrint('FLUSH ok frames=$n');
    // No exit here. `exit(0)` inside the body ends the process before the test
    // reporter sees the test finish, and the runner then prints "No tests were
    // found. 0 tests passed" and fails the job even though every frame is on
    // disk. Run 48537418126 finished its body and reported one passing test six
    // seconds later, so the body is allowed to end on its own; the job's alarm
    // still bounds a walk that never returns.
  });
}
