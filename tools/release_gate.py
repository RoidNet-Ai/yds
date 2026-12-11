#!/usr/bin/env python3
"""Release gate: one command, one pass/fail line per rule, for any app checkout.

Usage:  python3 release_gate.py --app-dir /path/to/checkout [--skip-tests] [--json]

Exit code 0 only when every rule passes. Wire it into a release workflow before
the build step so a failing rule blocks the upload.
"""
import argparse, hashlib, json, os, re, subprocess, sys

TURKISH_CHARS = set('ıİşŞğĞçÇöÖüÜâ')
ARABIC_RE = re.compile(r'[\u0600-\u06FF]')


def read(path):
    try:
        with open(path, encoding='utf-8', errors='replace') as f:
            return f.read()
    except OSError:
        return ''


def walk(root, exts=('.dart',)):
    for base, dirs, files in os.walk(root):
        dirs[:] = [d for d in dirs if d not in ('.git', 'build', '.dart_tool')]
        for f in files:
            if f.endswith(exts):
                yield os.path.join(base, f)


def lib_files(app):
    return list(walk(os.path.join(app, 'lib')))


def table_block(text, code):
    m = re.search(r"'%s'\s*:\s*\{" % code, text)
    if not m:
        m = re.search(r"(?:_%s|%s)\s*=\s*(?:const\s*)?(?:<[^>]*>)?\{" % (code, code), text)
    if not m:
        return ''
    i, depth = m.end(), 1
    while i < len(text) and depth:
        if text[i] == '{':
            depth += 1
        elif text[i] == '}':
            depth -= 1
        i += 1
    return text[m.end():i]


def check_screen(app):
    """G1 free count in words, G2 rewarded entry, G3 lock row.

    Shape-agnostic: question-bank apps and lesson apps lay these out in
    different files, so the rules look at what the screens call rather than at
    one file name.
    """
    files = lib_files(app)
    texts = {p: read(p) for p in files}
    free_key = None
    for p, t in texts.items():
        m = re.search(r"tr\('([a-zA-Z]*(?:free|Free)[a-zA-Z]*)'", t)
        if m:
            free_key = (p, m.group(1))
            break
    if not free_key:
        for p, t in texts.items():
            if re.search(r"freeCountFor|kFreeQuestionsPerBank|freeLessons", t) and 'Text(' in t:
                free_key = (p, 'computed free count')
                break
    sites = sorted({os.path.relpath(p, app) for p, t in texts.items()
                    if 'showRewarded' in t and 'fullscreen_ads' not in os.path.basename(p)})
    lock = sorted({os.path.relpath(p, app) for p, t in texts.items()
                   if ('lock_outline' in t or 'lock_rounded' in t)
                   and 'fullscreen_ads' not in os.path.basename(p)})
    return [
        ('G1', bool(free_key),
         ('free count in words: %s (%s)' % (free_key[1], os.path.relpath(free_key[0], app)))
         if free_key else 'no free count rendered in words'),
        ('G2', len(sites) >= 2,
         ('rewarded entry on %d screens: %s' % (len(sites), ', '.join(sites[:3])))
         if sites else 'no rewarded call site'),
        ('G3', bool(lock),
         ('lock row in %s' % ', '.join(lock[:2])) if lock else 'no lock row'),
    ]


def check_banner(app):
    files = [p for p in lib_files(app) if 'banner' in os.path.basename(p) or 'ad_bar' in os.path.basename(p)]
    if not files:
        return [('G4', False, 'no banner widget found')]
    bad = []
    for p in files:
        t = read(p)
        if 'reservedHeight' in t:
            bad.append('%s reserves height' % os.path.relpath(p, app))
        if re.search(r'height:\s*loaded\s*\?\s*[^:]+:\s*reserved', t):
            bad.append('%s falls back to a reserved height' % os.path.relpath(p, app))
    if bad:
        return [('G4', False, '; '.join(bad))]
    # Honest scope: catches a reserved-height constant and a fallback to one.
    # A widget that reserves space another way would pass this rule.
    return [('G4', True, 'no reserved-height constant or fallback (%s); pattern check only, fixed height or padding elsewhere is not caught' % ', '.join(os.path.relpath(p, app) for p in files))]


# Language self-names, which are content in any table: a language picker has to
# say "Urdu" in Urdu, and that is not a cross-locale leak.
LANG_NAMES = {'العربية', 'Türkçe', 'English', 'Türkçe (Türkiye)', 'اردو', 'اردو (Urdu)',
              'Босански', 'Español', 'Deutsch', 'Français', 'Bahasa Indonesia'}


def find_locale_tables(files):
    """Any file holding an Arabic table plus at least one other language.
    Apps ship different pairs (tr+ar, en+ar), so the pair is not fixed."""
    out = {}
    for p in files:
        t = read(p)
        codes = set(re.findall(r"'([a-z]{2})'\s*:", t))
        if 'ar' in codes and (codes & {'tr', 'en'}) and t.count("'") > 60:
            out[p] = (t, codes)
    if not out:
        return out
    best = sorted(out, key=lambda p: (0 if ('l10n' in p or 'strings' in os.path.basename(p)) else 1, len(p)))[0]
    return {best: out[best]}


def not_applicable(app):
    """Rules that genuinely do not apply to this app, each with the reason it does
    not: .release_gate.json {"not_applicable": [{"rule": "G9", "why": "..."}]}.
    The rule still runs and still prints, as SKIP with the reason, so a rule that
    is switched off is never invisible."""
    import json as _json
    path = os.path.join(app, '.release_gate.json')
    if not os.path.exists(path):
        return {}
    try:
        data = _json.loads(read(path))
    except ValueError:
        return {}
    return {e['rule']: e.get('why', '') for e in data.get('not_applicable', []) if e.get('rule')}


