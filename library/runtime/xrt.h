/* xrt.h — X language native runtime (dynamic value support)
 *
 * This runtime backs the native code-generation backends. It provides a
 * boxed dynamic value type (XValue) plus helpers for number/string
 * conversion, string concatenation, lists, maps, and interpreter-matching
 * formatting / printing.
 *
 * It is intentionally dependency-free (libc only) so it can be cross
 * compiled together with the generated object file via `cc` or `zig cc`.
 */
#ifndef X_RUNTIME_XRT_H
#define X_RUNTIME_XRT_H

#include <stddef.h>
#include <stdint.h>

typedef enum {
    X_INT = 0,
    X_DOUBLE = 1,
    X_BOOL = 2,
    X_CHAR = 3,
    X_STR = 4,
    X_PTR = 5,
    X_LIST = 6,
    X_MAP = 7,
    X_UNIT = 8,
} XTag;

typedef struct XValue XValue;

/* boxed value / list layout shared with codegen (native inlines these). */
#define XRT_VALUE_SIZE 16
#define XRT_VALUE_PAYLOAD 8
#define XRT_LIST_DATA 0
#define XRT_LIST_LEN 8
#define XRT_LIST_CAP 16
#define XRT_LIST_KIND 24
#define XRT_TYPED_SLOT 8

/* Per-list element kind. DYN keeps boxed 16-byte XValues; every other kind
 * stores raw 8-byte slots. Typed access on a DYN (or cross-kind) list falls
 * back to boxed conversion, so the static element type is never trusted for
 * storage without a runtime kind check. */
typedef enum {
    XK_DYN = 0,
    XK_INT = 1,
    XK_FLOAT = 2,
    XK_STR = 3,
    XK_PTR = 4,
} XKind;

/* Reference-counted heap object header (Perceus).
 *
 * `xrt_alloc` places this header immediately before every payload:
 *
 *     XrtHeader | payload ...
 *
 * The header is 32 bytes and the payload starts at a 16-byte-aligned address
 * (the allocation itself is 16-byte aligned). The constants below are also
 * derived by `x-abi`; a unit test compares both so the runtime and the ABI
 * crate cannot drift.
 *
 * `rc` is a plain `uint32_t` so the struct is portable to every C11 compiler.
 * `xrt_retain`/`xrt_release` access it with `__atomic_*` builtins (or
 * `Interlocked*` on Windows) when `XRT_RC_FLAG_ATOMIC` is set, and with plain
 * loads/stores otherwise.
 */
#define XRT_RC_HEADER_SIZE 32
#define XRT_RC_HEADER_ALIGN 16
#define XRT_RC_OFFSET_RC 0
#define XRT_RC_OFFSET_FLAGS 4
#define XRT_RC_OFFSET_KIND 8
#define XRT_RC_OFFSET_LEN 12
#define XRT_RC_OFFSET_DROP 16
#define XRT_RC_OFFSET_RESERVED 24

/* Header flags. */
#define XRT_RC_FLAG_ATOMIC 1
#define XRT_RC_FLAG_CYCLE_CANDIDATE 2
#define XRT_RC_FLAG_STATIC 4
#define XRT_RC_FLAG_PINNED 8

/* Header kinds. */
#define XRT_KIND_GENERIC 0
#define XRT_KIND_VALUE 1
#define XRT_KIND_STRING 2
#define XRT_KIND_LIST 3
#define XRT_KIND_STRUCT 4
#define XRT_KIND_CLOSURE 5
#define XRT_KIND_TASK 6
#define XRT_KIND_CHANNEL 7

typedef struct XrtHeader {
    /* Reference count; see the atomicity note above. */
    uint32_t rc;
    /* `XRT_RC_FLAG_*` bits. */
    uint32_t flags;
    /* `XRT_KIND_*` value describing the payload. */
    uint32_t kind;
    /* Payload bytes or element count, by kind (truncated to 32 bits). */
    uint32_t len;
    /* Optional destructor; called by `xrt_release` when rc reaches zero. */
    void (*drop)(struct XrtHeader *header);
    /* Payload capacity in bytes, set by `xrt_alloc` and consulted by
     * `xrt_reuse` to decide whether the block can be recycled in place. */
    uint64_t reserved;
} XrtHeader;

typedef void (*XrtDropFn)(XrtHeader *header);

/* Allocates a header + payload with `rc = 1`. Aborts on allocation failure.
 * `size` is the payload size in bytes; the payload is padded to 16 bytes. */
