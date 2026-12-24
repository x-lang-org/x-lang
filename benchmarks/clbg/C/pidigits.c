/* CLBG benchmark: pidigits (C, single-threaded, self-contained general bigint)
 *
 * Implements Gibbons' unbounded spigot algorithm (extract(3) / extract(4))
 * on top of a general signed arbitrary-precision integer type with base 10^9
 * limbs.  The bigint implementation supports decimal parsing/formatting,
 * comparison, addition, subtraction, multiplication, and truncating
 * division/remainder (Knuth algorithm D); it is not specialized to the
 * spigot algorithm.
 */

#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#include <fcntl.h>
#include <io.h>
#endif

#define BIG_BASE 1000000000ULL

typedef struct {
    uint32_t *limbs;
    size_t len;
    size_t cap;
    bool negative;
} Big;

static void big_oom(void) {
    fprintf(stderr, "out of memory\n");
    exit(1);
}

static void big_init(Big *a) {
    a->limbs = NULL;
    a->len = 0;
    a->cap = 0;
    a->negative = false;
}

static void big_free(Big *a) {
    free(a->limbs);
    a->limbs = NULL;
    a->len = 0;
    a->cap = 0;
    a->negative = false;
}

static void big_reserve(Big *a, size_t need) {
    if (need <= a->cap) return;
    size_t cap = a->cap ? a->cap : 8;
    while (cap < need) cap *= 2;
    uint32_t *p = (uint32_t *)realloc(a->limbs, cap * sizeof(uint32_t));
    if (!p) big_oom();
    a->limbs = p;
    a->cap = cap;
}

static void big_trim(Big *a) {
    while (a->len > 1 && a->limbs[a->len - 1] == 0) {
        a->len--;
    }
    if (a->len == 0) {
        big_reserve(a, 1);
        a->limbs[0] = 0;
        a->len = 1;
    }
    if (a->len == 1 && a->limbs[0] == 0) {
        a->negative = false;
    }
}

static void big_assign(Big *dst, const Big *src) {
    if (dst == src) return;
    big_reserve(dst, src->len);
    memcpy(dst->limbs, src->limbs, src->len * sizeof(uint32_t));
    dst->len = src->len;
    dst->negative = src->negative;
}

static void big_set_zero(Big *a) {
    big_reserve(a, 1);
    a->limbs[0] = 0;
    a->len = 1;
    a->negative = false;
}

static void big_set_i64(Big *a, int64_t value) {
    bool negative = value < 0;
    uint64_t magnitude = negative ? (uint64_t)(-(value + 1)) + 1ULL : (uint64_t)value;
    a->len = 0;
    a->negative = negative;
    while (magnitude > 0) {
        big_reserve(a, a->len + 1);
        a->limbs[a->len++] = (uint32_t)(magnitude % BIG_BASE);
        magnitude /= BIG_BASE;
    }
    big_trim(a);
}

static bool big_is_zero(const Big *a) {
    return a->len == 1 && a->limbs[0] == 0;
}

static int big_cmp_abs(const Big *a, const Big *b) {
    if (a->len < b->len) return -1;
    if (a->len > b->len) return 1;
    for (size_t i = a->len; i-- > 0;) {
        if (a->limbs[i] < b->limbs[i]) return -1;
        if (a->limbs[i] > b->limbs[i]) return 1;
    }
    return 0;
}

static int big_cmp(const Big *a, const Big *b) {
    if (a->negative != b->negative) {
        return a->negative ? -1 : 1;
    }
    int order = big_cmp_abs(a, b);
    return a->negative ? -order : order;
}

static void big_add_abs(Big *out, const Big *a, const Big *b) {
    size_t n = a->len > b->len ? a->len : b->len;
    big_reserve(out, n + 1);
    uint64_t carry = 0;
    for (size_t i = 0; i < n; i++) {
        uint64_t sum = carry;
        if (i < a->len) sum += a->limbs[i];
        if (i < b->len) sum += b->limbs[i];
        out->limbs[i] = (uint32_t)(sum % BIG_BASE);
        carry = sum / BIG_BASE;
    }
    out->len = n;
    if (carry > 0) {
        out->limbs[out->len++] = (uint32_t)carry;
    }
    out->negative = false;
    big_trim(out);
}

