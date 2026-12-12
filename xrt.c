/* xrt.c — X language native runtime implementation.
 *
 * See xrt.h for the public surface. Formatting mirrors the tree-walking
 * interpreter's `format_value` so native output is byte-for-byte identical:
 *   - integers:        12
 *   - floats:          21.0  (integer-valued -> one decimal; else shortest)
 *   - booleans:        true / false
 *   - strings/chars:   printed verbatim (no surrounding quotes)
 *   - lists:           [a, b, c]
 *   - maps:            {k: v, k2: v2}
 */
#include "xrt.h"

#if defined(__SSE2__)
#include <emmintrin.h>
#endif

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if defined(_WIN32)
#include <windows.h>
#include <malloc.h>
#else
#include <time.h>
#include <pthread.h>
#endif

struct XValue {
    XTag tag;
    union {
        long long i;
        double d;
        char *s;
        void *p;
        struct XList *list;
        struct XMap *map;
    } u;
};

struct XList {
    /* DYN lists store contiguous 16-byte XValues; typed lists store raw
     * 8-byte slots selected by `kind` (long long, double, char ptr, void ptr). */
    void *data;
    long long len;
    long long cap;
    unsigned char kind;
};

_Static_assert(sizeof(XValue) == XRT_VALUE_SIZE, "XValue layout");
_Static_assert(offsetof(XValue, u) == XRT_VALUE_PAYLOAD, "XValue payload offset");
_Static_assert(offsetof(struct XList, data) == XRT_LIST_DATA, "XList data offset");
_Static_assert(offsetof(struct XList, len) == XRT_LIST_LEN, "XList len offset");
_Static_assert(offsetof(struct XList, cap) == XRT_LIST_CAP, "XList cap offset");
_Static_assert(offsetof(struct XList, kind) == XRT_LIST_KIND, "XList kind offset");

struct XMapEntry {
    XValue key;
    XValue val;
    unsigned long long hash;
};

struct XMap {
    struct XMapEntry *entries;
    long long len;
    long long cap;
    /* Open-addressed index into `entries`; slot value 0 means empty,
     * otherwise it is (entry index + 1).  Keeping the entries array in
     * insertion order preserves the interpreter's map printing order. */
    long long *slots;
    long long slot_cap;
};

#ifdef X_LIBX_RC_HEADER
#define x_xalloc x_alloc_bytes
#else
/* Values are never freed (Perceus-style ownership is not yet wired into the
 * C runtime), so all runtime-owned allocations come from a bump arena.  A
 * single bump costs a few instructions instead of a full malloc, which
 * matters for allocation-heavy string/list code.  Objects that need to grow
 * (list element storage, map entry arrays, formatting buffers) keep using
 * malloc/realloc because realloc cannot move arena memory. */
#define X_ARENA_CHUNK ((size_t)1 << 20)
static char *x_arena_cur = NULL;
static size_t x_arena_left = 0;

#if defined(_WIN32)
static SRWLOCK x_arena_lock = SRWLOCK_INIT;
#define X_ARENA_LOCK() AcquireSRWLockExclusive(&x_arena_lock)
#define X_ARENA_UNLOCK() ReleaseSRWLockExclusive(&x_arena_lock)
#else
static pthread_mutex_t x_arena_lock = PTHREAD_MUTEX_INITIALIZER;
#define X_ARENA_LOCK() pthread_mutex_lock(&x_arena_lock)
#define X_ARENA_UNLOCK() pthread_mutex_unlock(&x_arena_lock)
#endif

static void *x_xalloc(size_t n) {
    n = (n + 15u) & ~(size_t)15u;
    if (n == 0)
        n = 16;
    /* Multiple threads may allocate concurrently once a task pool runs; the
     * bump pointer and the chunk remainder move together under the lock. The
     * returned block stays valid after the lock is released (chunks are
     * never freed). */
    X_ARENA_LOCK();
    if (n > x_arena_left) {
        size_t chunk = n > X_ARENA_CHUNK ? n : X_ARENA_CHUNK;
        x_arena_cur = (char *)malloc(chunk);
        if (!x_arena_cur) {
            X_ARENA_UNLOCK();
            fprintf(stderr, "xrt: out of memory\n");
            abort();
        }
        x_arena_left = chunk;
    }
    void *p = x_arena_cur;
    x_arena_cur += n;
    x_arena_left -= n;
    X_ARENA_UNLOCK();
    return p;
}

/* Compiler-generated object allocation (LIR `Alloc`).  The arena never
 * hands memory back, matching the current no-op Perceus release. */
void *x_alloc_bytes(size_t n) { return x_xalloc(n); }
#endif

/* -------------------------------------------------- reference-counted heap */
/* `xrt_alloc` is the reclaimable allocation path described by XCA2 §5.8.2.
 * The header layout is mirrored by `x-abi` and checked at startup; the
 * compiler does not emit calls yet (Perceus dup/drop insertion is the next
 * M4 step), so this is a self-contained foundation that the existing arena
 * path does not depend on. */

_Static_assert(sizeof(XrtHeader) == XRT_RC_HEADER_SIZE, "XrtHeader size");
_Static_assert(offsetof(XrtHeader, rc) == XRT_RC_OFFSET_RC, "rc offset");
_Static_assert(offsetof(XrtHeader, flags) == XRT_RC_OFFSET_FLAGS, "flags offset");
_Static_assert(offsetof(XrtHeader, kind) == XRT_RC_OFFSET_KIND, "kind offset");
_Static_assert(offsetof(XrtHeader, len) == XRT_RC_OFFSET_LEN, "len offset");
_Static_assert(offsetof(XrtHeader, drop) == XRT_RC_OFFSET_DROP, "drop offset");
_Static_assert(offsetof(XrtHeader, reserved) == XRT_RC_OFFSET_RESERVED,
               "reserved offset");
_Static_assert(_Alignof(XrtHeader) <= XRT_RC_HEADER_ALIGN,
               "XrtHeader alignment");

#ifndef X_LIBX_RC_HEADER
#if defined(_WIN32)
static SRWLOCK xrt_rc_lock = SRWLOCK_INIT;
#define XRT_RC_LOCK() AcquireSRWLockExclusive(&xrt_rc_lock)
#define XRT_RC_UNLOCK() ReleaseSRWLockExclusive(&xrt_rc_lock)
#else
static pthread_mutex_t xrt_rc_lock = PTHREAD_MUTEX_INITIALIZER;
#define XRT_RC_LOCK() pthread_mutex_lock(&xrt_rc_lock)
#define XRT_RC_UNLOCK() pthread_mutex_unlock(&xrt_rc_lock)
#endif

typedef struct XrtDebugAllocation {
    void *base;
    size_t size;
    int dead;
    struct XrtDebugAllocation *next;
} XrtDebugAllocation;

static XrtDebugAllocation *xrt_debug_live = NULL;
static long long xrt_debug_count = 0;
static long long xrt_debug_bytes = 0;

static void xrt_debug_report(void);

static int xrt_debug_state = -1; /* -1 unknown, 0 disabled, 1 enabled */
static int xrt_debug_registered = 0;

/* `XRT_DEBUG_TRACE=1` logs individual allocation/retain/release events. It is
 * a diagnostics aid for ownership bugs and is independent of the summary
 * report. */
static int xrt_trace_state = -1;

static int xrt_trace_enabled(void) {
    int state = xrt_trace_state;
    if (state >= 0)
        return state;
    {
        const char *value = getenv("XRT_DEBUG_TRACE");
        state = value && value[0] != '\0' && value[0] != '0' ? 1 : 0;
    }
    xrt_trace_state = state;
    return state;
}

static int xrt_debug_enabled(void) {
    int state = xrt_debug_state;
    if (state >= 0)
        return state;
    XRT_RC_LOCK();
    if (xrt_debug_state < 0) {
        const char *value = getenv("XRT_DEBUG_ALLOC");
        xrt_debug_state =
            value && value[0] != '\0' && value[0] != '0' ? 1 : 0;
        if (xrt_debug_state && !xrt_debug_registered) {
            xrt_debug_registered = 1;
            atexit(xrt_debug_report);
        }
    }
    state = xrt_debug_state;
    XRT_RC_UNLOCK();
    return state;
}

static void xrt_debug_track_alloc(void *base, size_t size) {
    XrtDebugAllocation *node = (XrtDebugAllocation *)malloc(sizeof(*node));
    if (!node) {
        fprintf(stderr, "xrt: debug allocator out of memory\n");
        abort();
    }
    node->base = base;
    node->size = size;
    node->dead = 0;
    XRT_RC_LOCK();
    node->next = xrt_debug_live;
    xrt_debug_live = node;
    xrt_debug_count++;
    xrt_debug_bytes += (long long)size;
    XRT_RC_UNLOCK();
}

/* Reports whether `base` is currently tracked and live without dereferencing
 * it; a missing or already released entry is a double free or a release of
 * memory the runtime never allocated. */
static int xrt_debug_is_live(void *base) {
    XrtDebugAllocation *node;
    int live = 0;
    XRT_RC_LOCK();
    node = xrt_debug_live;
    while (node && node->base != base)
        node = node->next;
    if (node && !node->dead)
        live = 1;
    XRT_RC_UNLOCK();
    return live;
}

static void xrt_debug_invalid(const char *operation, void *base) {
    fprintf(stderr,
            "xrt: debug allocator: %s of untracked or already freed object %p\n",
            operation, base);
    abort();
}

static void x_libx_rc_report_counts(long long count, long long bytes) {
    if (count == 0) {
        fprintf(stderr,
                "xrt: debug allocator: 0 live allocation(s), 0 byte(s)\n");
    } else {
        fprintf(stderr,
                "xrt: debug allocator: %lld live allocation(s), %lld byte(s) "
                "leaked\n",
                count, bytes);
    }
}

/* Marks a block dead. In debug mode the memory stays mapped until exit so a
 * second release can be diagnosed instead of touching unmapped memory. */
static void xrt_debug_mark_dead(void *base) {
    XrtDebugAllocation *node;
    XRT_RC_LOCK();
    node = xrt_debug_live;
    while (node && node->base != base)
        node = node->next;
    if (!node || node->dead) {
        XRT_RC_UNLOCK();
        xrt_debug_invalid("release", base);
        return;
    }
    node->dead = 1;
    xrt_debug_count--;
    xrt_debug_bytes -= (long long)node->size;
    XRT_RC_UNLOCK();
}

static void xrt_debug_report(void) {
    long long count;
    long long bytes;
    int enabled = xrt_debug_enabled();
    if (!enabled)
        return;
    XRT_RC_LOCK();
    count = xrt_debug_count;
    bytes = xrt_debug_bytes;
    XRT_RC_UNLOCK();
    x_libx_rc_report_counts(count, bytes);
    /* Released blocks are deliberately left for process teardown: freeing
     * them here can race a second release and would hide the "already freed"
     * diagnostic behind an unmapped address. The OS reclaims both the payload
     * and the registry node. */
}

static void *xrt_alloc_aligned(size_t size) {
#if defined(_WIN32)
    return _aligned_malloc(size, XRT_RC_HEADER_ALIGN);
#elif defined(__wasi__) || defined(__wasm__)
    return aligned_alloc(XRT_RC_HEADER_ALIGN, size);
#else
    void *p = NULL;
    if (posix_memalign(&p, XRT_RC_HEADER_ALIGN, size) != 0)
        return NULL;
    return p;
#endif
}

static void xrt_free_aligned(void *p) {
#if defined(_WIN32)
    _aligned_free(p);
#else
    free(p);
#endif
}
#endif

