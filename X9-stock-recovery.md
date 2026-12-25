# X9 H313 stock recovery

## Verified manual entry with the original remote

The owner confirmed this sequence opens Android Recovery on the stock X9 without ADB.

1. Disconnect DC power for 10 seconds. Leave HDMI attached and disconnect USB devices and microSD.
2. Point the original remote at the X9 and start tapping **HOME** rapidly.
3. Reconnect DC power while continuing to tap **HOME** for about five seconds. Leave the reset button alone.
4. Wait for Android Recovery. To exit without changes, choose **Reboot system now**.

This confirms menu access. Restoring stock Android after a failed custom ROM installation remains untested.

## Board identification and diagnostic access

The photographed board is marked `EB_X4MINI_H618_EMCP_V1.0` and `241116`. The marking identifies the PCB. The chip under the heatsink remains unverified. With the rear connectors along the top as pictured, the USB-A port immediately above the microSD socket is marked OTG. The white switch is behind the jack between HDMI and Ethernet.

The three holes below the microSD slot read GND, TX, RX from left to right. Stock firmware enables UART0 and sets the console to ttyS0 at 115200 baud. Verify signal voltage before connecting. For a receive-only log, connect board GND to adapter GND and board TX to compatible adapter RX with power disconnected. Leave board RX and adapter power disconnected. Try 115200 8N1, no flow control. The stock environment contains boot_recovery and bootdelay=0. Neither an interactive prompt nor recovery access via UART has been confirmed.

## Stock recovery and USB pendrive

On this unit, ADB rebooted the box into Android Recovery. The menu **Apply update from SD card** displayed USB partitions. The file browser showed `Electroniks_X9-full_ota-eng.user02_20250427.zip` on the NTFS pendrive. Its SHA-256 is `70b8056aa83683bbec06a8aac6ada0fd120613941e00127f27538d345b6d16dd`. The copy matched the download and its signature verified against the stock recovery test certificate. A public test certificate does not authenticate the publisher.

For a non-destructive test, disconnect all storage and the PC before applying power. Leave HDMI attached. Stop when the recovery menu appears. Choose **Reboot system now** to exit. Do not select the ZIP or any wipe option. The ZIP can start installing immediately when selected. The vendor updater checks the device name and build date. Installation and rollback after changing Android remain untested.

The live X9 device tree enables IR recovery mode 2 with two presses, duplicates allowed. The stock remote layout maps address `FE01` to HOME `11`, BACK `19`, MENU `4C` and MOUSE `00` (hexadecimal). Android's receiver reported HOME down/up as `01fe0111` and `00fe0111`. Only HOME has been confirmed for manual entry.

Holding reset at power-on with the PC disconnected produced a blue LED and no HDMI signal. FEL was not confirmed during that test. Keep any PhoenixCard Product card out of the box for all entry tests.

## Fastboot without ADB — verified through stock recovery

Use the HOME sequence above, then select **Reboot to bootloader** in Android Recovery. The owner confirmed the fastboot logo appeared with USB disconnected. **Enter fastboot** is the separate userspace fastbootd option. To leave an idle fastboot screen with no transfer underway, disconnect DC for 10 seconds and reconnect without pressing buttons.

This route depends on working recovery. Replacing stock recovery with a TWRP image that fails to start could remove this path to fastboot. Seeing the logo confirms entry only. USB communication was tested separately, and temporary image booting remains unresolved.

Both labels occur in the stock recovery UI library. The factory U-Boot key handler builds /soc/fastboot_key and reads key_min and key_max. Neither the packaged nor the running device tree supplied this mapping. The values 0x2 through 0x8 in env.fex do not establish remote button numbers. No direct cold-boot fastboot combination was confirmed.

## Temporary boot test — stock recovery did not launch

Windows detected fastboot as USB VID 1F3A, PID 1010. The X9 advertised a 32 MiB download limit. Its 32 MiB stock recovery image transferred successfully in 1.297 seconds. The host stalled at Booting, the TV remained on the fastboot logo, and the X9 returned to Android after a power cycle. No flash, erase or unlock command was issued. ADB confirmed full startup and an empty pstore after the power cycle.

