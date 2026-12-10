#ifndef XLLVM_RUNTIME_H
#define XLLVM_RUNTIME_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

void x_runtime_init(int64_t argc, char **argv);
int64_t x_argument_count(void);
char *x_argument(int64_t index);
int64_t x_atoi(const char *s);
double x_atof(const char *s);
double x_atof_range(const void *arr, int64_t start, int64_t end);
int64_t x_string_length(const char *s);
int64_t x_str_eq(const char *a, const char *b);
char *x_substring(const char *s, int64_t start, int64_t end);

void x_println_i64(int64_t v);
void x_print_i64(int64_t v);
void x_println_f64(double v);
void x_print_f64(double v);
void x_println_str(const char *s);
void x_print_str(const char *s);
void x_println_bool(bool v);
void x_print_bool(bool v);
void x_put_char(int64_t c);

char *x_str_concat(const char *a, const char *b);
char *x_to_string_i64(int64_t v);
char *x_to_string_f64(double v);
char *x_to_string_bool(bool v);
char *x_to_string_u32(int64_t v);
char *x_format_f64(double v, int64_t digits);

void x_zero_bytes(void *ptr, int64_t n);

/* Dynamic arrays. The object header is:
 *   XArr { i64 len; i64 cap; i64 esize; u8 *data }
 * Element size is 8 for integer/float/reference elements. */
void *x_array_new(void);
void *x_array_filled_i64(int64_t n, int64_t v);
void *x_array_filled_f64(int64_t n, double v);
void *x_array_filled_ptr(int64_t n, void *v);
void x_array_push_i64(void *arr, int64_t v);
void x_array_push_f64(void *arr, double v);
void x_array_push_ptr(void *arr, void *v);
int64_t x_array_len(const void *arr);

/* Unchecked element access used by `unsafe` blocks in hot loops. */
int64_t x_list_get_int_unchecked(void *arr, int64_t index);
double x_list_get_double_unchecked(void *arr, int64_t index);
void x_list_set_int_unchecked(void *arr, int64_t index, int64_t v);
void x_list_set_double_unchecked(void *arr, int64_t index, double v);

int64_t x_float_bits(double v);
double x_bits_float(int64_t bits);
double x_fabs(double v);
int64_t x_now_ns(void);

/* Sum types (Option/Result), maps, stdin and the external benchmark
 * helpers demanded by the Benchmarks Game programs.  Enum-like values are
 * 2-element i64 arrays: [tag, payload]. */
void *x_read_line(void);
void *x_map_new(void);
void *x_map_get(void *map, const char *key);
void *x_map_put(void *map, const char *key, int64_t value);
char *compute_pi_digits(int64_t n);
int64_t regex_match_count(const char *text, const char *pattern);
char *regex_replace_all(const char *text, const char *pattern, const char *replacement);

/* Task pool. The reference implementation runs chunks inline in index
 * order; the interface matches the threaded backends so kernels compile
 * and produce identical checksums. */
void *x_task_pool_create(int64_t threads);
void x_task_pool_parallel_for(void *pool, int64_t count, int64_t grain,
                              void (*fn)(int64_t, int64_t, void *), void *data);
void x_task_pool_destroy(void *pool);

#endif /* XLLVM_RUNTIME_H */
