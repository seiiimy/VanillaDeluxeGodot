"""Check native package contents and create local artifacts, without importing game data."""
import argparse
import hashlib
from pathlib import Path
import plistlib
import shutil
import struct
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED
from campaign import OUT, CORE, VERSION, WORK, HERE


def verify_macho(data):
    """Check architectures and every signed code page, without assuming Gatekeeper approval."""
    assert struct.unpack_from(">II",data)==(0xcafebabe,2)
    stamps=[]
    arch=set()
    for i in range(2):
        cpu,sub,off,size,align=struct.unpack_from(">5I",data,8+i*20)
        arch.add(cpu)
        buf=memoryview(data)[off:off+size]
        assert struct.unpack_from("<II",buf)==(0xfeedfacf,cpu)
        pos=32
        for _ in range(struct.unpack_from("<I",buf,16)[0]):
            cmd,length=struct.unpack_from("<II",buf,pos)
            if cmd==29:
                sig,total=struct.unpack_from("<II",buf,pos+8)
                assert sig+total<=size and struct.unpack_from(">I",buf,sig)[0]==0xfade0cc0
                code=sig+struct.unpack_from(">I",buf,sig+16)[0]
                magic,_,_,flags,start,_,_,n,limit,sz,kind,_,bits=struct.unpack_from(">9I4B",buf,code)
                assert magic==0xfade0c02 and flags&2 and kind==2 and sz==32
                page=1<<bits
                assert limit==sig and n==(limit+page-1)//page
                for j in range(n):
                    a=code+start+sz*j
                    assert hashlib.sha256(buf[page*j:min(limit,page*(j+1))]).digest()==buf[a:a+sz]
                length=struct.unpack_from(">I",buf,code+4)[0]
                cd=buf[code:code+length]
                stamps.append((hashlib.sha256(cd).digest()[:20],cd[start-32:start],cd[start-96:start-64]))
                break
            pos+=length
        else:
            raise ValueError("Missing code signature")
    assert arch=={0x1000007,0x100000c}
    return stamps


def game_sections(buf, cpu):
    """Recover file-backed game sections without the exporter's outer signature."""
    assert struct.unpack_from("<II", buf) == (0xfeedfacf, cpu)
    entries = {}
    pos = 32
    for _ in range(struct.unpack_from("<I", buf, 16)[0]):
        cmd, length = struct.unpack_from("<II", buf, pos)
        if cmd == 0x19:  # LC_SEGMENT_64
            count = struct.unpack_from("<I", buf, pos+64)[0]
            assert length == 72+80*count
            for i in range(count):
                start = pos+72+i*80
                name, segment, address, size, off, align, _, _, flags = struct.unpack_from("<16s16sQQ5I", buf, start)
                key = (segment.rstrip(b"\0"), name.rstrip(b"\0"))
                assert key not in entries
                assert not off or off+size <= len(buf)
                digest = hashlib.sha256(buf[off:off+size]).digest() if off else None
                entries[key] = (address, size, align, flags, digest)
        pos += length
    assert entries[(b"__TEXT", b"__text")][-1]
    return entries


def verify_game_slices(dylib):
    # Godot re-signs both slices. Signing changes the header and link edit data.
    for i in range(2):
        cpu, _, offset, size, _ = struct.unpack_from(">5I", dylib, 8+i*20)
        platform = {0x1000007: "mac-x64", 0x100000c: "mac-arm64"}[cpu]
        original = (CORE/platform/"libvd.dylib").read_bytes()
        assert game_sections(dylib[offset:offset+size], cpu) == game_sections(original, cpu)


