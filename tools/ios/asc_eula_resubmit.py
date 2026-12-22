#!/usr/bin/env python3
"""Fix the EULA rejection and resubmit yds 1.0.5 (metadata-only rejection).

Apple rejected submission 502131b2 (2026-12-15): auto-renewable
subscriptions are offered but the App Store description had no functional
Terms of Use (EULA) link. Fix: the official terms/privacy URLs now live at
the end of fastlane/metadata/ios/<locale>/description.txt for tr/en-US/ar-SA.

Modes:
  inspect  read-only: version/products/group/submissions, per-locale
           description terms+privacy presence, privacyPolicyUrl field,
           App Review Notes length, releaseType, attached build.
  apply    sync the three descriptions from the repo, ensure the privacy
           URL field, App Review Notes and automatic release after approval, cancel the
           UNRESOLVED_ISSUES submission, then create ONE new review
           submission with version + subscription group version + every
           subscription version + every IAP version and submit it.
           Same build (metadata-only fix). Errors printed verbatim.

Auth from environment only (ASC_KEY_P8/ASC_KEY_ID/ASC_ISSUER_ID/BUNDLE_ID).
No secret value is ever printed.
"""
import os
import sys
import time
import json

import jwt
import requests

MODE = sys.argv[1] if len(sys.argv) > 1 else 'inspect'
VERSION = sys.argv[2] if len(sys.argv) > 2 else '1.0.5'
API = 'https://api.appstoreconnect.apple.com'
BUNDLE = os.environ['BUNDLE_ID']
TERMS = 'https://roidnet.com/links/app-terms.html'
PRIVACY = 'https://roidnet.com/links/app-privacy.html'
LOCALES = ('tr', 'en-US', 'ar-SA')
META_DIR = 'fastlane/metadata/ios'
NOTES_FILE = 'store/app_review_notes.md'


def token():
    now = int(time.time())
    return jwt.encode({'iss': os.environ['ASC_ISSUER_ID'], 'iat': now,
                       'exp': now + 900, 'aud': 'appstoreconnect-v1'},
                      os.environ['ASC_KEY_P8'], algorithm='ES256',
                      headers={'kid': os.environ['ASC_KEY_ID'], 'typ': 'JWT'})


def call(method, path, body=None, **params):
    headers = {'Authorization': 'Bearer ' + token()}
    if body is not None:
        headers['Content-Type'] = 'application/json'
    r = requests.request(method, API + path, headers=headers,
                         params=params or None,
                         data=json.dumps(body) if body is not None else None,
                         timeout=60)
    print(method, path, '->', r.status_code)
    data = r.json() if r.content else {}
    if r.status_code >= 300:
        print('ERROR BODY:', json.dumps(data, ensure_ascii=False)[:3000])
    return r.status_code, data


def getall(path, **params):
    out, url, first = [], path, True
    params.setdefault('limit', 200)
    while url:
        if first:
            _, data = call('GET', url, **params)
            first = False
        else:
            data = requests.get(
                url, headers={'Authorization': 'Bearer ' + token()},
                timeout=60).json()
        out += data.get('data', [])
        url = (data.get('links') or {}).get('next')
    return out


def read_text(path):
    with open(path, encoding='utf-8') as fh:
        return fh.read().strip()


def describe(app, ver):
    """Print live description/privacy/notes state; return version locs."""
    locs = {x['attributes']['locale']: x for x in getall(
        '/v1/appStoreVersions/%s/appStoreVersionLocalizations' % ver['id'])}
    for locale in LOCALES:
        loc = locs.get(locale)
        desc = (loc or {}).get('attributes', {}).get('description') or ''
        print('DESC', locale, 'chars=%d' % len(desc),
              'terms=%s' % (TERMS in desc), 'privacy=%s' % (PRIVACY in desc))
    info = getall('/v1/apps/%s/appInfos' % app)[0]
    print('APPINFO', info['id'], info['attributes'].get('appStoreState'))
    ilocs = {x['attributes']['locale']: x for x in getall(
        '/v1/appInfos/%s/appInfoLocalizations' % info['id'])}
    for locale in LOCALES:
        loc = ilocs.get(locale)
        print('PRIVACY_URL', locale,
              (loc or {}).get('attributes', {}).get('privacyPolicyUrl'))
    _, detail = call('GET', '/v1/appStoreVersions/%s/appStoreReviewDetail'
                     % ver['id'])
    attrs = (detail.get('data') or {}).get('attributes') or {}
    print('REVIEW_NOTES chars=%d' % len(attrs.get('notes') or ''),
          'demoAccountRequired=%s' % attrs.get('demoAccountRequired'))
    return locs, info, ilocs, detail.get('data')


