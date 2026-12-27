#!/usr/bin/env python3
"""Package a locally supplied, authorized IPA base with a built tweak.
No downloads. The source IPA is never modified. The result requires normal re-signing.
"""
import argparse
import hashlib
import os
import pathlib
import plistlib
import re
import shutil
import struct
import subprocess
import tempfile
import time
import zipfile

BUNDLE = re.compile(r"^[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+$")
COMPATIBILITY_KEY = "UIDesignRequiresCompatibility"
DIAGNOSTICS_KEY = "YMCGlassDiagnostics"
NOTICES = pathlib.Path(__file__).resolve().parents[2] / "ios-tweak" / "THIRD_PARTY_NOTICES.txt"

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
    canonical = p.as_posix() + ("/" if name.endswith("/") else "")
    return (not p.is_absolute() and ".." not in p.parts and "\\" not in name and
            "\0" not in name and p.as_posix() != "." and canonical == name)

def inventory(archive: zipfile.ZipFile) -> dict:
    entries=archive.infolist()
    if len({x.filename for x in entries})!=len(entries): raise ValueError("Duplicate IPA entries")
    if not all(x.orig_filename == x.filename and safe_name(x.filename) for x in entries):
        raise ValueError("Unsafe IPA entry path")
    # Preserve the payload and attributes of unrelated ZIP entries.
    return {x.filename:(x.CRC,x.file_size,x.compress_size,x.compress_type,x.external_attr,
                        x.internal_attr,x.create_system,x.create_version,x.extract_version,
                        x.flag_bits,x.volume,x.date_time,x.comment,x.extra) for x in entries}

def entry_digest(archive: zipfile.ZipFile, name: str) -> bytes:
    digest=hashlib.sha256()
    with archive.open(name) as stream:
        while chunk:=stream.read(1024*1024): digest.update(chunk)
    return digest.digest()

def file_digest(path: pathlib.Path) -> bytes:
    digest=hashlib.sha256()
    with path.open("rb") as stream:
        while chunk:=stream.read(1024*1024): digest.update(chunk)
    return digest.digest()

def notice_path(output: pathlib.Path) -> pathlib.Path:
    return output.with_name(output.name+".THIRD_PARTY_NOTICES.txt")

def normalize_staged_entry(path: pathlib.Path):
    # Avoid exposing the builder's uid/gid, umask or current build time.
    path.chmod(0o644)
    fixed=time.mktime((2000,1,1,0,0,0,0,0,-1))
    os.utime(path,(fixed,fixed))

def extra_ids(extra: bytes) -> set[int]:
    identifiers=set()
    offset=0
    while offset<len(extra):
        if len(extra)-offset<4: raise ValueError("Malformed ZIP extra field")
        kind,size=struct.unpack_from("<HH",extra,offset)
        offset+=4
        if size>len(extra)-offset: raise ValueError("Malformed ZIP extra field")
        identifiers.add(kind)
        offset+=size
    return identifiers

def read_local_header(stream, info: zipfile.ZipInfo) -> tuple[bytes,bytes,bytes]:
    stream.seek(info.header_offset)
    header=stream.read(30)
    if len(header)!=30 or header[:4]!=b"PK\x03\x04":
        raise ValueError("Invalid local ZIP header")
    name_size,extra_size=struct.unpack_from("<HH",header,26)
    name=stream.read(name_size); extra=stream.read(extra_size)
    if len(name)!=name_size or len(extra)!=extra_size:
        raise ValueError("Truncated local ZIP header")
    return header,name,extra

def local_header_digest(stream, info: zipfile.ZipInfo) -> bytes:
    return hashlib.sha256(b"".join(read_local_header(stream,info))).digest()

def validate_new_entry_metadata(archive_path: pathlib.Path, info: zipfile.ZipInfo):
    # Structural ZIP64 and Unicode path/comment fields are allowed. Unix
    # timestamps, ownership, platform metadata and other extras are not.
    allowed={0x0001,0x7075,0x6375}
    with archive_path.open("rb") as stream:
        extras=extra_ids(info.extra)|extra_ids(read_local_header(stream,info)[2])
    if extras-allowed: raise ValueError("Unexpected extra metadata on packaged entry")
    if info.date_time!=(2000,1,1,0,0,0) or ((info.external_attr>>16)&0o777)!=0o644:
        raise ValueError("Unexpected metadata on packaged entry")

def is_published_link(staged: pathlib.Path, destination: pathlib.Path) -> bool:
    # Observe inode identity without following a replacement symlink. Never
    # use a positive result as permission to delete a public pathname.
    try:
        return os.path.samestat(staged.stat(),destination.lstat())
    except OSError:
        return False

