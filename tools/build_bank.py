#!/usr/bin/env python3
from bank_guard import guard  # refuses a build that would lose a shipped question
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import content_vocab1, content_vocab2, content_grammar, content_vocab3, content_vocab4, content_vocab5, content_vocab6, content_vocab7, content_vocab8, content_vocab9, content_vocab10, content_vocab11, content_vocab12, content_vocab13
CATS = [
 ("vocab1","Vocabulary: Core","Frequency-ranked academic words with Turkish meanings","menu_book",content_vocab1.QUESTIONS),
 ("vocab2","Vocabulary: Advanced","Harder YDS/YÖKDİL words with Turkish meanings","school",content_vocab2.QUESTIONS),
 ("vocab3","Vocabulary: Upper-Intermediate","Academic verbs, adjectives and collocations with Turkish meanings","auto_stories",content_vocab3.QUESTIONS),
 ("vocab4","Vocabulary: Exam Words","High-frequency exam words with Turkish meanings","quiz",content_vocab4.QUESTIONS),
 ("vocab5","Vocabulary: Mastery","Advanced exam set with Turkish meanings","workspace_premium",content_vocab5.QUESTIONS),
 ("vocab6","Vocabulary: Advanced II","Advanced exam words set two with Turkish meanings","psychology",content_vocab6.QUESTIONS),
 ("vocab7","Vocabulary: Expert","Expert-level exam set with Turkish meanings","military_tech",content_vocab7.QUESTIONS),
 ("vocab8","Vocabulary: Expert II","Expert-level exam set two with Turkish meanings","emoji_objects",content_vocab8.QUESTIONS),
 ("vocab9","Vocabulary: Elite","Hardest exam set with Turkish meanings","diamond",content_vocab9.QUESTIONS),
 ("vocab10","Vocabulary: Elite II","Elite exam set two with Turkish meanings","stars",content_vocab10.QUESTIONS),
 ("vocab11","Vocabulary: Final Stretch","Last 40 of the 500-word free core with Turkish meanings","flag",content_vocab11.QUESTIONS),
 ("vocab12","Vocabulary: Pro","Pro-level exam set with Turkish meanings","verified",content_vocab12.QUESTIONS),
 ("vocab13","Vocabulary: Final 500","Completes the 500-word free core with Turkish meanings","emoji_events",content_vocab13.QUESTIONS),
 ("grammar","Grammar","Tenses, prepositions, conjunctions, inversion","edit_note",content_grammar.QUESTIONS),
]
os.makedirs('../assets/questions', exist_ok=True)
import hashlib as _hl
def permute(q):
    ch=q['choices']; n=len(ch)
    if n<2: return
    j=' '.join(ch).lower()
    if any(k in j for k in ('all of the above','none of the above','yukaridakilerin hepsi','yukarıdakilerin hepsi','asagidakilerin hepsi','aşağıdakilerin hepsi','hicbiri','hiçbiri','both a and b','a dan b','a ve b')): return
    correct=ch[q['answer']]
    h=int(_hl.sha256(q['id'].encode()).hexdigest(),16)
    target=h % n
    rest=[c for i,c in enumerate(ch) if i!=q['answer']]
    k=(h>>8)%len(rest)
    rest=rest[k:]+rest[:k]
    q['choices']=rest[:target]+[correct]+rest[target:]
    q['answer']=target
seen=set(); total=0; man=[]
for cid,title,sub,icon,qs in CATS:
    for q in qs:
        assert q['id'] not in seen, q['id']; seen.add(q['id'])
        assert len(q['choices'])==4 and 0<=q['answer']<4, q['id']
        q.pop('ar', None)
        q['sample']=False
    for q in qs: permute(q)
    guard(f'../assets/questions/{cid}.json', qs)
    json.dump({"questions":qs}, open(f'../assets/questions/{cid}.json','w'), ensure_ascii=False, indent=1)
    man.append({"id":cid,"title":title,"subtitle":sub,"icon":icon,"endorsement":False})
    total+=len(qs); print(cid, len(qs))
json.dump({"categories":man}, open('../assets/questions/manifest.json','w'), ensure_ascii=False, indent=1)
print('TOTAL', total)
