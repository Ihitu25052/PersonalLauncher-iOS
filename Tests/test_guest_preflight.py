import json, pathlib, struct, sys, tempfile, unittest
ROOT=pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'Scripts'))
from guest_preflight import commands, audit

def fixture(entry=0x100, kind=2):
    seg=struct.pack('<II16sQQQQIIII',0x19,72,b'__TEXT',0x100000000,0x4000,0,0x4000,5,5,0,0)
    main=struct.pack('<IIQQ',0x80000028,24,entry,0)
    cmds=seg+main
    return struct.pack('<8I',0xfeedfacf,0x100000c,0,kind,2,len(cmds),0,0)+cmds

class GuestPreflightTests(unittest.TestCase):
    def test_real_entry_contract(self):
        x=commands(fixture(),0x4000)
        self.assertEqual(x['filetype'],2);self.assertEqual(x['entry_offsets'],[0x100]);self.assertTrue(x['entry_in_executable_segment'])
    def test_bad_entry(self): self.assertFalse(commands(fixture(entry=0x4000),0x4000)['entry_in_executable_segment'])
    def test_truncated_commands(self):
        with self.assertRaises(ValueError): commands(fixture()[:-1],0x4000)
    def test_segment_outside_file(self):
        with self.assertRaises(ValueError): commands(fixture(),0x100)
    def test_fat_needs_review(self): self.assertTrue(commands(b'\xca\xfe\xba\xbe',4)['review_required'])
    def test_actual_evidence_matches_registry(self):
        report=json.loads((ROOT/'Research/v04_full_preflight.json').read_text());registry=json.loads((ROOT/'Config/guest-identities.json').read_text())
        self.assertEqual(report['static_intake'],'PASS');self.assertEqual(report['runtime'],'BLOCKED')
        self.assertEqual({g['id']:g['sha256'] for g in report['guests']},{g['id']:g['sha256'] for g in registry['guests']})
        for g in report['guests']:
            self.assertEqual(g['main_type'],2);self.assertTrue(g['main_entry_valid']);self.assertEqual(g['execution'],'BLOCKED')
if __name__=='__main__': unittest.main()
