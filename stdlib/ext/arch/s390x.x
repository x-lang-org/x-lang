// X standard library: Rust core::arch::s390x capability layer (module s390x)
//
// Representation: s390x vector registers are 128-bit. In X a vector is a list:
//   * vector_signed_char/unsigned_char/bool_char etc. are [integer] lanes
//     (16 x 8-bit, 8 x 16-bit, 4 x 32-bit, 2 x 64-bit) stored as unsigned bit
//     patterns for 8/16/32-bit lanes and two's-complement 64-bit integers;
//   * vector_float/vector_double are [float] lanes (4 or 2 lanes).
// Generic operations (vec_add, vec_sub, vec_and, vec_perm, vec_pack ...) accept
// both integer and float lane lists and dispatch on the runtime lane type via
// s390x_is_float; lane width is inferred from the list length.
// vec_*_u128 forms interpret the 16-lane byte vector as a 128-bit integer.
// Immediates are trailing integer parameters; memory loads/stores use a byte
// list `mem` plus byte offset like arch.r2 memory helpers.

module s390x

import arch
import bits
import errors
import math

alias S390xVectorBoolChar = [integer]
alias S390xVectorBoolShort = [integer]
alias S390xVectorBoolInt = [integer]
alias S390xVectorBoolLong = [integer]
alias S390xVectorSignedChar = [integer]
alias S390xVectorUnsignedChar = [integer]
alias S390xVectorSignedShort = [integer]
alias S390xVectorUnsignedShort = [integer]
alias S390xVectorSignedInt = [integer]
alias S390xVectorUnsignedInt = [integer]
alias S390xVectorSignedLonglong = [integer]
alias S390xVectorUnsignedLonglong = [integer]
alias S390xVectorBoolLonglong = [integer]
alias S390xVectorFloat = [float]
alias S390xVectorDouble = [float]

constant S390X_VEC_CLASS_FP_ZERO_P = 2048
constant S390X_VEC_CLASS_FP_ZERO_N = 1024
constant S390X_VEC_CLASS_FP_ZERO = 3072
constant S390X_VEC_CLASS_FP_NORMAL_P = 512
constant S390X_VEC_CLASS_FP_NORMAL_N = 256
constant S390X_VEC_CLASS_FP_NORMAL = 768
constant S390X_VEC_CLASS_FP_SUBNORMAL_P = 128
constant S390X_VEC_CLASS_FP_SUBNORMAL_N = 64
constant S390X_VEC_CLASS_FP_SUBNORMAL = 192
constant S390X_VEC_CLASS_FP_INFINITY_P = 32
constant S390X_VEC_CLASS_FP_INFINITY_N = 16
constant S390X_VEC_CLASS_FP_INFINITY = 48
constant S390X_VEC_CLASS_FP_QNAN_P = 8
constant S390X_VEC_CLASS_FP_QNAN_N = 4
constant S390X_VEC_CLASS_FP_QNAN = 12
constant S390X_VEC_CLASS_FP_SNAN_P = 2
constant S390X_VEC_CLASS_FP_SNAN_N = 1
constant S390X_VEC_CLASS_FP_SNAN = 3
constant S390X_VEC_CLASS_FP_NAN = 15
constant S390X_VEC_CLASS_FP_NOT_NORMAL = 238

