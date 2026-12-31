// X stage1 runtime-core pure-X bit primitives (module stage1_xrt_bits)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone pure-X replacement prototype
// for the 25 `_runtime_bits_*` C runtime primitives (bit queries, rotations,
// byte/bit reversal, first-bit helpers, width-aware queries, and width-aware
// add/sub/mul/div).  Nothing in the compiler, stage1 self-hosting compiler, or
// stdlib imports it yet, and no C runtime symbol has been replaced or removed.
// It is exercised only by `compiler/stage1/tests/xrt_bits_smoke.x`.
//
// Design constraints:
//   - Pure X source only.  The module imports only the sibling prototype
//     `stage1_xrt` for `Stage1XrtError`.  No `_runtime_bits_*` or other
//     `_runtime_*` builtin is called, and no third-party module is used.
//   - X `integer` is signed 64-bit two's complement.  Every value parameter is
//     interpreted as a 64-bit unsigned bit pattern (`uint64_t` in the C
//     runtime), and results that are bit patterns wider than 63 bits are
//     returned as signed integers with the same two's-complement bit pattern.
//   - X checked integer arithmetic panics on signed overflow and X right shift
//     is arithmetic, while the C runtime uses wrapping `uint64_t` arithmetic
//     and logical shifts.  All wrapping arithmetic here is implemented with
//     16-bit limbs, logical right shifts mask off sign extension, and every
//     shift count is kept in 0..63 so no X shift or overflow panic can occur.
//   - Deterministic and single-threaded: no clocks, randomness, hash-map
//     ordering, locale, or mutable global state.
//
// Runtime mapping table (all entries wired through the pure-X runtime assembly, Round 3):
//
//   C runtime primitive                       pure-X function
//   ----------------------------------------  --------------------------------------------
//   _runtime_bits_leading_zeros(v)            stage1_xrt_bits.bits_leading_zeros(v)
//   _runtime_bits_trailing_zeros(v)           stage1_xrt_bits.bits_trailing_zeros(v)
//   _runtime_bits_count_ones(v)               stage1_xrt_bits.bits_count_ones(v)
//   _runtime_bits_bit_width(v)                stage1_xrt_bits.bits_bit_width(v)
//   _runtime_bits_has_single_bit(v)           stage1_xrt_bits.bits_has_single_bit(v)
//   _runtime_bits_bit_floor(v)                stage1_xrt_bits.bits_bit_floor(v)
//   _runtime_bits_bit_ceil(v)                 stage1_xrt_bits.bits_bit_ceil(v)
//   _runtime_bits_rotate_left(v, n)           stage1_xrt_bits.bits_rotate_left(v, n)
//   _runtime_bits_rotate_right(v, n)          stage1_xrt_bits.bits_rotate_right(v, n)
//   _runtime_bits_reverse_bits(v)             stage1_xrt_bits.bits_reverse_bits(v)
//   _runtime_bits_reverse_bytes(v)            stage1_xrt_bits.bits_reverse_bytes(v)
//   _runtime_bits_first_leading_zero(v)       stage1_xrt_bits.bits_first_leading_zero(v)
//   _runtime_bits_first_leading_one(v)        stage1_xrt_bits.bits_first_leading_one(v)
//   _runtime_bits_first_trailing_zero(v)      stage1_xrt_bits.bits_first_trailing_zero(v)
//   _runtime_bits_first_trailing_one(v)       stage1_xrt_bits.bits_first_trailing_one(v)
//   _runtime_bits_leading_ones(v)             stage1_xrt_bits.bits_leading_ones(v)
//   _runtime_bits_trailing_ones(v)            stage1_xrt_bits.bits_trailing_ones(v)
//   _runtime_bits_leading_zeros_width(v, w)   stage1_xrt_bits.bits_leading_zeros_width(v, w)
//   _runtime_bits_trailing_zeros_width(v, w)  stage1_xrt_bits.bits_trailing_zeros_width(v, w)
//   _runtime_bits_count_ones_width(v, w)      stage1_xrt_bits.bits_count_ones_width(v, w)
//   _runtime_bits_bit_width_width(v, w)       stage1_xrt_bits.bits_bit_width_width(v, w)
//   _runtime_bits_add_width(a, b, w)          stage1_xrt_bits.bits_add_width(a, b, w)
//   _runtime_bits_sub_width(a, b, w)          stage1_xrt_bits.bits_sub_width(a, b, w)
//   _runtime_bits_mul_width(a, b, w)          stage1_xrt_bits.bits_mul_width(a, b, w)
//   _runtime_bits_div_width(a, b, w)          stage1_xrt_bits.bits_div_width(a, b, w)
//
// Semantics summary (matched from compiler/lib/runtime_source.ml
// x_builtin_bits_* and compiler/stage1/src/stage1_runtime_c.x):
//   leading_zeros(v)         0..64; 64 for zero; clz of the 64-bit pattern.
//   trailing_zeros(v)        0..64; 64 for zero; ctz of the 64-bit pattern.
//   count_ones(v)            0..64; popcount of the 64-bit pattern.
//   bit_width(v)             0 for zero; otherwise 64 - clz(v), 1..64.
//   has_single_bit(v)        true iff the pattern has exactly one set bit.
//   bit_floor(v)             0 for zero; otherwise the highest power of two
//                            <= the unsigned pattern (INT64_MIN for negative
//                            patterns because bit 63 is set).
//   bit_ceil(v)              0 for zero, 1 for one; otherwise the smallest
//                            power of two >= the unsigned pattern.  Values
//                            whose ceil is 2^63 return INT64_MIN; see the UB
//                            note below for unsigned patterns > 2^63.
//   rotate_left(v, n)        rotate the 64-bit pattern left by n mod 64;
//   rotate_right(v, n)       negative and oversized counts are normalized with
//                            ((n % 64) + 64) % 64, matching the C runtime.
//   reverse_bits(v)          reverse all 64 bits.
//   reverse_bytes(v)         reverse the 8 bytes (bswap64).
//   first_leading_zero(v)    1-based position from the MSB of the first zero
//                            bit; 64 for v == 0; 0 when all bits are one.
//   first_leading_one(v)     1-based position from the MSB of the first one
//                            bit; 0 for v == 0.
//   first_trailing_zero(v)   1-based position from the LSB of the first zero
//                            bit; 64 for v == 0; 0 when all bits are one.
//   first_trailing_one(v)    1-based position from the LSB of the first one
//                            bit; 0 for v == 0.
//   leading_ones(v)          runtime formula 64 - clz(~v) with clz(0) = 64;
//                            see the UB/compatibility note below.
//   trailing_ones(v)         ctz(~v) with ctz(0) = 64 (the conventional count
//                            of trailing one bits, including 64 for -1).
//   *_width(v, w)            width-aware queries: w <= 0 returns 0; widths
//                            above 64 are clamped to 64 for leading/trailing
//                            zeros and left unmasked for count_ones/bit_width.
//                            All four return values in 0..min(w, 64) except
//                            count_ones_width(v, w > 64), which is the full
//                            64-bit popcount (matching the C runtime, which
//                            only masks when w < 64).
//   add_width(a, b, w)       masks a and b to w bits (unmasked for w >= 64),
//                            returns (wrapped sum, carry).  Carry is bit w of
//                            the 64-bit wrapped sum for w < 64 and the 64-bit
//                            unsigned carry-out for w >= 64.
//   sub_width(a, b, w)       masks a and b to w bits (unmasked for w >= 64),
//                            returns (wrapped difference masked to w bits,
//                            unsigned borrow).
//   mul_width(a, b, w)       width == 32 selects the 32x32->64 product of the
//                            low 32-bit halves (low32, high32); every other
//                            width returns the full 64x64->128 product
//                            (low64, high64).
//   div_width(a, b, w)       width == 32 selects unsigned 32-bit division of
//                            the low 32-bit halves; every other width performs
//                            unsigned 64-bit division of the full patterns.
//                            A zero divisor returns (0, 0) for both widths.
//
// Width handling and C undefined behavior:
//   - The C runtime performs no validation and never returns errors.  For
//     add_width/sub_width/mul_width/div_width the width argument is cast to C
//     `int` (32-bit two's complement); this module reproduces that truncation
//     (for example width 4294967328 behaves as 32 and width 4294967296
//     behaves as 0).  The four width query primitives take `int64_t` and do
//     not truncate.
//   - add_width/sub_width with width <= 0: width 0 is defined by the runtime
//     and returns (0, 0); negative widths make the C runtime shift by a
//     negative count (undefined behavior).  This module treats every
//     non-positive width (after 32-bit truncation) as width 0 and returns
//     (0, 0), matching the runtime's `w <= 0 -> 0` policy for the width query
//     primitives.  mul_width/div_width with a negative or non-32 width
//     (after the same 32-bit truncation) follow the runtime's 64-bit path
//     (defined behavior).
//   - bit_ceil for unsigned patterns greater than 2^63 (that is, negative
//     signed values other than INT64_MIN): the runtime computes
//     `1ULL << (64 - clz(x - 1))` with shift count 64, which is C undefined
//     behavior (observed as 0 with constant arguments and 1 with variable
//     arguments on x86-64).  This module returns 0, i.e. 2^64 wrapped modulo
//     2^64, and documents that choice.  INT64_MIN (exactly 2^63) returns
//     INT64_MIN through the defined shift-by-63 path.
//   - leading_ones(-1) and trailing_ones(-1) reach `clz(0)` / `ctz(0)` in the
//     C runtime.  This module uses the conventional all-ones-zero convention
//     clz(0) = ctz(0) = 64, which yields leading_ones(-1) = 0 and
//     trailing_ones(-1) = 64; both match the observed runtime/stdlib values
//     and `stage1_xrt`/stdlib `bits` conventions.
//   - leading_ones reproduces the runtime formula `64 - clz(~x)` exactly.
//     Because clz(~x) counts the leading one bits of x, this returns
//     `64 - (true leading-ones count)` rather than the true count: 0 -> 64,
//     -1 -> 0, -2 -> 1, 0x7FFF...FFFF -> 64, 0x8000...0000 -> 63.  The stdlib
//     `bits.leading_ones` uses the same formula; this module intentionally
//     matches it rather than "fixing" it.
//
// Checked API (typed errors):
//   Because the C runtime never validates bit inputs, the direct primitives
//   above are total and return plain values/tuples.  The following wrappers
//   add validation for callers that want typed errors (Result<..., Stage1XrtError>):
//
//     bits_leading_zeros_width_checked(v, w) -> Result<integer, Stage1XrtError>
//     bits_trailing_zeros_width_checked(v, w) -> Result<integer, Stage1XrtError>
//     bits_count_ones_width_checked(v, w) -> Result<integer, Stage1XrtError>
//     bits_bit_width_width_checked(v, w) -> Result<integer, Stage1XrtError>
//     bits_add_width_checked(a, b, w) -> Result<(integer, integer), Stage1XrtError>
//     bits_sub_width_checked(a, b, w) -> Result<(integer, integer), Stage1XrtError>
//     bits_mul_width_checked(a, b, w) -> Result<(integer, integer), Stage1XrtError>
//     bits_div_width_checked(a, b, w) -> Result<(integer, integer), Stage1XrtError>
//
//   The checked wrappers require 0 <= width <= 64 and reject other widths with
//   "stage1_xrt_bits: <name>: width <w> must be between 0 and 64".
//   bits_div_width_checked additionally rejects an effective zero divisor
//   (b == 0 for width != 32, or (b & 0xFFFFFFFF) == 0 for width == 32, matching
//   the runtime's 32-bit truncation) with
//   "stage1_xrt_bits: div_width: divisor must not be zero".
//   For every accepted input the checked result equals the corresponding
//   direct primitive result.  Width 0 is accepted because the runtime defines
//   it for all eight primitives.
//
// Explicit limitations:
//   - Wired into the pure-X runtime assembly (Round 3); not yet wired into the C runtime, compiler, or stdlib.  It
//     does not replace `_runtime_bits_*` or change code generation.
//   - Bit queries use simple 64-iteration loops (and unsigned division uses a
//     64-step restoring loop); this is intentionally straightforward rather
//     than table-driven or optimized for throughput.
//   - Type errors (non-integer arguments) cannot be expressed through X's
//     static types and are not modelled.
//   - The C undefined-behavior cases listed above are resolved to the
//     deterministic choices documented here; they cannot match every C
//     compiler/optimization outcome.
//   - Single-threaded; no shared state, no mutation between calls.

