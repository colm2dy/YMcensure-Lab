"""Layout-only visual preflight from native C metrics/actual fixture art; NOT UIKit or an iPhone screenshot."""
import subprocess,tempfile,json,os
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont,ImageFilter,ImageOps
import numpy as np
ROOT=Path(__file__).resolve().parents[1]
W,H,TOP,BOT=402,874,62,34
S=3
with tempfile.TemporaryDirectory() as td:
    probe=Path(td)/'metrics'
    subprocess.run(['cc','-O2',str(ROOT/'Preview/metrics.c'),'-lm','-o',str(probe)],check=True)
    m=json.loads(subprocess.check_output([str(probe),str(W),str(H-TOP-BOT)]))
    cover=Image.open(ROOT/'Fixture/cover.png').convert('RGB')
    n=m['field'];source=cover.resize((n,n),Image.Resampling.BOX).convert('RGBA')
    out=subprocess.check_output([str(probe),'field'],input=source.tobytes())
    field=Image.frombytes('RGBA',(n,n),out).convert('RGB')
base=ImageOps.fit(field,(W*S,H*S),method=Image.Resampling.BICUBIC)
a=np.array(base,dtype=float); y,x=np.mgrid[0:1:complex(H*S),0:1:complex(W*S)]
t=np.clip((x-.2)*.45+y*.73,0,1);alpha=m['wash']+(m['shade']-m['wash'])*t
wash=np.stack([15+10*t,15+8*t,15+28*t],axis=-1)
a=a*(1-alpha[...,None])+wash*alpha[...,None]
base=Image.fromarray(np.uint8(np.clip(a,0,255)),mode='RGB').convert('RGBA')
fontpath=Path('/usr/share/fonts/truetype/artifacts/inter')
def font(size,weight='Regular'):
    f='Inter_400Regular.ttf'
    path=fontpath/f
    if not path.exists():path=Path('/usr/share/fonts/truetype/dejavu')/('DejaVuSans-Bold.ttf' if weight!='Regular' else 'DejaVuSans.ttf')
    return ImageFont.truetype(str(path),round(size*S))
def box(x,y,w,h):return tuple(round(z*S) for z in (x,y,x+w,y+h))
def pt(x,y):return round(x*S),round(y*S)
def ellipse(d,x,y,w,h,fill): d.ellipse(box(x,y,w,h),fill=fill)
def line(d,coords,fill,width=2):d.line([pt(*q) for q in coords],fill=fill,width=round(width*S),joint='curve')
def rr(d,x,y,w,h,r,fill):d.rounded_rectangle(box(x,y,w,h),radius=round(r*S),fill=fill)
def polygon(d,coords,c):d.polygon([pt(*q) for q in coords],fill=c)
def txt(d,x,y,text,size,weight='Regular',alpha=255,anchor='lt'):
    d.text(pt(x,y),text,font=font(size,weight),anchor=anchor,fill=(255,255,255,alpha),stroke_width=round(S*({'Regular':0,'Medium':.16,'SemiBold':.37}[weight])),stroke_fill=(255,255,255,alpha))
def icon(d,x,y,name,alpha=240):
    c=(255,255,255,alpha)
    if name=='pause':
        rr(d,x-13,y-17,10,34,2,c);rr(d,x+3,y-17,10,34,2,c)
    elif name in ['back','forward']:
        sign=1 if name=='forward' else -1
        for ofs in [-9,8]:
            X=x+sign*ofs
            polygon(d,[(X-sign*7,y-10),(X-sign*7,y+10),(X+sign*9,y)],c)
    elif name=='queue':
        for dy in [-5,0,5]:
            ellipse(d,x-8,y+dy-1,2,2,c);line(d,[(x-3,y+dy),(x+8,y+dy)],c,1.65)
    elif name=='lyrics':
        d.rounded_rectangle(box(x-10,y-9,20,16),radius=3*S,outline=c,width=2*S)
        line(d,[(x-3,y+7),(x-3,y+11),(x+3,y+7)],c,1.8)
        txt(d,x,y-1,'“',12,'SemiBold',alpha,anchor='mm')
    elif name=='repeat':
        line(d,[(x-9,y-2),(x-9,y-6),(x-5,y-7),(x+9,y-7)],c,1.8)
        line(d,[(x+6,y-11),(x+10,y-7),(x+6,y-3)],c,1.8)
        line(d,[(x+9,y+2),(x+9,y+6),(x+5,y+7),(x-9,y+7)],c,1.8)
        line(d,[(x-6,y+11),(x-10,y+7),(x-6,y+3)],c,1.8)
    elif name=='shuffle':
        line(d,[(x-10,y-7),(x-7,y-7),(x+4,y+7),(x+10,y+7)],c,1.9)
        line(d,[(x-10,y+7),(x-7,y+7),(x+4,y-7),(x+10,y-7)],c,1.9)
        for dy in [-7,7]:line(d,[(x+6,y+dy-4),(x+10,y+dy),(x+6,y+dy+4)],c,1.8)
    elif name=='ymc':txt(d,x,y,'YMC',14,'SemiBold',alpha,anchor='mm')
