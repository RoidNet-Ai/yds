import os,sys,glob
from google.oauth2 import service_account
from google.auth.transport.requests import AuthorizedSession
pkg=sys.argv[1]
c=service_account.Credentials.from_service_account_file('play-sa.json',scopes=['https://www.googleapis.com/auth/androidpublisher'])
s=AuthorizedSession(c)
B=f'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{pkg}'
U=f'https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/{pkg}'
e=s.post(B+'/edits',json={}); e.raise_for_status(); eid=e.json()['id']
M='fastlane/metadata/android'
for d in sorted(os.listdir(M)):
    code='ar' if d=='ar-SA' else d
    jobs=[('featureGraphic',[f'{M}/{d}/images/featureGraphic.png']),('phoneScreenshots',sorted(glob.glob(f'{M}/{d}/images/phoneScreenshots/*.png')))]
    for t,files in jobs:
        files=[f for f in files if os.path.exists(f)]
        if not files: print(f'IMAGES {code} {t}: none in repo'); continue
        r=s.delete(f'{B}/edits/{eid}/listings/{code}/{t}')
        if not r.ok: print(f'IMAGES {code} {t}: DELETE FAIL {r.status_code} {r.text[:200]!r}'); continue
        n=0
        for f in files:
            r=s.post(f'{U}/edits/{eid}/listings/{code}/{t}?uploadType=media',data=open(f,'rb').read(),headers={'Content-Type':'image/png'})
            if r.ok: n+=1
            else: print(f'IMAGES {code} {t}: REJECTED {os.path.basename(f)} {r.status_code} {r.text[:250]!r}')
        print(f'IMAGES {code} {t}: uploaded {n}/{len(files)}')
r=s.post(f'{B}/edits/{eid}:commit'); print('COMMIT',r.status_code,r.text[:300].replace('\n',' '))