void *xrt_alloc(size_t size, unsigned int kind, XrtDropFn drop,
                unsigned int flags);

/* Allocates a header + payload for an aggregate whose 8-byte fields are
 * described by `field_mask`: bit `i` means the field at payload offset
 * `8 * i` may hold a reference-counted value. When the object is released,
 * each marked field is released recursively; fields holding untracked
 * pointers are left alone. This is the allocation entry point used by the
 * compiler for `allocate`/class/record objects. */
void *xrt_alloc_fields(size_t size, unsigned int kind,
                       unsigned long long field_mask, unsigned int flags);

/* Retains/releases a payload only when it was allocated by `xrt_alloc*`.
 * Untracked pointers (string literals, arena data, foreign memory) are
 * ignored, which keeps conservative Perceus release safe during migration
 * and while some runtime allocations still come from the bump arena. */
void xrt_try_retain(void *object);
void xrt_try_release(void *object);

/* Number of live objects in the reference-counted heap. Unlike
 * `xrt_live_allocations`, this is available without `XRT_DEBUG_ALLOC`. */
long long xrt_live_objects(void);

/* Recycles the storage of `object` (which must hold the only reference) for a
 * new object of `size` bytes. The old drop callback runs before the header is
 * overwritten. When the old block is too small or shared, a fresh allocation is
 * returned instead and the old reference is consumed. */
void *xrt_reuse(void *object, size_t size, unsigned int kind, XrtDropFn drop,
                unsigned int flags);

/* Aggregate reuse: recycles a uniquely-owned payload in place (releasing the
 * old masked fields first), or consumes the caller's reference and allocates
 * a fresh `xrt_alloc_fields` object. Used by Perceus lowering of
 * `drop x; ...; y = alloc T` to `reuse x`. */
void *xrt_reuse_fields(void *object, size_t size, unsigned int kind,
                       unsigned long long field_mask, unsigned int flags);

/* Fallback reuse hook for non-aggregate allocations: consumes the source
 * reference and returns fresh arena memory. */
void *x_reuse_bytes(void *object, size_t size);

/* Increments the reference count. Static objects are ignored. */
void xrt_retain(XrtHeader *header);

/* Decrements the reference count; calls `drop` and reclaims the object when
 * the count reaches zero. Static objects are ignored. */
void xrt_release(XrtHeader *header);

/* Header of a payload returned by `xrt_alloc`. */
XrtHeader *xrt_header_of(const void *object);

/* Payload that follows `header`. */
void *xrt_data(XrtHeader *header);

/* Current reference count (`0` for a null header). */
unsigned int xrt_rc(const XrtHeader *header);

/* Live allocation count/bytes. Always zero unless `XRT_DEBUG_ALLOC` is set to
 * a non-zero value, in which case the process reports leaks at exit. */
long long xrt_live_allocations(void);
long long xrt_live_bytes(void);

/* Boxing constructors. Booleans/chars are passed as i64 from codegen. */
XValue *x_from_int(long long v);
XValue *x_from_double(double v);
XValue *x_from_bool(long long v);
XValue *x_from_char(long long v);
XValue *x_from_str(const char *s);
XValue *x_from_ptr(void *p);
/* Creates a reference-counted box that owns one reference to `p`. Used for
 * enum/Result payloads: the container's destructor releases the box, which
 * releases `p`. `p` must be an `xrt_alloc*` payload or an untracked pointer
 * (the release is then a no-op). */
XValue *x_from_ptr_owned(void *p);

/* Element-wise double math over fixed arrays (2-wide SSE2 when available). */
void x_vec_add_d(double *out, const double *a, const double *b, long long n);
void x_vec_sub_d(double *out, const double *a, const double *b, long long n);
void x_vec_mul_d(double *out, const double *a, const double *b, long long n);

/* Task pool: create/run/parallel_for/destroy. The callback signature is
 * `void fn(long long begin, long long end, void *data)`; `parallel_for`
 * supplies disjoint [begin, end) ranges of [0, count) in chunks of at most
 * `grain`. The caller thread participates in the work. */
void *x_task_pool_create(long long threads);
void x_task_pool_parallel_for(void *pool, long long count, long long grain,
                              void (*fn)(long long, long long, void *), void *data);
void x_task_pool_destroy(void *pool);

/* Bump allocation for compiler-generated objects (classes/enums/closures).
 * Objects are never freed individually (Perceus release is a no-op), so a
 * monotonic arena is functionally equivalent to malloc and far cheaper. */
