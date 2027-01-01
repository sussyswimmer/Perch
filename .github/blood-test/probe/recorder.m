// Temporary: loaded into Perch; writes down every event, every turn of a window and every place watched.
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
static FILE *out;
static NSEvent *(*real_next)(id, SEL, NSEventMask, NSDate *, NSRunLoopMode, BOOL);
static void (*real_ignore)(id, SEL, BOOL);
static void (*real_area)(id, SEL, NSTrackingArea *);
static double now(void) { return NSProcessInfo.processInfo.systemUptime; }
static NSEvent *next(id me, SEL c, NSEventMask mask, NSDate *until, NSRunLoopMode mode, BOOL take) {
    static long calls; if (calls++ == 0) fprintf(out, "%.3f first look for events by %s\n", now(), object_getClassName(me));
    NSEvent *e = real_next(me, c, mask, until, mode, take);
    if (e && take) fprintf(out, "%.3f type %lu window %ld %s active %d at %.0f %.0f\n", now(), (unsigned long)e.type, (long)e.windowNumber,
        e.window.className.UTF8String ?: "-", NSApp.active, NSEvent.mouseLocation.x, NSEvent.mouseLocation.y);
    return e;
}
static void ignore(NSWindow *me, SEL c, BOOL on) {
    BOOL was = me.ignoresMouseEvents; real_ignore(me, c, on);
    fprintf(out, "%.3f window %ld turned %d -> %d\n", now(), (long)me.windowNumber, was, on);
}
static void area(NSView *me, SEL c, NSTrackingArea *a) {
    real_area(me, c, a); NSRect r = a.rect, f = me.window.frame;
    fprintf(out, "%.3f watches %s options %lx rect %.0f %.0f %.0fx%.0f in window %ld at %.0f %.0f %.0fx%.0f alpha %.2f\n", now(), me.className.UTF8String,
        (unsigned long)a.options, r.origin.x, r.origin.y, r.size.width, r.size.height, (long)me.window.windowNumber, f.origin.x, f.origin.y, f.size.width, f.size.height, me.window.alphaValue);
}
static void *swap(Class k, SEL s, void *to) { return (void *)method_setImplementation(class_getInstanceMethod(k, s), to); }
__attribute__((constructor)) static void begin(void) {
    const char *to = getenv("PERCH_TRACE"); if (!to || !(out = fopen(to, "w"))) return;
    setvbuf(out, NULL, _IOLBF, 0);
    real_next = swap(NSApplication.class, @selector(nextEventMatchingMask:untilDate:inMode:dequeue:), next);
    real_ignore = swap(NSWindow.class, @selector(setIgnoresMouseEvents:), ignore);
    real_area = swap(NSView.class, @selector(addTrackingArea:), area);
}
