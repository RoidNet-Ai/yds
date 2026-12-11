# -*- coding: utf-8 -*-
"""Gate: a shipped question bank is internally sound before a build or a commit.

What it fails on, exit 1, one line per finding:
  key             answer is an int that indexes an option
  option-count    the row has the bank's own option count, 2 to 5, none empty
  duplicate       no two options in a row are identical. Compared exactly after
                  collapsing whitespace, and deliberately NOT case-folded: in a
                  spelling question "TDK" and "tdk" are two different answers.
                  Case-folding this bank reported 49 duplicate rows and every one
                  was a good capitalization question.
  dangling-token  no option ends in a template's dangling qualifier, " yalnız"
                  by default. Rows whose stem is about the token are whitelisted.

What it only warns on, exit 0, because the measurement does not justify a failure:
  sibling-shape   four or more options are years, ranges or numbers and the fifth
                  contains no digit. On this bank that is 11 rows: 7 are real
                  template bleed and 4 are legitimate options of another kind
                  ("Sonsuz" in "kaç görüntü oluşur", "Resmi olarak girmedi" in a
                  year question). 7 of 8 precision on the distractor case is a
                  warning, not a commit blocker; a gate that cries wolf once per
                  eleven runs is one people learn to skip.

What it does not check, on purpose:
  - the longest-option cue. That is a habit to fix by editing, not a condition to
    fail a commit on.
  - an option naming someone absent from the stem. That needs name recognition,
    and the cheap version flags "Geldi." in a mood question.

Where the bank lives differs by repo, so the gate resolves it instead of assuming
one path: assets/data/questions.json, else every assets/questions/*.json (a bank
split by subject is one bank, and every file in it is checked). If both layouts
exist the gate refuses to choose and names them - a gate that silently picks one
of six bank files is worse than one that stops. Rows may spell their options
"options" or "choices"; both are accepted because the repos differ.

Usage: python3 tool/bank_content_gate.py <repo-root> [--strict] [--bank <path>]
Exit 0 clean (warnings allowed), 1 findings, 2 unmeasured: no bank file found, or
more than one layout to choose from, which is a real answer for a repo that ships
no authored bank rather than a failure.
"""
import glob
import json
import os
import re
import sys

OPTION_MIN, OPTION_MAX = 2, 5
SINGLE_BANK = 'assets/data/questions.json'
DART_BANK = 'lib/data/questions.dart'
BANK_DIR_GLOB = 'assets/questions/*.json'
OPTION_KEYS = ('options', 'choices')
ROWS_KEYS = ('questions', 'items', 'rows')
DANGLING = (' yalnız',)
NUMERIC = (
    re.compile(r'^\d{4}\s*[-\u2013]\s*\d{4}$'),
    re.compile(r'^\d{3,4}$'),
    re.compile(r'^[\d.,]+$'),
)


def flat(o):
    return re.sub(r'\s+', ' ', str(o)).strip()


def is_numeric(o):
    t = flat(o)
    return any(rx.match(t) for rx in NUMERIC)


def _scan_literal(s, i):
    """Read one Dart literal: a quoted string, an int, or a list of those."""
    while i < len(s) and s[i] in ' \t\r\n':
        i += 1
    if s.startswith("'''", i) or s.startswith('\"\"\"', i):
        q = s[i:i + 3]
        j = s.index(q, i + 3)
        return s[i + 3:j], j + 3
    if s[i] in "\'\"":
        q = s[i]
        j, out = i + 1, []
        while j < len(s):
            if s[j] == '\\':
                out.append(s[j:j + 2])
                j += 2
                continue
            if s[j] == q:
                return _unescape(''.join(out)), j + 1
            out.append(s[j])
            j += 1
        raise ValueError('unterminated string')
    if s[i] == '[':
        j, items = i + 1, []
        while j < len(s):
            while j < len(s) and s[j] in ' \t\r\n,':
                j += 1
            if s[j] == ']':
                return items, j + 1
            v, j = _scan_literal(s, j)
            items.append(v)
        raise ValueError('unterminated list')
    m = re.match(r'-?\d+', s[i:])
    if m:
        return int(m.group(0)), i + len(m.group(0))
    raise ValueError('unexpected literal at %d: %r' % (i, s[i:i + 20]))


