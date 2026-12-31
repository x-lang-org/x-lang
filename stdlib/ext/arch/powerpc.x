// X standard library: Rust core::arch::powerpc capability layer (module powerpc)
//
// Representation: Altivec/VSX 128-bit vectors are X lists of lanes. Integer
// lanes are unsigned bit patterns for 8/16/32-bit elements and two's-complement
// 64-bit integers for 64-bit elements; float lanes are X floats (f32 results
// rounded via arch.f32). The vector element width is inferred from the
// operation suffix (_s8/_u8/_s16/_u16/_s32/_u32/_f32/_s64/_u64/_f64) or, for
// untyped operations such as vec_add/vec_perm/vec_sel, from the runtime lane
// count of the list (4/8/16 lanes of 32/16/8 bits).
// Calls mirror the generic Altivec signatures: the lane width parameter is
// passed explicitly as an integer (8/16/32/64) or omitted (defaults to 32 for
// untyped 4-lane vectors; lane count of the input determines the width when
// omitted). Immediates (const generics) are trailing integer parameters.

module powerpc

import arch
import bits
import math
import errors

alias PpcVectorBoolChar = [integer]
alias PpcVectorBoolShort = [integer]
alias PpcVectorBoolInt = [integer]
alias PpcVectorBoolLong = [integer]
alias PpcVectorSignedChar = [integer]
alias PpcVectorUnsignedChar = [integer]
alias PpcVectorSignedShort = [integer]
alias PpcVectorUnsignedShort = [integer]
alias PpcVectorSignedInt = [integer]
alias PpcVectorUnsignedInt = [integer]
alias PpcVectorSignedLong = [integer]
alias PpcVectorUnsignedLong = [integer]
alias PpcVectorFloat = [float]
alias PpcVectorDouble = [float]
alias POWERPCVecI = [integer]
alias POWERPCVecF = [float]

// ---- lane helpers -------------------------------------------------------
function powerpc_is_float<T>(a: [T]) -> boolean {
    if a.length() == 0 then { return false }
    return a[0] is float
}
function powerpc_conv_f<T>(a: [T]) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] as float)
        i += 1
    }
    return out
}
function powerpc_f2(a: [float], b: [float], op: integer, single: boolean) -> [float] {
    // op: 0 add, 1 sub, 2 mul, 3 div, 4 min, 5 max
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let x = a[i]
        let y = b[i]
        let mutable mut_r = x + y
        if op == 1 then { mut_r = x - y }
        else if op == 2 then { mut_r = x * y }
        else if op == 3 then { mut_r = x / y }
        else if op == 4 then { if x < y then { mut_r = x } else { mut_r = y } }
        else if op == 5 then { if x > y then { mut_r = x } else { mut_r = y } }
        if single then { mut_r = arch.f32(mut_r) }
        out.push(mut_r)
        i += 1
    }
    return out
}
function powerpc_fun(a: [float], op: integer, single: boolean) -> [float] {
    // op: 0 abs, 1 neg, 2 ceil, 3 floor, 4 round, 5 sqrt
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        let x = a[i]
        let mutable mut_r = x
        if op == 0 then { mut_r = math.abs(x) }
        else if op == 1 then { mut_r = -x }
        else if op == 2 then { mut_r = math.ceil(x) }
        else if op == 3 then { mut_r = math.floor(x) }
        else if op == 4 then { mut_r = math.round(x) }
        else if op == 5 then { mut_r = math.sqrt(x) }
        if single then { mut_r = arch.f32(mut_r) }
        out.push(mut_r)
        i += 1
    }
    return out
}
function powerpc_cast_i<T>(a: [T]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i] as integer)
        i += 1
    }
    return out
}
function powerpc_cast_t<T>(r: [integer]) -> [T] {
    let mutable out: [T] = []
    let mutable i = 0
    while i < r.length() {
        out.push(r[i] as T)
        i += 1
    }
    return out
}
function powerpc_gbin<T>(a: [T], b: [T], w: integer, iop: integer, fop: integer) -> [T] {
    if powerpc_is_float(a) then {
        let fa = powerpc_conv_f(a)
        let fb = powerpc_conv_f(b)
        let mutable out: [T] = []
        let mutable i = 0
        while i < fa.length() and i < fb.length() {
            let x = fa[i]
            let y = fb[i]
            let mutable mut_r = x + y
            if fop == 1 then { mut_r = x - y }
            else if fop == 2 then { mut_r = x * y }
            else if fop == 4 then { if x < y then { mut_r = x } else { mut_r = y } }
            else if fop == 5 then { if x > y then { mut_r = x } else { mut_r = y } }
            mut_r = arch.f32(mut_r)
            out.push(mut_r as T)
            i += 1
        }
        return out
    }
    return powerpc_cast_t(powerpc_i2(powerpc_cast_i(a), powerpc_cast_i(b), w, iop))
}
function powerpc_gun<T>(a: [T], w: integer, iop: integer, fop: integer) -> [T] {
    if powerpc_is_float(a) then {
        let fa = powerpc_conv_f(a)
        let mutable out: [T] = []
        let mutable i = 0
        while i < fa.length() {
            let x = fa[i]
            let mutable mut_r = x
            if fop == 0 then { mut_r = math.abs(x) }
            else if fop == 1 then { mut_r = -x }
            else if fop == 2 then { mut_r = math.ceil(x) }
            else if fop == 3 then { mut_r = math.floor(x) }
            else if fop == 4 then { mut_r = math.round(x) }
            else if fop == 5 then { mut_r = math.sqrt(x) }
            mut_r = arch.f32(mut_r)
            out.push(mut_r as T)
            i += 1
        }
        return out
    }
    let ai = powerpc_cast_i(a)
    return powerpc_cast_t(powerpc_i2(ai, ai, w, iop))
}
function powerpc_lane_w(a: [integer]) -> integer {
    let n = a.length()
    if n == 0 then { return 32 }
    if n == 4 then { return 32 }
    if n == 2 then { return 64 }
    if n == 8 then { return 16 }
    if n == 16 then { return 8 }
    return 32
}


