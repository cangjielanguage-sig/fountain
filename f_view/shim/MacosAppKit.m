// f_view macOS AppKit 薄垫片：只负责 NSApplication/NSWindow/NSView 呈现与 NSEvent 回调桥。
// 构建示例（目标机）：
//   clang -fobjc-arc -framework Cocoa -dynamiclib shim/MacosAppKit.m -o libfview_macas.dylib
// 不在本机编译，目标机验证；无布局/事件归一化业务逻辑。

#import <Cocoa/Cocoa.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    int64_t kind;      // 1 move 2 down 3 up 4 leave 5 wheel 6 keydown 7 keyup 8 metrics 9 focus 10 close
    double x, y, dx, dy, w, h, dpr;
    int64_t code;
    int32_t button, shift, ctrl, alt, meta, focused;
} FvMacEvent;

@interface FViewMacHost : NSObject
@property (nonatomic, strong) NSWindow *window;
@property (nonatomic, strong) NSView *view;
@property (nonatomic, strong) NSImage *image;
@property (nonatomic, strong) NSMutableArray *events;
@property (nonatomic, assign) BOOL shouldClose;
@end

@interface FViewMacView : NSView
@property (nonatomic, weak) FViewMacHost *host;
@end

static void fv_mac_push(FViewMacHost *host, FvMacEvent ev) {
    if (!host) return;
    NSValue *v = [NSValue valueWithBytes:&ev objCType:@encode(FvMacEvent)];
    [host.events addObject:v];
}

@implementation FViewMacView
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    FViewMacHost *host = self.host;
    if (host.image) {
        [host.image drawInRect:self.bounds fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0];
    }
}
- (void)mouseMoved:(NSEvent *)e {
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    FvMacEvent ev = {0}; ev.kind = 1; ev.x = p.x; ev.y = self.bounds.size.height - p.y;
    ev.shift = (e.modifierFlags & NSEventModifierFlagShift) != 0;
    ev.ctrl = (e.modifierFlags & NSEventModifierFlagControl) != 0;
    ev.alt = (e.modifierFlags & NSEventModifierFlagOption) != 0;
    ev.meta = (e.modifierFlags & NSEventModifierFlagCommand) != 0;
    fv_mac_push(self.host, ev);
}
- (void)mouseDown:(NSEvent *)e {
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    FvMacEvent ev = {0}; ev.kind = 2; ev.x = p.x; ev.y = self.bounds.size.height - p.y; ev.button = 0;
    fv_mac_push(self.host, ev);
}
- (void)mouseUp:(NSEvent *)e {
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    FvMacEvent ev = {0}; ev.kind = 3; ev.x = p.x; ev.y = self.bounds.size.height - p.y; ev.button = 0;
    fv_mac_push(self.host, ev);
}
- (void)rightMouseDown:(NSEvent *)e {
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    FvMacEvent ev = {0}; ev.kind = 2; ev.x = p.x; ev.y = self.bounds.size.height - p.y; ev.button = 2;
    fv_mac_push(self.host, ev);
}
- (void)rightMouseUp:(NSEvent *)e {
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    FvMacEvent ev = {0}; ev.kind = 3; ev.x = p.x; ev.y = self.bounds.size.height - p.y; ev.button = 2;
    fv_mac_push(self.host, ev);
}
- (void)scrollWheel:(NSEvent *)e {
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    FvMacEvent ev = {0}; ev.kind = 5; ev.x = p.x; ev.y = self.bounds.size.height - p.y;
    ev.dx = e.scrollingDeltaX; ev.dy = e.scrollingDeltaY;
    fv_mac_push(self.host, ev);
}
- (void)keyDown:(NSEvent *)e {
    FvMacEvent ev = {0}; ev.kind = 6; ev.code = e.keyCode;
    ev.shift = (e.modifierFlags & NSEventModifierFlagShift) != 0;
    ev.ctrl = (e.modifierFlags & NSEventModifierFlagControl) != 0;
    ev.alt = (e.modifierFlags & NSEventModifierFlagOption) != 0;
    ev.meta = (e.modifierFlags & NSEventModifierFlagCommand) != 0;
    fv_mac_push(self.host, ev);
}
- (void)keyUp:(NSEvent *)e {
    FvMacEvent ev = {0}; ev.kind = 7; ev.code = e.keyCode;
    fv_mac_push(self.host, ev);
}
@end

@implementation FViewMacHost
- (instancetype)initWithTitle:(const char *)title width:(int)w height:(int)h {
    self = [super init];
    if (!self) return nil;
    self.events = [NSMutableArray array];
    [NSApplication sharedApplication];
    NSRect frame = NSMakeRect(0, 0, w, h);
    self.window = [[NSWindow alloc] initWithContentRect:frame styleMask:(NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskResizable) backing:NSBackingStoreBuffered defer:NO];
    self.window.title = [NSString stringWithUTF8String:title ? title : "Fountain"];
    self.view = [[FViewMacView alloc] initWithFrame:frame];
    ((FViewMacView *)self.view).host = self;
    self.window.contentView = self.view;
    [self.window makeKeyAndOrderFront:nil];
    [self.window makeFirstResponder:self.view];
    return self;
}
@end