module stage1_xrt_bits

import stage1_xrt

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_BITS_MIN_INT = -9223372036854775807 - 1
constant STAGE1_XRT_BITS_MAX_INT = 9223372036854775807
constant STAGE1_XRT_BITS_WIDTH_MAX = 64
constant STAGE1_XRT_BITS_LIMB_MASK = 65535
constant STAGE1_XRT_BITS_MASK32 = 4294967295
constant STAGE1_XRT_BITS_TWO_POW_32 = 4294967296
constant STAGE1_XRT_BITS_SIGN32 = 2147483648

// ---------------------------------------------------------------- internal helpers

// Count leading zero bits of a 64-bit pattern; 64 for zero.
function stage1_xrt_bits_internal_lz64(value: integer) -> integer {
    if value == 0 then {
        return 64
    }
    let mutable i = 63
    while i >= 0 {
        if ((value >> i) & 1) == 1 then {
            return 63 - i
        }
        i -= 1
    }
    return 64
}

// Count trailing zero bits of a 64-bit pattern; 64 for zero.
function stage1_xrt_bits_internal_tz64(value: integer) -> integer {
    if value == 0 then {
        return 64
    }
    let mutable i = 0
    while i < 64 {
        if ((value >> i) & 1) == 1 then {
            return i
        }
        i += 1
    }
    return 64
}

