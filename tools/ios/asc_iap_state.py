#!/usr/bin/env python3
"""Read-only App Store Connect IAP/subscription state. Auth from env only."""
import json, os, sys, time
import jwt, requests
API='https://api.appstoreconnect.apple.com'
def token():
    now=int(time.time())
    return jwt.encode({'iss':os.environ['ASC_ISSUER_ID'],'iat':now,'exp':now+900,'aud':'appstoreconnect-v1'},os.environ['ASC_KEY_P8'],algorithm='ES256',headers={'kid':os.environ['ASC_KEY_ID'],'typ':'JWT'})
def get(path,**params):
    r=requests.get(API+path,headers={'Authorization':'Bearer '+token()},params=params)
    print(path,'->',r.status_code)
    if r.status_code>=300:
        print(r.text[:500]); return {}
    return r.json()
apps=get('/v1/apps',**{'filter[bundleId]':os.environ['BUNDLE_ID']}).get('data',[])
if not apps:
    print('APP NOT FOUND for bundle',os.environ['BUNDLE_ID']); sys.exit(0)
app=apps[0]; print('APP',app['id'],app['attributes'].get('bundleId'),app['attributes'].get('name'))
for iap in get(f"/v1/apps/{app['id']}/inAppPurchasesV2",limit=100).get('data',[]):
    a=iap['attributes']; print('IAP',a.get('productId'),a.get('state'),a.get('inAppPurchaseType'),a.get('name'))
for g in get(f"/v1/apps/{app['id']}/subscriptionGroups",limit=100).get('data',[]):
    print('SUBGROUP',g['id'],g['attributes'].get('referenceName'))
    for sub in get(f"/v1/subscriptionGroups/{g['id']}/subscriptions",limit=100).get('data',[]):
        a=sub['attributes']; print('SUB',a.get('productId'),a.get('state'),a.get('subscriptionPeriod'),a.get('name'))