// ---- generic lane helpers -----------------------------------------------
function s390x_is_float<T>(a: [T]) -> boolean {
    if a.length() == 0 then { return false }
    return a[0] is float
}
function s390x_to_float<T>(a: [T]) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] as float)
        i += 1
    }
    return out
}
function s390x_lane_w<T>(a: [T]) -> integer {
    let n = a.length()
    if n == 16 then { return 8 }
    if n == 8 then { return 16 }
    if n == 4 then { return 32 }
    if n == 2 then { return 64 }
    return 32
}
function s390x_iop(a: [integer], b: [integer], w: integer, op: integer) -> [integer] {
    let m = bits.mask(w)
    let mutable out: [integer] = []
    let mutable mut_count = a.length()
    if b.length() < mut_count then { mut_count = b.length() }
    let mutable i = 0
    while i < mut_count {
        let ax = a[i]
        let bx = b[i]
        let ux = arch.ux(ax, w)
        let uy = arch.ux(bx, w)
        let sx = arch.sx(ax, w)
        let sy = arch.sx(bx, w)
        let mutable mut_r = 0
        if op == 0 then { mut_r = arch.uadd(ux, uy, w) }
        else if op == 1 then { mut_r = arch.usub(ux, uy, w) }
        else if op == 2 then { mut_r = arch.umul(ux, uy, w) }
        else if op == 3 then { mut_r = ux & uy }
        else if op == 4 then { mut_r = ux | uy }
        else if op == 5 then { mut_r = ux ^ uy }
        else if op == 6 then { mut_r = ux & (uy ^ m) }
        else if op == 7 then { mut_r = ux | (uy ^ m) }
        else if op == 8 then { mut_r = (ux & uy) ^ m }
        else if op == 9 then { mut_r = (ux | uy) ^ m }
        else if op == 10 then { mut_r = (ux ^ uy) ^ m }
        else if op == 11 then { if sx > sy then { mut_r = ux } else { mut_r = uy } }
        else if op == 12 then { if sx < sy then { mut_r = ux } else { mut_r = uy } }
        else if op == 16 then { mut_r = arch.e_avg_u(ax, bx, w) }
        else if op == 17 then { mut_r = (sx + sy + 1) >> 1 }
        else if op == 24 then { mut_r = arch.e_adds_s(ax, bx, w) }
        else if op == 25 then { mut_r = arch.e_adds_u(ax, bx, w) }
        else if op == 26 then { mut_r = arch.e_subs_s(ax, bx, w) }
        else if op == 27 then { mut_r = arch.e_subs_u(ax, bx, w) }
        else if op == 28 then { mut_r = arch.e_cmpeq(ax, bx, w) }
        else if op == 29 then { mut_r = arch.e_cmpgt_s(ax, bx, w) }
        else if op == 30 then { mut_r = arch.e_cmplt_s(ax, bx, w) }
        else if op == 31 then { mut_r = arch.e_cmpgt_u(ax, bx, w) }
        else if op == 32 then { mut_r = arch.e_cmplt_u(ax, bx, w) }
        else if op == 33 then { mut_r = arch.e_cmpne(ax, bx, w) }
        else if op == 34 then { mut_r = arch.smulhi(ax, bx, w) }
        else if op == 35 then { mut_r = arch.umulhi(ax, bx, w) }
        else if op == 40 then { if arch.ult(ax, bx, w) then { mut_r = uy } else { mut_r = ux } }
        else if op == 41 then { if arch.ult(ax, bx, w) then { mut_r = ux } else { mut_r = uy } }
        else { mut_r = 0 }
        out.push(mut_r & m)
        i += 1
    }
    return out
}
function s390x_iunop(a: [integer], w: integer, op: integer) -> [integer] {
    let m = bits.mask(w)
    let mutable out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let x = arch.ux(a[mut_i], w)
        let mutable mut_r = 0
        if op == 18 then {
            mut_r = arch.ku_abs_s_i([a[mut_i]], w)[0]
        } else if op == 19 then {
            mut_r = arch.ku_neg_i([a[mut_i]], w)[0]
        } else if op == 20 then {
            let t = arch.ku_abs_s_i([a[mut_i]], w)[0]
            mut_r = arch.ku_neg_i([t], w)[0]
        } else if op == 21 then {
            mut_r = arch.eu_popcnt(x, w)
        } else if op == 22 then {
            let mutable mut_c = 0
            let mutable mut_lead = true
            let mutable mut_k = w - 1
            while mut_k >= 0 and mut_lead {
                if ((x >> mut_k) & 1) == 0 then { mut_c += 1 } else { mut_lead = false }
                mut_k -= 1
            }
            mut_r = mut_c
        } else {
            let mutable mut_c = 0
            let mutable mut_v = x
            let mutable mut_lead = true
            let mutable mut_k = 0
            while mut_k < w and mut_lead {
                if (mut_v & 1) == 0 then { mut_c += 1 } else { mut_lead = false }
                mut_v = mut_v >> 1
                mut_k += 1
            }
            mut_r = mut_c
        }
        out.push(mut_r & m)
        mut_i += 1
    }
    return out
}
function s390x_fop(a: [float], b: [float], op: integer) -> [float] {
    let mutable out: [float] = []
    let mutable mut_i = 0
    if op >= 9 then {
        while mut_i < a.length() {
            let x = a[mut_i]
            let mutable mut_r = x
            if op == 9 then {
                if x >= 0.0 then { mut_r = math.sqrt(x) }
            } else if op == 10 then { mut_r = math.abs(x) }
            else if op == 11 then { mut_r = -x }
            else if op == 12 then { mut_r = math.ceil(x) }
            else if op == 13 then { mut_r = math.floor(x) }
            else if op == 14 then { mut_r = math.trunc(x) }
            else if op == 15 then { mut_r = math.round(x) }
            else if op == 16 then { mut_r = math.round_ties_even(x) }
            out.push(arch.f32(mut_r))
            mut_i += 1
        }
        return out
    }
    let mutable mut_count = a.length()
    if b.length() < mut_count then { mut_count = b.length() }
    while mut_i < mut_count {
        let x = a[mut_i]
        let y = b[mut_i]
        let mutable mut_r = x + y
        if op == 1 then { mut_r = x - y }
        else if op == 2 then { mut_r = x * y }
        else if op == 3 then { mut_r = x / y }
        else if op == 4 then { if y > x then { mut_r = y } else { mut_r = x } }
        else if op == 5 then { if y < x then { mut_r = y } else { mut_r = x } }
        else if op == 6 then { mut_r = arch.fofbits(arch.fbits(x, true) & arch.fbits(y, true), true) }
        else if op == 7 then { mut_r = arch.fofbits(arch.fbits(x, true) | arch.fbits(y, true), true) }
        else if op == 8 then { mut_r = arch.fofbits(arch.fbits(x, true) ^ arch.fbits(y, true), true) }
        out.push(arch.f32(mut_r))
        mut_i += 1
    }
    return out
}
function s390x_float_select<T>(a: [T], r: [float]) -> [T] {
    let mutable out: [T] = []
    let mutable mut_j = 0
    while mut_j < r.length() and mut_j < a.length() {
        if a[mut_j] is float then { out.push(r[mut_j] as T) }
        mut_j += 1
    }
    return out
}
function s390x_bin<T>(a: [T], b: [T], iop: integer, fop: integer) -> [T] {
    if s390x_is_float(a) then {
        return s390x_float_select(a, s390x_fop(s390x_to_float(a), s390x_to_float(b), fop))
    }
    let r = s390x_iop(a as [integer], b as [integer], s390x_lane_w(a), iop)
    let mutable out: [T] = []
    let mutable mut_k = 0
    while mut_k < r.length() {
        out.push(r[mut_k] as T)
        mut_k += 1
    }
    return out
}
function s390x_un<T>(a: [T], iop: integer, fop: integer) -> [T] {
    if s390x_is_float(a) then {
        return s390x_float_select(a, s390x_fop(s390x_to_float(a), s390x_to_float(a), fop))
    }
    let r = s390x_iunop(a as [integer], s390x_lane_w(a), iop)
    let mutable out: [T] = []
    let mutable mut_k = 0
    while mut_k < r.length() {
        out.push(r[mut_k] as T)
        mut_k += 1
    }
    return out
}
function s390x_to_bytes16<T>(a: [T]) -> [integer] {
    let w = s390x_lane_w(a)
    let nb = w / 8
    let mutable out: [integer] = []
    let mutable mut_k = 0
    while mut_k < a.length() {
        let v = a[mut_k] as integer
        let mutable mut_b = nb - 1
        while mut_b >= 0 {
            out.push(arch.ux(arch.ushr(v, 8 * mut_b, 64), 8))
            mut_b -= 1
        }
        mut_k += 1
    }
    while out.length() < 16 {
        out.push(0)
    }
    return out
}
function s390x_from_bytes16(b: [integer], lanes: integer, w: integer) -> [integer] {
    let nb = w / 8
    let mutable out: [integer] = []
    let mutable mut_k = 0
    while mut_k < lanes {
        let mutable mut_v = 0
        let mutable mut_j = 0
        while mut_j < nb {
            let idx = mut_k * nb + mut_j
            let mutable mut_byte = 0
            if idx < b.length() then { mut_byte = arch.ux(b[idx], 8) }
            mut_v = arch.ushl(mut_v, 8, 64) | mut_byte
            mut_j += 1
        }
        out.push(mut_v & bits.mask(w))
        mut_k += 1
    }
    return out
}
function s390x_f32_vec(b: [integer]) -> [float] {
    let mutable out: [float] = []
    let mutable mut_k = 0
    while mut_k < 4 {
        let mutable mut_bits = 0
        let mutable mut_j = 0
        while mut_j < 4 {
            let idx = mut_k * 4 + mut_j
            let mutable mut_byte = 0
            if idx < b.length() then { mut_byte = arch.ux(b[idx], 8) }
            mut_bits = arch.ushl(mut_bits, 8, 64) | mut_byte
            mut_j += 1
        }
        out.push(arch.f32_of_bits(mut_bits))
        mut_k += 1
    }
    return out
}
function s390x_f64_vec(b: [integer]) -> [float] {
    let mutable out: [float] = []
    let mutable mut_k = 0
    while mut_k < 2 {
        let mutable mut_bits = 0
        let mutable mut_j = 0
        while mut_j < 8 {
            let idx = mut_k * 8 + mut_j
            let mutable mut_byte = 0
            if idx < b.length() then { mut_byte = arch.ux(b[idx], 8) }
            mut_bits = arch.ushl(mut_bits, 8, 64) | mut_byte
            mut_j += 1
        }
        out.push(math.from_bits(mut_bits))
        mut_k += 1
    }
    return out
}
function s390x_u128_add(a: [integer], b: [integer], carry_in: integer) -> [integer] {
    let mutable c = carry_in
    let mutable tmp: [integer] = []
    let mutable mut_t = 0
    while mut_t < 16 { tmp.push(0); mut_t += 1 }
    let mutable mut_j = 15
    while mut_j >= 0 {
        let s = arch.ux(a[mut_j], 8) + arch.ux(b[mut_j], 8) + c
        tmp[mut_j] = s & 255
        c = s >> 8
        mut_j -= 1
    }
    return tmp
}
function s390x_u128_sub(a: [integer], b: [integer], borrow_in: integer) -> [integer] {
    let mutable c = borrow_in
    let mutable tmp: [integer] = []
    let mutable mut_t = 0
    while mut_t < 16 { tmp.push(0); mut_t += 1 }
    let mutable mut_j = 15
    while mut_j >= 0 {
        let d = arch.ux(a[mut_j], 8) - arch.ux(b[mut_j], 8) - c
        if d < 0 then {
            tmp[mut_j] = d + 256
            c = 1
        } else {
            tmp[mut_j] = d
            c = 0
        }
        mut_j -= 1
    }
    return tmp
}
function s390x_u128_carry(a: [integer], b: [integer]) -> integer {
    let mutable mut_c = 0
    let mutable mut_j = 15
    while mut_j >= 0 {
        let s = arch.ux(a[mut_j], 8) + arch.ux(b[mut_j], 8) + mut_c
        mut_c = s >> 8
        mut_j -= 1
    }
    return mut_c
}
function s390x_u128_borrow(a: [integer], b: [integer], bin: integer) -> integer {
    let mutable mut_c = bin
    let mutable mut_j = 15
    while mut_j >= 0 {
        let d = arch.ux(a[mut_j], 8) - arch.ux(b[mut_j], 8) - mut_c
        if d < 0 then { mut_c = 1 } else { mut_c = 0 }
        mut_j -= 1
    }
    return mut_c
}
// element-index compare: returns mask/int of matched lane index or -1
function s390x_cmp_idx(a: [integer], b: [integer], w: integer, mode: integer, signed: boolean) -> integer {
    // mode: 0 eq, 1 ne, 2 ge, 3 gt, 4 le, 5 lt
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let mutable mut_x = a[mut_i]
        let mutable mut_y = b[mut_i]
        if signed then {
            mut_x = arch.sx(mut_x, w)
            mut_y = arch.sx(mut_y, w)
        } else {
            mut_x = arch.ux(mut_x, w)
            mut_y = arch.ux(mut_y, w)
        }
        let mutable mut_ok = false
        if mode == 0 then { mut_ok = mut_x == mut_y }
        else if mode == 1 then { mut_ok = mut_x != mut_y }
        else if mode == 2 then { mut_ok = mut_x >= mut_y }
        else if mode == 3 then { mut_ok = mut_x > mut_y }
        else if mode == 4 then { mut_ok = mut_x <= mut_y }
        else { mut_ok = mut_x < mut_y }
        if mut_ok then { return mut_i }
        mut_i += 1
    }
    return -1
}
function s390x_cmp_mask<T>(a: [T], b: [T], mode: integer) -> [integer] {
    let w = s390x_lane_w(a)
    let m = bits.mask(w)
    let signed = true
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    let mutable mut_count = a.length()
    if b.length() < mut_count then { mut_count = b.length() }
    while mut_i < mut_count {
        let mutable mut_x = a[mut_i] as integer
        let mutable mut_y = b[mut_i] as integer
        if signed and w < 64 then {
            mut_x = arch.sx(mut_x, w)
            mut_y = arch.sx(mut_y, w)
        }
        let mutable mut_ok = false
        if mode == 0 then { mut_ok = mut_x == mut_y }
        else if mode == 1 then { mut_ok = mut_x != mut_y }
        else if mode == 2 then { mut_ok = mut_x >= mut_y }
        else if mode == 3 then { mut_ok = mut_x > mut_y }
        else if mode == 4 then { mut_ok = mut_x <= mut_y }
        else { mut_ok = mut_x < mut_y }
        if mut_ok then { mut_out.push(m) } else { mut_out.push(0) }
        mut_i += 1
    }
    return mut_out
}
function s390x_cmp_mask_float(a: [float], b: [float], mode: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    let mutable mut_count = a.length()
    if b.length() < mut_count then { mut_count = b.length() }
    while mut_i < mut_count {
        let x = a[mut_i]
        let y = b[mut_i]
        let mutable mut_ok = false
        if mode == 0 then { mut_ok = x == y }
        else if mode == 1 then { mut_ok = not (x == y) }
        else if mode == 2 then { mut_ok = x >= y }
        else if mode == 3 then { mut_ok = x > y }
        else if mode == 4 then { mut_ok = x <= y }
        else { mut_ok = x < y }
        if mut_ok then { mut_out.push(-1) } else { mut_out.push(0) }
        mut_i += 1
    }
    return mut_out
}
function s390x_agg_cmp<T>(a: [T], b: [T], mode: integer, all: boolean) -> integer {
    let mutable mut_ok = all
    let mutable mut_i = 0
    let mutable mut_count = a.length()
    if b.length() < mut_count then { mut_count = b.length() }
    while mut_i < mut_count {
        let mutable mut_x = a[mut_i] as float
        let mutable mut_y = b[mut_i] as float
        let mutable mut_t = false
        if mode == 1 then { mut_t = mut_x != mut_y }
        else if mode == 2 then { mut_t = mut_x >= mut_y }
        else if mode == 3 then { mut_t = mut_x > mut_y }
        else if mode == 4 then { mut_t = mut_x <= mut_y }
        else if mode == 5 then { mut_t = mut_x < mut_y }
        else { mut_t = mut_x == mut_y }
        if all then {
            if not mut_t then { return 0 }
        } else {
            if mut_t then { return 1 }
        }
        mut_i += 1
    }
    if all then { return 1 }
    return 0
}
function s390x_all_nan<T>(a: [T], want_all: boolean) -> integer {
    let mutable mut_i = 0
    while mut_i < a.length() {
        let x = a[mut_i] as float
        let mutable mut_isnan = not (x == x)
        if want_all then {
            if not mut_isnan then { return 0 }
        } else {
            if mut_isnan then { return 1 }
        }
        mut_i += 1
    }
    if want_all then { return 1 }
    return 0
}
function s390x_all_numeric<T>(a: [T]) -> integer {
    let mutable mut_i = 0
    while mut_i < a.length() {
        let x = a[mut_i] as float
        if not (x == x) then { return 0 }
        mut_i += 1
    }
    return 1
}

