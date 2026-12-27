// Temporary: loaded into Perch for this test only. For a moment it keeps every change of a modifier from Perch's taps, as when macOS leaves a tap out: the change goes on its way, Perch is not shown it. Afterwards Perch hears of it from macOS's own notice, or not.
#include <ApplicationServices/ApplicationServices.h>
#include <dispatch/dispatch.h>
#include <signal.h>
#include <stdarg.h>
#include <stdatomic.h>
#include <stdio.h>
#include <unistd.h>
static struct tap { CFMachPortRef port; CGEventTapCallBack call; void *info; } taps[128];
static atomic_int count, open_, kept;
static dispatch_source_t off, on;
static void say(const char *form, int a, int b) {
    char name[64], next[72]; snprintf(name, sizeof name, "/tmp/gap-%d", getpid()); snprintf(next, sizeof next, "%s.new", name);
    FILE *f = fopen(next, "w"); if (!f) return; fprintf(f, form, a, b); fclose(f); rename(next, name);
}
static CGEventRef shown(CGEventTapProxy proxy, CGEventType type, CGEventRef event, void *mine) {
    struct tap *t = mine;
    if (open_ && type == kCGEventFlagsChanged) { kept++; return event; }
    return t->call(proxy, type, event, t->info);
}
static CFMachPortRef made(CGEventTapLocation place, CGEventTapPlacement at, CGEventTapOptions options, CGEventMask mask, CGEventTapCallBack call, void *info) {
    if (!(mask & CGEventMaskBit(kCGEventFlagsChanged)) || count >= 128) return CGEventTapCreate(place, at, options, mask, call, info);
    struct tap *t = &taps[count]; t->call = call; t->info = info;
    CFMachPortRef port = CGEventTapCreate(place, at, options, mask, shown, t);
    if (port) { CFRetain(port); t->port = port; count++; say("taps %d\n", count, 0); }
    return port;
}
__attribute__((used)) static struct { const void *new_, *old; } swap[] __attribute__((section("__DATA,__interpose"))) = { { (const void *)made, (const void *)CGEventTapCreate } };
__attribute__((constructor)) static void begin(void) {
    signal(SIGUSR1, SIG_IGN); signal(SIGUSR2, SIG_IGN);
    dispatch_queue_t q = dispatch_queue_create("gap", NULL);
    off = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGUSR1, 0, q); on = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGUSR2, 0, q);
    dispatch_source_set_event_handler(off, ^{ kept = 0; open_ = 1; say("open\n", 0, 0); });
    dispatch_source_set_event_handler(on, ^{
        int tell = access("/tmp/gap-tell", F_OK) == 0, told = 0; CGEventRef e = CGEventCreate(NULL); open_ = 0;
        for (int i = 0; tell && i < count; i++) if (CFMachPortIsValid(taps[i].port)) { taps[i].call(NULL, kCGEventTapDisabledByTimeout, e, taps[i].info); told++; }
        CFRelease(e); say("closed %d kept %d told\n", kept, told);
    });
    dispatch_resume(off); dispatch_resume(on); say("taps %d\n", 0, 0);
}
