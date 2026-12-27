"""Layout-only visual preflight from native C metrics/actual fixture art; NOT UIKit or an iPhone screenshot."""
import subprocess,tempfile,json,os
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont,ImageFilter,ImageOps
import numpy as np
ROOT=Path(__file__).resolve().parents[1]
W,H,TOP,BOT=402,874,62,34
LIFT=12
S=3
with tempfile.TemporaryDirectory() as td:
    probe=Path(td)/'metrics'
    subprocess.run(['cc','-O2',str(ROOT/'Preview/metrics.c'),'-lm','-o',str(probe)],check=True)
    m=json.loads(subprocess.check_output([str(probe),str(W),str(H-TOP-BOT+LIFT)]))
    materials={(a['style'],a['selected']):a for a in json.loads(subprocess.check_output([str(probe),'materials']))}
    favoriteMaterials={(a['style'],a['selected']):a for a in json.loads(subprocess.check_output([str(probe),'favoriteMaterials']))}
    glyphprobe=Path(td)/'glyphs'
    subprocess.run(['cc','-O2',str(ROOT/'Preview/glyph-probe.c'),'-o',str(glyphprobe)],check=True)
    glyphs=json.loads(subprocess.check_output([str(glyphprobe)]))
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
    f='Inter_700Bold.ttf' if weight=='Bold' else 'Inter_400Regular.ttf'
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
    d.text(pt(x,y),text,font=font(size,weight),anchor=anchor,fill=(255,255,255,alpha),stroke_width=round(S*({'Regular':0,'Medium':.16,'SemiBold':.37,'Bold':0}[weight])),stroke_fill=(255,255,255,alpha))
def glyph_size(name):
    if name in ('back','forward'):return m['transportGlyph']
    if name in ('pause','play'):return m['playGlyph']
    if name=='more':return 20
    if name in ('queue','favorite','favoriteOn','output'):return 23
    return m['actionGlyph']
def icon(d,x,y,name,alpha=240,size=None):
    if name=='ymc':
        txt(d,x,y,'YMC',14,'SemiBold',alpha,anchor='mm');return
    g=glyphs[name];size=glyph_size(name) if size is None else size
    scale=size/24;c=(255,255,255,alpha)
    def trans(q):
        u,v=q
        if g['mirrored']:u=24-u
        return pt(x+(u-12)*scale,y+(v-12)*scale)
    for shape in g['shapes']:
        subpaths=[];path=[];position=None
        for verb,x1,y1,x2,y2,x3,y3 in shape['commands']:
            if verb==0:
                if path:subpaths.append(path)
                path=[(x1,y1)];position=(x1,y1)
            elif verb==1:
                path.append((x1,y1));position=(x1,y1)
            elif verb==2:
                a,b=position
                for i in range(1,21):
                    t=i/20;u=1-t
                    path.append((u*u*u*a+3*u*u*t*x1+3*u*t*t*x2+t*t*t*x3,u*u*u*b+3*u*u*t*y1+3*u*t*t*y2+t*t*t*y3))
                position=(x3,y3)
            elif verb==3:path.append(path[0]);position=path[0]
        if path:subpaths.append(path)
        for path in subpaths:
            pixels=[trans(p) for p in path]
            if shape['stroke']:
                w=shape['stroke']*scale*S;r=w/2
                d.line(pixels,fill=c,width=max(1,round(w)),joint='curve')
                for a,b in pixels:d.ellipse((round(a-r),round(b-r),round(a+r),round(b+r)),fill=c)
            else:d.polygon(pixels,fill=c)
def rounded_art(canvas,x,y,size,shadow=False):
    if shadow:
        shadowLayer=Image.new('RGBA',canvas.size);sd=ImageDraw.Draw(shadowLayer)
        rr(sd,x,y+8,size,size,m['coverRadius'],(0,0,0,52));shadowLayer=shadowLayer.filter(ImageFilter.GaussianBlur(radius=18*S));canvas.alpha_composite(shadowLayer)
    art=cover.resize((round(size*S),round(size*S)),Image.Resampling.LANCZOS).convert('RGBA');mask=Image.new('L',art.size)
    ImageDraw.Draw(mask).rounded_rectangle((0,0,*art.size),radius=round(m['coverRadius']*S),fill=255);art.putalpha(mask);canvas.alpha_composite(art,dest=pt(x,y))
def wrap_words(text,width,size,weight='Medium'):
    f=font(size,weight);lines=[];current=''
    for word in text.split():
        trial=(current+' '+word).strip()
        if current and f.getlength(trial)>width*S:lines.append(current);current=word
        else:current=trial
    if current:lines.append(current)
    return lines
