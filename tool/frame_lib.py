from PIL import Image, ImageDraw, ImageFont, ImageFilter
import textwrap

def lerp(a,b,t): return tuple(int(a[i]+(b[i]-a[i])*t) for i in range(3))

def gradient(W,H,c1,c2,diag=True):
    base=Image.new('RGB',(W,H),c1); px=base.load()
    # fast diagonal gradient
    g=Image.linear_gradient('L').resize((W,H))
    top=Image.new('RGB',(W,H),c2)
    return Image.composite(top,base,g)

def rounded(im,r):
    m=Image.new('L',im.size,0); ImageDraw.Draw(m).rounded_rectangle([0,0,im.size[0]-1,im.size[1]-1],r,fill=255)
    out=im.convert('RGBA'); out.putalpha(m); return out

def wrap_text(d,text,font,maxw,rtl=False,lang=None):
    words=text.split(' '); lines=[]; cur=''
    for w in words:
        t=(cur+' '+w).strip()
        if d.textlength(t,font=font,direction='rtl' if rtl else None,language=lang)<=maxw: cur=t
        else:
            if cur: lines.append(cur)
            cur=w
    if cur: lines.append(cur)
    return lines

def frame(raw_path,title,sub,out,pal,font_path,sub_font_path=None,rtl=False,lang=None,W=1080,H=1920,crop_top=0,phone_w=860,align=None):
    bg=gradient(W,H,pal['bg1'],pal['bg2'])
    d=ImageDraw.Draw(bg,'RGBA')
    # decorative shapes
    d.ellipse([W-420,-260,W+260,420],fill=pal['accent']+(46,))
    d.ellipse([-300,H-700,380,H-20],fill=(255,255,255,18))
    tf=ImageFont.truetype(font_path,76); sf=ImageFont.truetype(sub_font_path or font_path,38)
    m=70; maxw=W-2*m
    lines=wrap_text(d,title,tf,maxw,rtl,lang)
    y=110
    for ln in lines:
        w=d.textlength(ln,font=tf,direction='rtl' if rtl else None,language=lang)
        x=(W-m-w) if rtl else m
        d.text((x,y),ln,font=tf,fill=pal['fg'],direction='rtl' if rtl else None,language=lang)
        y+=96
    if sub:
        y+=10
        for ln in wrap_text(d,sub,sf,maxw,rtl,lang):
            w=d.textlength(ln,font=sf,direction='rtl' if rtl else None,language=lang)
            x=(W-m-w) if rtl else m
            d.text((x,y),ln,font=sf,fill=pal['fg2'],direction='rtl' if rtl else None,language=lang); y+=52
    # accent bar
    bx=(W-m-120) if rtl else m
    d.rounded_rectangle([bx,y+18,bx+120,y+26],4,fill=pal['accent'])
    top=y+70
    raw=Image.open(raw_path).convert('RGB')
    if crop_top: raw=raw.crop((0,crop_top,raw.width,raw.height))
    sw=phone_w; sh=int(raw.height*sw/raw.width)
    ph=raw.resize((sw,sh),Image.LANCZOS)
    avail=H-top+60   # phone bleeds off the bottom
    ph=ph.crop((0,0,sw,min(sh,avail)))
    pad=14
    body=Image.new('RGBA',(sw+2*pad,ph.height+pad),(20,20,24,255))
    body=rounded(body,70)
    ph_r=rounded(ph.convert('RGB'),58)
    body.alpha_composite(ph_r,(pad,pad))
    sh_=Image.new('RGBA',(body.width+80,body.height+80),(0,0,0,0))
    ImageDraw.Draw(sh_).rounded_rectangle([40,50,40+body.width,50+body.height],70,fill=(0,0,0,120))
    sh_=sh_.filter(ImageFilter.GaussianBlur(24))
    px=(W-body.width)//2
    canvas=bg.convert('RGBA')
    canvas.alpha_composite(sh_,(px-40,top-40))
    canvas.alpha_composite(body,(px,top))
    canvas.convert('RGB').save(out,optimize=True)

def feature(icon_path,title,tagline,shots,out,pal,font_path,sub_font_path=None,rtl=False,lang=None,W=1024,H=500):
    bg=gradient(W,H,pal['bg1'],pal['bg2']).convert('RGBA')
    d=ImageDraw.Draw(bg,'RGBA')
    cx=-200 if rtl else W-340
    d.ellipse([cx,-200,cx+540,340],fill=pal['accent']+(46,))
    tf=ImageFont.truetype(font_path,52 if rtl else 58); sf=ImageFont.truetype(sub_font_path or font_path,28)
    # phones on the side opposite text
    px0 = 30 if rtl else W-420
    for k,sp in enumerate(shots[:2]):
        raw=Image.open(sp).convert('RGB')
        w=300; h=int(raw.height*w/raw.width); ph=raw.resize((w,h),Image.LANCZOS).crop((0,0,w,360+k*0))
        body=rounded(Image.new('RGBA',(w+16,ph.height+16),(20,20,24,255)),34)
        body.alpha_composite(rounded(ph,28),(8,8))
        bg.alpha_composite(body,(px0+k*180,H-body.height+ (80 if k==0 else 130)-80+ (40 if k else 0)))
    ic=Image.open(icon_path).convert('RGBA').resize((120,120),Image.LANCZOS); ic=rounded(ic.convert('RGB'),28)
    textw=W-560; m=48
    ix=(W-m-120) if rtl else m
    bg.alpha_composite(ic,(ix,56))
    y=200
    for ln in wrap_text(d,title,tf,textw,rtl,lang):
        w=d.textlength(ln,font=tf,direction='rtl' if rtl else None,language=lang); x=(W-m-w) if rtl else m
        d.text((x,y),ln,font=tf,fill=pal['fg'],direction='rtl' if rtl else None,language=lang); y+=74
    y+=6
    for ln in wrap_text(d,tagline,sf,textw,rtl,lang):
        w=d.textlength(ln,font=sf,direction='rtl' if rtl else None,language=lang); x=(W-m-w) if rtl else m
        d.text((x,y),ln,font=sf,fill=pal['fg2'],direction='rtl' if rtl else None,language=lang); y+=40
    bg.convert('RGB').save(out,optimize=True)
