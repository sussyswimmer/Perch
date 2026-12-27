// Temporary: loaded into Perch for this test only. It can leave out Perch's taps for a moment, as macOS does when it switches a tap off, and says so to them or not.
#include <ApplicationServices/ApplicationServices.h>
#include <dispatch/dispatch.h>
#include <signal.h>
#include <stdio.h>
#include <unistd.h>
static struct { CFMachPortRef port; CGEventTapCallBack call; void *info; } taps[128];
static int count = 0;
static dispatch_source_t off, on;
static CFMachPortRef made(CGEventTapLocation place, CGEventTapPlacement at, CGEventTapOptions options, CGEventMask mask, CGEventTapCallBack call, void *info) {
    CFMachPortRef port = CGEventTapCreate(place, at, options, mask, call, info);
    if (port && (mask & CGEventMaskBit(kCGEventFlagsChanged)) && count < 128) { CFRetain(port); taps[count].port = port; taps[count].call = call; taps[count].info = info; count++; }
    return port;
}
__attribute__((used)) static struct { const void *new_, *old; } swap[] __attribute__((section("__DATA,__interpose"))) = { { (const void *)made, (const void *)CGEventTapCreate } };
__attribute__((constructor)) static void begin(void) {
    signal(SIGUSR1, SIG_IGN); signal(SIGUSR2, SIG_IGN);
    dispatch_queue_t q = dispatch_queue_create("gap", NULL);
    off = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGUSR1, 0, q); on = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGUSR2, 0, q);
    dispatch_source_set_event_handler(off, ^{ for (int i = 0; i < count; i++) if (CFMachPortIsValid(taps[i].port)) CGEventTapEnable(taps[i].port, false); });
    dispatch_source_set_event_handler(on, ^{
        int tell = access("/tmp/gap-tell", F_OK) == 0; CGEventRef e = CGEventCreate(NULL);
        for (int i = 0; i < count; i++) if (CFMachPortIsValid(taps[i].port)) { if (tell) taps[i].call(NULL, kCGEventTapDisabledByTimeout, e, taps[i].info); else CGEventTapEnable(taps[i].port, true); }
        CFRelease(e);
    });
    dispatch_resume(off); dispatch_resume(on);
    char name[64]; snprintf(name, sizeof name, "/tmp/gap-%d", getpid()); FILE *f = fopen(name, "w"); if (f) fclose(f);
}