// ---- generic vector helpers ---------------------------------------------
function powerpc_w(f: boolean, lanes: integer) -> integer {
    if f then { return 32 }
    if lanes == 2 then { return 64 }
    if lanes == 8 then { return 16 }
    if lanes == 16 then { return 8 }
    return 32
}
function powerpc_i2(a: [integer], b: [integer], w: integer, op: integer) -> [integer] {
    // op: 0 add, 1 sub, 2 mul, 3 and, 4 or, 5 xor, 6 andc, 7 orc, 8 nand, 9 nor, 10 min_s, 11 max_s,
    // 12 min_u, 13 max_u, 14 adds_s, 15 adds_u, 16 subs_s, 17 subs_u, 18 avg, 19 cmpeq, 20 cmpgt_s, 21 cmpgt_u
    // 22 abs, 23 abss, 24 neg, 25 cntlz, 26 rl, 27 sl, 28 sr, 29 sra, 30 cmpb
    let m = bits.mask(w)
    let mutable out: [integer] = []
    let mutable mut_len = a.length()
    if op == 22 or op == 23 or op == 24 or op == 25 or op == 30 then { mut_len = a.length() }
    let mutable i = 0
    while i < mut_len {
        if op == 22 or op == 23 or op == 24 or op == 25 or op == 30 then {
            let mutable mut_x = arch.ux(a[i], w)
            if op == 22 then {
                out.push(arch.ku_abs_s_i([a[i]], w)[0])
            } else if op == 23 then {
                let x = arch.sx(a[i], w)
                let mutable mut_v = x
                if mut_v < 0 then { mut_v = -mut_v }
                mut_v = arch.sat_s(mut_v, w)
                out.push(mut_v & m)
            } else if op == 24 then {
                out.push(arch.ku_neg_i([a[i]], w)[0])
            } else if op == 25 then {
                out.push(arch_eu_popcnt(mut_x, w))
            } else {
                // cmpb: compare bytes to zero -> per-byte all-ones if >0, 0 if ==0, 0x80 if <0 (simplified: 0xff when byte != 0)
                let mutable mut_v = 0
                let mutable mut_k = 0
                while mut_k < 4 {
                    let byte = arch.ux(arch.ushr(a[i], 8 * mut_k, 64), 8)
                    let mutable mut_sel = 0
                    if byte != 0 then { mut_sel = 255 }
                    mut_v = mut_v | arch.ushl(mut_sel, 8 * mut_k, 64)
                    mut_k += 1
                }
                out.push(mut_v)
            }
        } else {
            let mutable mut_x = arch.ux(a[i], w)
            let mutable mut_y = arch.ux(b[i], w)
            let mutable mut_xs = arch.sx(a[i], w)
            let mutable mut_ys = arch.sx(b[i], w)
            let mutable mut_r = 0
            if op == 0 then { mut_r = arch.uadd(mut_x, mut_y, w) }
            else if op == 1 then { mut_r = arch.usub(mut_x, mut_y, w) }
            else if op == 2 then { mut_r = arch.umul(mut_x, mut_y, w) }
            else if op == 3 then { mut_r = mut_x & mut_y }
            else if op == 4 then { mut_r = mut_x | mut_y }
            else if op == 5 then { mut_r = mut_x ^ mut_y }
            else if op == 6 then { mut_r = mut_x & (mut_y ^ m) }
            else if op == 7 then { mut_r = mut_x | (mut_y ^ m) }
            else if op == 8 then { mut_r = (mut_x & mut_y) ^ m }
            else if op == 9 then { mut_r = (mut_x | mut_y) ^ m }
            else if op == 10 then { mut_r = arch.e_min_s(a[i], b[i], w) }
            else if op == 11 then { mut_r = arch.e_max_s(a[i], b[i], w) }
            else if op == 12 then { mut_r = arch.e_min_u(a[i], b[i], w) }
            else if op == 13 then { mut_r = arch.e_max_u(a[i], b[i], w) }
            else if op == 14 then { mut_r = arch.e_adds_s(a[i], b[i], w) }
            else if op == 15 then { mut_r = arch.e_adds_u(a[i], b[i], w) }
            else if op == 16 then { mut_r = arch.e_subs_s(a[i], b[i], w) }
            else if op == 17 then { mut_r = arch.e_subs_u(a[i], b[i], w) }
            else if op == 18 then { mut_r = arch.e_avg_u(a[i], b[i], w) }
            else if op == 19 then { mut_r = arch.e_cmpeq(a[i], b[i], w) }
            else if op == 20 then { mut_r = arch.e_cmpgt_s(a[i], b[i], w) }
            else if op == 21 then { mut_r = arch.e_cmpgt_u(a[i], b[i], w) }
            else if op == 26 then { mut_r = arch.rotl(mut_x, arch.ux(mut_y, 8), w) }
            else if op == 27 then { mut_r = arch.ushl(mut_x, arch.ux(mut_y, 8), w) }
            else if op == 28 then { mut_r = arch.ushr(mut_x, arch.ux(mut_y, 8), w) }
            else if op == 29 then { mut_r = arch.sar(mut_xs, arch.ux(mut_y, 8), w) }
            out.push(mut_r & m)
        }
        i += 1
    }
    return out
}


