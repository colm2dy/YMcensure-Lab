#!/usr/bin/env python3
"""Reject blank/stale/wrong-mode simulator images, without external packages."""
import argparse, binascii, hashlib, json, os, pathlib, re, struct, subprocess, time, zlib

def decode_png(path):
    data=pathlib.Path(path).read_bytes()
    if data[:8]!=b'\x89PNG\r\n\x1a\n': raise ValueError("not PNG")
    pos=8; ihdr=None; parts=[]; ended=False
    while pos<len(data):
        if pos+12>len(data): raise ValueError("truncated chunk")
        n=struct.unpack_from(">I",data,pos)[0]
        typ=data[pos+4:pos+8]; chunk=data[pos+8:pos+8+n]
        if pos+12+n>len(data) or binascii.crc32(typ+chunk)&0xffffffff!=struct.unpack_from(">I",data,pos+8+n)[0]:
            raise ValueError("bad PNG chunk")
        pos+=12+n
        if typ==b'IHDR':
            if ihdr or len(chunk)!=13: raise ValueError("invalid IHDR")
            ihdr=struct.unpack(">IIBBBBB",chunk)
        elif typ==b'IDAT': parts.append(chunk)
        elif typ==b'IEND': ended=True; break
    if not ihdr or not ended or pos!=len(data) or not parts: raise ValueError("incomplete PNG")
    w,h,bits,kind,comp,filt,inter=ihdr
    if not (200<=w<=5000 and 300<=h<=7000 and w*h<=20_000_000 and bits==8 and kind in (2,6) and comp==filt==inter==0):
        raise ValueError(f"unexpected PNG format {ihdr}")
    bpp=3 if kind==2 else 4; stride=w*bpp; expected=h*(stride+1)
    dz=zlib.decompressobj(); raw=dz.decompress(b"".join(parts),expected+1)
    if len(raw)!=expected or not dz.eof or dz.unused_data: raise ValueError("bad PNG rows")
    ylo,yhi=int(h*.19),int(h*.73); xlo,xhi=int(w*.12),int(w*.88)
    xs=list(range(xlo,xhi,max(1,(xhi-xlo)//150)))
    ys=set(range(ylo,yhi,max(1,(yhi-ylo)//200)))
    previous=bytearray(stride); samples=[]
    for y in range(h):
        base=y*(stride+1); f=raw[base]; row=bytearray(raw[base+1:base+1+stride])
        if f==1:
            for i in range(bpp,stride):row[i]=(row[i]+row[i-bpp])&255
        elif f==2:
            for i in range(stride):row[i]=(row[i]+previous[i])&255
        elif f==3:
            for i in range(stride):row[i]=(row[i]+(((row[i-bpp] if i>=bpp else 0)+previous[i])>>1))&255
        elif f==4:
            for i in range(stride):
                a=row[i-bpp] if i>=bpp else 0;b=previous[i];c=previous[i-bpp] if i>=bpp else 0
                pa=abs(b-c);pb=abs(a-c);pc=abs(a+b-2*c)
                row[i]=(row[i]+(a if pa<=pb and pa<=pc else b if pb<=pc else c))&255
        elif f!=0: raise ValueError("unknown row filter")
        if y in ys:
            for x in xs:
                i=x*bpp
                if bpp==4 and row[i+3]<245: raise ValueError("transparent screenshot body")
                samples.append(tuple(row[i:i+3]))
        previous=row
    return w,h,samples

def validate(path,mode):
    w,h,samples=decode_png(path)
    lum=sorted((54*r+183*g+19*b)/256 for r,g,b in samples); n=len(samples)
    dark=sum(v<30 for v in lum)/n
    bright=sum(v>120 for v in lum)/n
    high=sum(v>200 for v in lum)/n
    saturated=sum(max(s)-min(s)>65 for s in samples)/n
    contrast=lum[int(.99*(n-1))]-lum[int(.01*(n-1))]
    # Ignore bars and status/header regions. A uniform white/black screenshot
    # cannot pass merely because the PNG is large or has a battery/time glyph.
    if contrast<25 or (dark>.997 or high>.997):
        raise ValueError(f"blank/low-detail center (contrast={contrast:.1f})")
    if mode=="oledLyrics":
        if dark<.40 or bright<.004 or bright>.42 or saturated>.09:
            raise ValueError(f"not OLED lyrics body: dark={dark:.3f} bright={bright:.3f} chroma={saturated:.3f}")
    elif mode=="artwork":
        if saturated<.025 or dark>.18:
            raise ValueError(f"artwork color field not visible: chroma={saturated:.3f} dark={dark:.3f}")
    elif mode not in ("menuTop","menuAppearance"):
        raise ValueError("unknown capture mode")
    fingerprint=hashlib.sha256(bytes(v for pixel in samples for v in pixel)).hexdigest()
    return dict(width=w,height=h,body_sha256=fingerprint,dark=round(dark,4),bright=round(bright,4),saturated=round(saturated,4),contrast=round(contrast,2))

def verify_ready(path,mode,token,pid):
    text=pathlib.Path(path).read_text().strip()
    match=re.fullmatch(r"READY mode=([A-Za-z]+) token=([a-zA-Z0-9-]+) pid=(\d+) frames=(\d+)",text)
    if not match or match.group(1,2,3)!=(mode,token,str(pid)) or int(match[4])<5:
        raise ValueError("wrong or stale foreground/display-frame receipt")
    return text

def capture(args):
    dest=pathlib.Path(args.dest)
    if dest.exists():raise ValueError("refuse existing output")
    manifest=dest.parent/"captures.json"
    index=json.loads(manifest.read_text()) if manifest.exists() else {}
    if args.mode in index:raise ValueError("mode already captured")
    initial=verify_ready(args.ready,args.mode,args.token,args.pid)
    last=None
    for attempt in range(3):
        tmp=dest.parent/f".{dest.name}.{args.token}.{attempt}.tmp.png"
        if tmp.exists():raise ValueError("refuse existing scratch output")
        try:
            subprocess.run(["xcrun","simctl","io",args.udid,"screenshot",str(tmp)],check=True,timeout=18)
            if verify_ready(args.ready,args.mode,args.token,args.pid)!=initial: raise ValueError("receipt changed")
            result=validate(tmp,args.mode)
            if result["body_sha256"] in {x["body_sha256"] for x in index.values()}:
                raise ValueError("duplicate screenshot body (stale or wrong state)")
            if dest.exists():raise ValueError("output appeared concurrently")
            os.link(tmp,dest)  # publish the newly validated file without overwrite
            result.update(token=args.token,pid=args.pid,png_sha256=hashlib.sha256(dest.read_bytes()).hexdigest())
            index[args.mode]=result
            manifest.write_text(json.dumps(index,indent=2)+"\n")
            print("PASS fresh screenshot",args.mode,json.dumps(result));return
        except (ValueError,subprocess.SubprocessError,OSError) as e:
            last=e;print(f"capture retry {attempt+1}: {e}",flush=True)
            time.sleep(.35)
        finally:
            if tmp.exists():tmp.unlink()
    raise SystemExit(f"Screenshot rejected: {last}")

def main():
    p=argparse.ArgumentParser();sub=p.add_subparsers(dest="command",required=True)
    v=sub.add_parser("validate");v.add_argument("mode");v.add_argument("path")
    c=sub.add_parser("capture")
    for k in ("udid","mode","token","pid","ready","dest"):c.add_argument(k)
    a=p.parse_args()
    if a.command=="validate":print(json.dumps(validate(a.path,a.mode)))
    else:capture(a)
if __name__=="__main__":main()
