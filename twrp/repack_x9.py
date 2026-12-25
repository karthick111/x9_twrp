"""Repack the verified X9 TWRP build 5. No device access or flashing."""
import gzip
import hashlib
import struct
import sys
from pathlib import Path
from xml.etree import ElementTree

from x9_image import archive, digest, inspect, require

BASE = "3194c28ac5b7cc81f61d38679c2f9e91328e7ea284265a175704fde4fa65ff64"
RC = "init.recovery.service.rc"
SERVICE = b"""
service x9nav /system/bin/sh /system/etc/x9-start.sh
    class default
    disabled
    oneshot
    seclabel u:r:su:s0

on property:init.svc.recovery=running
    start x9nav
"""
START = b"""#!/system/bin/sh
export PATH=/system/bin:/sbin
exec >/tmp/x9-nav.log 2>&1
cp /system/etc/x9-map /tmp/x9-map || exit 1
for i in 1 2 3 4 5 6 7 8 9 10; do
    if [ -c /dev/uinput ] && [ -c /dev/input/event1 ] && [ -c /dev/graphics/fb0 ] && [ -f /tmp/recovery.log ]; then
        break
    fi
    sleep 1
done
exec /system/bin/x9-nav --nav
"""


def align(n, size=2048):
    return (n+size-1)//size*size


def pad(data, size=2048):
    return data.ljust(align(len(data), size), b'\0')


def number(data, offset):
    return struct.unpack_from('<I', data, offset)[0]


def image_id(data):
    # mkbootimg v2 stores a legacy SHA-1 checksum over each component and size.
    h = hashlib.sha1()
    start = 2048
    for offset in (8, 16, 24, 1632, 1648):
        size = number(data, offset)
        h.update(data[start:start+size])
        h.update(data[offset:offset+4])
        start += align(size)
    require(start == len(data), 'Unexpected trailing data')
    return h.digest()


def patch_cpio(raw, changes, additions):
    out = bytearray()
    pos = 0
    inode = 0
    while True:
        head = bytearray(raw[pos:pos+110])
        require(head[:6] == b'070701', 'Expected newc')
        inode = max(inode, int(head[6:14],16))
        size = int(head[54:62],16)
        namesize = int(head[94:102],16)
        name = raw[pos+110:pos+109+namesize].decode().removeprefix('./')
        start = align(pos+110+namesize,4)
        if name == 'TRAILER!!!':
            break
        payload = changes.get(name,raw[start:start+size])
        head[54:62] = b'%08x' % len(payload)
        out.extend(head + raw[pos+110:start] + pad(payload,4))
        pos = align(start+size,4)
    for name,(mode,payload) in additions.items():
        inode += 1
        path = name.encode()+b'\0'
        fields = [inode,0o100000|mode,0,0,1,0,len(payload),0,0,0,0,len(path),0]
        out.extend(pad(b'070701'+b''.join(b'%08x'%x for x in fields)+path,4))
        out.extend(pad(payload,4))
    out.extend(raw[pos:start])
    return pad(bytes(out),512)


def repack(base, resources, android_fstab):
    require(digest(base)==BASE and image_id(base)==base[576:596], 'Wrong base image')
    inspect(base)
    start = 2048+align(number(base,8))
    length = number(base,16)
    raw = gzip.decompress(base[start:start+length])
    files = archive(raw)
    # TWRP prefers twrp.fstab. Android init requires the five-column
    # recovery.fstab to locate /misc when rebooting back into recovery.
    require(digest(android_fstab)=='ca57e136d6502aa878a0dd76377d125b148da3e8d36f6e6d82befd4c1dce765c',
            'Expected the verified X9 stock recovery fstab')
    changes = {RC:files[RC]+SERVICE, 'system/etc/recovery.fstab':android_fstab}
    for name in ('ui.xml','landscape.xml'):
        xml = (resources/('new-'+name)).read_bytes()
        ElementTree.fromstring(xml)
        require(b'%navbar_btn_y%' not in xml and b'page name="lock"' not in xml, 'Unexpected theme')
        changes['twres/'+name] = xml
    helper = (resources/'x9-nav').read_bytes()
    require(helper.startswith(b'\x7fELF\x01') and helper[18:20]==b'\x28\0', 'Expected ARM32 helper')
    targets = (resources/'x9-map').read_bytes()
    require(b'terminalcommand 40 ' in targets, 'Missing keyboard targets')
    additions = {'system/etc/twrp.fstab':(0o644,files['system/etc/recovery.fstab']),
                 'system/bin/x9-nav':(0o755,helper),
                 'system/etc/x9-map':(0o644,targets),
                 'system/etc/x9-start.sh':(0o644,START)}
    require(not files.keys() & additions.keys(), 'Helper already present')
    updated = patch_cpio(raw,changes,additions)
    packed = gzip.compress(updated,compresslevel=9,mtime=0)
    result = bytearray(base[:start]+pad(packed)+base[start+align(length):])
    struct.pack_into('<I',result,16,len(packed))
    result[576:596] = image_id(result)
    result = bytes(result)
    inspect(result)
    expected = {**files, **changes, **{k:v[1] for k,v in additions.items()}}
    require(archive(gzip.decompress(result[start:start+len(packed)]))==expected, 'Unexpected ramdisk changes')
    return result


if __name__ == '__main__':
    source, folder, fstab, output = map(Path,sys.argv[1:])
    require(source.resolve()!=output.resolve(), 'Refusing to replace base image')
    image = repack(source.read_bytes(),folder,fstab.read_bytes())
    output.write_bytes(image)
    output.with_suffix('.img.sha256').write_text(f'{digest(image)}  {output.name}\n', encoding='ascii')