// ---- genuine semantic helpers (128-bit vector lanes as X lists) -----------
function powerpc_lanes(a: [integer]) -> integer { return a.length() }
function powerpc_width(a: [integer]) -> integer {
    let n = a.length()
    if n >= 16 then { return 8 }
    if n >= 8 then { return 16 }
    if n >= 4 then { return 32 }
    if n >= 2 then { return 64 }
    if n == 1 then { return 64 }
    return 32
}
function powerpc_bytes(a: [integer], w: integer) -> [integer] {
    let nb = w / 8
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        let mutable k = nb - 1
        while k >= 0 {
            out.push(arch.ux(arch.ushr(a[i], 8 * k, 64), 8))
            k -= 1
        }
        i += 1
    }
    while out.length() < 16 { out.push(0) }
    return out
}
function powerpc_from_bytes(b: [integer], n: integer, w: integer) -> [integer] {
    let nb = w / 8
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n {
        let mutable v = 0
        let mutable k = 0
        while k < nb {
            let idx = i * nb + k
            let mutable by = 0
            if idx < b.length() then { by = arch.ux(b[idx], 8) }
            v = arch.ushl(v, 8, 64) | by
            k += 1
        }
        out.push(v & bits.mask(w))
        i += 1
    }
    return out
}
function powerpc_cmp_lane(a: integer, b: integer, w: integer, mode: integer) -> boolean {
    let x = arch.sx(a, w)
    let y = arch.sx(b, w)
    if mode == 0 then { return x == y }
    if mode == 1 then { return x != y }
    if mode == 2 then { return x >= y }
    if mode == 3 then { return x > y }
    if mode == 4 then { return x <= y }
    return x < y
}
function powerpc_all_cmp(a: [integer], b: [integer], mode: integer) -> boolean {
    let w = powerpc_width(a)
    let mutable n = a.length()
    if b.length() < n then { n = b.length() }
    let mutable i = 0
    while i < n {
        if not powerpc_cmp_lane(a[i], b[i], w, mode) then { return false }
        i += 1
    }
    return true
}
function powerpc_any_cmp(a: [integer], b: [integer], mode: integer) -> boolean {
    let w = powerpc_width(a)
    let mutable n = a.length()
    if b.length() < n then { n = b.length() }
    let mutable i = 0
    while i < n {
        if powerpc_cmp_lane(a[i], b[i], w, mode) then { return true }
        i += 1
    }
    return false
}
function powerpc_mask_cmp(a: [integer], b: [integer], mode: integer, wo: integer = 0) -> [integer] {
    let mutable w = powerpc_width(a)
    if wo > 0 then { w = wo }
    let m = bits.mask(w)
    let mutable n = a.length()
    if b.length() < n then { n = b.length() }
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n {
        if powerpc_cmp_lane(a[i], b[i], w, mode) then { out.push(m) } else { out.push(0) }
        i += 1
    }
    return out
}
function powerpc_merge_half(a: [integer], b: [integer], high: boolean) -> [integer] {
    let n = a.length() / 2
    let mutable out: [integer] = []
    let mutable i = 0
    let start_a = 0
    let start_b = n
    while i < n {
        if high then { out.push(a[i]) } else { out.push(a[n + i]) }
        if high then { out.push(b[i]) } else { out.push(b[n + i]) }
        i += 1
    }
    return out
}
function powerpc_merge_eo(a: [integer], b: [integer], odd: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mutable n = a.length()
    if b.length() < n then { n = b.length() }
    let mutable par = 0
    if odd then { par = 1 }
    while par < n {
        out.push(a[par])
        if par + 1 < n then { out.push(b[par + 1]) } else if par < n then { out.push(b[par]) }
        par += 2
    }
    return out
}
function powerpc_pack(a: [integer], b: [integer], mode: integer) -> [integer] {
    // mode 0: truncating pack; 1: signed saturating; 2: unsigned saturating
    let w = powerpc_width(a)
    let dw = w / 2
    let dm = bits.mask(dw)
    let smax = (1 << (dw - 1)) - 1
    let smin = 0 - (1 << (dw - 1))
    let umax = (1 << dw) - 1
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() + b.length() {
        let mutable src = 0
        if i < a.length() then { src = a[i] } else { src = b[i - a.length()] }
        let mutable v = arch.sx(src, w)
        if mode == 1 then {
            if v > smax then { v = smax }
            if v < smin then { v = smin }
        } else if mode == 2 then {
            if v < 0 then { v = 0 }
            if v > umax then { v = umax }
        }
        out.push(v & dm)
        i += 1
    }
    return out
}
function powerpc_unpack(a: [integer], high: boolean, signed: boolean) -> [integer] {
    let w = powerpc_width(a)
    let dw = w * 2
    let half = a.length() / 2
    let mutable out: [integer] = []
    let mutable i = 0
    while i < half {
        let mutable idx = half + i
        if high then { idx = i }
        let raw = arch.ux(a[idx], w)
        let mutable v = raw
        if signed then { v = arch.sx(raw, w) }
        out.push(v & bits.mask(dw))
        i += 1
    }
    return out
}
function powerpc_sld_bytes(a: [integer], b: [integer], imm: integer, w: integer) -> [integer] {
    let ab = powerpc_bytes(a, w)
    let bb = powerpc_bytes(b, w)
    let mutable cat: [integer] = []
    let mutable i = 0
    while i < 16 { cat.push(ab[i]); i += 1 }
    i = 0
    while i < 16 { cat.push(bb[i]); i += 1 }
    let sh = ((imm % 16) + 16) % 16
    let mutable out: [integer] = []
    i = 0
    while i < 16 { out.push(cat[i + sh]); i += 1 }
    return powerpc_from_bytes(out, a.length(), w)
}
function powerpc_shift_bytes(a: [integer], b: [integer], shift: integer, left: boolean, arith: boolean) -> [integer] {
    let ab = powerpc_bytes(a, powerpc_width(a))
    let n = ab.length()
    let s = ((shift % n) + n) % n
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n {
        let mutable src = i - s
        if left then { src = i + s }
        let mutable v = 0
        if src >= 0 and src < n then { v = ab[src] }
        else if arith and not left and ab.length() > 0 and ((ab[0] >> 7) & 1) == 1 then { v = 255 }
        out.push(v)
        i += 1
    }
    return powerpc_from_bytes(out, a.length(), powerpc_width(a))
}
function powerpc_shift_var_byte(a: [integer], b: [integer], right: boolean) -> [integer] {
    let ab = powerpc_bytes(a, powerpc_width(a))
    let bb = powerpc_bytes(b, powerpc_width(a))
    let mutable out: [integer] = []
    let mutable i = 0
    while i < 16 {
        let sh = bb[i] & 7
        let mutable hi = 0
        if i + 1 < 16 then { hi = ab[i + 1] }
        let cur = ab[i]
        let mutable v = 0
        if right then {
            let pair = (0 << 8) | cur
            v = (pair >> (8 - sh)) & 255
        } else {
            let pair = (cur << 8) | hi
            v = (pair >> (8 - sh)) & 255
        }
        out.push(v)
        i += 1
    }
    return powerpc_from_bytes(out, a.length(), powerpc_width(a))
}

