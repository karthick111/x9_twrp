#include <cutils/properties.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static const char *kMarginProp = "persist.disp.margin.hdmi";

static void usage(const char *name) {
    fprintf(stderr, "usage: %s get | set <left> <right> <top> <bottom>\n", name);
}

int main(int argc, char **argv) {
    if (argc == 2 && !strcmp(argv[1], "get")) {
        char val[PROPERTY_VALUE_MAX] = {0};
        if (property_get(kMarginProp, val, "100,100,100,100") <= 0) {
            return 1;
        }
        unsigned int l = 100, r = 100, t = 100, b = 100;
        if (sscanf(val, "%u,%u,%u,%u", &l, &r, &t, &b) != 4) {
            fprintf(stderr, "invalid margin value: %s\n", val);
            return 1;
        }
        printf("%u %u %u %u\n", l, r, t, b);
        return 0;
    }

    if (argc == 6 && !strcmp(argv[1], "set")) {
        unsigned long l = strtoul(argv[2], nullptr, 10);
        unsigned long r = strtoul(argv[3], nullptr, 10);
        unsigned long t = strtoul(argv[4], nullptr, 10);
        unsigned long b = strtoul(argv[5], nullptr, 10);
        if (l > 100 || r > 100 || t > 100 || b > 100) {
            fprintf(stderr, "margin values must be 0..100\n");
            return 2;
        }
        char val[PROPERTY_VALUE_MAX];
        snprintf(val, sizeof(val), "%lu,%lu,%lu,%lu", l, r, t, b);
        return property_set(kMarginProp, val) == 0 ? 0 : 1;
    }

    usage(argv[0]);
    return 2;
}
