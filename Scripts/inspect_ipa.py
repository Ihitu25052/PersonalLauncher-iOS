#!/usr/bin/env python3
"""Static intake only. Does not extract, execute, decrypt or sign an IPA."""
import argparse, hashlib, json, plistlib, stat, struct, zipfile
from pathlib import Path, PurePosixPath
MAX_ENTRIES = 100_000
MAX_TOTAL = 12 * 1024**3
MAX_PLIST = 4 * 1024**2
MAX_HEADER = 4 * 1024**2

def macho_header(data):
    magic = data[:4]
    if magic in (b'\xca\xfe\xba\xbe', b'\xca\xfe\xba\xbf', b'\xbe\xba\xfe\xca', b'\xbf\xba\xfe\xca'):
        return {'format':'fat','encryption':'unknown; manual slice review required'}
    endian = {b'\xcf\xfa\xed\xfe':'<', b'\xfe\xed\xfa\xcf':'>'}.get(magic)
    if not endian or len(data)<32: return {'format':'unknown','encryption':'unknown'}
    cpu, _, filetype, ncmds, cmdsize = struct.unpack_from(endian+'IIIII', data,4)
    if ncmds>100000 or cmdsize>len(data)-32: return {'format':'Mach-O64','encryption':'unknown; incomplete header'}
    offset=32; crypt=[]; libraries=[]
    for _ in range(ncmds):
        if offset+8>32+cmdsize: return {'format':'Mach-O64','encryption':'unknown; malformed commands'}
        cmd,size=struct.unpack_from(endian+'II',data,offset)
        if size<8 or offset+size>32+cmdsize: return {'format':'Mach-O64','encryption':'unknown; malformed commands'}
        if cmd in (0x21,0x2c) and size>=20: crypt.append(struct.unpack_from(endian+'I',data,offset+16)[0])
        if cmd in (0xc,0x18,0x80000018,0x8000001f,0x80000023) and size>=24:
            name_offset=struct.unpack_from(endian+'I',data,offset+8)[0]
            if 24<=name_offset<size: libraries.append(data[offset+name_offset:offset+size].split(b'\0',1)[0].decode('utf8','replace'))
        offset+=size
    return {'format':'Mach-O64','cpu':hex(cpu),'filetype':filetype,'encryption':'encrypted' if any(crypt) else 'no active encryption flag in inspected header','linked_libraries':libraries}

def inspect(path):
    h=hashlib.sha256()
    with open(path,'rb') as f:
        for chunk in iter(lambda:f.read(1024*1024),b''): h.update(chunk)
    with zipfile.ZipFile(path) as z:
        entries=z.infolist()
        if len(entries)>MAX_ENTRIES or sum(x.file_size for x in entries)>MAX_TOTAL: raise ValueError('Archive exceeds intake limits')
        names=set(); flags=[]
        for e in entries:
            p=PurePosixPath(e.filename)
            if e.filename in names or p.is_absolute() or '..' in p.parts or '\\' in e.filename or '\x00' in e.filename or stat.S_ISLNK(e.external_attr>>16): raise ValueError('Unsafe or duplicate archive path')
            if e.flag_bits & 1: raise ValueError('Encrypted ZIP entry')
            names.add(e.filename)
        roots=[n for n in names if len(PurePosixPath(n).parts)==3 and n.startswith('Payload/') and n.endswith('.app/Info.plist')]
        if len(roots)!=1: raise ValueError('Expected exactly one top-level application')
        info_path=roots[0]; root=info_path.rsplit('/',1)[0]; item=z.getinfo(info_path)
        if item.file_size>MAX_PLIST: raise ValueError('Oversize plist')
        info=plistlib.loads(z.read(item)); executable=info.get('CFBundleExecutable')
        if not isinstance(executable,str) or not executable or '/' in executable or '\\' in executable or executable in ('.','..'): raise ValueError('Invalid executable name')
        binary=z.getinfo(root+'/'+executable)
        with z.open(binary) as f: header=macho_header(f.read(MAX_HEADER))
        if header.get('encryption')=='encrypted': flags.append('Encrypted executable: do not integrate; request authorized unencrypted build')
        if header.get('cpu')!='0x100000c': flags.append('ARM64 not confirmed; review required')
        extensions=sorted({n.split('.appex/')[0]+'.appex' for n in names if '.appex/' in n})
        if extensions: flags.append('App extensions require separate review and are not supported by POC')
        return {'file':Path(path).name,'sha256':h.hexdigest(),'bundle_id':info.get('CFBundleIdentifier'),'display_name':info.get('CFBundleDisplayName',info.get('CFBundleName')),'version':info.get('CFBundleShortVersionString'),'minimum_ios':info.get('MinimumOSVersion'),'executable':executable,'header':header,'extensions':extensions,'framework_paths':sorted(n for n in names if n.endswith('.dylib') or n.endswith('.framework/Info.plist')),'usage_description_keys':sorted(k for k in info if k.endswith('UsageDescription')),'flags':flags,'status':'REVIEW_REQUIRED','limitations':'Metadata only; no full malware, entitlement, network, signature or compatibility audit.'}

def main():
    p=argparse.ArgumentParser(description=__doc__); p.add_argument('ipa',type=Path); p.add_argument('--output',type=Path); a=p.parse_args()
    try: report=inspect(a.ipa)
    except (ValueError,KeyError,OSError,zipfile.BadZipFile,plistlib.InvalidFileException) as e: p.exit(2,f'REJECTED: {e}\n')
    result=json.dumps(report,ensure_ascii=False,indent=2)
    if a.output: a.output.parent.mkdir(parents=True,exist_ok=True); a.output.write_text(result+'\n',encoding='utf-8')
    else: print(result)
if __name__=='__main__': main()
