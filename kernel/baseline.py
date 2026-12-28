"""Prepare an exact X9 boot and vendor module baseline before compilation."""
import ctypes
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
from zipfile import ZipFile, ZIP_DEFLATED

KIT = Path(__file__).resolve().parent
MODULES = [n + '.ko' for n in (
    'mali_kbase skw_sdio skw videobuf2-core videobuf2-memops '
    'videobuf2-vmalloc videobuf2-v4l2 uvcvideo').split()]
PRESETS = {
    'userdebug': ('x9-baseline-userdebug-52273551632',
                  '1cdb7f6c36468472908892ab62694205776aa600321c6fa9aca3a6f19a1c6f38',
                  'b8b51384f7c019bf861ba3b23c070acdcbf57e086d3c7a0d133f38279f47578f'),
    'eng': ('x9-baseline-52152996086',
            'f10b56902ab7ce45345c5eea0388b821e56532f06fda7948d916cfd417861442',
            'b87073ee34182b61bc0af0ab62bb285594accdf8043dd282ad6d2b457ade8384'),
}


def check(ok, message):
    if not ok:
        raise ValueError(message)


def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def vendor_image(z, image):
    # Full block OTAs only. Never mount the downloaded filesystem.
    lines = z.read('vendor.transfer.list').decode().splitlines()
    check(lines[0] == '4' and lines[2:4] == ['0', '0'], 'Expected full v4 OTA')
    blocks = int(lines[1])
    check(0 < blocks <= 131072, 'Unsupported vendor size')
    size = blocks * 4096
    src = z.read('vendor.new.dat.br')
    dst = ctypes.create_string_buffer(size)
    length = ctypes.c_size_t(size)
    decode = ctypes.CDLL('libbrotlidec.so.1').BrotliDecoderDecompress
    decode.argtypes = [ctypes.c_size_t, ctypes.c_char_p,
                       ctypes.POINTER(ctypes.c_size_t), ctypes.c_void_p]
    check(decode(len(src), src, ctypes.byref(length), dst) == 1, 'Invalid vendor Brotli data')
    seen = bytearray(blocks)
    offset = 0
    with image.open('wb') as f:
        f.truncate(size)
        for line in lines[4:]:
            op, ranges = line.split()
            count, *points = map(int, ranges.split(','))
            check(op in ('new', 'zero') and count == len(points) and count % 2 == 0,
                  'Expected new/zero vendor blocks')
            for start, end in zip(points[::2], points[1::2]):
                check(0 <= start < end <= blocks and not any(seen[start:end]), 'Invalid block range')
                seen[start:end] = b'\1' * (end - start)
                if op == 'new':
                    n = (end - start) * 4096
                    check(offset + n <= length.value, 'Short vendor stream')
                    f.seek(start * 4096)
                    f.write(dst[offset:offset+n])
                    offset += n
    check(offset == length.value and all(seen), 'Incomplete vendor image')
    return size


def from_rom(path, dest):
    with ZipFile(path) as z, tempfile.TemporaryDirectory() as tmp:
        meta = dict(line.split('=', 1) for line in
                    z.read('META-INF/com/android/metadata').decode().splitlines() if '=' in line)
        match = re.fullmatch(r'[^/]+/eros_p1/eros-p1:10/[^:]+:(eng|userdebug|user)/[^/]+',
                             meta.get('post-build', ''))
        check(match and meta.get('pre-device') == 'eros-p1', 'Expected Android 10 X9 ROM')
        image = Path(tmp) / 'vendor.img'
        size = vendor_image(z, image)
        def read(name):
            data = subprocess.check_output(['debugfs', '-R', 'cat /' + name, str(image)],
                                           stderr=subprocess.PIPE)
            check(data, 'Missing vendor/' + name)
            return data
        props = read('build.prop')
        with ZipFile(dest, 'w', ZIP_DEFLATED) as out:
            out.writestr('payload/boot.img', z.read('boot.img'))
            for name in MODULES:
                data = read('modules/' + name)
                check(data.startswith(b'\x7fELF') and b'vermagic=4.9.170 ' in data, name)
                out.writestr('payload/' + name, data)
        return match[1], hashlib.sha256(props).hexdigest(), size


def prepare():
    profile = os.getenv('X9_PROFILE', 'userdebug')
    url = os.getenv('ROM_URL', '')
    expected = os.getenv('ROM_SHA256', '').lower()
    dest = KIT / 'baseline.dat'
    if profile in PRESETS:
        check(not url and not expected, 'Select rom-zip to use ROM inputs')
        tag, expected, prop = PRESETS[profile]
        url = f'https://github.com/karthick111/x9_twrp/releases/download/{tag}/{tag}.dat'
        variant, size = profile, 281473024
    else:
        check(profile == 'rom-zip' and url.startswith('https://') and
              re.fullmatch('[a-f0-9]{64}', expected), 'Supply HTTPS ROM URL and SHA-256')
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / 'download'
        subprocess.run(['curl', '--proto', '=https', '-fsSL', '--retry', '3',
                        '-o', str(path), '--url', url], check=True)
        check(digest(path) == expected, 'Baseline SHA-256 mismatch')
        if profile == 'rom-zip':
            variant, prop, size = from_rom(path, dest)
        else:
            dest.write_bytes(path.read_bytes())
    info = dict(profile=profile, variant=variant, vendor_sha256=prop, vendor_size=size,
                archive_sha256=digest(dest), source_sha256=expected)
    (KIT / 'baseline.json').write_text(json.dumps(info) + '\n')
    print('Verified X9 baseline', info)


if __name__ == '__main__':
    prepare()
