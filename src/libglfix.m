#import <Cocoa/Cocoa.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <stdio.h>
#include <fcntl.h>
#include <unistd.h>
#include <string.h>
static FILE *shimlog = NULL;

static IMP orig_initWithAttributes = NULL;
typedef id (*InitAttrsIMP)(id, SEL, const NSOpenGLPixelFormatAttribute*);
static id swizzled_initWithAttributes(id self, SEL _cmd, const NSOpenGLPixelFormatAttribute* attrs) {
    NSOpenGLPixelFormatAttribute filtered[64];
    int n = 0;
    for (int i = 0; attrs && attrs[i] != 0 && n < 60; i++) {
        NSOpenGLPixelFormatAttribute a = attrs[i];
        if (a == NSOpenGLPFAAccelerated) continue;
        if (a == NSOpenGLPFADepthSize || a == NSOpenGLPFAColorSize || a == NSOpenGLPFAAlphaSize || a == NSOpenGLPFAStencilSize) {
            filtered[n++] = a;
            if (attrs[i+1]) filtered[n++] = attrs[++i];
            continue;
        }
        filtered[n++] = a;
    }
    filtered[n] = 0;
    return ((InitAttrsIMP)orig_initWithAttributes)(self, _cmd, filtered);
}

static IMP orig_keyDown = NULL, orig_keyUp = NULL, orig_mouseDown = NULL;
typedef void (*EventIMP)(id, SEL, id);
static int geom_logged = 0;
static void log_keyDown(id self, SEL _cmd, id ev) {
    unsigned short kc = [ev keyCode];
    fprintf(shimlog, "[shim4 keyDown keyCode=%u\n", kc);
    // direct injection for arrows only: bypass broken characters loop
    if (kc >= 123 && kc <= 126) {
        ((void(*)(id,SEL,unsigned int))objc_msgSend)(self, sel_getUid("fakeKeyDown:"), (unsigned int)kc);
    }
    if (!geom_logged) {
        geom_logged = 1;
        NSRect b = [self bounds];
        NSRect bb = [self convertRectToBacking:b];
        CGFloat scale = [[self window] backingScaleFactor];
        NSRect frame = [[self window] frame];
        NSRect cr = [[self window] contentLayoutRect];
        fprintf(shimlog, "[geom] bounds=%gx%g backing=%gx%g scale=%g winframe=%gx%g content=%gx%g\n",
            b.size.width, b.size.height, bb.size.width, bb.size.height, scale,
            frame.size.width, frame.size.height, cr.size.width, cr.size.height);
    }
    fflush(shimlog);
    ((EventIMP)orig_keyDown)(self, _cmd, ev);
}
static void log_keyUp(id self, SEL _cmd, id ev) {
    fprintf(shimlog, "[shim4 keyUp keyCode=%u (delayed)\n", (unsigned)[ev keyCode]);
    fflush(shimlog);
    [self retain];
    [ev retain];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        unsigned short kc2 = [ev keyCode];
        if (kc2 >= 123 && kc2 <= 126) {
            ((void(*)(id,SEL,unsigned int))objc_msgSend)(self, sel_getUid("fakeKeyUp:"), (unsigned int)kc2);
        }
        ((EventIMP)orig_keyUp)(self, _cmd, ev);
        [self release];
        [ev release];
    });
}
static void log_mouseDown(id self, SEL _cmd, id ev) {
    fprintf(shimlog, "[shim4 mouseDown\n");
    fflush(shimlog);
    if (orig_mouseDown) ((EventIMP)orig_mouseDown)(self, _cmd, ev);
}

typedef void (*VoidIMP)(id, SEL);