def glass_approx(canvas,x,y,diameter,black,selected=False,favorite=False):
    # Deliberately approximate only; UIKit native UIGlassEffect renders the real glass.
    style=(favoriteMaterials if favorite else materials)[(int(black),int(selected))];n=round(diameter*S)
    gy,gx=np.mgrid[-1:1:complex(n),-1:1:complex(n)];r=np.sqrt(gx*gx+gy*gy)
    mask=np.clip((1-r)*n/2,0,1)
    alpha=(style['background']+style['tint']*.22+style['tint']*.60*np.clip((-gy+1)/2,0,1))*mask
    rim=np.exp(-((r-.947)/.027)**2)*(.05+.21*np.clip(-gy,0,1))*mask
    alpha=np.clip(alpha+rim,0,1);a=np.zeros((n,n,4),dtype=np.uint8);a[:,:,:3]=255;a[:,:,3]=(alpha*255).astype('uint8')
    canvas.alpha_composite(Image.fromarray(a,'RGBA'),dest=pt(x-diameter/2,y-diameter/2))
def render(mode,optional=True,black=False):
    im=Image.new('RGBA',base.size,(0,0,0,255)) if black else base.copy(); ink=Image.new('RGBA',im.size); d=ImageDraw.Draw(ink)
    cw=m['contentWidth']; left=(W-cw)/2; right=W-left; stageY=TOP-LIFT+m['topHeight']
    rr(d,(W-m['gripWidth'])/2,TOP-LIFT+m['topHeight']/2-m['gripHeight']/2,m['gripWidth'],m['gripHeight'],m['gripHeight']/2,(255,255,255,120))
    lx=left;rx=right;metaY=stageY+cw+m['stageGap'];metaHeight=47
    if mode=='artwork':
        rounded_art(im,left,stageY,cw,True)
        txt(d,lx,metaY+1,'После заката',m['titleSize'],'SemiBold')
        txt(d,lx,metaY+m['titleSize']+8,'YMC Studio • демо',m['artistSize'],'Regular',209)
        if optional:
            glass_approx(ink,rx-66,metaY+metaHeight/2,m['favoriteGlass'],black,True,True)
            icon(d,rx-66,metaY+metaHeight/2,'favoriteOn',247);icon(d,rx-22,metaY+metaHeight/2,'more',247)
    else:
        thumbY=stageY-13;rounded_art(im,left,thumbY,72)
        txt(d,left+85,thumbY+17,'После заката',16,'SemiBold');txt(d,left+85,thumbY+38,'YMC Studio • демо',15,'Regular',209)
        if optional:
            glass_approx(ink,rx-66,thumbY+36,m['favoriteGlass'],black,True,True)
            icon(d,rx-66,thumbY+36,'favoriteOn',247);icon(d,rx-22,thumbY+36,'more',247)
        ly=thumbY+72+9+9;lyrics=Image.new('RGBA',im.size);ld=ImageDraw.Draw(lyrics)
        bottom=metaY+metaHeight
        if mode=='unboundLyrics':
            txt(ld,W/2,(ly+bottom)/2-12,'Экран текста не подключён.',16,'Regular',196,anchor='mm')
            txt(ld,W/2,(ly+bottom)/2+12,'Его предоставляет приложение.',16,'Regular',196,anchor='mm')
        else:
            # This neutral text is the original synthetic host fixture's design.
            # The chrome leaves every intrinsic style, line and scroll behavior to that host.
            for text in ['Гаснет вечер.','Над водой медленно загорается новый свет.','Утро ближе, чем кажется.','Ночь хранит тишину.','По дороге ввысь.','Слышно дыхание ветра.','Мы идём за горизонтом.','Там начинается день.']:
                for seg in wrap_words(text,cw,25,'Medium'):
                    txt(ld,lx,ly,seg,25,'Medium',237);ly+=36
                ly+=17
        crop=lyrics.crop(box(left,thumbY+72+9,cw,bottom-(thumbY+72+9)));ink.alpha_composite(crop,dest=pt(left,thumbY+72+9))
    pY=metaY+metaHeight+m['timingGap'];railY=pY+22-m['rail']/2; railW=rx-lx
    rr(d,lx,railY,railW,m['rail'],m['rail']/2,(255,255,255,66));rr(d,lx,railY,railW*(104/214),m['rail'],m['rail']/2,(255,255,255,190))
    txt(d,lx,pY+44,'1:44',m['timeSize'],'Medium',209);txt(d,rx,pY+44,'−1:50',m['timeSize'],'Medium',209,anchor='rt')
    transY=pY+44+16+m['transportGap']+m['transportHeight']/2
    for i,name in enumerate(['back','pause','forward']):
        X=lx+8+(rx-lx-16)*(i+.5)/3
        glass_approx(ink,X,transY,m['playGlass'] if name=='pause' else m['transportGlass'],black)
        icon(d,X,transY,name)
    actionsY=H-BOT-(max(0,m['bottomPad']-16)+15 if optional else m['bottomPad'])-m['actionHeight']/2
    if optional:
        volumeY=actionsY-m['actionHeight']/2-8-22
        vleft=lx+25;vright=rx-29
        rr(d,vleft,volumeY-3.5,vright-vleft,7,3.5,(255,255,255,62));rr(d,vleft,volumeY-3.5,(vright-vleft)*.28,7,3.5,(255,255,255,176))
        for x,high in [(lx+9,False),(rx-11,True)]:
            polygon(d,[(x-5,volumeY-3),(x-2,volumeY-3),(x+2,volumeY-6),(x+2,volumeY+6),(x-2,volumeY+3),(x-5,volumeY+3)],(255,255,255,170))
            if high:
                for dx in [5,8]:d.arc(box(x-2,volumeY-dx,dx*2,dx*2),-48,48,fill=(255,255,255,170),width=round(S*1.2))
    names=['repeat','lyrics','ymc','shuffle']+(['output'] if optional else [])+['queue']
    for i,name in enumerate(names):
        X=lx+(rx-lx)*(i+.5)/len(names)
        selected=mode!='artwork' and name=='lyrics'
        glass_approx(ink,X,actionsY,m['glass'],black,selected)
        if selected:
            # Render template as dark inside the selected material circle, mirroring UIKit tint.
            layer=Image.new('RGBA',im.size);ld=ImageDraw.Draw(layer);icon(ld,X,actionsY,name,255)
            pixels=np.array(layer);pixels[:,:,:3]=26;ink.alpha_composite(Image.fromarray(pixels),dest=(0,0))
        else:icon(d,X,actionsY,name,192)
    if optional:txt(d,W/2,actionsY+30,'Системный выход',12,'Medium',179,anchor='mt')
    return Image.alpha_composite(im,ink).convert('RGB')