def _unescape(v):
    return (v.replace("\\'", "'").replace('\\"', '"').replace('\\n', '\n')
             .replace('\\t', '\t').replace('\\\\', '\\'))


def read_dart_bank(path):
    """Turn a Dart bank of `Question(...)` literals into the records the gate loads.

    One shape only: a constructor call with named id, qEn, qAr, choicesEn,
    choicesAr, correct, expEn, expAr. Anything else in the file is ignored rather
    than guessed at, and a literal this cannot read is reported, never skipped
    silently: a gate that quietly reads 1141 of 1142 questions is the defect it is
    meant to catch. Deterministic - the file is the app's own bank, so the gate can
    never disagree with what the app ships.
    """
    src = open(path, encoding='utf-8').read()
    rows, unreadable = [], []
    for m in re.finditer(r'\bQuestion\s*\(', src):
        i, depth, j, quote = m.end(), 1, m.end(), None
        while j < len(src) and depth:
            c = src[j]
            if quote:
                if c == '\\':
                    j += 2
                    continue
                if c == quote:
                    quote = None
            elif c in "\'\"":
                quote = c
            elif c == '(':
                depth += 1
            elif c == ')':
                depth -= 1
            j += 1
        body = src[i:j - 1]
        args, k = {}, 0
        while k < len(body):
            mm = re.compile(r'\s*,?\s*([A-Za-z_]\w*)\s*:\s*').match(body, k)
            if not mm:
                break
            try:
                val, k = _scan_literal(body, mm.end())
            except (ValueError, IndexError):
                args = None
                break
            args[mm.group(1)] = val
        if args is None or 'id' not in args:
            if args and args.get('id'):
                unreadable.append(args['id'])
            continue
        rows.append({
            'id': args.get('id'),
            'q': args.get('qEn') or args.get('qAr'),
            'options': args.get('choicesEn') or args.get('choicesAr'),
            'answer': args.get('correct'),
            'explanation': args.get('expEn') or args.get('expAr'),
            'variants': {'ar': args.get('choicesAr')} if args.get('choicesAr') else {},
        })
    return rows, unreadable


def resolve_banks(root, explicit=None):
    """Return (list of bank paths, problem). Problem set means unmeasured."""
    if explicit:
        path = explicit if os.path.isabs(explicit) else os.path.join(root, explicit)
        if os.path.isfile(path):
            return [path], None
        return [], 'no bank at the path given: %s' % explicit
    single = os.path.join(root, SINGLE_BANK)
    many = sorted(glob.glob(os.path.join(root, BANK_DIR_GLOB)))
    has_single = os.path.isfile(single)
    if has_single and many:
        return [], ('two bank layouts, so this gate will not choose: %s and %d file(s) under %s'
                    % (SINGLE_BANK, len(many), os.path.dirname(BANK_DIR_GLOB)))
    if has_single:
        return [single], None
    if many:
        return many, None
    if os.path.isfile(os.path.join(root, DART_BANK)):
        return [os.path.join(root, DART_BANK)], None
    dart = sorted(glob.glob(os.path.join(root, 'lib', '**', '*.dart'), recursive=True))
    dart = [os.path.relpath(d, root) for d in dart
            if re.search(r'(question|bank|quiz)', os.path.basename(d), re.I)]
    msg = 'no JSON bank at %s or %s' % (SINGLE_BANK, BANK_DIR_GLOB)
    if dart:
        msg += ('; this repo keeps questions in %s, which this gate cannot read yet'
                % ', '.join(dart[:3]))
    return [], msg


def rows_of(bank):
    if isinstance(bank, list):
        return bank
    if isinstance(bank, dict):
        for key in ROWS_KEYS:
            if isinstance(bank.get(key), list):
                return bank[key]
    return None


def options_of(q):
    for key in OPTION_KEYS:
        if isinstance(q.get(key), list):
            return q[key]
    return None