// ---- direct input injection: read /tmp/utinput each step ----
static long g_slide = 0;
static unsigned char *g_keysDown = NULL;
static unsigned char *g_keysDownEdge = NULL;
static int *g_IO_KeyMap = NULL;
static unsigned char *g_ioKeyDown = NULL;
static unsigned char *g_ioKeyPressed = NULL;
static int *g_curRoom = NULL;
static int *g_newRoom = NULL;
static void shim_compute_slide() {
    if (g_slide) return;
    Class v = objc_getClass("YYGLView");
    if (!v) return;
    Method fm = class_getInstanceMethod(v, sel_getUid("fakeKeyDown:"));
    if (!fm) return;
    long runtime = (long)method_getImplementation(fm);
    g_slide = runtime - 0x10017bda0;
    g_keysDown = (unsigned char*)(0x1009e27d0 + g_slide);
    g_keysDownEdge = (unsigned char*)(0x1009e28d0 + g_slide);
    g_IO_KeyMap = (int*)(0x1007b3e10 + g_slide);
    g_ioKeyDown = (unsigned char*)(0x1007b3a30 + g_slide);
    g_ioKeyPressed = (unsigned char*)(0x1007b3c30 + g_slide);
    g_curRoom = (int*)(0x1007c7f18 + g_slide);
    g_newRoom = (int*)(0x1007c7f1c + g_slide);
    if (shimlog) { fprintf(shimlog, "[shim5 slide=%lx keysDown=%p\n", g_slide, g_keysDown); fflush(shimlog); }
}
static int prev_vks[256];
static int prev_count = 0;
static void shim_input_poll() {
    shim_compute_slide();
    if (!g_keysDown) return;
    int fd = open("/tmp/utinput", O_RDONLY);
    int cur_vks[256]; int cur_count = 0;
    if (fd >= 0) {
        char buf[512]; int n = read(fd, buf, sizeof(buf)-1);
        close(fd);
        if (n > 0) {
            buf[n] = 0;
            char *p = buf;
            while (*p) {
                while (*p && (*p < '0' || *p > '9')) p++;
                if (!*p) break;
                int kc = 0;
                while (*p >= '0' && *p <= '9') { kc = kc*10 + (*p - '0'); p++; }
                if (kc >= 0 && kc <= 255) {
                    int vk;
                    switch (kc) {
                        case 123: vk = 37; break; // left
                        case 126: vk = 38; break; // up
                        case 124: vk = 39; break; // right
                        case 125: vk = 40; break; // down
                        case 36:  vk = 13; break; // enter
                        case 49:  vk = 32; break; // space
                        default:
                            // letters/digits: GML vk = ASCII uppercase
                            if ((kc >= 0 && kc <= 11) || kc == 14 || kc == 1 || kc == 3 || kc == 5 || kc == 17 || kc == 34 || kc == 37 || kc == 38 || kc == 40 || kc == 45 || kc == 46 || kc == 31 || kc == 35 || kc == 12 || kc == 15 || kc == 2 || kc == 16 || kc == 32) {
                                // rough mac keycode->ascii for letters
                                static const char mackb[] = "asdfhgzxcv bqweryt123465=97-80]ou[ip lj'k;\\,/nm.  `";
                                (void)mackb;
                                vk = g_IO_KeyMap[kc];
                                // fallback: map common keycodes explicitly
                                switch (kc) {
                                    case 0: vk=65; break; case 11: vk=66; break; case 8: vk=67; break;
                                    case 2: vk=68; break; case 14: vk=69; break; case 3: vk=70; break;
                                    case 5: vk=71; break; case 4: vk=72; break; case 34: vk=73; break;
                                    case 38: vk=74; break; case 40: vk=75; break; case 37: vk=76; break;
                                    case 46: vk=77; break; case 45: vk=78; break; case 31: vk=79; break;
                                    case 35: vk=80; break; case 12: vk=81; break; case 15: vk=82; break;
                                    case 1: vk=83; break; case 17: vk=84; break; case 32: vk=85; break;
                                    case 9: vk=86; break; case 13: vk=87; break; case 7: vk=88; break;
                                    case 16: vk=89; break; case 6: vk=90; break;
                                    default: vk = g_IO_KeyMap[kc];
                                }
                            } else {
                                vk = g_IO_KeyMap[kc];
                            }
                    }
                    if (vk >= 0 && vk < 256) {
                        int dup = 0;
                        for (int q = 0; q < cur_count; q++) if (cur_vks[q] == vk) dup = 1;
                        if (!dup) cur_vks[cur_count++] = vk;
                    }
                }
            }
        }
    }
    // clear keys that were set last step but no longer present
    for (int i = 0; i < prev_count; i++) {
        int vk = prev_vks[i];
        int still = 0;
        for (int j = 0; j < cur_count; j++) if (cur_vks[j] == vk) still = 1;
        if (!still) g_keysDown[vk] = 0;
    }
    // set current keys; edge if newly pressed
    for (int j = 0; j < cur_count; j++) {
        int vk = cur_vks[j];
        if (!g_keysDown[vk]) g_keysDownEdge[vk] = 1;
        g_keysDown[vk] = 1;
    }
    memcpy(prev_vks, cur_vks, cur_count * sizeof(int));
    prev_count = cur_count;
    static int lastroom = -999;
    if (g_curRoom && *g_curRoom != lastroom) {
        if (shimlog) { fprintf(shimlog, "[room] cur=%d new=%d\n", *g_curRoom, g_newRoom ? *g_newRoom : -1); fflush(shimlog); }
        lastroom = *g_curRoom;
    }
    static int vlog = 0;
    if (cur_count > 0 && shimlog && (vlog++ % 10) == 0) {
        int vk = cur_vks[0];
        fprintf(shimlog, "[verify vk=%d mac_down=%d io_down=%d io_pressed=%d\n", vk, g_keysDown[vk], g_ioKeyDown ? g_ioKeyDown[vk] : -1, g_ioKeyPressed ? g_ioKeyPressed[vk] : -1);
        fflush(shimlog);
    }
}

