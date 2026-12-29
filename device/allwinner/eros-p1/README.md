# Device Tree for ElectroniksIndia X9 (`eros_p1`)

## Spec Sheet

| Feature | Specification |
| --- | --- |
| CPU | Quad-core ARM Cortex-A53 |
| Chipset | Allwinner H313 |
| GPU | Allwinner Mali GPU |
| Memory | 2 GB RAM |
| Shipped Software | Android 10 |
| Storage | 16 GB eMMC |
| Wireless | Wi-Fi 6, Bluetooth 5.0 |
| Video Output | HDMI, up to 4K UHD on stock firmware |
| Power | 5 V / 2 A |

## Device Picture

![ElectroniksIndia X9](docs/x9.webp)

[Official product page](https://www.electroniksindia.com/products/x9-android-tv-box-4k-uhd-2gb-ram-16gb-storage-wifi-6-bt-5-0-android-10-smart-tv-hub)

## Build

This tree targets LineageOS 17.1.

```bash
source build/envsetup.sh
lunch lineage_eros_p1-userdebug
mka bacon
```

The matching vendor tree and prebuilt kernel are required.

