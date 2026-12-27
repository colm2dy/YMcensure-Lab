import os
import pathlib
import plistlib
import struct
import subprocess
import sys
import tempfile
import unittest
import warnings
import zipfile
from unittest import mock

import package_ipa
from package_ipa import package, notice_path

class PackageTest(unittest.TestCase):
    MAIN="Payload/Test.app/Info.plist"
    EXT="Payload/Test.app/PlugIns/Widget.appex/Info.plist"
    WATCH="Payload/Test.app/Watch/TestWatch.app/Info.plist"
    OTHER="Payload/Test.app/PlugIns/Unrelated.appex/Info.plist"
    RESOURCE="Payload/Test.app/resource.txt"
    TWEAK="Payload/Test.app/YMcensure.dylib"
    BASE_ID="test.example.music"
    PERSONAL_ID="test.example.personal"

    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.p=pathlib.Path(self.temp.name)
        self.base=self.p/"base.ipa"
        self.dylib=self.p/"YMcensure.dylib"
        # Header fixture only: never an actual executable or media file.
        self.dylib.write_bytes(struct.pack("<4I",0xFEEDFACF,0x0100000C,0,6)+b"synthetic")

    def main_plist(self):
        return {
            "CFBundleIdentifier":self.BASE_ID,
            "UIDesignRequiresCompatibility":True,
            "YMCGlassDiagnostics":True,
            "BGTaskSchedulerPermittedIdentifiers":["test.example.task"],
            "OtherBoolean":True,
            "Nested":{"array":[1,"test.example.music"]},
        }

    def base_fixture(self, main=None, fmt=plistlib.FMT_XML, old_tweak=False):
        if main is None: main=self.main_plist()
        extension={"CFBundleIdentifier":self.BASE_ID+".widget",
                   "UIDesignRequiresCompatibility":True}
        watch={"CFBundleIdentifier":self.BASE_ID+".watch",
               "WKCompanionAppBundleIdentifier":self.BASE_ID}
        other={"CFBundleIdentifier":"test.example.unrelated","marker":"keep"}
        with zipfile.ZipFile(self.base,"w",compression=zipfile.ZIP_DEFLATED) as z:
            z.comment=b"synthetic archive comment"
            z.writestr(self.MAIN,plistlib.dumps(main,fmt=fmt,sort_keys=False))
            z.writestr(self.EXT,plistlib.dumps(extension,fmt=plistlib.FMT_BINARY))
            z.writestr(self.WATCH,plistlib.dumps(watch))
            z.writestr(self.OTHER,plistlib.dumps(other))
            resource=zipfile.ZipInfo(self.RESOURCE,(2024,1,2,3,4,6))
            resource.create_system=3
            resource.external_attr=0o100755<<16
            resource.comment=b"entry comment"
            resource.extra=struct.pack("<HH2s",0xcafe,2,b"zz")
            z.writestr(resource,b"unchanged synthetic resource",compress_type=zipfile.ZIP_DEFLATED)
            z.writestr("Payload/Test.app/empty/","")
            if old_tweak:z.writestr(self.TWEAK,b"old synthetic tweak")

    def verify_packaging(self, output, personal=False):
        with zipfile.ZipFile(self.base) as before, zipfile.ZipFile(output) as after:
            self.assertEqual(set(after.namelist()),set(before.namelist())|{self.TWEAK})
            self.assertEqual(after.comment,before.comment)
            self.assertEqual(after.read(self.TWEAK),self.dylib.read_bytes())
            self.assertIsNone(after.testzip())
            for name in before.namelist():
                if name in {self.MAIN,self.TWEAK}:continue
                if personal and name in {self.EXT,self.WATCH}:continue
                self.assertEqual(after.read(name),before.read(name),name)
                self.assertEqual(package_ipa.inventory(after)[name],package_ipa.inventory(before)[name],name)
            expected=plistlib.loads(before.read(self.MAIN))
            expected["UIDesignRequiresCompatibility"]=False
            expected.pop("YMCGlassDiagnostics",None)
            if personal:
                expected["CFBundleIdentifier"]=self.PERSONAL_ID
                for name in [self.EXT,self.WATCH]:
                    companion=plistlib.loads(before.read(name))
                    companion["CFBundleIdentifier"]=self.PERSONAL_ID+companion["CFBundleIdentifier"][len(self.BASE_ID):]
                    if "WKCompanionAppBundleIdentifier" in companion:
                        companion["WKCompanionAppBundleIdentifier"]=self.PERSONAL_ID
                    self.assertEqual(plistlib.loads(after.read(name)),companion)
            self.assertEqual(plistlib.loads(after.read(self.MAIN)),expected)
            self.assertIs(plistlib.loads(after.read(self.MAIN))["UIDesignRequiresCompatibility"],False)
            self.assertEqual(after.read(self.MAIN).startswith(b"bplist00"),
                             before.read(self.MAIN).startswith(b"bplist00"))
            self.assertEqual(after.read(self.EXT).startswith(b"bplist00"),True)
        self.assertEqual(notice_path(output).read_bytes(),package_ipa.NOTICES.read_bytes())

    def test_public_keeps_all_ids_and_untouched_entries(self):
        self.base_fixture()
        original=self.base.read_bytes()
        output=self.p/"public.ipa"
        package(self.base,self.dylib,output,expected_base_id=self.BASE_ID)
        self.verify_packaging(output)
        self.assertEqual(self.base.read_bytes(),original)

    def test_personal_argument_only_related_ids_and_binary_plist(self):
        self.base_fixture(fmt=plistlib.FMT_BINARY,old_tweak=True)
        original=self.base.read_bytes()
        output=self.p/"personal.ipa"
        package(self.base,self.dylib,output,self.PERSONAL_ID,expected_base_id=self.BASE_ID)
        self.verify_packaging(output,personal=True)
        self.assertEqual(self.base.read_bytes(),original)

    def test_cli_watchkit_reference_matches_packaged_watch_app(self):
        self.base_fixture()
        extension="Payload/Test.app/Watch/TestWatch.app/PlugIns/WatchKit.appex/Info.plist"
        watch_id=self.BASE_ID+".watch"
        ext_info={"CFBundleIdentifier":watch_id+".extension", "NSExtension":{
            "NSExtensionPointIdentifier":"com.apple.watchkit",
            "NSExtensionAttributes":{"WKAppBundleIdentifier":watch_id,"Label":watch_id}}}
        raw=plistlib.dumps(ext_info,fmt=plistlib.FMT_BINARY)
        with zipfile.ZipFile(self.base,"a") as z:z.writestr(extension,raw)
        for mode,args in [("public",[]),("personal",["--bundle-id",self.PERSONAL_ID])]:
            with self.subTest(mode=mode):
                out=self.p/(mode+".ipa")
                subprocess.run([sys.executable,package_ipa.__file__,"--base-ipa",str(self.base),
                                "--dylib",str(self.dylib),"--out",str(out),*args],
                               check=True,capture_output=True)
                with zipfile.ZipFile(out) as z:
                    actual=plistlib.loads(z.read(self.WATCH))["CFBundleIdentifier"]
                    data=z.read(extension)
                    attrs=plistlib.loads(data)["NSExtension"]["NSExtensionAttributes"]
                    self.assertEqual(attrs["WKAppBundleIdentifier"],actual)
                    self.assertEqual(attrs["Label"],watch_id)
                    if mode=="public":self.assertEqual(data,raw)

    def test_already_normalized_main_kept_byte_identical(self):
        main=self.main_plist()
        main.pop("YMCGlassDiagnostics")
        main["UIDesignRequiresCompatibility"]=False
        self.base_fixture(main)
        out=self.p/"normal.ipa"
        package(self.base,self.dylib,out)
        self.verify_packaging(out)
        with zipfile.ZipFile(self.base) as before, zipfile.ZipFile(out) as after:
            self.assertEqual(after.read(self.MAIN),before.read(self.MAIN))

    def test_absent_compatibility_and_false_diagnostic_key(self):
        main=self.main_plist()
        main.pop("UIDesignRequiresCompatibility")
        main["YMCGlassDiagnostics"]=False
        self.base_fixture(main)
        out=self.p/"normal.ipa"
        package(self.base,self.dylib,out)
        self.verify_packaging(out)

    def test_rejects_mismatch_and_invalid_bundle_id(self):
        self.base_fixture()
        out=self.p/"invalid.ipa"
        for kwargs in [{"expected_base_id":"test.example.other"},{"bundle_id":"../unsafe"},{"bundle_id":""}]:
            with self.subTest(kwargs=kwargs):
                with self.assertRaises(ValueError):package(self.base,self.dylib,out,**kwargs)
                self.assertFalse(out.exists())
                self.assertFalse(notice_path(out).exists())

    def test_existing_destinations_never_overwritten(self):
        self.base_fixture()
        out=self.p/"existing.ipa"
        out.write_bytes(b"existing")
        with self.assertRaises(ValueError):package(self.base,self.dylib,out)
        self.assertEqual(out.read_bytes(),b"existing")
        other=self.p/"other.ipa"
        notice_path(other).write_bytes(b"existing companion")
        with self.assertRaises(ValueError):package(self.base,self.dylib,other)
        self.assertFalse(other.exists())
        self.assertEqual(notice_path(other).read_bytes(),b"existing companion")
        original=self.base.read_bytes()
        with self.assertRaises(ValueError):package(self.base,self.dylib,self.base)
        self.assertEqual(self.base.read_bytes(),original)

    def test_unsafe_and_duplicate_entries_rejected(self):
        out=self.p/"unsafe.ipa"
        for name in ["Payload/../unsafe","Payload/./ambiguous",self.MAIN]:
            with self.subTest(entry=name):
                self.base_fixture()
                with warnings.catch_warnings():
                    warnings.simplefilter("ignore",UserWarning)
                    with zipfile.ZipFile(self.base,"a") as z:z.writestr(name,b"synthetic")
                with self.assertRaises(ValueError):package(self.base,self.dylib,out)
                self.assertFalse(out.exists())
                self.assertFalse(notice_path(out).exists())

    def test_missing_notices_fails_before_output(self):
        self.base_fixture()
        out=self.p/"missing.ipa"
        with mock.patch.object(package_ipa,"NOTICES",self.p/"absent.txt"):
            with self.assertRaises(FileNotFoundError):package(self.base,self.dylib,out)
        self.assertFalse(out.exists())
        self.assertFalse(notice_path(out).exists())

    def test_cli_input_parts_and_expected_base_validation(self):
        self.base_fixture(fmt=plistlib.FMT_BINARY)
        data=self.base.read_bytes()
        parts=self.p/"parts";parts.mkdir()
        midpoint=len(data)//2
        (parts/"base.ipa.part-00").write_bytes(data[:midpoint])
        second=parts/"base.ipa.part-01"
        second.write_bytes(data[midpoint:])
        output=self.p/"assembled.ipa"
        args=[sys.executable,str(pathlib.Path(package_ipa.__file__).resolve()),
              "--base-parts-dir",str(parts),"--dylib",str(self.dylib),
              "--out",str(output),"--expect-base-bundle-id",self.BASE_ID]
        subprocess.run(args,check=True,capture_output=True)
        self.verify_packaging(output)
        self.assertEqual(self.base.read_bytes(),data)
        second.rename(parts/"base.ipa.part-02")
        failed=self.p/"incomplete.ipa"
        args[args.index("--out")+1]=str(failed)
        result=subprocess.run(args,capture_output=True)
        self.assertNotEqual(result.returncode,0)
        self.assertFalse(failed.exists())
        self.assertFalse(notice_path(failed).exists())

    def test_links_only_closed_verified_files(self):
        self.base_fixture()
        output=self.p/"atomic.ipa"
        real_link=os.link
        destinations=[]
        def check_link(source,destination,**kwargs):
            self.assertFalse(output.exists())
            self.assertEqual(source.parent.parent,output.parent) # same destination filesystem
            if destination==notice_path(output):
                self.assertEqual(source.read_bytes(),package_ipa.NOTICES.read_bytes())
                self.assertFalse(destination.exists())
            elif destination==output:
                self.assertEqual(notice_path(output).read_bytes(),package_ipa.NOTICES.read_bytes())
                with zipfile.ZipFile(source) as z:
                    self.assertIsNone(z.testzip())
                    self.assertEqual(z.read(self.TWEAK),self.dylib.read_bytes())
            else:self.fail("unexpected publication")
            destinations.append(destination)
            return real_link(source,destination,**kwargs)
        with mock.patch.object(package_ipa.os,"link",side_effect=check_link):
            package(self.base,self.dylib,output)
        self.assertEqual(destinations,[notice_path(output),output])
        self.verify_packaging(output)

    def test_competing_output_is_not_removed_after_notice_publication(self):
        self.base_fixture()
        output=self.p/"race.ipa"
        real_link=os.link
        def compete(source,destination,**kwargs):
            if destination==output:
                destination.write_bytes(b"competing output")
                raise FileExistsError(destination)
            return real_link(source,destination,**kwargs)
        with mock.patch.object(package_ipa.os,"link",side_effect=compete):
            with self.assertRaisesRegex(OSError,"IPA was not published"):package(self.base,self.dylib,output)
        self.assertEqual(output.read_bytes(),b"competing output")
        # A complete sidecar may remain; do not delete any public destination.
        self.assertEqual(notice_path(output).read_bytes(),package_ipa.NOTICES.read_bytes())

    def test_replaced_notice_is_never_unlinked_after_failed_ipa_link(self):
        self.base_fixture()
        output=self.p/"replacement.ipa"
        companion=notice_path(output)
        real_link=os.link
        def compete(source,destination,**kwargs):
            if destination==output:
                other=self.p/"competing-notice.txt"
                other.write_bytes(b"competing notice")
                other.replace(companion)
                raise OSError("simulated link failure")
            return real_link(source,destination,**kwargs)
        with mock.patch.object(package_ipa.os,"link",side_effect=compete):
            with self.assertRaisesRegex(OSError,"IPA was not published"):package(self.base,self.dylib,output)
        self.assertEqual(companion.read_bytes(),b"competing notice")
        self.assertFalse(output.exists())

    def test_competing_notice_prevents_ipa_publication(self):
        self.base_fixture()
        output=self.p/"race-notice.ipa"
        companion=notice_path(output)
        def compete(source,destination,**kwargs):
            self.assertEqual(destination,companion)
            companion.write_bytes(b"competing notice")
            raise FileExistsError(companion)
        with mock.patch.object(package_ipa.os,"link",side_effect=compete):
            with self.assertRaises(FileExistsError):package(self.base,self.dylib,output)
        self.assertEqual(companion.read_bytes(),b"competing notice")
        self.assertFalse(output.exists())

    def test_notice_replaced_immediately_after_link_stops_ipa(self):
        self.base_fixture()
        output=self.p/"before-ipa.ipa"
        companion=notice_path(output)
        real_link=os.link
        def compete(source,destination,**kwargs):
            self.assertEqual(destination,companion) # IPA must not be linked
            real_link(source,destination,**kwargs)
            replacement=self.p/"replacement-notice.txt"
            replacement.write_bytes(b"replacement notice")
            replacement.replace(companion)
        with mock.patch.object(package_ipa.os,"link",side_effect=compete):
            with self.assertRaisesRegex(OSError,"IPA was not published"):package(self.base,self.dylib,output)
        self.assertEqual(companion.read_bytes(),b"replacement notice")
        self.assertFalse(output.exists())

    def test_final_ipa_replaced_after_link_is_not_reported_as_success(self):
        self.base_fixture()
        output=self.p/"after-ipa.ipa"
        real_link=os.link
        def compete(source,destination,**kwargs):
            real_link(source,destination,**kwargs)
            if destination==output:
                replacement=self.p/"replacement-output"
                replacement.write_bytes(b"replacement output")
                replacement.replace(output)
        with mock.patch.object(package_ipa.os,"link",side_effect=compete):
            with self.assertRaisesRegex(OSError,"Published names changed"):package(self.base,self.dylib,output)
        self.assertEqual(output.read_bytes(),b"replacement output")
        self.assertEqual(notice_path(output).read_bytes(),package_ipa.NOTICES.read_bytes())

    def test_bad_staged_copy_never_publishes_any_final_name(self):
        self.base_fixture()
        output=self.p/"corrupt-stage.ipa"
        original_copy=package_ipa.shutil.copyfileobj
        def corrupt(src,dst,*args,**kwargs):
            if isinstance(getattr(dst,"name",None),str) and pathlib.Path(dst.name).name=="publication.ipa":
                self.assertFalse(output.exists())
                self.assertFalse(notice_path(output).exists())
                dst.write(b"truncated")
            else:original_copy(src,dst,*args,**kwargs)
        with mock.patch.object(package_ipa.shutil,"copyfileobj",side_effect=corrupt):
            with self.assertRaisesRegex(ValueError,"Staged output verification failed"):
                package(self.base,self.dylib,output)
        self.assertFalse(output.exists())
        self.assertFalse(notice_path(output).exists())

    def test_modified_entries_have_no_builder_extras_in_either_header(self):
        self.base_fixture(fmt=plistlib.FMT_BINARY,old_tweak=True)
        output=self.p/"metadata.ipa"
        package(self.base,self.dylib,output,self.PERSONAL_ID)
        # Inspect actual ZIP bytes independently in addition to the packer's checks.
        def fields(raw):
            ids=set()
            while raw:
                self.assertGreaterEqual(len(raw),4)
                kind,size=struct.unpack_from("<HH",raw)
                self.assertGreaterEqual(len(raw),4+size)
                ids.add(kind)
                raw=raw[4+size:]
            return ids
        with zipfile.ZipFile(output) as z, output.open("rb") as stream:
            for name in (self.MAIN,self.EXT,self.WATCH,self.TWEAK):
                info=z.getinfo(name)
                stream.seek(info.header_offset)
                header=stream.read(30)
                self.assertEqual(header[:4],b"PK\x03\x04")
                name_len,extra_len=struct.unpack_from("<HH",header,26)
                stream.seek(name_len,1)
                local_extra=stream.read(extra_len)
                for extra in (info.extra,local_extra):
                    ids=fields(extra)
                    self.assertTrue(ids<= {0x0001,0x7075,0x6375},(name,ids))
                    self.assertTrue(ids.isdisjoint({0x5455,0x7875}),name)
                self.assertEqual(info.date_time,(2000,1,1,0,0,0))
                self.assertEqual((info.external_attr>>16)&0o777,0o644)
        self.verify_packaging(output,personal=True)

    def test_detects_tampered_untouched_local_header_even_if_central_metadata_matches(self):
        self.base_fixture()
        output=self.p/"local-header.ipa"
        original_run=package_ipa.subprocess.run
        def alter_local_metadata(args,**kwargs):
            result=original_run(args,**kwargs)
            archive=next(arg for arg in args if str(arg).endswith(".ipa"))
            with zipfile.ZipFile(archive) as z:
                offset=z.getinfo(self.RESOURCE).header_offset
            with open(archive,"r+b") as file:
                file.seek(offset)
                header=file.read(30)
                name_size,extra_size=struct.unpack_from("<HH",header,26)
                self.assertEqual(extra_size,6)
                file.seek(name_size+4,1)
                self.assertEqual(file.read(2),b"zz")
                file.seek(-2,1);file.write(b"yy")
            return result
        with mock.patch.object(package_ipa.subprocess,"run",side_effect=alter_local_metadata):
            with self.assertRaisesRegex(ValueError,"Unexpected archive change"):
                package(self.base,self.dylib,output)
        self.assertFalse(output.exists())
        self.assertFalse(notice_path(output).exists())

    def test_detects_extra_zip_entry_from_packaging(self):
        self.base_fixture()
        out=self.p/"extra.ipa"
        original_run=package_ipa.subprocess.run
        def append_extra(args,**kwargs):
            result=original_run(args,**kwargs)
            with zipfile.ZipFile(next(arg for arg in args if str(arg).endswith(".ipa")),"a") as z:
                z.writestr("unexpected.txt",b"synthetic")
            return result
        with mock.patch.object(package_ipa.subprocess,"run",side_effect=append_extra):
            with self.assertRaisesRegex(ValueError,"inventory"):package(self.base,self.dylib,out)
        self.assertFalse(out.exists())
        self.assertFalse(notice_path(out).exists())

if __name__=="__main__":unittest.main()