/* Adds `delta` to the count and returns the new value. */
#ifdef X_LIBX_RC_HEADER
extern unsigned int xrt_rc_add(XrtHeader *header, int delta);
#else
static unsigned int xrt_rc_add(XrtHeader *header, int delta) {
    if (header->flags & XRT_RC_FLAG_ATOMIC) {
#if defined(_WIN32)
        if (delta > 0)
            return (unsigned int)InterlockedIncrement(
                (volatile LONG *)&header->rc);
        return (unsigned int)InterlockedDecrement((volatile LONG *)&header->rc);
#else
        if (delta > 0)
            return __atomic_add_fetch(&header->rc, 1u, __ATOMIC_RELAXED);
        return __atomic_sub_fetch(&header->rc, 1u, __ATOMIC_RELAXED);
#endif
    }
    if (delta > 0) {
        header->rc += 1u;
        return header->rc;
    }
    if (header->rc == 0)
        return 0;
    header->rc -= 1u;
    return header->rc;
}

#endif

#ifndef X_LIBX_RC_HEADER
XrtHeader *xrt_header_of(const void *object) {
    if (!object)
        return NULL;
    return (XrtHeader *)((char *)object - XRT_RC_HEADER_SIZE);
}

void *xrt_data(XrtHeader *header) {
    if (!header)
        return NULL;
    return (char *)header + XRT_RC_HEADER_SIZE;
}

unsigned int xrt_rc(const XrtHeader *header) {
    return header ? header->rc : 0;
}
#endif

#ifndef X_LIBX_RC_HEADER
void xrt_retain(XrtHeader *header) {
    if (!header || (header->flags & XRT_RC_FLAG_STATIC))
        return;
    if (xrt_debug_enabled() && !xrt_debug_is_live(header))
        xrt_debug_invalid("retain", header);
    (void)xrt_rc_add(header, 1);
}
#endif

/* ------------------------------------------------ live-object registry */
/* `x_perceus_retain`/`release` receive an untyped pointer: a compiler-
 * generated aggregate, a runtime string, an XValue handle, or a static/
 * foreign pointer. Only pointers that this runtime allocated may be touched.
 * A payload registry gives that test without dereferencing anything before
 * the object: lookups hit only live `xrt_alloc*` payloads, and untracked
 * pointers become safe no-ops. Once most allocations move to the RC heap the
 * registry can be replaced by header tagging/alignment proofs. */
typedef struct XrtLiveObject {
    void *payload;
    XrtHeader *header;
    unsigned long long field_mask;
    struct XrtLiveObject *next;
} XrtLiveObject;

#ifdef X_LIBX_RC_HEADER
_Static_assert(offsetof(XrtLiveObject, header) == 8, "libx registry header offset");
_Static_assert(offsetof(XrtLiveObject, field_mask) == 16, "libx registry mask offset");
#endif

/* The registry is a chained hash table keyed by a mixed payload address. The
 * bucket array grows on demand: small binaries (and Wasm modules, where static
 * zeroed data becomes linear memory) must not reserve a large table, while
 * workloads that keep many objects live at once would otherwise degrade to
 * long pointer-chasing chains with a fixed small table. */
#define XRT_REGISTRY_INITIAL_BUCKETS 4096u

#ifndef X_LIBX_RC_HEADER
static XrtLiveObject **xrt_registry = NULL;
static unsigned int xrt_registry_buckets = 0;
/* Released payloads are remembered only under `XRT_DEBUG_ALLOC` so a second
 * release is diagnosed instead of silently ignored. The dead table is
 * allocated on demand and keeps its own (fixed) bucket count: diagnostics
 * only need to find dead entries again, never to rehash them. */
static XrtLiveObject **xrt_dead_registry = NULL;
static unsigned int xrt_dead_buckets = 0;
static long long xrt_registry_count = 0;
#endif

#ifndef X_LIBX_RC_HEADER
#if defined(_WIN32)
static SRWLOCK xrt_registry_lock = SRWLOCK_INIT;
#define XRT_REGISTRY_LOCK() AcquireSRWLockExclusive(&xrt_registry_lock)
#define XRT_REGISTRY_UNLOCK() ReleaseSRWLockExclusive(&xrt_registry_lock)
#else
static pthread_mutex_t xrt_registry_lock = PTHREAD_MUTEX_INITIALIZER;
#define XRT_REGISTRY_LOCK() pthread_mutex_lock(&xrt_registry_lock)
#define XRT_REGISTRY_UNLOCK() pthread_mutex_unlock(&xrt_registry_lock)
#endif
#endif

#ifdef X_LIBX_RC_HEADER

extern void xrt_registry_insert(void *payload, XrtHeader *header,
                                unsigned long long field_mask);
extern XrtLiveObject *xrt_registry_find_locked(void *payload);
extern XrtLiveObject *xrt_dead_find_locked(void *payload);
extern void xrt_dead_registry_insert_locked(void *payload, XrtLiveObject *node);
extern XrtLiveObject *xrt_registry_take_locked(void *payload);
#else
static uint64_t xrt_registry_hash(const void *payload) {
    /* Heap addresses are clustered (the Windows low-fragmentation heap hands
     * out nearby blocks), so the low address bits alone collide badly once a
     * large tree is live. Mix the pointer first; the multiplier is the 64-bit
     * Fibonacci hash constant. */
    uint64_t mixed = (uint64_t)(uintptr_t)payload;
    mixed ^= mixed >> 33;
    mixed *= 0xff51afd7ed558ccdULL;
    mixed ^= mixed >> 33;
    return mixed;
}

static size_t xrt_registry_bucket(const void *payload, unsigned int buckets) {
    return (size_t)(xrt_registry_hash(payload) & (buckets - 1u));
}

/* Grows the live table once the load factor would exceed three quarters.
 * Runs under the registry lock: every live node is relinked into the larger
 * table. Growth is amortized O(1) per insertion because the table doubles. */
static void xrt_registry_reserve_locked(void) {
    unsigned int buckets;
    XrtLiveObject **table;
    unsigned int index;
    if (xrt_registry_buckets != 0 &&
        xrt_registry_count + 1 <= (long long)xrt_registry_buckets * 3 / 4) {
        return;
    }
    buckets = xrt_registry_buckets ? xrt_registry_buckets * 2
                                   : XRT_REGISTRY_INITIAL_BUCKETS;
    table = (XrtLiveObject **)calloc(buckets, sizeof(*table));
    if (!table) {
        fprintf(stderr, "xrt: out of memory\n");
        abort();
    }
    for (index = 0; index < xrt_registry_buckets; index++) {
        XrtLiveObject *node = xrt_registry[index];
        while (node) {
            XrtLiveObject *next = node->next;
            size_t bucket = xrt_registry_bucket(node->payload, buckets);
            node->next = table[bucket];
            table[bucket] = node;
            node = next;
        }
    }
    free(xrt_registry);
    xrt_registry = table;
    xrt_registry_buckets = buckets;
}

static void xrt_registry_insert(void *payload, XrtHeader *header,
                                unsigned long long field_mask) {
    XrtLiveObject *node = (XrtLiveObject *)malloc(sizeof(*node));
    size_t bucket;
    if (!node) {
        fprintf(stderr, "xrt: out of memory\n");
        abort();
    }
    node->payload = payload;
    node->header = header;
    node->field_mask = field_mask;
    XRT_REGISTRY_LOCK();
    xrt_registry_reserve_locked();
    bucket = xrt_registry_bucket(payload, xrt_registry_buckets);
    node->next = xrt_registry[bucket];
    xrt_registry[bucket] = node;
    xrt_registry_count++;
    XRT_REGISTRY_UNLOCK();
}

static XrtLiveObject *xrt_registry_find_locked(void *payload) {
    XrtLiveObject *node;
    if (xrt_registry_buckets == 0)
        return NULL;
    node = xrt_registry[xrt_registry_bucket(payload, xrt_registry_buckets)];
    while (node && node->payload != payload)
        node = node->next;
    return node;
}

static XrtLiveObject *xrt_dead_find_locked(void *payload) {
    XrtLiveObject *node;
    if (xrt_dead_buckets == 0)
        return NULL;
    node = xrt_dead_registry[xrt_registry_bucket(payload, xrt_dead_buckets)];
    while (node && node->payload != payload)
        node = node->next;
    return node;
}

/* Appends a released node to the dead table (debug mode only). The table is
 * created on first use; its bucket count is fixed afterwards so entries stay
 * reachable by the same mask. */
static void xrt_dead_registry_insert_locked(void *payload,
                                            XrtLiveObject *node) {
    size_t bucket;
    if (xrt_dead_registry == NULL) {
        xrt_dead_buckets = xrt_registry_buckets ? xrt_registry_buckets
                                                : XRT_REGISTRY_INITIAL_BUCKETS;
        xrt_dead_registry = (XrtLiveObject **)calloc(
            xrt_dead_buckets, sizeof(*xrt_dead_registry));
        if (!xrt_dead_registry) {
            fprintf(stderr, "xrt: out of memory\n");
            abort();
        }
    }
    bucket = xrt_registry_bucket(payload, xrt_dead_buckets);
    node->next = xrt_dead_registry[bucket];
    xrt_dead_registry[bucket] = node;
}

static XrtLiveObject *xrt_registry_take_locked(void *payload) {
    size_t bucket;
    XrtLiveObject **link;
    if (xrt_registry_buckets == 0)
        return NULL;
    bucket = xrt_registry_bucket(payload, xrt_registry_buckets);
    link = &xrt_registry[bucket];
    while (*link && (*link)->payload != payload)
        link = &(*link)->next;
    if (!*link)
        return NULL;
    XrtLiveObject *node = *link;
    *link = node->next;
    xrt_registry_count--;
    return node;
}
#endif

static int xrt_registry_is_dead_locked(void *payload) {
    return xrt_dead_find_locked(payload) != NULL;
}

#ifdef X_LIBX_RC_HEADER
extern void xrt_drop_fields(void *payload, unsigned long long field_mask,
                            unsigned int kind);
#else
/* Releases the references stored in the marked 8-byte slots of an aggregate.
 * Slots holding untracked pointers are ignored by `xrt_try_release`. */
static void xrt_drop_fields(void *payload, unsigned long long field_mask,
                            unsigned int kind) {
    unsigned int index = 0;
    if (kind != XRT_KIND_STRUCT)
        return;
    while (field_mask != 0) {
        if ((field_mask & 1u) != 0) {
            void *child = NULL;
            memcpy(&child, (char *)payload + (size_t)index * 8u, sizeof(child));
            if (child)
                xrt_try_release(child);
        }
        field_mask >>= 1;
        index++;
    }
}
#endif

#ifndef X_LIBX_RC_HEADER
void xrt_try_retain(void *object) {
    XrtHeader *header = NULL;
    int debug;
    if (!object)
        return;
    debug = xrt_debug_enabled();
    if (xrt_trace_enabled())
        fprintf(stderr, "xrt: retain %p\n", object);
    XRT_REGISTRY_LOCK();
    XrtLiveObject *node = xrt_registry_find_locked(object);
    if (node) {
        header = node->header;
        (void)xrt_rc_add(header, 1);
        XRT_REGISTRY_UNLOCK();
        return;
    }
    if (debug) {
        XrtLiveObject *dead = xrt_dead_find_locked(object);
        if (dead) {
            fprintf(stderr,
                    "xrt: debug allocator: retain of freed object %p (kind=%u len=%u)\n",
                    object, dead->header ? dead->header->kind : 0u,
                    dead->header ? dead->header->len : 0u);
            xrt_debug_invalid("retain", object);
        }
    }
    XRT_REGISTRY_UNLOCK();
}
#endif