// Popcount of a 64-bit pattern.
function stage1_xrt_bits_internal_pop64(value: integer) -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < 64 {
        if ((value >> i) & 1) == 1 then {
            count += 1
        }
        i += 1
    }
    return count
}

// Bit width (index of highest set bit + 1); 0 for zero.
function stage1_xrt_bits_internal_bw64(value: integer) -> integer {
    if value == 0 then {
        return 0
    }
    return 64 - stage1_xrt_bits_internal_lz64(value)
}

// Low-width mask: 0 for width <= 0, all ones for width >= 64, (1 << w) - 1
// otherwise.  Avoids the overflowing (1 << 63) - 1 expression.
function stage1_xrt_bits_internal_mask_width(width: integer) -> integer {
    if width <= 0 then {
        return 0
    }
    if width >= 64 then {
        return -1
    }
    if width == 63 then {
        return STAGE1_XRT_BITS_MAX_INT
    }
    return (1 << width) - 1
}

// Logical (zero-filling) right shift of a 64-bit pattern.  X right shift is
// arithmetic, so the sign-extension bits are masked away.
function stage1_xrt_bits_internal_shr_logical(value: integer, amount: integer) -> integer {
    if amount <= 0 then {
        return value
    }
    if amount >= 64 then {
        return 0
    }
    return (value >> amount) & stage1_xrt_bits_internal_mask_width(64 - amount)
}