def render(mode):
    im=base.copy(); ink=Image.new('RGBA',im.size); d=ImageDraw.Draw(ink)
    cw=m['contentWidth']; left=(W-cw)/2; right=W-left; stageY=TOP+m['topHeight']
    rr(d,(W-m['gripWidth'])/2,TOP+m['topHeight']/2-m['gripHeight']/2,m['gripWidth'],m['gripHeight'],m['gripHeight']/2,(255,255,255,120))
    if mode=='artwork':
        shadow=Image.new('RGBA',im.size);sd=ImageDraw.Draw(shadow);rr(sd,left,stageY+8,cw,cw,m['coverRadius'],(0,0,0,52));shadow=shadow.filter(ImageFilter.GaussianBlur(radius=18*S));im=Image.alpha_composite(im,shadow)
        art=cover.resize((round(cw*S),round(cw*S)),Image.Resampling.LANCZOS).convert('RGBA');mask=Image.new('L',art.size);ImageDraw.Draw(mask).rounded_rectangle((0,0,*art.size),radius=round(m['coverRadius']*S),fill=255);art.putalpha(mask);im.alpha_composite(art,dest=pt(left,stageY))
    else:
        lx,ly=left+8,stageY+12
        lyricLayer=Image.new('RGBA',im.size);ld=ImageDraw.Draw(lyricLayer)
        for text in ['Гаснет окно.','Над водой\nзагорается свет.','Мы идём за\nпоследним лучом.','Утро ближе,\nчем кажется.']:
            # Plain text: no invented current lyric or synchronized animation.
            for seg in text.split('\n'):
                txt(ld,lx,ly,seg,m['lyricSize'],'SemiBold',245);ly+=m['lyricSize']*1.14
            ly+=m['lyricSize']*.48
            if ly>stageY+cw-12:break
        crop=lyricLayer.crop(box(left,stageY,cw,cw));ink.alpha_composite(crop,dest=pt(left,stageY))
    metaY=stageY+cw+m['stageGap'];lx=left+m['metaInset'];rx=right-m['metaInset'];metaHeight=47
    txt(d,lx,metaY+1,'После заката',m['titleSize'],'SemiBold')
    txt(d,lx,metaY+m['titleSize']+8,'YMC Studio • демо',m['artistSize'],'Regular',209)
    ellipse(d,rx-40,metaY+(metaHeight-m['glass'])/2,m['glass'],m['glass'],(255,255,255,30));icon(d,rx-22,metaY+metaHeight/2,'queue')
    pY=metaY+metaHeight+m['timingGap'];railY=pY+22-m['rail']/2; railW=rx-lx
    rr(d,lx,railY,railW,m['rail'],m['rail']/2,(255,255,255,66));rr(d,lx,railY,railW*(68/214),m['rail'],m['rail']/2,(255,255,255,222))
    txt(d,lx,pY+44,'1:08',m['timeSize'],'Medium',209);txt(d,rx,pY+44,'−2:26',m['timeSize'],'Medium',209,anchor='rt')
    transY=pY+44+16+m['transportGap']+m['transportHeight']/2
    for i,name in enumerate(['back','pause','forward']):icon(d,lx+(rx-lx)*(i+.5)/3,transY,name)
    actionsY=max(transY+m['transportHeight']/2+m['actionGap']+m['actionHeight']/2,H-BOT-m['bottomPad']-m['actionHeight']/2)
    for i,name in enumerate(['repeat','lyrics','ymc','shuffle']):
        X=lx+(rx-lx)*(i+.5)/4
        if mode=='lyrics' and name=='lyrics':ellipse(d,X-m['glass']/2,actionsY-m['glass']/2,m['glass'],m['glass'],(255,255,255,30))
        icon(d,X,actionsY,name,255 if mode=='lyrics' and name=='lyrics' else 192)
    return Image.alpha_composite(im,ink).convert('RGB')
for mode in ('artwork','lyrics'):render(mode).save(ROOT/'Preview'/f'{mode}-layout-preflight.png')
