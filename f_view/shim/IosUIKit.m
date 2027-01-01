// f_view iOS UIKit 薄垫片：UIWindow/UIView 呈现位图、UITouch/UIKey 事件队列与安全区/缩放度量。
// 构建示例（目标机 Xcode）：arm64-apple-ios 目标编译并链接 -framework UIKit -framework CoreGraphics。
// 为极薄宿主桥，不含布局/归一化逻辑；目标机验证。

#import <UIKit/UIKit.h>
#include <stdint.h>
#include <string.h>

typedef struct {
    int64_t kind; // 1 move 2 down 3 up 4 leave 5 wheel 6 keydown 7 keyup 8 metrics 9 focus 10 close
    double x, y, dx, dy, w, h, dpr;
    int64_t code;
    int32_t button, shift, ctrl, alt, meta, focused;
} FvIosEvent;

@interface FViewIosHost : NSObject
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) UIView *view;
@property (nonatomic, strong) UIImage *image;
@property (nonatomic, strong) NSMutableArray *events;
@end

@interface FViewIosView : UIView
@property (nonatomic, weak) FViewIosHost *host;
@end

static void fv_ios_push(FViewIosHost *host, FvIosEvent ev) {
    if (!host) return;
    [host.events addObject:[NSValue valueWithBytes:&ev objCType:@encode(FvIosEvent)]];
}

@implementation FViewIosView
- (void)drawRect:(CGRect)rect {
    FViewIosHost *host = self.host;
    if (host.image) {
        [host.image drawInRect:self.bounds];
    }
}
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    UITouch *t = touches.anyObject;
    if (!t) return;
    CGPoint p = [t locationInView:self];
    FvIosEvent ev = {0}; ev.kind = 2; ev.x = p.x * self.contentScaleFactor; ev.y = p.y * self.contentScaleFactor;
    fv_ios_push(self.host, ev);
}
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    UITouch *t = touches.anyObject;
    if (!t) return;
    CGPoint p = [t locationInView:self];
    FvIosEvent ev = {0}; ev.kind = 1; ev.x = p.x * self.contentScaleFactor; ev.y = p.y * self.contentScaleFactor;
    fv_ios_push(self.host, ev);
}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    UITouch *t = touches.anyObject;
    if (!t) return;
    CGPoint p = [t locationInView:self];
    FvIosEvent ev = {0}; ev.kind = 3; ev.x = p.x * self.contentScaleFactor; ev.y = p.y * self.contentScaleFactor;
    fv_ios_push(self.host, ev);
}
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)touches; (void)event;
    FvIosEvent ev = {0}; ev.kind = 4;
    fv_ios_push(self.host, ev);
}
@end

@implementation FViewIosHost
- (instancetype)initWithWidth:(int)w height:(int)h {
    self = [super init];
    if (!self) return nil;
    self.events = [NSMutableArray array];
    CGRect screen = [UIScreen mainScreen].bounds;
    self.window = [[UIWindow alloc] initWithFrame:screen];
    self.view = [[FViewIosView alloc] initWithFrame:screen];
    ((FViewIosView *)self.view).host = self;
    self.view.multipleTouchEnabled = YES;
    self.window.rootViewController = [UIViewController new];
    [self.window.rootViewController.view addSubview:self.view];
    [self.window makeKeyAndVisible];
    (void)w; (void)h;
    return self;
}
@end

void* fv_ios_create(const char* title, int width, int height) {
    (void)title;
    FViewIosHost* host = [[FViewIosHost alloc] initWithWidth:width height:height];
    return (__bridge_retained void*)host;
}

void fv_ios_destroy(void* handle) {
    if (!handle) return;
    FViewIosHost* host = (__bridge_transfer FViewIosHost*)handle;
    host.window.hidden = YES;
    host.window = nil;
    host.view = nil;
}

