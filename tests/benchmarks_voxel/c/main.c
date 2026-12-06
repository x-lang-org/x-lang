/* main.c — dispatch one kernel selected at build time.
 *
 * The harness builds one executable per suite kernel and passes
 * `-DKERNEL=<name>`; this file then references exactly that Case.
 */
#include "voxel.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifndef KERNEL
#define KERNEL dda
#endif

#define JOIN2(a, b) a##b
#define JOIN(a, b) JOIN2(a, b)
#define KERNEL_CASE JOIN(KERNEL, _case)

extern const Case KERNEL_CASE;

int run_case(const Case *c, int reps, int warmup);

int main(int argc, char **argv) {
    int reps = argc > 1 ? atoi(argv[1]) : 5;
    int warmup = argc > 2 ? atoi(argv[2]) : 2;
    if (reps < 1 || reps > 1024) {
        fprintf(stderr, "reps must be 1..1024\n");
        return 1;
    }
    return run_case(&KERNEL_CASE, reps, warmup);
}