static void big_sub_abs(Big *out, const Big *a, const Big *b) {
    big_reserve(out, a->len);
    uint64_t borrow = 0;
    for (size_t i = 0; i < a->len; i++) {
        uint64_t av = a->limbs[i];
        uint64_t bv = i < b->len ? b->limbs[i] : 0;
        uint64_t t = av - bv - borrow;
        if (av < bv + borrow) {
            t += BIG_BASE;
            borrow = 1;
        } else {
            borrow = 0;
        }
        out->limbs[i] = (uint32_t)t;
    }
    out->len = a->len;
    out->negative = false;
    big_trim(out);
}

static void big_add_signed(Big *out, const Big *a, const Big *b, bool flip_b) {
    if (out == a || out == b) {
        Big ac, bc;
        big_init(&ac);
        big_init(&bc);
        big_assign(&ac, a);
        big_assign(&bc, b);
        big_add_signed(out, &ac, &bc, flip_b);
        big_free(&ac);
        big_free(&bc);
        return;
    }
    bool b_negative = b->negative;
    if (flip_b && !big_is_zero(b)) b_negative = !b_negative;
    if (big_is_zero(b)) {
        big_assign(out, a);
        return;
    }
    if (big_is_zero(a)) {
        big_assign(out, b);
        out->negative = b_negative && !big_is_zero(out);
        return;
    }
    if (a->negative == b_negative) {
        big_add_abs(out, a, b);
        out->negative = a->negative && !big_is_zero(out);
        return;
    }
    int order = big_cmp_abs(a, b);
    if (order == 0) {
        big_set_zero(out);
    } else if (order > 0) {
        big_sub_abs(out, a, b);
        out->negative = a->negative && !big_is_zero(out);
    } else {
        big_sub_abs(out, b, a);
        out->negative = b_negative && !big_is_zero(out);
    }
}

static void big_add(Big *out, const Big *a, const Big *b) {
    big_add_signed(out, a, b, false);
}

static void big_sub(Big *out, const Big *a, const Big *b) {
    big_add_signed(out, a, b, true);
}

static void big_mul(Big *out, const Big *a, const Big *b) {
    if (out == a || out == b) {
        Big ac, bc;
        big_init(&ac);
        big_init(&bc);
        big_assign(&ac, a);
        big_assign(&bc, b);
        big_mul(out, &ac, &bc);
        big_free(&ac);
        big_free(&bc);
        return;
    }
    if (big_is_zero(a) || big_is_zero(b)) {
        big_set_zero(out);
        return;
    }
    size_t total = a->len + b->len;
    big_reserve(out, total);
    memset(out->limbs, 0, total * sizeof(uint32_t));
    out->len = total;
    for (size_t i = 0; i < a->len; i++) {
        uint64_t carry = 0;
        uint64_t ai = a->limbs[i];
        for (size_t j = 0; j < b->len; j++) {
            uint64_t cur = (uint64_t)out->limbs[i + j] + ai * b->limbs[j] + carry;
            out->limbs[i + j] = (uint32_t)(cur % BIG_BASE);
            carry = cur / BIG_BASE;
        }
        out->limbs[i + b->len] = (uint32_t)carry;
    }
    out->negative = a->negative != b->negative;
    big_trim(out);
}