// Joins four 16-bit limbs into a 64-bit pattern (high limb first).
function stage1_xrt_bits_internal_join4(l0: integer, l1: integer, l2: integer, l3: integer) -> integer {
    return l0 | (l1 << 16) | (l2 << 32) | (l3 << 48)
}

// 64-bit unsigned addition with 16-bit limbs: returns (wrapped sum, carry).
function stage1_xrt_bits_internal_add64(a: integer, b: integer) -> (integer, integer) {
    let r0 = a & 65535
    let r1 = (a >> 16) & 65535
    let r2 = (a >> 32) & 65535
    let r3 = (a >> 48) & 65535
    let b0 = b & 65535
    let b1 = (b >> 16) & 65535
    let b2 = (b >> 32) & 65535
    let b3 = (b >> 48) & 65535
    let s0 = r0 + b0
    let l0 = s0 & 65535
    let c0 = s0 >> 16
    let s1 = r1 + b1 + c0
    let l1 = s1 & 65535
    let c1 = s1 >> 16
    let s2 = r2 + b2 + c1
    let l2 = s2 & 65535
    let c2 = s2 >> 16
    let s3 = r3 + b3 + c2
    let l3 = s3 & 65535
    let c3 = s3 >> 16
    return (stage1_xrt_bits_internal_join4(l0, l1, l2, l3), c3)
}

