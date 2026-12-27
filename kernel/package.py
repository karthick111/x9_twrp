"""Package an X9 kernel build for the verified 52152996086 installation."""
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED
import hashlib, struct, sys, subprocess, tempfile, re

kit = Path(__file__).resolve().parent
artifact = Path(sys.argv[1]).resolve()
names = 'mali_kbase skw_sdio skw videobuf2-core videobuf2-memops videobuf2-vmalloc videobuf2-v4l2 uvcvideo'.split()
mods = [name+'.ko' for name in names]
def require(ok, reason):
    if not ok:
        raise ValueError(reason)
def sha(b):
    return hashlib.sha256(b).hexdigest()
def avb(*args):
    subprocess.run([sys.executable, str(kit/'avbtool.py'), *args], check=True)
baseline = kit/'baseline.dat'
require(sha(baseline.read_bytes())=='f10b56902ab7ce45345c5eea0388b821e56532f06fda7948d916cfd417861442','baseline archive')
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
require(len(ram)==763179 and len(dtb)==121335 and dtb[:4]==bytes.fromhex('d00dfeed'),'X9 boot layout')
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
tag = sha(b'x9-v2\0' + b''.join(test[n] for n in ['boot.img']+mods))[:16]
sums = '\n'.join(f'        {k}/{n}) echo {sha(d[n])} ;;' for k,d in [('test',test),('base',base)] for n in mods)
values = dict(ID=tag,BASE=sha(boot),TEST=sha(test['boot.img']),MODS=' '.join(mods),SUMS=sums,
    REC='bed5faa9d1cbae8cd2c8224a19e5327799a6c2406572053ad355c87d9d179d42',
    PROP='b87073ee34182b61bc0af0ab62bb285594accdf8043dd282ad6d2b457ade8384')
out = artifact.parent/'twrp'
out.mkdir(exist_ok=True)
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