def verify_mac_resources(archive,app,executable,dylib):
    """Check both ad-hoc signatures bind to the shipped metadata and resources."""
    verify_game_slices(dylib)
    resources=archive.read(app+"_CodeSignature/CodeResources")
    info=archive.read(app+"Info.plist")
    for _,plist_hash,resource_hash in verify_macho(archive.read(executable)):
        assert plist_hash==hashlib.sha256(info).digest()
        assert resource_hash==hashlib.sha256(resources).digest()
    entries=plistlib.loads(resources)
    linked=entries['files2']['Frameworks/libvd.dylib']
    stamps=[digest for digest,_,_ in verify_macho(dylib)]
    assert linked['cdhash'] in stamps
    assert all(digest.hex() in linked['requirement'] for digest in stamps)
    for name in ("Resources/icon.icns","Resources/PrivacyInfo.xcprivacy","Resources/Vanilla Deluxe.pck"):
        data=archive.read(app+name)
        entry=entries['files2'][name]
        assert hashlib.sha256(data).digest()==entry['hash2']
        assert hashlib.sha1(data).digest()==entry['hash']==entries['files'][name]


def add(z,path,name,execute=False):
    item=ZipInfo.from_file(path,name)
    item.create_system=3
    item.external_attr=(0o100755 if execute else 0o100644)<<16
    item.compress_type=ZIP_DEFLATED
    with z.open(item,"w") as output, path.open("rb") as inp:
        shutil.copyfileobj(inp,output,1024*1024)


def validate(path):
    with ZipFile(path) as z:
        assert z.testzip() is None
        for file in z.namelist():
            assert not file.lower().endswith((".sav",".nds",".dsv",".keys",".bak",".keystore"))
            assert not file.startswith(("/","\\")) and ".." not in Path(file).parts
    print(path.name,path.stat().st_size,flush=True)