The verified backup X9-stock-recovery-7beb5701.img matches both the original partition and recovery.fex. SHA-256 is `7beb570178176d314521920e287f0b379efbcbcb220162ff396c589ad1ac3bc1`.

### Why retrying this image is unlikely to help

The factory boot_package.fex contains the same U-Boot binary as u-boot.fex at offset 2048. The following offsets are relative to u-boot.fex, disassembled as ARM Thumb.

- At 0x5a826 the fastboot handler compares the command with boot. At 0x5a876 it reads the four bytes at download offset 0x800. It checks for bytes 27 05 19 56, the [legacy U-Boot magic](https://github.com/u-boot/u-boot/blob/master/include/image.h).
- The backup contains 00 80 37 14 at 0x800 and the [ARM64 Image signature](https://docs.kernel.org/arch/arm64/booting.html) at 0x838. It fails the legacy header test.
- At 0x5a8ca the fallback prints a raw image message and then a failure message without calling the kernel. It returns without the normal fastboot response. This explains the observed stall if the installed bootloader matches the factory binary. No live UART trace was captured.

Do not repeat the unchanged test or assume a smaller Android image will fix it. A different wrapper alone cannot establish that the ramdisk, device tree and kernel will be passed correctly. Bootloader lock enforcement remains unknown. Keep stock recovery installed until an independent restore path is tested.

## Separate microSD factory restore

The [standard X9 vendor image](https://electroniksindia.discourse.group/t/firmware-update-x9/28) contains a PhoenixCard Product script. Card creation and recovery on the physical box remain untested. Keep this image separate from X9 Turbo firmware.

## Identify the inspected copy

- Filename `X9_h313_android10.img`
- Size 1,796,454,400 bytes
- Local SHA-256 `2ecdb795dbd8e2c5e0e2594e27b9c152d0f66ddb18b643971aeebe3186919739`

Recheck the file after copying it. This hash identifies the local file and does not authenticate it against a vendor signature.

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath "$HOME\Desktop\x9\X9_h313_android10.img"
```

## Evidence from the image

- IMAGEWTY v0x300, 40 entries. The embedded cardscript.fex selects product mode. Its two item IDs match boot0_sdcard.fex at card sector 16 and boot_package.fex at sector 32800. Both the card script and sys_config.fex specify logical start sector 40960. The package includes cardtool.fex.
- Both boot component checksums and all eight stored V-file checksums matched. The sparse super image parses to 655360 blocks of 4096 bytes, matching the 2.5 GiB partition.
- The boot kernel matches kernel/allwinner/sun50iw9p1/Image byte for byte. The microSD controller at 04020000 is enabled in both trees. The packaged DTB differs from the project DTB in DRAM settings and the 04022000 storage controller status and timings. The firmware includes multiple memory profiles, including 720 MHz type 7. Actual hardware selection remains unverified.
- The image sets eraseflag=1 and includes boot, super, recovery, environment, boot resources and verified boot metadata. Assume complete loss of internal data.

## Prepare separately from restoring

1. Back up personal data. Confirm the standard X9 board revision and completion indicator with [ElectroniksIndia](https://www.electroniksindia.com/pages/contact-us). Their listing labels the image for USB.
2. Use a spare microSD card of 8 GB or larger. Disconnect other removable drives and verify the selected card by capacity. PhoenixCard erases the selected card.
3. In a trusted PhoenixCard release, select the original IMG, Product / Mass Production Card, then Burn / Write Card. Wait for success. Cancel any Windows format prompt. Eject and label the card **AUTO-FLASH X9**. Keep it out of a working box.
4. Only for an intentional restore, disconnect power and USB, insert the card, connect HDMI, then apply normal DC power. Programming may begin automatically. No Android, ADB or USB FEL session is required for this route.
5. Wait for confirmed completion before removing power. Do not infer success from a blank display or a timer. Remove the card while powered off before booting normally.

[Allwinner's PhoenixCard guide](https://docs.allwinnertech.com/docs/soc/f102-melis/en/tools/flash-tools/phoenix-card-guide/) describes automatic programming. It is generic guidance for the tool, not X9-specific confirmation. A successful card write proves only that the card was prepared.
