import json,os,sys,glob
from google.oauth2 import service_account
from google.auth.transport.requests import AuthorizedSession
pkg=sys.argv[1]
c=service_account.Credentials.from_service_account_file('play-sa.json',scopes=['https://www.googleapis.com/auth/androidpublisher'])
s=AuthorizedSession(c)
B=f'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{pkg}'
e=s.post(B+'/edits',json={}); e.raise_for_status(); eid=e.json()['id']
M='fastlane/metadata/android'
ok=0
for d in sorted(os.listdir(M)):
    code='ar' if d=='ar-SA' else d
    rd=lambda f: open(f'{M}/{d}/{f}').read().strip() if os.path.exists(f'{M}/{d}/{f}') else None
    body={'language':code,'title':rd('title.txt'),'shortDescription':rd('short_description.txt'),'fullDescription':rd('full_description.txt')}
    r=s.put(f'{B}/edits/{eid}/listings/{code}',json=body)
    if r.ok: print(f'LOCALE {code}: ACCEPTED'); ok+=1
    else: print(f'LOCALE {code}: REJECTED {r.status_code} {r.text[:300]!r}')
r=s.post(f'{B}/edits/{eid}:commit')
print('COMMIT',r.status_code,r.text[:300].replace('\n',' '))

# Independent read-back in a fresh edit: print live titles and digit check.
e=s.post(B+'/edits',json={})
if e.ok:
    eid=e.json()['id']
    r=s.get(f'{B}/edits/{eid}/listings')
    print('READBACK listings',r.status_code)
    for loc in r.json().get('listings',[]):
        full=loc.get('fullDescription') or ''
        bad=sum(1 for c in full if '\u0660'<=c<='\u0669' or '\u06f0'<=c<='\u06f9')
        print('READBACK',loc.get('language'),'title=',loc.get('title'),'full_len=',len(full),'arabic_indic=',bad)
    s.delete(f'{B}/edits/{eid}')