// ---- intrinsics ---------------------------------------------------------
function powerpc_trap() -> unit { errors.panic("trap") }
function powerpc_vec_abs<T>(a: [T], w: integer = 0) -> [T] {
    let mutable mw = w
    if powerpc_is_float(a) then { mw = 32 }
    else if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_gun(a, mw, 22, 0)
}
function powerpc_vec_abss(a: [integer], w: integer = 0) -> [integer] {
    let mutable mw = w
    if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_i2(a, a, mw, 23)
}
function powerpc_vec_add<T>(a: [T], b: [T], w: integer = 0) -> [T] {
    let mutable mw = w
    if powerpc_is_float(a) then { mw = 32 }
    else if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_gbin(a, b, mw, 0, 0)
}
function powerpc_vec_addc(a: [integer], b: [integer]) -> [integer] {
    let w = powerpc_width(a)
    let m = bits.mask(w)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let sum = arch.ux(a[i], w) + arch.ux(b[i], w)
        let mutable mut_c = 0
        if sum > m then { mut_c = 1 }
        out.push(mut_c & m)
        i += 1
    }
    return out
}
function powerpc_vec_adde(a: [integer], b: [integer], c: [integer]) -> [integer] {
    let w = powerpc_width(a)
    let m = bits.mask(w)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let mutable mut_carry = 0
        if i < c.length() and arch.ux(c[i], w) != 0 then { mut_carry = 1 }
        let r = arch.uadd(arch.uadd(arch.ux(a[i], w), arch.ux(b[i], w), w), mut_carry, w)
        out.push(r & m)
        i += 1
    }
    return out
}
function powerpc_vec_adds(a: [integer], b: [integer], w: integer = 0) -> [integer] {
    let mutable mw = w
    if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_i2(a, b, mw, 14)
}
function powerpc_vec_all_eq(a: [integer], b: [integer]) -> boolean { return powerpc_all_cmp(a, b, 0) }
function powerpc_vec_all_ge(a: [integer], b: [integer]) -> boolean { return powerpc_all_cmp(a, b, 2) }
function powerpc_vec_all_gt(a: [integer], b: [integer]) -> boolean { return powerpc_all_cmp(a, b, 3) }
function powerpc_vec_all_in(a: [integer], b: [integer]) -> boolean {
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let x = a[i] as float
        let y = b[i] as float
        if x != x or y != y then { return false }
        if math.abs(x) > math.abs(y) then { return false }
        i += 1
    }
    return true
}
function powerpc_vec_all_le(a: [integer], b: [integer]) -> boolean { return powerpc_all_cmp(a, b, 4) }
function powerpc_vec_all_lt(a: [integer], b: [integer]) -> boolean { return powerpc_all_cmp(a, b, 5) }
function powerpc_vec_all_nan(a: [integer], b: [integer] = []) -> boolean {
    let mutable i = 0
    while i < a.length() {
        let x = a[i] as float
        if x == x then { return false }
        i += 1
    }
    return a.length() > 0
}
function powerpc_vec_all_ne(a: [integer], b: [integer]) -> boolean { return powerpc_all_cmp(a, b, 1) }
function powerpc_vec_all_nge(a: [integer], b: [integer]) -> boolean { return powerpc_all_cmp(a, b, 5) }
function powerpc_vec_all_ngt(a: [integer], b: [integer]) -> boolean { return powerpc_all_cmp(a, b, 4) }
function powerpc_vec_all_nle(a: [integer], b: [integer]) -> boolean { return powerpc_all_cmp(a, b, 3) }
function powerpc_vec_all_nlt(a: [integer], b: [integer]) -> boolean { return powerpc_all_cmp(a, b, 2) }
function powerpc_vec_all_numeric(a: [integer], b: [integer] = []) -> boolean {
    let mutable i = 0
    while i < a.length() {
        let x = a[i] as float
        if x != x then { return false }
        i += 1
    }
    return true
}
function powerpc_vec_and<T>(a: [T], b: [T], w: integer = 0) -> [T] {
    let mutable mw = w
    if powerpc_is_float(a) then { mw = 32 }
    else if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_gbin(a, b, mw, 3, 10)
}
function powerpc_vec_andc<T>(a: [T], b: [T], w: integer = 0) -> [T] {
    let mutable mw = w
    if powerpc_is_float(a) then { mw = 32 }
    else if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_gbin(a, b, mw, 6, 13)
}
function powerpc_vec_any_eq(a: [integer], b: [integer]) -> boolean { return powerpc_any_cmp(a, b, 0) }
function powerpc_vec_any_ge(a: [integer], b: [integer]) -> boolean { return powerpc_any_cmp(a, b, 2) }
function powerpc_vec_any_gt(a: [integer], b: [integer]) -> boolean { return powerpc_any_cmp(a, b, 3) }
function powerpc_vec_any_le(a: [integer], b: [integer]) -> boolean { return powerpc_any_cmp(a, b, 4) }
function powerpc_vec_any_lt(a: [integer], b: [integer]) -> boolean { return powerpc_any_cmp(a, b, 5) }
function powerpc_vec_any_nan(a: [integer], b: [integer] = []) -> boolean {
    let mutable i = 0
    while i < a.length() {
        let x = a[i] as float
        if x != x then { return true }
        i += 1
    }
    return false
}
function powerpc_vec_any_ne(a: [integer], b: [integer]) -> boolean { return powerpc_any_cmp(a, b, 1) }
function powerpc_vec_any_nge(a: [integer], b: [integer]) -> boolean { return powerpc_any_cmp(a, b, 5) }
function powerpc_vec_any_ngt(a: [integer], b: [integer]) -> boolean { return powerpc_any_cmp(a, b, 4) }
function powerpc_vec_any_nle(a: [integer], b: [integer]) -> boolean { return powerpc_any_cmp(a, b, 3) }
function powerpc_vec_any_nlt(a: [integer], b: [integer]) -> boolean { return powerpc_any_cmp(a, b, 2) }
function powerpc_vec_any_numeric(a: [integer], b: [integer] = []) -> boolean {
    let mutable i = 0
    while i < a.length() {
        let x = a[i] as float
        if x == x then { return true }
        i += 1
    }
    return false
}
function powerpc_vec_any_out(a: [integer], b: [integer] = []) -> boolean {
    let mutable i = 0
    while i < a.length() {
        let x = a[i] as float
        if x != x then { return true }
        i += 1
    }
    return false
}
function powerpc_vec_avg(a: [integer], b: [integer], w: integer = 0) -> [integer] {
    let mutable mw = w
    if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_i2(a, b, mw, 18)
}
function powerpc_vec_ceil<T>(a: [T]) -> [T] {
    let fa = powerpc_conv_f(a)
    let mutable out: [T] = []
    let mutable i = 0
    while i < fa.length() {
        out.push(math.ceil(fa[i]) as T)
        i += 1
    }
    return out
}
function powerpc_vec_cmpb(a: [float], b: [float]) -> [integer] {
    // vcmpbfp: 32-bit lanes; 0 in bounds, 0x80000000 out of bounds, 0x40000000 NaN
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let x = a[i]
        let y = b[i]
        let mutable r = 0
        if x != x or y != y then { r = 0x40000000 }
        else if math.abs(x) > math.abs(y) then { r = 0x80000000 }
        out.push(r)
        i += 1
    }
    return out
}
function powerpc_vec_cmpeq(a: [integer], b: [integer], w: integer = 0) -> [integer] { return powerpc_mask_cmp(a, b, 0, w) }
function powerpc_vec_cmpge(a: [integer], b: [integer], w: integer = 0) -> [integer] { return powerpc_mask_cmp(a, b, 2, w) }
function powerpc_vec_cmpgt(a: [integer], b: [integer], w: integer = 0) -> [integer] { return powerpc_mask_cmp(a, b, 3, w) }
function powerpc_vec_cmple(a: [integer], b: [integer], w: integer = 0) -> [integer] { return powerpc_mask_cmp(a, b, 4, w) }
function powerpc_vec_cmplt(a: [integer], b: [integer], w: integer = 0) -> [integer] { return powerpc_mask_cmp(a, b, 5, w) }
function powerpc_vec_cmpne(a: [integer], b: [integer], w: integer = 0) -> [integer] { return powerpc_mask_cmp(a, b, 1, w) }
function powerpc_vec_cntlz(a: [integer], w: integer = 0) -> [integer] {
    let mutable mw = w
    if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_i2(a, a, mw, 25)
}
function powerpc_vec_ctf(a: [integer], imm: integer = 0) -> [float] {
    let mutable mut_i = 0
    let mutable mut_scale = 1.0
    while mut_i < imm { mut_scale = mut_scale * 2.0; mut_i += 1 }
    let mutable out: [float] = []
    mut_i = 0
    while mut_i < a.length() {
        out.push(arch.f32(arch.sx(a[mut_i], 32) as float / mut_scale))
        mut_i += 1
    }
    return out
}
function powerpc_vec_cts(a: [float], imm: integer = 0) -> [integer] {
    let mutable mut_i = 0
    let mutable mut_scale = 1.0
    while mut_i < imm { mut_scale = mut_scale * 2.0; mut_i += 1 }
    let mutable out: [integer] = []
    mut_i = 0
    while mut_i < a.length() {
        let x = a[mut_i] * mut_scale
        let mutable v = 0
        if x == x then {
            if x >= 2147483647.0 then { v = 2147483647 } else if x <= -2147483648.0 then { v = -2147483648 } else { v = math.trunc(x) as integer }
        }
        out.push(v & 4294967295)
        mut_i += 1
    }
    return out
}
function powerpc_vec_ctu(a: [float], imm: integer = 0) -> [integer] {
    let mutable mut_i = 0
    let mutable mut_scale = 1.0
    while mut_i < imm { mut_scale = mut_scale * 2.0; mut_i += 1 }
    let mutable out: [integer] = []
    mut_i = 0
    while mut_i < a.length() {
        let x = a[mut_i] * mut_scale
        let mutable v = 0
        if x == x then {
            if x >= 4294967295.0 then { v = 4294967295 } else if x <= 0.0 then { v = 0 } else { v = math.trunc(x) as integer }
        }
        out.push(v & 4294967295)
        mut_i += 1
    }
    return out
}
function powerpc_vec_expte(a: [float]) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(arch.f32(math.pow(2.0, a[i])))
        i += 1
    }
    return out
}
function powerpc_vec_extract(a: [integer], idx: integer = 0) -> integer {
    if a.length() == 0 then { return 0 }
    return arch.ux(a[idx % a.length()], powerpc_width(a))
}
function powerpc_vec_floor<T>(a: [T]) -> [T] {
    let fa = powerpc_conv_f(a)
    let mutable out: [T] = []
    let mutable i = 0
    while i < fa.length() {
        out.push(math.floor(fa[i]) as T)
        i += 1
    }
    return out
}
function powerpc_vec_insert(v: integer, b: [integer], idx: integer = 0) -> [integer] {
    let mutable out: [integer] = []
    let w = powerpc_width(b)
    let mutable i = 0
    while i < b.length() {
        if i == ((idx % b.length()) + b.length()) % b.length() then { out.push(arch.ux(v, w)) } else { out.push(b[i]) }
        i += 1
    }
    return out
}
function powerpc_vec_ld(mem: [integer], offset: integer) -> [integer] {
    return arch.r2_load_lanes_i(mem, offset, 4, 32)
}
function powerpc_vec_lde(mem: [integer], offset: integer) -> [integer] {
    return arch.r2_load_lanes_i(mem, offset, 1, 8)
}
function powerpc_vec_ldl(mem: [integer], offset: integer) -> [integer] {
    return arch.r2_load_lanes_i(mem, offset, 4, 32)
}
function powerpc_vec_loge(a: [float]) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        out.push(arch.f32(math.log2(a[i])))
        i += 1
    }
    return out
}
function powerpc_vec_madd(a: [integer], b: [integer], c: [integer]) -> [integer] {
    let fa = powerpc_conv_f(a)
    let fb = powerpc_conv_f(b)
    let fc = powerpc_conv_f(c)
    let mutable out: [float] = []
    let mutable i = 0
    while i < fa.length() and i < fb.length() and i < fc.length() {
        out.push(arch.f32(fa[i] * fb[i] + fc[i]))
        i += 1
    }
    return out
}
function powerpc_vec_madds(a: [integer], b: [integer], c: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() and i < c.length() {
        let p = arch.sx(a[i], 16) * arch.sx(b[i], 16)
        let r = ((p + 16384) >> 15) + arch.sx(c[i], 16)
        out.push(arch.sat_s(r, 16))
        i += 1
    }
    return out
}
function powerpc_vec_max<T>(a: [T], b: [T], w: integer = 0) -> [T] {
    let mutable mw = w
    if powerpc_is_float(a) then { mw = 32 }
    else if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_gbin(a, b, mw, 11, 5)
}
function powerpc_vec_mergee(a: [integer], b: [integer]) -> [integer] { return powerpc_merge_eo(a, b, false) }
function powerpc_vec_mergeh(a: [integer], b: [integer]) -> [integer] { return powerpc_merge_half(a, b, true) }
function powerpc_vec_mergel(a: [integer], b: [integer]) -> [integer] { return powerpc_merge_half(a, b, false) }
function powerpc_vec_mergeo(a: [integer], b: [integer]) -> [integer] { return powerpc_merge_eo(a, b, true) }
function powerpc_vec_mfvscr() -> [integer] {
    // software VSCR: non-java (NJ) = 1, SAT = 0
    let mutable out: [integer] = []
    let mutable i = 0
    while i < 8 { out.push(1); i += 1 }
    return out
}
function powerpc_vec_min<T>(a: [T], b: [T], w: integer = 0) -> [T] {
    let mutable mw = w
    if powerpc_is_float(a) then { mw = 32 }
    else if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_gbin(a, b, mw, 10, 4)
}
function powerpc_vec_mladd(a: [integer], b: [integer], c: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() and i < c.length() {
        let p = arch.sx(a[i], 16) * arch.sx(b[i], 16) + arch.sx(c[i], 16)
        out.push(p & 65535)
        i += 1
    }
    return out
}
function powerpc_vec_mradds(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return powerpc_vec_madds(a, b, c)
}
function powerpc_vec_msum(a: [integer], b: [integer], c: [integer]) -> [integer] {
    let w = powerpc_width(a)
    let dw = w * 2
    let mutable out: [integer] = []
    let groups = 128 / dw
    let mutable g = 0
    while g < groups {
        let mutable mut_s = 0
        let mutable k = 0
        while k < 2 {
            let idx = g * 2 + k
            if idx < a.length() and idx < b.length() then {
                mut_s += arch.ux(a[idx], w) * arch.ux(b[idx], w)
            }
            k += 1
        }
        if g < c.length() then { mut_s += arch.ux(c[g], dw) }
        out.push(mut_s & bits.mask(dw))
        g += 1
    }
    return out
}
function powerpc_vec_msums(a: [integer], b: [integer], c: [integer]) -> [integer] {
    let w = powerpc_width(a)
    let dw = w * 2
    let mutable out: [integer] = []
    let groups = 128 / dw
    let mutable g = 0
    while g < groups {
        let mutable mut_s = 0
        let mutable mut_k = 0
        while mut_k < 2 {
            let idx = g * 2 + mut_k
            if idx < a.length() and idx < b.length() then {
                mut_s += arch.sx(a[idx], w) * arch.sx(b[idx], w)
            }
            mut_k += 1
        }
        if g < c.length() then { mut_s += arch.sx(c[g], dw) }
        out.push(arch.sat_s(mut_s, dw) & bits.mask(dw))
        g += 1
    }
    return out
}
function powerpc_vec_mul<T>(a: [T], b: [T], w: integer = 0) -> [T] {
    let mutable mw = w
    if powerpc_is_float(a) then { mw = 32 }
    else if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_gbin(a, b, mw, 2, 2)
}
function powerpc_vec_mule(a: [integer], b: [integer]) -> [integer] {
    let w = powerpc_width(a)
    let dw = w * 2
    let mutable out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        if (mut_i & 1) == 0 then {
            out.push((arch.sx(a[mut_i], w) * arch.sx(b[mut_i], w)) & bits.mask(dw))
        }
        mut_i += 1
    }
    return out
}
function powerpc_vec_mulo(a: [integer], b: [integer]) -> [integer] {
    let w = powerpc_width(a)
    let dw = w * 2
    let mutable out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        if (mut_i & 1) == 1 then {
            out.push((arch.sx(a[mut_i], w) * arch.sx(b[mut_i], w)) & bits.mask(dw))
        }
        mut_i += 1
    }
    return out
}
function powerpc_vec_nand(a: [integer], b: [integer], w: integer = 0) -> [integer] {
    let mutable mw = w
    if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_i2(a, b, mw, 8)
}
function powerpc_vec_neg<T>(a: [T], w: integer = 0) -> [T] {
    let mutable mw = w
    if powerpc_is_float(a) then { mw = 32 }
    else if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_gun(a, mw, 24, 1)
}
function powerpc_vec_nmsub(a: [integer], b: [integer], c: [integer]) -> [integer] {
    let fa = powerpc_conv_f(a)
    let fb = powerpc_conv_f(b)
    let fc = powerpc_conv_f(c)
    let mutable out: [float] = []
    let mutable i = 0
    while i < fa.length() and i < fb.length() and i < fc.length() {
        out.push(arch.f32(fc[i] - fa[i] * fb[i]))
        i += 1
    }
    return out
}
function powerpc_vec_nor(a: [integer], b: [integer], w: integer = 0) -> [integer] {
    let mutable mw = w
    if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_i2(a, b, mw, 9)
}
function powerpc_vec_or<T>(a: [T], b: [T], w: integer = 0) -> [T] {
    let mutable mw = w
    if powerpc_is_float(a) then { mw = 32 }
    else if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_gbin(a, b, mw, 4, 11)
}
function powerpc_vec_orc(a: [integer], b: [integer], w: integer = 0) -> [integer] {
    let mutable mw = w
    if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_i2(a, b, mw, 7)
}
function powerpc_vec_pack(a: [integer], b: [integer]) -> [integer] { return powerpc_pack(a, b, 0) }
function powerpc_vec_packs(a: [integer], b: [integer]) -> [integer] { return powerpc_pack(a, b, 1) }
function powerpc_vec_packsu(a: [integer], b: [integer]) -> [integer] { return powerpc_pack(a, b, 2) }
function powerpc_vec_perm(a: [integer], b: [integer], c: [integer]) -> [integer] {
    let w = powerpc_width(a)
    let ab = powerpc_bytes(a, w)
    let bb = powerpc_bytes(b, w)
    let cb = powerpc_bytes(c, 8)
    let mutable cat: [integer] = []
    let mutable i = 0
    while i < 16 { cat.push(ab[i]); i += 1 }
    i = 0
    while i < 16 { cat.push(bb[i]); i += 1 }
    let mutable out: [integer] = []
    i = 0
    while i < 16 {
        out.push(cat[cb[i] & 31])
        i += 1
    }
    return powerpc_from_bytes(out, a.length(), w)
}
function powerpc_vec_rl(a: [integer], b: [integer], w: integer = 0) -> [integer] {
    let mutable mw = w
    if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_i2(a, b, mw, 26)
}
function powerpc_vec_round<T>(a: [T], w: integer = 0) -> [T] {
    let mutable mw = w
    if powerpc_is_float(a) then { mw = 32 }
    else if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_gun(a, mw, 0, 4)
}
function powerpc_vec_sel(a: [integer], b: [integer], c: [integer]) -> [integer] {
    let w = powerpc_width(a)
    let m = bits.mask(w)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() and i < c.length() {
        let mask = c[i] & m
        out.push((a[i] & (mask ^ m)) | (b[i] & mask))
        i += 1
    }
    return out
}
function powerpc_vec_sl(a: [integer], b: [integer], w: integer = 0) -> [integer] {
    let mutable mw = w
    if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_i2(a, b, mw, 27)
}
function powerpc_vec_sld(a: [integer], b: [integer], imm: integer = 0) -> [integer] { return powerpc_sld_bytes(a, b, imm, powerpc_width(a)) }
function powerpc_vec_sldw(a: [integer], b: [integer], imm: integer = 0) -> [integer] { return powerpc_sld_bytes(a, b, imm * 4, powerpc_width(a)) }
function powerpc_vec_sll(a: [integer], b: [integer]) -> [integer] {
    let w = powerpc_width(a)
    let nb = powerpc_bytes(b, w)
    let sh = nb[nb.length() - 1] & 7
    return powerpc_shift_bytes(a, b, sh, true, false)
}
function powerpc_vec_slo(a: [integer], b: [integer]) -> [integer] {
    let w = powerpc_width(a)
    let nb = powerpc_bytes(b, w)
    let sh = (nb[nb.length() - 1] & 15) / 4
    return powerpc_shift_bytes(a, b, sh, true, false)
}
function powerpc_vec_slv(a: [integer], b: [integer]) -> [integer] { return powerpc_shift_var_byte(a, b, false) }
function powerpc_vec_splat(a: integer) -> [integer] { return arch.splat_i(arch.ux(a, 32), 16 * 8 / 32) }
function powerpc_vec_splat_s16(a: integer) -> integer { return arch.ux(a, 16) }
function powerpc_vec_splat_s32(a: integer) -> integer { return arch.ux(a, 32) }
function powerpc_vec_splat_s8(a: integer) -> integer { return arch.ux(a, 8) }
function powerpc_vec_splat_u16(a: integer) -> integer { return arch.ux(a, 16) }
function powerpc_vec_splat_u32(a: integer) -> integer { return arch.ux(a, 32) }
function powerpc_vec_splat_u8(a: integer) -> integer { return arch.ux(a, 8) }
function powerpc_vec_splats<T>(a: T) -> [T] {
    let mutable out: [T] = []
    let mutable i = 0
    while i < 4 {
        out.push(a)
        i += 1
    }
    return out
}
function powerpc_vec_sr(a: [integer], b: [integer], w: integer = 0) -> [integer] {
    let mutable mw = w
    if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_i2(a, b, mw, 28)
}
function powerpc_vec_sra(a: [integer], b: [integer], w: integer = 0) -> [integer] {
    let mutable mw = w
    if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_i2(a, b, mw, 29)
}
function powerpc_vec_srl(a: [integer], b: [integer]) -> [integer] {
    let w = powerpc_width(a)
    let nb = powerpc_bytes(b, w)
    let sh = nb[nb.length() - 1] & 7
    return powerpc_shift_bytes(a, b, sh, false, false)
}
function powerpc_vec_sro(a: [integer], b: [integer]) -> [integer] {
    let w = powerpc_width(a)
    let nb = powerpc_bytes(b, w)
    let sh = (nb[nb.length() - 1] & 15) / 4
    return powerpc_shift_bytes(a, b, sh, false, false)
}
function powerpc_vec_srv(a: [integer], b: [integer]) -> [integer] { return powerpc_shift_var_byte(a, b, true) }
function powerpc_vec_st(mutable mem: [integer], offset: integer, a: [integer]) -> integer {
    return arch.r2_store_lanes_i(mem, offset, a, 32)
}
function powerpc_vec_ste(mutable mem: [integer], offset: integer, a: [integer]) -> integer {
    if a.length() == 0 then { return 0 }
    return arch.r2_mem_write(mem, offset, 1, a[0])
}
function powerpc_vec_stl(mutable mem: [integer], offset: integer, a: [integer]) -> integer {
    return arch.r2_store_lanes_i(mem, offset, a, 32)
}
function powerpc_vec_sub<T>(a: [T], b: [T], w: integer = 0) -> [T] {
    let mutable mw = w
    if powerpc_is_float(a) then { mw = 32 }
    else if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_gbin(a, b, mw, 1, 1)
}
function powerpc_vec_subc(a: [integer], b: [integer]) -> [integer] {
    let w = powerpc_width(a)
    let m = bits.mask(w)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let mutable mut_c = 0
        if arch.ux(a[i], w) >= arch.ux(b[i], w) then { mut_c = 1 }
        out.push(mut_c & m)
        i += 1
    }
    return out
}
function powerpc_vec_subs(a: [integer], b: [integer], w: integer = 0) -> [integer] {
    let mutable mw = w
    if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_i2(a, b, mw, 16)
}
function powerpc_vec_sum2s(a: [integer], b: [integer]) -> [integer] {
    let mutable mut_lo = 0
    let mutable mut_hi = 0
    let mutable i = 0
    while i < a.length() and i < 4 {
        let v = arch.sx(a[i], 32)
        if (i & 1) == 0 then { mut_lo += v } else { mut_hi += v }
        i += 1
    }
    let mutable b0 = 0
    let mutable b1 = 0
    if b.length() > 0 then { b0 = arch.sx(b[0], 32) }
    if b.length() > 1 then { b1 = arch.sx(b[1], 32) }
    return [arch.sat_s(mut_lo + b0, 32) & 4294967295, arch.sat_s(mut_hi + b1, 32) & 4294967295, 0, 0]
}
function powerpc_vec_sum4s(a: [integer], b: [integer]) -> [integer] {
    let w = powerpc_width(a)
    let dw = w * 2
    let groups = 128 / dw
    let mutable out: [integer] = []
    let mutable g = 0
    while g < groups {
        let mutable s = 0
        let mutable k = 0
        while k < 2 {
            let idx = g * 2 + k
            if idx < a.length() then {
                if w == 8 then { s += arch.sx(a[idx], 8) } else { s += arch.sx(a[idx], 16) }
            }
            k += 1
        }
        if g < b.length() then { s += arch.sx(b[g], dw) }
        out.push(arch.sat_s(s, dw) & bits.mask(dw))
        g += 1
    }
    return out
}
function powerpc_vec_unpackh(a: [integer]) -> [integer] { return powerpc_unpack(a, true, false) }
function powerpc_vec_unpackl(a: [integer]) -> [integer] { return powerpc_unpack(a, false, false) }
function powerpc_vec_xl(mem: [integer], offset: integer) -> [integer] {
    return arch.r2_load_lanes_i(mem, offset, 4, 32)
}
function powerpc_vec_xor<T>(a: [T], b: [T], w: integer = 0) -> [T] {
    let mutable mw = w
    if powerpc_is_float(a) then { mw = 32 }
    else if mw == 0 then { mw = powerpc_w(false, a.length()) }
    return powerpc_gbin(a, b, mw, 5, 12)
}
function powerpc_vec_xst(mutable mem: [integer], offset: integer, a: [integer]) -> integer {
    return arch.r2_store_lanes_i(mem, offset, a, 32)
}
function powerpc_vec_xxpermdi(a: [integer], b: [integer], dm: integer = 0) -> [integer] {
    let w = powerpc_width(a)
    let half = 128 / w / 2
    let sel = dm & 3
    let pick_a0 = (sel & 2) == 0
    let pick_a1 = (sel & 1) == 0
    let mutable out: [integer] = []
    let mutable i = 0
    while i < half {
        if pick_a0 then { out.push(a[i]) } else { out.push(a[half + i]) }
        if pick_a1 then { out.push(b[i]) } else { out.push(b[half + i]) }
        i += 1
    }
    return out
}
