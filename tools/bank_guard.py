"""Refuse to overwrite a shipped question bank with a build that would lose questions.

What it proves: a builder cannot replace a bank with fewer questions than that bank
holds, and cannot replace a question's text under an id the bank already uses.
What it cannot prove: that the built questions are correct, or that a question
added under a new id is good content.

Run it from a builder, immediately before the write:

    from bank_guard import guard
    guard(path, built_questions)

`built_questions` may be a list of question dicts or a dict with a "questions" list.
A refusal is a non-zero exit naming both counts and the ids it refused on. There is
no flag that turns it off: a shipped question is what a student has already seen, so
a build that disagrees with it is either wrong or needs a new id, and both are
decisions a person makes in the committed bank, not a builder makes by overwriting.
"""
import json
import os
import sys

TEXT_KEYS = ('q', 'question', 'text', 'prompt')
ID_KEYS = ('id', 'qid', 'key')
SHOW = 20


def _questions(obj):
    if isinstance(obj, dict):
        qs = obj.get('questions')
        return qs if isinstance(qs, list) else []
    return obj if isinstance(obj, list) else []


def _pick(q, keys):
    for k in keys:
        v = q.get(k)
        if isinstance(v, str):
            return v
    return None


def guard(path, built):
    """Refuse when writing `built` over the bank at `path` would lose or rewrite a question."""
    built = _questions(built)
    if not built:
        raise SystemExit(f'bank_guard: refusing to write {path}: the build produced no questions')
    if not os.path.exists(path):
        print(f'bank_guard: {path}: no committed bank yet, writing {len(built)} questions',
              file=sys.stderr)
        return
    with open(path, encoding='utf-8') as f:
        committed = _questions(json.load(f))
    have = {str(_pick(q, ID_KEYS)): _pick(q, TEXT_KEYS) for q in committed
            if _pick(q, ID_KEYS) is not None}
    new = {str(_pick(q, ID_KEYS)): _pick(q, TEXT_KEYS) for q in built
           if _pick(q, ID_KEYS) is not None}
    print(f'bank_guard: {path}: committed {len(have)} questions, build emits {len(new)}',
          file=sys.stderr)
    lost = [i for i in have if i not in new]
    changed = [i for i in have if i in new and have[i] != new[i]]
    if not lost and not changed:
        return
    lines = [f'bank_guard: REFUSING to write {path}',
             f'  committed bank holds {len(have)} questions, the build emits {len(new)}']
    if lost:
        lines.append(f'  {len(lost)} question(s) in the bank would be deleted: '
                     + ', '.join(lost[:SHOW]) + (' ...' if len(lost) > SHOW else ''))
    if changed:
        lines.append(f'  {len(changed)} question(s) would have their text rewritten under an id '
                     f'the bank already uses: ' + ', '.join(changed[:SHOW])
                     + (' ...' if len(changed) > SHOW else ''))
    lines.append('  The bank was not written. A shipped question is what a student has seen: '
                 'either make the builder emit it, or give the built question a new id.')
    raise SystemExit('\n'.join(lines))