for mode in ('artwork','lyrics','unboundLyrics'):render(mode,True).save(ROOT/'Preview'/f'{mode}-layout-preflight.png')
render('artwork',False).save(ROOT/'Preview'/'core-only-layout-preflight.png')
render('artwork',True,True).save(ROOT/'Preview'/'black-layout-preflight.png')
render('lyrics',True,True).save(ROOT/'Preview'/'black-lyrics-layout-preflight.png')
# Clearly labelled side-by-side reference, never a native UI screenshot.
card=Image.new('RGB',(2*402+72,874+94),(22,22,25));cd=ImageDraw.Draw(card)
label=ImageFont.truetype(str(fontpath/'Inter_400Regular.ttf'),15);header=ImageFont.truetype(str(fontpath/'Inter_700Bold.ttf'),18)
cd.text((18,10),'ПРЕДПРОСМОТР РАСКЛАДКИ · НЕ iOS-СКРИНШОТ',font=header,fill='white')
for i,(mode,title) in enumerate([(False,'По цвету обложки'),(True,'Глубокий чёрный · OLED')]):
    x=18+i*(402+36);cd.text((x,39),title,font=label,fill=(229,229,233));card.paste(render('artwork',True,mode).resize((402,874),Image.Resampling.LANCZOS),(x,66))
card.save(ROOT/'Preview'/'chrome-two-styles-preflight.png')
# Close-up proof of intended circle geometry, not an actual UIKit screenshot.
card=Image.new('RGB',(800,410),(20,20,23));cd=ImageDraw.Draw(card)
cd.text((18,10),'V6 · ПРЕДПРОСМОТР КНОПКИ, НЕ iOS-СКРИНШОТ',font=header,fill='white')
for j,(mode,black,title) in enumerate([('artwork',False,'Обложка · цвет'),('artwork',True,'Обложка · OLED'),('lyrics',False,'Текст · цвет'),('lyrics',True,'Текст · OLED')]):
    xx=18+(j%2)*391; yy=42+(j//2)*180
    image=render(mode,True,black)
    centerY=TOP-LIFT+m['topHeight']+m['contentWidth']+m['stageGap']+47/2 if mode=='artwork' else TOP-LIFT+m['topHeight']-13+36
    centerX=W-(W-m['contentWidth'])/2-66
    crop=image.crop(box(centerX-32,centerY-32,64,64)).resize((128,128),Image.Resampling.LANCZOS)
    cd.text((xx,yy),title,font=label,fill='white');card.paste(crop,(xx,yy+22))
card.save(ROOT/'Preview'/'favorite-circles-preflight.png')
# Rounded glyph detail sheet at 2× logical size; actual path data, typography unchanged.
strip=Image.new('RGBA',(W*S,310*S),(55,45,68,255));sd=ImageDraw.Draw(strip)
for i,name in enumerate(('back','pause','forward','play','repeat','repeatOne','lyrics','shuffle','queue','favorite','favoriteOn','more','output')):
    row=i//5;col=i%5;cx=40+col*80;cy=51+row*101
    icon(sd,cx,cy,name,255,40 if name in ('back','forward','repeat','repeatOne','lyrics','shuffle','queue') else 44)
    txt(sd,cx,cy+35,name,10,'Regular',200,anchor='mm')
strip.convert('RGB').save(ROOT/'Preview'/'rounded-glyphs.png')
