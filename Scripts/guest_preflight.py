#!/usr/bin/env python3
"""Read-only IPA inventory and launch prerequisites. Never extracts or executes guest code.
No automatic trust decision. A matching hash is identity, not a safety verdict.
"""
import argparse, json, plistlib, struct, zipfile, stat
from pathlib import Path, PurePosixPath
from inspect_ipa import inspect, MAX_HEADER, MAX_PLIST

ARM64=0x100000c
MACH64=b'\xcf\xfa\xed\xfe'
FAT=(b'\xca\xfe\xba\xbe',b'\xca\xfe\xba\xbf',b'\xbe\xba\xfe\xca',b'\xbf\xba\xfe\xca')
LOADS={0xc:'required',0x80000018:'weak',0x8000001f:'reexport',0x80000023:'upward',0x20:'lazy'}

def commands(head, size):
    if head[:4]!=MACH64 or len(head)<32:
        return {'format':'fat' if head[:4] in FAT else 'unknown','review_required':True}
    _,cpu,sub,kind,count,span,flags,_=struct.unpack_from('<8I',head)
    if count>100000 or span>len(head)-32: raise ValueError('incomplete Mach-O header')
    offset=32; end=32+span; segments=[]; links=[]; rpaths=[]; entries=[]; crypt=[]; signatures=[]; platforms=[]
    def cstring(cmd, base, minimum):
        if len(cmd)<base+4: raise ValueError('short string command')
        start=struct.unpack_from('<I',cmd,base)[0]
        if not minimum<=start<len(cmd): raise ValueError('invalid string offset')
        stop=cmd.find(b'\0',start)
        if stop<0: raise ValueError('unterminated command string')
        return cmd[start:stop].decode('utf-8','replace')
    for _ in range(count):
        if offset+8>end: raise ValueError('truncated load command')
        c,s=struct.unpack_from('<II',head,offset)
        if s<8 or s%8 or offset+s>end: raise ValueError('invalid load command size')
        cmd=head[offset:offset+s]; offset+=s
        if c==0x19:
            if s<72: raise ValueError('short segment')
            name,vm,vs,fo,fs,mp,ip,ns,fl=struct.unpack_from('<16sQQQQIIII',cmd,8)
            if 72+80*ns>s or fo>size or fs>size-fo: raise ValueError('invalid segment bounds')
            segments.append({'name':name.split(b'\0')[0].decode('ascii','replace'),'vmaddr':vm,'vmsize':vs,'fileoff':fo,'filesize':fs,'initial_protection':ip})
        elif c in LOADS: links.append({'path':cstring(cmd,8,24),'kind':LOADS[c]})
        elif c==0x8000001c: rpaths.append(cstring(cmd,8,12))
        elif c==0x80000028:
            if s<24: raise ValueError('short LC_MAIN')
            entries.append(struct.unpack_from('<Q',cmd,8)[0])
        elif c in (0x21,0x2c):
            if s<20: raise ValueError('short encryption command')
            crypt.append(struct.unpack_from('<I',cmd,16)[0])
        elif c==0x1d:
            if s<16: raise ValueError('short signature command')
            start,length=struct.unpack_from('<II',cmd,8)
            if start>size or length>size-start: raise ValueError('invalid signature bounds')
            signatures.append((start,length))
        elif c==0x32:
            if s<24: raise ValueError('short build version')
            p,m,sdk=struct.unpack_from('<III',cmd,8)
            fmt=lambda v: '.'.join(map(str,(v>>16,(v>>8)&255,v&255)))
            platforms.append({'platform':p,'minimum':fmt(m),'sdk':fmt(sdk)})
    if offset!=end: raise ValueError('load command count mismatch')
    entry_ok=len(entries)==1 and any(x['initial_protection']&4 and x['fileoff']<=entries[0]<x['fileoff']+x['filesize'] for x in segments)
    return {'format':'Mach-O64','cpu':hex(cpu),'cpu_subtype':hex(sub),'filetype':kind,'flags':hex(flags),'entry_offsets':entries,'entry_in_executable_segment':entry_ok,'platforms':platforms,'encrypted':any(crypt),'signature_ranges':signatures,'rpaths':rpaths,'links':links,'segments':segments}

def scan_entitlements(z, item, ranges):
    # Inspect only the bounded embedded XML entitlement blob. No signature validation.
    out=[]
    for start,length in ranges:
        if not length or length>16*1024*1024: continue
        with z.open(item) as f:
            f.seek(start); raw=f.read(length)
        if len(raw)<12: continue
        magic,total,count=struct.unpack_from('>III',raw)
        if magic!=0xfade0cc0 or total>len(raw) or total<12 or count>(total-12)//8: continue
        for i in range(count):
            slot,off=struct.unpack_from('>II',raw,12+i*8)
            if slot!=5 or off+8>total: continue
            bmagic,blen=struct.unpack_from('>II',raw,off)
            if bmagic!=0xfade7171 or blen<8 or off+blen>total: continue
            try:
                pl=plistlib.loads(raw[off+8:off+blen]); out.extend(pl.keys() if isinstance(pl,dict) else [])
            except (ValueError,TypeError,plistlib.InvalidFileException): pass
    return sorted(set(out))

