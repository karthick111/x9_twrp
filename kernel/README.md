# X9 kernel packages

Both workflows use this repository's `kernel/build-x9.sh`. For built-in drivers,
select `staging/lineage-17.1` in the raw kernel workflow. The TWRP pair
installer requires eight separate modules from a modular kernel build.

Run the **X9 kernel 4.9.170 and TWRP flashable pair** workflow on `twrp-11`. Select the baseline that matches the installed boot image and vendor modules.

| Profile | Installed system |
| --- | --- |
| `userdebug` (default) | X9 permissive userdebug kernel from 52273551632 |
| `eng` | Original permissive eng baseline from 52152996086 |
| `rom-zip` | Fresh matching full X9 LineageOS 17.1 ROM, including user builds |

For `rom-zip`, enter the exact public HTTPS download URL and SHA-256 of the trusted ROM ZIP. The workflow expects a full Android 10 block OTA with a v2 boot image, Brotli vendor data and all eight modules. It preserves the ROM command line, ramdisk, DTB and SELinux setting. Modified boot images need a matching baseline. A user build may enforce additional boot verification.

The workflow publishes boot and module payloads publicly. Use only ROMs you can redistribute. Check `sources.txt` inside the pair artifact. Extract both ZIPs before installing TEST in the matching X9 TWRP. Keep ROLLBACK and the backup on /data until testing is complete.
