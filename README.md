# LineageOS 17.1 (Android 10) Build & Porting Tree for X9 (eros-p1)

This tree contains the complete device, vendor, and kernel definitions for building LineageOS 17.1 (Android 10, API 29) for the **X9 Android TV Box** (Allwinner H616 / `sun50iw9p1` / `eros-p1`).

---

## Status

LineageOS 17.1 boots on the X9. The `staging/lineage-17.1` branches of the
device, vendor and kernel repositories are the ones that build and boot; the
device tree here is kept in sync with that branch.

The booting configuration includes:

- ARM64 kernel built from source (`kernel/allwinner/4.9`, `x9_defconfig`) with
  the tested X9 board DTB appended to the boot image
- Dynamic partitions (`system`/`vendor`/`product`) with the stock AVB flags
- Vendor HALs for audio, Bluetooth, camera, configstore, DRM/CAS, health, light,
  memtrack, power and USB, plus the SeekWave Wi-Fi HAL
- Device SELinux policy under `device/allwinner/eros-p1/sepolicy`
- IR remote keylayouts and the `x9_ir_tv` bridge, `x9_display_margin` and the
  `X9Display` settings app

`X9Audio` (an audio-boost app) is staged in `x9-images/stage-device` but is not
part of the booting tree yet.

---

## Directory Structure

```
lineage_build_tree/
├── device/allwinner/eros-p1/
│   ├── AndroidProducts.mk          # Product choices (lineage_eros_p1-userdebug)
│   ├── BoardConfig.mk              # Partition sizes, kernel offsets, Mali GPU, AVB flags
│   ├── device.mk                   # Copy files, TV packages, properties
│   ├── lineage_eros_p1.mk          # LineageOS product definition
│   ├── configs/                    # Audio policy, media codecs, media profiles
│   ├── dtb/                        # Flattened Device Tree Blob (fdt.dtb)
│   ├── display_margin/             # Display size/overscan HAL
│   ├── ir_bridge/                  # IR remote to Android TV key bridge
│   ├── keylayout/                  # IR Remote controller mappings
│   ├── overlay/                    # Android framework TV overlays
│   ├── rootdir/etc/                # fstab.sun50iw9p1 and init rc hardware services
│   ├── sepolicy/                   # Device SELinux policy and file contexts
│   ├── wifi/                       # Wi-Fi HAL wrapper (libwifi-hal-x9)
│   ├── X9Display/                  # Display settings app
│   ├── extract-files.sh            # Pull proprietary blobs from a device
│   └── proprietary-files.txt       # Blob list used by extract-files.sh
│
├── vendor/allwinner/eros-p1/
│   ├── Android.mk
│   ├── BoardConfigVendor.mk
│   ├── eros_p1-vendor.mk           # Copies proprietary vendor files into target
│   └── proprietary/vendor/         # Complete 275MB vendor binaries, HALs, FW, and .ko drivers
│
├── kernel/allwinner/4.9/           # Kernel source (staging branch, x9_defconfig)
├── kernel/allwinner/sun50iw9p1/
│   ├── Image                       # Prebuilt 4.9.170 64-bit kernel (fallback)
│   └── kernel_config               # Full Linux kernel .config
│
├── manifests/
│   └── x9.xml                      # Local manifest for repo sync
│
├── build.sh                        # One-click build script
└── README.md
```

---

## Method A: Building LineageOS 17.1 From Source

### 1. Requirements
- Ubuntu 20.04 / 22.04 LTS (or Docker / WSL2)
- At least 250 GB free disk space and 16 GB RAM
- Repo tool, Python 3, OpenJDK 8 / 9, build-essential

### 2. Initialize the LineageOS 17.1 Tree
```bash
mkdir -p ~/lineage-17.1 && cd ~/lineage-17.1
repo init -u https://github.com/LineageOS/android.git -b lineage-17.1 --git-lfs
```

### 3. Add the Local Manifest and Sync
The local manifest pulls the X9 device tree, vendor blobs and kernel source
from the staging branches:
```bash
mkdir -p .repo/local_manifests
cp /path/to/x9_twrp/manifests/x9.xml .repo/local_manifests/

repo sync -c -j$(nproc) --force-sync --no-clone-bundle --no-tags --retry-fetches=3
```

The three X9 trees come from `karthick111/android_device_allwinner_eros-p1`,
`karthick111/android_vendor_allwinner_eros-p1` and
`karthick111/android_kernel_allwinner_4.9`, all on `staging/lineage-17.1`.
To build against local edits instead, change each `revision` to a local path
in the manifest and keep the trees as uncommitted overlays.

### 4. Build
```bash
source build/envsetup.sh
lunch lineage_eros_p1-userdebug
mka bacon -j$(nproc)
```
The output zip will be in `out/target/product/eros-p1/lineage-17.1-*-eros_p1.zip`.

### SSH into a failed GitHub Actions build

The TWRP workflow supports an interactive SSH session on the same hosted runner,
so a failed build can be inspected and continued without syncing again during
that run. Add an SSH public key to your GitHub account first, then dispatch
`.github/workflows/x9-twrp.yml` with `ssh_debug` enabled if you want to inspect
the workspace before the build starts.

If the build fails, the workflow automatically opens an SSH session for up to
60 minutes. The connection details appear in the job log and Checks summary.
Connect using the printed command, repair the workspace, and rerun the build
from the shell, for example:

```bash
cd "$GITHUB_WORKSPACE/android"
source build/envsetup.sh
lunch twrp_x9-eng
m -j2 recoveryimage 2>&1 | tee "$GITHUB_WORKSPACE/result/build-resumed.log"
touch "$GITHUB_WORKSPACE/continue"
```

The runner is disposable: canceling or finishing the job destroys it, so this
keeps state only within the current workflow run. The SSH session is restricted
to the GitHub account that dispatched or reran the workflow; cancel the run when
you are done to avoid consuming runner time.

---

## Method B: Quick LineageOS 17.1 via GSI (Zero Build Time)

Since the X9 is Treble-compliant (`ro.treble.enabled=true`) with an Android 10 Dynamic Super partition and AVB GSI keys baked in:

1. Download the **LineageOS 17.1 GSI** (Android 10) for target:
   - **`arm_a64`** (or `arm32_binder64`)
   - Variant: `bvS` (Vanilla system, no GApps) or `bgS` (with GApps)
   - Source: AndyYan's LineageOS 17.1 GSI or phhusson's Treble builds.
2. Unpack `system.img`.
3. Flash via ADB root / fastbootd:
   ```bash
   adb reboot fastboot
   fastboot flash system system.img
   fastboot -w
   fastboot reboot
   ```
4. All existing hardware acceleration (Mali GPU, Seekwave Wi-Fi, CedarX decoder, and IR remote) continues to run off the untouched `/vendor` and `/boot` partitions!
