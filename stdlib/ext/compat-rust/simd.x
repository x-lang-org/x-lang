// X standard library: portable SIMD-style vector operations (module simd)
//
// Rust's core::simd provides fixed-lane vectors (Simd<T, N>) and masks.  X
// has no dedicated SIMD type, so this module implements genuine lane-wise
// vector semantics over [float] and [integer] lists (and [boolean] masks):
// element-wise arithmetic and bit operations, comparisons producing masks,
// reductions, shuffles/rotations, gathers/scatters and masked selects.  Lane
// counts are list lengths; mismatched operand lengths are reported through the
// runtime failure path, mirroring Rust's assert on equal vector lengths.

module simd

import bits
import math
import errors

alias Simd = [float]
alias SimdFloat = [float]
alias SimdInt = [integer]
alias SimdUint = [integer]
alias Mask = [boolean]

function simd_length<T>(items: [T]) -> integer {
    return items.length()
}

function simd_splat_float(value: float, lanes: integer) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < lanes {
        out.push(value)
        i += 1
    }
    return out
}

function simd_splat_integer(value: integer, lanes: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < lanes {
        out.push(value)
        i += 1
    }
    return out
}

function simd_splat_bool(value: boolean, lanes: integer) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < lanes {
        out.push(value)
        i += 1
    }
    return out
}

function simd_check_equal(left: integer, right: integer, context: string) {
    if left != right then {
        errors.panic("simd: " + context + " requires equal lane counts")
    }
}

function simd_add_float(a: [float], b: [float]) -> [float] {
    simd_check_equal(a.length(), b.length(), "add")
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] + b[i])
        i += 1
    }
    return out
}

function simd_sub_float(a: [float], b: [float]) -> [float] {
    simd_check_equal(a.length(), b.length(), "sub")
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] - b[i])
        i += 1
    }
    return out
}

function simd_mul_float(a: [float], b: [float]) -> [float] {
    simd_check_equal(a.length(), b.length(), "mul")
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] * b[i])
        i += 1
    }
    return out
}

function simd_div_float(a: [float], b: [float]) -> [float] {
    simd_check_equal(a.length(), b.length(), "div")
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] / b[i])
        i += 1
    }
    return out
}

function simd_rem_float(a: [float], b: [float]) -> [float] {
    simd_check_equal(a.length(), b.length(), "rem")
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.fmod(a[i], b[i]))
        i += 1
    }
    return out
}

function simd_neg_float(a: [float]) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(-a[i])
        i += 1
    }
    return out
}

function simd_abs_float(a: [float]) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.abs(a[i]))
        i += 1
    }
    return out
}

function simd_min_float(a: [float], b: [float]) -> [float] {
    simd_check_equal(a.length(), b.length(), "min")
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.min(a[i], b[i]))
        i += 1
    }
    return out
}

function simd_max_float(a: [float], b: [float]) -> [float] {
    simd_check_equal(a.length(), b.length(), "max")
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.max(a[i], b[i]))
        i += 1
    }
    return out
}

function simd_clamp_float(a: [float], low: [float], high: [float]) -> [float] {
    simd_check_equal(a.length(), low.length(), "clamp")
    simd_check_equal(a.length(), high.length(), "clamp")
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.min(math.max(a[i], low[i]), high[i]))
        i += 1
    }
    return out
}

function simd_copysign_float(a: [float], b: [float]) -> [float] {
    simd_check_equal(a.length(), b.length(), "copysign")
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.copysign(a[i], b[i]))
        i += 1
    }
    return out
}

function simd_signum_float(a: [float]) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        let x = a[i]
        if math.is_nan(x) then { out.push(x) }
        else if x > 0.0 then { out.push(1.0) }
        else if x < 0.0 then { out.push(-1.0) }
        else { out.push(x) }
        i += 1
    }
    return out
}

function simd_recip_float(a: [float]) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(1.0 / a[i])
        i += 1
    }
    return out
}

function simd_sqrt_float(a: [float]) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.sqrt(a[i]))
        i += 1
    }
    return out
}

