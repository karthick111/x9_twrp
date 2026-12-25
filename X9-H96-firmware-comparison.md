# ElectroniksIndia X9 and H96 Max H313 firmware comparison

**Keep the X9 boot chain and partition layout.** The H96 Max project is useful for Android TV porting, but its full image is a poor match for this X9. The firmware does not establish that the X9 is H96 Max PCB A or B.

## Evidence

- [ElectroniksIndia X9](https://electroniksindia.discourse.group/t/firmware-update-x9/28) — X9_h313_android10.img, SHA-256 `2ecdb795dbd8e2c5e0e2594e27b9c152d0f66ddb18b643971aeebe3186919739`.
- [H96 Max base](https://github.com/lucagoc/H96Max-H313-lineageos/releases/tag/v0.0) — phoenix.img, SHA-256 `7d7a45a696541db8a616ca925c35f0b601f273acc746b70898203591a107eae4`. This is the [project's base](https://github.com/lucagoc/H96Max-H313-lineageos/blob/HEAD/resources.list). Internal paths include /home/imgrepacker/. Factory provenance and physical PCB revision are unverified.
- [LineageOS 18.1 vanilla release](https://github.com/lucagoc/H96Max-H313-lineageos/releases/tag/v20261012-0855) — inspected the first 4 MiB only. All seven complete components checked there matched the H96 base by SHA-256. They are sys_config.fex, sys_partition.fex, sunxi.fex, boot0_sdcard.fex, u-boot.fex, boot_package.fex and sunxi_gpt.fex. All seven differ from the X9.
- Read-only ADB checks on the X9 confirmed the stock build ID, active memory settings, wireless module and boot, super and recovery partition locations.

## Firmware differences

| Item | X9 | H96 Max project base |
|---|---|---|
| Build | X9_Android10_20250427-1343 | QZX.V02.20260625.1437 (H_BOX) |
| Kernel | 4.9.170 #23, 2025-04-27 | 4.9.170 #38, 2024-10-31 |
| Type 7 DRAM profiles | 720 MHz, active on this unit | 600 MHz |
| Boot start / length, sectors | 172032 / 65536 | 172032 / 65536 |
| Super start / length, sectors | 237568 / 5242880 | 237568 / 4194304 |
| Recovery start / length, sectors | 5513216 / 65536 | 4464640 / 65536 |
| IR recovery mode / GPIO key enabled in sys_config | 2 / 0 | 0 / 1 |
| SPDIF controller in device tree | enabled | disabled |

Sector size is 512 bytes. The H96 recovery location falls inside the X9 super partition. An operation using the H96 offsets on an unchanged X9 partition table could overwrite Android data. A full repartition would move recovery and other partitions. The different DRAM profiles add a separate early boot risk.

## Wireless and recovery

Both Android 10 bases report eros-p1, cupid and armeabi-v7a/armeabi. Those identifiers are shared across hardware variants. The H96 project's 2026 system build uses a 2024 kernel. It does not identify a particular H96 retail revision.

The X9 reported Seekwave SKW6160 over ADB and loaded skw.ko and skw_sdio.ko. Both are present in the X9 vendor partition and absent from the H96 base's vendor/modules. The H96 base also lacks the X9's libwifi-hal-skw.so, libbt-vendor-seekwave.so and skwbt.conf at the corresponding vendor paths. Expect a high risk of losing Wi-Fi and Bluetooth if replacing the X9 vendor stack.

Both recovery images contain the same public AOSP test certificate. Their recovery executables differ. Matching certificates alone do not establish boot compatibility or firmware authenticity. Both stock systems include install-recovery.sh and recovery-from-boot.p. The X9 script can rewrite recovery from a boot image and patch. A port must check for this behavior even if the installer never writes recovery directly.

## Recommended path

Use the H96 project as a system port reference only. Retain X9 partition geometry, early boot components, kernel, vendor drivers and stock recovery. Validate the Android 11 system against the X9 vendor interfaces, available space and verified boot configuration before considering a write. The two base vbmeta headers both have flags zero. Live bootloader lock state remains unknown.

The owner confirmed [manual recovery with HOME](X9-stock-recovery.md) without ADB. Stock recovery also displayed the OTA ZIP on the USB pendrive. Installation and rollback remain untested. Keep an independent factory restore option because recovery on internal storage cannot recover every failed boot.