#ifndef X_LIBX_RC_HEADER
void xrt_try_release(void *object) {
    XrtHeader *header;
    unsigned long long field_mask;
    unsigned int kind;
    XrtLiveObject *node;
    int debug;

    if (!object)
        return;
    debug = xrt_debug_enabled();
    XRT_REGISTRY_LOCK();
    node = xrt_registry_find_locked(object);
    if (!node) {
        if (debug && xrt_registry_is_dead_locked(object))
            xrt_debug_invalid("release", object);
        XRT_REGISTRY_UNLOCK();
        return;
    }
    header = node->header;
    if (header->flags & XRT_RC_FLAG_STATIC) {
        XRT_REGISTRY_UNLOCK();
        return;
    }
    if (xrt_rc_add(header, -1) != 0) {
        XRT_REGISTRY_UNLOCK();
        return;
    }
    field_mask = node->field_mask;
    kind = header->kind;
    xrt_registry_take_locked(object);
    XRT_REGISTRY_UNLOCK();

    if (xrt_trace_enabled())
        fprintf(stderr, "xrt: free %p (kind=%u len=%u)\n", object, kind,
                header->len);

    if (header->drop)
        header->drop(header);
    else
        xrt_drop_fields(object, field_mask, kind);

    if (debug) {
        xrt_debug_mark_dead(header);
        XRT_REGISTRY_LOCK();
        xrt_dead_registry_insert_locked(object, node);
        XRT_REGISTRY_UNLOCK();
        return;
    }
    xrt_free_aligned(header);
    free(node);
}
#endif

#ifndef X_LIBX_RC_HEADER
long long xrt_live_objects(void) {
    long long count;
    XRT_REGISTRY_LOCK();
    count = xrt_registry_count;
    XRT_REGISTRY_UNLOCK();
    return count;
}
#endif

#ifndef X_LIBX_RC_HEADER
static void *xrt_alloc_impl(size_t size, unsigned int kind, XrtDropFn drop,
                            unsigned int flags,
                            unsigned long long field_mask) {
    size_t payload = (size + (XRT_RC_HEADER_ALIGN - 1)) &
                     ~(size_t)(XRT_RC_HEADER_ALIGN - 1);
    size_t total;
    XrtHeader *header;
    void *object;
    if (payload == 0)
        payload = XRT_RC_HEADER_ALIGN;
    total = XRT_RC_HEADER_SIZE + payload;
    header = (XrtHeader *)xrt_alloc_aligned(total);
    if (!header) {
        fprintf(stderr, "xrt: out of memory\n");
        abort();
    }
    header->rc = 1;
    header->flags = flags;
    header->kind = kind;
    header->len = size > UINT32_MAX ? UINT32_MAX : (uint32_t)size;
    header->drop = drop;
    header->reserved = (uint64_t)payload;
    if (xrt_debug_enabled())
        xrt_debug_track_alloc(header, total);
    object = (char *)header + XRT_RC_HEADER_SIZE;
    if (xrt_trace_enabled())
        fprintf(stderr, "xrt: alloc %p (kind=%u size=%zu mask=%llu)\n", object,
                kind, size, field_mask);
    /* Aggregate allocations do not initialize every field. The reference
     * mask destructor reads masked fields as pointers, so uninitialized
     * payload bytes must be zero (treated as "no child"). */
    memset(object, 0, payload);
    if ((flags & XRT_RC_FLAG_STATIC) == 0)
        xrt_registry_insert(object, header, field_mask);
    return object;
}

void *xrt_alloc(size_t size, unsigned int kind, XrtDropFn drop,
                unsigned int flags) {
    return xrt_alloc_impl(size, kind, drop, flags, 0);
}

void *xrt_alloc_fields(size_t size, unsigned int kind,
                       unsigned long long field_mask, unsigned int flags) {
    return xrt_alloc_impl(size, kind, NULL, flags, field_mask);
}
#endif

#ifndef X_LIBX_RC_HEADER
void xrt_release(XrtHeader *header) {
    if (!header || (header->flags & XRT_RC_FLAG_STATIC))
        return;
    xrt_try_release((char *)header + XRT_RC_HEADER_SIZE);
}
#endif

#ifndef X_LIBX_RC_HEADER
void *xrt_reuse(void *object, size_t size, unsigned int kind, XrtDropFn drop,
                unsigned int flags) {
    XrtHeader *header = xrt_header_of(object);
    size_t payload;
    int debug;

    if (!header || (header->flags & XRT_RC_FLAG_STATIC))
        return xrt_alloc(size, kind, drop, flags);

    debug = xrt_debug_enabled();
    if (debug && !xrt_debug_is_live(header))
        xrt_debug_invalid("reuse", header);

    /* Reuse requires unique ownership. A shared object cannot donate its
     * storage: release the caller's reference and allocate a fresh object. */
    if (xrt_rc(header) != 1) {
        xrt_release(header);
        return xrt_alloc(size, kind, drop, flags);
    }

    payload = (size + (XRT_RC_HEADER_ALIGN - 1)) &
              ~(size_t)(XRT_RC_HEADER_ALIGN - 1);
    if (payload == 0)
        payload = XRT_RC_HEADER_ALIGN;

    if (payload > (size_t)header->reserved) {
        /* Grow: consume the old object (running its destructor and leaving
         * the registry) and allocate a fresh block. */
        xrt_try_release(object);
        return xrt_alloc(size, kind, drop, flags);
    }

    /* The old contents are overwritten, so run their destructor first. */
    if (header->drop)
        header->drop(header);

    header->rc = 1;
    header->flags = flags;
    header->kind = kind;
    header->len = size > UINT32_MAX ? UINT32_MAX : (uint32_t)size;
    header->drop = drop;
    /* `reserved` keeps the capacity of the recycled block. */
    XRT_REGISTRY_LOCK();
    {
        XrtLiveObject *node = xrt_registry_find_locked(object);
        if (node)
            node->field_mask = 0;
    }
    XRT_REGISTRY_UNLOCK();
    return (char *)header + XRT_RC_HEADER_SIZE;
}

/* Aggregate counterpart to `xrt_reuse`: recycles a uniquely-owned struct
 * payload in place, or consumes the caller's reference and allocates a fresh
 * block. The old masked fields are released before the payload is overwritten,
 * and the registry entry is updated to the new field mask, so the recycled
 * block releases its new children exactly like a fresh allocation. */
void *xrt_reuse_fields(void *object, size_t size, unsigned int kind,
                       unsigned long long field_mask, unsigned int flags) {
    XrtHeader *header;
    XrtLiveObject *node;
    unsigned long long old_mask;
    unsigned int old_kind;
    size_t payload;

    if (!object)
        return xrt_alloc_fields(size, kind, field_mask, flags);

    payload = (size + (XRT_RC_HEADER_ALIGN - 1)) &
              ~(size_t)(XRT_RC_HEADER_ALIGN - 1);
    if (payload == 0)
        payload = XRT_RC_HEADER_ALIGN;

    XRT_REGISTRY_LOCK();
    node = xrt_registry_find_locked(object);
    if (!node) {
        int dead = xrt_debug_enabled() && xrt_registry_is_dead_locked(object);
        XRT_REGISTRY_UNLOCK();
        if (dead)
            xrt_debug_invalid("reuse", object);
        return xrt_alloc_fields(size, kind, field_mask, flags);
    }
    header = node->header;
    if ((header->flags & XRT_RC_FLAG_STATIC) || xrt_rc(header) != 1 ||
        payload > (size_t)header->reserved) {
        /* Shared, static or too small: consume this reference and allocate a
         * fresh object. */
        XRT_REGISTRY_UNLOCK();
        xrt_try_release(object);
        return xrt_alloc_fields(size, kind, field_mask, flags);
    }

    old_mask = node->field_mask;
    old_kind = header->kind;
    node->field_mask = field_mask;
    XRT_REGISTRY_UNLOCK();

    if (header->drop)
        header->drop(header);
    else
        xrt_drop_fields(object, old_mask, old_kind);

    if (xrt_trace_enabled())
        fprintf(stderr, "xrt: reuse %p (kind=%u size=%zu mask=%llu)\n", object,
                kind, size, field_mask);

    header->rc = 1;
    header->flags = flags;
    header->kind = kind;
    header->len = size > UINT32_MAX ? UINT32_MAX : (uint32_t)size;
    header->drop = NULL;
    /* Uninitialized fields must read as "no child" for the mask destructor. */
    memset(object, 0, payload);
    return object;
}
#endif

#ifndef X_LIBX_RC_HEADER
/* Reuse hook for allocations that are not aggregates (the LIR `Reuse`
 * placeholder). Aggregate reuse is rewritten to `xrt_reuse_fields`; this
 * fallback consumes the source reference and returns fresh arena memory. */
void *x_reuse_bytes(void *object, size_t size) {
    if (object)
        xrt_try_release(object);
    return x_alloc_bytes(size);
}
#endif

#ifndef X_LIBX_RC_HEADER
long long xrt_live_allocations(void) {
    long long count;
    if (!xrt_debug_enabled())
        return 0;
    XRT_RC_LOCK();
    count = xrt_debug_count;
    XRT_RC_UNLOCK();
    return count;
}

long long xrt_live_bytes(void) {
    long long bytes;
    if (!xrt_debug_enabled())
        return 0;
    XRT_RC_LOCK();
    bytes = xrt_debug_bytes;
    XRT_RC_UNLOCK();
    return bytes;
}
#endif

#ifdef X_LIBX_RC_HEADER
extern XValue *x_libx_value_alloc(XTag tag);
#define x_alloc x_libx_value_alloc
#else
#define X_VALUE_CHUNK 4096
static XValue *x_value_chunk = NULL;
static size_t x_value_chunk_used = 0;
static size_t x_value_chunk_cap = 0;

static XValue *x_alloc(XTag tag) {
    if (x_value_chunk_used == x_value_chunk_cap) {
        x_value_chunk =
            (XValue *)x_xalloc(sizeof(XValue) * X_VALUE_CHUNK);
        x_value_chunk_used = 0;
        x_value_chunk_cap = X_VALUE_CHUNK;
    }
    XValue *v = &x_value_chunk[x_value_chunk_used++];
    v->tag = tag;
    return v;
}
#endif

/* Return a stable copy of an interior value.  List/map storage is contiguous
 * and reallocates as it grows, so handing out a pointer into it would dangle
 * after the next push/insert (`let a = xs[0]; xs.push(x); use(a)`). */
#ifndef X_LIBX_RC_HEADER
static XValue *x_copy(const XValue *src) {
    XValue *v = x_alloc(src->tag);
    v->u = src->u;
    return v;
}
#endif

#ifndef X_LIBX_RC_HEADER
XValue *x_from_int(long long v) {
    XValue *x = x_alloc(X_INT);
    x->u.i = v;
    return x;
}

XValue *x_from_double(double v) {
    XValue *x = x_alloc(X_DOUBLE);
    x->u.d = v;
    return x;
}

XValue *x_from_bool(long long v) {
    XValue *x = x_alloc(X_BOOL);
    x->u.i = v ? 1 : 0;
    return x;
}

XValue *x_from_char(long long v) {
    XValue *x = x_alloc(X_CHAR);
    x->u.i = v;
    return x;
}

XValue *x_from_str(const char *s) {
    XValue *x = x_alloc(X_STR);
    x->u.s = (char *)(s ? s : "");
    return x;
}

XValue *x_from_ptr(void *p) {
    XValue *x = x_alloc(X_PTR);
    x->u.p = p;
    return x;
}