function simd_fma_float(a: [float], b: [float], c: [float]) -> [float] {
    simd_check_equal(a.length(), b.length(), "fma")
    simd_check_equal(a.length(), c.length(), "fma")
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.fma(a[i], b[i], c[i]))
        i += 1
    }
    return out
}

function simd_to_degrees_float(a: [float]) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.to_degrees(a[i]))
        i += 1
    }
    return out
}

function simd_to_radians_float(a: [float]) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.to_radians(a[i]))
        i += 1
    }
    return out
}

function simd_reduce_add_float(a: [float]) -> float {
    let mutable acc = 0.0
    let mutable i = 0
    while i < a.length() {
        acc += a[i]
        i += 1
    }
    return acc
}

function simd_reduce_product_float(a: [float]) -> float {
    if a.length() == 0 then { return 1.0 }
    let mutable acc = 1.0
    let mutable i = 0
    while i < a.length() {
        acc *= a[i]
        i += 1
    }
    return acc
}

function simd_reduce_min_float(a: [float]) -> float {
    if a.length() == 0 then { return 0.0 }
    let mutable acc = a[0]
    let mutable i = 1
    while i < a.length() {
        acc = math.min(acc, a[i])
        i += 1
    }
    return acc
}

function simd_reduce_max_float(a: [float]) -> float {
    if a.length() == 0 then { return 0.0 }
    let mutable acc = a[0]
    let mutable i = 1
    while i < a.length() {
        acc = math.max(acc, a[i])
        i += 1
    }
    return acc
}

function simd_fabs_float(a: [float]) -> [float] { return simd_abs_float(a) }
function simd_reciprocal_float(a: [float]) -> [float] { return simd_recip_float(a) }

function simd_map_float(a: [float], transform: function(float) -> float) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(transform(a[i]))
        i += 1
    }
    return out
}

function simd_map_integer(a: [integer], transform: function(integer) -> integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(transform(a[i]))
        i += 1
    }
    return out
}

function simd_fsin_float(a: [float]) -> [float] { return simd_map_float(a, function(x: float) -> float { return math.sin(x) }) }
function simd_fcos_float(a: [float]) -> [float] { return simd_map_float(a, function(x: float) -> float { return math.cos(x) }) }
function simd_fexp_float(a: [float]) -> [float] { return simd_map_float(a, function(x: float) -> float { return math.exp(x) }) }
function simd_fexp2_float(a: [float]) -> [float] { return simd_map_float(a, function(x: float) -> float { return math.exp2(x) }) }
function simd_flog_float(a: [float]) -> [float] { return simd_map_float(a, function(x: float) -> float { return math.log(x) }) }
function simd_flog2_float(a: [float]) -> [float] { return simd_map_float(a, function(x: float) -> float { return math.log2(x) }) }
function simd_flog10_float(a: [float]) -> [float] { return simd_map_float(a, function(x: float) -> float { return math.log10(x) }) }
function simd_floor_float(a: [float]) -> [float] { return simd_map_float(a, function(x: float) -> float { return math.floor(x) }) }
function simd_ceil_float(a: [float]) -> [float] { return simd_map_float(a, function(x: float) -> float { return math.ceil(x) }) }
function simd_trunc_float(a: [float]) -> [float] { return simd_map_float(a, function(x: float) -> float { return math.trunc(x) }) }
function simd_round_float(a: [float]) -> [float] { return simd_map_float(a, function(x: float) -> float { return math.round(x) }) }
function simd_round_ties_even_float(a: [float]) -> [float] { return simd_map_float(a, function(x: float) -> float { return math.round_ties_even(x) }) }
function simd_abs_integer(a: [integer]) -> [integer] { return simd_map_integer(a, function(x: integer) -> integer { return math.abs(x) }) }
function simd_count_ones_integer(a: [integer]) -> [integer] { return simd_map_integer(a, function(x: integer) -> integer { return bits.count_ones(x) }) }
function simd_count_zeros_integer(a: [integer]) -> [integer] { return simd_map_integer(a, function(x: integer) -> integer { return bits.count_zeros(x) }) }
function simd_leading_zeros_integer(a: [integer]) -> [integer] { return simd_map_integer(a, function(x: integer) -> integer { return bits.leading_zeros(x) }) }
function simd_leading_ones_integer(a: [integer]) -> [integer] { return simd_map_integer(a, function(x: integer) -> integer { return bits.leading_ones(x) }) }
function simd_trailing_zeros_integer(a: [integer]) -> [integer] { return simd_map_integer(a, function(x: integer) -> integer { return bits.trailing_zeros(x) }) }
function simd_trailing_ones_integer(a: [integer]) -> [integer] { return simd_map_integer(a, function(x: integer) -> integer { return bits.trailing_ones(x) }) }
function simd_reverse_bits_integer(a: [integer]) -> [integer] { return simd_map_integer(a, function(x: integer) -> integer { return bits.reverse_bits(x) }) }
function simd_swap_bytes_integer(a: [integer]) -> [integer] { return simd_map_integer(a, function(x: integer) -> integer { return bits.swap_bytes(x) }) }
function simd_signum_integer(a: [integer]) -> [integer] { return simd_map_integer(a, function(x: integer) -> integer { return math.signum(x) }) }
function simd_saturating_abs_integer(a: [integer]) -> [integer] { return simd_map_integer(a, function(x: integer) -> integer { return math.saturating_abs(x) }) }
function simd_to_bits_float(a: [float]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.to_bits(a[i]))
        i += 1
    }
    return out
}

