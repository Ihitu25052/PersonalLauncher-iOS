#!/usr/bin/env python3
"""Local-only packaging for two pinned unsigned user supplied applications.
No code signature removal, DRM processing, guest execution or network access.
Normal device signing is required. Never use the production Launcher as host.
"""
import argparse, hashlib, json, plistlib, stat, sys, zipfile
from pathlib import Path, PurePosixPath
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'Research/EntryProbe'))
import convert_fixture as c
HOST='Payload/PersonalLauncherLab.app/'
HOST_ID='com.personal.launcher.r6lab'
CANDIDATES=[('Translate','Translate-unsigned.ipa','9f3ee8481cbe93432f78ec62f01202960e3c423f3fcd468d6ec6ba0ff7c0b825','PsychologyTest','com.psychologytest.offline','PLTranslateCandidate','2.1.0'),('TetherCam','TetherCam-unsigned.ipa','340214589becdebf7c06ece3dac437344369f6b694b6e919c368f99cef3f391c','TetherCam','local.master.TetherCam','PLTetherCandidate','0.3.3')]
def digest(b): return hashlib.sha256(b).hexdigest()
def entries(z):
    seen=set()
    for i in z.infolist():
        n=i.filename; parts=PurePosixPath(n).parts
        if not parts or n.startswith('/') or '\\' in n or '..' in parts or ':' in n or stat.S_ISLNK(i.external_attr>>16) or n in seen: raise ValueError('unsafe/duplicate archive entry')
        seen.add(n)
    if z.testzip(): raise ValueError('CRC failure')
def put(z,name,data,executable=False):
    i=zipfile.ZipInfo(name); i.create_system=3; i.external_attr=((stat.S_IFREG | (0o755 if executable else 0o644))<<16); i.compress_type=zipfile.ZIP_DEFLATED; z.writestr(i,data)
def candidate(path,meta):
    label,filename,sha,exe,bid,name,version=meta
    if digest(path.read_bytes())!=sha: raise ValueError('input SHA mismatch: '+label)
    with zipfile.ZipFile(path) as z:
        entries(z); base=f'Payload/{exe}.app/'
        info=plistlib.loads(z.read(base+'Info.plist'))
        if (info['CFBundleIdentifier'],info['CFBundleExecutable'],info['CFBundleShortVersionString'])!=(bid,exe,version): raise ValueError('identity mismatch')
        allowed={'Info.plist','PkgInfo','Assets.car','AppIcon60x60@2x.png','AppIcon76x76@2x~ipad.png',exe}
        if label=='Translate': allowed.add('questions.json')
        files={i.filename[len(base):]:z.read(i) for i in z.infolist() if not i.is_dir() and i.filename.startswith(base)}
        if set(files)!=allowed or any(not i.is_dir() and not i.filename.startswith(base) for i in z.infolist()): raise ValueError('unexpected guest contents')
        raw=files[exe]; old=c.NAME
        try:
            c.NAME=f'@rpath/{name}.framework/{name}\0'.encode(); binary,detail=c.convert_fixture(raw)
        finally: c.NAME=old
        resources={k:v for k,v in files.items() if k not in ('Info.plist','PkgInfo',exe)}
        framework_plist={'CFBundleExecutable':name,'CFBundleIdentifier':HOST_ID+'.'+name.lower(),'CFBundleName':name,'CFBundlePackageType':'FMWK','CFBundleInfoDictionaryVersion':'6.0','CFBundleVersion':'1','CFBundleShortVersionString':version,'CFBundleSupportedPlatforms':['iPhoneOS'],'MinimumOSVersion':'18.0'}
        offset=detail['entry_offset']; manifest={'guest':label,'entry_offset':offset,'original_bundle_id':bid,'input_sha256':sha,'converted_sha256':digest(binary)}
        return name,binary,resources,framework_plist,manifest

def package(host,inputs,output,report):
    if output.exists(): raise ValueError('output already exists')
    guests=[candidate(inputs/m[1],m) for m in CANDIDATES]
    # Translate uses the main bundle for resource lookup. Keep the framework
    # resource and add an exact, collision-checked copy to the lab root.
    database=guests[0][2]['questions.json']
    records=json.loads(database)
    if not isinstance(records,list) or len(records)!=1012 or any(not isinstance(r,dict) or not {'id','question','answer'}<=r.keys() for r in records):
        raise ValueError('unexpected Translate database structure')
    tmp=output.with_suffix('.partial'); output.parent.mkdir(parents=True,exist_ok=True)
    try:
        with zipfile.ZipFile(host) as src, zipfile.ZipFile(tmp,'w') as dst:
            entries(src)
            if plistlib.loads(src.read(HOST+'Info.plist'))['CFBundleIdentifier']!=HOST_ID or HOST+'PersonalLauncherLab' not in src.namelist(): raise ValueError('not disposable host')
            if set(i.filename for i in src.infolist() if not i.is_dir())!={HOST+'Info.plist',HOST+'PersonalLauncherLab'}: raise ValueError('unexpected host files')
            if HOST+'questions.json' in src.namelist(): raise ValueError('resource collision')
            for i in src.infolist(): dst.writestr(i,src.read(i))
            put(dst,HOST+'questions.json',database)
            for name,binary,resources,info,manifest in guests:
                base=HOST+'Frameworks/'+name+'.framework/'
                put(dst,base+name,binary,True); put(dst,base+'Info.plist',plistlib.dumps(info)); put(dst,base+'GuestEntry.plist',plistlib.dumps(manifest))
                for n,b in resources.items(): put(dst,base+n,b)
        with zipfile.ZipFile(tmp) as z:
            entries(z)
            if z.read(HOST+'questions.json')!=database or z.read(HOST+'Frameworks/PLTranslateCandidate.framework/questions.json')!=database:
                raise ValueError('Translate database verification failed')
        tmp.replace(output)
    finally:
        if tmp.exists(): tmp.unlink()
    report.write_text(json.dumps({'scope':'local packaging only; unsigned, not executed','host':HOST_ID,'host_sha256':digest(host.read_bytes()),'output_sha256':digest(output.read_bytes()),'guests':[g[4] for g in guests],'translate_resource':{'path':HOST+'questions.json','sha256':digest(database),'record_count':len(records),'framework_copy_verified':True},'youtube_plus':'BLOCKED'},indent=2)+'\n',encoding='utf-8')
if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--host',type=Path,required=True);p.add_argument('--inputs',type=Path,required=True);p.add_argument('--output',type=Path,required=True);p.add_argument('--report',type=Path,required=True);a=p.parse_args();package(a.host,a.inputs,a.output,a.report)
