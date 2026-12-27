// Temporary: a keyboard that exists only in this Mac, so a key can be held as on a real one. Also posts by way of the kernel.
// board run FIFO : reads lines "MODIFIERS FN KEY" (hex) and hands them on as reports. board post TYPE CODE FLAGS (hex)
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/hidsystem/IOHIDLib.h>
#include <IOKit/hidsystem/IOHIDParameter.h>
#include <IOKit/hidsystem/IOLLEvent.h>
#include <dlfcn.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
static const uint8_t shape[] = {
    0x05, 0x01, 0x09, 0x06, 0xA1, 0x01,
    0x05, 0x07, 0x19, 0xE0, 0x29, 0xE7, 0x15, 0x00, 0x25, 0x01, 0x75, 0x01, 0x95, 0x08, 0x81, 0x02,
    0x05, 0xFF, 0x09, 0x03, 0x95, 0x01, 0x81, 0x02, 0x95, 0x07, 0x81, 0x03,
    0x05, 0x07, 0x19, 0x00, 0x2A, 0xFF, 0x00, 0x15, 0x00, 0x26, 0xFF, 0x00, 0x75, 0x08, 0x95, 0x05, 0x81, 0x00,
    0xC0 };
static void number(CFMutableDictionaryRef d, CFStringRef k, int v) { CFNumberRef n = CFNumberCreate(NULL, kCFNumberIntType, &v); CFDictionarySetValue(d, k, n); CFRelease(n); }
typedef void *(*Make)(CFAllocatorRef, CFDictionaryRef, uint32_t);
typedef void *(*MakeOld)(CFAllocatorRef, CFDictionaryRef);
typedef int (*Give)(void *, const uint8_t *, CFIndex);
static int run(const char *path) {
    CFMutableDictionaryRef d = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFDataRef r = CFDataCreate(NULL, shape, sizeof shape);
    CFDictionarySetValue(d, CFSTR("ReportDescriptor"), r);
    number(d, CFSTR("VendorID"), 0x05AC); number(d, CFSTR("ProductID"), 0x0250); number(d, CFSTR("VersionNumber"), 0x74); number(d, CFSTR("CountryCode"), 33);
    number(d, CFSTR("PrimaryUsagePage"), 1); number(d, CFSTR("PrimaryUsage"), 6); number(d, CFSTR("LocationID"), 0x7A7A7A7A);
    CFDictionarySetValue(d, CFSTR("Product"), CFSTR("Test Keyboard")); CFDictionarySetValue(d, CFSTR("Manufacturer"), CFSTR("Test")); CFDictionarySetValue(d, CFSTR("SerialNumber"), CFSTR("T1")); CFDictionarySetValue(d, CFSTR("Transport"), CFSTR("USB"));
    Make make = (Make)dlsym(RTLD_DEFAULT, "IOHIDUserDeviceCreateWithProperties"); MakeOld old = (MakeOld)dlsym(RTLD_DEFAULT, "IOHIDUserDeviceCreate"); Give give = (Give)dlsym(RTLD_DEFAULT, "IOHIDUserDeviceHandleReport");
    printf("calls: %d %d %d\n", make != NULL, old != NULL, give != NULL);
    void *board = make ? make(NULL, d, 0) : NULL;
    if (!board && old) board = old(NULL, d);
    if (!board || !give) { printf("no keyboard\n"); return 1; }
    uint8_t none[7] = {0}; printf("ready %x\n", give(board, none, 7)); fflush(stdout);
    int f = open(path, O_RDWR); FILE *in = fdopen(f, "r"); char line[64];
    while (in && fgets(line, sizeof line, in)) {
        unsigned m = 0, fn = 0, k = 0; if (sscanf(line, "%x %x %x", &m, &fn, &k) < 1) continue;
        uint8_t report[7] = {(uint8_t)m, (uint8_t)(fn ? 1 : 0), (uint8_t)k, 0, 0, 0, 0};
        int e = give(board, report, 7); if (e) { printf("report %x\n", e); fflush(stdout); }
    }
    return 0;
}
int main(int n, char **a) {
    if (n > 2 && !strcmp(a[1], "run")) return run(a[2]);
    if (n > 4 && !strcmp(a[1], "post")) {
        io_connect_t c = 0; io_service_t s = IOServiceGetMatchingService(0, IOServiceMatching("IOHIDSystem"));
        kern_return_t o = IOServiceOpen(s, mach_task_self(), 1, &c);
        NXEventData e; memset(&e, 0, sizeof e); e.key.keyCode = (uint16_t)atoi(a[3]); IOGPoint p = {0, 0};
        kern_return_t r = o ? o : IOHIDPostEvent(c, (UInt32)atoi(a[2]), p, &e, kNXEventDataVersion, (IOOptionBits)strtoul(a[4], NULL, 16), 1);
        if (r) printf("kernel says %x\n", r);
        return r != 0;
    }
    return 2;
}
