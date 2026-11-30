#!/usr/bin/env python3
"""Read-only chained-fixup starts table review. Does not follow or rewrite pointer chains."""
import argparse, hashlib, json, struct, zipfile
from pathlib import Path
from guest_preflight import commands

def parse_starts(blob, segments):
    if len(blob)<28: raise ValueError('truncated fixup header')
    version,starts,imports,symbols,icount,iformat,sformat=struct.unpack_from('<7I',blob)
    if version!=0 or not 28<=starts<=len(blob)-4: raise ValueError('invalid starts header')
    if not starts<=imports<=symbols<=len(blob): raise ValueError('invalid imports/symbols offsets')
    count=struct.unpack_from('<I',blob,starts)[0]
    if count>len(segments) or starts+4+4*count>imports: raise ValueError('invalid segment count')
    base=next(s['vmaddr'] for s in segments if s['name']=='__TEXT')
    rows=[]; ranges=[]
    for i in range(count):
        relative=struct.unpack_from('<I',blob,starts+4+4*i)[0]
        if relative==0: continue
        at=starts+relative
        if at<starts+4+4*count or at+22>imports: raise ValueError('invalid segment starts offset')
        size,page,fmt,off,max_valid,n=struct.unpack_from('<IHHQIH',blob,at)
        if size<22+2*n or at+size>imports or page not in (4096,16384): raise ValueError('invalid segment starts table')
        if any(at<end and start<at+size for start,end in ranges): raise ValueError('overlapping segment starts tables')
        ranges.append((at,at+size)); seg=segments[i]
        if off!=seg['vmaddr']-base or n*page>seg['vmsize']+page-1: raise ValueError('segment offset/page span mismatch')
        values=struct.unpack_from('<'+str(n)+'H',blob,at+22) if n else ()
        multi=sum(v!=0xffff and bool(v&0x8000) for v in values)
        rows.append({'index':i,'segment':seg['name'],'segment_offset':off,'page_size':page,'page_count':n,'pointer_format':fmt,'multi_start_pages':multi})
    return {'version':version,'starts_segment_count':count,'mach_segment_count':len(segments),'imports_count':icount,'imports_format':iformat,'symbols_format':sformat,'segments_with_starts':rows,'pagezero_has_starts':any(r['segment']=='__PAGEZERO' for r in rows),'scope':'starts table only; individual pointer chains and import ordinals not validated'}

def scan(input_dir,reg,preflight):
    rows=[]
    for guest in preflight['guests']:
        expected=next(g for g in reg['guests'] if g['id']==guest['id']); p=input_dir/guest['file']
        with p.open('rb') as f: digest=hashlib.file_digest(f,'sha256').hexdigest()
        if digest!=expected['sha256']: raise ValueError('hash mismatch')
        with zipfile.ZipFile(p) as z:
            with z.open(guest['main_executable']) as f:
                head=f.read(2*1024*1024); size=z.getinfo(guest['main_executable']).file_size
                parsed=commands(head,size); offset=32; fix=[]
                for _ in range(struct.unpack_from('<I',head,16)[0]):
                    c,s=struct.unpack_from('<II',head,offset)
                    if c==0x80000034:
                        if s<16: raise ValueError('short fixups command')
                        fix.append(struct.unpack_from('<II',head,offset+8))
                    offset+=s
                if len(fix)!=1: raise ValueError('expected exactly one fixup command')
                start,length=fix[0]
                if length>64*1024*1024 or start>size or length>size-start: raise ValueError('invalid fixup range')
                f.seek(start); blob=f.read(length)
                if len(blob)!=length: raise ValueError('truncated fixup data')
        rows.append({'id':guest['id'],'name':guest['name'],'sha256':digest,'fixup_size':length,**parse_starts(blob,parsed['segments'])})
    if len(rows)!=len(reg['guests']) or {r['id'] for r in rows}!={g['id'] for g in reg['guests']}: raise ValueError('missing or duplicate guest')
    return {'schema':1,'stage':'R2-fixups-starts-read-only','execution':'BLOCKED','guests':rows}

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__); p.add_argument('--input-dir',type=Path,required=True); p.add_argument('--output',type=Path,required=True); a=p.parse_args(); root=Path(__file__).resolve().parents[1]
    result=scan(a.input_dir,json.loads((root/'Config/guest-identities.json').read_text()),json.loads((root/'Research/v04_full_preflight.json').read_text()))
    a.output.write_text(json.dumps(result,indent=2)+'\n'); print('Fixup starts reviewed:',len(result['guests']),'guests; runtime BLOCKED')
