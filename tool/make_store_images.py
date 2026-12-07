import sys,os; sys.path.insert(0,'/tmp/frames')
from lib import *
R='/tmp/work/yds'
pal=dict(bg1=(0,45,54),bg2=(0,130,148),accent=(255,200,87),fg=(255,255,255),fg2=(212,240,244))
B=f'{R}/assets/fonts/almarai/Almarai-ExtraBold.ttf'; Rg=f'{R}/assets/fonts/almarai/Almarai-Regular.ttf'
LB='/tmp/fonts/Roboto-Bold.ttf'; LR='/tmp/fonts/Roboto-Regular.ttf'
files=['01_home','02_quiz','11_daily','04_exam','06_practice','05_stats','07_dark_quiz','08_dark_home']
caps={
'tr-TR':[('YDS ve YÖKDİL\'e hazırlan','Bugünkü hedefin tek ekranda'),('Cevabı gör, nedenini öğren','Her soruda açıklama'),('Günün sorusu','Her gün bir adım'),('Süreli deneme sınavı','Gerçek sınav gibi çalış'),('Kelime ve dil bilgisi','Hızlı, zor ve seviye testleri'),('İlerlemeni takip et','Konuya göre doğruluk oranın'),('Koyu tema','Gece çalışmak için rahat'),('Gün boyu hazır','Açık ve koyu temada net ekran')],
'en-US':[('Get ready for YDS and YÖKDİL','Today\'s goal on one screen'),('See the answer, learn why','An explanation on every question'),('Question of the day','One step every day'),('Timed mock exams','Practice like the real test'),('Vocabulary and grammar','Quick, hard and level tests'),('Track your progress','Accuracy by topic'),('Dark theme','Comfortable for night study'),('Ready all day','Clear in light and dark')],
'ar':[('استعد لـ YDS وYÖKDİL','هدفك اليوم في شاشة واحدة'),('اعرف الإجابة وافهم السبب','شرح لكل سؤال'),('سؤال اليوم','خطوة كل يوم'),('اختبارات تجريبية مؤقتة','تدرب كأنه الامتحان الحقيقي'),('مفردات وقواعد','اختبارات سريعة وصعبة وبحسب المستوى'),('تابع تقدمك','نسبة الصواب لكل موضوع'),('الوضع الداكن','مريح للدراسة ليلاً'),('جاهز طوال اليوم','واضح في الفاتح والداكن')]}
ft={'tr-TR':('YDS & YÖKDİL','Kelime ve dil bilgisi, açıklamalı sorular'),'en-US':('YDS & YÖKDİL','Vocabulary and grammar with explanations'),'ar':('YDS وYÖKDİL','مفردات وقواعد مع الشرح')}
for loc,raw in (('tr-TR','tr'),('en-US','en'),('ar','ar')):
    rtl=loc=='ar'; od=f'{R}/fastlane/metadata/android/{loc}/images'
    import shutil
    if os.path.isdir(od+'/phoneScreenshots'):
        for f in os.listdir(od+'/phoneScreenshots'):
            if not f[:2].isdigit() or '_' in f: os.remove(od+'/phoneScreenshots/'+f)
    os.makedirs(od+'/phoneScreenshots',exist_ok=True)
    S=f'{R}/test/screenshots/{raw}'
    for i,(f,(t,s)) in enumerate(zip(files,caps[loc]),1):
        frame(f'{S}/{f}.png',t,s,f'{od}/phoneScreenshots/{i:02d}.png',pal,B if rtl else LB,Rg if rtl else LR,rtl=rtl,lang='ar' if rtl else None,crop_top=0)
    feature(f'{R}/assets/icon/icon.png',ft[loc][0],ft[loc][1],[f'{S}/01_home.png',f'{S}/02_quiz.png'],f'{od}/featureGraphic.png',pal,B if rtl else LB,Rg if rtl else LR,rtl=rtl,lang='ar' if rtl else None)
