// Temporary: loaded into Perch for this test only. For a moment it keeps every change of a modifier from Perch's taps, as when macOS leaves a tap out: the change goes on its way, Perch is not shown it. Afterwards Perch hears of it from macOS's own notice, or not. It can also keep Perch's main thread busy, and say that another user took over.
#include <ApplicationServices/ApplicationServices.h>
#include <dispatch/dispatch.h>
#include <objc/message.h>
#include <objc/runtime.h>
#include <signal.h>
#include <stdatomic.h>
#include <stdio.h>
#include <string.h>
#include <sys/time.h>
#include <unistd.h>
static struct tap { CFMachPortRef port; CGEventTapCallBack call; void *info; } taps[128];
static atomic_int count, open_, kept;
static dispatch_source_t off, on, more;
static double now(void) { struct timeval t; gettimeofday(&t, NULL); return t.tv_sec + t.tv_usec / 1e6; }
static void put(const char *kind, const char *text) {
    char name[96], next[104]; snprintf(name, sizeof name, "/tmp/gap%s-%d", kind, getpid()); snprintf(next, sizeof next, "%s.new", name);
    FILE *f = fopen(next, "w"); if (!f) return; fputs(text, f); fclose(f); rename(next, name);
}
static void say(const char *form, int a, int b) { char s[64]; snprintf(s, sizeof s, form, a, b); put("", s); }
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
static id center(void) {
    id ws = ((id (*)(id, SEL))objc_msgSend)((id)objc_getClass("NSWorkspace"), sel_registerName("sharedWorkspace"));
    return ((id (*)(id, SEL))objc_msgSend)(ws, sel_registerName("notificationCenter"));
}
static void act(void) {
    char what[64] = ""; FILE *f = fopen("/tmp/gap-do", "r"); if (f) { fgets(what, sizeof what, f); fclose(f); }
    int ms = 0;
    if (sscanf(what, "busy %d", &ms) == 1) dispatch_async(dispatch_get_main_queue(), ^{
        char s[96]; double from = now(); snprintf(s, sizeof s, "busy %.3f\n", from); put("-busy", s); usleep(ms * 1000);
        snprintf(s, sizeof s, "busy %.3f to %.3f\n", from, now()); put("-busy", s);
    });
    else if (!strncmp(what, "away", 4)) dispatch_async(dispatch_get_main_queue(), ^{
        ((void (*)(id, SEL, id, id))objc_msgSend)(center(), sel_registerName("postNotificationName:object:"), (id)CFSTR("NSWorkspaceSessionDidResignActiveNotification"), NULL); put("-away", "away\n");
    });
}
static void heard(CFNotificationCenterRef c, void *o, CFNotificationName name, const void *x, CFDictionaryRef i) {
    char s[128] = ""; CFStringGetCString(name, s, sizeof s, kCFStringEncodingUTF8);
    char file[64]; snprintf(file, sizeof file, "/tmp/gap-news-%d", getpid()); FILE *f = fopen(file, "a"); if (f) { fprintf(f, "%.3f %s\n", now(), s); fclose(f); }
}
__attribute__((constructor)) static void begin(void) {
    signal(SIGUSR1, SIG_IGN); signal(SIGUSR2, SIG_IGN); signal(SIGWINCH, SIG_IGN);
    dispatch_queue_t q = dispatch_queue_create("gap", NULL);
    off = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGUSR1, 0, q); on = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGUSR2, 0, q); more = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGWINCH, 0, q);
    dispatch_source_set_event_handler(off, ^{ kept = 0; open_ = 1; say("open\n", 0, 0); });
    dispatch_source_set_event_handler(on, ^{
        int tell = access("/tmp/gap-tell", F_OK) == 0, told = 0; CGEventRef e = CGEventCreate(NULL); open_ = 0;
        for (int i = 0; tell && i < count; i++) if (CFMachPortIsValid(taps[i].port)) { taps[i].call(NULL, kCGEventTapDisabledByTimeout, e, taps[i].info); told++; }
        CFRelease(e); say("closed %d kept %d told\n", kept, told);
    });
    dispatch_source_set_event_handler(more, ^{ act(); });
    dispatch_resume(off); dispatch_resume(on); dispatch_resume(more); say("taps %d\n", 0, 0);
    // What macOS itself tells an app when the screen locks or another user takes over.
    dispatch_async(dispatch_get_main_queue(), ^{
        CFNotificationCenterAddObserver(CFNotificationCenterGetDistributedCenter(), NULL, heard, CFSTR("com.apple.screenIsLocked"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        ((id (*)(id, SEL, id, id, id, id))objc_msgSend)(center(), sel_registerName("addObserverForName:object:queue:usingBlock:"), (id)CFSTR("NSWorkspaceSessionDidResignActiveNotification"), NULL, NULL, (id)(void *)^(id note) { heard(NULL, NULL, CFSTR("another user took over"), NULL, NULL); });
    });
}