def main():
    app = getall('/v1/apps', **{'filter[bundleId]': BUNDLE})[0]['id']
    print('APP', app)
    ver = None
    for v in getall('/v1/apps/%s/appStoreVersions' % app,
                    **{'filter[platform]': 'IOS', 'limit': 20}):
        a = v['attributes']
        print('VERSION', a.get('versionString'), a.get('appStoreState'),
              'releaseType=%s' % a.get('releaseType'), v['id'])
        if a.get('versionString') == VERSION:
            ver = v
    if not ver:
        print('BLOCKER version %s not found' % VERSION)
        return 1
    _, bd = call('GET', '/v1/appStoreVersions/%s/build' % ver['id'])
    bdata = bd.get('data') or {}
    print('BUILD attached', bdata.get('id'),
          (bdata.get('attributes') or {}).get('version'),
          (bdata.get('attributes') or {}).get('processingState'))

    locs, info, ilocs, detail = describe(app, ver)

    items = [('appStoreVersion', 'appStoreVersions', ver['id'], VERSION)]
    for iap in getall('/v1/apps/%s/inAppPurchasesV2' % app):
        pid = iap['attributes']['productId']
        print('IAP', pid, iap['attributes'].get('state'))
        for iv in getall('/v2/inAppPurchases/%s/versions' % iap['id']):
            print(' IAPVERSION', iv['id'], iv['attributes'].get('state'))
            if iv['attributes'].get('state') not in ('APPROVED', 'REJECTED'):
                items.append(('inAppPurchaseVersion', 'inAppPurchaseVersions',
                              iv['id'], pid))
    for group in getall('/v1/apps/%s/subscriptionGroups' % app):
        print('GROUP', group['id'],
              group['attributes'].get('referenceName'))
        for gv in getall('/v1/subscriptionGroups/%s/versions' % group['id']):
            print(' GROUPVERSION', gv['id'], gv['attributes'].get('state'))
            if gv['attributes'].get('state') not in ('APPROVED', 'REJECTED'):
                items.append(('subscriptionGroupVersion',
                              'subscriptionGroupVersions', gv['id'], 'group'))
        for sub in getall('/v1/subscriptionGroups/%s/subscriptions'
                          % group['id']):
            pid = sub['attributes']['productId']
            print('SUB', pid, sub['attributes'].get('state'))
            for sv in getall('/v1/subscriptions/%s/versions' % sub['id']):
                print(' SUBVERSION', sv['id'], sv['attributes'].get('state'))
                if sv['attributes'].get('state') not in ('APPROVED',
                                                         'REJECTED'):
                    items.append(('subscriptionVersion',
                                  'subscriptionVersions', sv['id'], pid))
    print('ITEMS', [(i[0], i[3]) for i in items])

    subs = getall('/v1/apps/%s/reviewSubmissions' % app,
                  **{'filter[platform]': 'IOS', 'limit': 20})
    for rs in subs:
        print('REVIEW_SUBMISSION', rs['id'], rs['attributes'])

    if MODE == 'cancel':
        # Cancel superseded waiting/unresolved submissions and wait for
        # completion so the version becomes editable again.
        for rs in subs:
            if rs['attributes'].get('state') in ('UNRESOLVED_ISSUES',
                                                 'WAITING_FOR_REVIEW'):
                st, data = call('PATCH', '/v1/reviewSubmissions/%s' % rs['id'],
                                {'data': {'type': 'reviewSubmissions',
                                          'id': rs['id'],
                                          'attributes': {'canceled': True}}})
                print('CANCEL', rs['id'], st,
                      (data.get('data') or {}).get('attributes'))
                if st >= 300:
                    return 1
                for _ in range(60):
                    _, chk = call('GET', '/v1/reviewSubmissions/%s' % rs['id'])
                    cstate = (chk.get('data') or {}).get(
                        'attributes', {}).get('state')
                    print('CANCEL WAIT', rs['id'], cstate)
                    if cstate == 'COMPLETE':
                        break
                    time.sleep(5)
        for v in getall('/v1/apps/%s/appStoreVersions' % app,
                        **{'filter[platform]': 'IOS', 'limit': 20}):
            print('VERSION AFTER CANCEL', v['attributes'].get('versionString'),
                  v['attributes'].get('appStoreState'))
        return 0
    if MODE != 'apply':
        return 0

    state = ver['attributes'].get('appStoreState')
    if state in ('WAITING_FOR_REVIEW', 'IN_REVIEW'):
        print('ALREADY', state, '; nothing to do')
        return 0

    # 1) Descriptions from the repo (terms + privacy links at the end).
    for locale in LOCALES:
        want = read_text(os.path.join(META_DIR, locale, 'description.txt'))
        assert TERMS in want and PRIVACY in want, locale
        loc = locs.get(locale)
        if not loc:
            print('BLOCKER no version localization', locale)
            return 1
        if (loc['attributes'].get('description') or '') == want:
            print('DESC', locale, 'already matches repo')
            continue
        st, _ = call('PATCH', '/v1/appStoreVersionLocalizations/%s'
                     % loc['id'],
                     {'data': {'type': 'appStoreVersionLocalizations',
                               'id': loc['id'],
                               'attributes': {'description': want}}})
        print('DESC', locale, 'PATCH ->', st)
        if st >= 300:
            return 1

    # 2) Privacy policy URL field (official URL; utm variant also valid).
    for locale in LOCALES:
        loc = ilocs.get(locale)
        cur = (loc or {}).get('attributes', {}).get('privacyPolicyUrl') or ''
        if cur.startswith(PRIVACY):
            print('PRIVACY_URL', locale, 'ok:', cur)
            continue
        st, _ = call('PATCH', '/v1/appInfoLocalizations/%s' % loc['id'],
                     {'data': {'type': 'appInfoLocalizations',
                               'id': loc['id'],
                               'attributes': {'privacyPolicyUrl': PRIVACY}}})
        print('PRIVACY_URL', locale, 'PATCH ->', st)
        if st >= 300:
            return 1

    # 3) App Review Notes + automatic release after approval (Muhammad's rule of 2026-12-21: never MANUAL).
    notes = read_text(NOTES_FILE)
    cur_notes = ((detail or {}).get('attributes') or {}).get('notes') or ''
    if cur_notes == notes:
        print('REVIEW_NOTES already up to date (%d chars)' % len(notes))
    else:
        attrs = {'notes': notes, 'demoAccountRequired': False,
                 'contactEmail': 'info@roidnet.com',
                 'contactPhone': '+905510185488'}
        cur = (detail or {}).get('attributes') or {}
        for key in ('contactFirstName', 'contactLastName',
                    'contactEmail', 'contactPhone'):
            if cur.get(key):
                attrs[key] = cur[key]
        st, _ = call('PATCH', '/v1/appStoreReviewDetails/%s' % detail['id'],
                     {'data': {'type': 'appStoreReviewDetails',
                               'id': detail['id'], 'attributes': attrs}})
        print('REVIEW_NOTES PATCH ->', st)
        if st >= 300:
            return 1
    if ver['attributes'].get('releaseType') != 'AFTER_APPROVAL':
        st, _ = call('PATCH', '/v1/appStoreVersions/%s' % ver['id'],
                     {'data': {'type': 'appStoreVersions', 'id': ver['id'],
                               'attributes': {'releaseType': 'AFTER_APPROVAL'}}})
        print('RELEASE_TYPE AFTER_APPROVAL PATCH ->', st)
        if st >= 300:
            return 1
    else:
        print('RELEASE_TYPE already AFTER_APPROVAL')

    # 4) Cancel the unresolved (rejected) or still-waiting submission of
    #    the superseded version to free its items (the target version
    #    itself already returned above if it is waiting), then submit
    #    version + group + products in ONE new submission.
    for rs in subs:
        if rs['attributes'].get('state') in ('UNRESOLVED_ISSUES',
                                             'WAITING_FOR_REVIEW'):
            st, data = call('PATCH', '/v1/reviewSubmissions/%s' % rs['id'],
                            {'data': {'type': 'reviewSubmissions',
                                      'id': rs['id'],
                                      'attributes': {'canceled': True}}})
            print('CANCEL SUPERSEDED', rs['id'], st,
                  (data.get('data') or {}).get('attributes'))
            if st >= 300:
                return 1
            # Cancellation is asynchronous (CANCELING -> COMPLETE); items
            # stay locked in the old submission until it completes.
            for _ in range(36):
                _, chk = call('GET', '/v1/reviewSubmissions/%s' % rs['id'])
                cstate = (chk.get('data') or {}).get(
                    'attributes', {}).get('state')
                print('CANCEL WAIT', rs['id'], cstate)
                if cstate == 'COMPLETE':
                    break
                time.sleep(5)
    rs_id = None
    for rs in subs:
        if rs['attributes'].get('state') == 'READY_FOR_REVIEW':
            rs_id = rs['id']
            print('REUSE draft reviewSubmission', rs_id)
            break
    if not rs_id:
        st, data = call('POST', '/v1/reviewSubmissions',
                        {'data': {'type': 'reviewSubmissions',
                                  'attributes': {'platform': 'IOS'},
                                  'relationships': {'app': {'data': {
                                      'type': 'apps', 'id': app}}}}})
        if st >= 300:
            return 1
        rs_id = data['data']['id']
        print('CREATED reviewSubmission', rs_id, data['data']['attributes'])

    existing = set()
    for item in getall('/v1/reviewSubmissions/%s/items' % rs_id,
                       **{'limit': 50}):
        for rel in (item.get('relationships') or {}).values():
            ref = rel.get('data') or {}
            if ref.get('id'):
                existing.add(ref['id'])
    print('EXISTING ITEM IDS', existing)
    failed = 0
    for rel, typ, rid, label in items:
        if rid in existing:
            print('ADD ITEM (already)', rel, label)
            continue
        st, add_data = call('POST', '/v1/reviewSubmissionItems',
                     {'data': {'type': 'reviewSubmissionItems',
                               'relationships': {
                                   'reviewSubmission': {'data': {
                                       'type': 'reviewSubmissions',
                                       'id': rs_id}},
                                   rel: {'data': {'type': typ, 'id': rid}}}}})
        print('ADD ITEM', rel, label, st)
        if st >= 300 and 'already added to this reviewSubmission' in json.dumps(add_data):
            print('ADD ITEM (already present)', rel, label)
            st = 201
        failed += 1 if st >= 300 else 0
    if failed:
        print('BLOCKER %d item(s) could not be added; not submitting'
              % failed)
        return 1

    st, data = call('PATCH', '/v1/reviewSubmissions/%s' % rs_id,
                    {'data': {'type': 'reviewSubmissions', 'id': rs_id,
                              'attributes': {'submitted': True}}})
    print('SUBMITTED', st, (data.get('data') or {}).get('attributes'))
    if st >= 300:
        return 1

    # 5) Read back everything in the same run.
    _, data = call('GET', '/v1/reviewSubmissions/%s' % rs_id)
    print('FINAL reviewSubmission', rs_id,
          (data.get('data') or {}).get('attributes'))
    for item in getall('/v1/reviewSubmissions/%s/items' % rs_id,
                       **{'limit': 50}):
        print('FINAL ITEM', item['id'],
              item['attributes'].get('state'))
    for v in getall('/v1/apps/%s/appStoreVersions' % app,
                    **{'filter[platform]': 'IOS', 'limit': 20}):
        print('VERSION AFTER', v['attributes'].get('versionString'),
              v['attributes'].get('appStoreState'),
              'releaseType=%s' % v['attributes'].get('releaseType'))
    describe(app, ver)
    return 0


if __name__ == '__main__':
    sys.exit(main())
