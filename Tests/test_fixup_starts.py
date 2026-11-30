import sys,struct,unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'Scripts'))
from chained_fixups_layout import parse_starts

SEG=[{'name':'__PAGEZERO','vmaddr':0,'vmsize':0x100000000},{'name':'__TEXT','vmaddr':0x100000000,'vmsize':16384},{'name':'__DATA','vmaddr':0x100004000,'vmsize':16384}]
def sample(index=2,fmt=6,off=16384,n=1):
    start=28; segtable=bytearray(struct.pack('<4I',3,0,0,0)); struct.pack_into('<I',segtable,4+4*index,16)
    segment=struct.pack('<IHHQIH',22+2*n,16384,fmt,off,0,n)+b'\x00\x00'*n
    end=start+len(segtable)+len(segment)
    return struct.pack('<7I',0,start,end,end,0,1,0)+segtable+segment
class FixupTests(unittest.TestCase):
    def test_valid(self):
        x=parse_starts(sample(),SEG);self.assertEqual(x['segments_with_starts'][0]['pointer_format'],6);self.assertFalse(x['pagezero_has_starts'])
    def test_bad_offset(self):
        with self.assertRaises(ValueError):parse_starts(sample(off=1),SEG)
    def test_bad_page_count(self):
        with self.assertRaises(ValueError):parse_starts(sample(n=2),SEG)
    def test_truncated(self):
        with self.assertRaises(ValueError):parse_starts(sample()[:-1],SEG)
if __name__=='__main__':unittest.main()
