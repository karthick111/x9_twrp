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

# Shipping API level
PRODUCT_SHIPPING_API_LEVEL := 29

# Overlays
DEVICE_PACKAGE_OVERLAYS += $(DEVICE_PATH)/overlay

# Audio
PRODUCT_PACKAGES += \
    libalsautils \
    libaudiopreprocessing \
    libbundlewrapper \
    libdownmix \
    libdynproc \
    libeffectproxy \
    libeffects \
    libeffectsconfig \
    libldnhncr \
    libnbaio_mono \
    libreverbwrapper \
    libvisualizer \
    libwebrtc_audio_preprocessing

PRODUCT_COPY_FILES += \
    $(DEVICE_PATH)/configs/audio_policy_configuration.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_policy_configuration.xml

# Camera
PRODUCT_SUPPORTS_CAMERA := false

# ConfigStore
PRODUCT_PACKAGES += \
    android.hardware.configstore@1.1-service

# DRM / CAS
PRODUCT_PACKAGES += \
    android.hardware.cas@1.1-service \
    android.hardware.drm@1.0-impl \
    android.hardware.drm@1.0-service-lazy \
    android.hardware.drm@1.2-service-lazy.clearkey \
    libclearkeycasplugin \
    libdrmclearkeyplugin

# Health
PRODUCT_PACKAGES += \
    android.hardware.health@2.0-service

# Input
PRODUCT_COPY_FILES += \
    $(call find-copy-subdir-files,*.kl,$(DEVICE_PATH)/keylayout,$(TARGET_COPY_OUT_VENDOR)/usr/keylayout)

# Light
PRODUCT_PACKAGES += \
    android.hardware.light@2.0-impl \
    android.hardware.light@2.0-service-lazy

# Media
PRODUCT_COPY_FILES += \
    $(DEVICE_PATH)/configs/media_codecs.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs.xml \
    $(DEVICE_PATH)/configs/media_profiles_V1_0.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_profiles_V1_0.xml \
    frameworks/av/media/libstagefright/data/media_codecs_google_audio.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_google_audio.xml \
    frameworks/av/media/libstagefright/data/media_codecs_google_video.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_google_video.xml

# Memtrack
PRODUCT_PACKAGES += \
    android.hardware.memtrack@1.0-impl \
    android.hardware.memtrack@1.0-service

# Permissions
PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.audio.output.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.audio.output.xml \
    frameworks/native/data/etc/android.hardware.bluetooth.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.bluetooth.xml \
    frameworks/native/data/etc/android.hardware.bluetooth_le.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.bluetooth_le.xml \
    frameworks/native/data/etc/android.hardware.ethernet.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.ethernet.xml \
    frameworks/native/data/etc/android.hardware.hdmi.cec.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.hdmi.cec.xml \
    frameworks/native/data/etc/android.hardware.opengles.aep.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.opengles.aep.xml \
    frameworks/native/data/etc/android.hardware.usb.accessory.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.usb.accessory.xml \
    frameworks/native/data/etc/android.hardware.usb.host.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.usb.host.xml \
    frameworks/native/data/etc/android.hardware.wifi.direct.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.wifi.direct.xml \
    frameworks/native/data/etc/android.hardware.wifi.passpoint.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.wifi.passpoint.xml \
    frameworks/native/data/etc/android.hardware.wifi.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.wifi.xml \
    frameworks/native/data/etc/android.software.backup.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.software.backup.xml \
    frameworks/native/data/etc/android.software.ipsec_tunnels.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.software.ipsec_tunnels.xml \
    frameworks/native/data/etc/android.software.verified_boot.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.software.verified_boot.xml

# Power
PRODUCT_PACKAGES += \
    android.hardware.power@1.0-impl \
    android.hardware.power@1.0-service

# Built-in SeekWave driver and proprietary SKW backend
PRODUCT_PACKAGES += libwifi-hal-x9

# Rootdir
PRODUCT_COPY_FILES += \
    $(DEVICE_PATH)/rootdir/etc/fstab.sun50iw9p1:$(TARGET_COPY_OUT_RAMDISK)/fstab.sun50iw9p1 \
    $(DEVICE_PATH)/rootdir/etc/fstab.sun50iw9p1:$(TARGET_COPY_OUT_VENDOR)/etc/fstab.sun50iw9p1 \
    $(DEVICE_PATH)/rootdir/etc/init.common.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/hw/init.common.rc \
    $(DEVICE_PATH)/rootdir/etc/init.device.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/hw/init.device.rc \
    $(DEVICE_PATH)/rootdir/etc/init.sun50iw9p1.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/hw/init.sun50iw9p1.rc \
    $(DEVICE_PATH)/rootdir/etc/init.sun50iw9p1.usb.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/hw/init.sun50iw9p1.usb.rc \
    $(DEVICE_PATH)/rootdir/etc/ueventd.sun50iw9p1.rc:$(TARGET_COPY_OUT_VENDOR)/ueventd.rc

# TV
PRODUCT_SUPPORTS_TUNER := false
USE_OEM_TV_APP := false

# USB
PRODUCT_PACKAGES += \
    android.hardware.usb@1.0-service

# Vendor / Shell tools
PRODUCT_PACKAGES += \
    libstdc++.vendor \
    sh_vendor \
    toybox_vendor \
    vndservice \
    vndservicemanager

# X9-specific packages
PRODUCT_PACKAGES += \
    X9Display \
    x9_display_margin \
    x9_ir_tv

# System properties
PRODUCT_PROPERTY_OVERRIDES += \
    persist.sys.timezone=Asia/Kolkata \
    persist.vendor.bluetooth_port=/dev/ttyS1 \
    persist.vendor.usb0device=1 \
    ro.board.platform=cupid \
    ro.bt.bdaddr_path=/sys/class/addr_mgt/addr_bt \
    ro.frp.pst=/dev/block/by-name/frp \
    ro.hardware=sun50iw9p1 \
    ro.hdmi.device_type=4 \
    ro.opengles.version=196610 \
    ro.product.brand=Allwinner \
    ro.product.device=eros-p1 \
    ro.product.model=X9 \
    ro.product.name=eros_p1 \
    ro.sf.lcd_density=320 \
    vendor.audio.input.active=AUDIO_AC107 \
    vendor.audio.output.active=AUDIO_CODEC,AUDIO_HDMI,AUDIO_SPDIF \
    wifi.interface=wlan0

# Inherit Android TV Leanback base
$(call inherit-product, device/google/atv/products/atv_base.mk)

# Inherit 2GB Dalvik heap configuration
$(call inherit-product, frameworks/native/build/phone-xhdpi-2048-dalvik-heap.mk)

# Inherit vendor proprietary blobs
$(call inherit-product, vendor/allwinner/eros-p1/eros_p1-vendor.mk)