XValue *x_from_ptr_owned(void *p) {
    /* Field 1 (`u.p`, offset 8) holds the owned pointer; the masked destructor
     * releases it when the box's reference count reaches zero. */
    XValue *x = (XValue *)xrt_alloc_fields(sizeof(XValue), XRT_KIND_STRUCT,
                                           1ULL << 1, 0);
    if (!x)
        return NULL;
    x->tag = X_PTR;
    x->u.p = p;
    return x;
}
#endif

/* ----------------------------------------------------------------- lists */

static XValue *x_map_int_key(long long index);

/* --------------------------------------------------------- list slot ops */

#ifdef X_LIBX_RC_HEADER
extern void x_list_reserve(struct XList *list, long long extra);
#else
static size_t x_kind_slot(unsigned char kind) {
    return kind == XK_DYN ? sizeof(XValue) : XRT_TYPED_SLOT;
}

static void x_list_reserve(struct XList *l, long long extra) {
    if (l->len + extra <= l->cap)
        return;
    long long cap = l->cap ? l->cap : 4;
    while (cap < l->len + extra)
        cap *= 2;
    /* Element storage must be malloc'd: it is grown with realloc, which
     * cannot operate on the bump arena. */
    void *data = realloc(l->data, (size_t)cap * x_kind_slot(l->kind));
    if (!data) {
        fprintf(stderr, "xrt: out of memory\n");
        abort();
    }
    l->data = data;
    l->cap = cap;
}
#endif

static XValue x_make_int(long long i) {
    XValue v;
    v.tag = X_INT;
    v.u.i = i;
    return v;
}

static XValue x_make_double(double d) {
    XValue v;
    v.tag = X_DOUBLE;
    v.u.d = d;
    return v;
}

static XValue x_make_str(const char *s) {
    XValue v;
    v.tag = X_STR;
    v.u.s = (char *)(s ? s : "");
    return v;
}

static XValue x_make_ptr(void *p) {
    XValue v;
    v.tag = X_PTR;
    v.u.p = p;
    return v;
}

/* Box one stored slot into a value (no allocation; strings stay borrowed). */
static XValue x_slot_value(const struct XList *l, long long i) {
    switch (l->kind) {
    case XK_INT:
        return x_make_int(((long long *)l->data)[i]);
    case XK_FLOAT:
        return x_make_double(((double *)l->data)[i]);
    case XK_STR:
        return x_make_str(((char **)l->data)[i]);
    case XK_PTR:
        return x_make_ptr(((void **)l->data)[i]);
    default:
        return ((XValue *)l->data)[i];
    }
}

#ifndef X_LIBX_LIST_WRITES
/* Convert `v` into this list's storage kind. */
static void x_store_value(struct XList *l, long long i, const XValue *v) {
    switch (l->kind) {
    case XK_INT:
        ((long long *)l->data)[i] = x_as_int((XValue *)v);
        break;
    case XK_FLOAT:
        ((double *)l->data)[i] = x_as_double((XValue *)v);
        break;
    case XK_STR:
        ((char **)l->data)[i] = x_as_str((XValue *)v);
        break;
    case XK_PTR:
        ((void **)l->data)[i] = x_as_ptr((XValue *)v);
        break;
    default:
        ((XValue *)l->data)[i] = *v;
        break;
    }
}

static void x_list_append_value(struct XList *l, XValue v) {
    x_list_reserve(l, 1);
    if (l->kind == XK_DYN)
        ((XValue *)l->data)[l->len] = v;
    else
        x_store_value(l, l->len, &v);
    l->len++;
}
#endif

#ifndef X_LIBX_RC_HEADER
XValue *x_list_new_kind(long long kind) {
    XValue *x = x_alloc(X_LIST);
    struct XList *l = (struct XList *)x_xalloc(sizeof(struct XList));
    /* Lists are almost always filled by repeated pushes, so reserve the
     * common small block up front (malloc, since the storage is reallocated
     * as it grows and the bump arena cannot be reallocated). */
    l->kind =
        (kind >= XK_DYN && kind <= XK_PTR) ? (unsigned char)kind : XK_DYN;
    l->data = malloc((size_t)16 * x_kind_slot(l->kind));
    l->len = 0;
    l->cap = l->data ? 16 : 0;
    x->u.list = l;
    return x;
}

XValue *x_list_new(void) { return x_list_new_kind(XK_DYN); }
#endif

#ifndef X_LIBX_LIST_WRITES
void x_list_push(XValue *list, XValue *item) {
    if (!list || list->tag != X_LIST || !item)
        return;
    struct XList *l = list->u.list;
    /* Copy before growing: `item` may point into this same list. */
    XValue value = *item;
    x_list_append_value(l, value);
}

void x_list_push_int(XValue *list, long long value) {
    if (!list || list->tag != X_LIST)
        return;
    x_list_append_value(list->u.list, x_make_int(value));
}

void x_list_push_double(XValue *list, double value) {
    if (!list || list->tag != X_LIST)
        return;
    x_list_append_value(list->u.list, x_make_double(value));
}

void x_list_push_str(XValue *list, const char *value) {
    if (!list || list->tag != X_LIST)
        return;
    x_list_append_value(list->u.list, x_make_str(value));
}

void x_list_push_ptr(XValue *list, long long value) {
    if (!list || list->tag != X_LIST)
        return;
    x_list_append_value(list->u.list,
                        x_make_ptr((void *)(intptr_t)value));
}
#endif

#ifndef X_LIBX_RC_HEADER
/* Unchecked typed-list access: no bounds test and no element-kind coercions.
 * The caller must hold a writable slot index (the `unsafe` contract); the
 * handle is still tag-checked so a NULL/non-list handle is a no-op instead of
 * a wild dereference. */
long long x_list_get_int_unchecked(XValue *list, long long index) {
    if (!list || list->tag != X_LIST)
        return 0;
    return ((long long *)list->u.list->data)[index];
}

double x_list_get_double_unchecked(XValue *list, long long index) {
    if (!list || list->tag != X_LIST)
        return 0.0;
    return ((double *)list->u.list->data)[index];
}

void x_list_set_int_unchecked(XValue *list, long long index, long long value) {
    if (!list || list->tag != X_LIST)
        return;
    ((long long *)list->u.list->data)[index] = value;
}

void x_list_set_double_unchecked(XValue *list, long long index, double value) {
    if (!list || list->tag != X_LIST)
        return;
    ((double *)list->u.list->data)[index] = value;
}
#endif

#ifndef X_LIBX_RC_HEADER
/* A typed list of `n` copies of one value, allocated and filled in one step.
 * The caller frees nothing (lists live in the runtime arena), and the slots
 * are write-once until the program stores into them. */
XValue *x_list_new_filled_int(long long n, long long value) {
    if (n < 0)
        n = 0;
    XValue *list = x_list_new_kind(XK_INT);
    if (!list)
        return list;
    struct XList *l = list->u.list;
    x_list_reserve(l, n);
    long long *data = (long long *)l->data;
    long long base = l->len;
    for (long long i = 0; i < n; i++)
        data[base + i] = value;
    l->len = base + n;
    return list;
}

XValue *x_list_new_filled_double(long long n, double value) {
    if (n < 0)
        n = 0;
    XValue *list = x_list_new_kind(XK_FLOAT);
    if (!list)
        return list;
    struct XList *l = list->u.list;
    x_list_reserve(l, n);
    double *data = (double *)l->data;
    long long base = l->len;
    for (long long i = 0; i < n; i++)
        data[base + i] = value;
    l->len = base + n;
    return list;
}
#endif

#ifndef X_LIBX_RC_HEADER
XValue *x_list_get(XValue *list, long long index) {
    if (!list || list->tag != X_LIST)
        return x_from_int(0);
    struct XList *l = list->u.list;
    if (index < 0 || index >= l->len)
        return x_from_int(0);
    XValue v = x_slot_value(l, index);
    if (l->kind == XK_DYN) {
        XValue *copy = x_alloc(v.tag);
        copy->u = v.u;
        return copy;
    }
    XValue *out = x_alloc(v.tag);
    out->u = v.u;
    return out;
}
#endif

#ifndef X_LIBX_RC_HEADER
/* Fused read + unbox for `xs[i]` used directly in a numeric expression.
 * Codegen rewrites `x_as_double(x_list_get(xs, i))` into a single call so
 * the hot array-loop path pays one extern call and no intermediate value.
 * Semantics match the two-call form exactly. */
double x_list_get_double(XValue *list, long long index) {
    if (!list)
        return 0.0;
    /* Fused calls receive whatever collection the source indexed; keep the
     * same semantics as x_as_double(__index__(...)). */
    if (list->tag == X_MAP) {
        XValue *v = x_map_get(list, x_map_int_key(index));
        if (v && v->tag == X_DOUBLE)
            return v->u.d;
        if (v && v->tag == X_INT)
            return (double)v->u.i;
        return 0.0;
    }
    if (list->tag != X_LIST)
        return 0.0;
    struct XList *l = list->u.list;
    if (index < 0 || index >= l->len)
        return 0.0;
    switch (l->kind) {
    case XK_FLOAT:
        return ((double *)l->data)[index];
    case XK_INT:
        return (double)((long long *)l->data)[index];
    case XK_DYN: {
        XValue *v = &((XValue *)l->data)[index];
        if (v->tag == X_DOUBLE)
            return v->u.d;
        if (v->tag == X_INT)
            return (double)v->u.i;
        return 0.0;
    }
    default:
        return 0.0;
    }
}

long long x_list_get_int(XValue *list, long long index) {
    if (!list)
        return 0;
    if (list->tag == X_MAP) {
        XValue *v = x_map_get(list, x_map_int_key(index));
        if (!v)
            return 0;
        switch (v->tag) {
        case X_INT:
        case X_BOOL:
        case X_CHAR:
            return v->u.i;
        case X_DOUBLE:
            return (long long)v->u.d;
        default:
            return 0;
        }
    }
    if (list->tag == X_STR) {
        /* Matches x_as_int(x_from_char(s[index])); out of range is 0. */
        const char *s = list->u.s ? list->u.s : "";
        size_t len = strlen(s);
        if (index < 0 || (size_t)index >= len)
            return 0;
        return (long long)(unsigned char)s[index];
    }
    if (list->tag != X_LIST)
        return 0;
    struct XList *l = list->u.list;
    if (index < 0 || index >= l->len)
        return 0;
    switch (l->kind) {
    case XK_INT:
        return ((long long *)l->data)[index];
    case XK_FLOAT:
        return (long long)((double *)l->data)[index];
    case XK_DYN: {
        XValue *v = &((XValue *)l->data)[index];
        switch (v->tag) {
        case X_INT:
        case X_BOOL:
        case X_CHAR:
            return v->u.i;
        case X_DOUBLE:
            return (long long)v->u.d;
        default:
            return 0;
        }
    }
    default:
        return 0;
    }
}

char *x_list_get_str(XValue *list, long long index) {
    if (!list || list->tag != X_LIST)
        return (char *)"";
    struct XList *l = list->u.list;
    if (index < 0 || index >= l->len)
        return (char *)"";
    if (l->kind == XK_STR) {
        char *s = ((char **)l->data)[index];
        return s ? s : (char *)"";
    }
    if (l->kind == XK_DYN) {
        XValue *v = &((XValue *)l->data)[index];
        if (v->tag == X_STR)
            return v->u.s ? v->u.s : (char *)"";
    }
    XValue v = x_slot_value(l, index);
    return x_as_str(&v);
}

