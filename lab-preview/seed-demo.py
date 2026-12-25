"""Synthetic demo metadata and silent test WAVs; never downloads music."""
from pathlib import Path
import math, json, struct, zlib, wave, uuid, sys
root=Path(sys.argv[1])/'Library'/'Application Support'/'YMCLocalAudio'
root.mkdir(parents=True,exist_ok=True)
def uid(i):
    return str(uuid.UUID(int=i)).upper()
def chunk(t,b):
    return struct.pack('>I',len(b))+t+b+struct.pack('>I',zlib.crc32(t+b)&0xffffffff)
def cover(path,n):
    size=420
    rows=[]
    colors=[(210,85,155),(80,192,218),(242,160,63),(135,105,229),(92,204,153)]
    r,g,b=colors[n]
    for y in range(size):
        row=bytearray([0])
        for x in range(size):
            nx=(x-size*.47)/size;ny=(y-size*.47)/size
            rad=math.hypot(nx*1.1,ny*0.9)
            halo=math.exp(-((rad-.285-0.045*math.sin(5*math.atan2(ny,nx)))**2)/.0025)
            soft=math.exp(-((nx+.12)**2+(ny-.05)**2)/.085)
            grain=0.5+0.5*math.sin(x*.021+y*.033)
            a=.03+.72*halo+.25*soft
            row.extend(max(0,min(255,int(c*a+grain*5))) for c in (r,g,b))
        rows.append(row)
    path.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',size,size,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(b''.join(rows)))+chunk(b'IEND',b''))
tracks=[]
for i,(title,artist,duration) in enumerate([('Afterglow','Lab Demo',212),('Blue Hour','Lab Demo',188),('Solar Echo','Lab Demo',240),('Crystal Rain','Lab Demo',179),('Orbit','Lab Demo',201)]):
    ident=uid(i+1);name=ident+'.wav'
    with wave.open(str(root/name),'wb') as out:
        out.setparams((1,2,8000,0,'NONE','not compressed'))
        for _ in range(duration):out.writeframesraw(b'\0'*16000)
    cover(root/(ident+'.cover'),i)
    tracks.append({'id':ident,'file':name,'title':title,'artist':artist,'duration':duration})
(root/'library.json').write_text(json.dumps({'version':1,'tracks':tracks}))
(root/'lab-state.json').write_text(json.dumps({'version':1,'playlists':[{'id':uid(101),'name':'Night Drive','tracks':[uid(1),uid(2),uid(4)]},{'id':uid(102),'name':'Focus','tracks':[uid(3),uid(5)]}],
'favorites':[uid(1),uid(4)],'lyrics':{uid(1):'[00:00.00] Демо LRC: первая строка\n[01:10.00] Демо: активная строка\n[01:20.00] Следующая строка'},'appearance':{'background':0,'cover':0,'alignment':0,'accent':1,'crossfade':3},
'presets':[{'id':uid(103),'name':'Aurora','look':{'background':1,'cover':0,'alignment':0,'accent':1}}],'stats':{uid(1):{'seconds':1634,'plays':8,'last':1},uid(2):{'seconds':890,'plays':5,'last':1},uid(4):{'seconds':480,'plays':3,'last':1}}}))
