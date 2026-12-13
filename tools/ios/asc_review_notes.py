#!/usr/bin/env python3
"""Fill App Review Notes (appStoreReviewDetail) proactively via ASC API.

Muhammad's standing rule (2026-12-13): every Apple submission carries review
notes explaining purpose, audience, how to reach free/paid content, external
services, regional differences and what each product unlocks, so Apple does
not have to ask for a video/explanation under Guideline 2.1.

Modes (env MODE): check = read-only report; apply = PATCH/POST the detail,
then re-read it and the version state. Never withdraws or cancels a review
submission; if Apple rejects the edit while the version is WAITING_FOR_REVIEW,
the verbatim response is printed and the notes stay ready in
store/app_review_notes.md for the next version or an Apple follow-up.

Auth from env only: ASC_KEY_P8, ASC_KEY_ID, ASC_ISSUER_ID, BUNDLE_ID.
"""
import json
import os
import sys
import time

import jwt
import requests

API = 'https://api.appstoreconnect.apple.com'
NOTES_FILE = os.environ.get('NOTES_FILE', 'store/app_review_notes.md')
CONTACT_EMAIL = os.environ.get('CONTACT_EMAIL', 'info@roidnet.com')
CONTACT_PHONE = os.environ.get('CONTACT_PHONE', '+905510185488')
CONTACT_FIRST = os.environ.get('CONTACT_FIRST_NAME', 'Muhammad')
CONTACT_LAST = os.environ.get('CONTACT_LAST_NAME', 'RoidNet')


def token():
    now = int(time.time())
    return jwt.encode(
        {'iss': os.environ['ASC_ISSUER_ID'], 'iat': now, 'exp': now + 900,
         'aud': 'appstoreconnect-v1'},
        os.environ['ASC_KEY_P8'], algorithm='ES256',
        headers={'kid': os.environ['ASC_KEY_ID'], 'typ': 'JWT'})


def call(method, path, body=None, **params):
    headers = {'Authorization': 'Bearer ' + token()}
    if body is not None:
        headers['Content-Type'] = 'application/json'
    r = requests.request(method, API + path, headers=headers, params=params,
                         data=None if body is None else json.dumps(body))
    print('%s %s -> %s' % (method, path, r.status_code))
    return r


def show_detail(label, detail):
    if not detail:
        print('%s: none' % label)
        return
    a = detail.get('attributes', {})
    notes = a.get('notes') or ''
    print('%s id=%s' % (label, detail.get('id')))
    print('  contact: %s %s <%s> %s' % (a.get('contactFirstName'),
          a.get('contactLastName'), a.get('contactEmail'),
          a.get('contactPhone')))
    print('  demoAccountRequired=%s demoAccountName=%s passwordSet=%s'
          % (a.get('demoAccountRequired'), a.get('demoAccountName'),
             bool(a.get('demoAccountPassword'))))
    print('  notes: %d chars' % len(notes))
    if notes:
        print('  notes first line: %s' % notes.splitlines()[0][:120])
        print('  notes last line: %s' % notes.splitlines()[-1][:120])


def main():
    mode = os.environ.get('MODE', 'check')
    want_version = os.environ.get('VERSION', '1.0.5')
    with open(NOTES_FILE, encoding='utf-8') as fh:
        notes = fh.read().strip()
    print('notes file %s: %d chars' % (NOTES_FILE, len(notes)))

    r = call('GET', '/v1/apps', **{'filter[bundleId]': os.environ['BUNDLE_ID']})
    apps = r.json().get('data', [])
    if not apps:
        print('APP NOT FOUND'); return 1
    app = apps[0]
    print('APP', app['id'], app['attributes'].get('bundleId'),
          app['attributes'].get('name'))

    r = call('GET', '/v1/apps/%s/appStoreVersions' % app['id'],
             **{'filter[platform]': 'IOS', 'limit': 50})
    versions = r.json().get('data', [])
    ver = None
    for v in versions:
        a = v['attributes']
        print('VERSION', a.get('versionString'), a.get('appStoreState'),
              a.get('releaseType'), v['id'])
        if a.get('versionString') == want_version:
            ver = v
    if ver is None:
        print('VERSION %s NOT FOUND' % want_version); return 1
    state_before = ver['attributes'].get('appStoreState')
    print('TARGET version %s state=%s' % (want_version, state_before))

    r = call('GET', '/v1/appStoreVersions/%s/build' % ver['id'])
    build = (r.json().get('data') or {}) if r.status_code < 300 else {}
    if build:
        ba = build.get('attributes', {})
        print('BUILD', ba.get('version'), ba.get('processingState'))

    r = call('GET', '/v1/appStoreVersions/%s/appStoreReviewDetail' % ver['id'])
    detail = (r.json().get('data') if r.status_code < 300 else None)
    show_detail('CURRENT review detail', detail)

    if mode != 'apply':
        print('RESULT=CHECK_ONLY state=%s' % state_before)
        return 0

    cur = (detail or {}).get('attributes', {})
    attrs = {
        'notes': notes,
        'demoAccountRequired': False,
        'contactEmail': cur.get('contactEmail') or CONTACT_EMAIL,
        'contactPhone': cur.get('contactPhone') or CONTACT_PHONE,
        'contactFirstName': cur.get('contactFirstName') or CONTACT_FIRST,
        'contactLastName': cur.get('contactLastName') or CONTACT_LAST,
    }
    if detail:
        body = {'data': {'type': 'appStoreReviewDetails', 'id': detail['id'],
                         'attributes': attrs}}
        r = call('PATCH', '/v1/appStoreReviewDetails/%s' % detail['id'], body)
    else:
        body = {'data': {'type': 'appStoreReviewDetails', 'attributes': attrs,
                         'relationships': {'appStoreVersion': {
                             'data': {'type': 'appStoreVersions',
                                      'id': ver['id']}}}}}
        r = call('POST', '/v1/appStoreReviewDetails', body)
    if r.status_code >= 300:
        print('WRITE REJECTED verbatim: %s' % r.text[:2000])
        print('RESULT=REJECTED status=%s state=%s' % (r.status_code, state_before))
    else:
        print('RESULT=UPDATED status=%s' % r.status_code)

    r = call('GET', '/v1/appStoreVersions/%s/appStoreReviewDetail' % ver['id'])
    show_detail('AFTER review detail',
                r.json().get('data') if r.status_code < 300 else None)
    r = call('GET', '/v1/appStoreVersions/%s' % ver['id'])
    after = r.json()['data']['attributes']
    print('VERSION AFTER', after.get('versionString'),
          after.get('appStoreState'), after.get('releaseType'))
    print('STATE_UNCHANGED=%s' % (after.get('appStoreState') == state_before))
    return 0


if __name__ == '__main__':
    sys.exit(main())
