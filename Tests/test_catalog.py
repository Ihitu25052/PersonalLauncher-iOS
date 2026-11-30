import json, pathlib, unittest
ROOT=pathlib.Path(__file__).resolve().parents[1]
class CatalogTests(unittest.TestCase):
    def test_reserved_identifiers_and_blocked_status(self):
        c=json.loads((ROOT/'Launcher/intake.json').read_text()); g=json.loads((ROOT/'Config/guest-identities.json').read_text())
        self.assertEqual(c,g['guests']);self.assertEqual(len(c),3)
        self.assertEqual(len({x['id'] for x in c}),3)
        self.assertTrue(all(x['id']==x['originalBundleID'].lower() and x['status']=='blocked' for x in c))
        for variant in ['A','B']:
            a=json.loads((ROOT/f'Config/registry-{variant}.json').read_text())
            self.assertFalse({x['id'] for x in c}&{x['id'] for x in a})
    def test_matching_hashes(self):
        c=json.loads((ROOT/'Launcher/intake.json').read_text())
        r=[json.loads(p.read_text()) for p in (ROOT/'Intake').glob('*.json') if p.name!='runtime-preflight.json']
        for x in c:
            found=[p for p in r if p['bundle_id']==x['originalBundleID']]
            self.assertEqual(len(found),1);self.assertEqual(found[0]['sha256'],x['sha256']);self.assertIsNone(found[0]['crc_bad_entry'])
if __name__=='__main__':unittest.main()
