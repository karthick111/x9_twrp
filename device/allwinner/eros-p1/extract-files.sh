#!/bin/bash
#
# Copyright (C) 2016 The CyanogenMod Project
# Copyright (C) 2017-2020 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

set -e

DEVICE=eros-p1
VENDOR=allwinner

# Load extract_utils and do some sanity checks
MY_DIR="${BASH_SOURCE%/*}"
if [[ ! -d "${MY_DIR}" ]]; then MY_DIR="${PWD}"; fi

ANDROID_ROOT="${MY_DIR}/../../.."

HELPER="${ANDROID_ROOT}/tools/extract-utils/extract_utils.sh"
if [ ! -f "${HELPER}" ]; then
    echo "Unable to find helper script at ${HELPER}"
    exit 1
fi
source "${HELPER}"

function blob_fixup() {
    case "${1}" in
        vendor/etc/init/android.supplicant@2.5-optee.rc)
            # Some boards have no secure-world endpoint. Avoid a restart loop.
            if ! grep -q '^[[:space:]]*oneshot' "${2}"; then
                sed -i '/^service optee /a\    oneshot' "${2}"
            fi
            ;;
        vendor/bin/hw/android.hardware.wifi@1.0-service-lazy)
            local patched=61c6df565b4f2833bd690c3cfe5ca5e4d6a84543668a07d5f0159904f6daddd3
            case "$(sha256sum "${2}" | cut -d ' ' -f1)" in
                "$patched") return 0 ;;
                78e40495a69f53057cc5638f678e6a58de85fd697af336fea7bc85c98cdc53af)
                    # Keep the DT_NEEDED entry the same length.
                    LC_ALL=C sed -bi 's/libwifi-hal\.so/libwifi-x9s.so/g' "${2}"
                    echo "$patched  ${2}" | sha256sum -c - >/dev/null
                    ;;
                *)
                    echo "Unexpected X9 Wi-Fi service. Check its DT_NEEDED entries." >&2
                    return 1
                    ;;
            esac
            ;;
    esac
}

# Default to sanitizing the vendor folder before extraction
CLEAN_VENDOR=true

SECTION=
KANG=

while [ "${#}" -gt 0 ]; do
    case "${1}" in
        -n | --no-cleanup )
                CLEAN_VENDOR=false
                ;;
        -k | --kang )
                KANG="--kang"
                ;;
        -s | --section )
                SECTION="${2}"; shift
                CLEAN_VENDOR=false
                ;;
        * )
                SRC="${1}"
                ;;
    esac
    shift
done

if [ -z "${SRC}" ]; then
    SRC="adb"
fi

# Initialize the helper
setup_vendor "${DEVICE}" "${VENDOR}" "${ANDROID_ROOT}" false "${CLEAN_VENDOR}"

extract "${MY_DIR}/proprietary-files.txt" "${SRC}" "${KANG}" --section "${SECTION}"

"${MY_DIR}/setup-makefiles.sh"
