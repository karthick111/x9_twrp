#!/bin/bash
# LineageOS 17.1 (Android 10) Build Script for X9 (eros-p1)

set -e

echo "=== Setting up LineageOS 17.1 Environment ==="
source build/envsetup.sh

echo "=== Lunching target: lineage_eros_p1-userdebug ==="
lunch lineage_eros_p1-userdebug

echo "=== Building LineageOS (bacon) ==="
mka bacon -j$(nproc)
