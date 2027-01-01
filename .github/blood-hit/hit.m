// Temporary: asks the window server which window a click would reach, for each way of turning a
// clear window away from the mouse and back to it.
#import <AppKit/AppKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>

static id<MTLDevice> gpu;
static id<MTLCommandQueue> queue;

static void pump(double s) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:s];
    while ([end timeIntervalSinceNow] > 0) {
        @autoreleasepool {
            NSEvent *e = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate dateWithTimeIntervalSinceNow:0.02] inMode:NSDefaultRunLoopMode dequeue:YES];
            if (e) [NSApp sendEvent:e];
            [NSApp updateWindows];
        }
    }
}

@interface Metal : NSView @end
@implementation Metal
- (CALayer *)makeBackingLayer { return [CAMetalLayer layer]; }
- (BOOL)wantsUpdateLayer { return YES; }
@end

static void paint(CAMetalLayer *l, double alpha) {
    id<CAMetalDrawable> d = [l nextDrawable];
    if (!d) { printf("  no drawable\n"); return; }
    MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
    p.colorAttachments[0].texture = d.texture;
    p.colorAttachments[0].loadAction = MTLLoadActionClear;
    p.colorAttachments[0].storeAction = MTLStoreActionStore;
    p.colorAttachments[0].clearColor = MTLClearColorMake(0.2 * alpha, 0.2 * alpha, 0.2 * alpha, alpha);
    id<MTLCommandBuffer> b = [queue commandBuffer];
    [[b renderCommandEncoderWithDescriptor:p] endEncoding];
    [b presentDrawable:d];
    [b commit];
    [b waitUntilCompleted];
}

typedef enum { METAL_FULL, METAL_CLEAR, LAYER_FULL, LAYER_FAINT_UNDER_METAL } Kind;

static NSPanel *make(Kind kind, CAMetalLayer **out) {
    NSRect r = NSMakeRect(300, 200, 600, 130);
    NSPanel *w = [[NSPanel alloc] initWithContentRect:r styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel | NSWindowStyleMaskFullSizeContentView backing:NSBackingStoreBuffered defer:NO];
    w.releasedWhenClosed = NO; w.opaque = NO; w.backgroundColor = NSColor.clearColor; w.hidesOnDeactivate = NO; w.hasShadow = NO;
    w.ignoresMouseEvents = NO;
    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 600, 130)];
    root.wantsLayer = YES; w.contentView = root;
    if (kind == LAYER_FULL) root.layer.backgroundColor = [NSColor colorWithWhite:0.2 alpha:1].CGColor;
    else {
        if (kind == LAYER_FAINT_UNDER_METAL) root.layer.backgroundColor = [NSColor colorWithWhite:0 alpha:0.02].CGColor;
        Metal *m = [[Metal alloc] initWithFrame:root.bounds];
        m.wantsLayer = YES; [root addSubview:m];
        CAMetalLayer *l = (CAMetalLayer *)m.layer;
        l.device = gpu; l.opaque = NO; l.pixelFormat = MTLPixelFormatBGRA8Unorm; l.drawableSize = CGSizeMake(600, 130);
        *out = l;
    }
    w.level = 20;
    w.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorStationary | NSWindowCollectionBehaviorIgnoresCycle;
    [w orderFrontRegardless];
    return w;
}

static bool hit(NSWindow *w) {
    return [NSWindow windowNumberAtPoint:NSMakePoint(600, 260) belowWindowWithWindowNumber:0] == w.windowNumber;
}
static void say(NSWindow *w, const char *what, bool wanted) {
    bool now = hit(w); pump(0.3); bool later = hit(w);
    printf("  %-44s property %-4s at once %d, after 0.3 s %d%s\n", what, w.ignoresMouseEvents ? "away" : "takes", now, later, later == wanted ? "" : "   <-- WRONG");
}

int main(void) { @autoreleasepool {
    setvbuf(stdout, NULL, _IONBF, 0);
    [NSApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory]; [NSApp finishLaunching];
    gpu = MTLCreateSystemDefaultDevice(); queue = [gpu newCommandQueue];
    printf("gpu %s\n", gpu ? gpu.name.UTF8String : "none");
    const char *names[] = { "Metal view, painted", "Metal view, clear", "plain layer, painted", "Metal view over a faint layer" };
    for (int k = 0; k < 4; k++) {
        if (!gpu && k != LAYER_FULL) continue;
        printf("%s\n", names[k]);
        CAMetalLayer *l = nil; NSPanel *w = make((Kind)k, &l);
        double a = k == METAL_FULL ? 1 : 0;
        if (l) paint(l, a);
        say(w, "made", true);
        w.ignoresMouseEvents = YES; say(w, "away", false);
        w.ignoresMouseEvents = NO; say(w, "back", true);
        if (l) { paint(l, a); say(w, "painted again", true); }
        [w orderFrontRegardless]; say(w, "ordered front", true);
        [w invalidateShadow]; [w display]; say(w, "shadow and display", true);
        NSRect f = w.frame; f.size.width += 1; [w setFrame:f display:YES]; say(w, "another size", true);
        w.ignoresMouseEvents = YES; say(w, "away again", false);
        w.ignoresMouseEvents = NO; w.ignoresMouseEvents = NO; say(w, "back, said twice", true);
        w.ignoresMouseEvents = YES; pump(0.1); w.opaque = YES; w.ignoresMouseEvents = NO; w.opaque = NO; say(w, "back while opaque", true);
        w.ignoresMouseEvents = YES; pump(0.1); w.ignoresMouseEvents = NO; w.backgroundColor = [NSColor colorWithWhite:0 alpha:0.02]; say(w, "back, faint ground", true);
        w.ignoresMouseEvents = YES; say(w, "away, faint ground", false);
        w.ignoresMouseEvents = NO; say(w, "back again, faint ground", true);
        w.backgroundColor = NSColor.clearColor; say(w, "clear ground again", true);
        [w orderOut:nil]; [w orderFrontRegardless]; say(w, "out and in again", true);
        [w close]; pump(0.1);
    }
    return 0;
} }
