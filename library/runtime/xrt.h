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

/* Boxing constructors. Booleans/chars are passed as i64 from codegen. */
XValue *x_from_int(long long v);
XValue *x_from_double(double v);
XValue *x_from_bool(long long v);
XValue *x_from_char(long long v);
XValue *x_from_str(const char *s);
XValue *x_from_ptr(void *p);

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

/* Perceus ownership hooks (no-ops until freeing is implemented). */
void x_perceus_retain(void *p);
void x_perceus_release(void *p);

#endif /* X_RUNTIME_XRT_H */
