// Temporary: writes down which mouse events reach Perch, and tries cures for the ones that do not.
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
static FILE *out;
static int variant;
static NSEvent *(*real_next)(id, SEL, NSEventMask, NSDate *, NSRunLoopMode, BOOL);
static void (*real_ignore)(id, SEL, BOOL);
static void again(NSView *v) { [v updateTrackingAreas]; for (NSView *w in v.subviews) again(w); }

static NSEvent *next(id me, SEL c, NSEventMask mask, NSDate *until, NSRunLoopMode mode, BOOL take) {
    NSEvent *e = real_next(me, c, mask, until, mode, take);
    if (!e || !take || !(NSEventMaskFromType(e.type) & (NSEventMaskMouseMoved | NSEventMaskLeftMouseDragged | NSEventMaskMouseEntered |
        NSEventMaskMouseExited | NSEventMaskLeftMouseDown | NSEventMaskLeftMouseUp))) return e;
    fprintf(out, "%.3f type %lu window %ld %s ignoring %d moves %d active %d at %.0f %.0f\n", e.timestamp, (unsigned long)e.type,
        (long)e.windowNumber, e.window.className.UTF8String ?: "-", e.window.ignoresMouseEvents, e.window.acceptsMouseMovedEvents, NSApp.active,
        NSEvent.mouseLocation.x, NSEvent.mouseLocation.y);
    return e;
}

static void ignore(NSWindow *me, SEL c, BOOL on) {
    BOOL was = me.ignoresMouseEvents;
    real_ignore(me, c, variant == 3 ? NO : on);
    fprintf(out, "%.3f window %ld ignoring %d -> %d\n", NSProcessInfo.processInfo.systemUptime, (long)me.windowNumber, was, on);
    if (!was || on) return;
    if (variant == 1) again(me.contentView);
    if (variant == 2) { me.acceptsMouseMovedEvents = NO; me.acceptsMouseMovedEvents = YES; }
}

__attribute__((constructor)) static void begin(void) {
    const char *to = getenv("PERCH_TRACE");
    if (!to || !(out = fopen(to, "w"))) return;
    setvbuf(out, NULL, _IOLBF, 0);
    variant = atoi(getenv("PERCH_TRACE_VARIANT") ?: "0");
    Method n = class_getInstanceMethod(NSApplication.class, @selector(nextEventMatchingMask:untilDate:inMode:dequeue:));
    real_next = (void *)method_setImplementation(n, (IMP)next);
    Method i = class_getInstanceMethod(NSWindow.class, @selector(setIgnoresMouseEvents:));
    real_ignore = (void *)method_setImplementation(i, (IMP)ignore);
}
