#!/usr/bin/env bash
# Ubuntu x86-64. Run as a regular user from Linux storage.
# sudo apt install bc bison build-essential curl flex gperf libelf-dev libncurses-dev libssl-dev lzop python3 rsync xz-utils zlib1g-dev git kmod zip
set -euo pipefail
[[ $(uname -sm) == "Linux x86_64" ]] || exit 1
KIT=$(cd "$(dirname "$0")" && pwd)
RUNNER_TEMP="$KIT/../output"
mkdir "$RUNNER_TEMP"
RUNNER_TEMP=$(cd "$RUNNER_TEMP" && pwd)
OUTBOX="$RUNNER_TEMP/result"
echo "Build directory: $RUNNER_TEMP"
fetch_source() {
  git init -q "$RUNNER_TEMP/$1"
  git -C "$RUNNER_TEMP/$1" fetch --depth=1 "https://github.com/$2.git" "$3"
  git -C "$RUNNER_TEMP/$1" checkout -q --detach FETCH_HEAD
  local revision
  revision=$(git -C "$RUNNER_TEMP/$1" rev-parse HEAD)
  if [[ $3 != refs/heads/* ]]; then test "$revision" = "$3"; fi
  echo "$2 $3 $revision" | tee -a "$OUTBOX/sources.txt"
}
mkdir -p "$OUTBOX" "$RUNNER_TEMP/tc"

curl -fsSL -o "$RUNNER_TEMP/tc/gcc.tar.xz" \
  "https://github.com/YuzukiHD/sunxi-bsp-toolchains/releases/download/1.0.0/gcc-linaro-5.3.1-2016.05-x86_64_aarch64-linux-gnu.tar.xz"
ls -lh "$RUNNER_TEMP/tc/gcc.tar.xz"
tar -xf "$RUNNER_TEMP/tc/gcc.tar.xz" -C "$RUNNER_TEMP/tc"
set -eo pipefail
KERNEL_SOURCE=${KERNEL_SOURCE:-karthick111/lineage-17.1}
MALI_FLAGS=()
case "$KERNEL_SOURCE" in
  karthick111/lineage-17.1)
    fetch_source kernel karthick111/android_kernel_allwinner_4.9 refs/heads/lineage-17.1
    # The fork already carries Cupid VSYNC. Bifrost is an external module.
    MALI_ROOT="$RUNNER_TEMP/kernel/modules/gpu/mali-bifrost/driver"
    MALI_DIR="$MALI_ROOT/drivers/gpu/arm/midgard"
    MALI_FLAGS=("EXTRA_CFLAGS=-I$MALI_ROOT/include")
    ;;
  lineage-on-allwinner/lineage-20)
    fetch_source kernel lineage-on-allwinner/android_kernel_allwinner_4.9 ce0c8395b269a6748a10f4917a0e1d06bd4978d0
    git -C "$RUNNER_TEMP/kernel" apply --whitespace=error "$KIT/disp-vsync.patch"
    MALI_DIR="$RUNNER_TEMP/kernel/drivers/gpu/arm/midgard"
    ;;
  *) echo "Unsupported kernel source" >&2; exit 1 ;;
esac
test -d "$MALI_DIR"
fetch_source ea6x21qx daeiron/ea6x21qx_driver f32e36d1605fa4372cbe3e811d1707a9576f8e33
git -C "$RUNNER_TEMP/ea6x21qx" apply --whitespace=error "$KIT/seekwave-sunxi.patch"
set -eo pipefail
cd "$RUNNER_TEMP/kernel"
TC="$RUNNER_TEMP/tc/gcc-linaro-5.3.1-2016.05-x86_64_aarch64-linux-gnu/bin/aarch64-linux-gnu-"
MODOUT="$RUNNER_TEMP/modinstall"
sed 's/\r$//' "$KIT/x9_stock_defconfig" > .config
touch .scmversion
# Match stock CONFIG_CFG80211_WEXT_EXPORT=y (hidden bool selected by out-of-tree Wi-Fi)
python3 -c '
p = "net/wireless/Kconfig"
s = open(p).read()
t = "config CFG80211_WEXT_EXPORT\n\tbool\n"
if t in s and "default y" not in s.split(t, 1)[1].split("\n\n", 1)[0]:
    s = s.replace(t, t + "\tdefault y\n", 1)
    open(p, "w").write(s)
    print("Enabled CFG80211_WEXT_EXPORT default y")
'
make ARCH=arm64 CROSS_COMPILE="$TC" LOCALVERSION="" olddefconfig
if [[ $KERNEL_SOURCE == lineage-on-allwinner/lineage-20 ]]; then
  grep -qx CONFIG_MALI_REAL_HW=y .config
fi
grep -qx CONFIG_CFG80211_WEXT_EXPORT=y .config
make ARCH=arm64 CROSS_COMPILE="$TC" LOCALVERSION="" -j"${JOBS:-4}" Image modules 2>&1 | tee "$OUTBOX/build.log"
cp arch/arm64/boot/Image "$OUTBOX/Image"
cp .config "$OUTBOX/kernel.config"
cp Module.symvers "$OUTBOX/Module.symvers" || true

mkdir -p "$MODOUT" "$OUTBOX/modules" "$OUTBOX/dtbs"
set +e
make ARCH=arm64 CROSS_COMPILE="$TC" LOCALVERSION="" sunxi/sun50iw9p1-soc.dtb 2>&1 | tee "$OUTBOX/dtb-build.log"
set -e
find arch/arm64/boot/dts -type f -name '*.dtb' -exec cp {} "$OUTBOX/dtbs/" \; 2>/dev/null || true
ls -lh "$OUTBOX/dtbs/" > "$OUTBOX/dtbs-list.txt" || true
make ARCH=arm64 CROSS_COMPILE="$TC" LOCALVERSION="" INSTALL_MOD_PATH="$MODOUT" modules_install 2>&1 | tee -a "$OUTBOX/build.log"

echo "=== Building mali_kbase.ko (r20p0-01rel0, platform=sunxi) ==="
set +e
make ARCH=arm64 CROSS_COMPILE="$TC" LOCALVERSION="" \
  -C "$RUNNER_TEMP/kernel" \
  M="$MALI_DIR" "${MALI_FLAGS[@]}" \
  CONFIG_MALI_MIDGARD=m \
  CONFIG_MALI_PLATFORM_NAME=sunxi \
  -j"${JOBS:-4}" modules 2>&1 | tee "$OUTBOX/mali-build.log"
MALI_RC="${PIPESTATUS[0]}"
set -e
echo "mali_kbase exit code: $MALI_RC"
cp "$MALI_DIR/mali_kbase.ko" "$OUTBOX/modules/"

echo "=== Building SeekWave skw_sdio.ko + skw.ko (daeiron/ea6x21qx_driver) ==="
SKW_ROOT="$RUNNER_TEMP/ea6x21qx"
# Linux 4.9 cfg80211_ch_switch_notify takes 2 arguments (dev, chandef)
sed -i 's/cfg80211_ch_switch_notify(iface->ndev, &chan_def, 0, 1);/cfg80211_ch_switch_notify(iface->ndev, \&chan_def);/' \
  "$SKW_ROOT/drivers/skwifi/skw_msg.c"
SKW_INC="$SKW_ROOT/include/linux/platform_data"
SKW_SYMS="$SKW_ROOT/drivers/seekwaveplatform/Module.symvers"
SKW_FLAGS="-I$SKW_INC -I$SKW_ROOT/drivers/skwifi -include $SKW_INC/skw6160_config.h"
set +e
make ARCH=arm64 CROSS_COMPILE="$TC" LOCALVERSION="" \
  -C "$RUNNER_TEMP/kernel" \
  M="$SKW_ROOT/drivers/seekwaveplatform" \
  CONFIG_SKW_SDIOHAL=m CONFIG_SEEKWAVE_BSP_DRIVERS=m \
  CONFIG_SKW_BSP_UCOM=m CONFIG_SKW_BSP_BOOT=m \
  skw_extra_flags="$SKW_FLAGS" \
  -j"${JOBS:-4}" modules 2>&1 | tee "$OUTBOX/skw-build.log"
SKW_BSP_RC="${PIPESTATUS[0]}"
if [ -f "$SKW_ROOT/drivers/seekwaveplatform/skw_sdio.ko" ]; then
  cp "$SKW_ROOT/drivers/seekwaveplatform/skw_sdio.ko" "$OUTBOX/modules/"
fi
make ARCH=arm64 CROSS_COMPILE="$TC" LOCALVERSION="" \
  -C "$RUNNER_TEMP/kernel" \
  M="$SKW_ROOT/drivers/skwifi" \
  CONFIG_WLAN_VENDOR_SEEKWAVE=m CONFIG_SKW_VENDOR=m \
  PERL=perl \
  skw_extra_flags="$SKW_FLAGS" \
  skw_extra_symbols="$SKW_SYMS" \
  -j"${JOBS:-4}" modules 2>&1 | tee -a "$OUTBOX/skw-build.log"
SKW_WIFI_RC="${PIPESTATUS[0]}"
set -e
echo "skw_bsp exit code: $SKW_BSP_RC, skw_wifi exit code: $SKW_WIFI_RC"
if [ -f "$SKW_ROOT/drivers/skwifi/skw.ko" ]; then
  cp "$SKW_ROOT/drivers/skwifi/skw.ko" "$OUTBOX/modules/"
fi

test "$SKW_BSP_RC" -eq 0 && test "$SKW_WIFI_RC" -eq 0 || exit 1
test -s "$OUTBOX/modules/skw_sdio.ko"
test -s "$OUTBOX/modules/skw.ko"
find "$MODOUT/lib/modules" -type f -name '*.ko' | sort | while read -r ko; do
  cp "$ko" "$OUTBOX/modules/"
done
tar -C "$MODOUT" -czf "$OUTBOX/modules.tar.gz" lib/modules
find "$OUTBOX/modules" -type f -name '*.ko' | sort | while read -r ko; do
  vm="$(modinfo -F vermagic "$ko" 2>/dev/null || echo 'unknown')"
  printf '%s\t%s\t%s\n' "$(basename "$ko")" "$(stat -c '%s' "$ko")" "$vm"
done > "$OUTBOX/modules-list.txt"
cd "$OUTBOX"
for module in mali_kbase skw_sdio skw videobuf2-core videobuf2-memops videobuf2-vmalloc videobuf2-v4l2 uvcvideo; do
  test "$(modinfo -F vermagic "modules/$module.ko" | awk '{print $1}')" = 4.9.170
done
test "$MALI_RC" = 0
test -s dtbs/sun50iw9p1-soc.dtb
sha256sum Image modules.tar.gz kernel.config Module.symvers modules/*.ko dtbs/*.dtb sources.txt > SHA256SUMS
sha256sum -c SHA256SUMS
zip -qr "$RUNNER_TEMP/x9-kernel.zip" .
python3 "$KIT/package.py" "$RUNNER_TEMP/x9-kernel.zip"
(
  cd "$RUNNER_TEMP/twrp"
  cp "$OUTBOX/sources.txt" .
  sha256sum X9-*.zip sources.txt > SHA256SUMS
  sha256sum -c SHA256SUMS
)
echo "Flashable pair in $RUNNER_TEMP/twrp"
echo "Build took $SECONDS seconds. Output: $RUNNER_TEMP/x9-kernel.zip"
ls -lh Image modules.tar.gz
echo "Built modules: $(wc -l < modules-list.txt)"
cat modules-list.txt
