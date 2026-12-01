#include <ApplicationServices/ApplicationServices.h>
#include <stdio.h>
#include <unistd.h>
#include <stdlib.h>
// usage: keypost <keycode> <hold_ms> [repeat_count] — posts keyDown, holds, keyUp. repeat: simulate macOS autorepeat
int main(int argc, char** argv) {
    if (argc < 3) { fprintf(stderr, "usage\n"); return 1; }
    int kc = atoi(argv[1]);
    int hold = atoi(argv[2]);
    int reps = argc > 3 ? atoi(argv[3]) : 0;
    CGEventSourceRef src = CGEventSourceCreate(kCGEventSourceStateHIDSystemState);
    CGEventRef down = CGEventCreateKeyboardEvent(src, (CGKeyCode)kc, true);
    CGEventRef up = CGEventCreateKeyboardEvent(src, (CGKeyCode)kc, false);
    CGEventPost(kCGHIDEventTap, down);
    if (reps > 0) {
        // hold with autorepeat: repost keyDown every 50ms for hold duration
        int elapsed = 0;
        usleep(400000); // initial repeat delay
        elapsed = 400;
        while (elapsed < hold) {
            CGEventRef rd = CGEventCreateKeyboardEvent(src, (CGKeyCode)kc, true);
            CGEventSetIntegerValueField(rd, kCGKeyboardEventAutorepeat, 1);
            CGEventPost(kCGHIDEventTap, rd);
            CFRelease(rd);
            usleep(50000);
            elapsed += 50;
        }
    } else {
        usleep(hold * 1000);
    }
    CGEventPost(kCGHIDEventTap, up);
    CFRelease(down); CFRelease(up); CFRelease(src);
    return 0;
}
