// X standard library: Rust core::arch::nvptx capability layer (module nvptx)
//
// NVPTX / CUDA kernel primitives: thread/block/grid indices, syncthreads,
// packed f16x2 arithmetic (two IEEE binary16 lanes packed in an integer: low
// 16 bits lane 0, high 16 bits lane 1), and device memory helpers.
// Kernel launch geometry is caller-supplied (defaults 0).

module nvptx

import arch
import bits
import math
import errors

// ---- f16 helpers (IEEE binary16, round to nearest even) ----
function nvptx_f16_round(x: float) -> float {
    // Round an f64 to the nearest IEEE binary16 value.
    if math.is_nan(x) then { return math.NAN }
    if x == 0.0 then { return x }
    let sign = 0
    let mutable mut_ax = math.abs(x)
    let mutable mut_e = 0
    let mutable mut_m = 0
    if mut_ax >= 65504.0 then {
        return math.inf(0)
    }
    // normalize by repeated scaling
    let mutable mut_v = mut_ax
    let mutable mut_exp = 0
    while mut_v >= 2.0 and mut_exp < 30 {
        mut_v = mut_v / 2.0
        mut_exp += 1
    }
    while mut_v < 1.0 and mut_exp > -30 {
        mut_v = mut_v * 2.0
        mut_exp -= 1
    }
    // value = mantissa (1..2) * 2^exp; binary16 bias 15
    let mutable mut_biased = mut_exp + 15
    if mut_biased >= 1 then {
        // 10-bit mantissa rounding
        let mutable mut_frac = (mut_v - 1.0) * 1024.0
        let mutable mut_frac_i = math.round_ties_even(mut_frac) as integer
        let mutable mut_mant = mut_frac_i
        if mut_mant >= 1024 then {
            mut_mant = 0
            mut_biased += 1
        }
        let mutable mut_bits = (mut_biased << 10) | mut_mant
        return nvptx_f16_from_bits(mut_bits)
    }
    // subnormal: value / 2^-14 scaled by 1024
    let mutable mut_scale = mut_ax * 16777216.0
    let mutable mut_si = math.round_ties_even(mut_scale) as integer
    return nvptx_f16_from_bits(mut_si)
}
function nvptx_f16_from_bits(h: integer) -> float {
    let mutable mut_bits = h & 65535
    let mutable mut_s = (mut_bits >> 15) & 1
    let mutable mut_e = (mut_bits >> 10) & 31
    let mutable mut_m = mut_bits & 1023
    let mutable mut_val = 0.0
    if mut_e == 0 then {
        mut_val = (mut_m as float) * 5.960464477539063e-8
    } else if mut_e == 31 then {
        if mut_m == 0 then { mut_val = math.inf(0) } else { mut_val = math.NAN }
    } else {
        mut_val = (1.0 + (mut_m as float) / 1024.0) * math.pow(2.0, (mut_e - 15) as float)
    }
    if mut_s == 1 then { mut_val = -mut_val }
    return mut_val
}
function nvptx_f16_to_bits(x: float) -> integer {
    let r = nvptx_f16_round(x)
    if math.is_nan(r) then { return 0x7e00 }
    let mutable mut_neg = r < 0.0
    let mutable mut_ax = math.abs(r)
    if mut_ax == math.inf(1) then {
        if mut_neg then { return 0xfc00 }
        return 0x7c00
    }
    if mut_ax == 0.0 then {
        if mut_neg then { return 0x8000 }
        return 0
    }
    // scale
    let mutable mut_v = mut_ax
    let mutable mut_exp = 0
    while mut_v >= 2.0 {
        mut_v = mut_v / 2.0
        mut_exp += 1
    }
    while mut_v < 1.0 and mut_exp > -30 {
        mut_v = mut_v * 2.0
        mut_exp -= 1
    }
    let mutable mut_biased = mut_exp + 15
    let mutable mut_bits = 0
    if mut_biased >= 1 then {
        let mutable mut_frac_i = math.round_ties_even((mut_v - 1.0) * 1024.0) as integer
        mut_bits = (mut_biased << 10) | (mut_frac_i & 1023)
    } else {
        mut_bits = math.round_ties_even(mut_ax * 16777216.0) as integer
    }
    if mut_neg then { mut_bits = mut_bits | 0x8000 }
    return mut_bits & 65535
}
function nvptx_f16x2_make(lo: float, hi: float) -> integer {
    let mutable mut_lo = nvptx_f16_to_bits(lo) & 65535
    let mutable mut_hi = nvptx_f16_to_bits(hi) & 65535
    return mut_lo | (mut_hi << 16)
}
record NvptxF16x2 {
    lo: float,
    hi: float,
}
function nvptx_f16x2_lanes(a: integer) -> NvptxF16x2 {
    return NvptxF16x2(lo: nvptx_f16_from_bits(a & 65535), hi: nvptx_f16_from_bits((a >> 16) & 65535))
}

