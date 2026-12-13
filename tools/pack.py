"""Pack Virazh with the project's pinned, unsigned Godot 4.4.1 ARM64 player."""
import hashlib
from pathlib import Path
import plistlib
import struct
import sys
import zipfile

RUNTIME_SHA = 'a90054f19ef92889ef95517de2333f48db94645e92ba1938e737a8fbb7d71f87'
SOURCE = 'Payload/Veyriloq.app/'
APP = 'Payload/Virazh.app/'
ICONS = {'AppIcon60x60@2x.png':120, 'AppIcon60x60@3x.png':180,
         'AppIcon76x76@2x~ipad.png':152, 'AppIcon83.5x83.5@2x~ipad.png':167}
STUB = Path('/tmp/runtime26.ipa')
PCK = Path('/tmp/Virazh.pck')
OUTPUT = Path('Virazh.ipa')


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(payload):
    return hashlib.sha256(payload).hexdigest()


def write_file(out, name, data, executable=False):
    entry = zipfile.ZipInfo(APP+name, date_time=(2026,1,1,0,0,0))
    entry.create_system = 3
    entry.external_attr = (0o100755 if executable else 0o100644) << 16
    out.writestr(entry, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=7)


def pack(build):
    require(build.isdecimal() and int(build)>0, 'Invalid build number')
    require(digest(STUB.read_bytes())==RUNTIME_SHA, 'Unexpected runtime checksum')
    data = PCK.read_bytes()
    require(data[:4]==b'GDPC' and struct.unpack_from('<III', data, 8)==(4,4,1), 'Expected Godot 4.4.1 pack')
    with zipfile.ZipFile(STUB) as src, zipfile.ZipFile(OUTPUT,'w') as dest:
        meta = plistlib.loads(src.read(SOURCE+'Info.plist'))
        meta.update(CFBundleName='Virazh',CFBundleDisplayName='Вираж',
                    CFBundleExecutable='Virazh',CFBundleIdentifier='com.sallo22.virazh',
                    CFBundleShortVersionString='1.0.'+build,CFBundleVersion=build)
        for key in ('CFBundleIcons','CFBundleIcons~ipad'):
            primary = meta[key]['CFBundlePrimaryIcon']
            primary.pop('CFBundleIconName',None)
            if key.endswith('ipad'):
                primary['CFBundleIconFiles'].append('AppIcon83.5x83.5')
        write_file(dest,'Info.plist',plistlib.dumps(meta,fmt=plistlib.FMT_BINARY))
        write_file(dest,'Virazh.pck',data)
        for name,sz in ICONS.items():
            raw = Path('/tmp/vir-%d.png'%sz).read_bytes()
            require(struct.unpack_from('>II',raw,16)==(sz,sz) and raw[25]==2, 'Invalid icon '+name)
            write_file(dest,name,raw)
        # Reuse only the executable, startup storyboard and platform metadata.
        for f in src.infolist():
            if f.is_dir() or not f.filename.startswith(SOURCE):
                continue
            name = f.filename[len(SOURCE):]
            if name in ('PrivacyInfo.xcprivacy','en.lproj/InfoPlist.strings','PkgInfo') or name.startswith('Launch Screen.storyboardc/'):
                write_file(dest,name,src.read(f))
        exe = src.read(SOURCE+'Veyriloq')
        require(struct.unpack_from('<II',exe)==(0xfeedfacf,0x100000c), 'Expected thin ARM64 Mach-O')
        require(b'4.4.1.stable.official' in exe, 'Incompatible Godot player')
        write_file(dest,'Virazh',exe,True)
    with zipfile.ZipFile(OUTPUT) as z:
        require(z.testzip() is None, 'Archive checksum failed')
        require(z.read(APP+'Virazh')==exe and z.read(APP+'Virazh.pck')==data, 'Player or pack data damaged')
        require(z.getinfo(APP+'Virazh').external_attr >> 16 == 0o100755, 'Player must be executable')
        require(all(name.startswith(APP) for name in z.namelist()),'Unexpected file outside of bundle')
        require(plistlib.loads(z.read(APP+'Info.plist'))==meta,'Bad property list')
        require((APP+'Launch Screen.storyboardc/Info.plist') in z.namelist(),'Missing startup storyboard')
    print('Player SHA256',digest(exe))
    print('Game pack SHA256',digest(data))
    print('IPA SHA256',digest(OUTPUT.read_bytes()),OUTPUT.stat().st_size,'bytes')


if __name__ == '__main__':
    pack(sys.argv[1])
