import sys,struct,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sys.path[:0]=[str(ROOT/'Scripts'),str(ROOT/'Research/EntryProbe')]
from executable_layout import layout
from convert_fixture import convert_fixture

def seg(name,vm,vs,fo,fs,mp,ip,sections=()):
    return struct.pack('<II16sQQQQIIII',0x19,72+80*len(sections),name,vm,vs,fo,fs,mp,ip,len(sections),0)+b''.join(sections)
def fixture(extra=b'',padbyte=0):
    sec=struct.pack('<16s16sQQIIIIIIII',b'__text',b'__TEXT',0x100001000,16,4096,2,0,0,0x80000400,0,0,0)
    cmds=[seg(b'__PAGEZERO',0,0x100000000,0,0,0,0),seg(b'__TEXT',0x100000000,8192,0,8192,5,5,[sec]),struct.pack('<IIQQ',0x80000028,24,4096,0),struct.pack('<III',0xe,32,12)+b'/usr/lib/dyld\0'+b'\0'*6]
    if extra: cmds.append(extra)
    b=b''.join(cmds); h=struct.pack('<8I',0xfeedfacf,0x100000c,0,2,len(cmds),len(b),0x200085,0)
    return h+b+bytes([padbyte])*(4096-len(h)-len(b))+b'\x11'*4096

class LayoutTests(unittest.TestCase):
    def test_padding_and_entry(self):
        raw=fixture(); x=layout(raw,len(raw)); self.assertTrue(x['entry_valid']); self.assertTrue(x['example_header_room']); self.assertEqual(x['first_file_backed_section'],4096)
    def test_convert_preserves_payload(self):
        raw=fixture(); b,m=convert_fixture(raw); self.assertEqual(len(b),len(raw)); self.assertEqual(b[4096:],raw[4096:]); self.assertEqual(struct.unpack_from('<I',b,12)[0],6); self.assertEqual(m['entry_offset'],4096)
    def test_refuses_fixups(self):
        with self.assertRaises(ValueError): convert_fixture(fixture(struct.pack('<IIII',0x80000034,16,0,0)))
    def test_refuses_signature(self):
        with self.assertRaises(ValueError): convert_fixture(fixture(struct.pack('<IIII',0x1d,16,6000,16)))
    def test_refuses_nonzero_padding(self):
        with self.assertRaises(ValueError): convert_fixture(fixture(padbyte=1))
    def test_truncated_commands(self):
        with self.assertRaises(ValueError): layout(fixture()[:40],8192)
if __name__=='__main__': unittest.main()
