import importlib.util, pathlib, plistlib, struct, tempfile, unittest, zipfile
spec=importlib.util.spec_from_file_location('scanner',pathlib.Path(__file__).resolve().parents[1]/'Scripts/inspect_ipa.py'); scanner=importlib.util.module_from_spec(spec); spec.loader.exec_module(scanner)
class IntakeTests(unittest.TestCase):
    def test_valid(self):
        with tempfile.TemporaryDirectory() as d:
            p=pathlib.Path(d)/'sample.ipa'
            with zipfile.ZipFile(p,'w') as z:
                z.writestr('Payload/Sample.app/Info.plist',plistlib.dumps({'CFBundleIdentifier':'test.sample','CFBundleExecutable':'Sample'})); z.writestr('Payload/Sample.app/Sample',struct.pack('<8I',0xfeedfacf,0x100000c,0,2,1,24,0,0)+struct.pack('<6I',0x2c,24,0,0,1,0))
            r=scanner.inspect(p); self.assertEqual(r['bundle_id'],'test.sample'); self.assertEqual(r['header']['encryption'],'encrypted'); self.assertEqual(r['status'],'REVIEW_REQUIRED')
    def test_traversal(self):
        with tempfile.TemporaryDirectory() as d:
            p=pathlib.Path(d)/'bad.ipa'
            with zipfile.ZipFile(p,'w') as z: z.writestr('../evil','x')
            with self.assertRaises(ValueError): scanner.inspect(p)