static void big_divmod_abs(Big *quotient, Big *remainder, const Big *u_in, const Big *v_in) {
    Big u_copy, v_copy;
    big_init(&u_copy);
    big_init(&v_copy);
    big_assign(&u_copy, u_in);
    big_assign(&v_copy, v_in);
    u_copy.negative = false;
    v_copy.negative = false;
    big_trim(&u_copy);
    big_trim(&v_copy);

    if (v_copy.len == 1 && v_copy.limbs[0] == 0) {
        big_set_zero(quotient);
        big_set_zero(remainder);
        big_free(&u_copy);
        big_free(&v_copy);
        return;
    }
    if (v_copy.len == 1) {
        uint64_t divisor = v_copy.limbs[0];
        big_reserve(quotient, u_copy.len);
        quotient->len = u_copy.len;
        uint64_t rem = 0;
        for (size_t i = u_copy.len; i-- > 0;) {
            uint64_t cur = rem * BIG_BASE + u_copy.limbs[i];
            quotient->limbs[i] = (uint32_t)(cur / divisor);
            rem = cur % divisor;
        }
        quotient->negative = false;
        big_trim(quotient);
        big_reserve(remainder, 1);
        remainder->limbs[0] = (uint32_t)rem;
        remainder->len = 1;
        remainder->negative = false;
        big_trim(remainder);
        big_free(&u_copy);
        big_free(&v_copy);
        return;
    }
    if (big_cmp_abs(&u_copy, &v_copy) < 0) {
        big_set_zero(quotient);
        big_assign(remainder, &u_copy);
        remainder->negative = false;
        big_trim(remainder);
        big_free(&u_copy);
        big_free(&v_copy);
        return;
    }
    size_t n = v_copy.len;
    size_t m = u_copy.len - n;
    uint64_t scale = BIG_BASE / ((uint64_t)v_copy.limbs[n - 1] + 1ULL);
    Big un, vn;
    big_init(&un);
    big_init(&vn);
    if (scale == 1) {
        big_reserve(&un, u_copy.len + 1);
        memcpy(un.limbs, u_copy.limbs, u_copy.len * sizeof(uint32_t));
        un.len = u_copy.len;
        un.limbs[un.len++] = 0;
        big_reserve(&vn, n);
        memcpy(vn.limbs, v_copy.limbs, n * sizeof(uint32_t));
        vn.len = n;
    } else {
        big_reserve(&un, u_copy.len + 1);
        uint64_t carry = 0;
        for (size_t i = 0; i < u_copy.len; i++) {
            uint64_t cur = (uint64_t)u_copy.limbs[i] * scale + carry;
            un.limbs[i] = (uint32_t)(cur % BIG_BASE);
            carry = cur / BIG_BASE;
        }
        un.len = u_copy.len;
        if (carry > 0) un.limbs[un.len++] = (uint32_t)carry;
        big_reserve(&vn, n + 1);
        carry = 0;
        for (size_t i = 0; i < n; i++) {
            uint64_t cur = (uint64_t)v_copy.limbs[i] * scale + carry;
            vn.limbs[i] = (uint32_t)(cur % BIG_BASE);
            carry = cur / BIG_BASE;
        }
        vn.len = n;
        while (carry > 0) {
            big_reserve(&vn, vn.len + 1);
            vn.limbs[vn.len++] = (uint32_t)(carry % BIG_BASE);
            carry /= BIG_BASE;
        }
    }
    while (un.len < n + m + 1) {
        big_reserve(&un, un.len + 1);
        un.limbs[un.len++] = 0;
    }
    big_reserve(quotient, m + 1);
    quotient->len = m + 1;
    memset(quotient->limbs, 0, quotient->len * sizeof(uint32_t));
    quotient->negative = false;

    for (size_t jj = m + 1; jj-- > 0;) {
        size_t j = jj;
        uint64_t numerator = (uint64_t)un.limbs[j + n] * BIG_BASE + un.limbs[j + n - 1];
        uint64_t qhat = numerator / vn.limbs[n - 1];
        uint64_t rhat = numerator % vn.limbs[n - 1];
        for (;;) {
            if (qhat < BIG_BASE &&
                (n < 2 || qhat * vn.limbs[n - 2] <= BIG_BASE * rhat + un.limbs[j + n - 2])) {
                break;
            }
            qhat--;
            rhat += vn.limbs[n - 1];
            if (rhat >= BIG_BASE) break;
        }
        uint64_t borrow = 0;
        for (size_t i = 0; i < n; i++) {
            uint64_t p = qhat * vn.limbs[i] + borrow;
            uint64_t sub = p % BIG_BASE;
            borrow = p / BIG_BASE;
            uint64_t cur = un.limbs[j + i];
            if (cur < sub) {
                un.limbs[j + i] = (uint32_t)(cur + BIG_BASE - sub);
                borrow++;
            } else {
                un.limbs[j + i] = (uint32_t)(cur - sub);
            }
        }
        int64_t top = (int64_t)un.limbs[j + n] - (int64_t)borrow;
        if (top < 0) {
            qhat--;
            uint64_t carry = 0;
            for (size_t i = 0; i < n; i++) {
                uint64_t sum = (uint64_t)un.limbs[j + i] + vn.limbs[i] + carry;
                if (sum >= BIG_BASE) {
                    un.limbs[j + i] = (uint32_t)(sum - BIG_BASE);
                    carry = 1;
                } else {
                    un.limbs[j + i] = (uint32_t)sum;
                    carry = 0;
                }
            }
            un.limbs[j + n] = (uint32_t)(top + (int64_t)carry);
        } else {
            un.limbs[j + n] = (uint32_t)top;
        }
        quotient->limbs[j] = (uint32_t)qhat;
    }
    big_trim(quotient);
    big_reserve(remainder, n);
    memcpy(remainder->limbs, un.limbs, n * sizeof(uint32_t));
    remainder->len = n;
    remainder->negative = false;
    big_trim(remainder);
    if (scale != 1) {
        uint64_t divisor = scale;
        uint64_t rem = 0;
        for (size_t i = remainder->len; i-- > 0;) {
            uint64_t cur = rem * BIG_BASE + remainder->limbs[i];
            remainder->limbs[i] = (uint32_t)(cur / divisor);
            rem = cur % divisor;
        }
        big_trim(remainder);
    }
    big_free(&un);
    big_free(&vn);
    big_free(&u_copy);
    big_free(&v_copy);
}

