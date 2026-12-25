import pathlib, plistlib, struct, tempfile, unittest, zipfile
from package_ipa import package

class PackageTest(unittest.TestCase):
    def test_default_and_personal(self):
        with tempfile.TemporaryDirectory() as directory:
            p=pathlib.Path(directory)
            base=p/"base.ipa";dylib=p/"YMcensure.dylib"
            main="Payload/Test.app/Info.plist"
            extension="Payload/Test.app/PlugIns/Widget.appex/Info.plist"
            watch="Payload/Test.app/Watch/TestWatch.app/Info.plist"
            with zipfile.ZipFile(base,"w") as z:
                z.writestr(main,plistlib.dumps({"CFBundleIdentifier":"test.example.music","BGTaskSchedulerPermittedIdentifiers":["test.example.task"]}))
                z.writestr(extension,plistlib.dumps({"CFBundleIdentifier":"test.example.music.widget"}))
                z.writestr(watch,plistlib.dumps({"CFBundleIdentifier":"test.example.music.watch","WKCompanionAppBundleIdentifier":"test.example.music"}))
                z.writestr("Payload/Test.app/resource.txt","unchanged synthetic resource")
            # Header fixture only: no playable media and no actual executable.
            dylib.write_bytes(struct.pack("<4I",0xFEEDFACF,0x0100000C,0,6)+b"synthetic")
            original=base.read_bytes()
            default=p/"default.ipa"; personal=p/"personal.ipa"
            package(base,dylib,default)
            package(base,dylib,personal,"test.example.personal")
            self.assertEqual(base.read_bytes(),original)
            with zipfile.ZipFile(default) as z:
                self.assertEqual(plistlib.loads(z.read(main))["CFBundleIdentifier"],"test.example.music")
            with zipfile.ZipFile(personal) as z:
                self.assertEqual(plistlib.loads(z.read(main))["CFBundleIdentifier"],"test.example.personal")
                self.assertEqual(plistlib.loads(z.read(main))["BGTaskSchedulerPermittedIdentifiers"],["test.example.task"])
                self.assertEqual(plistlib.loads(z.read(extension))["CFBundleIdentifier"],"test.example.personal.widget")
                self.assertEqual(plistlib.loads(z.read(watch))["WKCompanionAppBundleIdentifier"],"test.example.personal")
                self.assertEqual(z.read("Payload/Test.app/resource.txt"),b"unchanged synthetic resource")
            with self.assertRaises(ValueError):package(base,dylib,personal)
            with self.assertRaises(ValueError):package(base,dylib,p/"bad.ipa","../unsafe")
if __name__=="__main__":unittest.main()
