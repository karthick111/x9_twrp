#include <errno.h>
#include <fcntl.h>
#include <linux/uinput.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>

static int ufd = -1;
static int mouse_fd = -1;

// uinput has no feedback about Android's accelerated pointer position.
// Allow a full vertical traverse on the X9 before switching to wheel input.
enum { MOVE_INTERVAL_MS = 16, SCROLL_DELAY_MS = 900, SCROLL_INTERVAL_MS = 105 };

static long long now_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec * 1000LL + ts.tv_nsec / 1000000LL;
}

static void send_report(int fd, int type, int code, int value) {
    struct input_event report[] = {
        { .type = type, .code = code, .value = value },
        { .type = EV_SYN, .code = SYN_REPORT },
    };
    ssize_t n;
    do {
        n = write(fd, report, sizeof(report));
    } while (n < 0 && errno == EINTR);
    if (n != sizeof(report)) _exit(2);
}

static void send_key(int code, int value) {
    int fd = code == BTN_LEFT ? mouse_fd : ufd;
    send_report(fd, EV_KEY, code, value);
}

static int move_pointer(int code, int elapsed) {
    int vertical = code == 22 || code == 26;
    int sign = code == 22 || code == 81 ? -1 : 1;
    if (vertical && elapsed >= SCROLL_DELAY_MS) {
        send_report(mouse_fd, EV_REL, REL_WHEEL, -sign);
        return SCROLL_INTERVAL_MS;
    }
    // A short FE01 tap lasts about 200 ms. Keep it precise, then ramp up.
    int step = elapsed == 0 ? 12 : elapsed < 220 ? 2 :
               elapsed < 440 ? 2 + (elapsed - 220) / 10 : 24;
    send_report(mouse_fd, EV_REL, vertical ? REL_Y : REL_X, sign * step);
    return MOVE_INTERVAL_MS;
}

// Keep the keyboard registered across mode changes. Removing the last
// pointer device lets Android dispose of its cursor without an idle delay.
static void toggle_mouse(void) {
    if (mouse_fd >= 0) {
        ioctl(mouse_fd, UI_DEV_DESTROY);
        close(mouse_fd);
        mouse_fd = -1;
        return;
    }

    int fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK);
    if (fd < 0) return;
    struct uinput_user_dev mouse; memset(&mouse, 0, sizeof(mouse));
    snprintf(mouse.name, sizeof(mouse.name), "X9 IR Mouse");
    mouse.id.bustype = BUS_VIRTUAL;
    mouse.id.version = 1;
    if (ioctl(fd, UI_SET_EVBIT, EV_KEY) < 0 ||
        ioctl(fd, UI_SET_KEYBIT, BTN_LEFT) < 0 ||
        ioctl(fd, UI_SET_EVBIT, EV_REL) < 0 ||
        ioctl(fd, UI_SET_RELBIT, REL_X) < 0 ||
        ioctl(fd, UI_SET_RELBIT, REL_Y) < 0 ||
        ioctl(fd, UI_SET_RELBIT, REL_WHEEL) < 0 ||
        write(fd, &mouse, sizeof(mouse)) != sizeof(mouse) ||
        ioctl(fd, UI_DEV_CREATE) < 0) {
        close(fd);
        return;
    }
    mouse_fd = fd;
}