static void big_divmod(Big *quotient, Big *remainder, const Big *a, const Big *b) {
    if (quotient == a || quotient == b || remainder == a || remainder == b) {
        Big ac, bc;
        big_init(&ac);
        big_init(&bc);
        big_assign(&ac, a);
        big_assign(&bc, b);
        big_divmod(quotient, remainder, &ac, &bc);
        big_free(&ac);
        big_free(&bc);
        return;
    }
    big_divmod_abs(quotient, remainder, a, b);
    bool qneg = (a->negative != b->negative) && !big_is_zero(quotient);
    bool rneg = a->negative && !big_is_zero(remainder);
    quotient->negative = qneg;
    remainder->negative = rneg;
}

static int64_t big_to_i64(const Big *a) {
    uint64_t magnitude = 0;
    for (size_t i = a->len; i-- > 0;) {
        magnitude = magnitude * BIG_BASE + a->limbs[i];
    }
    if (a->negative) {
        return -(int64_t)magnitude;
    }
    return (int64_t)magnitude;
}

static int extract_digit(
    const Big *multiplier,
    const Big *num,
    const Big *acc,
    const Big *den,
    Big *tmp1,
    Big *tmp2,
    Big *quotient,
    Big *remainder
) {
    big_mul(tmp1, num, multiplier);
    big_add(tmp2, acc, tmp1);
    big_divmod(quotient, remainder, tmp2, den);
    return (int)big_to_i64(quotient);
}

int main(int argc, char **argv) {
#ifdef _WIN32
    _setmode(_fileno(stdout), _O_BINARY);
#endif
    int n = 30;
    if (argc > 1) {
        int parsed = 0;
        if (sscanf(argv[1], "%d", &parsed) == 1) {
            n = parsed;
        }
    }
    if (n < 0) n = 0;

    Big acc, den, num, tmp1, tmp2, quotient, remainder;
    Big two, three, four, ten, k_big, k2_big, digit_big;
    big_init(&acc);
    big_init(&den);
    big_init(&num);
    big_init(&tmp1);
    big_init(&tmp2);
    big_init(&quotient);
    big_init(&remainder);
    big_init(&two);
    big_init(&three);
    big_init(&four);
    big_init(&ten);
    big_init(&k_big);
    big_init(&k2_big);
    big_init(&digit_big);
    big_set_i64(&acc, 0);
    big_set_i64(&den, 1);
    big_set_i64(&num, 1);
    big_set_i64(&two, 2);
    big_set_i64(&three, 3);
    big_set_i64(&four, 4);
    big_set_i64(&ten, 10);

    int i = 0;
    int k = 0;
    while (i < n) {
        k++;
        int k2 = 2 * k + 1;
        big_set_i64(&k_big, k);
        big_set_i64(&k2_big, k2);

        big_mul(&tmp1, &num, &two);
        big_add(&tmp2, &acc, &tmp1);
        big_mul(&acc, &tmp2, &k2_big);
        big_mul(&den, &den, &k2_big);
        big_mul(&num, &num, &k_big);

        if (big_cmp(&num, &acc) <= 0) {
            int d3 = extract_digit(&three, &num, &acc, &den, &tmp1, &tmp2, &quotient, &remainder);
            int d4 = extract_digit(&four, &num, &acc, &den, &tmp1, &tmp2, &quotient, &remainder);
            if (d3 == d4) {
                putchar('0' + d3);
                i++;
                if (i % 10 == 0 || i == n) {
                    printf("\t:%d\n", i);
                }
                big_set_i64(&digit_big, d3);
                big_mul(&tmp1, &den, &digit_big);
                big_sub(&acc, &acc, &tmp1);
                big_mul(&acc, &acc, &ten);
                big_mul(&num, &num, &ten);
            }
        }
    }
    big_free(&acc);
    big_free(&den);
    big_free(&num);
    big_free(&tmp1);
    big_free(&tmp2);
    big_free(&quotient);
    big_free(&remainder);
    big_free(&two);
    big_free(&three);
    big_free(&four);
    big_free(&ten);
    big_free(&k_big);
    big_free(&k2_big);
    big_free(&digit_big);
    return 0;
}