function simd_from_bits_float(a: [integer]) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.from_bits(a[i]))
        i += 1
    }
    return out
}

function simd_add_integer(a: [integer], b: [integer]) -> [integer] {
    simd_check_equal(a.length(), b.length(), "add")
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] + b[i])
        i += 1
    }
    return out
}

function simd_sub_integer(a: [integer], b: [integer]) -> [integer] {
    simd_check_equal(a.length(), b.length(), "sub")
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] - b[i])
        i += 1
    }
    return out
}

function simd_mul_integer(a: [integer], b: [integer]) -> [integer] {
    simd_check_equal(a.length(), b.length(), "mul")
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] * b[i])
        i += 1
    }
    return out
}

function simd_div_integer(a: [integer], b: [integer]) -> [integer] {
    simd_check_equal(a.length(), b.length(), "div")
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] / b[i])
        i += 1
    }
    return out
}

function simd_rem_integer(a: [integer], b: [integer]) -> [integer] {
    simd_check_equal(a.length(), b.length(), "rem")
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] % b[i])
        i += 1
    }
    return out
}

function simd_neg_integer(a: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(-a[i])
        i += 1
    }
    return out
}

function simd_min_integer(a: [integer], b: [integer]) -> [integer] {
    simd_check_equal(a.length(), b.length(), "min")
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        if a[i] <= b[i] then { out.push(a[i]) } else { out.push(b[i]) }
        i += 1
    }
    return out
}

function simd_max_integer(a: [integer], b: [integer]) -> [integer] {
    simd_check_equal(a.length(), b.length(), "max")
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        if a[i] >= b[i] then { out.push(a[i]) } else { out.push(b[i]) }
        i += 1
    }
    return out
}

function simd_abs_diff_integer(a: [integer], b: [integer]) -> [integer] {
    simd_check_equal(a.length(), b.length(), "abs_diff")
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        if a[i] >= b[i] then { out.push(a[i] - b[i]) } else { out.push(b[i] - a[i]) }
        i += 1
    }
    return out
}

function simd_saturating_add_integer(a: [integer], b: [integer]) -> [integer] {
    simd_check_equal(a.length(), b.length(), "saturating_add")
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.saturating_add(a[i], b[i]))
        i += 1
    }
    return out
}

function simd_saturating_sub_integer(a: [integer], b: [integer]) -> [integer] {
    simd_check_equal(a.length(), b.length(), "saturating_sub")
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.saturating_sub(a[i], b[i]))
        i += 1
    }
    return out
}

