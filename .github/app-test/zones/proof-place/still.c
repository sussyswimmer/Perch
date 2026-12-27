// Temporary. still PID FILE SECONDS : the main thread of that program stands still until FILE is there, or that long.
// Its other threads go on, so the keys and the mouse of everybody else do as well. Run with sudo.
#include <mach/mach.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
int main(int count, char **words) {
    if (count < 4) return 2;
    mach_port_t task = MACH_PORT_NULL; thread_act_array_t list = NULL; mach_msg_type_number_t n = 0;
    kern_return_t r = task_for_pid(mach_task_self(), atoi(words[1]), &task);
    if (r != KERN_SUCCESS) { printf("no way in: %d\n", r); return 1; }
    r = task_threads(task, &list, &n);
    if (r != KERN_SUCCESS || n == 0) { printf("no threads: %d\n", r); return 1; }
    r = thread_suspend(list[0]); printf("still: %d, one of %u threads\n", r, n); fflush(stdout);
    for (int left = (int)(atof(words[3]) * 100); left > 0 && access(words[2], F_OK) != 0; left--) usleep(10000);
    r = thread_resume(list[0]); printf("goes on: %d\n", r);
    return 0;
}
