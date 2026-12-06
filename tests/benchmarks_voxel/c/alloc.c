/* alloc.c — zeroed allocation for kernel state. Kernels allocate in setup
 * only, never in the timed region; failure exits the process. */
#include "voxel.h"

#include <stdio.h>
#include <stdlib.h>

void *xalloc(size_t bytes) {
    void *p = calloc(1, bytes ? bytes : 1);
    if (!p) {
        fprintf(stderr, "voxel bench: out of memory\n");
        exit(2);
    }
    return p;
}
