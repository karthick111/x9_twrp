# X9 remote navigation

This patch targets TeamWin android-11 revision 8bd48201c3ed825a0acecc0e6dcf125449ab1ec2 and the original FE01 infrared remote. The stock kernel supplies scan codes directly. Do not run the temporary mouse helper alongside this build.

The original remote's arrows move the cyan focus outline. OK selects the highlighted button, checkbox or list row. Back and Home use the page's TWRP key bindings. The build disables the idle timeout and removes the lock overlay and the power-button lock action. Operation confirmation sliders still require a pointer or touch. Keep a USB mouse available for sliders and text entry. There is no on-screen bottom navigation bar.

## Manual build

The standalone ZIP is an overlay for karthick111/x9_twrp at 2692cffa. Extract at the root of a separate checkout of that repository. Its workflow fetches the external device tree. The local combined workspace uses a different workflow and already contains the patch. Keep the two workflows separate.

The manual workflow compiles the host focus test and runs the patcher after source sync. Apply to a clean recovery checkout once. The original repo manifest records the upstream revision before the local changes. Keep the patch with the build.

## Test plan

1. Confirm a cyan frame and tint on Install. Right, Down, Left, Up should focus Wipe, Restore, Backup, Install without opening anything.
2. Navigate to Settings and press OK. Check the highlight tracks rows and skips hidden options. Check Back, then Home on a page with a Home binding.
3. Verify no virtual navigation buttons appear along the bottom. Check that the screen remains available after 70 seconds of inactivity. Avoid any install, wipe or restore while testing.

Host tests use simulated controls. Full compilation, IR behavior, list scrolling, display and boot still require device validation.


## Live build 5 helper

Run `start-x9-menu.ps1` from PowerShell in a fresh build 5 recovery session. It requires ADB, Python 3 and Zig 0.13. Use `-Serial` to select the X9 if multiple devices are connected and `-Zig` to specify the path to zig.exe. The script checks the installed image before loading the helper.

The first directional press focuses a control. In Terminal, use arrows to move, OK to type, Shift for capitals and ?123 for symbols. The checkmark acts as Enter and may run a command. Back leaves Terminal. Mouse toggles cursor mode.

In D-pad mode the helper parks the pointer outside the visible screen. Switching to mouse mode brings it back to the center.

Hold an arrow for 400 ms to start repeating at 130 ms intervals. Repeat stops after 2.5 seconds in case the receiver misses the release. Release and press again to continue. OK, Back and Home do not auto-repeat.

The live helper uses a fixed keyboard grid and theme for this display. The native C++ patch does not yet include the Terminal keyboard grid. Neither ZIP is flashable. The live helper and theme disappear on reboot. The two timeout preferences are saved separately from the theme.

## Repack build 5 for automatic startup

The repack uses an unmodified build 5 recovery image and the X9 stock recovery's Android-format `system/etc/recovery.fstab`. The script checks both inputs against known hashes. Keep the original images and a full partition backup outside the repo.

Extract build 5's `twres/ui.xml` and `twres/landscape.xml` into an empty directory called `resources`. With Python 3 and Zig 0.13 available, run these commands at the repository root.

```sh
python3 twrp/x9_live.py resources
zig cc -target arm-linux-musleabihf -static -Os -s twrp/x9_ir.c -o resources/x9-nav
python3 twrp/repack_x9.py build5.img resources android-recovery.fstab X9-TWRP-3.7.0-IR.img
```

This path keeps the original TWRP binary. The recovery init service starts the privileged input helper on boot. TWRP reads the original mount definitions from `/etc/twrp.fstab`. Android init uses `/etc/recovery.fstab` to find the misc partition on recovery reboots. The image is specific to this X9. The script has no device access and performs no flashing.