def allowlist(app):
    """Documented exceptions: .release_gate.json {"allow": [{"file": "...",
    "why": "..."}]}. A file listed there is skipped by the literal scan and the
    reason is printed, so an exception can never be silent."""
    import json as _json
    path = os.path.join(app, '.release_gate.json')
    if not os.path.exists(path):
        return {}
    try:
        data = _json.loads(read(path))
    except ValueError:
        return {}
    return {e['file']: e.get('why', '') for e in data.get('allow', []) if e.get('file')}


def check_locales(app, files):
    tables = find_locale_tables(files)
    if not tables:
        return [('G5', None, 'no second-language string table: this app ships Turkish only, so the rule does not apply')]
    path, (text, codes) = next(iter(tables.items()))
    others = sorted(codes - {'ar'})
    ar = table_block(text, 'ar')
    problems = []
    turk = [w for w in re.findall(r"'([^']{2,60})'", ar)
            if any(c in TURKISH_CHARS for c in w) and w not in LANG_NAMES]
    if turk:
        problems.append('Turkish in the ar table: %s' % ', '.join(sorted(set(turk))[:4]))
    for code in others:
        blk = table_block(text, code)
        bad = [w for w in re.findall(r"'([^']{2,60})'", blk)
               if ARABIC_RE.search(w) and w not in LANG_NAMES]
        if bad:
            problems.append('Arabic in the %s table: %s' % (code, ', '.join(sorted(set(bad))[:3])))
    allowed = allowlist(app)
    leaks = []
    for p in files:
        rel = os.path.relpath(p, app)
        if rel in allowed:
            continue
        if p == path:
            continue
        # Only UI chrome is judged: screens and widgets. Course content, word
        # lists and the app title are content, not labels.
        if not rel.startswith(os.path.join('lib', 'features')):
            continue
        base = os.path.basename(p)
        if base in ('app_config.dart', 'main.dart'):
            continue
        t = read(p)
        for m in re.finditer(r"'([^'\n]{3,80})'", t):
            lit = m.group(1)
            if lit in LANG_NAMES:
                continue
            if ARABIC_RE.search(lit):
                leaks.append('%s: Arabic literal' % rel)
                break
            if any(c in TURKISH_CHARS for c in lit) and 'context.tr' not in t[max(0, m.start() - 30):m.start()]:
                leaks.append('%s: Turkish literal "%s"' % (rel, lit))
                break
    if leaks:
        problems.append('; '.join(leaks[:4]))
    note = 'no cross-locale literal (%s)' % path.split('/lib/')[-1]
    if allowed:
        note += '; %d documented exception(s)' % len(allowed)
    return [('G5', not problems, '; '.join(problems) if problems else note)]


REVIEWER = ('متحدث أصلي', 'ناطق بالعربية', 'متحدث', 'native speaker', 'native-speaker')
REVIEW_VERB = ('راجع', 'review')


def check_no_native_note(app, files):
    """The "not reviewed by a native speaker" claim is gone from the product.

    It shipped in three apps in three different sentences, so the rule reads the
    sentence rather than one exact phrase: a string literal that names a native
    speaker AND carries a review verb is refused, in either language, whatever
    the wording around it. A lesson that merely mentions native speakers, or an
    Arabic speaker in course content, carries no review verb and is left alone.
    """
    hits = []
    for p in files:
        text = read(p)
        for m in re.finditer(r"'([^'\n]{5,600})'", text):
            lit = m.group(1)
            low = lit.lower()
            if any(w.lower() in low for w in REVIEWER) and any(v in low for v in REVIEW_VERB):
                hits.append('%s: "%s"' % (os.path.relpath(p, app), lit[:70]))
                break
    return [('G11', not hits,
             'native-speaker review claim in: ' + '; '.join(hits[:3]) if hits
             else 'no native-speaker review claim in any file under lib')]


TABLE_RE = re.compile(r"Map<\s*String\s*,\s*(?:Map<\s*String\s*,\s*String\s*>|String)\s*>")


def string_tables(files):
    """String tables found by what they are, not by what the file is called.

    A table moved to lib/core/l10n.dart used to disappear from this check, and a
    missing key then passed untouched.
    """
    out = {}
    for p in files:
        text = read(p)
        # A typed map, or an untyped one: `const extraEn = {` with string keys is
        # a table too, and that is where one app keeps half of its strings.
        pairs = len(re.findall(r"^\s*'[A-Za-z0-9_]+'\s*:\s*'", text, re.M))
        if TABLE_RE.search(text) or pairs >= 3:
            out[p] = text
    return out


def check_key_parity(app, files):
    """Every string key the code asks for must exist in a table.

    t('close') with no 'close' key renders the word close in every language, in
    a dialog nobody reads until a user opens it. When the code calls t() and no
    table can be found at all, that is a failure and not a skip: a skip meaning
    "I could not find it" is how a missing key survives.
    """
    tables = string_tables(files)
    called = {}
    for p in files:
        text = read(p)
        for m in re.finditer(r"\b(?:t|tr|S\.t)\(\s*'([A-Za-z0-9_]+)'", text):
            called.setdefault(m.group(1), os.path.relpath(p, app))
    if not tables:
        if called:
            return [('G12', False, 'the code asks for %d string keys but no string table was found '
                     'under lib, so none of them can be checked' % len(called))]
        return [('G12', True, 'this app builds its text without a keyed string table and calls no '
                 't() key lookup, so there is no key to check')]
    defined = set()
    for text in tables.values():
        for m in re.finditer(r"'([A-Za-z0-9_]+)'\s*:", text):
            defined.add(m.group(1))
    missing = sorted(k for k in called if k not in defined)
    if missing:
        return [('G12', False, 'keys asked for but defined in no table: %s'
                 % ', '.join('%s (%s)' % (k, called[k]) for k in missing[:6]))]
    return [('G12', True, 'every one of the %d keys the code asks for exists in the %d table files '
             'found' % (len(called), len(tables)))]