// 64-bit unsigned subtraction with 16-bit limbs: returns (wrapped difference,
// borrow), where borrow is 1 iff a < b as unsigned patterns.
function stage1_xrt_bits_internal_sub64(a: integer, b: integer) -> (integer, integer) {
    let r0 = a & 65535
    let r1 = (a >> 16) & 65535
    let r2 = (a >> 32) & 65535
    let r3 = (a >> 48) & 65535
    let b0 = b & 65535
    let b1 = (b >> 16) & 65535
    let b2 = (b >> 32) & 65535
    let b3 = (b >> 48) & 65535
    let mutable d0 = r0 - b0
    let mutable borrow = 0
    if d0 < 0 then {
        d0 += 65536
        borrow = 1
    }
    let mutable d1 = r1 - b1 - borrow
    borrow = 0
    if d1 < 0 then {
        d1 += 65536
        borrow = 1
    }
    let mutable d2 = r2 - b2 - borrow
    borrow = 0
    if d2 < 0 then {
        d2 += 65536
        borrow = 1
    }
    let mutable d3 = r3 - b3 - borrow
    borrow = 0
    if d3 < 0 then {
        d3 += 65536
        borrow = 1
    }
    return (stage1_xrt_bits_internal_join4(d0, d1, d2, d3), borrow)
}

// 64x64 -> 128 unsigned multiplication with 16-bit limbs: returns
// (low 64 bits, high 64 bits) as bit patterns.
function stage1_xrt_bits_internal_mul64(a: integer, b: integer) -> (integer, integer) {
    let mutable limbs: [integer] = [0, 0, 0, 0, 0, 0, 0, 0]
    let mutable i = 0
    while i < 4 {
        let ai = (a >> (16 * i)) & 65535
        let mutable carry = 0
        let mutable j = 0
        while j < 4 {
            let bj = (b >> (16 * j)) & 65535
            let pos = i + j
            let t = limbs[pos] + ai * bj + carry
            limbs[pos] = t & 65535
            carry = t >> 16
            j += 1
        }
        let mutable pos = i + 4
        while carry > 0 and pos < 8 {
            let t = limbs[pos] + carry
            limbs[pos] = t & 65535
            carry = t >> 16
            pos += 1
        }
        i += 1
    }
    let low = stage1_xrt_bits_internal_join4(limbs[0], limbs[1], limbs[2], limbs[3])
    let high = stage1_xrt_bits_internal_join4(limbs[4], limbs[5], limbs[6], limbs[7])
    return (low, high)
}

// Truncates a 64-bit width to C `int` (32-bit two's complement), matching
// `int w = (int)x_int_arg(width_v, ...)` in add/sub/mul/div_width.
function stage1_xrt_bits_internal_width_i32(width: integer) -> integer {
    let low = width & STAGE1_XRT_BITS_MASK32
    if low >= STAGE1_XRT_BITS_SIGN32 then {
        return low - STAGE1_XRT_BITS_TWO_POW_32
    }
    return low
}

// Unsigned 64-bit comparison a >= b.
function stage1_xrt_bits_internal_uint_ge(a: integer, b: integer) -> boolean {
    if a < 0 and b >= 0 then {
        return true
    }
    if a >= 0 and b < 0 then {
        return false
    }
    return a >= b
}

// Unsigned 64-bit division of full bit patterns; b must be nonzero.
// Returns (quotient, remainder) as bit patterns.  Uses a 65-bit remainder
// (carry + 64-bit low word) so divisors with bit 63 set are handled exactly.
function stage1_xrt_bits_internal_udivmod64(a: integer, b: integer) -> (integer, integer) {
    let mutable quotient = 0
    let mutable remainder = 0
    let mutable i = 63
    while i >= 0 {
        let bit = (a >> i) & 1
        let carry = (remainder >> 63) & 1
        let shifted = (remainder << 1) | bit
        let mutable take = false
        if carry == 1 then {
            take = true
        } else {
            if stage1_xrt_bits_internal_uint_ge(shifted, b) then {
                take = true
            }
        }
        if take then {
            let (diff, _borrow) = stage1_xrt_bits_internal_sub64(shifted, b)
            remainder = diff
            quotient = (quotient << 1) | 1
        } else {
            remainder = shifted
            quotient = quotient << 1
        }
        i -= 1
    }
    return (quotient, remainder)
}

// ---------------------------------------------------------------- error helpers

function stage1_xrt_bits_internal_error(detail: string) -> Stage1XrtError {
    return Stage1XrtError(message: "stage1_xrt_bits: " + detail)
}

function stage1_xrt_bits_internal_invalid_width_error(context: string, width: integer) -> Stage1XrtError {
    return stage1_xrt_bits_internal_error(
        context + ": width " + string(width) + " must be between 0 and 64")
}

