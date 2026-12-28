"""Package an X9 kernel build for a verified X9 boot and vendor profile."""
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED
from baseline import MODULES as mods, digest
import json
import hashlib, struct, sys, subprocess, tempfile, re

kit = Path(__file__).resolve().parent
artifact = Path(sys.argv[1]).resolve()
def require(ok, reason):
    if not ok:
        raise ValueError(reason)
def sha(b):
    return hashlib.sha256(b).hexdigest()
def avb(*args):
    subprocess.run([sys.executable, str(kit/'avbtool.py'), *args], check=True)
baseline = kit/'baseline.dat'
info = json.loads((kit/'baseline.json').read_text())
require(digest(baseline) == info['archive_sha256'], 'baseline archive')
with ZipFile(baseline) as z:
    base = {n:z.read('payload/'+n) for n in ['boot.img']+mods}
with ZipFile(artifact) as z:
    require(z.testzip() is None,'artifact CRC')
    for line in z.read('SHA256SUMS').decode().splitlines():
        h, path = line.split()
        require(sha(z.read(path))==h, path)
    kernel = z.read('Image')
    require(kernel[56:60]==b'ARM\x64' and b'Linux version 4.9.170 ' in kernel,'arm64 4.9.170')
    test = {n:z.read('modules/'+n) for n in mods}
    for n,b in test.items():
        require(b.startswith(b'\x7fELF\x02\x01') and b[18:20]==b'\xb7\x00' and
                b'vermagic=4.9.170 SMP preempt mod_unload modversions aarch64' in b,n)
boot = base['boot.img']
require(len(boot) == 33554432 and boot[:8] == b'ANDROID!' and
        struct.unpack_from('<II', boot, 36) == (2048, 2) and
        struct.unpack_from('<I', boot, 24)[0] == 0 and
        struct.unpack_from('<IQI', boot, 1632) == (0, 0, 1660), 'X9 boot v2 layout')
cmd = boot[64:576].split(b'\0')[0].split()
require(b'androidboot.hardware=sun50iw9p1' in cmd and
        [x for x in cmd if x.startswith(b'buildvariant=')][-1:] ==
        [('buildvariant=' + info['variant']).encode()], 'X9 build variant')
header = bytearray(boot[:2048])
offset = 2048
def section(size):
    global offset
    b = boot[offset:offset+size]
    offset += (size+2047)//2048*2048
    return b
section(struct.unpack_from('<I',boot,8)[0])
ram = section(struct.unpack_from('<I',boot,16)[0])
dtb = section(struct.unpack_from('<I',boot,1648)[0])
require(0 < len(ram) == struct.unpack_from('<I',boot,16)[0] and len(dtb) == struct.unpack_from('<I',boot,1648)[0] and dtb[:4]==bytes.fromhex('d00dfeed'),'X9 boot layout')
struct.pack_into('<I',header,8,len(kernel))
ident = hashlib.sha1()
for b in (kernel,ram,b'',b'',b'',dtb):
    ident.update(b+struct.pack('<I',len(b)))
header[576:596] = ident.digest()
with tempfile.TemporaryDirectory() as tmp:
    img = Path(tmp)/'boot.img'
    img.write_bytes(header+b''.join(b+bytes(-len(b)%2048) for b in (kernel,ram,dtb)))
    avb('add_hash_footer','--image',str(img),'--partition_size','33554432','--partition_name','boot',
        '--hash_algorithm','sha256','--salt','1b84c3afde0cc70b17c9217e679ffcdeae6b9106e9f9df887f352a6aeb18e83b',
        '--prop','com.android.build.boot.os_version:10','--internal_release_string','avbtool 1.1.0')
    avb('verify_image','--image',str(img))
    test['boot.img'] = img.read_bytes()
require(len(test['boot.img'])==len(boot),'boot size')
# Separate recovery snapshots when two ROMs produce the same test image.
identity = bytes.fromhex(info['source_sha256']) if info['profile'] == 'rom-zip' else b''
tag = sha(identity + b'x9-v2\0' + b''.join(test[n] for n in ['boot.img']+mods))[:16]
sums = '\n'.join(f'        {k}/{n}) echo {sha(d[n])} ;;' for k,d in [('test',test),('base',base)] for n in mods)
values = dict(ID=tag,BASE=sha(boot),TEST=sha(test['boot.img']),MODS=' '.join(mods),SUMS=sums,
    REC='bed5faa9d1cbae8cd2c8224a19e5327799a6c2406572053ad355c87d9d179d42',
    PROP=info['vendor_sha256'], VSIZE=str(info['vendor_size']),
    PROFILE=info['profile'], VARIANT=info['variant'])
out = artifact.parent/'twrp'
out.mkdir(exist_ok=True)
with (out/'sources.txt').open('w') as f:
    f.write('X9 baseline: ' + info['profile'] + ' (' + info['variant'] + ')\n')
    f.write('Source SHA-256: ' + info['source_sha256'] + '\n')
    f.write('Boot SHA-256: ' + sha(boot) + '\n')
    f.write('SELinux boot argument: ' + next((x.decode() for x in cmd if x.startswith(b'androidboot.selinux=')), 'ROM default') + '\n')
for mode,data in [('rollback',base),('test',test)]:
    values['MODE']=mode
    script = re.sub('@([A-Z]+)@',lambda m:values[m[1]],(kit/'installer.sh').read_text()).encode()
    subprocess.run(['bash' if sys.platform!='win32' else r'C:\Program Files\Git\bin\bash.exe','-n'],input=script,check=True)
    path = out/f'X9-{mode.upper()}-{tag}.zip'
    entries = {'META-INF/com/google/android/update-binary':script,
               'META-INF/com/google/android/updater-script':b'# X9 shell installer\n'}
    entries.update({'payload/'+n:b for n,b in data.items()})
    with ZipFile(path,'w') as z:
        for n,b in entries.items():
            i=ZipInfo(n)
            i.create_system=3
            i.external_attr=(0o100755 if n.endswith('update-binary') else 0o100644)<<16
            z.writestr(i,b,compress_type=ZIP_DEFLATED)
    with ZipFile(path) as z:
        require(z.testzip() is None and all(z.read(n)==b for n,b in entries.items()),'ZIP verification')
    print(sha(path.read_bytes()), path)
