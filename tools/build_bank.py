#!/usr/bin/env python3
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