function stage1_xrt_bits_internal_divisor_zero_error() -> Stage1XrtError {
    return stage1_xrt_bits_internal_error("div_width: divisor must not be zero")
}

// ---------------------------------------------------------------- 64-bit queries

function stage1_xrt_bits_bits_leading_zeros(value: integer) -> integer {
    return stage1_xrt_bits_internal_lz64(value)
}

function stage1_xrt_bits_bits_trailing_zeros(value: integer) -> integer {
    return stage1_xrt_bits_internal_tz64(value)
}

function stage1_xrt_bits_bits_count_ones(value: integer) -> integer {
    return stage1_xrt_bits_internal_pop64(value)
}

function stage1_xrt_bits_bits_bit_width(value: integer) -> integer {
    return stage1_xrt_bits_internal_bw64(value)
}

function stage1_xrt_bits_bits_has_single_bit(value: integer) -> boolean {
    if value == 0 then {
        return false
    }
    let (previous, _borrow) = stage1_xrt_bits_internal_sub64(value, 1)
    return (value & previous) == 0
}

function stage1_xrt_bits_bits_bit_floor(value: integer) -> integer {
    if value == 0 then {
        return 0
    }
    let lz = stage1_xrt_bits_internal_lz64(value)
    return 1 << (63 - lz)
}

// Wrapping 64-bit bit_ceil: 0 -> 0, 1 -> 1, powers of two map to themselves,
// INT64_MIN (2^63) -> INT64_MIN, and unsigned patterns > 2^63 (negative signed
// values other than INT64_MIN) -> 0 because 2^64 wraps modulo 2^64.
function stage1_xrt_bits_bits_bit_ceil(value: integer) -> integer {
    if value == 0 then {
        return 0
    }
    if value == 1 then {
        return 1
    }
    let (previous, _borrow) = stage1_xrt_bits_internal_sub64(value, 1)
    let lz = stage1_xrt_bits_internal_lz64(previous)
    let shift = 64 - lz
    if shift >= 64 then {
        return 0
    }
    return 1 << shift
}

// ---------------------------------------------------------------- rotations and reversals

function stage1_xrt_bits_bits_rotate_left(value: integer, count: integer) -> integer {
    let r = ((count % 64) + 64) % 64
    if r == 0 then {
        return value
    }
    let left = value << r
    let right = stage1_xrt_bits_internal_shr_logical(value, 64 - r)
    return left | right
}

function stage1_xrt_bits_bits_rotate_right(value: integer, count: integer) -> integer {
    let r = ((count % 64) + 64) % 64
    if r == 0 then {
        return value
    }
    let right = stage1_xrt_bits_internal_shr_logical(value, r)
    let left = value << (64 - r)
    return right | left
}

function stage1_xrt_bits_bits_reverse_bits(value: integer) -> integer {
    let mutable out = 0
    let mutable i = 0
    while i < 64 {
        out = (out << 1) | ((value >> i) & 1)
        i += 1
    }
    return out
}

function stage1_xrt_bits_bits_reverse_bytes(value: integer) -> integer {
    let mutable out = 0
    let mutable i = 0
    while i < 8 {
        out = (out << 8) | ((value >> (8 * i)) & 255)
        i += 1
    }
    return out
}

// ---------------------------------------------------------------- first-bit helpers

function stage1_xrt_bits_bits_first_leading_zero(value: integer) -> integer {
    if value == 0 then {
        return 64
    }
    let inv = value ^ -1
    if inv == 0 then {
        return 0
    }
    return stage1_xrt_bits_internal_lz64(inv) + 1
}

function stage1_xrt_bits_bits_first_leading_one(value: integer) -> integer {
    if value == 0 then {
        return 0
    }
    return stage1_xrt_bits_internal_lz64(value) + 1
}

function stage1_xrt_bits_bits_first_trailing_zero(value: integer) -> integer {
    if value == 0 then {
        return 64
    }
    let inv = value ^ -1
    if inv == 0 then {
        return 0
    }
    return stage1_xrt_bits_internal_tz64(inv) + 1
}

function stage1_xrt_bits_bits_first_trailing_one(value: integer) -> integer {
    if value == 0 then {
        return 0
    }
    return stage1_xrt_bits_internal_tz64(value) + 1
}

