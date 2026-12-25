#!/usr/bin/env python3
"""Package a locally supplied, authorized IPA base with a built tweak.
No downloads. The source IPA is never modified. The result requires normal re-signing.
"""
import argparse
import hashlib
import pathlib
import plistlib
import re
import shutil
import struct
import subprocess
import tempfile
import zipfile

BUNDLE = re.compile(r"^[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+$")

def arm64_dylib(path: pathlib.Path) -> bool:
    # Thin Mach-O 64bit little endian, arm64, MH_DYLIB.
    with path.open("rb") as f:
        header = f.read(16)
    if len(header) != 16:
        return False
    magic, cpu, subtype, kind = struct.unpack("<4I",header)
    return magic == 0xFEEDFACF and cpu == 0x0100000C and kind == 6

def safe_name(name: str) -> bool:
    p=pathlib.PurePosixPath(name)
    return not p.is_absolute() and ".." not in p.parts and "\\" not in name and "\0" not in name

def inventory(archive: zipfile.ZipFile) -> dict:
    entries=archive.infolist()
    if len({x.filename for x in entries})!=len(entries): raise ValueError("Duplicate IPA entries")
    if not all(safe_name(x.filename) for x in entries): raise ValueError("Unsafe IPA entry path")
    return {x.filename:(x.CRC,x.file_size) for x in entries}

def package(base: pathlib.Path, dylib: pathlib.Path, output: pathlib.Path, bundle_id: str | None=None):
    if output.exists() or output.resolve()==base.resolve():
        raise ValueError("Choose a new output file, not the original IPA")
    if bundle_id and not BUNDLE.fullmatch(bundle_id):
        raise ValueError("Invalid bundle identifier")
    if not arm64_dylib(dylib):
        raise ValueError("Expected an arm64 Mach-O dylib")
    updates={}
    with zipfile.ZipFile(base) as original:
        original_entries=inventory(original)
        roots=[n for n in original_entries if re.fullmatch(r"Payload/[^/]+\.app/Info\.plist",n)]
        if len(roots)!=1: raise ValueError("Expected exactly one app in IPA")
        root=roots[0].removesuffix("/Info.plist")
        old=plistlib.loads(original.read(roots[0]))["CFBundleIdentifier"]
        if not isinstance(old,str) or not BUNDLE.fullmatch(old): raise ValueError("Invalid original bundle ID")
        if bundle_id and bundle_id!=old:
            for name in original_entries:
                if not(name.startswith(root+"/") and (name.endswith(".app/Info.plist") or name.endswith(".appex/Info.plist"))):
                    continue
                raw=original.read(name); data=plistlib.loads(raw); actual=data.get("CFBundleIdentifier")
                if not isinstance(actual,str): continue
                if actual!=old and not actual.startswith(old+"."): continue
                data["CFBundleIdentifier"]=bundle_id+actual[len(old):]
                if data.get("WKCompanionAppBundleIdentifier")==old:data["WKCompanionAppBundleIdentifier"]=bundle_id
                fmt=plistlib.FMT_BINARY if raw.startswith(b"bplist00") else plistlib.FMT_XML
                updates[name]=plistlib.dumps(data,fmt=fmt,sort_keys=False)
        dest=root+"/YMcensure.dylib"
    with tempfile.TemporaryDirectory(prefix="ymc-pack-") as work:
        tmp=pathlib.Path(work)
        staged=tmp/"stage";staged.mkdir()
        result=tmp/"result.ipa";shutil.copyfile(base,result)
        for name,value in updates.items():
            f=staged/name;f.parent.mkdir(parents=True,exist_ok=True);f.write_bytes(value)
        f=staged/dest;f.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(dylib,f)
        subprocess.run(["zip","-q",str(result),dest,*updates],cwd=staged,check=True)
        with zipfile.ZipFile(result) as rebuilt:
            after=inventory(rebuilt)
            if rebuilt.testzip() is not None: raise ValueError("Invalid archive CRC")
            expected=set(updates)|{dest}
            if not all(after.get(name)==info for name,info in original_entries.items() if name not in expected): raise ValueError("Unexpected archive change")
            if not set(after)-set(original_entries)<=expected: raise ValueError("Unexpected new entries")
            if hashlib.sha256(rebuilt.read(dest)).digest()!=hashlib.sha256(dylib.read_bytes()).digest(): raise ValueError("Wrong embedded tweak")
            for name,data in updates.items():
                if rebuilt.read(name)!=data: raise ValueError("Bundle metadata mismatch")
        output.parent.mkdir(parents=True,exist_ok=True)
        # Exclusive destination; never overwrite another build.
        created=False
        try:
            with output.open("xb") as file, result.open("rb") as src:
                created=True
                shutil.copyfileobj(src,file)
        except Exception:
            if created: output.unlink(missing_ok=True)
            raise
    print(f"Built {output.name}; changed {len(updates)} bundle plists and tweak; original untouched. Re-sign before installing.")

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    src=parser.add_mutually_exclusive_group(required=True)
    src.add_argument("--base-ipa",type=pathlib.Path)
    src.add_argument("--base-parts-dir",type=pathlib.Path)
    parser.add_argument("--dylib",type=pathlib.Path,required=True)
    parser.add_argument("--out",type=pathlib.Path,required=True)
    parser.add_argument("--bundle-id",help="Optional personal bundle ID; no default modification")
    args=parser.parse_args()
    if args.base_ipa:package(args.base_ipa,args.dylib,args.out,args.bundle_id)
    else:
        parts=sorted(args.base_parts_dir.glob("base.ipa.part-*"))
        if not parts or [p.name for p in parts]!=[f"base.ipa.part-{n:02d}" for n in range(len(parts))]:
            raise ValueError("Missing or nonconsecutive local base parts")
        with tempfile.TemporaryDirectory(prefix="ymc-base-") as temp:
            path=pathlib.Path(temp)/"base.ipa"
            with path.open("wb") as out:
                for part in parts:
                    with part.open("rb") as stream:shutil.copyfileobj(stream,out)
            package(path,args.dylib,args.out,args.bundle_id)

if __name__=="__main__":main()
