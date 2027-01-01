// Temporary: loaded into the test build of Perch on a throwaway Mac. Writes down every mouse event
// the app takes from its queue, and can leave out one part of the click-through at a time.
#import <AppKit/AppKit.h>
#import <objc/runtime.h>

static IMP next_was, turn_was, left_was, global_was, local_was, end_was;
static BOOL without(const char *what) { const char *v = getenv("SPY_WITHOUT"); return v && strstr(v, what); }

static NSEvent *next(id me, SEL c, NSEventMask m, NSDate *d, NSRunLoopMode mode, BOOL take) {
    NSEvent *e = ((NSEvent *(*)(id, SEL, NSEventMask, NSDate *, NSRunLoopMode, BOOL))next_was)(me, c, m, d, mode, take);
    if (e && take && ((1ull << e.type) & (NSEventMaskLeftMouseDown | NSEventMaskLeftMouseUp | NSEventMaskRightMouseDown | NSEventMaskRightMouseUp | NSEventMaskMouseMoved | NSEventMaskLeftMouseDragged | NSEventMaskMouseEntered | NSEventMaskMouseExited))) {
        NSPoint at = NSEvent.mouseLocation;
        NSPoint in = e.locationInWindow;
        fprintf(stderr, "spy event %lu window %ld (%s) in %.0f,%.0f pointer %.0f,%.0f would hit %ld\n", (unsigned long)e.type, (long)e.windowNumber, e.window ? class_getName([e.window class]) : "none", in.x, in.y, at.x, at.y, (long)[NSWindow windowNumberAtPoint:at belowWindowWithWindowNumber:0]);
    }
    return e;
}
static void turn(id me, SEL c, BOOL on) {
    fprintf(stderr, "spy turn %d window %ld\n", on, (long)[me windowNumber]);
    if (!without("turn")) ((void (*)(id, SEL, BOOL))turn_was)(me, c, on);
}
static void left(id me, SEL c, NSEvent *e) {
    fprintf(stderr, "spy left, %s\n", e ? "from macOS" : "from Perch");
    if (e || !without("left")) ((void (*)(id, SEL, NSEvent *))left_was)(me, c, e);
}
static id dummy;
static id global(id me, SEL c, NSEventMask m, id block) {
    fprintf(stderr, "spy global monitor %llx\n", m);
    return without("global") ? dummy : ((id (*)(id, SEL, NSEventMask, id))global_was)(me, c, m, block);
}
static id local(id me, SEL c, NSEventMask m, id block) {
    fprintf(stderr, "spy local monitor %llx\n", m);
    return without("local") ? dummy : ((id (*)(id, SEL, NSEventMask, id))local_was)(me, c, m, block);
}
static void end(id me, SEL c, id one) { if (one != dummy) ((void (*)(id, SEL, id))end_was)(me, c, one); }

static IMP swap(Class k, SEL s, IMP with) { return method_setImplementation(class_getInstanceMethod(k, s), with); }
static IMP swap_own(Class k, SEL s, IMP with) { return method_setImplementation(class_getClassMethod(k, s), with); }

__attribute__((constructor)) static void begin(void) {
    setvbuf(stderr, NULL, _IOLBF, 0);
    dummy = [NSObject new];
    next_was = swap([NSApplication class], @selector(nextEventMatchingMask:untilDate:inMode:dequeue:), (IMP)next);
    turn_was = swap([NSWindow class], @selector(setIgnoresMouseEvents:), (IMP)turn);
    global_was = swap_own([NSEvent class], @selector(addGlobalMonitorForEventsMatchingMask:handler:), (IMP)global);
    local_was = swap_own([NSEvent class], @selector(addLocalMonitorForEventsMatchingMask:handler:), (IMP)local);
    end_was = swap_own([NSEvent class], @selector(removeMonitor:), (IMP)end);
    Class v = NSClassFromString(@"UiMetalView");
    fprintf(stderr, "spy in, view %s, without %s\n", v ? "found" : "MISSING", getenv("SPY_WITHOUT") ?: "nothing");
    if (v) left_was = swap(v, @selector(mouseExited:), (IMP)left);
}