long long x_list_get_ptr(XValue *list, long long index) {
    if (!list || list->tag != X_LIST)
        return 0;
    struct XList *l = list->u.list;
    if (index < 0 || index >= l->len)
        return 0;
    switch (l->kind) {
    case XK_PTR:
        return (long long)(intptr_t)((void **)l->data)[index];
    case XK_DYN: {
        XValue *v = &((XValue *)l->data)[index];
        if (v->tag == X_PTR)
            return (long long)(intptr_t)v->u.p;
        return 0;
    }
    default:
        return 0;
    }
}
#endif

#ifndef X_LIBX_STR_CHAR_AT
long long x_str_char_at(const char *s, long long index) {
    if (!s || index < 0)
        return 0;
    size_t len = strlen(s);
    if ((size_t)index >= len)
        return 0;
    return (long long)(unsigned char)s[index];
}
#endif

#ifndef X_LIBX_LIST_WRITES
void x_list_set(XValue *list, long long index, XValue *item) {
    if (!list || !item)
        return;
    /* A map indexed with an integer key is lowered through x_list_set
     * (the static type is dynamic); dispatch on the runtime tag. */
    if (list->tag == X_MAP) {
        x_map_put(list, x_map_int_key(index), item);
        return;
    }
    if (list->tag != X_LIST)
        return;
    struct XList *l = list->u.list;
    if (index < 0 || index >= l->len)
        return;
    XValue value = *item;
    x_store_value(l, index, &value);
}

static void x_list_set_boxed(XValue *list, long long index, XValue v) {
    if (!list)
        return;
    if (list->tag == X_MAP) {
        XValue *key = x_map_int_key(index);
        x_map_put(list, key, &v);
        return;
    }
    if (list->tag != X_LIST)
        return;
    struct XList *l = list->u.list;
    if (index < 0 || index >= l->len)
        return;
    x_store_value(l, index, &v);
}

void x_list_set_int(XValue *list, long long index, long long value) {
    x_list_set_boxed(list, index, x_make_int(value));
}

void x_list_set_double(XValue *list, long long index, double value) {
    x_list_set_boxed(list, index, x_make_double(value));
}

void x_list_set_str(XValue *list, long long index, const char *value) {
    x_list_set_boxed(list, index, x_make_str(value));
}

void x_list_set_ptr(XValue *list, long long index, long long value) {
    x_list_set_boxed(list, index, x_make_ptr((void *)(intptr_t)value));
}
#endif

#ifndef X_LIBX_RC_HEADER
long long x_list_len(XValue *list) {
    if (!list || list->tag != X_LIST)
        return 0;
    return list->u.list->len;
}
#endif

#ifndef X_LIBX_RC_HEADER
/* Numeric map keys are stored by their decimal representation, matching the
 * interpreter (m[1] and m["1"] are the same entry). The returned string is
 * heap-allocated and intentionally leaked, like every other runtime string. */
static XValue *x_map_int_key(long long index) {
    char buf[32];
    int n = snprintf(buf, sizeof(buf), "%lld", index);
    if (n < 0)
        n = 0;
    char *s = (char *)x_xalloc((size_t)n + 1);
    memcpy(s, buf, (size_t)n + 1);
    return x_from_str(s);
}

XValue *__index__(XValue *collection, long long index) {
    if (!collection)
        return x_from_int(0);
    if (collection->tag == X_LIST)
        return x_list_get(collection, index);
    if (collection->tag == X_MAP)
        return x_map_get(collection, x_map_int_key(index));
    if (collection->tag == X_STR) {
        const char *s = collection->u.s ? collection->u.s : "";
        size_t len = strlen(s);
        if (index < 0 || (size_t)index >= len)
            return x_from_str("");
        return x_from_char((unsigned char)s[index]);
    }
    return x_from_int(0);
}
#endif

/* ------------------------------------------------------------------ maps */

#ifndef X_LIBX_RC_HEADER
XValue *x_map_new(void) {
    XValue *x = x_alloc(X_MAP);
    struct XMap *m = (struct XMap *)x_xalloc(sizeof(struct XMap));
    m->len = 0;
    m->cap = 0;
    m->entries = NULL;
    m->slots = NULL;
    m->slot_cap = 0;
    x->u.map = m;
    return x;
}

static int x_value_eq(XValue *a, XValue *b) {
    if (a == b)
        return 1;
    if (!a || !b || a->tag != b->tag)
        return 0;
    switch (a->tag) {
    case X_INT:
    case X_BOOL:
    case X_CHAR:
        return a->u.i == b->u.i;
    case X_DOUBLE:
        return a->u.d == b->u.d;
    case X_STR: {
        const char *sa = a->u.s ? a->u.s : "";
        const char *sb = b->u.s ? b->u.s : "";
        return strcmp(sa, sb) == 0;
    }
    case X_PTR:
        return a->u.p == b->u.p;
    case X_UNIT:
        return 1;
    default:
        return 0;
    }
}

static unsigned long long x_hash_mix(unsigned long long x) {
    x += 0x9e3779b97f4a7c15ULL;
    x = (x ^ (x >> 30)) * 0xbf58476d1ce4e5b9ULL;
    x = (x ^ (x >> 27)) * 0x94d049bb133111ebULL;
    return x ^ (x >> 31);
}

static unsigned long long x_value_hash(XValue *v) {
    if (!v)
        return 0;
    switch (v->tag) {
    case X_INT:
    case X_BOOL:
    case X_CHAR:
        return x_hash_mix((unsigned long long)v->u.i);
    case X_DOUBLE: {
        unsigned long long bits;
        /* -0.0 == 0.0, so they must hash identically. */
        double d = (v->u.d == 0.0) ? 0.0 : v->u.d;
        memcpy(&bits, &d, sizeof(bits));
        return x_hash_mix(bits);
    }
    case X_STR: {
        const unsigned char *s = (const unsigned char *)(v->u.s ? v->u.s : "");
        unsigned long long h = 1469598103934665603ULL;
        while (*s) {
            h ^= (unsigned long long)*s++;
            h *= 1099511628211ULL;
        }
        return h;
    }
    case X_PTR:
        return x_hash_mix((unsigned long long)(size_t)v->u.p);
    case X_LIST:
        return x_hash_mix((unsigned long long)(size_t)v->u.list);
    case X_MAP:
        return x_hash_mix((unsigned long long)(size_t)v->u.map);
    case X_UNIT:
        return 0x9e3779b97f4a7c15ULL;
    default:
        return 0;
    }
}

static void x_map_rehash(struct XMap *m, long long new_cap) {
    long long *slots = (long long *)x_xalloc((size_t)new_cap * sizeof(long long));
    memset(slots, 0, (size_t)new_cap * sizeof(long long));
    long long mask = new_cap - 1;
    for (long long i = 0; i < m->len; i++) {
        long long idx = (long long)(m->entries[i].hash & (unsigned long long)mask);
        while (slots[idx])
            idx = (idx + 1) & mask;
        slots[idx] = i + 1;
    }
    /* `slots` lives in the arena; the previous index is abandoned. */
    m->slots = slots;
    m->slot_cap = new_cap;
}

void x_map_put(XValue *map, XValue *key, XValue *value) {
    if (!map || map->tag != X_MAP || !key || !value)
        return;
    struct XMap *m = map->u.map;
    if (!m->slots)
        x_map_rehash(m, 16);

    /* Copy before any realloc: key/value may point into this map's entries. */
    XValue key_copy = *key;
    XValue val_copy = *value;
    unsigned long long h = x_value_hash(&key_copy);
    long long mask = m->slot_cap - 1;
    long long idx = (long long)(h & (unsigned long long)mask);
    while (m->slots[idx]) {
        long long ei = m->slots[idx] - 1;
        if (m->entries[ei].hash == h &&
            x_value_eq(&m->entries[ei].key, &key_copy)) {
            m->entries[ei].val = val_copy;
            return;
        }
        idx = (idx + 1) & mask;
    }

    if (m->len == m->cap) {
        m->cap = m->cap ? m->cap * 2 : 8;
        m->entries = (struct XMapEntry *)realloc(
            m->entries, (size_t)m->cap * sizeof(struct XMapEntry));
        if (!m->entries) {
            fprintf(stderr, "xrt: out of memory\n");
            abort();
        }
    }
    m->entries[m->len].key = key_copy;
    m->entries[m->len].val = val_copy;
    m->entries[m->len].hash = h;
    m->slots[idx] = m->len + 1;
    m->len++;

    /* Keep the load factor below 0.7 to bound probe lengths. */
    if (m->len * 10 >= m->slot_cap * 7)
        x_map_rehash(m, m->slot_cap * 2);
}

XValue *x_map_get(XValue *map, XValue *key) {
    if (!map || map->tag != X_MAP || !key)
        return x_from_int(0);
    struct XMap *m = map->u.map;
    if (!m->slots)
        return x_from_int(0);

    unsigned long long h = x_value_hash(key);
    long long mask = m->slot_cap - 1;
    long long idx = (long long)(h & (unsigned long long)mask);
    while (m->slots[idx]) {
        long long ei = m->slots[idx] - 1;
        if (m->entries[ei].hash == h && x_value_eq(&m->entries[ei].key, key))
            return x_copy(&m->entries[ei].val);
        idx = (idx + 1) & mask;
    }
    return x_from_int(0);
}
#endif

/* ------------------------------------------------------------- unboxing */

#ifndef X_LIBX_RC_HEADER
long long x_as_int(XValue *v) {
    if (!v)
        return 0;
    switch (v->tag) {
    case X_INT:
    case X_BOOL:
    case X_CHAR:
        return v->u.i;
    case X_DOUBLE:
        return (long long)v->u.d;
    default:
        return 0;
    }
}

double x_as_double(XValue *v) {
    if (!v)
        return 0.0;
    if (v->tag == X_DOUBLE)
        return v->u.d;
    if (v->tag == X_INT)
        return (double)v->u.i;
    return 0.0;
}

long long x_as_bool(XValue *v) {
    if (!v)
        return 0;
    switch (v->tag) {
    case X_INT:
    case X_BOOL:
    case X_CHAR:
        return v->u.i ? 1 : 0;
    case X_DOUBLE:
        return v->u.d != 0.0 ? 1 : 0;
    case X_STR:
        return (v->u.s && v->u.s[0]) ? 1 : 0;
    case X_PTR:
        return v->u.p ? 1 : 0;
    case X_LIST:
        return v->u.list ? 1 : 0;
    case X_MAP:
        return v->u.map ? 1 : 0;
    case X_UNIT:
        return 0;
    default:
        return 0;
    }
}
#endif

#ifndef X_LIBX_RC_HEADER
char *x_as_str(XValue *v) {
    if (!v)
        return (char *)"";
    if (v->tag == X_STR)
        return v->u.s ? v->u.s : (char *)"";
    return x_fmt_value(v);
}
#endif

#ifndef X_LIBX_RC_HEADER
void *x_as_ptr(XValue *v) {
    if (!v)
        return NULL;
    if (v->tag == X_PTR)
        return v->u.p;
    return (void *)v;
}
#endif

/* ------------------------------------------------------------ formatting */

/* dynamic string buffer */
struct XBuf {
    char *data;
    size_t len;
    size_t cap;
};

static void buf_init(struct XBuf *b) {
    b->cap = 32;
    b->len = 0;
    /* Formatting buffers grow with realloc and may be freed by callers, so
     * they cannot live in the bump arena. */
    b->data = (char *)malloc(b->cap);
    if (!b->data) {
        fprintf(stderr, "xrt: out of memory\n");
        abort();
    }
    b->data[0] = '\0';
}

static void buf_reserve(struct XBuf *b, size_t extra) {
    if (b->len + extra + 1 > b->cap) {
        while (b->len + extra + 1 > b->cap)
            b->cap *= 2;
        b->data = (char *)realloc(b->data, b->cap);
        if (!b->data) {
            fprintf(stderr, "xrt: out of memory\n");
            abort();
        }
    }
}