void *x_alloc_bytes(size_t n);

/* Lists. `x_list_new` creates a dynamic (boxed) list; `x_list_new_kind`
 * creates one with 8-byte typed slots. */
XValue *x_list_new(void);
XValue *x_list_new_kind(long long kind);
void x_list_push(XValue *list, XValue *item);
XValue *x_list_get(XValue *list, long long index);
/* Fused read+unbox (codegen fast path for `xs[i]` in numeric expressions). */
double x_list_get_double(XValue *list, long long index);
long long x_list_get_int(XValue *list, long long index);
char *x_list_get_str(XValue *list, long long index);
long long x_list_get_ptr(XValue *list, long long index);
void x_list_set(XValue *list, long long index, XValue *item);
void x_list_set_int(XValue *list, long long index, long long value);
void x_list_set_double(XValue *list, long long index, double value);
void x_list_set_str(XValue *list, long long index, const char *value);
void x_list_set_ptr(XValue *list, long long index, long long value);
void x_list_push_int(XValue *list, long long value);
void x_list_push_double(XValue *list, double value);
void x_list_push_str(XValue *list, const char *value);
void x_list_push_ptr(XValue *list, long long value);
XValue *x_list_new_filled_int(long long n, long long value);
long long x_list_get_int_unchecked(XValue *list, long long index);
double x_list_get_double_unchecked(XValue *list, long long index);
void x_list_set_int_unchecked(XValue *list, long long index, long long value);
void x_list_set_double_unchecked(XValue *list, long long index, double value);
XValue *x_list_new_filled_double(long long n, double value);
long long x_list_len(XValue *list);
long long x_str_char_at(const char *s, long long index);

/* Maps (insertion-ordered, boxed keys/values). */
XValue *x_map_new(void);
void x_map_put(XValue *map, XValue *key, XValue *value);
XValue *x_map_get(XValue *map, XValue *key);

/* Indexing desugar target: a[i] → __index__(a, i). */
XValue *__index__(XValue *collection, long long index);

/* Benchmark / stdlib FFI used via `external "c"`. */
char *compute_pi_digits(long long n);
long long regex_match_count(const char *text, const char *pattern);
char *regex_replace_all(const char *text, const char *pattern,
                        const char *replacement);

/* Unboxing accessors: extract the underlying representation from a boxed
 * XValue (used when an enum payload is projected back to its real type). */
long long x_as_int(XValue *v);
double x_as_double(XValue *v);
long long x_as_bool(XValue *v);
char *x_as_str(XValue *v);
void *x_as_ptr(XValue *v);

/* Formatting / conversion. Returned strings are heap-allocated (leaked). */
char *x_fmt_value(XValue *v);
char *x_to_str(XValue *v);
char *x_str_concat(const char *a, const char *b);

/* Adopt a raw char* as an X string (identity; used by FFI shims). */
char *x_ptr_to_str(void *p);

/* String builder (loop `s = s + rhs` accumulation).
 * x_sb_finish returns the NUL-terminated buffer; the builder and its data
 * are never freed (values are leaked in this runtime). */
void *x_sb_new(void);
void *x_sb_from(const char *s);
void x_sb_append(void *builder, const char *s);
char *x_sb_finish(void *builder);
void x_sb_reset(void *builder);
long long x_sb_len(void *builder);
char *x_sb_snapshot(void *builder);
void x_sb_set(void *builder, const char *s);

/* Substring with the same semantics as the interpreter's builtin: indices
 * are clamped against the byte length; an invalid range yields "". */
char *x_substring(const char *s, long long start, long long end);

/* FNV-1a hash of a NUL-terminated string, returned as a signed 64-bit value
 * (callers mask the low bits to index hash tables). */
long long x_string_hash(const char *s);

/* Printing. */
void x_print(XValue *v);        /* value + newline */
void x_print_inline(XValue *v); /* value, no newline */
void x_print_newline(void);

/* IEEE-754 bit pattern of a double, as a signed 64-bit value. Used to fold
 * floating-point results into exact cross-language checksums. */
long long x_float_bits(double v);

/* Monotonic nanoseconds from an unspecified origin. Only differences are
 * meaningful; never fold clock readings into a checksum. */
long long x_now_ns(void);

/* Perceus ownership hooks. `release` deallocates only objects allocated by
 * the reference-counted heap; string literals, arena data and foreign
 * pointers are ignored. */
void x_perceus_retain(void *p);
void x_perceus_release(void *p);

#endif /* X_RUNTIME_XRT_H */
