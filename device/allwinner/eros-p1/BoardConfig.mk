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
BOARD_KERNEL_CMDLINE := androidboot.hardware=sun50iw9p1 selinux=1 androidboot.dtbo_idx=0,1,2 firmware_class.path=/vendor/etc/firmware buildvariant=userdebug
BOARD_KERNEL_BASE := 0x40000000
BOARD_KERNEL_PAGESIZE := 2048
BOARD_BOOT_HEADER_VERSION := 2
BOARD_KERNEL_OFFSET := 0x00080000
BOARD_RAMDISK_OFFSET := 0x03000000
BOARD_TAGS_OFFSET := 0x00000100
BOARD_MKBOOTIMG_ARGS := --header_version 2 --kernel_offset 0x00080000 --ramdisk_offset 0x03000000 --second_offset 0x00f00000 --tags_offset 0x00000100 --dtb_offset 0x04000000

# Build the ARM64 kernel and retain the tested X9 board DTB.
TARGET_KERNEL_ARCH := arm64
TARGET_KERNEL_SOURCE := kernel/allwinner/4.9
TARGET_KERNEL_CONFIG := x9_defconfig
BOARD_KERNEL_IMAGE_NAME := Image
BOARD_PREBUILT_DTBIMAGE_DIR := $(DEVICE_PATH)/dtb
BOARD_INCLUDE_DTB_IN_BOOTIMG := true
TARGET_RECOVERY_FSTAB := $(DEVICE_PATH)/rootdir/etc/fstab.sun50iw9p1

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
TARGET_COPY_OUT_VENDOR := vendor
TARGET_COPY_OUT_PRODUCT := product
BOARD_USES_METADATA_PARTITION := true
BOARD_USERDATAIMAGE_FILE_SYSTEM_TYPE := f2fs
TARGET_USERIMAGES_USE_EXT4 := true
TARGET_USERIMAGES_USE_F2FS := true
BOARD_FLASH_BLOCK_SIZE := 131072

# Android Verified Boot (AVB) 2.0
BOARD_AVB_ENABLE := true
BOARD_AVB_MAKE_VBMETA_IMAGE_ARGS += --flags 3

# Graphics & Display
USE_OPENGL_RENDERER := true
BOARD_USES_ARM_MALI := true
TARGET_USES_HWC2 := true

# Wi-Fi
WPA_SUPPLICANT_VERSION := VER_0_8_X
BOARD_WPA_SUPPLICANT_DRIVER := NL80211
BOARD_HOSTAPD_DRIVER := NL80211
WIFI_DRIVER_FW_PATH_STA := "/vendor/etc/firmware"
WIFI_DRIVER_FW_PATH_AP := "/vendor/etc/firmware"

# Bluetooth
BOARD_HAVE_BLUETOOTH := true
BOARD_HAVE_BLUETOOTH_BCM := true

# Audio
USE_XML_AUDIO_POLICY_CONF := 1

# SELinux
BOARD_SEPOLICY_DIRS += $(DEVICE_PATH)/sepolicy

# Reserve space in dynamic partitions for GApps (e.g. OpenGApps tvstock)
BOARD_SYSTEMIMAGE_PARTITION_RESERVED_SIZE := 536870912
BOARD_PRODUCTIMAGE_PARTITION_RESERVED_SIZE := 268435456

# Inherit proprietary blobs definitions
-include vendor/allwinner/eros-p1/BoardConfigVendor.mk

# Allow prebuilt vendor blobs in PRODUCT_COPY_FILES
BUILD_BROKEN_DUP_RULES := true
BUILD_BROKEN_ELF_PREBUILT_PRODUCT_COPY_FILES := true
