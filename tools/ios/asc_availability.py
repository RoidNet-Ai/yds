#!/usr/bin/env python3
"""Inspect / restore App Store availability for yds.

Modes: inspect (read-only) | apply (restore all territories available).
'Removed from App Store' label despite READY_FOR_SALE usually means
appAvailability has no available territories.
"""
import os, sys, time, json
import jwt, requests

MODE = sys.argv[1] if len(sys.argv) > 1 else 'inspect'
API = 'https://api.appstoreconnect.apple.com'
BUNDLE = os.environ['BUNDLE_ID']


def token():
    now = int(time.time())
    return jwt.encode({'iss': os.environ['ASC_ISSUER_ID'], 'iat': now,
                       'exp': now + 900, 'aud': 'appstoreconnect-v1'},
                      os.environ['ASC_KEY_P8'], algorithm='ES256',
                      headers={'kid': os.environ['ASC_KEY_ID'], 'typ': 'JWT'})


def call(method, path, body=None, **params):
    h = {'Authorization': 'Bearer ' + token()}
    if body is not None:
        h['Content-Type'] = 'application/json'
    r = requests.request(method, API + path, headers=h, params=params,
                         json=body, timeout=60)
    d = r.json() if r.content else {}
    print(method, path, '->', r.status_code, flush=True)
    if r.status_code >= 300:
        print(json.dumps(d)[:6000], flush=True)
    return r.status_code, d


def getall(path, **params):
    out, url, first = [], path, True
    while url:
        if first:
            _, d = call('GET', url, **params)
            first = False
        else:
            d = requests.get(url, headers={'Authorization': 'Bearer ' + token()},
                             timeout=60).json()
        out += d.get('data', [])
        url = (d.get('links') or {}).get('next')
    return out


def report(app, label):
    st, d = call('GET', f'/v2/appAvailabilities/{app}')
    if st >= 300:
        st, d = call('GET', f'/v1/apps/{app}/appAvailability')
    av = d.get('data') or {}
    print(label, 'APP_AVAILABILITY', st, av.get('id'), av.get('attributes'))
    tas = []
    if av.get('id'):
        tas = getall(f"/v2/appAvailabilities/{av['id']}/territoryAvailabilities",
                     **{'limit': 200, 'include': 'territory'})
    avail, unavail = [], []
    for ta in tas:
        terr = ((ta.get('relationships') or {}).get('territory') or {}) \
            .get('data') or {}
        tid = terr.get('id')
        a = ta.get('attributes') or {}
        (avail if a.get('available') else unavail).append(
            (tid, a.get('releaseDate'), a.get('preOrderEnabled')))
    print(label, 'TERRITORIES total', len(tas),
          'available', len(avail), 'unavailable', len(unavail))
    print(label, 'TUR', [x for x in avail + unavail if x[0] == 'TUR'],
          'USA', [x for x in avail + unavail if x[0] == 'USA'])
    print(label, 'UNAVAILABLE_SAMPLE', unavail[:20])
    return av, avail, unavail


app = getall('/v1/apps', **{'filter[bundleId]': BUNDLE})[0]['id']
print('APP', app, BUNDLE)
for v in getall(f'/v1/apps/{app}/appStoreVersions',
                **{'filter[platform]': 'IOS', 'limit': 20}):
    a = v['attributes']
    print('VERSION', a.get('versionString'),
          'appStoreState=', a.get('appStoreState'),
          'appVersionState=', a.get('appVersionState'),
          'releaseType=', a.get('releaseType'),
          'earliestReleaseDate=', a.get('earliestReleaseDate'),
          'createdDate=', a.get('createdDate'), v['id'])
    if a.get('versionString') == (sys.argv[2] if len(sys.argv)>2 else '1.0.5'):
        st, bd = call('GET', f"/v1/appStoreVersions/{v['id']}/build")
        b = bd.get('data') or {}
        print('BUILD attached', (b.get('attributes') or {}).get('version'),
              (b.get('attributes') or {}).get('processingState'))

st, d = call('GET', f'/v1/apps/{app}/appPriceSchedule',
             **{'include': 'baseTerritory,manualPrices,automaticPrices'})
sched = d.get('data') or {}
incl = d.get('included') or []
print('APP_PRICE_SCHEDULE', st, sched.get('id'),
      [(i['type'], i['id']) for i in incl][:10],
      'prices', sum(1 for i in incl if i['type'] == 'appPrices'))

av, avail, unavail = report(app, 'BEFORE')

if MODE == 'apply':
    territories = getall('/v1/territories', **{'limit': 200})
    print('ALL_TERRITORIES', len(territories))
    if len(avail) >= len(territories) and av.get('id'):
        print('APPLY skipped: already available everywhere')
    else:
        included, rels = [], []
        for i, t in enumerate(territories):
            key = '${ta%d}' % i
            rels.append({'type': 'territoryAvailabilities', 'id': key})
            included.append({
                'type': 'territoryAvailabilities', 'id': key,
                'attributes': {'available': True, 'preOrderEnabled': False},
                'relationships': {'territory': {'data': {
                    'type': 'territories', 'id': t['id']}}}})
        body = {'data': {'type': 'appAvailabilities',
                         'attributes': {'availableInNewTerritories': True},
                         'relationships': {
                             'app': {'data': {'type': 'apps', 'id': app}},
                             'territoryAvailabilities': {'data': rels}}},
                'included': included}
        st, d = call('POST', '/v2/appAvailabilities', body)
        print('APPLY_POST', st, (d.get('data') or {}).get('id'),
              (d.get('data') or {}).get('attributes'))
        if st >= 300:
            sys.exit(1)
    report(app, 'AFTER')
print('DONE', MODE)
