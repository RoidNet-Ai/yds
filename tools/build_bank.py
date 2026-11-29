#!/usr/bin/env python3
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import content_vocab1, content_vocab2, content_grammar
CATS = [
 ("vocab1","Vocabulary: Core","Frequency-ranked academic words with Turkish meanings","menu_book",content_vocab1.QUESTIONS),
 ("vocab2","Vocabulary: Advanced","Harder YDS/YÖKDİL words with Turkish meanings","school",content_vocab2.QUESTIONS),
 ("grammar","Grammar","Tenses, prepositions, conjunctions, inversion","edit_note",content_grammar.QUESTIONS),
]
os.makedirs('../assets/questions', exist_ok=True)
seen=set(); total=0; man=[]
for cid,title,sub,icon,qs in CATS:
    for q in qs:
        assert q['id'] not in seen, q['id']; seen.add(q['id'])
        assert len(q['choices'])==4 and 0<=q['answer']<4, q['id']
        q.pop('ar', None)
        q['sample']=False
    json.dump({"questions":qs}, open(f'../assets/questions/{cid}.json','w'), ensure_ascii=False, indent=1)
    man.append({"id":cid,"title":title,"subtitle":sub,"icon":icon,"endorsement":False})
    total+=len(qs); print(cid, len(qs))
json.dump({"categories":man}, open('../assets/questions/manifest.json','w'), ensure_ascii=False, indent=1)
print('TOTAL', total)