static void buf_puts(struct XBuf *b, const char *s) {
    size_t n = strlen(s);
    buf_reserve(b, n);
    memcpy(b->data + b->len, s, n);
    b->len += n;
    b->data[b->len] = '\0';
}

#ifndef X_LIBX_RC_HEADER
/* Format a double the way the interpreter does. */
static void fmt_double_to(char *tmp, size_t cap, double d) {
    double t = d < 0 ? -d : d;
    /* integer-valued (and finite) -> one decimal place.  Check finiteness
     * before the cast: converting NaN/Inf to long long is undefined. */
    if (t == t && t < 1e18 && t == (double)(long long)t) {
        snprintf(tmp, cap, "%.1f", d);
        return;
    }
    /* otherwise: shortest representation that round-trips */
    for (int prec = 1; prec <= 17; prec++) {
        snprintf(tmp, cap, "%.*g", prec, d);
        if (strtod(tmp, NULL) == d)
            break;
    }
}

static void fmt_double(struct XBuf *b, double d) {
    char tmp[64];
    fmt_double_to(tmp, sizeof(tmp), d);
    buf_puts(b, tmp);
}

static void fmt_into(struct XBuf *b, XValue *v) {
    if (!v) {
        buf_puts(b, "null");
        return;
    }
    char tmp[64];
    switch (v->tag) {
    case X_INT:
        snprintf(tmp, sizeof(tmp), "%lld", v->u.i);
        buf_puts(b, tmp);
        break;
    case X_DOUBLE:
        fmt_double(b, v->u.d);
        break;
    case X_BOOL:
        buf_puts(b, v->u.i ? "true" : "false");
        break;
    case X_CHAR: {
        /* encode codepoint as UTF-8 */
        unsigned long c = (unsigned long)v->u.i;
        char enc[5];
        int n = 0;
        if (c < 0x80) {
            enc[n++] = (char)c;
        } else if (c < 0x800) {
            enc[n++] = (char)(0xC0 | (c >> 6));
            enc[n++] = (char)(0x80 | (c & 0x3F));
        } else if (c < 0x10000) {
            enc[n++] = (char)(0xE0 | (c >> 12));
            enc[n++] = (char)(0x80 | ((c >> 6) & 0x3F));
            enc[n++] = (char)(0x80 | (c & 0x3F));
        } else {
            enc[n++] = (char)(0xF0 | (c >> 18));
            enc[n++] = (char)(0x80 | ((c >> 12) & 0x3F));
            enc[n++] = (char)(0x80 | ((c >> 6) & 0x3F));
            enc[n++] = (char)(0x80 | (c & 0x3F));
        }
        enc[n] = '\0';
        buf_puts(b, enc);
        break;
    }
    case X_STR:
        buf_puts(b, v->u.s ? v->u.s : "");
        break;
    case X_PTR:
        snprintf(tmp, sizeof(tmp), "Pointer(0x%llx)",
                 (unsigned long long)(size_t)v->u.p);
        buf_puts(b, tmp);
        break;
    case X_LIST: {
        struct XList *l = v->u.list;
        buf_puts(b, "[");
        for (long long i = 0; i < l->len; i++) {
            if (i)
                buf_puts(b, ", ");
            XValue elem = x_slot_value(l, i);
            fmt_into(b, &elem);
        }
        buf_puts(b, "]");
        break;
    }
    case X_MAP: {
        struct XMap *m = v->u.map;
        buf_puts(b, "{");
        for (long long i = 0; i < m->len; i++) {
            if (i)
                buf_puts(b, ", ");
            fmt_into(b, &m->entries[i].key);
            buf_puts(b, ": ");
            fmt_into(b, &m->entries[i].val);
        }
        buf_puts(b, "}");
        break;
    }
    case X_UNIT:
        buf_puts(b, "()");
        break;
    default:
        buf_puts(b, "");
        break;
    }
}

char *x_fmt_value(XValue *v) {
    struct XBuf b;
    buf_init(&b);
    fmt_into(&b, v);
    return b.data;
}

char *x_to_str(XValue *v) { return x_fmt_value(v); }
#endif

#ifndef X_LIBX_RC_HEADER
char *x_str_concat(const char *a, const char *b) {
    if (!a)
        a = "";
    if (!b)
        b = "";
    size_t la = strlen(a), lb = strlen(b);
    char *out = (char *)x_xalloc(la + lb + 1);
    memcpy(out, a, la);
    memcpy(out + la, b, lb);
    out[la + lb] = '\0';
    return out;
}

/* ------------------------------------------------------ string builder */

typedef struct XStrBuilder {
    char *data;
    size_t len;
    size_t cap;
} XStrBuilder;

/* Builder data lives in the arena: growth allocates a larger block and
 * copies, abandoning the old one (cheaper than realloc for small strings). */
static void x_sb_reserve(XStrBuilder *b, size_t extra) {
    if (b->len + extra + 1 <= b->cap)
        return;
    size_t cap = b->cap ? b->cap : 8;
    while (b->len + extra + 1 > cap)
        cap *= 2;
    char *data = (char *)x_xalloc(cap);
    if (b->len)
        memcpy(data, b->data, b->len);
    data[b->len] = '\0';
    b->data = data;
    b->cap = cap;
}

void *x_sb_new(void) {
    /* Keep the struct and its initial buffer in one arena block. */
    XStrBuilder *b = (XStrBuilder *)x_xalloc(sizeof(XStrBuilder) + 8);
    b->data = (char *)(b + 1);
    b->cap = 8;
    b->len = 0;
    b->data[0] = '\0';
    return b;
}

void *x_sb_from(const char *s) {
    if (!s)
        s = "";
    size_t n = strlen(s);
    XStrBuilder *b = (XStrBuilder *)x_xalloc(sizeof(XStrBuilder) + n + 8);
    b->data = (char *)(b + 1);
    b->cap = n + 8;
    b->len = n;
    memcpy(b->data, s, n + 1);
    return b;
}

void x_sb_append(void *handle, const char *s) {
    XStrBuilder *b = (XStrBuilder *)handle;
    if (!b)
        return;
    if (!s)
        return;
    /* One-character appends dominate per-character string building.  Check
     * for that case before strlen so the common path has no call and no
     * second pass over the bytes. */
    char c0 = s[0];
    if (c0 == '\0')
        return;
    if (s[1] == '\0') {
        if (b->len + 2 > b->cap)
            x_sb_reserve(b, 1);
        b->data[b->len++] = c0;
        b->data[b->len] = '\0';
        return;
    }
    size_t n = strlen(s);
    x_sb_reserve(b, n);
    memcpy(b->data + b->len, s, n);
    b->len += n;
    b->data[b->len] = '\0';
}

char *x_sb_finish(void *handle) {
    XStrBuilder *b = (XStrBuilder *)handle;
    if (!b)
        return (char *)"";
    return b->data;
}

void x_sb_reset(void *handle) {
    XStrBuilder *b = (XStrBuilder *)handle;
    if (!b)
        return;
    b->len = 0;
    b->data[0] = '\0';
}

long long x_sb_len(void *handle) {
    XStrBuilder *b = (XStrBuilder *)handle;
    if (!b)
        return 0;
    return (long long)b->len;
}

char *x_sb_snapshot(void *handle) {
    XStrBuilder *b = (XStrBuilder *)handle;
    if (!b)
        return (char *)"";
    char *out = (char *)x_xalloc(b->len + 1);
    memcpy(out, b->data, b->len + 1);
    return out;
}

void x_sb_set(void *handle, const char *s) {
    XStrBuilder *b = (XStrBuilder *)handle;
    if (!b)
        return;
    if (!s)
        s = "";
    size_t n = strlen(s);
    if (n + 1 > b->cap) {
        size_t cap = n + 8;
        char *data = (char *)x_xalloc(cap);
        b->data = data;
        b->cap = cap;
    }
    memcpy(b->data, s, n + 1);
    b->len = n;
}
#endif

/* ------------------------------------------------------------ substrings */

#ifndef X_LIBX_STRING_FFI
/* Adopt a raw C `char *` as an X string without boxing.  X strings are
 * NUL-terminated `char *`, so this is an identity conversion for FFI shims
 * that already hold a character pointer (e.g. getline's buffer). */
char *x_ptr_to_str(void *p) { return (char *)p; }
#endif

#ifndef X_LIBX_SUBSTRING
char *x_substring(const char *s, long long start, long long end) {    if (!s)
        s = "";
    size_t len = strlen(s);
    if (start < 0 || end < 0 || start > end ||
        (size_t)start > len || (size_t)end > len) {
        return (char *)"";
    }
    size_t n = (size_t)(end - start);
    char *out = (char *)x_xalloc(n + 1);
    memcpy(out, s + start, n);
    out[n] = '\0';
    return out;
}
#endif

#ifndef X_LIBX_STRING_HASH
long long x_string_hash(const char *s) {
    unsigned long long h = 1469598103934665603ULL;
    if (s) {
        while (*s) {
            h ^= (unsigned long long)(unsigned char)*s++;
            h *= 1099511628211ULL;
        }
    }
    return (long long)h;
}
#endif

#ifndef X_LIBX_RC_HEADER
/* ------------------------------------------------------------- printing */

/* Buffer stdout explicitly: workloads that print line by line otherwise pay
 * a stdio lock + flush per call.  The buffer is process-lifetime, and stdio
 * preserves ordering with any other writes to stdout. */
static int x_stdout_buffered = 0;

static void x_ensure_stdout_buffer(void) {
    if (!x_stdout_buffered) {
        static char x_stdout_buf[1 << 20];
        setvbuf(stdout, x_stdout_buf, _IOFBF, sizeof(x_stdout_buf));
        x_stdout_buffered = 1;
    }
}

/* Write one value directly; scalars and strings avoid the formatting
 * buffer (and its allocation) entirely. */
static void x_write_value(XValue *v) {
    if (!v) {
        fputs("null", stdout);
        return;
    }
    char tmp[64];
    switch (v->tag) {
    case X_INT:
        snprintf(tmp, sizeof(tmp), "%lld", v->u.i);
        fputs(tmp, stdout);
        return;
    case X_DOUBLE:
        fmt_double_to(tmp, sizeof(tmp), v->u.d);
        fputs(tmp, stdout);
        return;
    case X_BOOL:
        fputs(v->u.i ? "true" : "false", stdout);
        return;
    case X_CHAR: {
        unsigned long c = (unsigned long)v->u.i;
        char enc[5];
        int n = 0;
        if (c < 0x80) {
            enc[n++] = (char)c;
        } else if (c < 0x800) {
            enc[n++] = (char)(0xC0 | (c >> 6));
            enc[n++] = (char)(0x80 | (c & 0x3F));
        } else if (c < 0x10000) {
            enc[n++] = (char)(0xE0 | (c >> 12));
            enc[n++] = (char)(0x80 | ((c >> 6) & 0x3F));
            enc[n++] = (char)(0x80 | (c & 0x3F));
        } else {
            enc[n++] = (char)(0xF0 | (c >> 18));
            enc[n++] = (char)(0x80 | ((c >> 12) & 0x3F));
            enc[n++] = (char)(0x80 | ((c >> 6) & 0x3F));
            enc[n++] = (char)(0x80 | (c & 0x3F));
        }
        fwrite(enc, 1, (size_t)n, stdout);
        return;
    }
    case X_STR:
        fputs(v->u.s ? v->u.s : "", stdout);
        return;
    default: {
        struct XBuf b;
        buf_init(&b);
        fmt_into(&b, v);
        fwrite(b.data, 1, b.len, stdout);
        free(b.data);
        return;
    }
    }
}

