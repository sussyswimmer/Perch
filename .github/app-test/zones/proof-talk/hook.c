// Temporary: loaded into Perch on the test Mac. Keys and clicks of the test tools count as a hand on
// the keyboard while the file /tmp/hand is there, and the AI services are answered on this Mac.
#include <ApplicationServices/ApplicationServices.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
extern void talk_begin(void);
static int64_t value(CGEventRef event, CGEventField field) {
    int64_t found = CGEventGetIntegerValueField(event, field);
    if (field == kCGEventSourceUnixProcessID && found != getpid() && access("/tmp/hand", F_OK) == 0) return 0;
    return found;
}
__attribute__((used)) static const struct { const void *mine; const void *old; } swap[]
    __attribute__((section("__DATA,__interpose"))) = {{(const void *)value, (const void *)CGEventGetIntegerValueField}};
__attribute__((constructor)) static void begin(void) {
    unsetenv("DYLD_INSERT_LIBRARIES"); // not for the programs Perch starts
    talk_begin();
    FILE *f = fopen("/tmp/hook.txt", "a");
    if (f) { fprintf(f, "loaded %d\n", getpid()); fclose(f); }
}