void fv_ios_present(void* handle, const uint8_t* rgba, int width, int height) {
    if (!handle || !rgba) return;
    FViewIosHost* host = (__bridge FViewIosHost*)handle;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate((void*)rgba, (size_t)width, (size_t)height, 8, (size_t)width * 4, cs,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    if (!ctx) { CGColorSpaceRelease(cs); return; }
    CGImageRef imgRef = CGBitmapContextCreateImage(ctx);
    host.image = [UIImage imageWithCGImage:imgRef scale:host.view.contentScaleFactor orientation:UIImageOrientationUp];
    CGImageRelease(imgRef);
    CGContextRelease(ctx);
    CGColorSpaceRelease(cs);
    [host.view setNeedsDisplay];
    [host.view drawRect:host.view.bounds];
}

void fv_ios_metrics(void* handle, double* out) {
    if (!out) return;
    out[0] = 400; out[1] = 300; out[2] = 1.0;
    out[3] = 0; out[4] = 0; out[5] = 0; out[6] = 0; out[7] = 1.0;
    if (!handle) return;
    FViewIosHost* host = (__bridge FViewIosHost*)handle;
    CGRect b = host.view.bounds;
    UIEdgeInsets insets = host.view.safeAreaInsets;
    out[0] = b.size.width * host.view.contentScaleFactor;
    out[1] = b.size.height * host.view.contentScaleFactor;
    out[2] = host.view.contentScaleFactor > 0 ? host.view.contentScaleFactor : 1.0;
    out[3] = insets.top; out[4] = insets.right; out[5] = insets.bottom; out[6] = insets.left;
    out[7] = 1.0;
}

void fv_ios_wakeup(void* handle) {
    if (!handle) return;
    FViewIosHost* host = (__bridge FViewIosHost*)handle;
    [host.view setNeedsDisplay];
}

int fv_ios_poll_event(void* handle, FvIosEvent* out) {
    if (!handle || !out) return 0;
    FViewIosHost* host = (__bridge FViewIosHost*)handle;
    if (host.events.count == 0) return 0;
    NSValue* v = host.events[0];
    [v getValue:out];
    [host.events removeObjectAtIndex:0];
    return 1;
}

int fv_ios_is_available(void) { return NSClassFromString(@"UIApplication") != nil; }


// ---- 剪贴板薄桥：UIPasteboard 自定义字节类型 ----
int fv_ios_clipboard_write(const uint8_t* bytes, int len) {
    @autoreleasepool {
        UIPasteboard* pb = [UIPasteboard generalPasteboard];
        if (!pb) return 0;
        NSData* data = [NSData dataWithBytes:bytes length:(NSUInteger)len];
        [pb setData:data forPasteboardType:@"fountain.bytes"];
        return 1;
    }
}

uint8_t* fv_ios_clipboard_read(int* outLen) {
    @autoreleasepool {
        if (outLen) *outLen = 0;
        UIPasteboard* pb = [UIPasteboard generalPasteboard];
        if (!pb) return NULL;
        NSData* data = [pb dataForPasteboardType:@"fountain.bytes"];
        if (!data) return NULL;
        NSUInteger n = data.length;
        uint8_t* buf = (uint8_t*)malloc(n > 0 ? n : 1);
        if (!buf) return NULL;
        if (n > 0) memcpy(buf, data.bytes, n);
        if (outLen) *outLen = (int)n;
        return buf;
    }
}

void fv_ios_clipboard_free(void* ptr) { if (ptr) free(ptr); }

// 无障碍原生桥：设置视图无障碍标签并投递 UIAccessibility 版面/播报通知。
void fv_ios_a11y_update(void* handle, const char* tree) {
    if (!handle) return;
    FViewIosHost* host = (__bridge FViewIosHost*)handle;
    host.view.accessibilityLabel = [NSString stringWithUTF8String:(tree ? tree : "")];
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, nil);
}

void fv_ios_a11y_announce(void* handle, const char* text) {
    if (!handle) return;
    NSString* msg = [NSString stringWithUTF8String:(text ? text : "")];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, msg);
}
