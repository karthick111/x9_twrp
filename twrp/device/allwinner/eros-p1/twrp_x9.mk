$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base.mk)
$(call inherit-product, vendor/twrp/config/common.mk)

PRODUCT_NAME := twrp_x9
PRODUCT_DEVICE := eros-p1
PRODUCT_BRAND := Allwinner
PRODUCT_MODEL := X9
PRODUCT_MANUFACTURER := Allwinner
PRODUCT_USE_DYNAMIC_PARTITIONS := true
PRODUCT_SHIPPING_API_LEVEL := 29
PRODUCT_COPY_FILES += device/allwinner/eros-p1/prebuilt/Image:kernel