void x_print(XValue *v) {
    x_ensure_stdout_buffer();
    x_write_value(v);
    fputc('\n', stdout);
}

void x_print_inline(XValue *v) {
    x_ensure_stdout_buffer();
    x_write_value(v);
}

void x_print_newline(void) {
    x_ensure_stdout_buffer();
    fputc('\n', stdout);
}
#endif

#ifndef X_LIBX_PI
/* ------------------------------------------- pi digits (Rabinowitz–Wagon) */

char *compute_pi_digits(long long n) {
    if (n <= 0) {
        char *empty = (char *)x_xalloc(1);
        empty[0] = '\0';
        return empty;
    }
    /* Generate n+1 digits then drop the leading 0 that precedes '3'. */
    long long want = n + 1;
    long long len = (10 * want) / 3 + 2;
    int *a = (int *)x_xalloc((size_t)len * sizeof(int));
    for (long long i = 0; i < len; i++)
        a[i] = 2;

    char *buf = (char *)x_xalloc((size_t)want + 2);
    long long produced = 0;
    int nines = 0;
    int predigit = 0;

    while (produced < want) {
        long long q = 0;
        for (long long i = len - 1; i >= 0; i--) {
            long long x = 10 * a[i] + q * (i + 1);
            a[i] = (int)(x % (2 * i + 1));
            q = x / (2 * i + 1);
        }
        a[0] = (int)(q % 10);
        q = q / 10;
        if (q == 9) {
            nines++;
        } else if (q == 10) {
            buf[produced++] = (char)('0' + predigit + 1);
            for (int k = 0; k < nines && produced < want; k++)
                buf[produced++] = '0';
            predigit = 0;
            nines = 0;
        } else {
            buf[produced++] = (char)('0' + predigit);
            predigit = (int)q;
            for (int k = 0; k < nines && produced < want; k++)
                buf[produced++] = '9';
            nines = 0;
        }
    }
    /* `a` and `buf` live in the arena (never freed by design). */
    char *out = (char *)x_xalloc((size_t)n + 1);
    /* Skip leading 0; take next n digits (starting with 3). */
    memcpy(out, buf + 1, (size_t)n);
    out[n] = '\0';
    return out;
}
#endif

#ifndef X_LIBX_REGEX
/* ------------------------------------------------------- compiled regex */
/*
 * Historical pattern syntax: literal bytes and `[...]` classes, with
 * alternatives separated by `|`.  Semantics (locked, shared with the
 * interpreter and the C reference):
 *   - the pattern is split on every top-level `|`;
 *   - each alternative is a fixed-length sequence matched left to right,
 *     non-overlapping within that alternative;
 *   - regex_match_count sums the per-alternative counts;
 *   - regex_replace_all tries alternatives in order at each position.
 *
 * Each call compiles the pattern once into item arrays (classes become
 * 256-bit bitmaps) plus a first-byte filter.  Counting uses memchr for a
 * literal first byte, and replacement copies unmatched runs in bulk instead
 * of appending one character at a time.
 */

#define XRE_MAX_ITEMS 64
#define XRE_MAX_ALTS 64

typedef struct {
    unsigned char is_class;
    unsigned char ch;
    unsigned char bits[32];
} XReItem;

typedef struct {
    XReItem items[XRE_MAX_ITEMS];
    int n;
    unsigned char first[256];
} XReAlt;

typedef struct {
    XReAlt alts[XRE_MAX_ALTS];
    int n;
} XReCompiled;

static void xre_parse_alt(const char *p, const char *end, XReAlt *alt) {
    int n = 0;
    memset(alt->first, 0, sizeof(alt->first));
    while (p < end && n < XRE_MAX_ITEMS) {
        XReItem *it = &alt->items[n];
        memset(it, 0, sizeof(*it));
        if (*p == '[') {
            it->is_class = 1;
            p++;
            while (p < end && *p != ']') {
                unsigned char c = (unsigned char)*p;
                it->bits[c >> 3] |= (unsigned char)(1u << (c & 7));
                p++;
            }
            if (p < end && *p == ']')
                p++;
        } else {
            it->ch = (unsigned char)*p++;
        }
        n++;
    }
    alt->n = n;
    if (n > 0) {
        const XReItem *f = &alt->items[0];
        for (int c = 0; c < 256; c++) {
            if (f->is_class)
                alt->first[c] = (unsigned char)((f->bits[c >> 3] >> (c & 7)) & 1);
            else
                alt->first[c] = (unsigned char)((unsigned char)c == f->ch);
        }
    }
}

static void xre_compile(const char *pattern, XReCompiled *re) {
    re->n = 0;
    const char *p = pattern;
    while (*p && re->n < XRE_MAX_ALTS) {
        while (*p == '|')
            p++;
        if (!*p)
            break;
        const char *start = p;
        while (*p && *p != '|')
            p++;
        if (p > start) {
            xre_parse_alt(start, p, &re->alts[re->n]);
            re->n++;
        }
    }
}

static int xre_match_at(const char *text, size_t tlen, size_t pos,
                        const XReAlt *alt) {
    int n = alt->n;
    if (n == 0 || pos + (size_t)n > tlen)
        return 0;
    const char *t = text + pos;
    for (int i = 0; i < n; i++) {
        unsigned char c = (unsigned char)t[i];
        const XReItem *it = &alt->items[i];
        if (it->is_class) {
            if (!((it->bits[c >> 3] >> (c & 7)) & 1))
                return 0;
        } else if (c != it->ch) {
            return 0;
        }
    }
    return 1;
}

static long long xre_count_alt(const char *text, size_t tlen,
                               const XReAlt *alt) {
    int n = alt->n;
    if (n == 0 || tlen < (size_t)n)
        return 0;
    size_t last = tlen - (size_t)n; /* last start position with a full match */
    long long count = 0;
    size_t i = 0;
    if (!alt->items[0].is_class) {
        unsigned char c0 = alt->items[0].ch;
        while (i <= last) {
            const char *hit = (const char *)memchr(text + i, c0, last - i + 1);
            if (!hit)
                break;
            size_t pos = (size_t)(hit - text);
            if (xre_match_at(text, tlen, pos, alt)) {
                count++;
                i = pos + (size_t)n;
            } else {
                i = pos + 1;
            }
        }
    } else {
        while (i <= last) {
            if (alt->first[(unsigned char)text[i]] &&
                xre_match_at(text, tlen, i, alt)) {
                count++;
                i += (size_t)n;
            } else {
                i++;
            }
        }
    }
    return count;
}

long long regex_match_count(const char *text, const char *pattern) {
    if (!text)
        text = "";
    if (!pattern)
        pattern = "";
    XReCompiled re;
    xre_compile(pattern, &re);
    size_t tlen = strlen(text);
    long long total = 0;
    for (int a = 0; a < re.n; a++)
        total += xre_count_alt(text, tlen, &re.alts[a]);
    return total;
}

/* Append `n` bytes to an XBuf (bulk copy; the buffer is NUL-terminated). */
static void buf_append(struct XBuf *b, const char *src, size_t n) {
    buf_reserve(b, n);
    memcpy(b->data + b->len, src, n);
    b->len += n;
    b->data[b->len] = '\0';
}

char *regex_replace_all(const char *text, const char *pattern,
                        const char *replacement) {
    if (!text)
        text = "";
    if (!pattern)
        pattern = "";
    if (!replacement)
        replacement = "";

    XReCompiled re;
    xre_compile(pattern, &re);
    size_t tlen = strlen(text);
    size_t replen = strlen(replacement);

    unsigned char can[256];
    memset(can, 0, sizeof(can));
    for (int a = 0; a < re.n; a++) {
        if (re.alts[a].n == 0)
            continue;
        for (int c = 0; c < 256; c++)
            can[c] |= re.alts[a].first[c];
    }

    struct XBuf b;
    buf_init(&b);
    buf_reserve(&b, tlen + 16);

    size_t i = 0;
    while (i < tlen) {
        unsigned char c = (unsigned char)text[i];
        if (can[c]) {
            int matched = 0;
            for (int a = 0; a < re.n; a++) {
                const XReAlt *alt = &re.alts[a];
                if (alt->n > 0 && alt->first[c] &&
                    xre_match_at(text, tlen, i, alt)) {
                    buf_append(&b, replacement, replen);
                    i += (size_t)alt->n;
                    matched = 1;
                    break;
                }
            }
            if (matched)
                continue;
        }
        /* Copy this byte plus a run of bytes no alternative can start with. */
        size_t start = i;
        do {
            i++;
        } while (i < tlen && !can[(unsigned char)text[i]]);
        buf_append(&b, text + start, i - start);
    }
    return b.data;
}
#endif

/* Portable accessors for the C standard streams.
 *
 * On Windows the `stdin`/`stdout`/`stderr` names are macros expanding to
 * __acrt_iob_func(...) rather than linkable data symbols, so generated code
 * that declares `extern var stdin` cannot link there.  Generated Zig calls
 * these accessors instead; xrt.c itself is compiled by the host C compiler,
 * where the macros resolve correctly on every platform. */
#ifndef X_LIBX_STDIO
void *xrt_stdin(void) { return (void *)stdin; }
void *xrt_stdout(void) { return (void *)stdout; }
void *xrt_stderr(void) { return (void *)stderr; }
#endif

#ifndef X_LIBX_GETLINE
/* x_getline implementation - wrapper around POSIX getline.
 *
 * Windows' C runtime has no getline(), so provide a portable fallback with
 * the same contract: grow *lineptr as needed, include the trailing newline,
 * and return -1 at EOF. */
ptrdiff_t x_getline(char **lineptr, size_t *n, FILE *stream) {
    if (!lineptr || !n || !stream) return -1;
#if defined(_WIN32)
    if (*lineptr == NULL || *n == 0) {
        *n = 128;
        /* Grown with realloc below, so this buffer is malloc-owned. */
        *lineptr = (char *)malloc(*n);
        if (!*lineptr) return -1;
    }
    size_t len = 0;
    int c;
    while ((c = fgetc(stream)) != EOF) {
        if (len + 1 >= *n) {
            size_t new_n = *n * 2;
            char *p = (char *)realloc(*lineptr, new_n);
            if (!p) return -1;
            *lineptr = p;
            *n = new_n;
        }
        (*lineptr)[len++] = (char)c;
        if (c == '\n') break;
    }
    if (len == 0) return -1;
    (*lineptr)[len] = '\0';
    return (ptrdiff_t)len;
#else
    return getline(lineptr, n, stream);
#endif
}
#endif

#ifndef X_LIBX_NUMERIC
/* IEEE-754 bit pattern as a signed 64-bit value (memcpy avoids aliasing UB
 * and stays exact for NaN/Inf/subnormals). */
long long x_float_bits(double v) {
    unsigned long long bits;
    memcpy(&bits, &v, sizeof bits);
    return (long long)bits;
}

/* ---------------------------------------------------- SIMD array helpers */
/* Element-wise double math over fixed arrays. Codegen passes the addresses of
 * stack-resident [float; N] arrays; the loop is 2-wide with SSE2 when the
 * target has it (x86-64 baseline) and scalar elsewhere. */

