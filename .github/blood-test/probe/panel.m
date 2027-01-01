// Temporary: a plain panel that stays behind other apps and writes down which mouse events it gets.
// panel MODE X Y W H LOG, top left corner. Modes: plain, turned (away until the pointer comes), nets (turned, with a window below).
#import <AppKit/AppKit.h>
static FILE *out;
static NSPanel *panel;
static void say(NSString *s) { fprintf(out, "%.3f %s\n", NSProcessInfo.processInfo.systemUptime, s.UTF8String); }
@interface Pad : NSView @end
@implementation Pad
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    for (NSTrackingArea *a in self.trackingAreas.copy) [self removeTrackingArea:a];
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingMouseEnteredAndExited | NSTrackingMouseMoved |
        NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
}
- (void)mouseMoved:(NSEvent *)e { say(@"view moved"); }
- (void)mouseEntered:(NSEvent *)e { say(@"view entered"); }
- (void)mouseExited:(NSEvent *)e { say(@"view exited"); }
- (void)mouseDown:(NSEvent *)e { say(@"view down"); }
@end
static void look(void) {
    NSPoint p = NSEvent.mouseLocation; BOOL away = !NSPointInRect(p, panel.frame);
    if (away != panel.ignoresMouseEvents) { panel.ignoresMouseEvents = away; say(away ? @"turned away" : @"turned to the pointer"); }
}
static NSPanel *make(NSRect r) {
    NSPanel *p = [[NSPanel alloc] initWithContentRect:r styleMask:NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
    p.opaque = NO; p.backgroundColor = NSColor.clearColor; p.level = NSDockWindowLevel; p.hidesOnDeactivate = NO; p.hasShadow = NO; p.ignoresMouseEvents = NO;
    return p;
}
int main(int n, char **v) { @autoreleasepool {
    NSString *mode = @(v[1]); out = fopen(v[6], "w"); setvbuf(out, NULL, _IOLBF, 0);
    [NSApplication sharedApplication]; NSApp.activationPolicy = NSApplicationActivationPolicyAccessory; [NSApp finishLaunching];
    double H = NSScreen.screens[0].frame.size.height; NSRect r = NSMakeRect(atof(v[2]), H - atof(v[3]) - atof(v[5]), atof(v[4]), atof(v[5]));
    panel = make(r); panel.acceptsMouseMovedEvents = YES;
    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, r.size.width, r.size.height)]; panel.contentView = root;
    Pad *pad = [[Pad alloc] initWithFrame:root.bounds]; pad.wantsLayer = YES; pad.layer.backgroundColor = NSColor.orangeColor.CGColor; [root addSubview:pad];
    [panel orderFrontRegardless];
    if (![mode isEqual:@"plain"]) {
        NSResponder *hearer = [NSResponder new];
        [root addTrackingArea:[[NSTrackingArea alloc] initWithRect:root.bounds options:0x01 | 0x80 | 0x400 owner:hearer userInfo:nil]];
        CFRetain((__bridge CFTypeRef)hearer);
        [NSEvent addLocalMonitorForEventsMatchingMask:0x3EA | 1 << 25 handler:^(NSEvent *e) { look(); return e; }];
        if ([mode isEqual:@"nets"]) { NSPanel *net = make(r); net.contentView = [[NSView alloc] initWithFrame:root.bounds]; [panel addChildWindow:net ordered:NSWindowBelow]; }
        look();
    }
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:atof(getenv("PROBE_SECONDS") ?: "12")];
    while (end.timeIntervalSinceNow > 0) { @autoreleasepool {
        NSEvent *e = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate dateWithTimeIntervalSinceNow:0.1] inMode:NSDefaultRunLoopMode dequeue:YES];
        if (!e) continue;
        say([NSString stringWithFormat:@"type %lu window %ld active %d", e.type, e.windowNumber, NSApp.active]);
        [NSApp sendEvent:e];
    } }
} return 0; }