def deliver(dest,qa):
    dest.mkdir(exist_ok=True,parents=True)
    prefix="Vanilla-Deluxe-"+VERSION
    apk=OUT/"android/VD104.apk"
    with ZipFile(apk) as z:
        for abi,folder in [("arm64-v8a","android-arm64"),("x86_64","android-x64")]:
            name=next(n for n in z.namelist() if n.startswith("lib/"+abi+"/libvd."))
            assert z.read(name)==(CORE/folder/"libvd.so").read_bytes()
        if qa:
            with ZipFile(WORK/"VD-QA.apk") as t:
                for name in z.namelist():
                    if name=="assets/player.gdc" or "/libvd." in name:
                        assert t.read(name)==z.read(name)
                assert "assets/player.gdc" in z.namelist() and "assets/qa.gdc" not in z.namelist()
    validate(apk)
    shutil.copyfile(apk,dest/(prefix+"-Android.apk"))
    mac=OUT/"macos/VD104.zip"
    with ZipFile(mac) as z:
        app="Vanilla Deluxe.app/Contents/"
        plist=plistlib.loads(z.read(app+"Info.plist"))
        assert plist["CFBundleShortVersionString"]==VERSION
        exe=app+"MacOS/"+plist["CFBundleExecutable"]
        assert z.getinfo(exe).external_attr>>16&0o111
        dylib=z.read(app+"Frameworks/libvd.dylib")
        verify_mac_resources(z,app,exe,dylib)
        assert b"_vd_init\0" in dylib
        # The 1.0.4 menu dependencies include the original font, shaders,
        # localized text and data tables. Reject embedded user file paths.
        pack=z.read(app+"Resources/Vanilla Deluxe.pck")
        assert len(pack)<16*1024*1024 and pack.startswith(b"GDPC")
        assert b"res://scripts/ui/ui_app.gdc" in pack and b"res://skin.gdc" not in pack
        for name in (b"cartridge.nds",b"fixture.nds",b"campaign.sav"):
            assert b"res://"+name not in pack
    validate(mac)
    shutil.copyfile(mac,dest/(prefix+"-Mac.zip"))
    ios=OUT/"ios"
    pbx=(ios/"VD104.xcodeproj/project.pbxproj").read_text()
    assert "LOCALTEAM0" not in pbx and pbx.count("-Wl,-u,_vd_init -Wl,-exported_symbol,_vd_init")==2
    assert pbx.count('STRIP_STYLE = "non-global"; ENABLE_DEBUG_DYLIB = NO;')==2
    scheme=(ios/"VD104.xcodeproj/xcshareddata/xcschemes/VD104.xcscheme").read_text()
    assert 'buildConfiguration = "Release"' in scheme.partition("<ArchiveAction")[2]
    assert "VDCore.xcframework" in pbx and "MARKETING_VERSION = "+VERSION+";" in pbx
    plist=plistlib.loads((ios/"VD104/VD104-Info.plist").read_bytes())
    assert plist["UIFileSharingEnabled"] and plist["LSSupportsOpeningDocumentsInPlace"]
    assert not any(k.endswith("UsageDescription") and v == "" for k,v in plist.items())
    core=ios/"VD104/dylibs/bin/VDCore.xcframework"
    meta=plistlib.loads((core/"Info.plist").read_bytes())
    assert len(meta["AvailableLibraries"])==2
    for part in meta["AvailableLibraries"]:
        folder="sim-arm64" if part.get("SupportedPlatformVariant")=="simulator" else "ios-arm64"
        a=(core/part["LibraryIdentifier"]/part["LibraryPath"]).read_bytes()
        assert a==(CORE/folder/"libvd.a").read_bytes() and b"_vd_init\0" in a
    assert (ios/"prepare-simulator.command").is_file()
    assert "prepare-simulator.command" in (ios/"simulator.command").read_text()
    # The 4.8 engine simulator archive can be Intel-only despite its plist.
    # The Mac runner must check the actual object code before invoking Xcode.
    assert "lipo -verify_arch arm64" in (ios/"prepare-simulator.command").read_text()
    zip_path=dest/(prefix+"-iOS-Xcode.zip")
    with ZipFile(zip_path,"w",compression=ZIP_DEFLATED,compresslevel=1) as z:
        for p in sorted(ios.rglob("*")):
            if p.is_file() and not any(s.startswith(".") or s=="xcuserdata" for s in p.relative_to(ios).parts):
                add(z,p,"VD104-iOS/"+p.relative_to(ios).as_posix(),p.suffix==".command")
    validate(zip_path)
    deliver_linux(dest)
    windows=OUT/"windows/VanillaDeluxe.exe"
    if windows.is_file():
        dll=windows.with_name("vd.dll")
        assert dll.read_bytes()==(CORE/"windows/vd.dll").read_bytes()
        path=dest/(prefix+"-Windows.zip")
        with ZipFile(path,"w") as z:
            add(z,windows,"Vanilla-Deluxe/VanillaDeluxe.exe",True)
            add(z,dll,"Vanilla-Deluxe/vd.dll",True)
        validate(path)
    probe=CORE/"native-mac"
    if probe.is_file():
        verify_macho(probe.read_bytes())
        (dest/"Checks").mkdir(exist_ok=True)
        shutil.copyfile(probe,dest/"Checks/native-mac")
        for item in ["windows-courses.json","check_results.py"]:
            shutil.copyfile(HERE/item,dest/"Checks"/item)
        (dest/"Check-Apple.command").write_text((HERE/"Check-Apple.command").read_text(),newline="\n")


def deliver_linux(dest):
    prefix="Vanilla-Deluxe-"+VERSION
    linux=OUT/"linux/VD104.x86_64"
    if linux.is_file():
        zip_path=dest/(prefix+"-Linux.zip")
        with ZipFile(zip_path,"w") as z:
            add(z,linux,"Vanilla-Deluxe/VanillaDeluxe.x86_64",True)
            add(z,linux.with_name("libvd.so"),"Vanilla-Deluxe/libvd.so",True)
        validate(zip_path)


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("dest",type=Path)
    parser.add_argument("--qa",action="store_true")
    args=parser.parse_args()
    deliver(args.dest,args.qa)
