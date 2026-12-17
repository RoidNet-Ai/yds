#!/usr/bin/env python3
"""Store listing guard.

An app's listing is stamped from a template, and the template used to carry a
real product's words. This fails the gate when a listing still holds another
product's copy, when a placeholder was never filled, or when the Android and
iOS descriptions describe different products.

A repo that ships only to Android has no iOS listing and that is not a defect,
so the guard says so and passes. A repo that declares iOS support - an Xcode
project, a pod file, or a workflow that publishes to App Store Connect - and
still has no iOS listing fails with the missing path, because the listing is
owed. Neither case may end in a traceback: a guard that dies on a missing file
has stopped guarding anything.

Run from the app repo root: python3 tools/listing_guard.py
"""

import pathlib
import re
import sys

META = pathlib.Path('fastlane/metadata')

# Files that only exist when the repo builds for iOS.
IOS_PROJECT_SIGNALS = [
    'ios/Runner.xcodeproj',
    'ios/Runner.xcworkspace',
    'ios/Podfile',
    'ios/Runner/Info.plist',
]

# Markers inside a workflow or a codemagic file that mean the repo publishes to
# the App Store, which needs an iOS listing whether or not one is checked in yet.
IOS_PUBLISH_MARKERS = ['IOS_APP_STORE', 'appStoreVersions', 'app_store_connect']

# Words that only ever belonged to the app the template was cut from.
TEMPLATE_MARKERS = [
    'commercial driver\'s license',
    'knowledge-test prep',
    'your app name here',
    'describe your app here',
    'insert description',
    'todo: rewrite',
    'template copy',
]

# A placeholder that must be filled before a listing can ship.
PLACEHOLDER_MARKERS = [
    '__APP_NAME__',
    '__SUBTITLE__',
    '__DESCRIPTION__',
    '__KEYWORDS__',
    '__PROMO__',
    '__RELEASE_NOTES__',
    '__CHANGELOG__',
    'lorem ipsum',
]

STOPWORDS = {
    'the', 'and', 'for', 'with', 'your', 'you', 'that', 'this', 'from', 'into',
    'كل', 'على', 'في', 'من', 'إلى', 'مع', 'التي', 'هذا', 'هذه',
}


def text_files():
    if not META.is_dir():
        return []
    return sorted(p for p in META.rglob('*') if p.is_file() and p.suffix == '.txt')


def read(path):
    """Text of a file, or None when it is not there. Never raises on absence."""
    try:
        return path.read_text(encoding='utf-8')
    except (FileNotFoundError, NotADirectoryError):
        return None
    except UnicodeDecodeError:
        return ''


def ios_presence():
    """The repo's own evidence that it targets iOS, or None when it has none."""
    for signal in IOS_PROJECT_SIGNALS:
        if pathlib.Path(signal).exists():
            return signal
    candidates = []
    workflows = pathlib.Path('.github/workflows')
    if workflows.is_dir():
        candidates += sorted(p for p in workflows.iterdir() if p.is_file())
    codemagic = pathlib.Path('codemagic.yaml')
    if codemagic.is_file():
        candidates.append(codemagic)
    for path in candidates:
        body = read(path)
        if not body:
            continue
        lowered = body.lower()
        for marker in IOS_PUBLISH_MARKERS:
            if marker.lower() in lowered:
                return f'{path} publishes to the App Store ("{marker}")'
    return None


def tokens(value):
    words = re.findall(r'[^\W\d_]{4,}', value.lower())
    return {w for w in words if w not in STOPWORDS}


def main():
    problems = []
    notes = []
    files = text_files()
    if not files:
        problems.append('no fastlane/metadata text files found')
    for path in files:
        body = (read(path) or '').lower()
        for marker in TEMPLATE_MARKERS:
            if marker in body:
                problems.append(f'{path}: carries the template product\'s copy ("{marker}")')
        for marker in PLACEHOLDER_MARKERS:
            if marker.lower() in body:
                problems.append(f'{path}: unfilled placeholder {marker}')

    # The product test: the two stores must describe the same app. A shared
    # word count below three means one of them is still another product's text.
    ios_listing = META / 'ios' / 'en-US' / 'description.txt'
    android_listing = META / 'android' / 'en-US' / 'full_description.txt'
    ios_desc = read(ios_listing)
    android_desc = read(android_listing)
    compared = False

    if ios_desc is None:
        declared = ios_presence()
        if declared:
            problems.append(
                f'no iOS store listing at {ios_listing}: this repo declares iOS '
                f'presence ({declared}) but carries no iOS listing'
            )
        else:
            notes.append(
                f'no iOS listing at {ios_listing}; this repo declares no iOS '
                'presence, so it is Android only and the cross-store test was skipped'
            )
    elif android_desc is None:
        notes.append(
            f'no Android full description at {android_listing}; the cross-store '
            'test was skipped'
        )
    elif ios_desc.strip() and android_desc.strip():
        compared = True
        shared = tokens(ios_desc) & tokens(android_desc)
        if len(shared) < 3:
            problems.append(
                'iOS description and Android full description look like '
                f'different products (only {len(shared)} shared words)'
            )

    if problems:
        print('listing guard failed:')
        for p in problems:
            print('  -', p)
        for n in notes:
            print('  note:', n)
        return 1

    verdict = 'Android and iOS agree' if compared else 'no cross-store comparison needed'
    print(f'listing guard ok: {len(files)} metadata files, no template copy, '
          f'no placeholders, {verdict}')
    for n in notes:
        print('  note:', n)
    return 0


if __name__ == '__main__':
    sys.exit(main())
