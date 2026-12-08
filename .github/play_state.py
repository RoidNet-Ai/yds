import json,sys
from google.oauth2 import service_account
from google.auth.transport.requests import AuthorizedSession
pkg=sys.argv[1]
c=service_account.Credentials.from_service_account_file('play-sa.json',scopes=['https://www.googleapis.com/auth/androidpublisher'])
s=AuthorizedSession(c)
B=f'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{pkg}'
e=s.post(B+'/edits',json={}); print('EDIT',e.status_code)
if e.status_code==200:
    eid=e.json()['id']
    t=s.get(B+f'/edits/{eid}/tracks'); print('TRACKS',t.status_code)
    for tr in t.json().get('tracks',[]):
        print('TRACK',tr['track'],[(r.get('status'),r.get('versionCodes'),r.get('name')) for r in tr.get('releases',[])])
    s.delete(B+f'/edits/{eid}')
r=s.get(B+'/subscriptions'); print('SUBS',r.status_code)
for x in r.json().get('subscriptions',[]):
    print('SUB',x['productId'],[(b['basePlanId'],b.get('state')) for b in x.get('basePlans',[])])
r=s.get(B+'/oneTimeProducts'); print('OTP',r.status_code)
for x in r.json().get('oneTimeProducts',[]):
    print('OTP',x['productId'],[(o.get('purchaseOptionId'),o.get('state')) for o in x.get('purchaseOptions',[])])