def check_topic_labels(app, files):
    """G8: every topic name rendered on screen needs an Arabic label.

    Topic names are labels, so they must not stay Turkish in Arabic mode. The
    question stems, options and explanations are exam content and may stay
    Turkish. This lists what is missing instead of passing it silently.
    """
    data = [p for p in files if p.endswith('topics.dart')]
    if not data:
        return [('G8', None, 'no topics.dart, app has no topic tracker')]
    t = read(data[0])
    names = set(re.findall(r"TopicRule\('([^']+)'", t))
    gen = re.search(r"const _general = '([^']+)'", t)
    if gen:
        names.add(gen.group(1))
    mapm = re.search(r"topicNamesAr\s*=\s*\{(.*?)\n\};", t, re.S)
    have = set(re.findall(r"'([^']+)'\s*:", mapm.group(1))) if mapm else set()
    missing = sorted(names - have)
    if missing:
        return [('G8', False, '%d topic names have no Arabic label: %s'
                 % (len(missing), ', '.join(missing[:6])))]
    return [('G8', True, 'all %d topic names have an Arabic label' % len(names))]


def check_ads(app, files):
    """G6 app-open preloads in the foreground, interstitial is capped, a
    rewarded unit exists. Apps keep this in fullscreen_ads.dart or
    ad_service.dart, so the file name is not fixed."""
    texts = {p: read(p) for p in files}
    ads = [p for p, t in texts.items()
           if 'AppOpenAd' in t or 'preloadAppOpen' in t or 'InterstitialAd' in t]
    if not ads:
        return [('G6', False, 'no ads file found')]
    a = texts[ads[0]]
    fg_callers = [os.path.relpath(p, app) for p, t in texts.items()
                  if p not in ads and ('preloadAppOpen(' in t or 'FullScreenAds.start(' in t)]
    if not fg_callers and re.search(r'initialize\(\)[\s\S]{0,600}?_load\w*\(', a):
        fg_callers = ['%s: load after initialize' % os.path.relpath(ads[0], app)]
    cap = ('_underCap' in a or ('minGap' in a and 'maxPerDay' in a) or 'perDay' in a
           or ('Interstitial' in a and ('_lastInterstitial' in a or 'Duration(' in a)))
    show = 'showRewarded' in a or 'RewardedAd' in a
    ok = bool(fg_callers) and cap and show
    return [('G6', ok, 'ads in %s; foreground preload=%s, capped interstitial=%s, rewarded=%s'
             % (os.path.relpath(ads[0], app), ', '.join(fg_callers[:2]) or 'none', cap, show))]


def run(cmd, cwd):
    p = subprocess.run(cmd, cwd=cwd, shell=True, capture_output=True, text=True)
    return p.returncode, (p.stdout or '') + (p.stderr or '')


GOLDEN_TESTS = ('screenshot_test.dart', 'shots_test.dart', 'review_shots_test.dart')


def check_build(app, skip):
    """G7 analyze and the assertion tests. Golden-screenshot tests only render
    store images and compare against files that are not in the repo, so they
    are excluded here and stay a separate, deliberate command."""
    if skip:
        return [('G7', None, 'skipped (--skip-tests)')]
    rc_a, out_a = run('flutter analyze', app)
    ok_a = rc_a == 0 and 'No issues found' in out_a
    test_dir = os.path.join(app, 'test')
    files = []
    if os.path.isdir(test_dir):
        for f in sorted(os.listdir(test_dir)):
            if f.endswith('_test.dart') and f not in GOLDEN_TESTS:
                files.append(os.path.join('test', f))
    cmd = ('flutter test ' + ' '.join(files)) if files else 'flutter test'
    rc_t, out_t = run(cmd, app)
    ok_t = rc_t == 0
    ok = ok_a and ok_t
    detail = 'analyze=%s test=%s (%d files)' % (
        'clean' if ok_a else 'FAILED', 'clean' if ok_t else 'FAILED', len(files))
    if not ok:
        tail = '\n'.join((out_a if not ok_a else out_t).strip().splitlines()[-12:])
        detail += '\n' + tail
    return [('G7', ok, detail)]



def check_g9_admob_id(app):
    """The AdMob app id must survive an empty secret, and a release build must refuse
    to be produced with an empty or Google-test id.

    Scope: this reads android/app/build.gradle.kts and checks the guard and the
    refusal are present, and when the environment it runs in carries the id it
    checks that value too. It cannot see a gradle -P property that is only on the
    build command line, and it does not run gradle; the refusal inside the gradle
    file is what actually stops a bad release build.
    """
    g = os.path.join(app, 'android', 'app', 'build.gradle.kts')
    if not os.path.exists(g):
        return [('G9', None, 'no android/app/build.gradle.kts')]
    src = open(g, encoding='utf-8').read()
    test_id = 'ca-app-pub-3940256099942544~3347511713'
    problems = []
    if 'takeIf { it.isNotEmpty() }' not in src:
        problems.append('no takeIf { it.isNotEmpty() } guard on the id resolution')
    if 'Release build refused' not in src or 'GradleException' not in src:
        problems.append('no release-time refusal for an empty or test id')
    env = re.search(r'(?:System\.getenv|findProperty)\("([A-Z0-9_]+)"\)', src)
    seen = None
    if env:
        val = os.environ.get(env.group(1))
        if val is not None:
            seen = val
            if val.strip() == '':
                problems.append('%s is set but empty in this build environment' % env.group(1))
            elif val == test_id:
                problems.append('%s is Google\'s test id in this build environment' % env.group(1))
    if problems:
        return [('G9', False, '; '.join(problems))]
    detail = 'guard and release refusal present'
    detail += ('; %s=%s checked' % (env.group(1), seen)) if seen else ('; %s not in this environment, shape only' % env.group(1) if env else '; no id variable found')
    return [('G9', True, detail)]


