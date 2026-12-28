// Temporary: loaded into Perch on the test Mac. The AI services are answered on this Mac, and while the
// main thread does not answer, what it is doing is written down.
#include <Security/Security.h>
#include <dlfcn.h>
#include <mach/mach.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
extern void talk_begin(void);
static thread_act_t chief = MACH_PORT_NULL;
// The addresses the main thread has on its stack now, from the innermost out. 0 when that cannot be told.
int talk_stack(unsigned long long *out, int most) {
    int n = 0;
#if defined(__arm64__) && !defined(PLAIN)
    const unsigned long long bare = 0x7fffffffffffULL; // without the signature of a return address
    if (chief == MACH_PORT_NULL || thread_suspend(chief) != KERN_SUCCESS) return 0;
    arm_thread_state64_t s;
    mach_msg_type_number_t c = ARM_THREAD_STATE64_COUNT;
    if (thread_get_state(chief, ARM_THREAD_STATE64, (thread_state_t)&s, &c) == KERN_SUCCESS) {
        unsigned long long at = (unsigned long long)arm_thread_state64_get_fp(s) & bare;
        out[n++] = (unsigned long long)arm_thread_state64_get_pc(s) & bare;
        out[n++] = (unsigned long long)arm_thread_state64_get_lr(s) & bare;
        while (n < most && at != 0 && (at & 7) == 0) {
            unsigned long long two[2] = {0, 0};
            vm_size_t got = 0;
            if (vm_read_overwrite(mach_task_self(), (vm_address_t)at, sizeof two, (vm_address_t)two, &got) != KERN_SUCCESS || got != sizeof two) break;
            unsigned long long next = two[0] & bare, back = two[1] & bare;
            if (back == 0) break;
            out[n++] = back;
            if (next <= at) break;
            at = next;
        }
    }
    thread_resume(chief);
#endif
    return n;
}
// Which part of the system an address lies in, and the nearest name macOS gives away.
int talk_name(unsigned long long at, char *out, int most) {
    Dl_info i;
    if (dladdr((const void *)at, &i) == 0) return 0;
    const char *file = i.dli_fname ? strrchr(i.dli_fname, '/') : NULL;
    snprintf(out, (size_t)most, "%s\t%s", file ? file + 1 : "?", i.dli_sname ? i.dli_sname : "?");
    return 1;
}
__attribute__((constructor)) static void begin(void) {
    unsetenv("DYLD_INSERT_LIBRARIES"); // not for the programs Perch starts
    chief = mach_thread_self(); // this runs on the main thread
    talk_begin();
    FILE *f = fopen("/tmp/hook.txt", "a");
    if (f) { fprintf(f, "loaded %d\n", getpid()); fclose(f); }
}
// While /tmp/slowkey is there, the keychain takes 2.5 s to hand out a key, as when macOS asks about it.
static void tell(const char *what) {
    FILE *f = fopen("/tmp/slowkey.txt", "a");
    if (f) { fprintf(f, "%s\n", what); fclose(f); }
}
static OSStatus late_key(CFDictionaryRef ask, CFTypeRef *out) {
    OSStatus done = SecItemCopyMatching(ask, out);
    const void *data = CFDictionaryGetValue(ask, kSecReturnData);
    if (data && CFEqual(data, kCFBooleanTrue) && !pthread_main_np() && access("/tmp/slowkey", F_OK) == 0) { tell("asked"); usleep(2500000); tell("answered"); }
    return done;
}
__attribute__((used)) static struct { const void *mine, *theirs; } swap[] __attribute__((section("__DATA,__interpose"))) = { { (const void *)late_key, (const void *)SecItemCopyMatching } };
