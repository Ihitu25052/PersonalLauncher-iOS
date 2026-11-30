#!/usr/bin/env python3
"""Read-only layout gate for all pinned guest executables. No code modification or execution."""
import argparse, hashlib, json, struct, zipfile
from pathlib import Path
from guest_preflight import commands, ARM64, MACH64

LC_SEGMENT_64=0x19
LC_MAIN=0x80000028
LC_ID_DYLIB=0xd
LC_LOAD_DYLINKER=0xe
LC_DYLD_CHAINED_FIXUPS=0x80000034

def layout(head, size):
    info=commands(head,size)
    if info.get('format')!='Mach-O64' or info['cpu']!=hex(ARM64): raise ValueError('not thin ARM64')
    _,_,_,kind,count,span,flags,_=struct.unpack_from('<8I',head)
    offset=32; end=offset+span; starts=[]; loads=[]; pages=[]
    for _ in range(count):
        c,s=struct.unpack_from('<II',head,offset); cmd=head[offset:offset+s]; offset+=s
        loads.append((c,s))
        if c==LC_SEGMENT_64:
            name=cmd[8:24].split(b'\0')[0].decode('ascii','replace')
            ns=struct.unpack_from('<I',cmd,64)[0]
            if name=='__PAGEZERO': pages.append(name)
            for i in range(ns):
                so=72+80*i
                section_size=struct.unpack_from('<Q',cmd,so+40)[0]
                file_off=struct.unpack_from('<I',cmd,so+48)[0]
                section_type=struct.unpack_from('<I',cmd,so+64)[0]&255
                if section_type in (1,12,18): continue # zero-fill
                if section_size:
                    if file_off<end or file_off>size or section_size>size-file_off: raise ValueError('section outside file or overlaps header')
                    starts.append(file_off)
    first=min(starts) if starts else end
    # Strictly count only observed zero bytes; no guess based on section position alone.
    slack=0
    for b in head[end:min(first,len(head))]:
        if b: break
        slack+=1
    reclaimed=sum(s for c,s in loads if c in (LC_MAIN,LC_LOAD_DYLINKER))
    # Conservative illustrative install name, not a patch or loader guarantee.
    name=b'@rpath/PLGuest.framework/PLGuest\0'
    needed=(24+len(name)+7)&~7
    return {'filetype':kind,'entry_offsets':info['entry_offsets'],'entry_valid':info['entry_in_executable_segment'],
        'encrypted':info['encrypted'],'load_command_count':count,'load_commands_end':end,'first_file_backed_section':first,
        'verified_zero_padding':slack,'reclaimable_main_dylinker_bytes':reclaimed,'example_id_command_bytes':needed,
        'example_header_room':slack+reclaimed>=needed,'pagezero_count':len(pages),
        'has_chained_fixups':any(c==LC_DYLD_CHAINED_FIXUPS for c,s in loads),
        'has_id_dylib':any(c==LC_ID_DYLIB for c,s in loads),'has_signature':bool(info['signature_ranges']),
        'execution':'BLOCKED','note':'Header capacity only; no ABI, fixup, runtime, signing or security guarantee.'}

def scan(input_dir,reg,preflight):
    rows=[]
    for guest in preflight['guests']:
        expected=next(g for g in reg['guests'] if g['id']==guest['id'])
        path=input_dir/guest['file']
        with path.open('rb') as f: digest=hashlib.file_digest(f,'sha256').hexdigest()
        if digest!=expected['sha256']: raise ValueError('input hash changed: '+path.name)
        with zipfile.ZipFile(path) as z:
            item=z.getinfo(guest['main_executable'])
            with z.open(item) as f: head=f.read(min(item.file_size,2*1024*1024))
        rows.append({'id':guest['id'],'name':guest['name'],'sha256':digest,**layout(head,item.file_size)})
    if len(rows)!=len(reg['guests']) or {r['id'] for r in rows}!={g['id'] for g in reg['guests']}: raise ValueError('missing or duplicate guest')
    return {'schema':1,'stage':'R2-layout-only','guests':rows,'execution':'BLOCKED'}

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__); p.add_argument('--input-dir',type=Path,required=True); p.add_argument('--output',type=Path,required=True); a=p.parse_args()
    root=Path(__file__).resolve().parents[1]
    result=scan(a.input_dir,json.loads((root/'Config/guest-identities.json').read_text()),json.loads((root/'Research/v04_full_preflight.json').read_text()))
    a.output.write_text(json.dumps(result,indent=2)+'\n'); print('Layout inspected:',len(result['guests']),'guests; execution BLOCKED')