function simd_and_integer(a: [integer], b: [integer]) -> [integer] {
    simd_check_equal(a.length(), b.length(), "and")
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] & b[i])
        i += 1
    }
    return out
}

function simd_or_integer(a: [integer], b: [integer]) -> [integer] {
    simd_check_equal(a.length(), b.length(), "or")
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] | b[i])
        i += 1
    }
    return out
}

function simd_xor_integer(a: [integer], b: [integer]) -> [integer] {
    simd_check_equal(a.length(), b.length(), "xor")
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] ^ b[i])
        i += 1
    }
    return out
}

function simd_not_integer(a: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] ^ -1)
        i += 1
    }
    return out
}

function simd_shl_integer(a: [integer], shifts: [integer]) -> [integer] {
    simd_check_equal(a.length(), shifts.length(), "shl")
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] << (shifts[i] & 63))
        i += 1
    }
    return out
}

function simd_shr_integer(a: [integer], shifts: [integer]) -> [integer] {
    simd_check_equal(a.length(), shifts.length(), "shr")
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] >> (shifts[i] & 63))
        i += 1
    }
    return out
}

function simd_eq_float(a: [float], b: [float]) -> [boolean] {
    simd_check_equal(a.length(), b.length(), "eq")
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] == b[i])
        i += 1
    }
    return out
}

function simd_ne_float(a: [float], b: [float]) -> [boolean] {
    simd_check_equal(a.length(), b.length(), "ne")
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] != b[i])
        i += 1
    }
    return out
}

function simd_lt_float(a: [float], b: [float]) -> [boolean] {
    simd_check_equal(a.length(), b.length(), "lt")
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] < b[i])
        i += 1
    }
    return out
}

function simd_le_float(a: [float], b: [float]) -> [boolean] {
    simd_check_equal(a.length(), b.length(), "le")
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] <= b[i])
        i += 1
    }
    return out
}

function simd_gt_float(a: [float], b: [float]) -> [boolean] {
    simd_check_equal(a.length(), b.length(), "gt")
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] > b[i])
        i += 1
    }
    return out
}

function simd_ge_float(a: [float], b: [float]) -> [boolean] {
    simd_check_equal(a.length(), b.length(), "ge")
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] >= b[i])
        i += 1
    }
    return out
}

function simd_eq_integer(a: [integer], b: [integer]) -> [boolean] {
    simd_check_equal(a.length(), b.length(), "eq")
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] == b[i])
        i += 1
    }
    return out
}

function simd_ne_integer(a: [integer], b: [integer]) -> [boolean] {
    simd_check_equal(a.length(), b.length(), "ne")
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] != b[i])
        i += 1
    }
    return out
}

function simd_lt_integer(a: [integer], b: [integer]) -> [boolean] {
    simd_check_equal(a.length(), b.length(), "lt")
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] < b[i])
        i += 1
    }
    return out
}

function simd_le_integer(a: [integer], b: [integer]) -> [boolean] {
    simd_check_equal(a.length(), b.length(), "le")
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] <= b[i])
        i += 1
    }
    return out
}

function simd_gt_integer(a: [integer], b: [integer]) -> [boolean] {
    simd_check_equal(a.length(), b.length(), "gt")
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] > b[i])
        i += 1
    }
    return out
}

function simd_ge_integer(a: [integer], b: [integer]) -> [boolean] {
    simd_check_equal(a.length(), b.length(), "ge")
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] >= b[i])
        i += 1
    }
    return out
}

function simd_reduce_sum_integer(a: [integer]) -> integer {
    let mutable acc = 0
    let mutable i = 0
    while i < a.length() {
        acc += a[i]
        i += 1
    }
    return acc
}

function simd_reduce_product_integer(a: [integer]) -> integer {
    if a.length() == 0 then { return 1 }
    let mutable acc = 1
    let mutable i = 0
    while i < a.length() {
        acc *= a[i]
        i += 1
    }
    return acc
}

function simd_reduce_min_integer(a: [integer]) -> integer {
    if a.length() == 0 then { return 0 }
    let mutable acc = a[0]
    let mutable i = 1
    while i < a.length() {
        if a[i] < acc then { acc = a[i] }
        i += 1
    }
    return acc
}