// ---- identifiers ----
function nvptx__block_dim_x() -> integer { return 1 }
function nvptx__block_dim_y() -> integer { return 1 }
function nvptx__block_dim_z() -> integer { return 1 }
function nvptx__block_idx_x() -> integer { return 0 }
function nvptx__block_idx_y() -> integer { return 0 }
function nvptx__block_idx_z() -> integer { return 0 }
function nvptx__grid_dim_x() -> integer { return 1 }
function nvptx__grid_dim_y() -> integer { return 1 }
function nvptx__grid_dim_z() -> integer { return 1 }
function nvptx__thread_idx_x() -> integer { return 0 }
function nvptx__thread_idx_y() -> integer { return 0 }
function nvptx__thread_idx_z() -> integer { return 0 }
function nvptx__syncthreads() -> unit { arch_fence_issue() }
function nvptx_trap() -> unit { errors.panic("nvptx: trap") }
function nvptx_vprintf(format: [integer], offset: integer = 0, valist: integer = 0) -> integer { return 0 }
function nvptx___assert_fail(message: [integer], file: [integer], line: integer, function_name: [integer]) -> unit {
    errors.panic("nvptx: assertion failed")
}
function nvptx_malloc(size: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable mut_i = 0
    while mut_i < size {
        out.push(0)
        mut_i += 1
    }
    return out
}
function nvptx_free(ptr: [integer]) -> unit {
    // In the software model the pointer is an X list owned by the runtime GC;
    // free is a deterministic no-op that records its release in the arch
    // software event counter so callers can observe the lifecycle event.
    arch_fence_issue()
}

// ---- f16x2 packed arithmetic ----
function nvptx_f16x2_add(a: integer, b: integer) -> integer {
    let pa = nvptx_f16x2_lanes(a)
    let pb = nvptx_f16x2_lanes(b)
    return nvptx_f16x2_make(pa.lo + pb.lo, pa.hi + pb.hi)
}
function nvptx_f16x2_sub(a: integer, b: integer) -> integer {
    let pa = nvptx_f16x2_lanes(a)
    let pb = nvptx_f16x2_lanes(b)
    return nvptx_f16x2_make(pa.lo - pb.lo, pa.hi - pb.hi)
}
function nvptx_f16x2_mul(a: integer, b: integer) -> integer {
    let pa = nvptx_f16x2_lanes(a)
    let pb = nvptx_f16x2_lanes(b)
    return nvptx_f16x2_make(pa.lo * pb.lo, pa.hi * pb.hi)
}
function nvptx_f16x2_fma(a: integer, b: integer, c: integer) -> integer {
    let pa = nvptx_f16x2_lanes(a)
    let pb = nvptx_f16x2_lanes(b)
    let pc = nvptx_f16x2_lanes(c)
    return nvptx_f16x2_make(pa.lo * pb.lo + pc.lo, pa.hi * pb.hi + pc.hi)
}
function nvptx_f16x2_neg(a: integer) -> integer {
    let pa = nvptx_f16x2_lanes(a)
    return nvptx_f16x2_make(-pa.lo, -pa.hi)
}
function nvptx_f16x2_min(a: integer, b: integer) -> integer {
    let pa = nvptx_f16x2_lanes(a)
    let pb = nvptx_f16x2_lanes(b)
    let mutable mut_lo = pa.lo
    if pb.lo < mut_lo then { mut_lo = pb.lo }
    let mutable mut_hi = pa.hi
    if pb.hi < mut_hi then { mut_hi = pb.hi }
    return nvptx_f16x2_make(mut_lo, mut_hi)
}
function nvptx_f16x2_max(a: integer, b: integer) -> integer {
    let pa = nvptx_f16x2_lanes(a)
    let pb = nvptx_f16x2_lanes(b)
    let mutable mut_lo = pa.lo
    if pb.lo > mut_lo then { mut_lo = pb.lo }
    let mutable mut_hi = pa.hi
    if pb.hi > mut_hi then { mut_hi = pb.hi }
    return nvptx_f16x2_make(mut_lo, mut_hi)
}
function nvptx_f16x2_min_nan(a: integer, b: integer) -> integer {
    return nvptx_f16x2_min(a, b)
}
function nvptx_f16x2_max_nan(a: integer, b: integer) -> integer {
    return nvptx_f16x2_max(a, b)
}
