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
mkdir -p "$OUTBOX" "$RUNNER_TEMP/tc"

curl -fsSL -o "$RUNNER_TEMP/tc/gcc.tar.xz" \
  "https://github.com/YuzukiHD/sunxi-bsp-toolchains/releases/download/1.0.0/gcc-linaro-5.3.1-2016.05-x86_64_aarch64-linux-gnu.tar.xz"
ls -lh "$RUNNER_TEMP/tc/gcc.tar.xz"
tar -xf "$RUNNER_TEMP/tc/gcc.tar.xz" -C "$RUNNER_TEMP/tc"
KERNEL_REPO=${KERNEL_REPO:-https://github.com/karthick111/android_kernel_allwinner_4.9.git}
KERNEL_BRANCH=${KERNEL_BRANCH:-lineage-17.1}
git clone --depth=1 --branch "$KERNEL_BRANCH" "$KERNEL_REPO" "$RUNNER_TEMP/kernel"
cd "$RUNNER_TEMP/kernel"
if [[ ${1:-} != --raw ]] && grep -qx CONFIG_SKW_SDIOHAL=y arch/arm64/configs/x9_defconfig; then
  echo "The TWRP pair requires separate vendor modules. Use the raw workflow for built-in drivers." >&2
  exit 1
fi
echo "$KERNEL_REPO $KERNEL_BRANCH $(git rev-parse HEAD)" | tee "$OUTBOX/sources.txt"
export CROSS_COMPILE="$RUNNER_TEMP/tc/gcc-linaro-5.3.1-2016.05-x86_64_aarch64-linux-gnu/bin/aarch64-linux-gnu-"
X9_OUT="$OUTBOX" bash "$KIT/build-x9.sh" "$PWD"
git diff --exit-code HEAD --
find "$OUTBOX/modules" -type f -name '*.ko' | sort | while read -r ko; do
  vm="$(modinfo -F vermagic "$ko" 2>/dev/null || echo 'unknown')"
  printf '%s\t%s\t%s\n' "$(basename "$ko")" "$(stat -c '%s' "$ko")" "$vm"
done > "$OUTBOX/modules-list.txt"
cd "$OUTBOX"
sha256sum Image modules.tar.gz kernel.config Module.symvers modules/*.ko dtbs/*.dtb sources.txt > SHA256SUMS
sha256sum -c SHA256SUMS
zip -qr "$RUNNER_TEMP/x9-kernel.zip" .
if [[ ${1:-} == --raw ]]; then exit 0; fi
python3 "$KIT/package.py" "$RUNNER_TEMP/x9-kernel.zip"
(
  cd "$RUNNER_TEMP/twrp"
  cat "$OUTBOX/sources.txt" >> sources.txt
  sha256sum X9-*.zip sources.txt > SHA256SUMS
  sha256sum -c SHA256SUMS
)
echo "Flashable pair in $RUNNER_TEMP/twrp"
echo "Build took $SECONDS seconds. Output: $RUNNER_TEMP/x9-kernel.zip"
ls -lh Image modules.tar.gz
echo "Built modules: $(wc -l < modules-list.txt)"
cat modules-list.txt