void* fv_macos_create(const char* title, int width, int height) {
    FViewMacHost* host = [[FViewMacHost alloc] initWithTitle:title width:width height:height];
    return (__bridge_retained void*)host;
}

void fv_macos_destroy(void* handle) {
    if (!handle) return;
    FViewMacHost* host = (__bridge_transfer FViewMacHost*)handle;
    [host.window close];
    host.window = nil;
    host.view = nil;
}

void fv_macos_present(void* handle, const uint8_t* rgba, int width, int height) {
    if (!handle || !rgba) return;
    FViewMacHost* host = (__bridge FViewMacHost*)handle;
    NSBitmapImageRep* rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:width pixelsHigh:height bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:width * 4 bitsPerPixel:32];
    if (!rep) return;
    memcpy(rep.bitmapData, rgba, (size_t)width * (size_t)height * 4);
    NSImage* img = [[NSImage alloc] initWithSize:NSMakeSize(width, height)];
    [img addRepresentation:rep];
    host.image = img;
    [host.view setNeedsDisplay:YES];
}

void fv_macos_metrics(void* handle, double* out) {
    if (!out) return;
    out[0] = 400; out[1] = 300; out[2] = 1.0;
    if (!handle) return;
    FViewMacHost* host = (__bridge FViewMacHost*)handle;
    NSRect b = host.view.bounds;
    NSScreen* screen = host.window.screen ?: [NSScreen mainScreen];
    out[0] = b.size.width;
    out[1] = b.size.height;
    out[2] = screen ? screen.backingScaleFactor : 1.0;
}

void fv_macos_wakeup(void* handle) {
    if (!handle) return;
    FViewMacHost* host = (__bridge FViewMacHost*)handle;
    [host.view setNeedsDisplay:YES];
}

int fv_macos_poll_event(void* handle, FvMacEvent* out) {
    if (!handle || !out) return 0;
    FViewMacHost* host = (__bridge FViewMacHost*)handle;
    if (host.events.count == 0) return 0;
    NSValue* v = host.events[0];
    [v getValue:out];
    [host.events removeObjectAtIndex:0];
    return 1;
}

int fv_macos_is_available(void) { return [NSThread isMainThread] || NSApp != nil; }


// ---- 剪贴板薄桥：NSPasteboard 自定义字节类型 + UTF-8 文本 ----
int fv_macos_clipboard_write(const uint8_t* bytes, int len) {
    @autoreleasepool {
        NSPasteboard* pb = [NSPasteboard generalPasteboard];
        if (!pb) return 0;
        [pb clearContents];
        NSData* data = [NSData dataWithBytes:bytes length:(NSUInteger)len];
        return [pb setData:data forType:@"fountain.bytes"] ? 1 : 0;
    }
}

uint8_t* fv_macos_clipboard_read(int* outLen) {
    @autoreleasepool {
        if (outLen) *outLen = 0;
        NSPasteboard* pb = [NSPasteboard generalPasteboard];
        if (!pb) return NULL;
        NSData* data = [pb dataForType:@"fountain.bytes"];
        if (!data) return NULL;
        NSUInteger n = data.length;
        uint8_t* buf = (uint8_t*)malloc(n > 0 ? n : 1);
        if (!buf) return NULL;
        if (n > 0) memcpy(buf, data.bytes, n);
        if (outLen) *outLen = (int)n;
        return buf;
    }
}

void fv_macos_clipboard_free(void* ptr) { if (ptr) free(ptr); }

// 无障碍原生桥：把语义树摘要设置到视图并投递 NSAccessibility 通知；播报使用系统公告通知。
void fv_macos_a11y_update(void* handle, const char* tree) {
    if (!handle) return;
    FViewMacHost* host = (__bridge FViewMacHost*)handle;
    NSString* summary = [NSString stringWithUTF8String:(tree ? tree : "")];
    host.view.accessibilityLabel = summary;
    NSAccessibilityPostNotification(host.view, NSAccessibilityValueChangedNotification);
}

void fv_macos_a11y_announce(void* handle, const char* text) {
    if (!handle) return;
    FViewMacHost* host = (__bridge FViewMacHost*)handle;
    NSString* msg = [NSString stringWithUTF8String:(text ? text : "")];
    NSDictionary* info = @{
        NSAccessibilityAnnouncementKey: msg,
        NSAccessibilityPriorityKey: @(NSAccessibilityPriorityHigh)
    };
    NSAccessibilityPostNotificationWithUserInfo(host.view, NSAccessibilityAnnouncementRequestedNotification, info);
}
