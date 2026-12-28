#!/usr/bin/env bash
# Run from a clean Linux checkout: CROSS_COMPILE=/path/to/aarch64-linux-gnu- bash kernel/build-x9.sh /path/to/kernel
set -euo pipefail
cd "${1:?Pass the X9 kernel source directory}"
root=$PWD
export ARCH=arm64
export CROSS_COMPILE=${CROSS_COMPILE:-aarch64-linux-gnu-}
export LOCALVERSION=
jobs=${JOBS:-$(nproc)}
out=${X9_OUT:-$root/out-x9}
mkdir -p "$out/modules" "$out/dtbs"
out=$(cd "$out" && pwd)
# Suppress the SCM suffix on the module release even in a dirty checkout.
touch .scmversion
make x9_defconfig
builtin=no
if grep -qx CONFIG_SKW_SDIOHAL=y .config; then builtin=yes; fi
grep -qx CONFIG_CFG80211_WEXT_EXPORT=y .config
if [[ $builtin = yes ]]; then
for cfg in \
    CONFIG_SEEKWAVE_BSP_DRIVERS=y \
    CONFIG_SKW_SDIOHAL=y \
    CONFIG_SKW_BSP_UCOM=y \
    CONFIG_SKW_BSP_BOOT=y \
    CONFIG_WLAN_VENDOR_SEEKWAVE=y \
    CONFIG_SKW_CALIB_BUS_SENSITIVE=y \
    CONFIG_SKW_LEGACY_P2P=y \
    CONFIG_MALI_MIDGARD=y \
    CONFIG_MALI_PLATFORM_NAME='"sunxi"' \
    CONFIG_MALI_DEVFREQ=y \
    CONFIG_VIDEOBUF2_CORE=y \
    CONFIG_VIDEOBUF2_MEMOPS=y \
    CONFIG_VIDEOBUF2_VMALLOC=y \
    CONFIG_USB_VIDEO_CLASS=y; do
    grep -qx "$cfg" .config
done
for cfg in \
    CONFIG_SEEKWAVE_PLD_RELEASE \
    CONFIG_SKW_CALIB_APPEND_BUS_ID \
    CONFIG_SKW_CALIB_APPEND_MODULE_ID \
    CONFIG_SKW_SKB_RECYCLE \
    CONFIG_MALI_GATOR_SUPPORT \
    CONFIG_MALI_DMA_BUF_LEGACY_COMPAT; do
    grep -qx "# $cfg is not set" .config
done
fi
make -j"$jobs" Image modules 2>&1 | tee "$out/build.log"
test "$(cat include/config/kernel.release)" = 4.9.170
if [[ $builtin = yes ]]; then
# These drivers must be linked into vmlinux, not built as loadable modules.
nm vmlinux > "$out/builtin-symbols.txt"
for sym in \
    skw_sdio_io_init skw_module_init kbase_platform_driver_init uvc_init \
    vb2_core_queue_init vb2_queue_init vb2_create_framevec vb2_vmalloc_memops; do
    grep -qw "$sym" "$out/builtin-symbols.txt"
done
fi
cp arch/arm64/boot/Image Module.symvers "$out/"
cp .config "$out/kernel.config"
make sunxi/sun50iw9p1-soc.dtb 2>&1 | tee "$out/dtb-build.log"
cp arch/arm64/boot/dts/sunxi/sun50iw9p1-soc.dtb "$out/dtbs/"
install_dir=$(mktemp -d "${TMPDIR:-/tmp}/x9-modinstall.XXXXXXXX")
trap 'rm -rf -- "$install_dir"' EXIT
make INSTALL_MOD_PATH="$install_dir" modules_install 2>&1 | tee -a "$out/build.log"
release="$install_dir/lib/modules/4.9.170"
for link in build source; do
    if [[ -L "$release/$link" ]]; then unlink "$release/$link"; fi
done
find "$install_dir/lib/modules" -type f -name '*.ko' -exec cp {} "$out/modules/" \;
tar -C "$install_dir" -czf "$out/modules.tar.gz" lib/modules

if [[ $builtin = yes ]]; then
for module in mali_kbase skw_sdio skw videobuf2-core videobuf2-memops videobuf2-vmalloc videobuf2-v4l2 uvcvideo; do
    test ! -e "$out/modules/$module.ko"
done
for module in "$out"/modules/*.ko; do
    [[ -e "$module" ]] || continue
    test "$(modinfo -F vermagic "$module" | awk '{print $1}')" = 4.9.170
done
else
mali="$root/modules/gpu/mali-bifrost/driver"
midgard="$mali/drivers/gpu/arm/midgard"
make -j"$jobs" M="$midgard" EXTRA_CFLAGS="-I$mali/include" CONFIG_MALI_MIDGARD=m \
    CONFIG_MALI_PLATFORM_NAME=sunxi modules 2>&1 | tee "$out/mali-build.log"
cp "$midgard/mali_kbase.ko" "$out/modules/"

skw="$root/modules/seekwave"
bsp="$skw/drivers/seekwaveplatform"
wifi="$skw/drivers/skwifi"
inc="$skw/include/linux/platform_data"
flags="-I$inc -I$wifi -include $inc/skw6160_config.h"
make -j"$jobs" M="$bsp" CONFIG_SKW_SDIOHAL=m CONFIG_SEEKWAVE_BSP_DRIVERS=m \
    CONFIG_SKW_BSP_UCOM=m CONFIG_SKW_BSP_BOOT=m skw_extra_flags="$flags" modules 2>&1 | tee "$out/skw-build.log"
make -j"$jobs" M="$wifi" CONFIG_WLAN_VENDOR_SEEKWAVE=m CONFIG_SKW_VENDOR=m PERL=perl \
    skw_extra_flags="$flags" skw_extra_symbols="$bsp/Module.symvers" modules 2>&1 | tee -a "$out/skw-build.log"
cp "$bsp/skw_sdio.ko" "$wifi/skw.ko" "$out/modules/"
for module in mali_kbase skw_sdio skw videobuf2-core videobuf2-memops videobuf2-vmalloc videobuf2-v4l2 uvcvideo; do
    test "$(modinfo -F vermagic "$out/modules/$module.ko" | awk '{print $1}')" = 4.9.170
done
fi