function simd_reduce_max_integer(a: [integer]) -> integer {
    if a.length() == 0 then { return 0 }
    let mutable acc = a[0]
    let mutable i = 1
    while i < a.length() {
        if a[i] > acc then { acc = a[i] }
        i += 1
    }
    return acc
}

function simd_reduce_and_integer(a: [integer]) -> integer {
    if a.length() == 0 then { return -1 }
    let mutable acc = a[0]
    let mutable i = 1
    while i < a.length() {
        acc = acc & a[i]
        i += 1
    }
    return acc
}

function simd_reduce_or_integer(a: [integer]) -> integer {
    let mutable acc = 0
    let mutable i = 0
    while i < a.length() {
        acc = acc | a[i]
        i += 1
    }
    return acc
}

function simd_reduce_xor_integer(a: [integer]) -> integer {
    let mutable acc = 0
    let mutable i = 0
    while i < a.length() {
        acc = acc ^ a[i]
        i += 1
    }
    return acc
}

function simd_reduce_all(mask: [boolean]) -> boolean {
    let mutable i = 0
    while i < mask.length() {
        if not mask[i] then { return false }
        i += 1
    }
    return true
}

function simd_reduce_any(mask: [boolean]) -> boolean {
    let mutable i = 0
    while i < mask.length() {
        if mask[i] then { return true }
        i += 1
    }
    return false
}

function simd_mask_all(mask: [boolean]) -> boolean { return simd_reduce_all(mask) }
function simd_mask_any(mask: [boolean]) -> boolean { return simd_reduce_any(mask) }

function simd_mask_test(mask: [boolean], index: integer) -> boolean {
    if index < 0 or index >= mask.length() then { return false }
    return mask[index]
}

function simd_mask_set(mutable mask: [boolean], index: integer, value: boolean) {
    if index < 0 or index >= mask.length() then { errors.panic("simd.mask_set: index out of range") }
    mask[index] = value
}

function simd_mask_first_set(mask: [boolean]) -> Option<integer> {
    let mutable i = 0
    while i < mask.length() {
        if mask[i] then { return Option.some(value: i) }
        i += 1
    }
    return Option.none
}

function simd_mask_last_set(mask: [boolean]) -> Option<integer> {
    let mutable i = mask.length() - 1
    while i >= 0 {
        if mask[i] then { return Option.some(value: i) }
        i -= 1
    }
    return Option.none
}

function simd_mask_to_bitmask(mask: [boolean]) -> integer {
    let mutable result = 0
    let mutable i = 0
    while i < mask.length() {
        if mask[i] then { result = result | (1 << i) }
        i += 1
    }
    return result
}

function simd_mask_from_bitmask(value: integer, lanes: integer) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < lanes {
        out.push(((value >> i) & 1) == 1)
        i += 1
    }
    return out
}

function simd_extract_float(a: [float], index: integer) -> float {
    return a[index]
}

function simd_extract_integer(a: [integer], index: integer) -> integer {
    return a[index]
}

function simd_insert_float(a: [float], index: integer, value: float) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        if i == index then { out.push(value) } else { out.push(a[i]) }
        i += 1
    }
    return out
}

function simd_insert_integer(a: [integer], index: integer, value: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        if i == index then { out.push(value) } else { out.push(a[i]) }
        i += 1
    }
    return out
}

function simd_reverse<T>(a: [T]) -> [T] {
    let mutable out: [T] = []
    let mutable i = a.length() - 1
    while i >= 0 {
        out.push(a[i])
        i -= 1
    }
    return out
}

function simd_rotate_elements_left<T>(a: [T], count: integer) -> [T] {
    let size = a.length()
    let mutable out: [T] = []
    if size == 0 then { return out }
    let shift = count % size
    let mutable i = 0
    while i < size {
        out.push(a[(i + shift) % size])
        i += 1
    }
    return out
}