def publish_verified(result: pathlib.Path, output: pathlib.Path, notices: bytes):
    """Stage both complete files in the destination filesystem, then publish
    via exclusive hard links. No fallback to a partly visible final file."""
    companion=notice_path(output)
    output.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".ymc-publish-",dir=output.parent) as work:
        stage=pathlib.Path(work)
        staged_ipa=stage/"publication.ipa"; staged_notice=stage/"notices.txt"
        with staged_ipa.open("xb") as file, result.open("rb") as src:
            shutil.copyfileobj(src,file)
            file.flush()
            os.fsync(file.fileno())
        with staged_notice.open("xb") as file:
            file.write(notices)
            file.flush()
            os.fsync(file.fileno())
        staged_ipa.chmod(0o600); staged_notice.chmod(0o600)
        # Verify the bytes in the actual destination filesystem before either
        # final name becomes visible. link() fails if its destination exists.
        if file_digest(staged_ipa)!=file_digest(result) or staged_notice.read_bytes()!=notices:
            raise ValueError("Staged output verification failed")
        os.link(staged_notice,companion,follow_symlinks=False)
        # Publication of an IPA is last, so this invocation never exposes a
        # partially copied IPA. If it loses a race, a fully written notice may
        # remain; never unlink a public name another process could have replaced.
        try:
            if not is_published_link(staged_notice,companion):
                raise OSError("Notices publication changed")
            os.link(staged_ipa,output,follow_symlinks=False)
        except OSError as error:
            raise OSError("IPA was not published. A complete notices companion may remain; choose fresh output names.") from error
        if not is_published_link(staged_ipa,output) or not is_published_link(staged_notice,companion):
            raise OSError("Published names changed concurrently; inspect both before using either. No names were deleted.")