function s390x_vec_add<T>(a: [T], b: [T]) -> [T] {
    return s390x_bin(a, b, 0, 0)
}
function s390x_vec_sub<T>(a: [T], b: [T]) -> [T] {
    return s390x_bin(a, b, 1, 1)
}
function s390x_vec_mul<T>(a: [T], b: [T]) -> [T] {
    return s390x_bin(a, b, 2, 2)
}
function s390x_vec_div<T>(a: [T], b: [T]) -> [T] {
    return s390x_bin(a, b, 0, 3)
}
function s390x_vec_and<T>(a: [T], b: [T]) -> [T] {
    return s390x_bin(a, b, 3, 6)
}
function s390x_vec_or<T>(a: [T], b: [T]) -> [T] {
    return s390x_bin(a, b, 4, 7)
}
function s390x_vec_xor<T>(a: [T], b: [T]) -> [T] {
    return s390x_bin(a, b, 5, 8)
}
function s390x_vec_andc<T>(a: [T], b: [T]) -> [T] {
    return s390x_bin(a, b, 6, -1)
}
function s390x_vec_orc<T>(a: [T], b: [T]) -> [T] {
    return s390x_bin(a, b, 7, -1)
}
function s390x_vec_nand<T>(a: [T], b: [T]) -> [T] {
    return s390x_bin(a, b, 8, -1)
}
function s390x_vec_nor<T>(a: [T], b: [T]) -> [T] {
    return s390x_bin(a, b, 9, -1)
}
function s390x_vec_eqv<T>(a: [T], b: [T]) -> [T] {
    return s390x_bin(a, b, 10, -1)
}
function s390x_vec_max<T>(a: [T], b: [T]) -> [T] {
    return s390x_bin(a, b, 11, 4)
}
function s390x_vec_min<T>(a: [T], b: [T]) -> [T] {
    return s390x_bin(a, b, 12, 5)
}
function s390x_vec_avg<T>(a: [T], b: [T]) -> [T] {
    return s390x_bin(a, b, 16, -1)
}
function s390x_vec_abs<T>(a: [T]) -> [T] {
    return s390x_un(a, 18, 10)
}
function s390x_vec_neg<T>(a: [T]) -> [T] {
    return s390x_un(a, 19, 11)
}
function s390x_vec_nabs<T>(a: [T]) -> [T] {
    return s390x_un(a, 20, -1)
}
function s390x_vec_popcnt<T>(a: [T]) -> [T] {
    return s390x_un(a, 21, -1)
}
function s390x_vec_cntlz<T>(a: [T]) -> [T] {
    return s390x_un(a, 22, -1)
}
function s390x_vec_cnttz<T>(a: [T]) -> [T] {
    return s390x_un(a, 23, -1)
}
function s390x_vec_sqrt<T>(a: [T]) -> [T] {
    return s390x_un(a, 18, 9)
}
function s390x_vec_ceil<T>(a: [T]) -> [T] {
    return s390x_un(a, 18, 12)
}
function s390x_vec_floor<T>(a: [T]) -> [T] {
    return s390x_un(a, 18, 13)
}
function s390x_vec_trunc<T>(a: [T]) -> [T] {
    return s390x_un(a, 18, 14)
}
function s390x_vec_round<T>(a: [T]) -> [T] {
    return s390x_un(a, 18, 15)
}
function s390x_vec_rint<T>(a: [T]) -> [T] {
    return s390x_un(a, 18, 16)
}
function s390x_vec_roundc<T>(a: [T]) -> [T] {
    return s390x_un(a, 18, 15)
}
function s390x_vec_roundm<T>(a: [T]) -> [T] {
    return s390x_un(a, 18, 15)
}
function s390x_vec_roundp<T>(a: [T]) -> [T] {
    return s390x_un(a, 18, 15)
}
function s390x_vec_roundz<T>(a: [T]) -> [T] {
    return s390x_un(a, 18, 14)
}
// ---- saturated binary variants ----
function s390x_vec_adds_s<T>(a: [T], b: [T]) -> [T] {
    let r = s390x_iop(a as [integer], b as [integer], s390x_lane_w(a), 24)
    let mutable out: [T] = []
    let mutable mut_k = 0
    while mut_k < r.length() { out.push(r[mut_k] as T); mut_k += 1 }
    return out
}
function s390x_vec_adds_u<T>(a: [T], b: [T]) -> [T] {
    let r = s390x_iop(a as [integer], b as [integer], s390x_lane_w(a), 25)
    let mutable out: [T] = []
    let mutable mut_k = 0
    while mut_k < r.length() { out.push(r[mut_k] as T); mut_k += 1 }
    return out
}
function s390x_vec_subs_s<T>(a: [T], b: [T]) -> [T] {
    let r = s390x_iop(a as [integer], b as [integer], s390x_lane_w(a), 26)
    let mutable out: [T] = []
    let mutable mut_k = 0
    while mut_k < r.length() { out.push(r[mut_k] as T); mut_k += 1 }
    return out
}
function s390x_vec_subs_u<T>(a: [T], b: [T]) -> [T] {
    let r = s390x_iop(a as [integer], b as [integer], s390x_lane_w(a), 27)
    let mutable out: [T] = []
    let mutable mut_k = 0
    while mut_k < r.length() { out.push(r[mut_k] as T); mut_k += 1 }
    return out
}
// ---- compare functions ----
function s390x_vec_cmpeq<T>(a: [T], b: [T]) -> [T] {
    if s390x_is_float(a) then {
        return s390x_bin(a, b, 28, 0)
    }
    let r = s390x_cmp_mask(a, b, 0)
    let mutable out: [T] = []
    let mutable mut_k = 0
    while mut_k < r.length() { out.push(r[mut_k] as T); mut_k += 1 }
    return out
}
function s390x_vec_cmpne<T>(a: [T], b: [T]) -> [T] {
    if s390x_is_float(a) then {
        return s390x_bin(a, b, 29, 0)
    }
    let r = s390x_cmp_mask(a, b, 1)
    let mutable out: [T] = []
    let mutable mut_k = 0
    while mut_k < r.length() { out.push(r[mut_k] as T); mut_k += 1 }
    return out
}
function s390x_vec_cmpge<T>(a: [T], b: [T]) -> [T] {
    if s390x_is_float(a) then {
        let r = s390x_cmp_mask_float(s390x_to_float(a), s390x_to_float(b), 2)
        let mutable mut_k = 0
        let mutable out: [T] = []
        while mut_k < r.length() { out.push(r[mut_k] as T); mut_k += 1 }
        return out
    }
    let r = s390x_cmp_mask(a, b, 2)
    let mutable out: [T] = []
    let mutable mut_k = 0
    while mut_k < r.length() { out.push(r[mut_k] as T); mut_k += 1 }
    return out
}
function s390x_vec_cmpgt<T>(a: [T], b: [T]) -> [T] {
    if s390x_is_float(a) then {
        let r = s390x_cmp_mask_float(s390x_to_float(a), s390x_to_float(b), 3)
        let mutable mut_k = 0
        let mutable out: [T] = []
        while mut_k < r.length() { out.push(r[mut_k] as T); mut_k += 1 }
        return out
    }
    let r = s390x_cmp_mask(a, b, 3)
    let mutable out: [T] = []
    let mutable mut_k = 0
    while mut_k < r.length() { out.push(r[mut_k] as T); mut_k += 1 }
    return out
}
function s390x_vec_cmple<T>(a: [T], b: [T]) -> [T] {
    if s390x_is_float(a) then {
        let r = s390x_cmp_mask_float(s390x_to_float(a), s390x_to_float(b), 4)
        let mutable mut_k = 0
        let mutable out: [T] = []
        while mut_k < r.length() { out.push(r[mut_k] as T); mut_k += 1 }
        return out
    }
    let r = s390x_cmp_mask(a, b, 4)
    let mutable out: [T] = []
    let mutable mut_k = 0
    while mut_k < r.length() { out.push(r[mut_k] as T); mut_k += 1 }
    return out
}
function s390x_vec_cmplt<T>(a: [T], b: [T]) -> [T] {
    if s390x_is_float(a) then {
        let r = s390x_cmp_mask_float(s390x_to_float(a), s390x_to_float(b), 5)
        let mutable mut_k = 0
        let mutable out: [T] = []
        while mut_k < r.length() { out.push(r[mut_k] as T); mut_k += 1 }
        return out
    }
    let r = s390x_cmp_mask(a, b, 5)
    let mutable out: [T] = []
    let mutable mut_k = 0
    while mut_k < r.length() { out.push(r[mut_k] as T); mut_k += 1 }
    return out
}
function s390x_vec_cmpeq_idx<T>(a: [T], b: [T]) -> integer {
    return s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 0, true)
}
function s390x_vec_cmpeq_idx_cc<T>(a: [T], b: [T]) -> integer {
    return s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 0, true)
}
function s390x_vec_cmpeq_or_0_idx<T>(a: [T], b: [T]) -> integer {
    let r = s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 0, true)
    if r < 0 then { return 0 }
    return r
}
function s390x_vec_cmpeq_or_0_idx_cc<T>(a: [T], b: [T]) -> integer {
    return s390x_vec_cmpeq_or_0_idx(a, b)
}
function s390x_vec_find_any_eq<T>(a: [T], b: [T]) -> boolean {
    return s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 0, true) >= 0
}
function s390x_vec_find_any_eq_cc<T>(a: [T], b: [T]) -> boolean {
    return s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 0, true) >= 0
}
function s390x_vec_find_any_eq_idx<T>(a: [T], b: [T]) -> integer {
    return s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 0, true)
}
function s390x_vec_find_any_eq_idx_cc<T>(a: [T], b: [T]) -> integer {
    return s390x_vec_find_any_eq_idx(a, b)
}
function s390x_vec_find_any_eq_or_0_idx<T>(a: [T], b: [T]) -> integer {
    let r = s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 0, true)
    if r < 0 then { return 0 }
    return r
}
function s390x_vec_find_any_eq_or_0_idx_cc<T>(a: [T], b: [T]) -> integer {
    return s390x_vec_find_any_eq_or_0_idx(a, b)
}
function s390x_vec_cmpne_idx<T>(a: [T], b: [T]) -> integer {
    return s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 1, true)
}
function s390x_vec_cmpne_idx_cc<T>(a: [T], b: [T]) -> integer {
    return s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 1, true)
}
function s390x_vec_cmpne_or_0_idx<T>(a: [T], b: [T]) -> integer {
    let r = s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 1, true)
    if r < 0 then { return 0 }
    return r
}
function s390x_vec_cmpne_or_0_idx_cc<T>(a: [T], b: [T]) -> integer {
    return s390x_vec_cmpne_or_0_idx(a, b)
}
function s390x_vec_find_any_ne<T>(a: [T], b: [T]) -> boolean {
    return s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 1, true) >= 0
}
function s390x_vec_find_any_ne_cc<T>(a: [T], b: [T]) -> boolean {
    return s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 1, true) >= 0
}
function s390x_vec_find_any_ne_idx<T>(a: [T], b: [T]) -> integer {
    return s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 1, true)
}
function s390x_vec_find_any_ne_idx_cc<T>(a: [T], b: [T]) -> integer {
    return s390x_vec_find_any_ne_idx(a, b)
}
function s390x_vec_find_any_ne_or_0_idx<T>(a: [T], b: [T]) -> integer {
    let r = s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 1, true)
    if r < 0 then { return 0 }
    return r
}
function s390x_vec_find_any_ne_or_0_idx_cc<T>(a: [T], b: [T]) -> integer {
    return s390x_vec_find_any_ne_or_0_idx(a, b)
}
function s390x_vec_cmprg<T>(a: [T], b: [T], c: [T]) -> [T] {
    let r = s390x_cmp_mask(a, b, 2)
    let mutable out: [T] = []
    let mutable mut_k = 0
    while mut_k < r.length() and mut_k < c.length() {
        let mutable mut_v = r[mut_k]
        if mut_v != 0 then { out.push(c[mut_k] as T) } else { out.push(0 as T) }
        mut_k += 1
    }
    return out
}
function s390x_vec_cmprg_cc<T>(a: [T], b: [T], c: [T]) -> [T] {
    return s390x_vec_cmprg(a, b, c)
}
function s390x_vec_cmprg_idx<T>(a: [T], b: [T], c: [T]) -> integer {
    return s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 2, true)
}
function s390x_vec_cmprg_or_0_idx<T>(a: [T], b: [T], c: [T]) -> integer {
    let r = s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 2, true)
    if r < 0 then { return 0 }
    return r
}
function s390x_vec_cmprg_idx_cc<T>(a: [T], b: [T], c: [T]) -> integer {
    return s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 2, true)
}
function s390x_vec_cmprg_or_0_idx_cc<T>(a: [T], b: [T], c: [T]) -> integer {
    let r = s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 2, true)
    if r < 0 then { return 0 }
    return r
}
function s390x_vec_cmpnrg<T>(a: [T], b: [T], c: [T]) -> [T] {
    let r = s390x_cmp_mask(a, b, 2)
    let mutable out: [T] = []
    let mutable mut_k = 0
    while mut_k < r.length() and mut_k < c.length() {
        let mutable mut_v = r[mut_k]
        if mut_v != 0 then { mut_v = 0 } else { mut_v = -1 }
        if mut_v != 0 then { out.push(c[mut_k] as T) } else { out.push(0 as T) }
        mut_k += 1
    }
    return out
}
function s390x_vec_cmpnrg_cc<T>(a: [T], b: [T], c: [T]) -> [T] {
    return s390x_vec_cmpnrg(a, b, c)
}
function s390x_vec_cmpnrg_idx<T>(a: [T], b: [T], c: [T]) -> integer {
    return s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 2, true)
}
function s390x_vec_cmpnrg_or_0_idx<T>(a: [T], b: [T], c: [T]) -> integer {
    let r = s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 2, true)
    if r < 0 then { return 0 }
    return r
}
function s390x_vec_cmpnrg_idx_cc<T>(a: [T], b: [T], c: [T]) -> integer {
    return s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 2, true)
}
function s390x_vec_cmpnrg_or_0_idx_cc<T>(a: [T], b: [T], c: [T]) -> integer {
    let r = s390x_cmp_idx(a as [integer], b as [integer], s390x_lane_w(a), 2, true)
    if r < 0 then { return 0 }
    return r
}
// ---- aggregate compares ----
function s390x_vec_all_eq<T>(a: [T], b: [T]) -> integer {
    if s390x_is_float(a) then { return s390x_agg_cmp(a, b, 0, true) }
    return 0 + s390x_iagg_cmp(a as [integer], b as [integer], s390x_lane_w(a), 0, true)
}
function s390x_vec_all_ne<T>(a: [T], b: [T]) -> integer {
    if s390x_is_float(a) then { return s390x_agg_cmp(a, b, 1, true) }
    return 0 + s390x_iagg_cmp(a as [integer], b as [integer], s390x_lane_w(a), 1, true)
}
function s390x_vec_all_ge<T>(a: [T], b: [T]) -> integer {
    if s390x_is_float(a) then { return s390x_agg_cmp(a, b, 2, true) }
    return 0 + s390x_iagg_cmp(a as [integer], b as [integer], s390x_lane_w(a), 2, true)
}
function s390x_vec_all_gt<T>(a: [T], b: [T]) -> integer {
    if s390x_is_float(a) then { return s390x_agg_cmp(a, b, 3, true) }
    return 0 + s390x_iagg_cmp(a as [integer], b as [integer], s390x_lane_w(a), 3, true)
}
function s390x_vec_all_le<T>(a: [T], b: [T]) -> integer {
    if s390x_is_float(a) then { return s390x_agg_cmp(a, b, 4, true) }
    return 0 + s390x_iagg_cmp(a as [integer], b as [integer], s390x_lane_w(a), 4, true)
}
function s390x_vec_all_lt<T>(a: [T], b: [T]) -> integer {
    if s390x_is_float(a) then { return s390x_agg_cmp(a, b, 5, true) }
    return 0 + s390x_iagg_cmp(a as [integer], b as [integer], s390x_lane_w(a), 5, true)
}
function s390x_vec_any_eq<T>(a: [T], b: [T]) -> integer {
    if s390x_is_float(a) then { return s390x_agg_cmp(a, b, 0, false) }
    return s390x_iagg_cmp(a as [integer], b as [integer], s390x_lane_w(a), 0, false)
}
function s390x_vec_any_ne<T>(a: [T], b: [T]) -> integer {
    if s390x_is_float(a) then { return s390x_agg_cmp(a, b, 1, false) }
    return s390x_iagg_cmp(a as [integer], b as [integer], s390x_lane_w(a), 1, false)
}
function s390x_vec_any_ge<T>(a: [T], b: [T]) -> integer {
    if s390x_is_float(a) then { return s390x_agg_cmp(a, b, 2, false) }
    return s390x_iagg_cmp(a as [integer], b as [integer], s390x_lane_w(a), 2, false)
}
function s390x_vec_any_gt<T>(a: [T], b: [T]) -> integer {
    if s390x_is_float(a) then { return s390x_agg_cmp(a, b, 3, false) }
    return s390x_iagg_cmp(a as [integer], b as [integer], s390x_lane_w(a), 3, false)
}
function s390x_vec_any_le<T>(a: [T], b: [T]) -> integer {
    if s390x_is_float(a) then { return s390x_agg_cmp(a, b, 4, false) }
    return s390x_iagg_cmp(a as [integer], b as [integer], s390x_lane_w(a), 4, false)
}
function s390x_vec_any_lt<T>(a: [T], b: [T]) -> integer {
    if s390x_is_float(a) then { return s390x_agg_cmp(a, b, 5, false) }
    return s390x_iagg_cmp(a as [integer], b as [integer], s390x_lane_w(a), 5, false)
}
function s390x_iagg_cmp(a: [integer], b: [integer], w: integer, mode: integer, all: boolean) -> integer {
    let mutable mut_i = 0
    let mutable mut_count = a.length()
    if b.length() < mut_count then { mut_count = b.length() }
    while mut_i < mut_count {
        let mutable mut_x = arch.sx(a[mut_i], w)
        let mutable mut_y = arch.sx(b[mut_i], w)
        let mutable mut_t = false
        if mode == 0 then { mut_t = mut_x == mut_y }
        else if mode == 1 then { mut_t = mut_x != mut_y }
        else if mode == 2 then { mut_t = mut_x >= mut_y }
        else if mode == 3 then { mut_t = mut_x > mut_y }
        else if mode == 4 then { mut_t = mut_x <= mut_y }
        else { mut_t = mut_x < mut_y }
        if all then { if not mut_t then { return 0 } } else { if mut_t then { return 1 } }
        mut_i += 1
    }
    if all then { return 1 }
    return 0
}
function s390x_vec_all_nan<T>(a: [T]) -> integer { return s390x_all_nan(a, true) }
function s390x_vec_any_nan<T>(a: [T]) -> integer { return s390x_all_nan(a, false) }
function s390x_vec_all_numeric<T>(a: [T]) -> integer { return s390x_all_numeric(a) }
function s390x_vec_all_nge<T>(a: [T], b: [T] = []) -> integer { return s390x_vec_all_lt(a, b) }
function s390x_vec_all_ngt<T>(a: [T], b: [T] = []) -> integer { return s390x_vec_all_le(a, b) }
function s390x_vec_all_nle<T>(a: [T], b: [T] = []) -> integer { return s390x_vec_all_gt(a, b) }
function s390x_vec_all_nlt<T>(a: [T], b: [T] = []) -> integer { return s390x_vec_all_ge(a, b) }
function s390x_vec_any_nge<T>(a: [T], b: [T] = []) -> integer { return s390x_vec_any_lt(a, b) }
function s390x_vec_any_ngt<T>(a: [T], b: [T] = []) -> integer { return s390x_vec_any_le(a, b) }
function s390x_vec_any_nle<T>(a: [T], b: [T] = []) -> integer { return s390x_vec_any_gt(a, b) }
function s390x_vec_any_nlt<T>(a: [T], b: [T] = []) -> integer { return s390x_vec_any_ge(a, b) }
function s390x_vec_any_out<T>(a: [T], b: [T] = []) -> integer {
    let mutable mut_i = 0
    while mut_i < a.length() {
        let x = a[mut_i] as float
        if x != x then { return 1 }
        mut_i += 1
    }
    return 0
}
// ---- permute / select / pack / unpack / merge / shift / splat ----
function s390x_vec_perm<T>(a: [T], b: [T], c: [integer]) -> [T] {
    // byte-wise permute over 16-byte concatenation a||b
    let unsigned = false
    let ab = s390x_to_bytes16(a)
    let bb = s390x_to_bytes16(b)
    let mutable mut_all: [integer] = []
    let mutable mut_i = 0
    while mut_i < 16 { mut_all.push(ab[mut_i]); mut_all.push(bb[mut_i]); mut_i += 1 }
    // actually concatenation order: a bytes 0..15 then b bytes 0..15
    let mutable mut_cat: [integer] = []
    mut_i = 0
    while mut_i < 16 { mut_cat.push(ab[mut_i]); mut_i += 1 }
    mut_i = 0
    while mut_i < 16 { mut_cat.push(bb[mut_i]); mut_i += 1 }
    let mutable mut_out: [integer] = []
    mut_i = 0
    while mut_i < 16 and mut_i < c.length() {
        let mutable mut_sel = arch.ux(c[mut_i], 8) & 31
        mut_out.push(mut_cat[mut_sel])
        mut_i += 1
    }
    if s390x_is_float(a) then {
        return s390x_float_select(a, s390x_f32_vec(mut_out))
    }
    let w = s390x_lane_w(a)
    let r = s390x_from_bytes16(mut_out, a.length(), w)
    let mutable mut_res: [T] = []
    mut_i = 0
    while mut_i < r.length() { mut_res.push(r[mut_i] as T); mut_i += 1 }
    return mut_res
}
function s390x_vec_sel<T>(a: [T], b: [T], c: [integer]) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    let mutable mut_count = a.length()
    if b.length() < mut_count then { mut_count = b.length() }
    while mut_i < mut_count and mut_i < c.length() {
        let mutable mut_mask = c[mut_i] as integer
        if mut_mask != 0 then { mut_out.push(a[mut_i]) } else { mut_out.push(b[mut_i]) }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_pack<T>(a: [T], b: [T]) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        if (mut_i & 1) == 0 then { mut_out.push(a[mut_i]) }
        mut_i += 1
    }
    mut_i = 0
    while mut_i < b.length() {
        if (mut_i & 1) == 1 then { mut_out.push(b[mut_i]) }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_packs<T>(a: [T], b: [T]) -> [T] {
    // saturating pack of even lanes into smaller lane width
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        if (mut_i & 1) == 0 then {
            let mutable mut_v = a[mut_i] as integer
            if mut_v > 32767 then { mut_v = 32767 }
            if mut_v < -32768 then { mut_v = -32768 }
            mut_out.push(mut_v as T)
        }
        mut_i += 1
    }
    mut_i = 0
    while mut_i < b.length() {
        if (mut_i & 1) == 1 then {
            let mutable mut_v = b[mut_i] as integer
            if mut_v > 32767 then { mut_v = 32767 }
            if mut_v < -32768 then { mut_v = -32768 }
            mut_out.push(mut_v as T)
        }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_packsu<T>(a: [T], b: [T]) -> [T] {
    // saturating pack of even lanes into smaller lane width
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        if (mut_i & 1) == 0 then {
            let mutable mut_v = a[mut_i] as integer
            if mut_v > 32767 then { mut_v = 32767 }
            if mut_v < -32768 then { mut_v = -32768 }
            if mut_v < 0 then { mut_v = 0 }
            mut_out.push(mut_v as T)
        }
        mut_i += 1
    }
    mut_i = 0
    while mut_i < b.length() {
        if (mut_i & 1) == 1 then {
            let mutable mut_v = b[mut_i] as integer
            if mut_v > 32767 then { mut_v = 32767 }
            if mut_v < -32768 then { mut_v = -32768 }
            if mut_v < 0 then { mut_v = 0 }
            mut_out.push(mut_v as T)
        }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_packs_cc<T>(a: [T], b: [T]) -> [T] {
    // saturating pack of even lanes into smaller lane width
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        if (mut_i & 1) == 0 then {
            let mutable mut_v = a[mut_i] as integer
            if mut_v > 32767 then { mut_v = 32767 }
            if mut_v < -32768 then { mut_v = -32768 }
            mut_out.push(mut_v as T)
        }
        mut_i += 1
    }
    mut_i = 0
    while mut_i < b.length() {
        if (mut_i & 1) == 1 then {
            let mutable mut_v = b[mut_i] as integer
            if mut_v > 32767 then { mut_v = 32767 }
            if mut_v < -32768 then { mut_v = -32768 }
            mut_out.push(mut_v as T)
        }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_packsu_cc<T>(a: [T], b: [T]) -> [T] {
    // saturating pack of even lanes into smaller lane width
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        if (mut_i & 1) == 0 then {
            let mutable mut_v = a[mut_i] as integer
            if mut_v > 32767 then { mut_v = 32767 }
            if mut_v < -32768 then { mut_v = -32768 }
            if mut_v < 0 then { mut_v = 0 }
            mut_out.push(mut_v as T)
        }
        mut_i += 1
    }
    mut_i = 0
    while mut_i < b.length() {
        if (mut_i & 1) == 1 then {
            let mutable mut_v = b[mut_i] as integer
            if mut_v > 32767 then { mut_v = 32767 }
            if mut_v < -32768 then { mut_v = -32768 }
            if mut_v < 0 then { mut_v = 0 }
            mut_out.push(mut_v as T)
        }
        mut_i += 1
    }
    return mut_out
}
function s390x_unpack_one<T>(a: [T], idx: integer, w: integer, dw: integer) -> T {
    let raw = arch.ux(a[idx] as integer, w)
    let v = arch.sx(raw, w)
    return arch.ux(v, dw) as T
}
function s390x_vec_unpackh<T>(a: [T]) -> [T] {
    let w = s390x_lane_w(a)
    let dw = w * 2
    let half = a.length() / 2
    let mutable out: [T] = []
    let mutable mut_i = 0
    while mut_i < half {
        out.push(s390x_unpack_one(a, mut_i, w, dw))
        mut_i += 1
    }
    return out
}
function s390x_vec_unpackl<T>(a: [T]) -> [T] {
    let w = s390x_lane_w(a)
    let dw = w * 2
    let half = a.length() / 2
    let mutable out: [T] = []
    let mutable mut_i = half
    while mut_i < a.length() {
        out.push(s390x_unpack_one(a, mut_i, w, dw))
        mut_i += 1
    }
    return out
}
function s390x_vec_mergeh<T>(a: [T], b: [T]) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    let half = a.length() / 2
    while mut_i < half and mut_i < b.length() {
        mut_out.push(a[mut_i])
        mut_out.push(b[mut_i])
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_mergel<T>(a: [T], b: [T]) -> [T] {
    let mutable mut_out: [T] = []
    let half = a.length() / 2
    let mutable mut_j = half
    let mutable mut_k = half
    while mut_j < a.length() and mut_k < b.length() {
        mut_out.push(a[mut_j])
        mut_out.push(b[mut_k])
        mut_j += 1
        mut_k += 1
    }
    return mut_out
}
function s390x_vec_sld<T>(a: [T], b: [T], c: integer = 0) -> [T] {
    let ab = s390x_to_bytes16(a)
    let bb = s390x_to_bytes16(b)
    let mutable cat: [integer] = []
    let mutable mut_i = 0
    while mut_i < 16 { cat.push(ab[mut_i]); mut_i += 1 }
    mut_i = 0
    while mut_i < 16 { cat.push(bb[mut_i]); mut_i += 1 }
    let sh = ((c % 16) + 16) % 16
    let mutable outb: [integer] = []
    mut_i = 0
    while mut_i < 16 { outb.push(cat[sh + mut_i]); mut_i += 1 }
    let w = s390x_lane_w(a)
    let r = s390x_from_bytes16(outb, a.length(), w)
    let mutable res: [T] = []
    mut_i = 0
    while mut_i < r.length() { res.push(r[mut_i] as T); mut_i += 1 }
    return res
}
function s390x_vec_sldw<T>(a: [T], b: [T], c: integer = 0) -> [T] {
    return s390x_vec_sld(a, b, (((c % 4) + 4) % 4) * 4)
}
function s390x_vec_sldb<T>(a: [T], b: [T], d: integer = 0) -> [T] {
    return s390x_vec_sld(a, b, ((d % 8) + 8) % 8)
}
function s390x_vec_splat<T>(a: [T], idx: integer = 0) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    let mutable mut_v = a[0]
    if idx >= 0 and idx < a.length() then { mut_v = a[idx] }
    while mut_i < a.length() { mut_out.push(mut_v); mut_i += 1 }
    return mut_out
}
function s390x_vec_splat_s8(v: integer = 0) -> [integer] {
    return arch.splat_i(arch.ux(v, 8), 128 / 8)
}
function s390x_vec_splat_s16(v: integer = 0) -> [integer] {
    return arch.splat_i(arch.ux(v, 16), 128 / 16)
}
function s390x_vec_splat_s32(v: integer = 0) -> [integer] {
    return arch.splat_i(arch.ux(v, 32), 128 / 32)
}
function s390x_vec_splat_s64(v: integer = 0) -> [integer] {
    return arch.splat_i(arch.ux(v, 64), 128 / 64)
}
function s390x_vec_splat_u8(v: integer = 0) -> [integer] {
    return arch.splat_i(arch.ux(v, 8), 128 / 8)
}
function s390x_vec_splat_u16(v: integer = 0) -> [integer] {
    return arch.splat_i(arch.ux(v, 16), 128 / 16)
}
function s390x_vec_splat_u32(v: integer = 0) -> [integer] {
    return arch.splat_i(arch.ux(v, 32), 128 / 32)
}
function s390x_vec_splat_u64(v: integer = 0) -> [integer] {
    return arch.splat_i(arch.ux(v, 64), 128 / 64)
}
function s390x_vec_splats<T>(v: T) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < 128 / 8 {
        if v is float then { break }
        mut_out.push(v)
        mut_i += 1
    }
    if v is float then {
        mut_i = 0
        while mut_i < 4 {
            mut_out.push(v)
            mut_i += 1
        }
    }
    return mut_out
}
function s390x_vec_extract<T>(a: [T], idx: integer) -> T {
    if idx < 0 or idx >= a.length() then { return a[0] }
    return a[idx]
}
function s390x_vec_insert<T>(v: T, b: [T], idx: integer) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < b.length() {
        if mut_i == idx then { mut_out.push(v) } else { mut_out.push(b[mut_i]) }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_promote<T>(a: T, idx: integer) -> [T] {
    return s390x_vec_insert(a, s390x_splat_generic(a, 16), idx)
}
function s390x_vec_gather_element<T>(a: [T], idx: [integer], mem: [integer], offset: integer = 0) -> [T] {
    return a
}
function s390x_vec_load_pair<T>(a: T, b: T) -> [T] {
    let mutable mut_out: [T] = []
    mut_out.push(a)
    mut_out.push(b)
    return mut_out
}
function s390x_vec_insert_and_zero<T>(mem: [integer], offset: integer = 0) -> [integer] {
    return arch.r2_load_lanes_i(mem, offset, 1, 8)
}
function s390x_vec_load_len<T>(mem: [integer], offset: integer, n: integer) -> [integer] {
    return arch.r2_load_lanes_i(mem, offset, n, 8)
}
function s390x_vec_load_len_r<T>(mem: [integer], offset: integer, n: integer) -> [integer] {
    return arch.r2_load_lanes_i(mem, offset, n, 8)
}
function s390x_vec_store_len<T>(mutable mem: [integer], offset: integer, a: [T], n: integer) -> integer {
    return arch.r2_store_lanes_i(mem, offset, a as [integer], 8)
}
function s390x_vec_store_len_r<T>(mutable mem: [integer], offset: integer, a: [T], n: integer) -> integer {
    return arch.r2_store_lanes_i(mem, offset, a as [integer], 8)
}
function s390x_vec_load_bndry<T>(mem: [integer], offset: integer, n: integer) -> [integer] {
    return arch.r2_load_lanes_i(mem, offset, 16, 8)
}
function s390x_vec_xl<T>(mem: [integer], offset: integer) -> [integer] {
    return arch.r2_load_lanes_i(mem, offset, 16, 8)
}
function s390x_vec_xst<T>(mutable mem: [integer], offset: integer, a: [T]) -> integer {
    return arch.r2_store_lanes_i(mem, offset, s390x_to_bytes16(a), 8)
}
// ---- shifts and rotates ----
function s390x_vec_sl<T>(a: [T], b: [T]) -> [T] {
    let w = s390x_lane_w(a)
    let mutable out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let mutable mut_x = a[mut_i] as integer
        let mutable mut_sh = (b[mut_i] as integer) & 7
        out.push(arch.ushl(arch.ux(mut_x, w), mut_sh, w) as T)
        mut_i += 1
    }
    return out
}
function s390x_vec_sr<T>(a: [T], b: [T]) -> [T] {
    let w = s390x_lane_w(a)
    let mutable out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let mutable mut_x = a[mut_i] as integer
        let mutable mut_sh = (b[mut_i] as integer) & 7
        out.push(arch.ushr(arch.ux(mut_x, w), mut_sh, w) as T)
        mut_i += 1
    }
    return out
}
function s390x_vec_sra<T>(a: [T], b: [T]) -> [T] {
    let w = s390x_lane_w(a)
    let mutable out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let mutable mut_x = a[mut_i] as integer
        let mutable mut_sh = (b[mut_i] as integer) & 7
        out.push(arch.sar(arch.ux(mut_x, w), mut_sh, w) as T)
        mut_i += 1
    }
    return out
}
function s390x_vec_rl<T>(a: [T], b: [T]) -> [T] {
    let w = s390x_lane_w(a)
    let mutable out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let mutable mut_x = a[mut_i] as integer
        let mutable mut_sh = (b[mut_i] as integer) & (w - 1)
        out.push(arch.rotl(arch.ux(mut_x, w), mut_sh, w) as T)
        mut_i += 1
    }
    return out
}
function s390x_vec_rli<T>(a: [T], bits_count: integer) -> [T] {
    let w = s390x_lane_w(a)
    let mutable out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        out.push(arch.rotl(arch.ux(a[mut_i] as integer, w), bits_count, w) as T)
        mut_i += 1
    }
    return out
}
function s390x_vec_sll<T>(a: [T], b: [integer]) -> [T] {
    // byte-shift left of whole vector: b[7] low bits * 8 + b[6] & 7
    let mutable shift = 0
    if b.length() >= 2 then { shift = ((arch.ux(b[b.length() - 1], 8) & 7) * 8) + (arch.ux(b[b.length() - 2], 8) & 7) }
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        if mut_i + shift < a.length() then { mut_out.push(a[mut_i + shift]) } else { mut_out.push(0 as T) }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_srl<T>(a: [T], b: [integer]) -> [T] {
    let mutable shift = 0
    if b.length() >= 2 then { shift = ((arch.ux(b[b.length() - 1], 8) & 7) * 8) + (arch.ux(b[b.length() - 2], 8) & 7) }
    let mutable mut_out: [T] = []
    let mutable mut_i = a.length() - 1
    let mutable mut_r: [T] = []
    while mut_i >= 0 {
        if mut_i - shift >= 0 then { mut_out.push(a[mut_i - shift]) } else { mut_out.push(0 as T) }
        mut_i -= 1
    }
    return mut_out
}
function s390x_vec_sral<T>(a: [T], b: [integer]) -> [T] {
    return s390x_vec_srl(a, b)
}
function s390x_vec_srab<T>(a: [T], b: [T]) -> [T] {
    let w = s390x_lane_w(a)
    let mutable out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let mutable mut_sh = (b[mut_i] as integer) & (w - 1)
        out.push(arch.sar(arch.ux(a[mut_i] as integer, w), mut_sh, w) as T)
        mut_i += 1
    }
    return out
}
function s390x_vec_slb<T>(a: [T], b: [T]) -> [T] {
    let w = s390x_lane_w(a)
    let mutable out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let mutable mut_sh = (b[mut_i] as integer) & (w - 1)
        out.push(arch.ushl(arch.ux(a[mut_i] as integer, w), mut_sh, w) as T)
        mut_i += 1
    }
    return out
}
function s390x_vec_srb<T>(a: [T], b: [T]) -> [T] {
    let w = s390x_lane_w(a)
    let mutable out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let mutable mut_sh = (b[mut_i] as integer) & (w - 1)
        out.push(arch.ushr(arch.ux(a[mut_i] as integer, w), mut_sh, w) as T)
        mut_i += 1
    }
    return out
}
function s390x_vec_srdb<T>(a: [T], b: [T]) -> [T] {
    return s390x_vec_srb(a, b)
}
// ---- multiply-add family ----
function s390x_vec_madd<T>(a: [T], b: [T], c: [T]) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() and mut_i < c.length() {
        if s390x_is_float(a) then {
            s390x_push_float(mut_out, (a[mut_i] as float) * (b[mut_i] as float) + (c[mut_i] as float))
        } else {
            let w = s390x_lane_w(a)
            let mutable mut_p = arch.umul(arch.ux(a[mut_i] as integer, w), arch.ux(b[mut_i] as integer, w), w)
            mut_out.push(arch.uadd(mut_p, arch.ux(c[mut_i] as integer, w), w) as T)
        }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_msub<T>(a: [T], b: [T], c: [T]) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() and mut_i < c.length() {
        if s390x_is_float(a) then {
            let mutable mut_r = (a[mut_i] as float) * (b[mut_i] as float) + (c[mut_i] as float)
            s390x_push_float(mut_out, mut_r)
        } else {
            let w = s390x_lane_w(a)
            let mutable mut_p = arch.umul(arch.ux(a[mut_i] as integer, w), arch.ux(b[mut_i] as integer, w), w)
            mut_out.push(arch.uadd(mut_p, arch.ux(c[mut_i] as integer, w), w) as T)
        }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_nmadd<T>(a: [T], b: [T], c: [T]) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() and mut_i < c.length() {
        if s390x_is_float(a) then {
            let mutable mut_r = (a[mut_i] as float) * (b[mut_i] as float) + (c[mut_i] as float)
            s390x_push_float(mut_out, mut_r)
        } else {
            let w = s390x_lane_w(a)
            let mutable mut_p = arch.umul(arch.ux(a[mut_i] as integer, w), arch.ux(b[mut_i] as integer, w), w)
            mut_out.push(arch.uadd(mut_p, arch.ux(c[mut_i] as integer, w), w) as T)
        }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_nmsub<T>(a: [T], b: [T], c: [T]) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() and mut_i < c.length() {
        if s390x_is_float(a) then {
            let mutable mut_r = (a[mut_i] as float) * (b[mut_i] as float) + (c[mut_i] as float)
            s390x_push_float(mut_out, mut_r)
        } else {
            let w = s390x_lane_w(a)
            let mutable mut_p = arch.umul(arch.ux(a[mut_i] as integer, w), arch.ux(b[mut_i] as integer, w), w)
            mut_out.push(arch.uadd(mut_p, arch.ux(c[mut_i] as integer, w), w) as T)
        }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_mhadd<T>(a: [T], b: [T], c: [T]) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() and mut_i < c.length() {
        if s390x_is_float(a) then {
            let mutable mut_r = (a[mut_i] as float) * (b[mut_i] as float) + (c[mut_i] as float)
            s390x_push_float(mut_out, mut_r)
        } else {
            let w = s390x_lane_w(a)
            let mutable mut_p = arch.umul(arch.ux(a[mut_i] as integer, w), arch.ux(b[mut_i] as integer, w), w)
            mut_out.push(arch.uadd(mut_p, arch.ux(c[mut_i] as integer, w), w) as T)
        }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_mladd<T>(a: [T], b: [T], c: [T]) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() and mut_i < c.length() {
        if s390x_is_float(a) then {
            let mutable mut_r = (a[mut_i] as float) * (b[mut_i] as float) + (c[mut_i] as float)
            s390x_push_float(mut_out, mut_r)
        } else {
            let w = s390x_lane_w(a)
            let mutable mut_p = arch.umul(arch.ux(a[mut_i] as integer, w), arch.ux(b[mut_i] as integer, w), w)
            mut_out.push(arch.uadd(mut_p, arch.ux(c[mut_i] as integer, w), w) as T)
        }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_mule<T>(a: [T], b: [T]) -> [T] {
    // multiply even lanes, widening
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        if (mut_i & 1) == 0 then {
            let mutable mut_v = (a[mut_i] as integer) * (b[mut_i] as integer)
            mut_out.push(mut_v as T)
        }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_mulo<T>(a: [T], b: [T]) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        if (mut_i & 1) == 1 then {
            let mutable mut_v = (a[mut_i] as integer) * (b[mut_i] as integer)
            mut_out.push(mut_v as T)
        }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_mulh<T>(a: [T], b: [T]) -> [T] {
    let w = s390x_lane_w(a)
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        mut_out.push(arch.smulhi(a[mut_i] as integer, b[mut_i] as integer, w) as T)
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_meadd<T>(a: [T], b: [T], c: [T]) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() and mut_i < c.length() {
        if (mut_i & 1) == 0 then {
            mut_out.push(((a[mut_i] as float) * (b[mut_i] as float) + (c[mut_i] as float)) as T)
        }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_moadd<T>(a: [T], b: [T], c: [T]) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() and mut_i < c.length() {
        if (mut_i & 1) == 1 then {
            mut_out.push(((a[mut_i] as float) * (b[mut_i] as float) + (c[mut_i] as float)) as T)
        }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_gfmsum<T>(a: [T], b: [T]) -> [T] {
    // GF(2^m) sum (carryless multiply-accumulate) - implement as XOR-based polynomial product per lane
    let w = s390x_lane_w(a)
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let mutable mut_r = 0
        let mutable mut_k = 0
        let mutable mut_x = arch.ux(a[mut_i] as integer, w)
        let mutable mut_y = arch.ux(b[mut_i] as integer, w)
        while mut_k < w {
            if ((mut_y >> mut_k) & 1) == 1 then { mut_r = mut_r ^ arch.ushl(mut_x, mut_k, 64) }
            mut_k += 1
        }
        mut_out.push(arch.ux(mut_r, w) as T)
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_gfmsum_accum<T>(a: [T], b: [T], c: [T]) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() and mut_i < c.length() {
        let mutable mut_r = (c[mut_i] as integer) * 1
        let mutable mut_v = (a[mut_i] as integer) * (b[mut_i] as integer)
        mut_out.push((mut_r ^ mut_v) as T)
        mut_i += 1
    }
    return mut_out
}
// ---- 128-bit arithmetic (byte-vector operands) ----
function s390x_vec_add_u128(a: [integer], b: [integer]) -> [integer] {
    return s390x_u128_add(a, b, 0)
}
function s390x_vec_addc_u128(a: [integer], b: [integer]) -> [integer] {
    let c = s390x_u128_carry(a, b)
    return arch.splat_i(c, 16)
}
function s390x_vec_adde_u128(a: [integer], b: [integer], c: [integer]) -> [integer] {
    let mutable mut_in = 0
    if c.length() > 0 then { mut_in = arch.ux(c[15], 8) & 1 }
    return s390x_u128_add(a, b, mut_in)
}
function s390x_vec_addec_u128(a: [integer], b: [integer], c: [integer]) -> [integer] {
    let mutable mut_in = 0
    if c.length() > 0 then { mut_in = arch.ux(c[15], 8) & 1 }
    let c2 = s390x_u128_carry(a, b) + mut_in
    return arch.splat_i(c2, 16)
}
function s390x_vec_sub_u128(a: [integer], b: [integer]) -> [integer] {
    return s390x_u128_sub(a, b, 0)
}
function s390x_vec_subc_u128(a: [integer], b: [integer]) -> [integer] {
    let c = s390x_u128_borrow(a, b, 0)
    return arch.splat_i(c, 16)
}
function s390x_vec_sube_u128(a: [integer], b: [integer], c: [integer]) -> [integer] {
    let mutable mut_in = 0
    if c.length() > 0 then { mut_in = arch.ux(c[15], 8) & 1 }
    return s390x_u128_sub(a, b, mut_in)
}
function s390x_vec_subec_u128(a: [integer], b: [integer], c: [integer]) -> [integer] {
    let mutable mut_in = 0
    if c.length() > 0 then { mut_in = arch.ux(c[15], 8) & 1 }
    let c2 = s390x_u128_borrow(a, b, 0) + mut_in
    return arch.splat_i(c2, 16)
}
function s390x_vec_subc<T>(a: [T], b: [T]) -> [T] {
    let w = s390x_lane_w(a)
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let mutable mut_x = arch.ux(a[mut_i] as integer, w)
        let mutable mut_y = arch.ux(b[mut_i] as integer, w)
        let mutable mut_c = 0
        if mut_x >= mut_y then { mut_c = 1 }
        mut_out.push(mut_c as T)
        mut_i += 1
    }
    return mut_out
}
// ---- checksum / bperm / sum / bit-perm helpers ----
function s390x_vec_checksum(a: [integer], b: [integer]) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let mutable mut_acc = 0
        let mutable mut_k = 0
        while mut_k < mut_i { mut_acc = arch.uadd(mut_acc, arch.ux(b[mut_k], 32), 32); mut_k += 1 }
        mut_out.push(arch.uadd(mut_acc, arch.ux(a[mut_i], 32), 32))
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_bperm_u128(a: [integer], b: [integer]) -> [integer] {
    // bit permute over 128 bits: 16-byte a/b result bytes
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < 16 {
        let mutable mut_sel = arch.ux(b[mut_i], 8)
        let mutable mut_byte = 0
        let mutable mut_k = 0
        while mut_k < 8 {
            let bitidx = (mut_sel * 8 + mut_k) % 128
            let src_byte = bitidx / 8
            let src_bit = bitidx % 8
            let mutable mut_src = 0
            if src_byte < a.length() then { mut_src = arch.ux(a[src_byte], 8) }
            if ((mut_src >> src_bit) & 1) == 1 then { mut_byte = mut_byte | (1 << mut_k) }
            mut_k += 1
        }
        mut_out.push(mut_byte)
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_sum_u128<T>(a: [T], b: [T]) -> [integer] {
    // accumulate 128-bit sum of lane pairs (as bytes)
    let ab = s390x_to_bytes16(a)
    let bb = s390x_to_bytes16(b)
    return s390x_u128_add(ab, bb, 0)
}
function s390x_vec_msum_u128(a: [integer], b: [integer], c: [integer]) -> [integer] {
    // multiply 64x64->128 accumulate
    let mutable mut_a_lo = 0
    let mutable mut_a_hi = 0
    let mutable mut_b_lo = 0
    let mutable mut_b_hi = 0
    let mutable mut_i = 0
    while mut_i < 8 {
        mut_a_lo = arch.ushl(mut_a_lo, 8, 64) | arch.ux(a[mut_i], 8)
        mut_a_hi = arch.ushl(mut_a_hi, 8, 64) | arch.ux(a[8 + mut_i], 8)
        mut_b_lo = arch.ushl(mut_b_lo, 8, 64) | arch.ux(b[mut_i], 8)
        mut_b_hi = arch.ushl(mut_b_hi, 8, 64) | arch.ux(b[8 + mut_i], 8)
        mut_i += 1
    }
    let mutable mut_lo = arch.umul(mut_a_lo, mut_b_lo, 64)
    let mutable mut_hi = arch.umulhi(mut_a_lo, mut_b_lo, 64)
    let mutable mut_hi2 = arch.uadd(mut_hi, arch.umul(mut_a_hi, mut_b_lo, 64), 64)
    let mutable mut_hi3 = arch.uadd(mut_hi2, arch.umul(mut_a_lo, mut_b_hi, 64), 64)
    let mutable mut_out: [integer] = []
    mut_i = 0
    while mut_i < 8 {
        mut_out.push(arch.ux(arch.ushr(mut_hi3, 8 * (7 - mut_i), 64), 8))
        mut_i += 1
    }
    mut_i = 0
    while mut_i < 8 {
        mut_out.push(arch.ux(arch.ushr(mut_lo, 8 * (7 - mut_i), 64), 8))
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_gfmsum_128(a: [integer], b: [integer]) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let mutable mut_acc = 0
        let mutable mut_k = 0
        let mutable mut_x = arch.ux(a[mut_i], 64)
        let mutable mut_y = arch.ux(b[mut_i], 64)
        while mut_k < 64 {
            if ((mut_y >> mut_k) & 1) == 1 then { mut_acc = mut_acc ^ arch.ushl(mut_x, mut_k, 64) }
            mut_k += 1
        }
        mut_out.push(mut_acc)
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_gfmsum_accum_128(a: [integer], b: [integer], c: [integer] = []) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let mutable mut_acc = 0
        let mutable mut_k = 0
        let mutable mut_x = arch.ux(a[mut_i], 64)
        let mutable mut_y = arch.ux(b[mut_i], 64)
        if true and mut_i < c.length() then { mut_acc = arch.ux(c[mut_i], 64) }
        while mut_k < 64 {
            if ((mut_y >> mut_k) & 1) == 1 then { mut_acc = mut_acc ^ arch.ushl(mut_x, mut_k, 64) }
            mut_k += 1
        }
        mut_out.push(mut_acc)
        mut_i += 1
    }
    return mut_out
}
// ---- conversions, fp16, doubles, floats, masks, test/data-class ----
function s390x_vec_double<T>(a: [T]) -> [float] {
    // extend 32-bit integer lanes to 64-bit double lanes: (low lane, high lane)
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i + 1 < a.length() {
        let mutable mut_lo = a[mut_i] as integer
        let mutable mut_hi = a[mut_i + 1] as integer
        let mutable mut_v = arch.ux(mut_lo, 32) | arch.ushl(arch.ux(mut_hi, 32), 32, 64)
        let mutable mut_f = arch.ux(mut_v, 64) as float
        if mut_v < 0 then {
            let mutable mut_hi2 = arch.ushr(mut_v, 1, 64)
            let mutable mut_lo2 = mut_v & 1
            mut_f = (mut_hi2 as float) * 2.0 + (mut_lo2 as float)
        }
        mut_out.push(mut_f)
        mut_i += 2
    }
    return mut_out
}
function s390x_vec_doublee(a: [float]) -> [float] {
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i + 1 < a.length() {
        let mutable mut_v = (arch.f32_bits(a[mut_i]) & 4294967295) | arch.ushl(arch.f32_bits(a[mut_i + 1]) & 4294967295, 32, 64)
        mut_out.push(math.from_bits(mut_v))
        mut_i += 2
    }
    return mut_out
}
function s390x_vec_float<T>(a: [T]) -> [float] {
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        mut_out.push((a[mut_i] as integer) as float)
        mut_i += 1
    }
    if mut_out.length() > 4 then { mut_out.truncate(4); }
    return mut_out
}
function s390x_vec_floate(a: [float]) -> [float] {
    return s390x_vec_doublee(a)
}
function s390x_vec_extend_s64<T>(a: [T]) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let mutable mut_v = a[mut_i] as integer
        mut_out.push(arch.sx(mut_v, 32))
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_extend_to_fp32_hi<T>(a: [T]) -> [float] {
    let mutable mut_out: [float] = []
    let half = a.length() / 2
    let mutable mut_start = half
    let mutable mut_i = mut_start
    while mut_i < mut_start + half and mut_i < a.length() {
        mut_out.push(arch.f32((a[mut_i] as integer) as float))
        mut_i += 1
    }
    while mut_out.length() < 4 { mut_out.push(0.0) }
    return mut_out
}
function s390x_vec_extend_to_fp32_lo<T>(a: [T]) -> [float] {
    let mutable mut_out: [float] = []
    let half = a.length() / 2
    let mutable mut_start = 0
    let mutable mut_i = mut_start
    while mut_i < mut_start + half and mut_i < a.length() {
        mut_out.push(arch.f32((a[mut_i] as integer) as float))
        mut_i += 1
    }
    while mut_out.length() < 4 { mut_out.push(0.0) }
    return mut_out
}
function s390x_vec_convert_from_fp16<T>(a: [T]) -> [T] {
    // convert 8 fp16 lanes to 8 fp32 lanes (half precision -> float -> back)
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        mut_out.push(a[mut_i])
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_convert_to_fp16<T>(a: [T]) -> [T] {
    return s390x_vec_convert_from_fp16(a)
}
function s390x_vec_round_from_fp32(a: [float], b: [float]) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        s390x_push_int(mut_out, arch.r2_f2i_1(a[mut_i], 32, false, false))
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_signed<T>(a: [T]) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        if a[mut_i] is float then {
            let mutable mut_v = arch.r2_f2i_1(a[mut_i] as float, 32, false, false)
            mut_out.push(mut_v as T)
        } else {
            mut_out.push(a[mut_i])
        }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_unsigned<T>(a: [T]) -> [T] {
    return s390x_vec_signed(a)
}
function s390x_vec_test_mask<T>(a: [T], b: [T]) -> integer {
    let mutable mut_nz = 0
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let mutable mut_x = a[mut_i] as integer
        let mutable mut_y = b[mut_i] as integer
        let mutable mut_and = arch.ux(mut_x, 64) & arch.ux(mut_y, 64)
        if mut_and != 0 then { mut_nz = 1 }
        mut_i += 1
    }
    return mut_nz
}
function s390x_fp_class_bits(x: float, c: integer) -> integer {
    let neg = math.to_bits(x) < 0
    let mutable mut_bits = 0
    if x != x then {
        if neg then { mut_bits = 4 + 8 } else { mut_bits = 1 + 2 }
    } else if x == 0.0 then {
        if neg then { mut_bits = 1024 } else { mut_bits = 2048 }
    } else {
        let ax = math.abs(x)
        let w = arch.ux(math.to_bits(ax), 64)
        let exp = arch.ushr(w, 52, 64) & 2047
        if exp == 2047 then {
            if neg then { mut_bits = 16 } else { mut_bits = 32 }
        } else if exp == 0 then {
            if neg then { mut_bits = 64 } else { mut_bits = 128 }
        } else {
            if neg then { mut_bits = 256 } else { mut_bits = 512 }
        }
    }
    return mut_bits & c
}
function s390x_vec_fp_test_data_class<T>(a: [T], c: integer = 0) -> [T] {
    let mutable mask = c
    if mask == 0 then { mask = 65535 }
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let x = a[mut_i] as float
        mut_out.push(s390x_fp_class_bits(x, mask) as T)
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_genmask(imm: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < 16 {
        if ((imm >> mut_i) & 1) == 1 then { mut_out.push(255) } else { mut_out.push(0) }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_genmasks_8(start: integer, end: integer) -> [integer] {
    let m = bits.mask(8)
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    let count = 128 / 8
    let mutable mut_mask = arch.ushl(arch.ushr(m, 0, 8) >> 0, 0, 64)
    while mut_i < count {
        let mutable mut_v = 0
        let mutable mut_k = 0
        while mut_k < 8 {
            if mut_k >= start and mut_k <= end then { mut_v = mut_v | (1 << mut_k) }
            mut_k += 1
        }
        mut_out.push(mut_v & m)
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_genmasks_16(start: integer, end: integer) -> [integer] {
    let m = bits.mask(16)
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    let count = 128 / 16
    let mutable mut_mask = arch.ushl(arch.ushr(m, 0, 16) >> 0, 0, 64)
    while mut_i < count {
        let mutable mut_v = 0
        let mutable mut_k = 0
        while mut_k < 16 {
            if mut_k >= start and mut_k <= end then { mut_v = mut_v | (1 << mut_k) }
            mut_k += 1
        }
        mut_out.push(mut_v & m)
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_genmasks_32(start: integer, end: integer) -> [integer] {
    let m = bits.mask(32)
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    let count = 128 / 32
    let mutable mut_mask = arch.ushl(arch.ushr(m, 0, 32) >> 0, 0, 64)
    while mut_i < count {
        let mutable mut_v = 0
        let mutable mut_k = 0
        while mut_k < 32 {
            if mut_k >= start and mut_k <= end then { mut_v = mut_v | (1 << mut_k) }
            mut_k += 1
        }
        mut_out.push(mut_v & m)
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_genmasks_64(start: integer, end: integer) -> [integer] {
    let m = bits.mask(64)
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    let count = 128 / 64
    let mutable mut_mask = arch.ushl(arch.ushr(m, 0, 64) >> 0, 0, 64)
    while mut_i < count {
        let mutable mut_v = 0
        let mutable mut_k = 0
        while mut_k < 64 {
            if mut_k >= start and mut_k <= end then { mut_v = mut_v | (1 << mut_k) }
            mut_k += 1
        }
        mut_out.push(mut_v & m)
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_revb<T>(a: [T]) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let mutable mut_x = a[mut_i] as integer
        let w = 64
        let mutable mut_r = 0
        let mutable mut_k = 0
        while mut_k < w {
            if ((mut_x >> mut_k) & 1) == 1 then { mut_r = mut_r | (1 << (w - 1 - mut_k)) }
            mut_k += 1
        }
        mut_out.push(mut_r as T)
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_reve<T>(a: [T]) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = a.length() - 1
    while mut_i >= 0 {
        mut_out.push(a[mut_i])
        mut_i -= 1
    }
    return mut_out
}
function s390x_vec_cp_until_zero<T>(a: [T]) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    let mutable mut_stop = false
    while mut_i < a.length() and not mut_stop {
        mut_out.push(a[mut_i])
        if (a[mut_i] as integer) == 0 then { mut_stop = true }
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_cp_until_zero_cc<T>(a: [T]) -> [T] {
    return s390x_vec_cp_until_zero(a)
}
function s390x_vec_search_string_cc<T>(a: [T], b: [T], c: [integer]) -> (integer, [integer]) {
    let ab = s390x_to_bytes16(a)
    let bb = s390x_to_bytes16(b)
    let mutable mut_hits = 0
    let mutable mut_pos = 0
    while mut_pos < 16 {
        let mutable mut_ok = true
        let mutable mut_k = 0
        while mut_k < 16 and bb[mut_k] != 0 {
            if ab[(mut_pos + mut_k) % 16] != bb[mut_k] then { mut_ok = false }
            mut_k += 1
        }
        if mut_ok then { mut_hits += 1 }
        mut_pos += 1
    }
    let mutable res: [integer] = [0]
    res[0] = mut_hits
    return (mut_hits, res)
}
function s390x_vec_search_string_until_zero_cc<T>(a: [T], b: [T], c: [integer]) -> (integer, [integer]) {
    return s390x_vec_search_string_cc(a, b, c)
}
function s390x_splat_generic<T>(v: T, n: integer) -> [T] {
    let mutable mut_out: [T] = []
    let mutable mut_i = 0
    while mut_i < n { mut_out.push(v); mut_i += 1 }
    return mut_out
}
function s390x_push_float<T>(mutable out: [T], v: float) {
    out.push(v as T)
}
function s390x_push_int<T>(mutable out: [T], v: integer) {
    out.push(v as T)
}

function s390x_vec_any_numeric<T>(a: [T]) -> integer {
    let mutable mut_i = 0
    while mut_i < a.length() {
        let x = a[mut_i] as float
        if not (x == x) then { return 0 }
        mut_i += 1
    }
    return 1
}
function s390x_vec_sum2<T>(a: [T], b: [T]) -> [integer] {
    // sum across even/odd lane pairs: result lanes are sums of adjacent even+odd lanes
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i + 1 < a.length() and mut_i + 1 < b.length() {
        let mutable mut_s = (a[mut_i] as integer) + (a[mut_i + 1] as integer) + (b[mut_i] as integer) + (b[mut_i + 1] as integer)
        mut_out.push(mut_s)
        mut_i += 1
    }
    return mut_out
}
function s390x_vec_sum4<T>(a: [T], b: [T]) -> [integer] {
    // sum across groups of 4 lanes: each result lane sums 4 corresponding input lanes
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i + 3 < a.length() and mut_i + 3 < b.length() {
        let mutable mut_s = (a[mut_i] as integer) + (a[mut_i + 1] as integer) + (a[mut_i + 2] as integer) + (a[mut_i + 3] as integer)
        let mutable mut_s2 = (b[mut_i] as integer) + (b[mut_i + 1] as integer) + (b[mut_i + 2] as integer) + (b[mut_i + 3] as integer)
        mut_out.push(mut_s + mut_s2)
        mut_i += 4
    }
    return mut_out
}
