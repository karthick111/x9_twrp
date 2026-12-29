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

VENDOR_PATH := vendor/allwinner/eros-p1

# Keep the original dump intact. The build generates properties, policy and
# overlays. The device tree supplies board-specific init, media and mount files.
x9_vendor_files := $(call find-copy-subdir-files,*,$(VENDOR_PATH)/proprietary/vendor,$(TARGET_COPY_OUT_VENDOR))
x9_vendor_exclusions := \
    %:$(TARGET_COPY_OUT_VENDOR)/build.prop \
    %:$(TARGET_COPY_OUT_VENDOR)/default.prop \
    %:$(TARGET_COPY_OUT_VENDOR)/odm/etc/build.prop \
    %:$(TARGET_COPY_OUT_VENDOR)/overlay/framework-res__auto_generated_rro_vendor.apk \
    %:$(TARGET_COPY_OUT_VENDOR)/etc/fstab.sun50iw9p1 \
    %:$(TARGET_COPY_OUT_VENDOR)/etc/init/hw/init.common.rc \
    %:$(TARGET_COPY_OUT_VENDOR)/etc/init/hw/init.device.rc \
    %:$(TARGET_COPY_OUT_VENDOR)/etc/init/hw/init.sun50iw9p1.rc \
    %:$(TARGET_COPY_OUT_VENDOR)/etc/init/hw/init.sun50iw9p1.usb.rc \
    %:$(TARGET_COPY_OUT_VENDOR)/ueventd.rc \
    %:$(TARGET_COPY_OUT_VENDOR)/etc/audio_policy_configuration.xml \
    %:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs.xml \
    %:$(TARGET_COPY_OUT_VENDOR)/etc/media_profiles_V1_0.xml
PRODUCT_COPY_FILES += $(filter-out $(x9_vendor_exclusions),$(x9_vendor_files))