static int map_fe01_key(int scancode) {
    switch (scancode) {
        case 22:  return KEY_UP;
        case 26:  return KEY_DOWN;
        case 81:  return KEY_LEFT;
        case 80:  return KEY_RIGHT;
        case 19:  return KEY_ENTER;
        case 25:  return KEY_BACK;
        case 17:  return KEY_HOMEPAGE;
        case 76:  return KEY_MENU;
        case 64:  return KEY_POWER;
        case 24:  return KEY_VOLUMEUP;
        case 16:  return KEY_VOLUMEDOWN;
        case 65:  return KEY_MUTE;
        case 66:  return KEY_BACKSPACE;
        /* Stock customer_ir_fe01.kl uses 75/79 for previous/next.
         * Keep the earlier 85/84 aliases for existing X9 remotes. */
        case 75:  return KEY_PREVIOUSSONG;
        case 79:  return KEY_NEXTSONG;
        case 85:  return KEY_PREVIOUSSONG;
        case 90:  return KEY_PLAYPAUSE;
        case 82:  return KEY_STOPCD;
        case 84:  return KEY_NEXTSONG;
        case 1:   return KEY_0;
        case 78:  return KEY_1;
        case 13:  return KEY_2;
        case 12:  return KEY_3;
        case 74:  return KEY_4;
        case 9:   return KEY_5;
        case 8:   return KEY_6;
        case 70:  return KEY_7;
        case 5:   return KEY_8;
        case 4:   return KEY_9;
        case 94:  return KEY_PAGEUP;
        case 92:  return KEY_PAGEDOWN;
        case 15:  return KEY_APPSELECT;
        case 245: return KEY_SEARCH;
        case 242: return KEY_F1;
        case 241: return KEY_F2;
        default:  return -1;
    }
}

/* Stock multi_ir selects customer_ir_<address>.kl from the NEC address.
 * The X9 remote commonly reports FE01, while the stock shortcut profile is
 * FC03. Keep the existing FE01 mapping and translate the stock FC03
 * Netflix/YouTube keys to the F1/F2 events used by the TV launcher/Key Mapper.
 */
static int map_stock_key(int address, int scancode) {
    if (address == 0xfc03) {
        switch (scancode) {
            case 2:  return KEY_F1; /* NETFLIX */
            case 30: return KEY_F2; /* YOUTUBE */
            case 25: return KEY_HOMEPAGE;
            case 5:  return KEY_BACK;
            case 9:  return KEY_UP;
            case 1:  return KEY_DOWN;
            case 10: return KEY_LEFT;
            case 8:  return KEY_RIGHT;
            case 11: return KEY_ENTER;
            case 13: return KEY_F3; /* MOUSE */
            case 17: return KEY_VOLUMEUP;
            case 21: return KEY_VOLUMEDOWN;
            case 31: return KEY_MUTE;
            case 29: return KEY_POWER;
            default: return -1;
        }
    }
    return map_fe01_key(scancode);
}

static int supported_address(int address) {
    switch (address) {
        case 0xfc01: case 0xdf00: case 0x7f80: case 0x9f00:
        case 0x4cb3: case 0xff00: case 0xdde2: case 0xbc00:
        case 0x4040: case 0xfc03: case 0xfe01:
            return 1;
        default:
            return 0;
    }
}

static int is_direction(int code) {
    return code == 22 || code == 26 || code == 81 || code == 80;
}

static int open_sunxi_ir(void) {
    for (int retry = 0; retry < 20; retry++) {
        for (int i = 0; i < 32; i++) {
            char path[64], name[128] = {0};
            snprintf(path, sizeof(path), "/dev/input/event%d", i);
            int fd = open(path, O_RDONLY | O_NONBLOCK);
            if (fd < 0) continue;
            if (ioctl(fd, EVIOCGNAME(sizeof(name)), name) >= 0 &&
                strcmp(name, "sunxi-ir") == 0) {
                return fd;
            }
            close(fd);
        }
        sleep(1);
    }
    return -1;
}

