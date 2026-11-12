#
# Copyright (C) 2026 The LineageOS Project
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#      http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#

DEVICE_PATH := device/allwinner/eros-p1

# Architecture
TARGET_ARCH := arm
TARGET_ARCH_VARIANT := armv8-a
TARGET_CPU_ABI := armeabi-v7a
TARGET_CPU_ABI2 := armeabi
TARGET_CPU_VARIANT := cortex-a53
TARGET_USES_64_BIT_BINDER := true

# Board / Platform
TARGET_BOARD_PLATFORM := cupid
TARGET_BOOTLOADER_BOARD_NAME := sun50iw9p1
TARGET_NO_BOOTLOADER := true
TARGET_NO_RADIOIMAGE := true

# Bootloader / Kernel Config
BOARD_KERNEL_CMDLINE := earlyprintk=sunxi-uart,0x05000000 initcall_debug=0 console=ttyS0,115200 loglevel=4 root=/dev/mmcblk0p4 rootwait init=/init cma=64M androidboot.hardware=sun50iw9p1 androidboot.dtbo_idx=0,1,2 firmware_class.path=/vendor/etc/firmware androidboot.selinux=permissive buildvariant=userdebug
BOARD_KERNEL_BASE := 0x40000000
BOARD_KERNEL_PAGESIZE := 2048
BOARD_BOOT_HEADER_VERSION := 2
BOARD_KERNEL_OFFSET := 0x00080000
BOARD_RAMDISK_OFFSET := 0x03000000
BOARD_TAGS_OFFSET := 0x00000100

# Prebuilt Kernel / DTB
TARGET_PREBUILT_KERNEL := kernel/allwinner/sun50iw9p1/Image
BOARD_PREBUILT_DTBIMAGE_DIR := $(DEVICE_PATH)/dtb
BOARD_INCLUDE_DTB_IN_BOOTIMG := false

# Dynamic Partitions (Android 10 Super)
BOARD_SUPER_PARTITION_SIZE := 2684354560
BOARD_SUPER_PARTITION_GROUPS := allwinner_dynamic_partitions
BOARD_ALLWINNER_DYNAMIC_PARTITIONS_SIZE := 2680160256
BOARD_ALLWINNER_DYNAMIC_PARTITIONS_PARTITION_LIST := system vendor product

# Partition Sizes
BOARD_BOOTIMAGE_PARTITION_SIZE := 33554432
BOARD_RECOVERYIMAGE_PARTITION_SIZE := 33554432
BOARD_CACHEIMAGE_PARTITION_SIZE := 1073741824
BOARD_CACHEIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_SYSTEMIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_PRODUCTIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_USES_METADATA_PARTITION := true
TARGET_USERIMAGES_USE_EXT4 := true
TARGET_USERIMAGES_USE_F2FS := true
BOARD_FLASH_BLOCK_SIZE := 131072

# Android Verified Boot (AVB) 2.0
BOARD_AVB_ENABLE := true
BOARD_AVB_MAKE_VBMETA_IMAGE_ARGS += --flags 3

# File systems
TARGET_FS_CONFIG_GEN := $(DEVICE_PATH)/config.fs

# Graphics & Display
USE_OPENGL_RENDERER := true
BOARD_USES_ARM_MALI := true
TARGET_USES_HWC2 := true

# Wi-Fi
BOARD_WLAN_DEVICE := skw
WPA_SUPPLICANT_VERSION := VER_0_8_X
BOARD_WPA_SUPPLICANT_DRIVER := NL80211
BOARD_WPA_SUPPLICANT_PRIVATE_LIB := lib_driver_cmd_$(BOARD_WLAN_DEVICE)
BOARD_HOSTAPD_DRIVER := NL80211
BOARD_HOSTAPD_PRIVATE_LIB := lib_driver_cmd_$(BOARD_WLAN_DEVICE)
WIFI_DRIVER_FW_PATH_STA := "/vendor/etc/firmware"
WIFI_DRIVER_FW_PATH_AP := "/vendor/etc/firmware"

# Bluetooth
BOARD_HAVE_BLUETOOTH := true
BOARD_HAVE_BLUETOOTH_BCM := true
BOARD_CUSTOM_BT_CONFIG := $(DEVICE_PATH)/configs/bt_vendor.conf

# Audio
USE_XML_AUDIO_POLICY_CONF := 1

# SELinux
BOARD_SEPOLICY_DIRS += $(DEVICE_PATH)/sepolicy

# Inherit proprietary blobs definitions
-include vendor/allwinner/eros-p1/BoardConfigVendor.mk