// Runtime formula: 64 - clz(~value) with clz(0) = 64.  This is the complement
// of the conventional leading-ones count (see the module header); it matches
// the C runtime and stdlib `bits.leading_ones`.
function stage1_xrt_bits_bits_leading_ones(value: integer) -> integer {
    let inv = value ^ -1
    return 64 - stage1_xrt_bits_internal_lz64(inv)
}

// ctz(~value) with ctz(0) = 64: the conventional trailing-ones count.
function stage1_xrt_bits_bits_trailing_ones(value: integer) -> integer {
    let inv = value ^ -1
    return stage1_xrt_bits_internal_tz64(inv)
}

// ---------------------------------------------------------------- width-aware queries

function stage1_xrt_bits_bits_leading_zeros_width(value: integer, width: integer) -> integer {
    if width <= 0 then {
        return 0
    }
    let mutable w = width
    if w > 64 then {
        w = 64
    }
    let x = value & stage1_xrt_bits_internal_mask_width(w)
    if x == 0 then {
        return w
    }
    let lz = stage1_xrt_bits_internal_lz64(x) - (64 - w)
    if lz < 0 then {
        return 0
    }
    return lz
}

function stage1_xrt_bits_bits_trailing_zeros_width(value: integer, width: integer) -> integer {
    if width <= 0 then {
        return 0
    }
    let mutable w = width
    if w > 64 then {
        w = 64
    }
    let x = value & stage1_xrt_bits_internal_mask_width(w)
    if x == 0 then {
        return w
    }
    let tz = stage1_xrt_bits_internal_tz64(x)
    if tz > w then {
        return w
    }
    return tz
}

function stage1_xrt_bits_bits_count_ones_width(value: integer, width: integer) -> integer {
    if width <= 0 then {
        return 0
    }
    let mutable x = value
    if width < 64 then {
        x = value & stage1_xrt_bits_internal_mask_width(width)
    }
    return stage1_xrt_bits_internal_pop64(x)
}

function stage1_xrt_bits_bits_bit_width_width(value: integer, width: integer) -> integer {
    if width <= 0 then {
        return 0
    }
    let mutable x = value
    if width < 64 then {
        x = value & stage1_xrt_bits_internal_mask_width(width)
    }
    if x == 0 then {
        return 0
    }
    let bw = stage1_xrt_bits_internal_bw64(x)
    if bw > width then {
        return width
    }
    return bw
}

// ---------------------------------------------------------------- width-aware arithmetic

function stage1_xrt_bits_bits_add_width(a: integer, b: integer, width: integer) -> (integer, integer) {
    let w = stage1_xrt_bits_internal_width_i32(width)
    if w <= 0 then {
        return (0, 0)
    }
    let mutable ma = a
    let mutable mb = b
    if w < 64 then {
        let mask = stage1_xrt_bits_internal_mask_width(w)
        ma = a & mask
        mb = b & mask
    }
    let (sum, carry64) = stage1_xrt_bits_internal_add64(ma, mb)
    let mutable result = sum
    let mutable carry = carry64
    if w < 64 then {
        result = sum & stage1_xrt_bits_internal_mask_width(w)
        carry = (sum >> w) & 1
    }
    return (result, carry)
}

function stage1_xrt_bits_bits_sub_width(a: integer, b: integer, width: integer) -> (integer, integer) {
    let w = stage1_xrt_bits_internal_width_i32(width)
    if w <= 0 then {
        return (0, 0)
    }
    let mutable ma = a
    let mutable mb = b
    if w < 64 then {
        let mask = stage1_xrt_bits_internal_mask_width(w)
        ma = a & mask
        mb = b & mask
    }
    let (diff, borrow64) = stage1_xrt_bits_internal_sub64(ma, mb)
    let mutable result = diff
    let mutable borrow = borrow64
    if w < 64 then {
        result = diff & stage1_xrt_bits_internal_mask_width(w)
        if ma < mb then {
            borrow = 1
        } else {
            borrow = 0
        }
    }
    return (result, borrow)
}

function stage1_xrt_bits_bits_mul_width(a: integer, b: integer, width: integer) -> (integer, integer) {
    let w = stage1_xrt_bits_internal_width_i32(width)
    if w == 32 then {
        let x = a & STAGE1_XRT_BITS_MASK32
        let y = b & STAGE1_XRT_BITS_MASK32
        let (product_low, _product_high) = stage1_xrt_bits_internal_mul64(x, y)
        let low = product_low & STAGE1_XRT_BITS_MASK32
        let high = stage1_xrt_bits_internal_shr_logical(product_low, 32)
        return (low, high)
    }
    return stage1_xrt_bits_internal_mul64(a, b)
}