int main(void) {
    int ir_fd = open_sunxi_ir();
    if (ir_fd < 0) return 1;

    ufd = open("/dev/uinput", O_WRONLY | O_NONBLOCK);
    if (ufd < 0) return 2;

    ioctl(ufd, UI_SET_EVBIT, EV_KEY);
    static const int keys[] = {
        KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ENTER,
        KEY_BACK, KEY_HOMEPAGE, KEY_MENU, KEY_POWER,
        KEY_VOLUMEUP, KEY_VOLUMEDOWN, KEY_MUTE, KEY_BACKSPACE,
        KEY_PREVIOUSSONG, KEY_PLAYPAUSE, KEY_STOPCD, KEY_NEXTSONG,
        KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9,
        KEY_PAGEUP, KEY_PAGEDOWN, KEY_APPSELECT,
        KEY_SEARCH, KEY_F1, KEY_F2,
    };
    for (size_t i = 0; i < sizeof(keys) / sizeof(keys[0]); i++) {
        ioctl(ufd, UI_SET_KEYBIT, keys[i]);
    }

    struct uinput_user_dev udev;
    memset(&udev, 0, sizeof(udev));
    snprintf(udev.name, UINPUT_MAX_NAME_SIZE, "X9 IR Remote");
    udev.id.bustype = BUS_VIRTUAL;
    udev.id.version = 1;
    if (write(ufd, &udev, sizeof(udev)) != sizeof(udev)) return 3;
    if (ioctl(ufd, UI_DEV_CREATE) < 0) return 4;

    int held_scancode = -1;
    int active_key = -1;
    long long release_at = 0;
    long long motion_start = 0, next_motion = 0;
    struct pollfd pfd = { .fd = ir_fd, .events = POLLIN };

    for (;;) {
        int timeout = -1;
        if (held_scancode >= 0) {
            long long now = now_ms();
            timeout = (int)(release_at - now);
            if (timeout <= 0) {
                if (active_key >= 0) send_key(active_key, 0);
                held_scancode = active_key = -1;
                continue;
            }
            if (mouse_fd >= 0 && is_direction(held_scancode) && next_motion < release_at)
                timeout = next_motion > now ? (int)(next_motion - now) : 0;
        }

        int ret = poll(&pfd, 1, timeout);
        if (ret < 0 && errno == EINTR) continue;
        if (ret < 0) break;

        if (ret > 0) {
            struct input_event ev;
            if (read(ir_fd, &ev, sizeof(ev)) != sizeof(ev)) break;
            if (ev.type != EV_MSC || ev.code != MSC_SCAN ||
                !supported_address((ev.value >> 8) & 0xffff)) {
                continue;
            }
            int address = (ev.value >> 8) & 0xffff;
            int code = ev.value & 0xff;
            int state = ((unsigned int)ev.value) >> 24;

            if (state == 0) {
                if (code != held_scancode) continue;
                if (active_key >= 0) {
                    send_key(active_key, 0);
                    active_key = -1;
                }
                held_scancode = -1;
                continue;
            }
            // sunxi-ir sends one down and one up for a sustained press.
            // Keep the D-pad down for Android's native repeat. Bound lost
            // releases, retaining the shorter guard for one-shot keys.
            int guard_ms = is_direction(code) || (mouse_fd >= 0 && code == 19)
                               ? 10000 : 300;
            if (code == held_scancode && (state == 1 || state == 2)) {
                release_at = now_ms() + guard_ms;
                continue;
            }
            if (state != 1) continue;

            if (active_key >= 0) {
                send_key(active_key, 0);
                active_key = -1;
            }

            held_scancode = code;
            release_at = now_ms() + guard_ms;
            if (code == 0 || (address == 0xfc03 && code == 13)) {
                toggle_mouse();
                continue;
            }

            if (mouse_fd >= 0) {
                if (is_direction(code)) {
                    motion_start = now_ms();
                    next_motion = motion_start + move_pointer(code, 0);
                    continue;
                }
                if (code == 19) {
                    active_key = BTN_LEFT;
                    send_key(BTN_LEFT, 1);
                    continue;
                }
            }

            int k = map_stock_key(address, code);
            if (k >= 0) {
                active_key = k;
                send_key(k, 1);
            }
        } else if (mouse_fd >= 0 && is_direction(held_scancode)) {
            long long now = now_ms();
            if (now >= next_motion && now < release_at)
                next_motion = now + move_pointer(held_scancode, (int)(now - motion_start));
        }
    }
    return 0;
}