def check_row(q, token_whitelist):
    """Return (failures, warnings) for one row, each a string."""
    fails, warns = [], []
    qid = q.get('id', '?')
    opts = options_of(q)
    ans = q.get('answer')
    stem = flat(q.get('q') or q.get('question') or '')
    if not isinstance(opts, list) or not (OPTION_MIN <= len(opts) <= OPTION_MAX):
        fails.append('option-count %s: %s options' % (qid, len(opts) if isinstance(opts, list) else 'no'))
        return fails, warns
    if any(not flat(o) for o in opts):
        fails.append('option-count %s: an empty option' % qid)
    if not isinstance(ans, int) or isinstance(ans, bool) or not (0 <= ans < len(opts)):
        fails.append('key %s: answer=%r with %d options' % (qid, ans, len(opts)))
        return fails, warns
    seen = {}
    for i, o in enumerate(opts):
        seen.setdefault(flat(o), []).append(i)
    for text, idx in seen.items():
        if len(idx) > 1:
            fails.append('duplicate %s: options %s are the same text' % (qid, idx))
    for i, o in enumerate(opts):
        for tail in DANGLING:
            if flat(o).endswith(tail.strip()):
                if any(w in stem for w in token_whitelist):
                    continue
                fails.append('dangling-token %s: option %d ends in "%s"' % (qid, i, tail.strip()))
    for lang, other in (q.get('variants') or {}).items():
        if isinstance(other, list) and len(other) != len(opts):
            fails.append('variant-count %s: %s has %d options, the primary language %d'
                         % (qid, lang, len(other), len(opts)))
    numeric = [is_numeric(o) for o in opts]
    if len(opts) >= 4 and sum(numeric) == len(opts) - 1:
        odd = numeric.index(False)
        if not re.search(r'\d', flat(opts[odd])):
            where = 'the key' if odd == ans else 'a distractor'
            warns.append('sibling-shape %s: "%s" is %s among %d numeric options'
                         % (qid, flat(opts[odd]), where, len(opts) - 1))
    return fails, warns


def main(argv):
    root = (argv[1] if len(argv) > 1 else '.').rstrip('/')
    strict = '--strict' in argv
    explicit = None
    if '--bank' in argv:
        i = argv.index('--bank')
        if i + 1 < len(argv):
            explicit = argv[i + 1]
    paths, problem = resolve_banks(root, explicit)
    if problem:
        print('UNMEASURED %s: %s' % (root, problem))
        return 2
    whitelist = tuple(w for w in os.environ.get('DANGLING_WHITELIST', 'yalnız').split(',') if w)
    total_rows = total_fails = total_warns = measured = 0
    for path in paths:
        rel = os.path.relpath(path, root)
        if path.endswith('.dart'):
            try:
                rows, unreadable = read_dart_bank(path)
            except (ValueError, IndexError) as exc:
                print('FAIL %s: could not read the Dart bank: %s' % (rel, exc))
                total_fails += 1
                continue
            for qid in unreadable:
                print('FAIL %s: question %s has a literal this reader cannot read' % (rel, qid))
            total_fails += len(unreadable)
        else:
            try:
                bank = json.load(open(path, encoding='utf-8'))
            except ValueError as exc:
                print('FAIL %s: not readable JSON: %s' % (rel, exc))
                total_fails += 1
                continue
            rows = rows_of(bank)
        if rows is None:
            print('skip %s: no question rows in this file' % rel)
            continue
        if not rows:
            # A file that parses to nothing must never read as a pass: an empty
            # read is an unmeasured bank, and saying "0 rows, 0 failures" would be
            # the same false green this gate exists to prevent.
            print('UNMEASURED %s: %s holds no question literals, so its questions are '
                  'generated at runtime rather than authored' % (root, rel))
            continue
        measured += 1
        fails, warns = [], []
        for q in rows:
            f, w = check_row(q, whitelist)
            fails += f
            warns += w
        for line in fails:
            print('FAIL %s: %s' % (rel, line))
        for line in warns:
            print('warn %s: %s' % (rel, line))
        print('%s: %d rows, %d failure(s), %d warning(s)' % (rel, len(rows), len(fails), len(warns)))
        total_rows += len(rows)
        total_fails += len(fails)
        total_warns += len(warns)
    print('%s: %d file(s), %d rows, %d failure(s), %d warning(s)'
          % (root, len(paths), total_rows, total_fails, total_warns))
    if total_fails or (strict and total_warns):
        return 1
    if measured == 0:
        return 2
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
