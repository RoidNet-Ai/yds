# -*- coding: utf-8 -*-
"""The store set's copy, in one place.

Moved here from tool/make_store_images.py, which drew the frames but kept the
captions in dicts beside its drawing code: copy a gate cannot read. The
compositor now reads this file and the copy gates run before a frame is drawn.

Captions state only verifiable facts. No price, no free claim, no ranking
claim: the tier belongs in the listing text, where a reader can check it.
"""

# Per locale, one (title, subtitle) per frame.
CAPTIONS = {'tr-TR': [("YDS ve YÖKDİL'e hazırlan", 'Bugünkü hedefin tek ekranda'),
           ('Cevabı gör, nedenini öğren', 'Her soruda açıklama'),
           ('Günün sorusu', 'Her gün bir adım'),
           ('Süreli deneme sınavı', 'Gerçek sınav gibi çalış'),
           ('Kelime ve dil bilgisi', 'Hızlı, zor ve seviye testleri'),
           ('İlerlemeni takip et', 'Konuya göre doğruluk oranın'),
           ('Koyu tema', 'Gece çalışmak için rahat'),
           ('Gün boyu hazır', 'Açık ve koyu temada net ekran')],
 'en-US': [('Get ready for YDS and YÖKDİL', "Today's goal on one screen"),
           ('See the answer, learn why', 'An explanation on every question'),
           ('Question of the day', 'One step every day'),
           ('Timed mock exams', 'Practice like the real test'),
           ('Vocabulary and grammar', 'Quick, hard and level tests'),
           ('Track your progress', 'Accuracy by topic'),
           ('Dark theme', 'Comfortable for night study'),
           ('Ready all day', 'Clear in light and dark')],
 'ar': [('استعد لاختبار YDS', 'هدفك اليوم في شاشة واحدة'),
        ('اعرف الإجابة وافهم السبب', 'شرح لكل سؤال'),
        ('سؤال اليوم', 'خطوة كل يوم'),
        ('اختبارات تجريبية مؤقتة', 'تدرب كأنه الامتحان الحقيقي'),
        ('مفردات وقواعد', 'اختبارات سريعة وصعبة وبحسب المستوى'),
        ('تابع تقدمك', 'نسبة الصواب لكل موضوع'),
        ('الوضع الداكن', 'مريح للدراسة ليلاً'),
        ('جاهز طوال اليوم', 'واضح في الفاتح والداكن')]}

# The feature graphic's two lines, per locale.
FEATURE = {'tr-TR': ('YDS & YÖKDİL', 'Kelime ve dil bilgisi, açıklamalı sorular'),
 'en-US': ('YDS & YÖKDİL', 'Vocabulary and grammar with explanations'),
 'ar': ('YDS', 'مفردات وقواعد مع الشرح')}


def as_frames():
    """The copy in the shape sheet.gates.no_price_claims reads."""
    frames = []
    for lang, caps in CAPTIONS.items():
        for title, sub in caps:
            frames.append({"lang": lang, "pill": "", "sub": sub,
                           "lines": [[(title, True)]]})
        t, s = FEATURE[lang]
        frames.append({"lang": lang, "pill": "", "sub": s, "lines": [[(t, True)]]})
    return frames


def as_brand():
    """No brand block: this set's header art is not made by the compositor."""
    return {"brand": {}}
