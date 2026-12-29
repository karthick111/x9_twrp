// SPDX-License-Identifier: Apache-2.0
#include "driver_tool.h"
#include <android/log.h>
#include <dlfcn.h>
#include <net/if.h>
#include <unistd.h>

namespace android {
namespace wifi_hal {
const int DriverTool::kFirmwareModeSta = 0;
const int DriverTool::kFirmwareModeAp = 1;
const int DriverTool::kFirmwareModeP2p = 2;

bool DriverTool::IsDriverLoaded() {
    return if_nametoindex("wlan0") != 0;
}

bool DriverTool::LoadDriver() {
    // SDIO probe can finish after the lazy HAL starts.
    for (int i = 0; i < 50; ++i) {
        if (IsDriverLoaded()) return true;
        usleep(100000);
    }
    __android_log_print(ANDROID_LOG_ERROR, "X9Wifi", "wlan0 did not appear");
    return false;
}

bool DriverTool::UnloadDriver() {
    // The built-in driver stays registered across framework Wi-Fi toggles.
    return true;
}

// SeekWave uses the same firmware for station, AP and P2P.
bool DriverTool::IsFirmwareModeChangeNeeded(int) { return false; }
bool DriverTool::ChangeFirmwareMode(int) { return true; }
}  // namespace wifi_hal
}  // namespace android

// The vendor service owns the legacy function table. Pass it through intact.
extern "C" int init_wifi_vendor_hal_func_table(void* table) {
    using Init = int (*)(void*);
    // Retain the library while the service holds its callbacks.
    static void* backend = dlopen("libwifi-hal-skw.so", RTLD_NOW | RTLD_LOCAL);
    static Init init = backend ? reinterpret_cast<Init>(
        dlsym(backend, "init_wifi_vendor_hal_func_table")) : nullptr;
    if (!init || !table) {
        __android_log_print(ANDROID_LOG_ERROR, "X9Wifi", "SeekWave backend unavailable");
        return -1;
    }
    return init(table);
}