def audit(path, expected):
    base=inspect(path)
    if base['sha256']!=expected['sha256'] or base['bundle_id']!=expected['originalBundleID'] or base['version']!=expected['version']:
        raise ValueError('input identity does not match pinned registry')
    with zipfile.ZipFile(path) as z:
        bad=z.testzip()
        if bad: raise ValueError('CRC failure: '+bad)
        items=z.infolist(); names={e.filename for e in items}; root=next(n.rsplit('/',1)[0] for n in names if len(PurePosixPath(n).parts)==3 and n.endswith('.app/Info.plist') and n.startswith('Payload/'))
        # Reject case collisions on case-insensitive build filesystems.
        folded={}
        for name in names:
            key=name.rstrip('/').casefold()
            if key in folded and folded[key]!=name.rstrip('/'): raise ValueError('case-colliding archive entries')
            folded[key]=name.rstrip('/')
        code=[]; permissions=set(); extension_ids=[]
        for e in items:
            if e.is_dir() or e.file_size<4: continue
            with z.open(e) as f:
                magic=f.read(4)
                if magic not in (MACH64,)+FAT: continue
                head=magic+f.read(min(MAX_HEADER-4,e.file_size-4))
            # Some resources can have the fat magic (e.g. Java class files); retain as review-only.
            row=commands(head,e.file_size); row['path']=e.filename; row['size']=e.file_size
            row['entitlement_keys']=scan_entitlements(z,e,row.get('signature_ranges',[])); code.append(row)
        for e in items:
            if not e.filename.endswith('/Info.plist') or e.file_size>MAX_PLIST: continue
            if e.filename!=root+'/Info.plist' and not e.filename.endswith('.appex/Info.plist'): continue
            pl=plistlib.loads(z.read(e)); permissions.update(k for k in pl if k.endswith('UsageDescription'))
            if '.appex/' in e.filename: extension_ids.append(pl.get('CFBundleIdentifier'))
        main=next((x for x in code if x['path']==root+'/'+base['executable']),None)
        if not main: raise ValueError('main executable not identified')
        # Check all non-system linked names against archive inventory. Basename matches are candidates only,
        # not proof of dyld resolution after relocation or of the availability of a system framework.
        bundled={PurePosixPath(x['path']).name for x in code}
        for x in code:
            for lib in x.get('links',[]):
                p=lib['path']; lib['classification']='system' if p.startswith(('/System/Library/','/usr/lib/')) else ('bundled-name-candidate' if PurePosixPath(p).name in bundled else 'unresolved')
        result={'id':expected['id'],'name':expected['name'],'file':path.name,'sha256':base['sha256'],'archive_crc':'PASS','entries':len(items),'uncompressed_bytes':sum(e.file_size for e in items),'minimum_ios':base['minimum_ios'],'main_executable':main['path'],'main_entry_valid':main.get('entry_in_executable_segment',False),'main_type':main.get('filetype'),'main_encrypted':main.get('encrypted'),'main_platforms':main.get('platforms',[]),'permissions':sorted(permissions),'extension_ids':extension_ids,'code_inventory':code,'unresolved_links':[{'binary':x['path'],**l} for x in code for l in x.get('links',[]) if l['classification']=='unresolved'],'execution':'BLOCKED','reasons':['Runtime for independent MH_EXECUTE not implemented or device-validated; no guest code executed.','Static inventory does not establish safety, signing validity, runtime compatibility, or data isolation.']}
        if main.get('encrypted'): result['reasons'].append('Active encryption: obtain an authorized unencrypted build; do not bypass DRM.')
        if extension_ids: result['reasons'].append('Extensions require separate compatibility and permission review.')
        if expected['id']=='com.google.ios.youtube': result['reasons'].append('Third-party modified application: rights, privacy, injected libraries and DRM-sensitive components require review before embedding.')
        return result

def main():
    p=argparse.ArgumentParser(description=__doc__); p.add_argument('--registry',type=Path,default=Path(__file__).resolve().parents[1]/'Config/guest-identities.json'); p.add_argument('--input-dir',type=Path,required=True); p.add_argument('--output',type=Path,required=True); a=p.parse_args()
    reg=json.loads(a.registry.read_text(encoding='utf-8')); files=list(a.input_dir.glob('*.ipa')); expected={g['sha256']:g for g in reg['guests']}; found={}; failures=[]
    for path in sorted(files):
        try:
            # Inspect only the archive's metadata and immutable digest; never load it.
            identity=inspect(path); g=expected.get(identity['sha256'])
            if g is None: raise ValueError('unknown IPA digest')
            if g['id'] in found: raise ValueError('duplicate guest input')
            found[g['id']]=audit(path,g)
        except Exception as e: failures.append({'file':path.name,'error':str(e)})
    missing=sorted(g['id'] for g in reg['guests'] if g['id'] not in found)
    report={'schema':1,'stage':'v0.4-read-only-runtime-preflight','launcher_bundle_id':reg['launcherBundleID'],'static_intake':'PASS' if not failures and not missing else 'FAIL','runtime':'BLOCKED','guests':[found[k] for k in sorted(found)],'failures':failures,'missing':missing}
    a.output.parent.mkdir(parents=True,exist_ok=True); a.output.write_text(json.dumps(report,indent=2,ensure_ascii=False)+'\n',encoding='utf-8')
    print(f"Static intake {report['static_intake']}; {len(found)}/{len(expected)} guests; runtime BLOCKED")
    return 0 if report['static_intake']=='PASS' else 2
if __name__=='__main__': raise SystemExit(main())
