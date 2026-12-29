#pragma once

#include <cstdint>
#include <functional>
#include <string>

#include <hidl/HidlSupport.h>
#include <hidl/Status.h>
#include <utils/RefBase.h>

namespace vendor {
namespace display {
namespace config {
namespace V1_0 {

// ABI-compatible subset of the OEM HIDL type used by the X9 display HAL.
// The complete interface is proprietary, but the stock client library exports
// these two margin methods and the service lookup entry point.
struct ScreenMargin {
    int32_t left;
    int32_t right;
    int32_t top;
    int32_t bottom;
};

static_assert(sizeof(ScreenMargin) == 16, "unexpected OEM ScreenMargin layout");

class IDisplayConfig : public ::android::RefBase {
public:
    static ::android::sp<IDisplayConfig> getService(
            const std::string &serviceName = "default", bool getStub = false);
};

class BpHwDisplayConfig : public IDisplayConfig {
public:
    ::android::hardware::Return<void> getScreenMargin(
            int32_t display, std::function<void(const ScreenMargin &)> callback);
    ::android::hardware::Return<void> setScreenMargin(
            int32_t display, const ScreenMargin &margin);
};

}  // namespace V1_0
}  // namespace config
}  // namespace display
}  // namespace vendor
