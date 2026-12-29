# X9 LineageOS 17.1 tree audit

Static review of `device/allwinner/eros-p1` after the tree was synced to the
configuration that boots on the box. Nothing here was verified on hardware;
each item says what still has to be checked and how.

## 1. `X9Display` runs `dispconfig` without a matching SELinux policy

`X9Display/src/org/lineageos/x9display/DisplayActivity.java:79` executes
`/vendor/bin/dispconfig`, and that binary ships from the vendor blob tree
(`vendor/allwinner/eros-p1/proprietary/vendor/bin/dispconfig`).

- `sepolicy/x9_display.te` only allows `priv_app` to *find* the display-config
  HW service; there is no rule letting `priv_app` execute the binary.
- `sepolicy/file_contexts` has no entry for `/vendor/bin/dispconfig` either, so
  the file keeps its generic `vendor_file` label.
- The vendor tree has no `sepolicy/` directory of its own.

Effect: with SELinux enforcing, opening the HDMI settings app should fail with
`Display service unavailable`, which the app reports as "Unable to read HDMI
settings". It only works while the boot image runs permissive, which is what
the current test images do.

Two ways forward, pick one deliberately:

1. Keep the shell-out design and add policy: a `dispconfig_exec` type, a
   `file_contexts` entry for `/vendor/bin/dispconfig`, and an allow rule for
   `priv_app`. `dispconfig` also pokes `/sys/class/disp`, so the same domain
   needs write access to those sysfs nodes — check what it actually touches
   with `strace` before writing the rules.
2. Move the work into a vendor service or into the composer HAL, so the app
   talks over a HAL interface instead of executing a vendor binary. This keeps
   the display settings independent of app SELinux policy and is the shape a
   future Android release would want.

Verify either way by setting `androidboot.selinux=enforcing`, booting, and
opening the app with `adb logcat | grep -i avc`.

## 2. `x9_display_margin` is built and installed but nothing calls it

`display_margin/x9_display_margin.cpp` reads and writes the property
`persist.disp.margin.hdmi`. Nothing else in the tree references that property,
no init service starts the binary, and no app or overlay mentions it. It is
listed in `device.mk:139` only.

Effect: an unused 12 KB vendor binary in every build, plus one more thing to
keep compiling. Either wire it into the display settings UI (it would be the
natural backend for an overscan control) or drop it from `device.mk` and the
tree.

Check first whether the vendor display HAL reads `persist.disp.margin.hdmi` on
its own: if it does, the binary is still useful as a debugging tool and should
stay, with a note saying so.

## 3. `X9Audio` is deliberately absent

`X9Audio` from `x9-images/stage-device` is not part of this tree, and the
`Audio Boost` preference was removed from the TvSettings overlay to match.
`device.mk` no longer lists it, so the current build has no audio boost.

The app itself looks buildable (`android_app`, `sdk_version: "current"`, plain
framework APIs), so the removal was most likely a way to get past a build
failure rather than a decision to drop the feature. To bring it back:

1. Copy `x9-images/stage-device/X9Audio` into the tree.
2. Add `X9Audio` to `PRODUCT_PACKAGES`.
3. Restore the preference in
   `overlay/packages/apps/TvSettings/Settings/res/xml/device.xml`.
4. Build in CI before flashing; the whole point is that the previous attempt
   did not.

## 4. Kernel comes from source now

`BoardConfig.mk` builds `kernel/allwinner/4.9` with `x9_defconfig` and includes
the board DTB in the boot image, and `manifests/x9.xml` now fetches that tree.
The prebuilt `kernel/allwinner/sun50iw9p1/Image` is only a fallback and is no
longer used by the build; do not let the two drift.

## 5. The Wi-Fi HAL the service links — fixed in the vendor tree

`device/allwinner/eros-p1/wifi/Android.bp` builds `libwifi-hal-x9` with
`stem: "libwifi-x9s"`, and the workflow asserts that the Wi-Fi HAL service has
a `DT_NEEDED` entry for `libwifi-x9s.so`. The stock Allwinner service links
`libwifi-hal.so` instead.

`extract-files.sh` already handles this: its `blob_fixup` rewrites the soname
inside the service with `sed`, which works because both names are 14 bytes. The
checked-in blob had never been through that path — its hash was the unpatched
`78e40495…` from the script.

The blob is now patched in place, and its hash is the patched
`61c6df565b4f…` the script expects, so the byte rewrite is identical to what a
fresh extraction would produce:

```console
$ sha256sum proprietary/vendor/bin/hw/android.hardware.wifi@1.0-service-lazy
61c6df565b4f2833bd690c3cfe5ca5e4d6a84543668a07d5f0159904f6daddd3
```

What is still worth knowing: the stock `libwifi-hal.so` is also copied to the
image (the current `eros_p1-vendor.mk` no longer excludes it), so the vendor
partition carries both the generic library and the X9 wrapper. That is harmless
as long as nothing else pulls in `libwifi-hal.so` at runtime, but confirm with
`readelf -d` on the booted `/vendor/bin/hw/android.hardware.wifi@1.0-service-lazy`
and with `logcat | grep -i wifi` that the wrapper is the one being loaded.

## 6. What is still unverified here

- No build has been run from this exact tree after the sync (the booting build
  came from the staging copy under `x9-images/x9-policy-tip`).
- SELinux enforcing has not been tested; see item 1.
- Wi-Fi, Bluetooth, IR remote, HDMI CEC, audio routing and the GPU have not
  been exercised on this tree, only on the earlier builds recorded in
  `x9-images/`. Given item 5, Wi-Fi is the one to check first.

Next CI run should capture `dmesg`, `logcat` and `getprop` so the next audit
can compare runtime state instead of reading makefiles.
