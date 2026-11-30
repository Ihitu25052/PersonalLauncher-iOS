#!/usr/bin/env python3
"""Experimental conversion of our locally compiled EntryProbe only.
Not an IPA patcher. No third-party guest, encrypted input, or signed input.
Output must be signed normally before loading. No signature bypass.
"""
import argparse, json, struct
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[2]/'Scripts'))
from executable_layout import layout
from guest_preflight import commands
from chained_fixups_layout import parse_starts

NAME=b'@rpath/PLEntryProbe.framework/PLEntryProbe\0'

def convert_fixture(raw):
    info=layout(raw,len(raw)); details=commands(raw,len(raw))
    if info['filetype']!=2 or not info['entry_valid'] or info['encrypted'] or info['has_signature'] or info['has_id_dylib'] or info['pagezero_count']!=1:
        raise ValueError('unsupported fixture layout; require unsigned, unencrypted, standalone ARM64')
    # Retain segment ordering and indices; never rewrite relocation records.
    old_count,old_span,flags=struct.unpack_from('<III',raw,16)
    pos=32; out=[]; found_main=found_linker=0; fixup_info=None
    for _ in range(old_count):
        c,s=struct.unpack_from('<II',raw,pos); buf=bytearray(raw[pos:pos+s]); pos+=s
        if c==0x80000028: found_main+=1; continue
        if c==0xe: found_linker+=1; continue
        if c==0x80000034:
            if s<16 or fixup_info is not None: raise ValueError('invalid fixup command')
            at,length=struct.unpack_from('<II',buf,8)
            if length<28 or at>len(raw) or length>len(raw)-at: raise ValueError('invalid fixup data range')
            fixup_info=parse_starts(raw[at:at+length],details['segments'])
            if fixup_info['pagezero_has_starts'] or any(r['pointer_format']!=6 or r['multi_start_pages'] for r in fixup_info['segments_with_starts']): raise ValueError('unsupported fixture chained starts')
        if c==0x19 and buf[8:24].split(b'\0')[0]==b'__PAGEZERO':
            vm,vs,fo,fs,mp,ip,ns,fl=struct.unpack_from('<QQQQIIII',buf,24)
            if vm or fo or fs or mp or ip or ns: raise ValueError('unexpected PAGEZERO')
            struct.pack_into('<Q',buf,32,0) # preserve segment slot, remove reserved virtual size
        out.append(buf)
    if found_main!=1 or found_linker!=1: raise ValueError('missing or duplicate entry/linker')
    text=next(s for s in details['segments'] if s['name']=='__TEXT')
    if text['fileoff']!=0 or not text['initial_protection']&4: raise ValueError('unexpected text mapping')
    n=(24+len(NAME)+7)&~7
    out.append(struct.pack('<6I',0xd,n,24,0,0x10000,0x10000)+NAME+b'\0'*(n-24-len(NAME)))
    cmds=b''.join(out); new_end=32+len(cmds); old_end=32+old_span
    if new_end>info['first_file_backed_section'] or new_end>old_end+info['verified_zero_padding']: raise ValueError('insufficient verified header padding')
    patched=bytearray(raw)
    struct.pack_into('<I',patched,12,6) # MH_DYLIB
    struct.pack_into('<III',patched,16,len(out),len(cmds),flags&~0x200000) # clear MH_PIE
    patched[32:max(old_end,new_end)]=cmds+b'\0'*(max(old_end,new_end)-new_end)
    result=commands(patched,len(patched))
    if result['filetype']!=6 or result['entry_offsets'] or len(patched)!=len(raw): raise ValueError('output validation failed')
    if patched[max(old_end,new_end):]!=raw[max(old_end,new_end):]: raise ValueError('payload unexpectedly modified')
    return bytes(patched),{'schema':1,'entry_offset':info['entry_offsets'][0],'source_kind':'self-authored native test','fixup_starts':fixup_info,'runtime':'NOT TESTED'}

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__); p.add_argument('--build-dir',type=Path,required=True); a=p.parse_args()
    root=a.build_dir.resolve(); src=root/'PLEntryProbe-executable'; dest=root/'PLEntryProbe.framework'
    if src.is_symlink() or not src.is_file(): raise SystemExit('expected locally compiled fixture')
    if dest.exists(): raise SystemExit('destination must not already exist')
    binary,manifest=convert_fixture(src.read_bytes()); dest.mkdir()
    (dest/'PLEntryProbe').write_bytes(binary); (dest/'PLEntryProbe').chmod(0o755)
    (root/'entry-probe.json').write_text(json.dumps(manifest,indent=2)+'\n')
    print('Fixture conversion complete; normal signing and loading still required.')