function simd_rotate_elements_right<T>(a: [T], count: integer) -> [T] {
    let size = a.length()
    let mutable empty: [T] = []
    if size == 0 then { return empty }
    let shift = count % size
    return simd_rotate_elements_left(a, ((size - shift) % size + size) % size)
}

function simd_shift_elements_left_float(a: [float], count: integer) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        if i + count < a.length() then { out.push(a[i + count]) } else { out.push(0.0) }
        i += 1
    }
    return out
}

function simd_shift_elements_right_float(a: [float], count: integer) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        if i - count >= 0 then { out.push(a[i - count]) } else { out.push(0.0) }
        i += 1
    }
    return out
}

function simd_shift_elements_left_integer(a: [integer], count: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        if i + count < a.length() then { out.push(a[i + count]) } else { out.push(0) }
        i += 1
    }
    return out
}

function simd_shift_elements_right_integer(a: [integer], count: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        if i - count >= 0 then { out.push(a[i - count]) } else { out.push(0) }
        i += 1
    }
    return out
}

function simd_select<T>(mask: [boolean], if_true: [T], if_false: [T]) -> [T] {
    simd_check_equal(mask.length(), if_true.length(), "select")
    simd_check_equal(mask.length(), if_false.length(), "select")
    let mutable out: [T] = []
    let mutable i = 0
    while i < mask.length() {
        if mask[i] then { out.push(if_true[i]) } else { out.push(if_false[i]) }
        i += 1
    }
    return out
}

function simd_select_bitmask<T>(bits: integer, if_true: [T], if_false: [T]) -> [T] {
    simd_check_equal(if_true.length(), if_false.length(), "select")
    let mutable out: [T] = []
    let mutable i = 0
    while i < if_true.length() {
        if ((bits >> i) & 1) == 1 then { out.push(if_true[i]) } else { out.push(if_false[i]) }
        i += 1
    }
    return out
}

function simd_interleave<T>(a: [T], b: [T]) -> [T] {
    simd_check_equal(a.length(), b.length(), "interleave")
    let mutable out: [T] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i])
        out.push(b[i])
        i += 1
    }
    return out
}

function simd_deinterleave<T>(a: [T]) -> ([T], [T]) {
    let mutable even: [T] = []
    let mutable odd: [T] = []
    let mutable i = 0
    while i < a.length() {
        if i % 2 == 0 then { even.push(a[i]) } else { odd.push(a[i]) }
        i += 1
    }
    return (even, odd)
}

function simd_resize<T>(a: [T], lanes: integer, value: T) -> [T] {
    let mutable out: [T] = []
    let mutable i = 0
    while i < lanes {
        if i < a.length() then { out.push(a[i]) } else { out.push(value) }
        i += 1
    }
    return out
}

function simd_swizzle<T>(a: [T], indices: [integer]) -> [T] {
    let mutable out: [T] = []
    let mutable i = 0
    while i < indices.length() {
        if indices[i] < 0 or indices[i] >= a.length() then {
            errors.panic("simd.swizzle: index out of range")
        }
        out.push(a[indices[i]])
        i += 1
    }
    return out
}

function simd_swizzle_dyn<T>(a: [T], indices: [integer]) -> [T] {
    return simd_swizzle(a, indices)
}

function simd_from_array_float(a: [float]) -> [float] { return a }
function simd_from_array_integer(a: [integer]) -> [integer] { return a }
function simd_from_array_bool(a: [boolean]) -> [boolean] { return a }
function simd_to_array_float(a: [float]) -> [float] { return a }
function simd_to_array_integer(a: [integer]) -> [integer] { return a }
function simd_to_array_bool(a: [boolean]) -> [boolean] { return a }
function simd_as_array_float(a: [float]) -> [float] { return a }
function simd_as_array_integer(a: [integer]) -> [integer] { return a }
function simd_as_array_bool(a: [boolean]) -> [boolean] { return a }