def package(base: pathlib.Path, dylib: pathlib.Path, output: pathlib.Path, bundle_id: str | None=None,
            expected_base_id: str | None=None):
    companion=notice_path(output)
    if output.exists() or output.resolve()==base.resolve() or companion.exists():
        raise ValueError("Choose a new IPA output and notices path; do not overwrite an existing file")
    if bundle_id is not None and not BUNDLE.fullmatch(bundle_id):
        raise ValueError("Invalid bundle identifier")
    if expected_base_id is not None and not BUNDLE.fullmatch(expected_base_id):
        raise ValueError("Invalid expected base bundle identifier")
    notices=NOTICES.read_bytes()
    if not notices.strip(): raise ValueError("Missing license notices")
    if not arm64_dylib(dylib):
        raise ValueError("Expected an arm64 Mach-O dylib")
    updates={}
    with zipfile.ZipFile(base) as original:
        original_entries=inventory(original)
        roots=[n for n in original_entries if re.fullmatch(r"Payload/[^/]+\.app/Info\.plist",n)]
        if len(roots)!=1: raise ValueError("Expected exactly one app in IPA")
        root=roots[0].removesuffix("/Info.plist")
        main=roots[0]
        main_raw=original.read(main); main_data=plistlib.loads(main_raw)
        old=main_data.get("CFBundleIdentifier") if isinstance(main_data,dict) else None
        if not isinstance(old,str) or not BUNDLE.fullmatch(old): raise ValueError("Invalid original bundle ID")
        if expected_base_id is not None and old!=expected_base_id:
            raise ValueError("Base bundle identifier does not match the expected source")

        # Ordinary build: allow modern system UI only on the app's own main plist.
        # An opt-in diagnostic from a prior local base must not leak into a release.
        changed=main_data.get(COMPATIBILITY_KEY) is not False or DIAGNOSTICS_KEY in main_data
        main_data[COMPATIBILITY_KEY]=False
        main_data.pop(DIAGNOSTICS_KEY,None)
        if bundle_id is not None and bundle_id!=old:
            main_data["CFBundleIdentifier"]=bundle_id
            changed=True
            if main_data.get("WKCompanionAppBundleIdentifier")==old:
                main_data["WKCompanionAppBundleIdentifier"]=bundle_id
        if changed:
            fmt=plistlib.FMT_BINARY if main_raw.startswith(b"bplist00") else plistlib.FMT_XML
            updates[main]=plistlib.dumps(main_data,fmt=fmt,sort_keys=False)

        if bundle_id is not None and bundle_id!=old:
            related={}
            for name in original_entries:
                if name==main or not(name.startswith(root+"/") and (name.endswith(".app/Info.plist") or name.endswith(".appex/Info.plist"))):
                    continue
                raw=original.read(name); data=plistlib.loads(raw); actual=data.get("CFBundleIdentifier")
                if not isinstance(actual,str): continue
                if actual!=old and not actual.startswith(old+"."): continue
                related[name]=(raw,data,actual)
            # Resolve the WatchKit extension's link against app IDs this run actually renames.
            # The extension can precede its watch app in the ZIP directory.
            app_ids={actual:bundle_id+actual[len(old):] for name,(_,_,actual) in related.items()
                     if name.endswith(".app/Info.plist")}
            for name,(raw,data,actual) in related.items():
                data["CFBundleIdentifier"]=bundle_id+actual[len(old):]
                if data.get("WKCompanionAppBundleIdentifier")==old:data["WKCompanionAppBundleIdentifier"]=bundle_id
                ext=data.get("NSExtension")
                if (name.endswith(".appex/Info.plist") and isinstance(ext,dict) and
                    ext.get("NSExtensionPointIdentifier")=="com.apple.watchkit"):
                    attrs=ext.get("NSExtensionAttributes")
                    target=attrs.get("WKAppBundleIdentifier") if isinstance(attrs,dict) else None
                    if isinstance(target,str) and target in app_ids:
                        attrs["WKAppBundleIdentifier"]=app_ids[target]
                fmt=plistlib.FMT_BINARY if raw.startswith(b"bplist00") else plistlib.FMT_XML
                updates[name]=plistlib.dumps(data,fmt=fmt,sort_keys=False)
        dest=root+"/YMcensure.dylib"
        original_comment=original.comment
        expected=set(updates)|{dest}
        with base.open("rb") as headers:
            untouched={name:(entry_digest(original,name),
                             local_header_digest(headers,original.getinfo(name)))
                       for name in original_entries if name not in expected}
    with tempfile.TemporaryDirectory(prefix="ymc-pack-") as work:
        tmp=pathlib.Path(work)
        staged=tmp/"stage";staged.mkdir()
        result=tmp/"result.ipa";shutil.copyfile(base,result)
        for name,value in updates.items():
            f=staged/name;f.parent.mkdir(parents=True,exist_ok=True);f.write_bytes(value)
            normalize_staged_entry(f)
        f=staged/dest;f.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(dylib,f)
        normalize_staged_entry(f)
        env=os.environ.copy()
        env.pop("ZIPOPT",None)
        env.pop("ZIP",None)
        # Exclude Info-ZIP's usual host UID/GID and timestamp extra fields.
        subprocess.run(["zip","-q","-X",str(result),dest,*updates],cwd=staged,env=env,check=True)
        with zipfile.ZipFile(result) as rebuilt:
            after=inventory(rebuilt)
            # Each expected entry is read below; ZipFile also validates its CRC.
            if set(after)!=set(original_entries)|{dest}: raise ValueError("Unexpected ZIP entry inventory")
            if rebuilt.comment!=original_comment: raise ValueError("Unexpected archive comment change")
            with result.open("rb") as headers:
                if not all(after.get(name)==original_entries[name] and
                           entry_digest(rebuilt,name)==digest and
                           local_header_digest(headers,rebuilt.getinfo(name))==header_digest
                           for name,(digest,header_digest) in untouched.items()):
                    raise ValueError("Unexpected archive change")
            if entry_digest(rebuilt,dest)!=file_digest(dylib): raise ValueError("Wrong embedded tweak")
            for name in expected:
                validate_new_entry_metadata(result,rebuilt.getinfo(name))
            for name,data in updates.items():
                if rebuilt.read(name)!=data: raise ValueError("Bundle metadata mismatch")
            final_main=plistlib.loads(rebuilt.read(main))
            if final_main.get(COMPATIBILITY_KEY) is not False or DIAGNOSTICS_KEY in final_main:
                raise ValueError("Unexpected ordinary build UI/diagnostic configuration")
            if final_main.get("CFBundleIdentifier")!=(bundle_id if bundle_id is not None else old):
                raise ValueError("Unexpected main bundle identifier")
        publish_verified(result,output,notices)
    print(f"Built {output.name}; updated {len(updates)} app bundle plists and tweak. "
          f"Original untouched. Distribute with {companion.name}; re-sign normally before installing.")

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    src=parser.add_mutually_exclusive_group(required=True)
    src.add_argument("--base-ipa",type=pathlib.Path)
    src.add_argument("--base-parts-dir",type=pathlib.Path)
    parser.add_argument("--dylib",type=pathlib.Path,required=True)
    parser.add_argument("--out",type=pathlib.Path,required=True)
    parser.add_argument("--bundle-id",help="Optional personal bundle ID; never hardcoded")
    parser.add_argument("--expect-base-bundle-id",help="Validate the supplied base ID before packaging")
    args=parser.parse_args()
    if args.base_ipa:package(args.base_ipa,args.dylib,args.out,args.bundle_id,args.expect_base_bundle_id)
    else:
        parts=sorted(args.base_parts_dir.glob("base.ipa.part-*"))
        if not parts or [p.name for p in parts]!=[f"base.ipa.part-{n:02d}" for n in range(len(parts))]:
            raise ValueError("Missing or nonconsecutive local base parts")
        with tempfile.TemporaryDirectory(prefix="ymc-base-") as temp:
            path=pathlib.Path(temp)/"base.ipa"
            with path.open("wb") as out:
                for part in parts:
                    with part.open("rb") as stream:shutil.copyfileobj(stream,out)
            package(path,args.dylib,args.out,args.bundle_id,args.expect_base_bundle_id)

if __name__=="__main__":main()