def app_package_id(app):
    """The applicationId this app declares, from whichever gradle file it uses."""
    for name in ('build.gradle.kts', 'build.gradle'):
        path = os.path.join(app, 'android', 'app', name)
        if not os.path.exists(path):
            continue
        m = re.search(r'applicationId\s*=?\s*"([^"]+)"', read(path))
        if m:
            return m.group(1)
    return ''


def _g10_behaviour(app):
    """Run tool/verify_shots.sh on synthetic captures and require it to refuse."""
    import shutil
    import subprocess
    import tempfile
    vs = os.path.join(app, 'tool', 'verify_shots.sh')
    if not os.path.exists(vs):
        return ['tool/verify_shots.sh is missing, so its behaviour cannot be probed']
    problems = []
    IDS = ['main', 'tab1', 'tab2', 'scroll', 'cta', 'detail']
    # The table names the tab family once; the walker numbers its tabs.
    TABLE = ['main', 'tab', 'scroll', 'cta', 'detail']

    def sha(data):
        return hashlib.sha256(data).hexdigest()

    # A translated capture is not the English capture: different text, mirrored
    # layout. The fixture keeps them apart on purpose, which is what the old
    # id-to-hash check got wrong.
    def fixture(root, labels=None, base_pkg='com.example.probe', live=0,
                extra_line=None, lang='ar', write_table=True, extra_frame=None,
                extra_table_id=None):
        shots = os.path.join(root, 'shots')
        os.makedirs(shots, exist_ok=True)
        frames = {sid: ('%s-frame-%s' % (lang, sid)).encode() for sid in IDS}
        for i, sid in enumerate(IDS, 1):
            with open(os.path.join(shots, '%02d.png' % i), 'wb') as fh:
                fh.write(frames[sid])
        rows = []
        for i, sid in enumerate(IDS, 1):
            claim = labels[i - 1] if labels else sid
            rows.append('shots/%02d.png %s#1' % (i, claim))
        if extra_frame:
            with open(os.path.join(shots, '07.png'), 'wb') as fh:
                fh.write(b'extra-frame')
            rows.append('shots/07.png %s#2' % extra_frame)
        if extra_line:
            rows.append(extra_line)
        with open(os.path.join(shots, 'manifest.txt'), 'w') as fh:
            fh.write('\n'.join(rows) + '\n')
        if live:
            os.makedirs(os.path.join(shots, 'live'), exist_ok=True)
            for i in range(live):
                with open(os.path.join(shots, 'live', 'phone_%02d.png' % i), 'wb') as fh:
                    fh.write(b'device-screen-%d' % i)
        base = os.path.join(root, 'baseline.txt')
        with open(base, 'w') as fh:
            fh.write('# package: %s\n' % base_pkg)
            for sid in IDS:
                fh.write(sha(('en-frame-' + sid).encode()) + '\n')
        vocab = os.path.join(root, 'screens.txt')
        with open(vocab, 'w') as fh:
            fh.write('# package: com.example.probe\n')
            if write_table:
                for sid in TABLE:
                    fh.write('%s %s\n' % (sid, sha(('en-frame-' + sid).encode())))
                if extra_table_id:
                    fh.write('%s %s\n' % (extra_table_id, sha(b'en-frame-extra')))
        return shots, base, vocab

    def run(root, shots, base, vocab, pkg='com.example.probe', lang='ar'):
        env = dict(os.environ)
        env['SCREENS_FILE'] = vocab
        env['PATH'] = bin_dir + os.pathsep + env.get('PATH', '')
        return subprocess.run(['bash', vs, shots, lang, base, pkg], cwd=root, env=env,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT).returncode

    def run_out(root, shots, base, vocab, pkg='com.example.probe', lang='ar'):
        env = dict(os.environ)
        env['SCREENS_FILE'] = vocab
        env['PATH'] = bin_dir + os.pathsep + env.get('PATH', '')
        p = subprocess.run(['bash', vs, shots, lang, base, pkg], cwd=root, env=env,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        return p.returncode, p.stdout.decode('utf-8', 'replace')

    work = tempfile.mkdtemp(prefix='g10-')
    try:
        bin_dir = os.path.join(work, 'bin')
        os.makedirs(bin_dir)
        stub = os.path.join(bin_dir, 'sips')
        with open(stub, 'w') as fh:
            fh.write('#!/bin/sh\nout=""\nprev=""\nfor a in "$@"; do\n'
                     '  if [ "$prev" = "--out" ]; then out=$a; fi\n  prev=$a\ndone\n'
                     'cp "$4" "$out"\n')
        os.chmod(stub, 0o755)

        def case(name, **kw):
            root = os.path.join(work, name)
            os.makedirs(root, exist_ok=True)
            shots, base, vocab = fixture(root, **kw)
            return root, shots, base, vocab

        cases = []
        root, shots, base, vocab = case('pass')
        cases.append(('a correctly labelled translated capture',
                      run(root, shots, base, vocab), 0))

        swapped = list(IDS)
        swapped[0], swapped[1] = swapped[1], swapped[0]
        root, shots, base, vocab = case('shuffled', labels=swapped)
        # Not caught in a translated pass: pixels differ from English by
        # construction, so there is no table to compare a translated id against.
        # Asserting the pass records the gap instead of hiding it.
        cases.append(('a translated manifest whose ids are swapped (known gap)',
                      run(root, shots, base, vocab), 0))

        root, shots, base, vocab = case('unknown', labels=['home'] + IDS[1:])
        cases.append(('a manifest naming a screen the table does not list',
                      run(root, shots, base, vocab), 1))

        root, shots, base, vocab = case('dup', labels=['main', 'main'] + IDS[2:])
        cases.append(('a translated capture stuck on one screen',
                      run(root, shots, base, vocab), 1))

        # The shrink rule covers the required screens only: losing one of
        # main/tab/scroll fails, while an optional screen this run did not reach is
        # not a regression and leaves the table on its own.
        def english_case(name, ids, table_ids):
            root, shots, base, vocab = case(name, lang='en')
            for f in os.listdir(shots):
                if f.endswith('.png'):
                    os.remove(os.path.join(shots, f))
            rows = []
            for i, sid in enumerate(ids, 1):
                with open(os.path.join(shots, '%02d.png' % i), 'wb') as fh:
                    fh.write(('en-frame-' + sid).encode())
                rows.append('shots/%02d.png %s#1' % (i, sid))
            with open(os.path.join(shots, 'manifest.txt'), 'w') as fh:
                fh.write('\n'.join(rows) + '\n')
            with open(vocab, 'w') as fh:
                fh.write('# package: com.example.probe\n')
                for sid in table_ids:
                    fh.write('%s %s\n' % (sid, sha(('en-frame-' + sid).encode())))
            return root, shots, base, vocab

        root, shots, base, vocab = english_case(
            'shrink_required',
            ['main', 'tab1', 'tab2', 'tab3', 'cta', 'detail'],
            ['main', 'tab1', 'tab2', 'tab3', 'scroll', 'cta', 'detail'])
        cases.append(('an English capture that stopped walking a required screen',
                      run(root, shots, base, vocab, lang='en'), 1))

        root, shots, base, vocab = english_case(
            'shrink_optional',
            ['main', 'tab1', 'tab2', 'tab3', 'tab4', 'scroll', 'answer'],
            ['main', 'tab1', 'tab2', 'tab3', 'tab4', 'scroll', 'cta', 'detail'])
        code = run(root, shots, base, vocab, lang='en')
        cases.append(('an English capture that skipped an optional screen and reached one the table had not seen',
                      code, 0))
        if code == 0:
            after = open(vocab, encoding='utf-8').read()
            for gone in ('cta', 'detail'):
                if re.search(r'^%s ' % gone, after, re.M):
                    problems.append('the table kept %s after a run that did not reach it; an '
                                    'optional screen must follow the run' % gone)
            if not re.search(r'^answer ', after, re.M):
                problems.append('the table did not record answer, which this run did reach')

        root, shots, base, vocab = case('revisit', extra_frame='main')
        cases.append(('a capture that names one screen twice',
                      run(root, shots, base, vocab), 1))

        root, shots, base, vocab = case('otherpkg', base_pkg='com.example.other')
        cases.append(('a baseline written for another app', run(root, shots, base, vocab), 1))

        root, shots, base, vocab = case('extras', live=30)
        cases.append(('thirty device screens outside the manifest',
                      run(root, shots, base, vocab), 0))

        root, shots, base, vocab = case('missing', extra_line='shots/99.png ghost#1')
        cases.append(('a manifest naming a frame that is not there',
                      run(root, shots, base, vocab), 1))

        root, shots, base, vocab = case('nobase')
        os.remove(base)
        cases.append(('a translated pass with no English baseline',
                      run(root, shots, base, vocab), 1))

        # English writes the table, so the id binding is proved the only way it
        # can be: a first English run defines it, a second run with two ids
        # swapped is checked against it.
        root, shots, base, vocab = case('en1', lang='en', write_table=False)
        first = run(root, shots, base, vocab, lang='en')
        if first != 0:
            problems.append('the guard refused the first English run, which has no table to check against')
        root2 = os.path.join(work, 'en2')
        os.makedirs(root2, exist_ok=True)
        shots2, base2, vocab2 = fixture(root2, labels=swapped, lang='en', write_table=False)
        open(vocab2, 'w').write(open(vocab).read())
        cases.append(('an English manifest whose ids are swapped, against the table the last run wrote',
                      run(root2, shots2, base2, vocab2, lang='en'), 1))

        # The gate's own synthetic captures produce these hashes. A committed table
        # carrying one refuses the first real run and blames the walker for a
        # shuffled manifest, so the guard refuses it. The check is limited to a
        # file under a tool/ directory, which is where the committed table and
        # baseline live; a scratch table outside tool/ is left alone.
        guard_src = open(vs, encoding='utf-8').read()
        listed = re.search(r'FIXTURE_HASHES="([^"]*)"', guard_src, re.S)
        known = re.findall(r'\b[0-9a-f]{64}\b', listed.group(1)) if listed else []
        if not known:
            return problems + ['the guard lists no fixture hashes, so a poisoned committed table '
                               'cannot be told apart from a real one']
        fixture_hash = known[0]
        root, shots, base, vocab = case('fixture_committed')
        os.makedirs(os.path.join(root, 'tool'), exist_ok=True)
        poisoned = os.path.join(root, 'tool', 'screens.txt')
        with open(poisoned, 'w') as fh:
            # Otherwise a valid table, so the fixture check is the only thing that
            # can refuse it: a translated pass skips the id-to-hash comparison.
            fh.write('# package: com.example.probe\n')
            for i, sid in enumerate(TABLE):
                fh.write('%s %s\n' % (sid, fixture_hash if i == 0 else sha(('en-frame-' + sid).encode())))
        cases.append(("a committed screen table carrying the gate's own fixture hashes",
                      run(root, shots, base, poisoned), 1))

        root, shots, base, vocab = case('fixture_scratch')
        os.makedirs(os.path.join(root, 'scratch'), exist_ok=True)
        scratch_tbl = os.path.join(root, 'scratch', 'screens.txt')
        shutil.copy(vocab, scratch_tbl)
        with open(scratch_tbl, 'a') as fh:
            fh.write('onboarding %s\n' % fixture_hash)
        cases.append(("the same fixture hash in a scratch table outside tool/",
                      run(root, shots, base, scratch_tbl), 0))

        root, shots, base, vocab = english_case(
            'tab_grows',
            ['main', 'tab1', 'tab2', 'tab3', 'tab4', 'tab5', 'scroll'],
            ['main', 'tab1', 'tab2', 'tab3', 'tab4', 'scroll'])
        code = run(root, shots, base, vocab, lang='en')
        cases.append(('an English capture that grew a tab the table records only through its family',
                      code, 0))
        if code == 0 and not re.search(r'^tab5 ', open(vocab, encoding='utf-8').read(), re.M):
            problems.append('the table did not record tab5, which this run reached')

        # The distinctness floor is five: a store set on the tightest layout has
        # five distinct screens. A run that produces exactly five passes, four is
        # refused, and a stuck walker is refused.
        def distinct_case(name, contents, ids=None):
            root, shots, base, vocab = case(name)
            for f in os.listdir(shots):
                if f.endswith('.png'):
                    os.remove(os.path.join(shots, f))
            ids = ids or ['main', 'tab1', 'tab2', 'tab3', 'tab4', 'scroll']
            rows = []
            for i, (data, sid) in enumerate(zip(contents, ids), 1):
                with open(os.path.join(shots, '%02d.png' % i), 'wb') as fh:
                    fh.write(data)
                rows.append('shots/%02d.png %s#1' % (i, sid))
            with open(os.path.join(shots, 'manifest.txt'), 'w') as fh:
                fh.write('\n'.join(rows) + '\n')
            with open(base, 'w') as fh:
                fh.write('# package: com.example.probe\n')
                for sid in IDS:
                    fh.write(sha(('en-frame-' + sid).encode()) + '\n')
            with open(vocab, 'w') as fh:
                fh.write('# package: com.example.probe\n')
                for sid in TABLE:
                    fh.write('%s\n' % sid)
            return root, shots, base, vocab

        # The tightest real layout: five screens, five images, no scroll frame.
        root, shots, base, vocab = distinct_case(
            'five_distinct', [b'f1', b'f2', b'f3', b'f4', b'f5'],
            ['main', 'tab1', 'tab2', 'tab3', 'scroll'])
        code, out = run_out(root, shots, base, vocab)
        cases.append(('a capture with exactly five distinct screens and five distinct images',
                      code, 0))
        # Five is the floor, not the target: the set passes and still says how far
        # it is from the house standard of eight.
        if code == 0 and 'house standard is 8' not in out:
            problems.append('a five-screen set passed without saying it is short of the house '
                            'standard of eight, so the target would quietly become the floor')

        root, shots, base, vocab = distinct_case(
            'four_distinct', [b'f1', b'f2', b'f3', b'f4', b'f4', b'f4'])
        cases.append(('a capture with four distinct images',
                      run(root, shots, base, vocab), 1))

        root, shots, base, vocab = distinct_case(
            'stuck', [b'f1'] * 6)
        cases.append(('a walker stuck on one screen',
                      run(root, shots, base, vocab), 1))

        # QA's shape: many frames, five images, eight ids, and two of those ids
        # carrying the same image. Repeats of one id are honest (a scrolled screen);
        # a shared image across ids claims a screen the walker never reached.
        root, shots, base, vocab = case('id_collision')
        for f in os.listdir(shots):
            if f.endswith('.png'):
                os.remove(os.path.join(shots, f))
        plan = [('main', b'i1'), ('tab1', b'i2'), ('tab2', b'i3'), ('tab3', b'i4'),
                ('tab4', b'i5'), ('scroll', b'i1'), ('cta', b'i1'), ('cta', b'i1'),
                ('cta', b'i1'), ('detail', b'i2'), ('detail', b'i2'), ('detail', b'i2'),
                ('main', b'i1'), ('main', b'i1')]
        rows = []
        for i, (sid, data) in enumerate(plan, 1):
            with open(os.path.join(shots, '%02d.png' % i), 'wb') as fh:
                fh.write(data)
            rows.append('shots/%02d.png %s#%d' % (i, sid, i))
        with open(os.path.join(shots, 'manifest.txt'), 'w') as fh:
            fh.write('\n'.join(rows) + '\n')
        with open(base, 'w') as fh:
            fh.write('# package: com.example.probe\n')
            for sid in IDS:
                fh.write(sha(('en-frame-' + sid).encode()) + '\n')
        with open(vocab, 'w') as fh:
            fh.write('# package: com.example.probe\n')
            for sid in TABLE:
                fh.write('%s\n' % sid)
        code, out = run_out(root, shots, base, vocab)
        cases.append(('fourteen frames over five images where two ids carry one image', code, 1))
        if code != 0:
            tail = out.split('share one image:')[-1].split(';')[0]
            named = tail.split()
            if len(named) < 2:
                problems.append('the refusal for two ids sharing one image named fewer than two '
                                'ids: %r' % tail)
            else:
                imgs = {}
                for sid, data in plan:
                    imgs.setdefault(sid, set()).add(data)
                if not (imgs.get(named[0], set()) & imgs.get(named[1], set())):
                    problems.append('the refusal named %s, which do not share an image'
                                    % ' and '.join(named[:2]))

        for what, code, want in cases:
            if want == 0 and code != 0:
                problems.append('the guard refused %s, which it should pass' % what)
            if want != 0 and code == 0:
                problems.append('the guard passed %s, which it must refuse' % what)
    finally:
        shutil.rmtree(work, ignore_errors=True)
    return problems


def check_g10_capture(app):
    """A capture run must fail when it produced nothing, produced one screen
    over and over, produced frames the app cannot show, or produced a
    non-English pass that is really the English one.

    Scope: this reads tool/verify_shots.sh and requires the behaviours that
    enforce those, then checks the workflow calls it. It cannot run the
    workflow; the script is what stops a silent capture.
    """
    p = os.path.join(app, '.github', 'workflows', 'ios-screenshots.yml')
    if not os.path.exists(p):
        return [('G10', None, 'no .github/workflows/ios-screenshots.yml')]
    src = open(p, encoding='utf-8').read()
    problems = []
    if 'if-no-files-found: error' not in src:
        problems.append('the shots upload does not fail when it has no files')
    if 'tool/verify_shots.sh' not in src:
        problems.append('the shots step does not run tool/verify_shots.sh')
    if re.search(r'continue-on-error:\s*true', src):
        problems.append('continue-on-error lets the capture pass while doing nothing')
    if 'tool/shots_screens.txt' not in src:
        problems.append('the shot-baseline artifact does not carry tool/shots_screens.txt, so the table dies with the runner')
    if '!/tmp/shots/live' not in src:
        problems.append('the shots artifact still uploads the live device screens')
    m = re.search(r'PKG=\$\((.*)\)[ \t]*$', src, re.M)
    if not m:
        problems.append('the shots step has no package lookup, so the baseline is not bound to the app')
    else:
        got = subprocess.run(['bash', '-c', m.group(1)], cwd=app,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT).stdout.decode().strip()
        want = app_package_id(app)
        if not got or got == 'unknown':
            problems.append('the package lookup resolves to %r, so the guard would fall back to "unknown"' % got)
        elif want and got != want:
            problems.append('the package lookup resolves to %s, not %s' % (got, want))
    if 'shot_baseline_en.txt "$PKG"' not in src:
        problems.append('the shots step does not pass the package, so the baseline is not bound to the app')

    vs = os.path.join(app, 'tool', 'verify_shots.sh')
    if not os.path.exists(vs):
        problems.append('tool/verify_shots.sh is missing')
    else:
        body = open(vs, encoding='utf-8').read()
        for need, why in [
            ('MIN_SHOTS', 'the guard has no floor on the number of shots'),
            ('MIN_DISTINCT', 'the guard has no distinctness floor'),
            ('distinct images', 'the guard does not count distinct images'),
            ('manifest.txt', 'the guard does not read the walker manifest'),
            ('MIN_SCREENS', 'the guard has no floor on distinct screens'),
            ('shots_screens.txt', 'the guard does not check the screen ids against the app'),
            ('no English baseline', 'the guard lets a missing baseline pass'),
            ('holds $BHASHES hashes', 'the guard does not require a real baseline'),
            ('# package: ', 'the guard does not bind the baseline to its app'),
            ('belongs to', 'the guard does not fail a baseline from another app'),
            ('tolerance $TOLERANCE', 'the guard does not state its match tolerance'),
            ('the package id did not resolve', 'the guard does not refuse an unresolved package id'),
            ('no committed screen table yet; this English run defines it',
             'the guard cannot bootstrap the first English run, which defines the table'),
            ('English frames whose id does not match the committed screen table',
             'the guard does not check an English manifest against the committed screen table'),
            ('tab[0-9]+', 'the guard does not treat tab1..tabN as the tab family the table names'),
            ('screen ids appear more than once',
             'the guard does not refuse a manifest that names the same screen twice'),
            ('must not shrink the table',
             'the guard lets an English run shrink the screen table to what it happened to capture'),
            ('a translated frame swapped between two ids is not caught here',
             'the guard does not say what a translated pass cannot catch'),
            ('from the manifest', 'the guard counts the png files it finds instead of the frames the manifest names'),
            ("-not -path '*/live/*'", 'the guard does not exclude a live device preview directory'),
            ('comm -12', 'the guard does not compare the non-English pass with English'),
            ('nothing was compared', 'the guard lets an empty comparison pass'),
            ('FIXTURE_HASHES', 'the guard does not know the hashes its own synthetic captures produce'),
            ("carries the gate's own synthetic fixture hash",
             'the guard does not refuse a committed table or baseline carrying the gate\'s fixture hashes'),
            ('basename "$(dirname "$f")"', 'the guard does not keep the fixture check to the committed files'),
            ('REQUIRED_IDS', 'the guard does not say which screens every walker must reach'),
            ('OPTIONAL_IDS', 'the guard does not say which screens may come and go'),
            ('is_optional', 'the guard cannot tell an optional screen from a required one'),
            ('MIN_DISTINCT:-5', 'the distinctness floor is not the five a store set ships'),
            ('MIN_SCREENS:-5', 'the screen floor is not the five a store set ships'),
            ('HOUSE_TARGET:-8', 'the guard does not carry the house standard of eight'),
            ('short of target', 'the guard does not report a set that is short of the house standard'),
            ('share one image', 'the guard does not refuse two ids that carry the same image'),
            ('records the family as', 'the guard does not look a grown tab up through its family'),
        ]:
            if need not in body:
                problems.append(why)
        # die() is the script's only exit path; it must exit non-zero.
        m = re.search(r'die\(\)\s*\{[^}]*exit 1', body, re.S)
        if not m:
            problems.append('the guard has no failing exit path')
        # A floor on the list itself: an emptied or truncated list would let a
        # committed table carrying a fixture hash through.
        listed = re.search(r'FIXTURE_HASHES="([^"]*)"', body, re.S)
        known = re.findall(r'\b[0-9a-f]{64}\b', listed.group(1)) if listed else []
        if len(set(known)) < 6:
            problems.append('the guard lists %d fixture hashes; at least 6 are needed to cover '
                            'the synthetic set a poisoned table carries' % len(set(known)))
        for anchor, why in [
            ('at least $MIN_SHOTS are required', 'an empty capture does not fail the run'),
            ('no English baseline at', 'a missing baseline does not fail the run'),
            ('belongs to', 'a baseline from another app does not fail the run'),
            ('nothing was compared', 'an empty comparison does not fail the run'),
            ('screen ids appear more than once', 'a manifest naming one screen twice does not fail the run'),
            ("carries the gate's own synthetic fixture hash",
             'a committed table carrying the gate\'s fixture hashes does not fail the run'),
        ]:
            line = next((l for l in body.split('\n') if anchor in l), '')
            if not line or 'die ' not in line:
                problems.append(why)
    if not os.path.exists(os.path.join(app, 'tool', 'shot_baseline_en.txt')):
        problems.append('tool/shot_baseline_en.txt is missing; run an English capture and commit it')
    if not os.path.exists(os.path.join(app, 'tool', 'shots_screens.txt')):
        problems.append('tool/shots_screens.txt is missing; the expected screens must be listed')
    problems += _g10_behaviour(app)
    if problems:
        return [('G10', False, '; '.join(problems))]
    return [('G10', True,
             'run against synthetic captures: a genuine translated capture passes; a stuck '
             'screen, a missing frame, another app\'s baseline and a missing baseline are '
             'refused; thirty device screens outside the manifest do not change the verdict; '
             'an English run defines the id table and the next English run is refused when two '
             'ids are swapped, and a manifest naming a screen the table lacks is refused. A '
             'translated swap is not caught, and the guard says so. An '
             'English capture that stopped walking a required screen is refused rather than '
             'shrinking the table, while an optional screen it skipped leaves the table and one '
             'it reached for the first time is recorded. The '
             'workflow\'s own package command resolves to this app\'s id, not to "unknown", and '
             'the artifact carries both files the English run writes. A committed table or '
             'baseline carrying the gate\'s own fixture hashes is refused, while a scratch table '
             'outside tool/ is left alone. The distinctness floor is five distinct screens and '
             'five distinct images, because five is what a layout with five screens honestly '
             'produces; the house standard of eight is reported as a shortfall and never '
             'enforced as a floor. A run where two different ids carry the same image is '
             'refused and both ids are named, while the same id repeating across frames is '
             'accepted, so a scrolled screen can be photographed more than once')]


def check_bank_content(app):
    """Bank content: every question row must survive a structural read, and the gate must run.

    Exit 0 is the only pass. A missing tool/bank_content_gate.py is a FAIL rather than a SKIP,
    because a rule that quietly disappears from the run is coverage that is not there. UNMEASURED
    (exit 2) is a FAIL for the same reason: a repo that ships a bank and cannot be read has an
    unmeasured bank, not a clean one.
    """
    path = os.path.join(app, 'tool', 'bank_content_gate.py')
    if not os.path.isfile(path):
        return [('G13', False, 'tool/bank_content_gate.py is missing, so the bank was not checked')]
    rc, out = run('%s %s .' % (sys.executable, path), app)
    lines = [l for l in out.strip().splitlines() if l.strip()]
    detail = lines[-1] if lines else 'the bank content gate printed nothing'
    return [('G13', rc == 0, detail)]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--app-dir', required=True)
    ap.add_argument('--skip-tests', action='store_true')
    ap.add_argument('--json', action='store_true')
    args = ap.parse_args()
    app = os.path.abspath(args.app_dir)
    files = lib_files(app)
    rows = []
    rows += check_g9_admob_id(app)
    rows += check_g10_capture(app)
    rows += check_screen(app)
    rows += check_banner(app)
    rows += check_locales(app, files)
    rows += check_no_native_note(app, files)
    rows += check_key_parity(app, files)
    rows += check_topic_labels(app, files)
    rows += check_ads(app, files)
    rows += check_bank_content(app)
    rows += check_build(app, args.skip_tests)
    REQUIRED = {'G1', 'G2', 'G3', 'G4', 'G6', 'G10'}
    for i, (rid, ok, detail) in enumerate(rows):
        if ok is None and rid in REQUIRED:
            rows[i] = (rid, False, 'required check skipped: ' + detail)
    # A rule declared not applicable to this app is turned into a visible SKIP
    # with its reason, after the required check, so switching a rule off can
    # never be silent and never counts as a pass.
    na = not_applicable(app)
    if na:
        rows = [(rid, None, 'not applicable to this app: ' + na[rid])
                if (rid in na and ok is not True) else (rid, ok, detail)
                for (rid, ok, detail) in rows]
    failed = [r for r in rows if r[1] is False]
    skipped = [r for r in rows if r[1] is None]
    if args.json:
        print(json.dumps({'app': os.path.basename(app), 'passed': len(rows) - len(failed),
                          'failed': len(failed),
                          'rows': [{'id': r[0], 'ok': r[1], 'detail': r[2]} for r in rows]}, indent=2))
    else:
        print('release gate: %s' % os.path.basename(app))
        for rid, ok, detail in rows:
            label = 'SKIP' if ok is None else ('PASS' if ok else 'FAIL')
            print('%-4s %-3s %s' % (label, rid, detail))
        print('%d/%d passed, %d failed, %d skipped' % (
            len(rows) - len(failed) - len(skipped), len(rows), len(failed), len(skipped)))
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