function simd_from_slice_float(items: [float], lanes: integer) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < lanes and i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function simd_from_slice_integer(items: [integer], lanes: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < lanes and i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function simd_copy_to_slice_float(a: [float], mutable dst: [float], offset: integer) {
    let mutable i = 0
    while i < a.length() and offset + i < dst.length() {
        dst[offset + i] = a[i]
        i += 1
    }
}

function simd_copy_to_slice_integer(a: [integer], mutable dst: [integer], offset: integer) {
    let mutable i = 0
    while i < a.length() and offset + i < dst.length() {
        dst[offset + i] = a[i]
        i += 1
    }
}

function simd_load_or_float(items: [float], offset: integer, lanes: integer, fallback: float) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < lanes {
        if offset + i >= 0 and offset + i < items.length() then { out.push(items[offset + i]) } else { out.push(fallback) }
        i += 1
    }
    return out
}

function simd_load_or_integer(items: [integer], offset: integer, lanes: integer, fallback: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < lanes {
        if offset + i >= 0 and offset + i < items.length() then { out.push(items[offset + i]) } else { out.push(fallback) }
        i += 1
    }
    return out
}

function simd_gather_or_float(items: [float], indices: [integer], fallback: float) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < indices.length() {
        if indices[i] >= 0 and indices[i] < items.length() then { out.push(items[indices[i]]) } else { out.push(fallback) }
        i += 1
    }
    return out
}

function simd_gather_or_integer(items: [integer], indices: [integer], fallback: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < indices.length() {
        if indices[i] >= 0 and indices[i] < items.length() then { out.push(items[indices[i]]) } else { out.push(fallback) }
        i += 1
    }
    return out
}

function simd_scatter_float(mutable items: [float], indices: [integer], values: [float]) {
    simd_check_equal(indices.length(), values.length(), "scatter")
    let mutable i = 0
    while i < indices.length() {
        if indices[i] >= 0 and indices[i] < items.length() then {
            items[indices[i]] = values[i]
        }
        i += 1
    }
}

function simd_scatter_integer(mutable items: [integer], indices: [integer], values: [integer]) {
    simd_check_equal(indices.length(), values.length(), "scatter")
    let mutable i = 0
    while i < indices.length() {
        if indices[i] >= 0 and indices[i] < items.length() then {
            items[indices[i]] = values[i]
        }
        i += 1
    }
}

function simd_is_nan_float(a: [float]) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.is_nan(a[i]))
        i += 1
    }
    return out
}

function simd_is_infinite_float(a: [float]) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.is_infinite(a[i]))
        i += 1
    }
    return out
}

function simd_is_finite_float(a: [float]) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.is_finite(a[i]))
        i += 1
    }
    return out
}

function simd_is_normal_float(a: [float]) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.is_normal(a[i]))
        i += 1
    }
    return out
}

function simd_is_subnormal_float(a: [float]) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.is_subnormal(a[i]))
        i += 1
    }
    return out
}

function simd_is_sign_positive_float(a: [float]) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.is_sign_positive(a[i]))
        i += 1
    }
    return out
}

function simd_is_sign_negative_float(a: [float]) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.is_sign_negative(a[i]))
        i += 1
    }
    return out
}

function simd_is_positive_integer(a: [integer]) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] > 0)
        i += 1
    }
    return out
}

function simd_is_negative_integer(a: [integer]) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] < 0)
        i += 1
    }
    return out
}

function simd_cast_float_to_integer(a: [float]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(math.trunc(a[i]) as integer)
        i += 1
    }
    return out
}

function simd_cast_integer_to_float(a: [integer]) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] as float)
        i += 1
    }
    return out
}

function simd_to_int_unchecked_float(a: [float]) -> [integer] {
    return simd_cast_float_to_integer(a)
}

function simd_bitmask(mask: [boolean]) -> integer {
    return simd_mask_to_bitmask(mask)
}

function simd_call<T, U>(a: [T], transform: function(T) -> U) -> [U] {
    let mutable out: [U] = []
    let mutable i = 0
    while i < a.length() {
        out.push(transform(a[i]))
        i += 1
    }
    return out
}

function simd_map<T, U>(a: [T], transform: function(T) -> U) -> [U] {
    return simd_call(a, transform)
}
