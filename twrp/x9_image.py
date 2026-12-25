"""Offline checks only. Never reads from or writes to an Android device."""
import argparse
import gzip
import hashlib
from pathlib import Path
import struct

ROOT = Path(__file__).resolve().parent
DEVICE_DIR = ROOT.parent / "device/allwinner/eros-p1"
KERNEL = DEVICE_DIR / "prebuilt/Image"
DTB = DEVICE_DIR / "prebuilt/recovery.dtb"
STOCK = "7beb570178176d314521920e287f0b379efbcbcb220162ff396c589ad1ac3bc1"
KERNEL_HASH = "678be86967afd5789f07faec26a19427306c86aaaf5310f279a7632d21ea8c07"
DTB_HASH = "3c5ecc87482d95d5bb55552fb40c23616ded0a604cd49da963eca80e7c3c54ca"
LIMIT = 32 * 1024 * 1024


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def inputs():
    require(digest(KERNEL.read_bytes()) == KERNEL_HASH, "Wrong X9 kernel")
    require(digest(DTB.read_bytes()) == DTB_HASH, "Wrong recovery DTB")


def archive(data):
    entries = {}
    offset = 0
    while True:
        header = data[offset:offset + 110]
        require(header[:6] in (b"070701", b"070702"), "Invalid newc ramdisk")
        size = int(header[54:62], 16)
        namesize = int(header[94:102], 16)
        offset += 110
        name = data[offset:offset + namesize - 1].decode().removeprefix("./")
        if name == "TRAILER!!!":
            return entries
        offset = (offset + namesize + 3) & ~3
        require(offset + size <= len(data), "Truncated ramdisk entry")
        entries[name] = data[offset:offset + size]
        offset = (offset + size + 3) & ~3


def inspect(data, stock=False):
    require(2048 <= len(data) <= LIMIT, "Image outside X9 partition bounds")
    require(data[:8] == b"ANDROID!", "Missing Android header")
    size, ka, rdsize, ra, second, _, tags, page, version = struct.unpack_from("<9I", data, 8)
    require((ka, ra, second, tags, page, version) ==
            (0x40080000, 0x43000000, 0, 0x40000100, 2048, 2), "Unexpected X9 layout")
    dtbo, _, hdr, dsize, da = struct.unpack_from("<IQIIQ", data, 1632)
    require((dtbo, hdr, da) == (0, 1660, 0x44000000), "Invalid v2 DTB layout")
    require(ra + rdsize <= da, "Ramdisk may overlap device tree")
    ram = (page + size + page - 1) // page * page
    start = (ram + rdsize + page - 1) // page * page
    require(digest(data[page:page + size]) == KERNEL_HASH, "Kernel mismatch")
    dtb = data[start:start + dsize]
    require(len(dtb) == dsize and digest(dtb) == DTB_HASH, "Device tree mismatch")
    files = archive(gzip.decompress(data[ram:ram + rdsize]))
    recovery = files.get("system/bin/recovery", b"")
    require(recovery.startswith(b"\x7fELF\x01"), "Missing 32-bit recovery executable")
    if stock:
        require(digest(data) == STOCK, "Unrecognized stock image")
    else:
        require(digest(data) != STOCK, "Stock image supplied as candidate")
        require(any("twres/" in name for name in files), "No TWRP resources")
        require(any(b"5100000.udc-controller" in body for name, body in files.items()
                    if name.endswith(".rc")), "Missing X9 USB controller setting")
        require(any(b"/dev/block/by-name/UDISK" in body for name, body in files.items()
                    if name.endswith("recovery.fstab")), "Missing X9 fstab")
    print(f"Image {len(data)} bytes, ramdisk {rdsize} bytes, DTB {dsize} bytes")
    print("SHA-256", digest(data))
    return dtb


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    mode = cli.add_mutually_exclusive_group()
    mode.add_argument("--extract-stock", type=Path)
    mode.add_argument("--candidate", type=Path)
    args = cli.parse_args()
    if args.extract_stock:
        blob = inspect(args.extract_stock.read_bytes(), stock=True)
        DTB.parent.mkdir(parents=True, exist_ok=True)
        if not DTB.exists():
            DTB.write_bytes(blob)
    inputs()
    if args.candidate:
        inspect(args.candidate.read_bytes())
    print("Offline checks passed. Bootability and AVB acceptance are untested.")