static IMP orig_performGameStep = NULL;
static int step_count = 0;
static void count_performGameStep(id self, SEL _cmd) {
    step_count++;
    shim_input_poll();
    ((VoidIMP)orig_performGameStep)(self, _cmd);
}

static IMP orig_flushBuffer = NULL;
static int flush_count = 0;
static time_t flush_window_start = 0;
typedef void (*VoidIMP)(id, SEL);
static void count_flushBuffer(id self, SEL _cmd) {
    flush_count++;
    time_t now = time(NULL);
    if (flush_window_start == 0) flush_window_start = now;
    if (now - flush_window_start >= 5) {
        fprintf(shimlog, "[fps] %d flushes, %d steps in %lds = %.2f fps %.2f sps\n", flush_count, step_count, (long)(now - flush_window_start), flush_count / (double)(now - flush_window_start), step_count / (double)(now - flush_window_start));
        step_count = 0;
        fflush(shimlog);
        flush_count = 0;
        flush_window_start = now;
    }
    ((VoidIMP)orig_flushBuffer)(self, _cmd);
}

__attribute__((constructor))
static void shim4_init() {
    shimlog = fopen("/tmp/shim4.log", "w");
    if (!shimlog) shimlog = stderr;
    fprintf(shimlog, "[shim4] constructor\n");
    Class ctx = objc_getClass("NSOpenGLContext");
    Method fb = class_getInstanceMethod(ctx, @selector(flushBuffer));
    if (fb) {
        orig_flushBuffer = method_getImplementation(fb);
        method_setImplementation(fb, (IMP)count_flushBuffer);
        fprintf(shimlog, "[shim4] flushBuffer hooked\n");
    }
    Class ad = objc_getClass("Mac_RunnerAppDelegate");
    if (ad) {
        Method gs = class_getInstanceMethod(ad, sel_getUid("performGameStep"));
        if (gs) {
            orig_performGameStep = method_getImplementation(gs);
            method_setImplementation(gs, (IMP)count_performGameStep);
            fprintf(shimlog, "[shim4] performGameStep hooked\n");
        } else fprintf(shimlog, "[shim4] performGameStep NOT FOUND\n");
    } else fprintf(shimlog, "[shim4] appdelegate class NOT FOUND\n");
    Class pf = objc_getClass("NSOpenGLPixelFormat");
    Method m = class_getInstanceMethod(pf, @selector(initWithAttributes:));
    orig_initWithAttributes = method_getImplementation(m);
    method_setImplementation(m, (IMP)swizzled_initWithAttributes);

    // hook into runloop to swizzle YYGLView once it exists (class is in main binary, should exist already)
    Class v = objc_getClass("YYGLView");
    fprintf(shimlog, "[shim4 YYGLView class: %p\n", v);
    if (v) {
        Method kd = class_getInstanceMethod(v, @selector(keyDown:));
        Method ku = class_getInstanceMethod(v, @selector(keyUp:));
        Method md = class_getInstanceMethod(v, @selector(mouseDown:));
        if (kd) { orig_keyDown = method_getImplementation(kd); method_setImplementation(kd, (IMP)log_keyDown); }
        if (ku) { orig_keyUp = method_getImplementation(ku); method_setImplementation(ku, (IMP)log_keyUp); }
        if (md) { orig_mouseDown = method_getImplementation(md); method_setImplementation(md, (IMP)log_mouseDown); }
        fprintf(shimlog, "[shim4 input swizzled kd=%p ku=%p md=%p\n", kd, ku, md);
    }
    fflush(shimlog);
}
