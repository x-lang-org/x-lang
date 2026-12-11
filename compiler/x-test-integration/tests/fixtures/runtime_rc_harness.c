/* Runtime reference-counting harness.
 *
 * Compiled together with library/runtime/xrt.c by tests/runtime_rc.rs. Each
 * mode exercises one property of the XrtHeader allocator:
 *
 *   ok      retain/release balance, drop callback, zero live allocations
 *   leak    one unreleased allocation is reported at exit
 *   double  a second release is diagnosed by the debug allocator
 *   reuse   a uniquely-owned block is recycled in place
 *   grow    a too-small block is destroyed and replaced by a fresh allocation
 *   fields  masked aggregate fields are released recursively; untracked
 *           pointers passed to the Perceus hooks are ignored
 *   reuse_fields  a unique aggregate is recycled in place and adopts a new
 *           field mask; its old children are released exactly once
 */
#include "xrt.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int drop_count = 0;
static int old_drop_count = 0;
static int new_drop_count = 0;

static void count_drop(XrtHeader *header) {
    (void)header;
    drop_count++;
}

static void count_old_drop(XrtHeader *header) {
    (void)header;
    old_drop_count++;
}

static void count_new_drop(XrtHeader *header) {
    (void)header;
    new_drop_count++;
}

int main(int argc, char **argv) {
    const char *mode = argc > 1 ? argv[1] : "ok";

    if (strcmp(mode, "leak") == 0) {
        void *leaked = xrt_alloc(64, XRT_KIND_GENERIC, count_drop,
                                 XRT_RC_FLAG_ATOMIC);
        if (!leaked)
            return 20;
        printf("mode=leak\n");
        return 0;
    }

    if (strcmp(mode, "double") == 0) {
        void *object = xrt_alloc(32, XRT_KIND_GENERIC, count_drop, 0);
        if (!object)
            return 21;
        xrt_release(xrt_header_of(object));
        /* The debug allocator must diagnose and abort on this second call. */
        xrt_release(xrt_header_of(object));
        printf("double-release-not-detected\n");
        return 0;
    }

    if (strcmp(mode, "reuse") == 0) {
        void *object = xrt_alloc(64, XRT_KIND_GENERIC, count_old_drop, 0);
        XrtHeader *header;
        void *next;
        if (!object)
            return 40;
        next = xrt_reuse(object, 32, XRT_KIND_LIST, count_new_drop,
                         XRT_RC_FLAG_ATOMIC);
        if (next != object)
            return 41; /* same block must be recycled */
        header = xrt_header_of(next);
        if (xrt_rc(header) != 1)
            return 42;
        if (header->kind != XRT_KIND_LIST)
            return 43;
        if (header->len != 32)
            return 44;
        if (!(header->flags & XRT_RC_FLAG_ATOMIC))
            return 45;
        if (old_drop_count != 1)
            return 46; /* old contents destroyed before overwrite */
        if (xrt_live_allocations() != 1)
            return 47;
        xrt_release(header);
        if (new_drop_count != 1)
            return 48;
        if (old_drop_count != 1)
            return 49;
        if (xrt_live_allocations() != 0)
            return 50;
        printf("mode=reuse same=1 old_drops=%d new_drops=%d live=0\n",
               old_drop_count, new_drop_count);
        return 0;
    }

    if (strcmp(mode, "grow") == 0) {
        void *object = xrt_alloc(16, XRT_KIND_GENERIC, count_old_drop, 0);
        XrtHeader *header;
        void *next;
        if (!object)
            return 51;
        next = xrt_reuse(object, 128, XRT_KIND_GENERIC, count_new_drop, 0);
        if (!next)
            return 52;
        if (old_drop_count != 1)
            return 53; /* the old contents were destroyed */
        if (xrt_live_allocations() != 1)
            return 54; /* old block reclaimed, exactly one new block */
        header = xrt_header_of(next);
        if (header->len != 128)
            return 55;
        xrt_release(header);
        if (new_drop_count != 1)
            return 56;
        if (xrt_live_allocations() != 0)
            return 57;
        printf("mode=grow old_drops=%d new_drops=%d live=0\n", old_drop_count,
               new_drop_count);
        return 0;
    }

    if (strcmp(mode, "boxed") == 0) {
        if (x_as_int(x_from_int(-42)) != -42 ||
            x_as_int(x_from_double(-2.5)) != -2 ||
            x_as_double(x_from_double(2.5)) != 2.5 ||
            x_as_int(x_from_bool(8)) != 1 ||
            x_as_int(x_from_char(255)) != 255 ||
            x_as_bool(x_from_str("")) != 0 ||
            x_as_bool(x_from_double(-0.0)) != 0 ||
            x_as_bool(x_from_double(NAN)) != 1)
            return 63;
        void *child = xrt_alloc(8, XRT_KIND_GENERIC, NULL, 0);
        XValue *box = x_from_ptr_owned(child);
        if (x_as_ptr(box) != child || xrt_live_objects() != 2)
            return 64;
        xrt_try_release(box);
        if (xrt_live_objects() != 0)
            return 65;
        printf("mode=boxed live=0\n");
        return 0;
    }

    if (strcmp(mode, "registry_growth") == 0) {
        enum { object_count = 6500 };
        void *objects[object_count];
        for (int i = 0; i < object_count; ++i)
            objects[i] = xrt_alloc_fields(8, XRT_KIND_STRUCT, 0, 0);
        if (xrt_live_objects() != object_count)
            return 61;
        for (int i = object_count - 1; i >= 0; --i)
            xrt_try_release(objects[i]);
        if (xrt_live_objects() != 0 || xrt_live_allocations() != 0)
            return 62;
        printf("mode=registry_growth live=0\n");
        return 0;
    }

    if (strcmp(mode, "reuse_shared") == 0) {
        void *original = xrt_alloc_fields(16, XRT_KIND_STRUCT, 0, 0);
        XrtHeader *header = xrt_header_of(original);
        xrt_try_retain(original);
        void *replacement = xrt_reuse_fields(original, 16, XRT_KIND_STRUCT, 0, 0);
        if (!replacement || replacement == original || xrt_rc(header) != 1)
            return 58;
        xrt_try_release(original);
        xrt_try_release(replacement);
        if (xrt_live_allocations() != 0)
            return 59;
        printf("mode=reuse_shared same=0 live=0\n");
        return 0;
    }

    if (strcmp(mode, "fields") == 0) {
        /* Every allocation is a struct with field 0 holding the next object;
         * releasing the root must release the whole chain exactly once. */
        void *leaf = xrt_alloc_fields(8, XRT_KIND_STRING, 0, 0);
        void *middle = xrt_alloc_fields(8, XRT_KIND_STRUCT, 1ULL, 0);
        void *root = xrt_alloc_fields(16, XRT_KIND_STRUCT, 1ULL, 0);
        long long tag = 42;
        if (!leaf || !middle || !root)
            return 60;
        memcpy((char *)middle, &leaf, sizeof(leaf));
        memcpy((char *)root, &middle, sizeof(middle));
        memcpy((char *)root + 8, &tag, sizeof(tag));
        if (xrt_live_objects() != 3)
            return 61;

        x_perceus_retain(middle);
        x_perceus_release(middle);
        if (xrt_live_objects() != 3)
            return 62;

        x_perceus_release(root);
        if (xrt_live_objects() != 0)
            return 63;
        if (xrt_live_allocations() != 0)
            return 64;

        /* Untracked pointers (stack, statics, foreign memory) are ignored. */
        {
            int stack_value = 7;
            x_perceus_retain(&stack_value);
            x_perceus_release(&stack_value);
        }
        printf("mode=fields live=0\n");
        return 0;
    }

    if (strcmp(mode, "reuse_fields") == 0) {
        /* A uniquely-owned aggregate is recycled in place: its old masked
         * fields are released, the payload is zeroed, and the registry entry
         * adopts the new mask so the new child is released with the block. */
        void *leaf = xrt_alloc_fields(8, XRT_KIND_STRING, 0, 0);
        void *middle = xrt_alloc_fields(8, XRT_KIND_STRUCT, 1ULL, 0);
        void *root = xrt_alloc_fields(16, XRT_KIND_STRUCT, 1ULL, 0);
        void *replacement = xrt_alloc_fields(8, XRT_KIND_STRING, 0, 0);
        void *reused;
        void *slot = NULL;

        if (!leaf || !middle || !root || !replacement)
            return 70;
        memcpy((char *)middle, &leaf, sizeof(leaf));
        memcpy((char *)root, &middle, sizeof(middle));
        if (xrt_live_objects() != 4)
            return 71;

        reused = xrt_reuse_fields(root, 16, XRT_KIND_STRUCT, 1ULL, 0);
        if (reused != root)
            return 72; /* uniquely-owned block must be recycled */
        if (xrt_live_objects() != 2)
            return 73; /* old middle+leaf released; root and replacement live */
        memcpy(&slot, root, sizeof(slot));
        if (slot != NULL)
            return 74; /* the recycled payload is zeroed */

        memcpy((char *)root, &replacement, sizeof(replacement));
        x_perceus_release(root);
        if (xrt_live_objects() != 0)
            return 75; /* new mask owns the replacement */
        if (xrt_live_allocations() != 0)
            return 76;
        printf("mode=reuse_fields same=1 live=0\n");
        return 0;
    }

    {
        int *payload =
            (int *)xrt_alloc(sizeof(int), XRT_KIND_VALUE, count_drop,
                             XRT_RC_FLAG_ATOMIC | XRT_RC_FLAG_PINNED);
        XrtHeader *header = xrt_header_of(payload);
        if (!payload || !header)
            return 22;
        *payload = 42;
        if (*payload != 42)
            return 23;
        if (xrt_rc(header) != 1)
            return 24;
        if (header->kind != XRT_KIND_VALUE)
            return 25;
        if (!(header->flags & XRT_RC_FLAG_PINNED))
            return 26;
        if (header->len != sizeof(int))
            return 27;
        if (xrt_data(header) != (void *)payload)
            return 28;

        xrt_retain(header);
        xrt_retain(header);
        if (xrt_rc(header) != 3)
            return 29;
        xrt_release(header);
        xrt_release(header);
        if (xrt_rc(header) != 1)
            return 30;
        if (drop_count != 0)
            return 31;
        xrt_release(header);
        if (drop_count != 1)
            return 32;
        if (xrt_live_allocations() != 0)
            return 33;
    }

    {
        /* Static objects are never retained or reclaimed. */
        XrtHeader static_header;
        memset(&static_header, 0, sizeof(static_header));
        static_header.flags = XRT_RC_FLAG_STATIC;
        xrt_retain(&static_header);
        xrt_release(&static_header);
        if (xrt_rc(&static_header) != 0)
            return 34;
    }

    printf("mode=ok drops=%d live=%lld bytes=%lld\n", drop_count,
           xrt_live_allocations(), xrt_live_bytes());
    return 0;
}