function stage1_xrt_bits_bits_div_width(a: integer, b: integer, width: integer) -> (integer, integer) {
    let w = stage1_xrt_bits_internal_width_i32(width)
    if w == 32 then {
        let x = a & STAGE1_XRT_BITS_MASK32
        let y = b & STAGE1_XRT_BITS_MASK32
        if y == 0 then {
            return (0, 0)
        }
        return (x / y, x % y)
    }
    if b == 0 then {
        return (0, 0)
    }
    return stage1_xrt_bits_internal_udivmod64(a, b)
}

// ---------------------------------------------------------------- checked wrappers

function stage1_xrt_bits_bits_leading_zeros_width_checked(value: integer, width: integer) -> Result<integer, Stage1XrtError> {
    if width < 0 or width > 64 then {
        return Result.error(problem: stage1_xrt_bits_internal_invalid_width_error("leading_zeros_width", width))
    }
    return Result.ok(value: stage1_xrt_bits_bits_leading_zeros_width(value, width))
}

function stage1_xrt_bits_bits_trailing_zeros_width_checked(value: integer, width: integer) -> Result<integer, Stage1XrtError> {
    if width < 0 or width > 64 then {
        return Result.error(problem: stage1_xrt_bits_internal_invalid_width_error("trailing_zeros_width", width))
    }
    return Result.ok(value: stage1_xrt_bits_bits_trailing_zeros_width(value, width))
}

function stage1_xrt_bits_bits_count_ones_width_checked(value: integer, width: integer) -> Result<integer, Stage1XrtError> {
    if width < 0 or width > 64 then {
        return Result.error(problem: stage1_xrt_bits_internal_invalid_width_error("count_ones_width", width))
    }
    return Result.ok(value: stage1_xrt_bits_bits_count_ones_width(value, width))
}

function stage1_xrt_bits_bits_bit_width_width_checked(value: integer, width: integer) -> Result<integer, Stage1XrtError> {
    if width < 0 or width > 64 then {
        return Result.error(problem: stage1_xrt_bits_internal_invalid_width_error("bit_width_width", width))
    }
    return Result.ok(value: stage1_xrt_bits_bits_bit_width_width(value, width))
}

function stage1_xrt_bits_bits_add_width_checked(a: integer, b: integer, width: integer) -> Result<(integer, integer), Stage1XrtError> {
    if width < 0 or width > 64 then {
        return Result.error(problem: stage1_xrt_bits_internal_invalid_width_error("add_width", width))
    }
    return Result.ok(value: stage1_xrt_bits_bits_add_width(a, b, width))
}

function stage1_xrt_bits_bits_sub_width_checked(a: integer, b: integer, width: integer) -> Result<(integer, integer), Stage1XrtError> {
    if width < 0 or width > 64 then {
        return Result.error(problem: stage1_xrt_bits_internal_invalid_width_error("sub_width", width))
    }
    return Result.ok(value: stage1_xrt_bits_bits_sub_width(a, b, width))
}

function stage1_xrt_bits_bits_mul_width_checked(a: integer, b: integer, width: integer) -> Result<(integer, integer), Stage1XrtError> {
    if width < 0 or width > 64 then {
        return Result.error(problem: stage1_xrt_bits_internal_invalid_width_error("mul_width", width))
    }
    return Result.ok(value: stage1_xrt_bits_bits_mul_width(a, b, width))
}

function stage1_xrt_bits_bits_div_width_checked(a: integer, b: integer, width: integer) -> Result<(integer, integer), Stage1XrtError> {
    if width < 0 or width > 64 then {
        return Result.error(problem: stage1_xrt_bits_internal_invalid_width_error("div_width", width))
    }
    let mutable divisor_is_zero = b == 0
    if width == 32 then {
        divisor_is_zero = (b & STAGE1_XRT_BITS_MASK32) == 0
    }
    if divisor_is_zero then {
        return Result.error(problem: stage1_xrt_bits_internal_divisor_zero_error())
    }
    return Result.ok(value: stage1_xrt_bits_bits_div_width(a, b, width))
}