#if defined(__SSE2__)
void x_vec_add_d(double *out, const double *a, const double *b, long long n) {
    long long i = 0;
    if (!out || !a || !b || n <= 0)
        return;
    for (; i + 1 < n; i += 2) {
        __m128d va = _mm_loadu_pd(a + i);
        __m128d vb = _mm_loadu_pd(b + i);
        _mm_storeu_pd(out + i, _mm_add_pd(va, vb));
    }
    for (; i < n; i++)
        out[i] = a[i] + b[i];
}
void x_vec_sub_d(double *out, const double *a, const double *b, long long n) {
    long long i = 0;
    if (!out || !a || !b || n <= 0)
        return;
    for (; i + 1 < n; i += 2) {
        __m128d va = _mm_loadu_pd(a + i);
        __m128d vb = _mm_loadu_pd(b + i);
        _mm_storeu_pd(out + i, _mm_sub_pd(va, vb));
    }
    for (; i < n; i++)
        out[i] = a[i] - b[i];
}
void x_vec_mul_d(double *out, const double *a, const double *b, long long n) {
    long long i = 0;
    if (!out || !a || !b || n <= 0)
        return;
    for (; i + 1 < n; i += 2) {
        __m128d va = _mm_loadu_pd(a + i);
        __m128d vb = _mm_loadu_pd(b + i);
        _mm_storeu_pd(out + i, _mm_mul_pd(va, vb));
    }
    for (; i < n; i++)
        out[i] = a[i] * b[i];
}
#else
void x_vec_add_d(double *out, const double *a, const double *b, long long n) {
    for (long long i = 0; i < n; i++)
        out[i] = a[i] + b[i];
}
void x_vec_sub_d(double *out, const double *a, const double *b, long long n) {
    for (long long i = 0; i < n; i++)
        out[i] = a[i] - b[i];
}
void x_vec_mul_d(double *out, const double *a, const double *b, long long n) {
    for (long long i = 0; i < n; i++)
        out[i] = a[i] * b[i];
}
#endif

/* Monotonic nanoseconds. Windows uses QPC (frequency is usually a divisor of
 * 1e9, but split the multiplication anyway: counter * 1e9 overflows 64 bits
 * after ~15 minutes at 1 MHz). POSIX uses CLOCK_MONOTONIC. */
#endif

#ifndef X_LIBX_CLOCK
long long x_now_ns(void) {
#if defined(_WIN32)
    static LARGE_INTEGER freq;
    LARGE_INTEGER now;
    if (freq.QuadPart == 0) {
        QueryPerformanceFrequency(&freq);
    }
    QueryPerformanceCounter(&now);
    {
        long long count = (long long)now.QuadPart;
        long long f = (long long)freq.QuadPart;
        return (count / f) * 1000000000LL + (count % f) * 1000000000LL / f;
    }
#else
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (long long)ts.tv_sec * 1000000000LL + (long long)ts.tv_nsec;
#endif
}
#endif

/* ----------------------------------------------------- Perceus ownership */
/* Perceus analysis currently runs at the MIR level, but the runtime never
 * frees values, so ownership hooks are no-ops. They must still exist: LIR
 * emits calls to them for Dup/Drop instructions. */
#ifndef X_LIBX_RC_HEADER
void x_perceus_retain(void *p) { xrt_try_retain(p); }
void x_perceus_release(void *p) { xrt_try_release(p); }
#endif

#ifndef X_LIBX_TASK_POOL
/* ------------------------------------------------------------- task pool */
/* A small fixed worker pool. `parallel_for` splits [0, count) into chunks of
 * at most `grain` and hands every chunk to `fn(i, j, data)` once, then waits
 * for all chunks. Threads are created with the platform primitive so the
 * runtime stays dependency-free. A single worker may instead run inline when
 * `threads <= 1` (deterministic fallback used by tests). */

typedef void (*XTaskFn)(long long begin, long long end, void *data);

struct XTaskPool {
#if defined(_WIN32)
    HANDLE *threads;
#else
    pthread_t *threads;
#endif
    int nthreads;
    /* Job state, guarded by the pool mutex. */
    XTaskFn fn;
    void *data;
    long long count;
    long long grain;
    long long next_chunk;
    long long total_chunks;
    long long running;
    long long done_chunks;
#if defined(_WIN32)
    CONDITION_VARIABLE wake;
    CRITICAL_SECTION lock;
#else
    pthread_cond_t wake;
    pthread_mutex_t lock;
#endif
};

static void x_task_worker(struct XTaskPool *pool) {
    for (;;) {
#if defined(_WIN32)
        EnterCriticalSection(&pool->lock);
        while (pool->next_chunk >= pool->total_chunks && pool->running)
            SleepConditionVariableCS(&pool->wake, &pool->lock, INFINITE);
        if (!pool->running && pool->next_chunk >= pool->total_chunks) {
            LeaveCriticalSection(&pool->lock);
            return;
        }
        long long begin_chunk = pool->next_chunk++;
        LeaveCriticalSection(&pool->lock);
#else
        pthread_mutex_lock(&pool->lock);
        while (pool->next_chunk >= pool->total_chunks && pool->running)
            pthread_cond_wait(&pool->wake, &pool->lock);
        if (!pool->running && pool->next_chunk >= pool->total_chunks) {
            pthread_mutex_unlock(&pool->lock);
            return;
        }
        long long begin_chunk = pool->next_chunk++;
        pthread_mutex_unlock(&pool->lock);
#endif
        long long begin = begin_chunk * pool->grain;
        long long end = begin + pool->grain;
        if (end > pool->count)
            end = pool->count;
        pool->fn(begin, end, pool->data);
#if defined(_WIN32)
        EnterCriticalSection(&pool->lock);
        pool->done_chunks++;
        if (pool->done_chunks == pool->total_chunks)
            WakeAllConditionVariable(&pool->wake);
        LeaveCriticalSection(&pool->lock);
#else
        pthread_mutex_lock(&pool->lock);
        pool->done_chunks++;
        if (pool->done_chunks == pool->total_chunks)
            pthread_cond_broadcast(&pool->wake);
        pthread_mutex_unlock(&pool->lock);
#endif
    }
}

#if defined(_WIN32)
static DWORD WINAPI x_task_entry(LPVOID arg) {
    x_task_worker((struct XTaskPool *)arg);
    return 0;
}
#else
static void *x_task_entry(void *arg) {
    x_task_worker((struct XTaskPool *)arg);
    return NULL;
}
#endif

void *x_task_pool_create(long long threads) {
    if (threads < 1)
        threads = 1;
    if (threads > 64)
        threads = 64;
    /* Zeroed: the worker threads below read the job fields as soon as they
     * start, so every field they can observe must hold a defined value
     * before the first CreateThread/pthread_create. */
    struct XTaskPool *pool = (struct XTaskPool *)calloc(1, sizeof *pool);
    if (!pool)
        return NULL;
    pool->nthreads = (int)threads - 1; /* the caller thread is a worker too */
    /* Job state: no work pending, and workers may start waiting. */
    pool->fn = NULL;
    pool->data = NULL;
    pool->count = 0;
    pool->grain = 1;
    pool->next_chunk = 0;
    pool->total_chunks = 0;
    pool->running = 1;
    pool->done_chunks = 0;
#if defined(_WIN32)
    InitializeCriticalSection(&pool->lock);
    InitializeConditionVariable(&pool->wake);
    pool->threads = (HANDLE *)malloc(sizeof(HANDLE) * (size_t)pool->nthreads);
    for (int i = 0; i < pool->nthreads; i++)
        pool->threads[i] = CreateThread(NULL, 0, x_task_entry, pool, 0, NULL);
#else
    pthread_mutex_init(&pool->lock, NULL);
    pthread_cond_init(&pool->wake, NULL);
    pool->threads = (pthread_t *)malloc(sizeof(pthread_t) * (size_t)pool->nthreads);
    for (int i = 0; i < pool->nthreads; i++)
        pthread_create(&pool->threads[i], NULL, x_task_entry, pool);
#endif
    return pool;
}

/* Run `fn` over [0, count) in chunks of at most `grain`, then wait for all
 * chunks. The caller thread participates, so no thread sits idle. */
void x_task_pool_parallel_for(void *opaque, long long count, long long grain,
                              XTaskFn fn, void *data) {
    struct XTaskPool *pool = (struct XTaskPool *)opaque;
    if (count <= 0 || fn == NULL)
        return;
    if (grain < 1)
        grain = 1;
    if (pool == NULL || pool->nthreads == 0) {
        /* Inline: one chunk of the whole range (deterministic). */
        fn(0, count, data);
        return;
    }
    long long total_chunks = (count + grain - 1) / grain;
#if defined(_WIN32)
    EnterCriticalSection(&pool->lock);
#else
    pthread_mutex_lock(&pool->lock);
#endif
    pool->fn = fn;
    pool->data = data;
    pool->count = count;
    pool->grain = grain;
    pool->next_chunk = 0;
    pool->total_chunks = total_chunks;
    pool->done_chunks = 0;
#if defined(_WIN32)
    WakeAllConditionVariable(&pool->wake);
    LeaveCriticalSection(&pool->lock);
#else
    pthread_cond_broadcast(&pool->wake);
    pthread_mutex_unlock(&pool->lock);
#endif
    /* The caller thread works too: claim chunks until exhausted. */
    for (;;) {
#if defined(_WIN32)
        EnterCriticalSection(&pool->lock);
        long long chunk = pool->next_chunk++;
        LeaveCriticalSection(&pool->lock);
#else
        pthread_mutex_lock(&pool->lock);
        long long chunk = pool->next_chunk++;
        pthread_mutex_unlock(&pool->lock);
#endif
        if (chunk >= total_chunks)
            break;
        long long begin = chunk * grain;
        long long end = begin + grain;
        if (end > count)
            end = count;
        fn(begin, end, data);
#if defined(_WIN32)
        EnterCriticalSection(&pool->lock);
        pool->done_chunks++;
        if (pool->done_chunks == total_chunks)
            WakeAllConditionVariable(&pool->wake);
        LeaveCriticalSection(&pool->lock);
#else
        pthread_mutex_lock(&pool->lock);
        pool->done_chunks++;
        if (pool->done_chunks == total_chunks)
            pthread_cond_broadcast(&pool->wake);
        pthread_mutex_unlock(&pool->lock);
#endif
    }
    /* Wait until every chunk has been acknowledged by its worker. */
#if defined(_WIN32)
    EnterCriticalSection(&pool->lock);
    while (pool->done_chunks < total_chunks)
        SleepConditionVariableCS(&pool->wake, &pool->lock, INFINITE);
    LeaveCriticalSection(&pool->lock);
#else
    pthread_mutex_lock(&pool->lock);
    while (pool->done_chunks < total_chunks)
        pthread_cond_wait(&pool->wake, &pool->lock);
    pthread_mutex_unlock(&pool->lock);
#endif
}

void x_task_pool_destroy(void *opaque) {
    struct XTaskPool *pool = (struct XTaskPool *)opaque;
    if (!pool)
        return;
#if defined(_WIN32)
    EnterCriticalSection(&pool->lock);
    pool->running = 0;
    WakeAllConditionVariable(&pool->wake);
    LeaveCriticalSection(&pool->lock);
    for (int i = 0; i < pool->nthreads; i++) {
        WaitForSingleObject(pool->threads[i], INFINITE);
        CloseHandle(pool->threads[i]);
    }
    free(pool->threads);
    DeleteCriticalSection(&pool->lock);
#else
    pthread_mutex_lock(&pool->lock);
    pool->running = 0;
    pthread_cond_broadcast(&pool->wake);
    pthread_mutex_unlock(&pool->lock);
    for (int i = 0; i < pool->nthreads; i++)
        pthread_join(pool->threads[i], NULL);
    free(pool->threads);
    pthread_mutex_destroy(&pool->lock);
    pthread_cond_destroy(&pool->wake);
#endif
    free(pool);
}
#endif
