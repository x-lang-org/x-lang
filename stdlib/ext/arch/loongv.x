// X standard library: Rust core::arch::loongarch64 / loongarch32 LoongArch
// vector extension (LSX 128-bit / LASX 256-bit) capability layer.
//
// Representation (following stdlib/ext/arch/arch.x):
//   * Integer vector values are X lists of lanes.  Lanes of width 8/16/32 are
//     unsigned bit patterns masked to the lane width; 64-bit lanes are X
//     integers holding the two's-complement bit pattern.
//   * Floating-point vector values are X lists of floats; f32 results are
//     rounded to binary32 with arch.f32.
//   * 128-bit q-lanes are flattened as two 64-bit limbs per q-lane.
//   * Immediates (Rust const generics) are trailing integer parameters.
//   * Memory is a list of bytes ([integer], 0..255) plus a byte offset.
//   * Vectors are interpreted per instruction: names ending in the LoongArch
//     element type (b/h/w/d) expect the list length and lane width implied by
//     the vector width (LSX=128 bits, LASX=256 bits).

module loongv

import arch
import bits
import math
import limits

// Vector type aliases (the Rust vector wrapper types are all bag-of-bits in
// Rust; in X the lane list type just distinguishes integer vs float payloads).
alias LoongVecI = [integer]
alias LoongVecF = [float]

// ---------------------------------------------------------------------------
// Operator codes used by the shared lane engines.
// ---------------------------------------------------------------------------
constant LOONGV_BIN_ADD = 1
constant LOONGV_BIN_SUB = 2
constant LOONGV_BIN_MUL = 3
constant LOONGV_BIN_DIV = 4
constant LOONGV_BIN_MOD = 5
constant LOONGV_BIN_MAX = 6
constant LOONGV_BIN_MIN = 7
constant LOONGV_BIN_AVG = 8
constant LOONGV_BIN_AVGR = 9
constant LOONGV_BIN_ABSD = 10
constant LOONGV_BIN_ADDA = 11
constant LOONGV_BIN_MUH = 12
constant LOONGV_BIN_SIGNCOV = 13
constant LOONGV_BIN_SADD = 14
constant LOONGV_BIN_SSUB = 15
constant LOONGV_BIN_SEQ = 16
constant LOONGV_BIN_SLT = 17
constant LOONGV_BIN_SLE = 18
constant LOONGV_BIN_BITCLR = 19
constant LOONGV_BIN_BITSET = 20
constant LOONGV_BIN_BITREV = 21
constant LOONGV_BIN_AND = 22
constant LOONGV_BIN_OR = 23
constant LOONGV_BIN_XOR = 24
constant LOONGV_BIN_ANDN = 25
constant LOONGV_BIN_ORN = 26
constant LOONGV_BIN_NOR = 27

constant LOONGV_UN_NEG = 1
constant LOONGV_UN_CLO = 2
constant LOONGV_UN_CLZ = 3
constant LOONGV_UN_PCNT = 4

constant LOONGV_IMM_ADDI = 1
constant LOONGV_IMM_SUBI = 2
constant LOONGV_IMM_MAXI = 3
constant LOONGV_IMM_MINI = 4
constant LOONGV_IMM_SEQI = 5
constant LOONGV_IMM_SLTI = 6
constant LOONGV_IMM_SLEI = 7
constant LOONGV_IMM_BITCLR = 8
constant LOONGV_IMM_BITSET = 9
constant LOONGV_IMM_BITREV = 10
constant LOONGV_IMM_SAT = 11
constant LOONGV_IMM_ANDI = 12
constant LOONGV_IMM_ORI = 13
constant LOONGV_IMM_XORI = 14
constant LOONGV_IMM_NORI = 15

constant LOONGV_SH_SHL = 1
constant LOONGV_SH_SRL = 2
constant LOONGV_SH_SRA = 3
constant LOONGV_SH_ROR = 4
constant LOONGV_SH_SRAR = 5
constant LOONGV_SH_SRLR = 6

constant LOONGV_PERM_PICKEV = 1
constant LOONGV_PERM_PICKOD = 2
constant LOONGV_PERM_PACKEV = 3
constant LOONGV_PERM_PACKOD = 4
constant LOONGV_PERM_ILVL = 5
constant LOONGV_PERM_ILVH = 6

constant LOONGV_FBIN_ADD = 1
constant LOONGV_FBIN_SUB = 2
constant LOONGV_FBIN_MUL = 3
constant LOONGV_FBIN_DIV = 4
constant LOONGV_FBIN_MAX = 5
constant LOONGV_FBIN_MIN = 6
constant LOONGV_FBIN_MAXA = 7
constant LOONGV_FBIN_MINA = 8

constant LOONGV_FUN_SQRT = 1
constant LOONGV_FUN_RSQRT = 2
constant LOONGV_FUN_RECIP = 3
constant LOONGV_FUN_RSQRTE = 4
constant LOONGV_FUN_RECIPE = 5
constant LOONGV_FUN_LOGB = 6
constant LOONGV_FUN_RINT = 7
constant LOONGV_FUN_FLOOR = 8
constant LOONGV_FUN_CEIL = 9
constant LOONGV_FUN_TRUNC = 10
constant LOONGV_FUN_RNE = 11

// ---------------------------------------------------------------------------
// Basic lane helpers.
// ---------------------------------------------------------------------------
function loongv_notb(b: boolean) -> boolean {
    if b then { return false }
    return true
}

function loongv_zeros_i(n: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n {
        out.push(0)
        i += 1
    }
    return out
}

function loongv_zeros_f(n: integer) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < n {
        out.push(0.0)
        i += 1
    }
    return out
}

function loongv_sx(v: integer, w: integer) -> integer {
    return arch.sx(v, w)
}

function loongv_ux(v: integer, w: integer) -> integer {
    return arch.ux(v, w)
}

function loongv_abs_s(v: integer) -> integer {
    if v < 0 then { return 0 - v }
    return v
}

function loongv_ult(a: integer, b: integer, w: integer) -> boolean {
    return arch.ult(a, b, w)
}

function loongv_clz_lane(v: integer, w: integer) -> integer {
    let x = arch.ux(v, w)
    let mutable count = 0
    let mutable done = false
    while done == false and count < w {
        let bit = arch.ushr(x, w - 1 - count, w) & 1
        if bit == 0 then {
            count += 1
        } else {
            done = true
        }
    }
    return count
}

function loongv_clo_lane(v: integer, w: integer) -> integer {
    let x = arch.ux(v, w)
    let mutable count = 0
    let mutable done = false
    while done == false and count < w {
        let bit = arch.ushr(x, w - 1 - count, w) & 1
        if bit == 1 then {
            count += 1
        } else {
            done = true
        }
    }
    return count
}

function loongv_pcnt_lane(v: integer, w: integer) -> integer {
    let x = arch.ux(v, w)
    let mutable count = 0
    let mutable i = 0
    while i < w {
        if ((arch.ushr(x, i, w)) & 1) == 1 then {
            count += 1
        }
        i += 1
    }
    return count
}

function loongv_smulhi(a: integer, b: integer, w: integer) -> integer {
    if w < 64 then {
        return arch.smulhi(a, b, w)
    }
    let ua = arch.ux(a, 64)
    let ub = arch.ux(b, 64)
    let (_lo, hi0) = bits.mul(ua, ub)
    let mutable hi = hi0
    if a < 0 then {
        let (d, _c) = bits.sub(hi, ub)
        hi = d
    }
    if b < 0 then {
        let (d, _c) = bits.sub(hi, ua)
        hi = d
    }
    return hi
}

function loongv_sat_add_lane(a: integer, b: integer, w: integer, sg: boolean) -> integer {
    if sg then {
        if w < 64 then {
            let s = arch.sx(a, w) + arch.sx(b, w)
            return arch.sat_s(s, w)
        }
        let (lo, _c) = bits.add(arch.ux(a, 64), arch.ux(b, 64))
        let sa = a < 0
        let sb = b < 0
        let sr = lo < 0
        if sa == sb and sr != sa then {
            if sa then { return limits.INTEGER_MIN }
            return limits.INTEGER_MAX
        }
        return lo
    }
    if w < 64 then {
        let s = arch.ux(a, w) + arch.ux(b, w)
        return arch.sat_u(s, w)
    }
    let (lo, carry) = bits.add(arch.ux(a, 64), arch.ux(b, 64))
    if carry != 0 then { return limits.INTEGER_MIN }
    return lo
}

function loongv_sat_sub_lane(a: integer, b: integer, w: integer, sg: boolean) -> integer {
    if sg then {
        if w < 64 then {
            let s = arch.sx(a, w) - arch.sx(b, w)
            return arch.sat_s(s, w)
        }
        let (lo, _c) = bits.sub(arch.ux(a, 64), arch.ux(b, 64))
        let sa = a < 0
        let sb = b < 0
        let sr = lo < 0
        if sa != sb and sr != sa then {
            if sa then { return limits.INTEGER_MIN }
            return limits.INTEGER_MAX
        }
        return lo
    }
    if arch.ult(a, b, w) then { return 0 }
    return arch.usub(a, b, w)
}

function loongv_udivmod64(a: integer, b: integer) -> (integer, integer) {
    if b == 0 then { return (0, 0) }
    let ua = arch.ux(a, 64)
    let ub = arch.ux(b, 64)
    let mutable q = 0
    let mutable r = 0
    let mutable i = 63
    while i >= 0 {
        let bit = arch.ushr(ua, i, 64) & 1
        r = arch.ushl(r, 1, 64) | bit
        if loongv_notb(arch.ult(r, ub, 64)) then {
            r = arch.usub(r, ub, 64)
            q = q | arch.ushl(1, i, 64)
        }
        i -= 1
    }
    return (q, r)
}

function loongv_divmod_lane(a: integer, b: integer, w: integer, sg: boolean, is_mod: boolean) -> integer {
    if arch.ux(b, w) == 0 then { return 0 }
    if sg then {
        let sa = arch.sx(a, w)
        let sb = arch.sx(b, w)
        if w >= 64 and sa == limits.INTEGER_MIN and sb == -1 then {
            if is_mod then { return 0 }
            return limits.INTEGER_MIN
        }
        if is_mod then {
            return arch.ux(sa % sb, w)
        }
        return arch.ux(sa / sb, w)
    }
    if w < 64 then {
        let ua = arch.ux(a, w)
        let ub = arch.ux(b, w)
        if is_mod then {
            return arch.ux(ua % ub, w)
        }
        return arch.ux(ua / ub, w)
    }
    let (q, r) = loongv_udivmod64(a, b)
    if is_mod then { return r }
    return q
}

function loongv_i_bin(a: [integer], b: [integer], op: integer, w: integer, sg: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    let mask = bits.mask(w)
    while i < a.length() and i < b.length() {
        let av = a[i]
        let bv = b[i]
        let mut_r = 0
        let mutable r = 0
        if op == LOONGV_BIN_ADD then {
            r = arch.uadd(av, bv, w)
        } else if op == LOONGV_BIN_SUB then {
            r = arch.usub(av, bv, w)
        } else if op == LOONGV_BIN_MUL then {
            r = arch.umul(av, bv, w)
        } else if op == LOONGV_BIN_DIV then {
            r = loongv_divmod_lane(av, bv, w, sg, false)
        } else if op == LOONGV_BIN_MOD then {
            r = loongv_divmod_lane(av, bv, w, sg, true)
        } else if op == LOONGV_BIN_MAX then {
            if sg then {
                if arch.sx(av, w) >= arch.sx(bv, w) then { r = arch.ux(av, w) } else { r = arch.ux(bv, w) }
            } else {
                if loongv_notb(arch.ult(av, bv, w)) then { r = arch.ux(av, w) } else { r = arch.ux(bv, w) }
            }
        } else if op == LOONGV_BIN_MIN then {
            if sg then {
                if arch.sx(av, w) <= arch.sx(bv, w) then { r = arch.ux(av, w) } else { r = arch.ux(bv, w) }
            } else {
                if loongv_notb(arch.ult(bv, av, w)) then { r = arch.ux(av, w) } else { r = arch.ux(bv, w) }
            }
        } else if op == LOONGV_BIN_AVG or op == LOONGV_BIN_AVGR then {
            let mutable a1 = arch.ushr(av, 1, w)
            let mutable b1 = arch.ushr(bv, 1, w)
            if sg then {
                a1 = arch.sar(av, 1, w)
                b1 = arch.sar(bv, 1, w)
            }
            let ua = arch.ux(av, w)
            let ub = arch.ux(bv, w)
            let mut_bit = (ua | ub) & 1
            let mutable bit = mut_bit
            if op == LOONGV_BIN_AVG then { bit = (ua & ub) & 1 }
            r = arch.uadd(a1, b1, w)
            r = arch.uadd(r, bit, w)
        } else if op == LOONGV_BIN_ABSD then {
            if sg then {
                let d = arch.sx(av, w) - arch.sx(bv, w)
                if d < 0 then { r = arch.ux(0 - d, w) } else { r = arch.ux(d, w) }
            } else {
                let ua = arch.ux(av, w)
                let ub = arch.ux(bv, w)
                if arch.ult(ua, ub, w) then {
                    r = arch.usub(ub, ua, w)
                } else {
                    r = arch.usub(ua, ub, w)
                }
            }
        } else if op == LOONGV_BIN_ADDA then {
            let x = loongv_abs_s(arch.sx(av, w))
            let y = loongv_abs_s(arch.sx(bv, w))
            r = arch.uadd(arch.ux(x, w), arch.ux(y, w), w)
        } else if op == LOONGV_BIN_MUH then {
            if sg then {
                r = loongv_smulhi(av, bv, w)
            } else {
                if w >= 64 then {
                    let (_lo, hi) = bits.mul(arch.ux(av, 64), arch.ux(bv, 64))
                    r = hi
                } else {
                    r = arch.umulhi(av, bv, w)
                }
            }
        } else if op == LOONGV_BIN_SIGNCOV then {
            let sa = arch.sx(av, w)
            if sa == 0 then {
                r = 0
            } else if sa > 0 then {
                r = arch.ux(bv, w)
            } else {
                r = arch.usub(0, arch.ux(bv, w), w)
            }
        } else if op == LOONGV_BIN_SADD then {
            r = loongv_sat_add_lane(av, bv, w, sg)
        } else if op == LOONGV_BIN_SSUB then {
            r = loongv_sat_sub_lane(av, bv, w, sg)
        } else if op == LOONGV_BIN_SEQ then {
            if arch.ux(av, w) == arch.ux(bv, w) then { r = mask } else { r = 0 }
        } else if op == LOONGV_BIN_SLT then {
            let mutable hit = arch.ult(av, bv, w)
            if sg then { hit = arch.sx(av, w) < arch.sx(bv, w) }
            if hit then { r = mask } else { r = 0 }
        } else if op == LOONGV_BIN_SLE then {
            let mutable hit = loongv_notb(arch.ult(bv, av, w))
            if sg then { hit = arch.sx(av, w) <= arch.sx(bv, w) }
            if hit then { r = mask } else { r = 0 }
        } else if op == LOONGV_BIN_BITCLR then {
            let m = arch.ushl(1, arch.ux(bv, w) & (w - 1), w)
            r = arch.ux(av, w) & (m ^ mask)
        } else if op == LOONGV_BIN_BITSET then {
            let m = arch.ushl(1, arch.ux(bv, w) & (w - 1), w)
            r = arch.ux(av, w) | m
        } else if op == LOONGV_BIN_BITREV then {
            let m = arch.ushl(1, arch.ux(bv, w) & (w - 1), w)
            r = arch.ux(av, w) ^ m
        } else if op == LOONGV_BIN_AND then {
            r = arch.ux(av, w) & arch.ux(bv, w)
        } else if op == LOONGV_BIN_OR then {
            r = arch.ux(av, w) | arch.ux(bv, w)
        } else if op == LOONGV_BIN_XOR then {
            r = arch.ux(av, w) ^ arch.ux(bv, w)
        } else if op == LOONGV_BIN_ANDN then {
            r = (arch.ux(av, w) ^ mask) & arch.ux(bv, w)
        } else if op == LOONGV_BIN_ORN then {
            r = arch.ux(av, w) | (arch.ux(bv, w) ^ mask)
        } else if op == LOONGV_BIN_NOR then {
            r = mask ^ (arch.ux(av, w) | arch.ux(bv, w))
        }
        out.push(arch.ux(r, w))
        i += 1
    }
    return out
}

function loongv_i_un(a: [integer], op: integer, w: integer, sg: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        let av = a[i]
        let mutable r = 0
        if op == LOONGV_UN_NEG then {
            r = arch.usub(0, av, w)
        } else if op == LOONGV_UN_CLO then {
            r = loongv_clo_lane(av, w)
        } else if op == LOONGV_UN_CLZ then {
            r = loongv_clz_lane(av, w)
        } else if op == LOONGV_UN_PCNT then {
            r = loongv_pcnt_lane(av, w)
        }
        out.push(arch.ux(r, w))
        i += 1
    }
    return out
}

function loongv_i_imm(a: [integer], imm: integer, op: integer, w: integer, sg: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mask = bits.mask(w)
    let signed_imm = arch.sx(imm, 5)
    let unsigned_imm = arch.ux(imm, 5)
    let mutable scalar = unsigned_imm
    if sg then { scalar = signed_imm }
    let mutable i = 0
    while i < a.length() {
        let av = a[i]
        let mutable r = 0
        if op == LOONGV_IMM_ADDI then {
            r = arch.uadd(av, arch.ux(scalar, w), w)
        } else if op == LOONGV_IMM_SUBI then {
            r = arch.usub(av, arch.ux(scalar, w), w)
        } else if op == LOONGV_IMM_MAXI then {
            if sg then {
                if arch.sx(av, w) >= signed_imm then { r = arch.ux(av, w) } else { r = arch.ux(scalar, w) }
            } else {
                if loongv_notb(arch.ult(av, unsigned_imm, w)) then { r = arch.ux(av, w) } else { r = unsigned_imm }
            }
        } else if op == LOONGV_IMM_MINI then {
            if sg then {
                if arch.sx(av, w) <= signed_imm then { r = arch.ux(av, w) } else { r = arch.ux(scalar, w) }
            } else {
                if loongv_notb(arch.ult(unsigned_imm, av, w)) then { r = arch.ux(av, w) } else { r = unsigned_imm }
            }
        } else if op == LOONGV_IMM_SEQI then {
            if arch.ux(av, w) == arch.ux(scalar, w) then { r = mask } else { r = 0 }
        } else if op == LOONGV_IMM_SLTI then {
            let mutable hit = arch.ult(av, unsigned_imm, w)
            if sg then { hit = arch.sx(av, w) < signed_imm }
            if hit then { r = mask } else { r = 0 }
        } else if op == LOONGV_IMM_SLEI then {
            let mutable hit = loongv_notb(arch.ult(unsigned_imm, av, w))
            if sg then { hit = arch.sx(av, w) <= signed_imm }
            if hit then { r = mask } else { r = 0 }
        } else if op == LOONGV_IMM_BITCLR then {
            let m = arch.ushl(1, imm & (w - 1), w)
            r = arch.ux(av, w) & (m ^ mask)
        } else if op == LOONGV_IMM_BITSET then {
            let m = arch.ushl(1, imm & (w - 1), w)
            r = arch.ux(av, w) | m
        } else if op == LOONGV_IMM_BITREV then {
            let m = arch.ushl(1, imm & (w - 1), w)
            r = arch.ux(av, w) ^ m
        } else if op == LOONGV_IMM_SAT then {
            if sg then {
                let hi = (1 << imm) - 1
                let lo = 0 - (1 << imm)
                let v = arch.sx(av, w)
                if v > hi then { r = arch.ux(hi, w) }
                else if v < lo then { r = arch.ux(lo, w) }
                else { r = arch.ux(v, w) }
            } else {
                let hi = (1 << (imm + 1)) - 1
                let v = arch.ux(av, w)
                if v > hi then { r = arch.ux(hi, w) } else { r = v }
            }
        } else if op == LOONGV_IMM_ANDI then {
            r = arch.ux(av, 8) & arch.ux(imm, 8)
        } else if op == LOONGV_IMM_ORI then {
            r = arch.ux(av, 8) | arch.ux(imm, 8)
        } else if op == LOONGV_IMM_XORI then {
            r = arch.ux(av, 8) ^ arch.ux(imm, 8)
        } else if op == LOONGV_IMM_NORI then {
            r = 255 ^ (arch.ux(av, 8) | arch.ux(imm, 8))
        }
        out.push(arch.ux(r, w))
        i += 1
    }
    return out
}

function loongv_shift_round(sg: boolean, x: integer, s: integer, w: integer) -> integer {
    if s <= 0 then {
        return arch.ux(x, w)
    }
    if sg then {
        let v = arch.sx(x, w)
        let half = arch.ushl(1, s - 1, 64)
        let sum = arch.uadd(v, half, 64)
        return arch.sar(sum, s, 64)
    }
    let u = arch.ux(x, w)
    let half = arch.ushl(1, s - 1, 64)
    let sum = arch.uadd(u, half, 64)
    return arch.ushr(sum, s, 64)
}

function loongv_i_shift(a: [integer], b: [integer], is_imm: boolean, imm: integer, op: integer, w: integer, sg: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        let av = a[i]
        let mutable s = imm
        if loongv_notb(is_imm) then {
            if i < b.length() then { s = b[i] } else { s = 0 }
        }
        s = arch.ux(s, w) & (w - 1)
        let mut_r = 0
        let mutable r = 0
        if op == LOONGV_SH_SHL then {
            r = arch.ushl(av, s, w)
        } else if op == LOONGV_SH_SRL then {
            r = arch.ushr(av, s, w)
        } else if op == LOONGV_SH_SRA then {
            r = arch.sar(av, s, w)
        } else if op == LOONGV_SH_ROR then {
            r = arch.rotr(av, s, w)
        } else if op == LOONGV_SH_SRAR then {
            r = loongv_shift_round(true, av, s, w)
        } else if op == LOONGV_SH_SRLR then {
            r = loongv_shift_round(false, av, s, w)
        }
        out.push(arch.ux(r, w))
        i += 1
    }
    return out
}

function loongv_i_tern(a: [integer], b: [integer], c: [integer], op: integer, w: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() and i < c.length() {
        let prod = arch.umul(arch.ux(b[i], w), arch.ux(c[i], w), 64)
        let mut_r = 0
        let mutable r = 0
        if op == LOONGV_BIN_ADD then {
            r = arch.uadd(a[i], prod, w)
        } else {
            r = arch.usub(a[i], prod, w)
        }
        out.push(arch.ux(r, w))
        i += 1
    }
    return out
}

// ---------------------------------------------------------------------------
// Widening / narrowing integer operations.
// ---------------------------------------------------------------------------
function loongv_ext_lane(v: integer, w: integer, sg: boolean) -> integer {
    if sg then { return arch.sx(v, w) }
    return arch.ux(v, w)
}

function loongv_widen_evenodd(a: [integer], b: [integer], op: integer, out_w: integer, in_w: integer, sg1: boolean, sg2: boolean, odd: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    if odd then { i = 1 }
    while i < a.length() and i < b.length() {
        let x = loongv_ext_lane(a[i], in_w, sg1)
        let y = loongv_ext_lane(b[i], in_w, sg2)
        let mutable r = 0
        if op == LOONGV_BIN_ADD then {
            r = arch.uadd(x, y, 64)
        } else if op == LOONGV_BIN_SUB then {
            r = arch.usub(x, y, 64)
        } else {
            r = arch.umul(x, y, 64)
        }
        out.push(arch.ux(r, out_w))
        i += 2
    }
    return out
}

function loongv_widen_madd(acc: [integer], b: [integer], c: [integer], even: boolean, out_w: integer, in_w: integer, sg1: boolean, sg2: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mutable k = 0
    let mutable i = 0
    if loongv_notb(even) then { i = 1 }
    while i < b.length() and i < c.length() and k < acc.length() {
        let x = loongv_ext_lane(b[i], in_w, sg1)
        let y = loongv_ext_lane(c[i], in_w, sg2)
        let prod = arch.umul(x, y, 64)
        let r = arch.uadd(acc[k], prod, out_w)
        out.push(arch.ux(r, out_w))
        k += 1
        i += 2
    }
    return out
}

function loongv_haddw(a: [integer], b: [integer], out_w: integer, in_w: integer, sg: boolean, sub: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mutable k = 0
    let mut_i = 1
    let mutable i = 1
    while i < a.length() and (i - 1) < b.length() {
        let x = loongv_ext_lane(a[i], in_w, sg)
        let y = loongv_ext_lane(b[i - 1], in_w, sg)
        let mutable r = 0
        if sub then { r = arch.usub(x, y, 64) } else { r = arch.uadd(x, y, 64) }
        out.push(arch.ux(r, out_w))
        k += 1
        i += 2
    }
    return out
}

function loongv_extwiden(a: [integer], out_w: integer, in_w: integer, sg: boolean, high: boolean, do_shift: boolean, imm: integer) -> [integer] {
    let mut_out: [integer] = []
    let mutable out: [integer] = []
    let lanes_per_128 = 128 / in_w
    let blocks = a.length() / lanes_per_128
    let mutable blk = 0
    while blk < blocks {
        let base = blk * lanes_per_128
        let mutable start = base
        if high then { start = base + lanes_per_128 / 2 }
        let count = lanes_per_128 / 2
        let mutable j = 0
        while j < count {
            let x = loongv_ext_lane(a[start + j], in_w, sg)
            let mutable r = arch.ux(x, out_w)
            if do_shift then {
                r = arch.ushl(r, imm & (out_w - 1), out_w)
            }
            out.push(arch.ux(r, out_w))
            j += 1
        }
        blk += 1
    }
    return out
}

function loongv_narrow_lane(x: integer, s: integer, in_w: integer, out_w: integer, out_sg: boolean, kind: integer) -> integer {
    let arith = kind == 0 or kind == 1 or kind == 4 or kind == 5
    let rounding = kind == 1 or kind == 3 or kind == 5 or kind == 7
    let saturating = kind >= 4
    let s2 = s & (in_w - 1)
    let mutable val = 0
    if arith then {
        let v = arch.sx(x, in_w)
        let mutable shifted_in = v
        if rounding and s2 > 0 then { shifted_in = arch.uadd(v, arch.ushl(1, s2 - 1, 64), 64) }
        val = arch.sar(shifted_in, s2, 64)
    } else {
        let u = arch.ux(x, in_w)
        let mutable shifted_in = u
        if rounding and s2 > 0 then { shifted_in = arch.uadd(u, arch.ushl(1, s2 - 1, 64), 64) }
        val = arch.ushr(shifted_in, s2, 64)
    }
    if saturating then {
        if out_sg then {
            let hi = (1 << (out_w - 1)) - 1
            let lo = 0 - (1 << (out_w - 1))
            if arith then {
                if val > hi then { val = hi }
                else if val < lo then { val = lo }
            } else {
                if val < 0 then { val = hi }
                else if val > hi then { val = hi }
            }
        } else {
            let hi = bits.mask(out_w)
            if arith then {
                if val < 0 then { val = 0 }
                else if val > hi then { val = hi }
            } else {
                if val < 0 then { val = hi }
                else if val > hi then { val = hi }
            }
        }
    }
    return arch.ux(val, out_w)
}

function loongv_narrow_reg(a: [integer], b: [integer], out_w: integer, in_w: integer, out_sg: boolean, kind: integer) -> [integer] {
    let mutable out: [integer] = []
    let lanes_per_128 = 128 / in_w
    let blocks = a.length() / lanes_per_128
    let out_per_128 = 128 / out_w
    let mutable blk = 0
    while blk < blocks {
        let base = blk * lanes_per_128
        let mutable i = 0
        while i < lanes_per_128 {
            let mutable s = 0
            if base + i < b.length() then { s = b[base + i] }
            out.push(loongv_narrow_lane(a[base + i], s, in_w, out_w, out_sg, kind))
            i += 1
        }
        // The upper half of each 128-bit lane is zero for register-count narrowing.
        let pad = out_per_128 - lanes_per_128
        let mutable k = 0
        while k < pad {
            out.push(0)
            k += 1
        }
        blk += 1
    }
    return out
}

function loongv_narrow_imm(a: [integer], b: [integer], imm: integer, out_w: integer, in_w: integer, out_sg: boolean, kind: integer) -> [integer] {
    let mutable out: [integer] = []
    let lanes_per_128 = 128 / in_w
    let blocks = a.length() / lanes_per_128
    let mutable blk = 0
    while blk < blocks {
        let base = blk * lanes_per_128
        let mutable i = 0
        while i < lanes_per_128 {
            out.push(loongv_narrow_lane(b[base + i], imm, in_w, out_w, out_sg, kind))
            i += 1
        }
        i = 0
        while i < lanes_per_128 {
            out.push(loongv_narrow_lane(a[base + i], imm, in_w, out_w, out_sg, kind))
            i += 1
        }
        blk += 1
    }
    return out
}

// ---------------------------------------------------------------------------
// 128-bit q-lane (flattened two-limb) helpers.
// ---------------------------------------------------------------------------
function loongv_q_add_pair(alo: integer, ahi: integer, blo: integer, bhi: integer) -> [integer] {
    let (lo, carry) = bits.add(arch.ux(alo, 64), arch.ux(blo, 64))
    let h1 = arch.uadd(arch.ux(ahi, 64), arch.ux(bhi, 64), 64)
    let hi = arch.uadd(h1, carry, 64)
    return [lo, hi]
}

function loongv_q_sub_pair(alo: integer, ahi: integer, blo: integer, bhi: integer) -> [integer] {
    let (lo, borrow) = bits.sub(arch.ux(alo, 64), arch.ux(blo, 64))
    let h1 = arch.usub(arch.ux(ahi, 64), arch.ux(bhi, 64), 64)
    let hi = arch.usub(h1, borrow, 64)
    return [lo, hi]
}

function loongv_q_neg_pair(lo: integer, hi: integer) -> [integer] {
    let (nlo, borrow) = bits.sub(0, arch.ux(lo, 64))
    let nhi0 = arch.usub(0, arch.ux(hi, 64), 64)
    let nhi = arch.usub(nhi0, borrow, 64)
    return [nlo, nhi]
}

function loongv_q_extend(lo: integer, sg: boolean) -> [integer] {
    let l = arch.ux(lo, 64)
    if sg and l < 0 then { return [l, -1] }
    return [l, 0]
}

function loongv_q_mul64(a: integer, sg1: boolean, b: integer, sg2: boolean) -> [integer] {
    let ua = arch.ux(a, 64)
    let ub = arch.ux(b, 64)
    let mutable neg = false
    let mutable ma = ua
    let mutable mb = ub
    if sg1 and ua < 0 then {
        ma = arch.usub(0, ua, 64)
        neg = loongv_notb(neg)
    }
    if sg2 and ub < 0 then {
        mb = arch.usub(0, ub, 64)
        neg = loongv_notb(neg)
    }
    let (lo, hi) = bits.mul(ma, mb)
    if neg then {
        return loongv_q_neg_pair(lo, hi)
    }
    return [lo, hi]
}

function loongv_q_add(a: [integer], b: [integer], sub: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mut_i = 0
    let mutable i = 0
    while i + 1 < a.length() and i + 1 < b.length() {
        let mut_pa = loongv_q_add_pair(a[i], a[i + 1], b[i], b[i + 1])
        let mutable p = mut_pa
        if sub then { p = loongv_q_sub_pair(a[i], a[i + 1], b[i], b[i + 1]) }
        out.push(p[0])
        out.push(p[1])
        i += 2
    }
    return out
}

function loongv_q_evenodd(a: [integer], b: [integer], op: integer, sg1: boolean, sg2: boolean, odd: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    if odd then { i = 1 }
    while i < a.length() and i < b.length() {
        let av = arch.ux(a[i], 64)
        let bv = arch.ux(b[i], 64)
        let mutable p: [integer] = []
        if op == LOONGV_BIN_MUL then {
            p = loongv_q_mul64(av, sg1, bv, sg2)
        } else {
            let ea = loongv_q_extend(av, sg1)
            let eb = loongv_q_extend(bv, sg2)
            if op == LOONGV_BIN_SUB then {
                p = loongv_q_sub_pair(ea[0], ea[1], eb[0], eb[1])
            } else {
                p = loongv_q_add_pair(ea[0], ea[1], eb[0], eb[1])
            }
        }
        out.push(p[0])
        out.push(p[1])
        i += 2
    }
    return out
}

function loongv_q_madd_evenodd(acc: [integer], b: [integer], c: [integer], sg1: boolean, sg2: boolean, even: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mutable k = 0
    let mutable i = 0
    if loongv_notb(even) then { i = 1 }
    while i < b.length() and i < c.length() and 2 * k + 1 < acc.length() {
        let p = loongv_q_mul64(arch.ux(b[i], 64), sg1, arch.ux(c[i], 64), sg2)
        let r = loongv_q_add_pair(acc[2 * k], acc[2 * k + 1], p[0], p[1])
        out.push(r[0])
        out.push(r[1])
        k += 1
        i += 2
    }
    return out
}

function loongv_q_haddw(a: [integer], b: [integer], sg: boolean, sub: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mut_i = 1
    let mut_ia = 1
    let mut_ib = 0
    let mutable i = 1
    while i < a.length() and (i - 1) < b.length() {
        let ea = loongv_q_extend(arch.ux(a[i], 64), sg)
        let eb = loongv_q_extend(arch.ux(b[i - 1], 64), sg)
        let mut_pa = loongv_q_add_pair(ea[0], ea[1], eb[0], eb[1])
        let mutable p = mut_pa
        if sub then { p = loongv_q_sub_pair(ea[0], ea[1], eb[0], eb[1]) }
        out.push(p[0])
        out.push(p[1])
        i += 2
    }
    return out
}

function loongv_q_extwiden(a: [integer], sg: boolean, high: boolean) -> [integer] {
    // Input is a list of d lanes in flattened 128-bit q form?  It holds two
    // d lanes per 128-bit block; select the low or high dword of each block
    // and widen it to a q lane (two limbs).
    let mutable out: [integer] = []
    let mut_i = 0
    let mutable blk = 0
    while 2 * blk + 1 < a.length() {
        let mutable idx = 2 * blk
        if high then { idx = 2 * blk + 1 }
        let p = loongv_q_extend(arch.ux(a[idx], 64), sg)
        out.push(p[0])
        out.push(p[1])
        blk += 1
    }
    return out
}

function loongv_q_narrow_lane(lo: integer, hi: integer, s: integer, out_sg: boolean, kind: integer) -> integer {
    let arith = kind == 0 or kind == 1 or kind == 4 or kind == 5
    let rounding = kind == 1 or kind == 3 or kind == 5 or kind == 7
    let saturating = kind >= 4
    let mutable l = arch.ux(lo, 64)
    let mutable h = arch.ux(hi, 64)
    // Optional rounding: add 2^(s-1) to the 128-bit value first.
    if rounding and s > 0 then {
        let half_lo = arch.ushl(1, s - 1, 64)
        let mutable half_hi = 0
        if s - 1 >= 64 then { half_hi = arch.ushl(1, s - 65, 64) }
        let pair = loongv_q_add_pair(l, h, half_lo, half_hi)
        l = pair[0]
        h = pair[1]
    }
    let mutable rlo = 0
    let mutable rhi = 0
    if s <= 0 then {
        rlo = l
        rhi = h
    } else if s < 64 then {
        if arith then {
            rlo = arch.ushr(l, s, 64) | arch.ushl(h, 64 - s, 64)
            rhi = arch.sar(h, s, 64)
        } else {
            rlo = arch.ushr(l, s, 64) | arch.ushl(h, 64 - s, 64)
            rhi = arch.ushr(h, s, 64)
        }
    } else if s < 128 then {
        let t = s - 64
        if arith then {
            let mutable msign = 0
            if h < 0 then { msign = -1 }
            let sign_hi = msign
            if t == 0 then {
                rlo = h
            } else {
                rlo = arch.sar(h, t, 64)
            }
            rhi = sign_hi
        } else {
            if t == 0 then {
                rlo = h
            } else {
                rlo = arch.ushr(h, t, 64)
            }
            rhi = 0
        }
    } else {
        if arith and h < 0 then {
            rlo = -1
            rhi = -1
        } else {
            rlo = 0
            rhi = 0
        }
    }
    if saturating then {
        if out_sg then {
            // signed 128 (rhi:rlo) clamped to signed 64
            if rhi < 0 then {
                // negative: fits iff rhi == -1 and rlo < 0
                if rhi == -1 and rlo < 0 then {
                    return rlo
                }
                return limits.INTEGER_MIN
            }
            if rhi > 0 then {
                return limits.INTEGER_MAX
            }
            // rhi == 0
            if rlo < 0 then {
                return limits.INTEGER_MAX
            }
            return rlo
        }
        // unsigned 64 saturation
        if arith and rhi < 0 then {
            return 0
        }
        if rhi != 0 then {
            return -1
        }
        return rlo
    }
    return rlo
}

function loongv_q_narrow_imm(a: [integer], b: [integer], imm: integer, out_sg: boolean, kind: integer) -> [integer] {
    let mutable out: [integer] = []
    let lanes_per_half = 2 // limbs per 128-bit q lane
    let blocks = a.length() / lanes_per_half
    let mutable blk = 0
    while blk < blocks {
        let base = blk * lanes_per_half
        out.push(loongv_q_narrow_lane(b[base], b[base + 1], imm & 127, out_sg, kind))
        out.push(loongv_q_narrow_lane(a[base], a[base + 1], imm & 127, out_sg, kind))
        blk += 1
    }
    return out
}

function loongv_q_replve0(a: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i + 1 < a.length() {
        out.push(a[0])
        out.push(a[1])
        i += 2
    }
    return out
}

// ---------------------------------------------------------------------------
// Permutations, shuffles, splat/insert/extract.
// ---------------------------------------------------------------------------
function loongv_perm_pair(a: [integer], b: [integer], w: integer, halves: integer, op: integer) -> [integer] {
    let mutable out: [integer] = []
    let n = a.length()
    let half_lanes = n / halves
    let mutable h = 0
    while h < halves {
        let base = h * half_lanes
        let m = half_lanes
        let mutable j = 0
        if op == LOONGV_PERM_PICKEV then {
            j = 0
            while j < m / 2 {
                out.push(b[base + 2 * j])
                j += 1
            }
            j = 0
            while j < m / 2 {
                out.push(a[base + 2 * j])
                j += 1
            }
        } else if op == LOONGV_PERM_PICKOD then {
            j = 0
            while j < m / 2 {
                out.push(b[base + 2 * j + 1])
                j += 1
            }
            j = 0
            while j < m / 2 {
                out.push(a[base + 2 * j + 1])
                j += 1
            }
        } else if op == LOONGV_PERM_PACKEV then {
            j = 0
            while j < m / 2 {
                out.push(b[base + 2 * j])
                out.push(a[base + 2 * j])
                j += 1
            }
        } else if op == LOONGV_PERM_PACKOD then {
            j = 0
            while j < m / 2 {
                out.push(b[base + 2 * j + 1])
                out.push(a[base + 2 * j + 1])
                j += 1
            }
        } else if op == LOONGV_PERM_ILVL then {
            j = 0
            while j < m / 2 {
                out.push(b[base + j])
                out.push(a[base + j])
                j += 1
            }
        } else if op == LOONGV_PERM_ILVH then {
            j = 0
            while j < m / 2 {
                out.push(b[base + m / 2 + j])
                out.push(a[base + m / 2 + j])
                j += 1
            }
        }
        h += 1
    }
    return out
}

function loongv_shuf_b(a: [integer], b: [integer], c: [integer], halves: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable h = 0
    while h < halves {
        let base = h * 16
        let mutable i = 0
        while i < 16 {
            let idx = c[base + i] & 31
            if idx < 16 then {
                out.push(b[base + idx])
            } else {
                out.push(a[base + idx - 16])
            }
            i += 1
        }
        h += 1
    }
    return out
}

function loongv_shuf4i(a: [integer], imm: integer, w: integer, halves: integer) -> [integer] {
    let mutable out: [integer] = []
    let half_lanes = a.length() / halves
    let blocks = half_lanes / 4
    let mutable h = 0
    while h < halves {
        let mut_blk = 0
        let mutable blk = 0
        while blk < blocks {
            let base = h * half_lanes + blk * 4
            let mutable j = 0
            while j < 4 {
                let sel = (imm >> (2 * j)) & 3
                out.push(a[base + sel])
                j += 1
            }
            blk += 1
        }
        h += 1
    }
    return out
}

function loongv_shuf4i_d(a: [integer], b: [integer], lsx: boolean, imm: integer) -> [integer] {
    let mut_out: [integer] = []
    let mutable out: [integer] = []
    if lsx then {
        let mut_s = 0
        let s0 = imm & 3
        if s0 < 2 then { out.push(a[s0]) } else { out.push(b[s0 - 2]) }
        let s1 = (imm >> 2) & 3
        if s1 < 2 then { out.push(a[s1]) } else { out.push(b[s1 - 2]) }
        return out
    }
    // LASX: per 128-bit lane; bit1/bit3 select a vs b for lanes 0/1.
    let sel0 = imm & 1
    let sel1 = (imm >> 2) & 1
    if (imm & 2) != 0 then { out.push(b[sel0]) } else { out.push(a[sel0]) }
    if (imm & 8) != 0 then { out.push(b[sel1]) } else { out.push(a[sel1]) }
    if (imm & 2) != 0 then { out.push(b[sel0 + 2]) } else { out.push(a[sel0 + 2]) }
    if (imm & 8) != 0 then { out.push(b[sel1 + 2]) } else { out.push(a[sel1 + 2]) }
    return out
}

function loongv_extrins(a: [integer], b: [integer], imm: integer, w: integer, halves: integer) -> [integer] {
    let mutable out: [integer] = []
    let half_lanes = a.length() / halves
    let mut_dest = (imm >> 4) & (half_lanes - 1)
    let mut_src = imm & (half_lanes - 1)
    let mutable h = 0
    while h < halves {
        let base = h * half_lanes
        let mutable j = 0
        while j < half_lanes {
            if j == mut_dest then { out.push(b[base + mut_src]) } else { out.push(a[base + j]) }
            j += 1
        }
        h += 1
    }
    return out
}

function loongv_perm_imm(a: [integer], b: [integer], imm: integer, mode: integer, lsx: boolean) -> [integer] {
    let mutable out: [integer] = []
    if mode == 1 then {
        // vpermi_d (LASX): select four d lanes from a using 2-bit fields.
        let mutable i = 0
        while i < 4 {
            out.push(a[(imm >> (2 * i)) & 3])
            i += 1
        }
        return out
    }
    if mode == 2 then {
        // vpermi_q (LASX): imm[0] picks block in operand selected by imm[1]
        // (1 = a, 0 = b); imm[4]/imm[5] do the same for the upper half.
        let half_len = a.length() / 2
        let mut_src0 = 0
        let blk0 = imm & 1
        if (imm & 2) != 0 then {
            let mutable k = 0
            while k < half_len {
                out.push(a[blk0 * half_len + k])
                k += 1
            }
        } else {
            let mutable k = 0
            while k < half_len {
                out.push(b[blk0 * half_len + k])
                k += 1
            }
        }
        let blk1 = (imm >> 4) & 1
        if (imm & 32) != 0 then {
            let mutable k = 0
            while k < half_len {
                out.push(a[blk1 * half_len + k])
                k += 1
            }
        } else {
            let mutable k = 0
            while k < half_len {
                out.push(b[blk1 * half_len + k])
                k += 1
            }
        }
        return out
    }
    if mode == 3 then {
        // vpermi_w: per 128-bit lane: words 0,1 from b, words 2,3 from a.
        let mutable halves = 2
        if lsx then { halves = 1 }
        let half_lanes = a.length() / halves
        let s0 = imm & 3
        let s1 = (imm >> 2) & 3
        let s2 = (imm >> 4) & 3
        let s3 = (imm >> 6) & 3
        let mutable h = 0
        while h < halves {
            let base = h * half_lanes
            out.push(b[base + s0])
            out.push(b[base + s1])
            out.push(a[base + s2])
            out.push(a[base + s3])
            h += 1
        }
        return out
    }
    if mode == 4 then {
        // vperm_w (LASX): out[i] = a[b[i] mod n]
        let n = a.length()
        let mutable i = 0
        while i < n and i < b.length() {
            let idx = arch.ux(b[i], 32) % n
            out.push(a[idx])
            i += 1
        }
        return out
    }
    return out
}

function loongv_ext2xv(a: [integer], out_w: integer, in_w: integer, sg: boolean) -> [integer] {
    let mutable out: [integer] = []
    let out_count = 256 / out_w
    let mutable i = 0
    while i < out_count and i < a.length() {
        out.push(arch.ux(loongv_ext_lane(a[i], in_w, sg), out_w))
        i += 1
    }
    return out
}

function loongv_repl_lane(a: [integer], idx: integer, mode: integer) -> [integer] {
    // mode 0: whole vector from scalar/imm index; 1: per-128-lane immediate;
    // 2: whole vector lane 0.
    let mutable out: [integer] = []
    let n = a.length()
    if n == 0 then { return out }
    if mode == 0 then {
        let j = arch.ux(idx, 32) % n
        let v = a[j]
        let mutable i = 0
        while i < n {
            out.push(v)
            i += 1
        }
        return out
    }
    if mode == 1 then {
        let halves = 2
        let half_lanes = n / halves
        let j = arch.ux(idx, 32) % half_lanes
        let mutable h = 0
        while h < halves {
            let v = a[h * half_lanes + j]
            let mutable i = 0
            while i < half_lanes {
                out.push(v)
                i += 1
            }
            h += 1
        }
        return out
    }
    let v = a[0]
    let mutable i = 0
    while i < n {
        out.push(v)
        i += 1
    }
    return out
}

function loongv_pickve_i(a: [integer], imm: integer) -> [integer] {
    let n = a.length()
    let mutable out: [integer] = loongv_zeros_i(n)
    if n > 0 then {
        out[0] = a[arch.ux(imm, 32) % n]
    }
    return out
}

function loongv_pickve_f(a: [float], imm: integer) -> [float] {
    let n = a.length()
    let mutable out: [float] = loongv_zeros_f(n)
    if n > 0 then {
        out[0] = a[arch.ux(imm, 32) % n]
    }
    return out
}

function loongv_insve0(a: [integer], b: [integer], imm: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    let n = a.length()
    let idx = arch.ux(imm, 32) % n
    while i < n {
        if i == idx and b.length() > 0 then { out.push(b[0]) } else { out.push(a[i]) }
        i += 1
    }
    return out
}

function loongv_insgr2vr(a: [integer], value: integer, imm: integer, w: integer) -> [integer] {
    let mutable out: [integer] = []
    let n = a.length()
    let idx = arch.ux(imm, 32) % n
    let v = arch.ux(value, w)
    let mutable i = 0
    while i < n {
        if i == idx then { out.push(v) } else { out.push(arch.ux(a[i], w)) }
        i += 1
    }
    return out
}

function loongv_pickve2gr(a: [integer], imm: integer, w: integer, sg: boolean) -> integer {
    let n = a.length()
    let idx = arch.ux(imm, 32) % n
    if sg then {
        return arch.sx(a[idx], w)
    }
    return arch.ux(a[idx], w)
}

function loongv_splat_lanes(value: integer, n: integer, w: integer) -> [integer] {
    let v = arch.ux(value, w)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n {
        out.push(v)
        i += 1
    }
    return out
}

function loongv_repli(value: integer, n: integer, w: integer) -> [integer] {
    let v = arch.sx(value, 10)
    return loongv_splat_lanes(v, n, w)
}

function loongv_mask_result(mask_bits: integer, n_lanes: integer, w: integer) -> [integer] {
    let mutable out: [integer] = loongv_zeros_i(n_lanes)
    let out_w_bytes = w / 8
    // Mask bits are stored little-endian in the low bits of the vector.
    let mut_lane = 0
    let bits_per_lane = w
    let mutable k = 0
    while k < n_lanes {
        let shift = k * bits_per_lane
        out[k] = arch.ushr(mask_bits, shift, 64) & bits.mask(w)
        k += 1
    }
    return out
}

// ---------------------------------------------------------------------------
// Floating point lane operations.
// ---------------------------------------------------------------------------
function loongv_fr(x: float, single: boolean) -> float {
    if single then { return arch.f32(x) }
    return x
}

function loongv_fisnan(x: float) -> boolean {
    return loongv_notb(x == x)
}

function loongv_fmax_num(x: float, y: float, single: boolean) -> float {
    if loongv_fisnan(x) and loongv_fisnan(y) then { return math.NAN }
    if loongv_fisnan(x) then { return y }
    if loongv_fisnan(y) then { return x }
    let mutable r = x
    if y > x then { r = y }
    if x == 0.0 and y == 0.0 then {
        if x == y then {
            let xb = arch.fbits(x, single)
            let yb = arch.fbits(y, single)
            let mutable signbit = limits.INTEGER_MIN
            if single then { signbit = 2147483648 }
            let negx = (xb & signbit) != 0
            let negy = (yb & signbit) != 0
            if negx and negy then { r = -0.0 } else { r = 0.0 }
        }
    }
    return loongv_fr(r, single)
}

function loongv_fmin_num(x: float, y: float, single: boolean) -> float {
    if loongv_fisnan(x) and loongv_fisnan(y) then { return math.NAN }
    if loongv_fisnan(x) then { return y }
    if loongv_fisnan(y) then { return x }
    let mutable r = x
    if y < x then { r = y }
    if x == 0.0 and y == 0.0 then {
        if x == y then {
            let xb = arch.fbits(x, single)
            let yb = arch.fbits(y, single)
            let mutable signbit = limits.INTEGER_MIN
            if single then { signbit = 2147483648 }
            let negx = (xb & signbit) != 0
            let negy = (yb & signbit) != 0
            if negx or negy then { r = -0.0 } else { r = 0.0 }
        }
    }
    return loongv_fr(r, single)
}

function loongv_f_bin(a: [float], b: [float], op: integer, single: boolean) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let x = a[i]
        let y = b[i]
        let mutable r = 0.0
        if op == LOONGV_FBIN_ADD then {
            r = arch.f_add(x, y)
        } else if op == LOONGV_FBIN_SUB then {
            r = arch.f_sub(x, y)
        } else if op == LOONGV_FBIN_MUL then {
            r = arch.f_mul(x, y)
        } else if op == LOONGV_FBIN_DIV then {
            r = arch.f_div(x, y)
        } else if op == LOONGV_FBIN_MAX then {
            r = loongv_fmax_num(x, y, single)
        } else if op == LOONGV_FBIN_MIN then {
            r = loongv_fmin_num(x, y, single)
        } else if op == LOONGV_FBIN_MAXA then {
            let ax = math.abs(x)
            let ay = math.abs(y)
            if loongv_fisnan(x) or loongv_fisnan(y) then {
                r = loongv_fmax_num(x, y, single)
            } else if ax > ay then {
                r = x
            } else if ay > ax then {
                r = y
            } else {
                r = loongv_fmax_num(x, y, single)
            }
        } else if op == LOONGV_FBIN_MINA then {
            let ax = math.abs(x)
            let ay = math.abs(y)
            if loongv_fisnan(x) or loongv_fisnan(y) then {
                r = loongv_fmin_num(x, y, single)
            } else if ax < ay then {
                r = x
            } else if ay < ax then {
                r = y
            } else {
                r = loongv_fmin_num(x, y, single)
            }
        }
        out.push(loongv_fr(r, single))
        i += 1
    }
    return out
}

function loongv_f_tern(a: [float], b: [float], c: [float], op: integer, single: boolean) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() and i < b.length() and i < c.length() {
        let p = arch.f_mul(a[i], b[i])
        let mut_r = 0.0
        let mutable r = 0.0
        if op == 1 then {
            r = arch.f_add(p, c[i])
        } else if op == 2 then {
            r = arch.f_sub(p, c[i])
        } else if op == 3 then {
            r = 0.0 - arch.f_add(p, c[i])
        } else {
            r = arch.f_sub(c[i], p)
        }
        out.push(loongv_fr(r, single))
        i += 1
    }
    return out
}

function loongv_f_un(a: [float], op: integer, single: boolean) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        let x = a[i]
        let mutable r = 0.0
        if op == LOONGV_FUN_SQRT then {
            r = math.sqrt(x)
        } else if op == LOONGV_FUN_RSQRT or op == LOONGV_FUN_RSQRTE then {
            r = 1.0 / math.sqrt(x)
        } else if op == LOONGV_FUN_RECIP or op == LOONGV_FUN_RECIPE then {
            r = 1.0 / x
        } else if op == LOONGV_FUN_LOGB then {
            r = loongv_logb_val(x)
        } else if op == LOONGV_FUN_RINT or op == LOONGV_FUN_RNE then {
            r = arch.round1(x, 0)
        } else if op == LOONGV_FUN_FLOOR then {
            r = arch.round1(x, 1)
        } else if op == LOONGV_FUN_CEIL then {
            r = arch.round1(x, 2)
        } else if op == LOONGV_FUN_TRUNC then {
            r = arch.round1(x, 3)
        }
        out.push(loongv_fr(r, single))
        i += 1
    }
    return out
}

function loongv_f_cmp(a: [float], b: [float], pred: integer, single: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mut_w = 64
    let mutable w = mut_w
    if single then { w = 32 }
    let mask = bits.mask(w)
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let x = a[i]
        let y = b[i]
        let un = loongv_fisnan(x) or loongv_fisnan(y)
        let ord = loongv_notb(un)
        let eq = ord and x == y
        let lt = ord and x < y
        let le = ord and x <= y
        let ne = ord and x != y
        let mutable hit = false
        if pred == 1 then {
            hit = false
        } else if pred == 2 then {
            hit = eq
        } else if pred == 3 then {
            hit = le
        } else if pred == 4 then {
            hit = lt
        } else if pred == 5 then {
            hit = ne
        } else if pred == 6 then {
            hit = ord
        } else if pred == 7 then {
            hit = un or eq
        } else if pred == 8 then {
            hit = un or le
        } else if pred == 9 then {
            hit = un or lt
        } else if pred == 10 then {
            hit = un
        } else if pred == 11 then {
            hit = un or ne
        }
        if hit then { out.push(mask) } else { out.push(0) }
        i += 1
    }
    return out
}

function loongv_fclass(a: [float], single: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mutable eb = 11
    let mutable qb = 52
    let mutable total_bits = 64
    if single then { eb = 8; qb = 23; total_bits = 32 }
    let expmask = (1 << eb) - 1
    let mutable fracmask = 4503599627370495
    if single then { fracmask = (1 << 23) - 1 }
    let mutable i = 0
    while i < a.length() {
        let raw = arch.fbits(a[i], single)
        let mutable sign = (raw >> 63) & 1
        if single then { sign = (raw >> 31) & 1 }
        // Use logical shifts to avoid sign extension issues.
        let uraw = arch.ux(raw, total_bits)
        let mutable sbit = arch.ushr(uraw, 63, 64)
        let mutable exp = arch.ushr(uraw, 52, 64) & expmask
        if single then {
            sbit = arch.ushr(uraw, 31, 32)
            exp = arch.ushr(uraw, 23, 32) & expmask
        }
        let frac = uraw & fracmask
        let mut_absmask = limits.INTEGER_MAX
        let mutable absmask = mut_absmask
        if single then { absmask = 2147483647 }
        let is_zero = (uraw & absmask) == 0
        let is_inf = exp == expmask and frac == 0
        let is_nan = exp == expmask and frac != 0
        let is_snan = is_nan and (arch.ushr(frac, qb - 1, 64) & 1) == 0
        let is_qnan = is_nan and loongv_notb(is_snan)
        let is_sub = exp == 0 and frac != 0
        let is_norm = exp != 0 and exp != expmask
        let mutable cls = 0
        if is_snan then {
            cls = 1
        } else if is_qnan then {
            cls = 2
        } else if is_inf and sbit == 1 then {
            cls = 4
        } else if is_norm and sbit == 1 then {
            cls = 8
        } else if is_sub and sbit == 1 then {
            cls = 16
        } else if is_zero and sbit == 1 then {
            cls = 32
        } else if is_inf and sbit == 0 then {
            cls = 64
        } else if is_norm and sbit == 0 then {
            cls = 128
        } else if is_sub and sbit == 0 then {
            cls = 256
        } else if is_zero and sbit == 0 then {
            cls = 512
        }
        out.push(cls)
        i += 1
    }
    return out
}

// IEEE binary16 conversion helpers.
function loongv_f16_bits(x: float) -> integer {
    let f = arch.f32(x)
    let bits = arch.ux(arch.f32_bits(f), 32)
    let sign = arch.ushr(bits, 16, 32) & 32768
    let exp = arch.ushr(bits, 23, 32) & 255
    let frac = bits & 8388607
    if exp == 255 then {
        if frac != 0 then { return sign | 32256 }
        return sign | 31744
    }
    if exp == 0 and frac == 0 then {
        return sign
    }
    let e = exp - 127 + 15
    if e >= 31 then {
        return sign | 31744
    }
    if e <= 0 then {
        let shift = 14 - e
        if shift >= 25 then {
            // Even the largest remainder rounds to zero for shift >= 25.
            if shift == 25 then {
                let half = arch.ushl(1, shift - 1, 64)
                if frac == half then { return sign | 1 }
            }
            return sign
        }
        let m = frac | 8388608
        let q = arch.ushr(m, shift, 64)
        let lowmask = arch.ushl(1, shift, 64) - 1
        let rem = m & lowmask
        let half = arch.ushl(1, shift - 1, 64)
        let mutable q2 = q
        if rem > half or (rem == half and (q & 1) == 1) then {
            q2 += 1
        }
        if q2 >= 1024 then {
            return sign | 1024
        }
        return sign | q2
    }
    let mant = frac >> 13
    let rem = frac & 8191
    let mutable mant2 = mant
    let mutable e2 = e
    if rem > 4096 or (rem == 4096 and (mant & 1) == 1) then {
        mant2 += 1
        if mant2 >= 1024 then {
            mant2 = 0
            e2 += 1
        }
    }
    if e2 >= 31 then {
        return sign | 31744
    }
    return sign | (e2 << 10) | mant2
}

function loongv_f16_to_f32(bits_in: integer) -> float {
    let b = bits_in & 65535
    let sign = arch.ushr(b, 15, 16) & 1
    let exp = arch.ushr(b, 10, 16) & 31
    let frac = b & 1023
    let mutable out = 0
    if exp == 0 then {
        if frac == 0 then {
            out = arch.ushl(sign, 31, 32)
        } else {
            let mutable e = -14
            let mutable m = frac
            while (m & 1024) == 0 {
                m = m << 1
                e -= 1
            }
            m = m & 1023
            out = arch.ushl(sign, 31, 32) | arch.ushl(e + 127, 23, 32) | arch.ushl(m, 13, 32)
        }
    } else if exp == 31 then {
        out = arch.ushl(sign, 31, 32) | arch.ushl(255, 23, 32) | arch.ushl(frac, 13, 32)
    } else {
        out = arch.ushl(sign, 31, 32) | arch.ushl(exp - 15 + 127, 23, 32) | arch.ushl(frac, 13, 32)
    }
    return arch.f32_of_bits(out)
}

// ---------------------------------------------------------------------------
// Memory, vldi and vldrepl helpers.
// ---------------------------------------------------------------------------
function loongv_load_bytes(mem: [integer], pos: integer, nbytes: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < nbytes {
        let idx = pos + i
        if idx >= 0 and idx < mem.length() then {
            out.push(arch.ux(mem[idx], 8))
        } else {
            out.push(0)
        }
        i += 1
    }
    return out
}

function loongv_store_vec(a: [integer], mutable mem: [integer], pos: integer, vecbits: integer) -> unit {
    let n = a.length()
    if n == 0 then { return }
    let total_bytes = vecbits / 8
    let lane_bytes = total_bytes / n
    let mutable i = 0
    while i < n {
        arch.r2_mem_write(mem, pos + i * lane_bytes, lane_bytes, a[i])
        i += 1
    }
    return
}

function loongv_load_repl(mem: [integer], pos: integer, imm: integer, w: integer, vecbits: integer) -> [integer] {
    let nb = w / 8
    let v = arch.ux(arch.r2_mem_read(mem, pos + imm, nb), w)
    let n = vecbits / w
    return loongv_splat_lanes(v, n, w)
}

function loongv_store_elm(a: [integer], mutable mem: [integer], pos: integer, imm: integer, lane_idx: integer, w: integer) -> unit {
    let n = a.length()
    if n == 0 then { return }
    let idx = arch.ux(lane_idx, 32) % n
    arch.r2_mem_write(mem, pos + imm, w / 8, a[idx])
    return
}

function loongv_repeat_low(pat: integer, bits: integer) -> integer {
    let mutable out = 0
    let nbytes = bits / 8
    let nb = 8
    let mutable k = 0
    while k < nbytes {
        out = out | arch.ushl(pat & 255, 8 * k, 64)
        k += 1
    }
    return out
}

function loongv_repeat_u16(pat: integer, bits: integer) -> integer {
    let mutable out = 0
    let n = bits / 16
    let mutable k = 0
    while k < n {
        out = out | arch.ushl(pat & 65535, 16 * k, 64)
        k += 1
    }
    return out
}

function loongv_repeat_u32(pat: integer, bits: integer) -> integer {
    let mutable out = 0
    let n = bits / 32
    let mutable k = 0
    while k < n {
        out = out | arch.ushl(pat & 4294967295, 32 * k, 64)
        k += 1
    }
    return out
}

function loongv_expand_u8(imm: integer) -> integer {
    let mutable v = arch.ux(imm, 8)
    v = (v | arch.ushl(v, 28, 64)) & 64424509455
    v = (v | arch.ushl(v, 14, 64)) & 844437815230467
    v = (v | arch.ushl(v, 7, 64)) & 72340172838076673
    v = arch.umul(v, 255, 64)
    return v
}

function loongv_fp32_imm(imm: integer) -> integer {
    let i = imm
    let s1 = ((i & 128) << 24) & 4294967295
    let s2 = (((i ^ -1) & 64) << 24) & 4294967295
    let s3 = arch.ushl((((i & 64) >> 6) * 31), 25, 32)
    let s4 = arch.ushl((i & 63), 19, 32)
    return (s1 | s2 | s3 | s4) & 4294967295
}

function loongv_fp64_imm(imm: integer) -> integer {
    let i = imm
    let s1 = ((i & 128) << 24) & 4294967295
    let s2 = (((i ^ -1) & 64) << 24) & 4294967295
    let s3 = arch.ushl((((i & 64) >> 6) * 255), 22, 32)
    let s4 = arch.ushl((i & 63), 16, 32)
    let inner = s1 | s2 | s3 | s4
    return arch.ushl(inner, 32, 64)
}

function loongv_vldi_limb(imm: integer) -> integer {
    let imm8 = imm & 255
    let imm10 = imm & 1023
    let mutable r = 0
    if (imm & 4096) == 0 then {
        let kind = (imm >> 10) & 3
        if kind == 0 then {
            r = loongv_repeat_low(imm8, 64)
        } else if kind == 1 then {
            r = loongv_repeat_u16(arch.sx(imm10, 10), 64)
        } else if kind == 2 then {
            r = loongv_repeat_u32(arch.sx(imm10, 10), 64)
        } else {
            r = arch.sx(imm10, 10)
        }
    } else {
        let sel = (imm >> 8) & 15
        if sel <= 3 then {
            let lane = arch.ushl(imm8, 8 * sel, 32)
            r = loongv_repeat_u32(lane, 64)
        } else if sel <= 5 then {
            let lane = arch.ushl(imm8, 8 * (sel & 1), 16)
            r = loongv_repeat_u16(lane, 64)
        } else if sel == 6 then {
            r = loongv_repeat_u32((imm8 << 8) | 255, 64)
        } else if sel == 7 then {
            r = loongv_repeat_u32((imm8 << 16) | 65535, 64)
        } else if sel == 8 then {
            r = loongv_repeat_low(imm8, 64)
        } else if sel == 9 then {
            r = loongv_expand_u8(imm8)
        } else if sel == 10 then {
            r = loongv_repeat_u32(loongv_fp32_imm(imm), 64)
        } else if sel == 11 then {
            // from_array([fp32_imm(I), 0]) has low 32 = fp32_imm, high 32 = 0.
            r = arch.ux(loongv_fp32_imm(imm), 32)
        } else if sel == 12 then {
            r = loongv_fp64_imm(imm)
        }
    }
    return r
}

function loongv_vldi(imm: integer, vecbits: integer) -> [integer] {
    let limb = loongv_vldi_limb(imm)
    let nbytes = vecbits / 8
    let mut_out: [integer] = []
    let mutable out: [integer] = []
    let mutable k = 0
    while k < nbytes {
        let sh = 8 * (k % 8)
        out.push(arch.ushr(limb, sh, 64) & 255)
        k += 1
    }
    return out
}

function loongv_vpickev2gr_i(a: [integer], imm: integer, w: integer, sg: boolean) -> integer {
    return loongv_pickve2gr(a, imm, w, sg)
}

// ---------------------------------------------------------------------------
// Additional operation helpers (shuffles, barriers, conversions, scalars).
// ---------------------------------------------------------------------------
function loongv_logb_val(x: float) -> float {
    if loongv_fisnan(x) then { return x }
    let ax = math.abs(x)
    if ax == 0.0 then { return -math.INFINITY }
    if ax == math.INFINITY then { return math.INFINITY }
    if loongv_fisnan(ax) then { return ax }
    return math.floor(math.log2(ax))
}

function loongv_shuf_lanes(index_v: [integer], dx: [integer], dy: [integer], w: integer, halves: integer) -> [integer] {
    let mutable out: [integer] = []
    let half_lanes = index_v.length() / halves
    let selmask = 2 * half_lanes - 1
    let mutable h = 0
    while h < halves {
        let base = h * half_lanes
        let mutable j = 0
        while j < half_lanes {
            let idx = arch.ux(index_v[base + j], w) & selmask
            if idx < half_lanes then {
                out.push(arch.ux(dy[base + idx], w))
            } else {
                out.push(arch.ux(dx[base + idx - half_lanes], w))
            }
            j += 1
        }
        h += 1
    }
    return out
}

function loongv_bshift(a: [integer], imm: integer, left: boolean, halves: integer) -> [integer] {
    let mutable out: [integer] = []
    let half_lanes = a.length() / halves
    let sh = imm & 15
    let mutable h = 0
    while h < halves {
        let base = h * half_lanes
        let mutable j = 0
        while j < half_lanes {
            let mutable src = j
            if left then {
                src = j - sh
            } else {
                src = j + sh
            }
            if src >= 0 and src < half_lanes then {
                out.push(arch.ux(a[base + src], 8))
            } else {
                out.push(0)
            }
            j += 1
        }
        h += 1
    }
    return out
}

function loongv_bitsel(a: [integer], b: [integer], c: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() and i < c.length() {
        let av = arch.ux(a[i], 8)
        let bv = arch.ux(b[i], 8)
        let cv = arch.ux(c[i], 8)
        out.push((bv & cv) | (av & (255 ^ cv)))
        i += 1
    }
    return out
}

function loongv_bitseli(a: [integer], b: [integer], imm: integer) -> [integer] {
    let mutable out: [integer] = []
    let im = arch.ux(imm, 8)
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let av = arch.ux(a[i], 8)
        let bv = arch.ux(b[i], 8)
        out.push((av & im) | ((255 ^ av) & bv))
        i += 1
    }
    return out
}

function loongv_frstp(a: [integer], b: [integer], c: [integer], w: integer, halves: integer) -> [integer] {
    let mutable out: [integer] = []
    let mut_i = 0
    let mutable i = 0
    while i < a.length() {
        out.push(arch.ux(a[i], w))
        i += 1
    }
    let lanes_per_half = 128 / w
    let mutable h = 0
    while h < halves {
        let base = h * lanes_per_half
        let mutable found = lanes_per_half
        let mutable j = 0
        while j < lanes_per_half {
            if found == lanes_per_half and arch.sx(b[base + j], w) < 0 then {
                found = j
            }
            j += 1
        }
        let dest = arch.ux(c[base], w) % lanes_per_half
        if base + dest < out.length() then {
            out[base + dest] = arch.ux(found, w)
        }
        h += 1
    }
    return out
}

function loongv_frstp_i(a: [integer], b: [integer], imm: integer, w: integer, halves: integer) -> [integer] {
    let mutable out: [integer] = []
    let mut_i = 0
    let mutable i = 0
    while i < a.length() {
        out.push(arch.ux(a[i], w))
        i += 1
    }
    let lanes_per_half = 128 / w
    let dest = arch.ux(imm, 32) % lanes_per_half
    let mutable h = 0
    while h < halves {
        let base = h * lanes_per_half
        let mutable found = lanes_per_half
        let mutable j = 0
        while j < lanes_per_half {
            if found == lanes_per_half and arch.sx(b[base + j], w) < 0 then {
                found = j
            }
            j += 1
        }
        if dest < lanes_per_half and base + dest < out.length() then {
            out[base + dest] = arch.ux(found, w)
        }
        h += 1
    }
    return out
}

function loongv_mask_lanes(a: [integer], w: integer, kind: integer, halves: integer) -> [integer] {
    let mutable out: [integer] = []
    let lanes_per_half = 128 / w
    let mutable h = 0
    while h < halves {
        let base = h * lanes_per_half
        let mut_bits = 0
        let mutable bits = 0
        let mutable j = 0
        while j < lanes_per_half {
            let val = a[base + j]
            let mutable hit = false
            if kind == 0 then {
                hit = arch.sx(val, w) < 0
            } else if kind == 1 then {
                hit = arch.sx(val, w) >= 0
            } else {
                hit = arch.ux(val, w) != 0
            }
            if hit then {
                bits = bits | arch.ushl(1, j, 64)
            }
            j += 1
        }
        j = 0
        while j < lanes_per_half {
            let shift = j * w
            if shift < lanes_per_half then {
                out.push(arch.ux(arch.ushr(bits, shift, 64), w))
            } else {
                out.push(0)
            }
            j += 1
        }
        h += 1
    }
    return out
}

function loongv_testnz(a: [integer], w: integer, is_zero: boolean, is_v: boolean) -> integer {
    let mutable any_zero = false
    let mutable any_nonzero = false
    let mutable i = 0
    while i < a.length() {
        let v = arch.ux(a[i], w)
        if v == 0 then {
            any_zero = true
        } else {
            any_nonzero = true
        }
        i += 1
    }
    if is_v then {
        if is_zero then {
            if any_nonzero then { return 0 }
            return 1
        }
        if any_nonzero then { return 1 }
        return 0
    }
    if is_zero then {
        if any_zero then { return 1 }
        return 0
    }
    if any_zero then { return 0 }
    return 1
}

function loongv_cast_pad_i(a: [integer], total: integer) -> [integer] {
    let mut_out: [integer] = []
    let mutable out: [integer] = []
    let mut_i = 0
    let mutable i = 0
    while i < total {
        if i < a.length() then {
            out.push(a[i])
        } else {
            out.push(0)
        }
        i += 1
    }
    return out
}

function loongv_cast_pad_f(a: [float], total: integer) -> [float] {
    let mut_out: [float] = []
    let mutable out: [float] = []
    let mut_i = 0
    let mutable i = 0
    while i < total {
        if i < a.length() then {
            out.push(a[i])
        } else {
            out.push(0.0)
        }
        i += 1
    }
    return out
}

function loongv_concat_i(a: [integer], b: [integer]) -> [integer] {
    let mut_out: [integer] = []
    let mutable out: [integer] = []
    let mut_i = 0
    let mutable i = 0
    while i < a.length() {
        out.push(a[i])
        i += 1
    }
    i = 0
    while i < b.length() {
        out.push(b[i])
        i += 1
    }
    return out
}

function loongv_concat_f(a: [float], b: [float]) -> [float] {
    let mut_out: [float] = []
    let mutable out: [float] = []
    let mut_i = 0
    let mutable i = 0
    while i < a.length() {
        out.push(a[i])
        i += 1
    }
    i = 0
    while i < b.length() {
        out.push(b[i])
        i += 1
    }
    return out
}

function loongv_extract_half_i(a: [integer], hi: boolean) -> [integer] {
    let mut_out: [integer] = []
    let mutable out: [integer] = []
    let half = a.length() / 2
    let mut_start = 0
    let mutable start = 0
    if hi then { start = half }
    let mut_i = 0
    let mutable i = 0
    while i < half {
        out.push(a[start + i])
        i += 1
    }
    return out
}

function loongv_extract_half_f(a: [float], hi: boolean) -> [float] {
    let mut_out: [float] = []
    let mutable out: [float] = []
    let half = a.length() / 2
    let mut_start = 0
    let mutable start = 0
    if hi then { start = half }
    let mut_i = 0
    let mutable i = 0
    while i < half {
        out.push(a[start + i])
        i += 1
    }
    return out
}

function loongv_insert_half_i(a: [integer], b: [integer], hi: boolean) -> [integer] {
    let mut_out: [integer] = []
    let mutable out: [integer] = []
    let half = a.length() / 2
    let mut_i = 0
    let mutable i = 0
    if hi then {
        while i < half {
            out.push(a[i])
            i += 1
        }
        i = 0
        while i < b.length() {
            out.push(b[i])
            i += 1
        }
    } else {
        while i < b.length() {
            out.push(b[i])
            i += 1
        }
        i = 0
        while i < half {
            out.push(a[half + i])
            i += 1
        }
    }
    return out
}

function loongv_insert_half_f(a: [float], b: [float], hi: boolean) -> [float] {
    let mut_out: [float] = []
    let mutable out: [float] = []
    let half = a.length() / 2
    let mut_i = 0
    let mutable i = 0
    if hi then {
        while i < half {
            out.push(a[i])
            i += 1
        }
        i = 0
        while i < b.length() {
            out.push(b[i])
            i += 1
        }
    } else {
        while i < b.length() {
            out.push(b[i])
            i += 1
        }
        i = 0
        while i < half {
            out.push(a[half + i])
            i += 1
        }
    }
    return out
}

function loongv_i2f_same(a: [integer], src_w: integer, single: boolean, sg: boolean) -> [float] {
    return arch.r2_conv_i2f(a, src_w, single, sg)
}

function loongv_i2f_half(a: [integer], src_w: integer, sg: boolean, single: boolean, high: boolean) -> [float] {
    let mut_out: [float] = []
    let mutable out: [float] = []
    let lanes_per_half = 128 / src_w
    let blocks = a.length() / lanes_per_half
    let half_count = lanes_per_half / 2
    let mut_i = 0
    let mutable blk = 0
    while blk < blocks {
        let base = blk * lanes_per_half
        let mut_start = base
        let mutable start = base
        if high then { start = base + half_count }
        let mut_j = 0
        let mut_chunk: [integer] = []
        let mutable chunk: [integer] = []
        let mut_k = 0
        let mutable k = 0
        while k < half_count {
            chunk.push(a[start + k])
            k += 1
        }
        let conv = arch.r2_conv_i2f(chunk, src_w, single, sg)
        let mut_m = 0
        let mutable m = 0
        while m < conv.length() {
            out.push(conv[m])
            m += 1
        }
        blk += 1
    }
    return out
}

function loongv_i2f_pair(a: [integer], b: [integer], src_w: integer, sg: boolean, single: boolean) -> [float] {
    let mut_out: [float] = []
    let mutable out: [float] = []
    let lanes_per_half = 128 / src_w
    let blocks = a.length() / lanes_per_half
    let mut_i = 0
    let mutable blk = 0
    while blk < blocks {
        let base = blk * lanes_per_half
        let mut_cb: [integer] = []
        let mutable cb: [integer] = []
        let mut_ca: [integer] = []
        let mutable ca: [integer] = []
        let mut_j = 0
        let mutable j = 0
        while j < lanes_per_half {
            ca.push(a[base + j])
            cb.push(b[base + j])
            j += 1
        }
        let convb = arch.r2_conv_i2f(cb, src_w, single, sg)
        let conva = arch.r2_conv_i2f(ca, src_w, single, sg)
        j = 0
        while j < convb.length() {
            out.push(convb[j])
            j += 1
        }
        j = 0
        while j < conva.length() {
            out.push(conva[j])
            j += 1
        }
        blk += 1
    }
    return out
}

function loongv_f2i_same(a: [float], dst_w: integer, unsigned: boolean, mode: integer) -> [integer] {
    return arch.r2_f2i_in(a, a.length(), dst_w, unsigned, mode)
}

function loongv_f2i_pair(a: [float], b: [float], dst_w: integer, unsigned: boolean, mode: integer) -> [integer] {
    let mut_out: [integer] = []
    let mutable out: [integer] = []
    let in_w = 64
    let lanes_per_half = 128 / in_w
    let blocks = a.length() / lanes_per_half
    let mut_i = 0
    let mutable blk = 0
    while blk < blocks {
        let base = blk * lanes_per_half
        let mut_cb: [float] = []
        let mutable cb: [float] = []
        let mut_ca: [float] = []
        let mutable ca: [float] = []
        let mut_j = 0
        let mutable j = 0
        while j < lanes_per_half {
            ca.push(a[base + j])
            cb.push(b[base + j])
            j += 1
        }
        let convb = arch.r2_f2i_in(cb, lanes_per_half, dst_w, unsigned, mode)
        let conva = arch.r2_f2i_in(ca, lanes_per_half, dst_w, unsigned, mode)
        j = 0
        while j < convb.length() {
            out.push(convb[j])
            j += 1
        }
        j = 0
        while j < conva.length() {
            out.push(conva[j])
            j += 1
        }
        blk += 1
    }
    return out
}

function loongv_f2i_half(a: [float], dst_w: integer, unsigned: boolean, mode: integer, high: boolean) -> [integer] {
    let mut_out: [integer] = []
    let mutable out: [integer] = []
    let in_w = 32
    let lanes_per_half = 128 / in_w
    let blocks = a.length() / lanes_per_half
    let half_count = lanes_per_half / 2
    let mut_i = 0
    let mutable blk = 0
    while blk < blocks {
        let base = blk * lanes_per_half
        let mut_start = base
        let mutable start = base
        if high then { start = base + half_count }
        let mut_chunk: [float] = []
        let mutable chunk: [float] = []
        let mut_j = 0
        let mutable j = 0
        while j < half_count {
            chunk.push(a[start + j])
            j += 1
        }
        let conv = arch.r2_f2i_in(chunk, half_count, dst_w, unsigned, mode)
        j = 0
        while j < conv.length() {
            out.push(conv[j])
            j += 1
        }
        blk += 1
    }
    return out
}

function loongv_fcvt_h_s(a: [float], b: [float], halves: integer) -> [integer] {
    let mut_out: [integer] = []
    let mutable out: [integer] = []
    let lanes_per_half = 4
    let blocks = a.length() / lanes_per_half
    let mut_i = 0
    let mutable blk = 0
    while blk < blocks {
        let base = blk * lanes_per_half
        let mut_j = 0
        let mutable j = 0
        while j < lanes_per_half {
            out.push(loongv_f16_bits(b[base + j]))
            j += 1
        }
        j = 0
        while j < lanes_per_half {
            out.push(loongv_f16_bits(a[base + j]))
            j += 1
        }
        blk += 1
    }
    return out
}

function loongv_fcvt_s_d(a: [float], b: [float], halves: integer) -> [float] {
    let mut_out: [float] = []
    let mutable out: [float] = []
    let lanes_per_half = 2
    let blocks = a.length() / lanes_per_half
    let mut_i = 0
    let mutable blk = 0
    while blk < blocks {
        let base = blk * lanes_per_half
        let mut_j = 0
        let mutable j = 0
        while j < lanes_per_half {
            out.push(arch.f32(b[base + j]))
            j += 1
        }
        j = 0
        while j < lanes_per_half {
            out.push(arch.f32(a[base + j]))
            j += 1
        }
        blk += 1
    }
    return out
}

function loongv_fcvt_f16_half(a: [integer], high: boolean) -> [float] {
    let mut_out: [float] = []
    let mutable out: [float] = []
    let lanes_per_half = 8
    let blocks = a.length() / lanes_per_half
    let half_count = 4
    let mut_i = 0
    let mutable blk = 0
    while blk < blocks {
        let base = blk * lanes_per_half
        let mut_start = base
        let mutable start = base
        if high then { start = base + half_count }
        let mut_j = 0
        let mutable j = 0
        while j < half_count {
            out.push(loongv_f16_to_f32(arch.ux(a[start + j], 16)))
            j += 1
        }
        blk += 1
    }
    return out
}

function loongv_fcvt_f64_from_f32_half(a: [float], high: boolean) -> [float] {
    let mut_out: [float] = []
    let mutable out: [float] = []
    let lanes_per_half = 4
    let blocks = a.length() / lanes_per_half
    let half_count = 2
    let mut_i = 0
    let mutable blk = 0
    while blk < blocks {
        let base = blk * lanes_per_half
        let mut_start = base
        let mutable start = base
        if high then { start = base + half_count }
        let mut_j = 0
        let mutable j = 0
        while j < half_count {
            out.push(a[start + j])
            j += 1
        }
        blk += 1
    }
    return out
}

function loongv_crc_step(crc: integer, value: integer, nbytes: integer, poly: integer) -> integer {
    let mut_c = arch.ux(crc, 32)
    let mutable c = mut_c
    let mutable i = 0
    while i < nbytes {
        let b = arch.ushr(value, 8 * i, 64) & 255
        c = arch.ux(c ^ b, 32)
        let mut_k = 0
        let mutable k = 0
        while k < 8 {
            let mut_next = arch.ushr(c, 1, 32)
            let mutable nxt = mut_next
            if (c & 1) == 1 then {
                nxt = nxt ^ poly
            }
            c = arch.ux(nxt, 32)
            k += 1
        }
        i += 1
    }
    return arch.ux(c, 32)
}
// === GENERATED WRAPPERS BEGIN ===
function loongv_lasx_cast_128(a: [integer]) -> [integer] {
    return loongv_cast_pad_i(a, 32)
}
function loongv_lasx_cast_128_d(a: [float]) -> [float] {
    return loongv_cast_pad_f(a, 4)
}
function loongv_lasx_cast_128_s(a: [float]) -> [float] {
    return loongv_cast_pad_f(a, 8)
}
function loongv_lasx_concat_128(a: [integer], b: [integer]) -> [integer] {
    return loongv_concat_i(a, b)
}
function loongv_lasx_concat_128_d(a: [float], b: [float]) -> [float] {
    return loongv_concat_f(a, b)
}
function loongv_lasx_concat_128_s(a: [float], b: [float]) -> [float] {
    return loongv_concat_f(a, b)
}
function loongv_lasx_extract_128_hi(a: [integer]) -> [integer] {
    return loongv_extract_half_i(a, true)
}
function loongv_lasx_extract_128_hi_d(a: [float]) -> [float] {
    return loongv_extract_half_f(a, true)
}
function loongv_lasx_extract_128_hi_s(a: [float]) -> [float] {
    return loongv_extract_half_f(a, true)
}
function loongv_lasx_extract_128_lo(a: [integer]) -> [integer] {
    return loongv_extract_half_i(a, false)
}
function loongv_lasx_extract_128_lo_d(a: [float]) -> [float] {
    return loongv_extract_half_f(a, false)
}
function loongv_lasx_extract_128_lo_s(a: [float]) -> [float] {
    return loongv_extract_half_f(a, false)
}
function loongv_lasx_insert_128_hi(a: [integer], b: [integer]) -> [integer] {
    return loongv_insert_half_i(a, b, true)
}
function loongv_lasx_insert_128_hi_d(a: [float], b: [float]) -> [float] {
    return loongv_insert_half_f(a, b, true)
}
function loongv_lasx_insert_128_hi_s(a: [float], b: [float]) -> [float] {
    return loongv_insert_half_f(a, b, true)
}
function loongv_lasx_insert_128_lo(a: [integer], b: [integer]) -> [integer] {
    return loongv_insert_half_i(a, b, false)
}
function loongv_lasx_insert_128_lo_d(a: [float], b: [float]) -> [float] {
    return loongv_insert_half_f(a, b, false)
}
function loongv_lasx_insert_128_lo_s(a: [float], b: [float]) -> [float] {
    return loongv_insert_half_f(a, b, false)
}
function loongv_lasx_vext2xv_d_b(a: [integer]) -> [integer] {
    return loongv_ext2xv(a, 64, 8, true)
}
function loongv_lasx_vext2xv_d_h(a: [integer]) -> [integer] {
    return loongv_ext2xv(a, 64, 16, true)
}
function loongv_lasx_vext2xv_d_w(a: [integer]) -> [integer] {
    return loongv_ext2xv(a, 64, 32, true)
}
function loongv_lasx_vext2xv_du_bu(a: [integer]) -> [integer] {
    return loongv_ext2xv(a, 64, 8, false)
}
function loongv_lasx_vext2xv_du_hu(a: [integer]) -> [integer] {
    return loongv_ext2xv(a, 64, 16, false)
}
function loongv_lasx_vext2xv_du_wu(a: [integer]) -> [integer] {
    return loongv_ext2xv(a, 64, 32, false)
}
function loongv_lasx_vext2xv_h_b(a: [integer]) -> [integer] {
    return loongv_ext2xv(a, 16, 8, true)
}
function loongv_lasx_vext2xv_hu_bu(a: [integer]) -> [integer] {
    return loongv_ext2xv(a, 16, 8, false)
}
function loongv_lasx_vext2xv_w_b(a: [integer]) -> [integer] {
    return loongv_ext2xv(a, 32, 8, true)
}
function loongv_lasx_vext2xv_w_h(a: [integer]) -> [integer] {
    return loongv_ext2xv(a, 32, 16, true)
}
function loongv_lasx_vext2xv_wu_bu(a: [integer]) -> [integer] {
    return loongv_ext2xv(a, 32, 8, false)
}
function loongv_lasx_vext2xv_wu_hu(a: [integer]) -> [integer] {
    return loongv_ext2xv(a, 32, 16, false)
}
function loongv_lasx_xbnz_b(a: [integer]) -> integer {
    return loongv_testnz(a, 8, false, false)
}
function loongv_lasx_xbnz_d(a: [integer]) -> integer {
    return loongv_testnz(a, 64, false, false)
}
function loongv_lasx_xbnz_h(a: [integer]) -> integer {
    return loongv_testnz(a, 16, false, false)
}
function loongv_lasx_xbnz_v(a: [integer]) -> integer {
    return loongv_testnz(a, 8, false, true)
}
function loongv_lasx_xbnz_w(a: [integer]) -> integer {
    return loongv_testnz(a, 32, false, false)
}
function loongv_lasx_xbz_b(a: [integer]) -> integer {
    return loongv_testnz(a, 8, true, false)
}
function loongv_lasx_xbz_d(a: [integer]) -> integer {
    return loongv_testnz(a, 64, true, false)
}
function loongv_lasx_xbz_h(a: [integer]) -> integer {
    return loongv_testnz(a, 16, true, false)
}
function loongv_lasx_xbz_v(a: [integer]) -> integer {
    return loongv_testnz(a, 8, true, true)
}
function loongv_lasx_xbz_w(a: [integer]) -> integer {
    return loongv_testnz(a, 32, true, false)
}
function loongv_lasx_xvabsd_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ABSD, 8, true)
}
function loongv_lasx_xvabsd_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ABSD, 8, false)
}
function loongv_lasx_xvabsd_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ABSD, 64, true)
}
function loongv_lasx_xvabsd_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ABSD, 64, false)
}
function loongv_lasx_xvabsd_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ABSD, 16, true)
}
function loongv_lasx_xvabsd_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ABSD, 16, false)
}
function loongv_lasx_xvabsd_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ABSD, 32, true)
}
function loongv_lasx_xvabsd_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ABSD, 32, false)
}
function loongv_lasx_xvadd_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ADD, 8, true)
}
function loongv_lasx_xvadd_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ADD, 64, true)
}
function loongv_lasx_xvadd_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ADD, 16, true)
}
function loongv_lasx_xvadd_q(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_add(a, b, false)
}
function loongv_lasx_xvadd_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ADD, 32, true)
}
function loongv_lasx_xvadda_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ADDA, 8, true)
}
function loongv_lasx_xvadda_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ADDA, 64, true)
}
function loongv_lasx_xvadda_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ADDA, 16, true)
}
function loongv_lasx_xvadda_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ADDA, 32, true)
}
function loongv_lasx_xvaddi_bu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_ADDI, 8, false)
}
function loongv_lasx_xvaddi_du(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_ADDI, 64, false)
}
function loongv_lasx_xvaddi_hu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_ADDI, 16, false)
}
function loongv_lasx_xvaddi_wu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_ADDI, 32, false)
}
function loongv_lasx_xvaddwev_d_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 64, 32, true, true, false)
}
function loongv_lasx_xvaddwev_d_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 64, 32, false, false, false)
}
function loongv_lasx_xvaddwev_d_wu_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 64, 32, false, true, false)
}
function loongv_lasx_xvaddwev_h_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 16, 8, true, true, false)
}
function loongv_lasx_xvaddwev_h_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 16, 8, false, false, false)
}
function loongv_lasx_xvaddwev_h_bu_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 16, 8, false, true, false)
}
function loongv_lasx_xvaddwev_q_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_ADD, true, true, false)
}
function loongv_lasx_xvaddwev_q_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_ADD, false, false, false)
}
function loongv_lasx_xvaddwev_q_du_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_ADD, false, true, false)
}
function loongv_lasx_xvaddwev_w_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 32, 16, true, true, false)
}
function loongv_lasx_xvaddwev_w_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 32, 16, false, false, false)
}
function loongv_lasx_xvaddwev_w_hu_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 32, 16, false, true, false)
}
function loongv_lasx_xvaddwod_d_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 64, 32, true, true, true)
}
function loongv_lasx_xvaddwod_d_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 64, 32, false, false, true)
}
function loongv_lasx_xvaddwod_d_wu_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 64, 32, false, true, true)
}
function loongv_lasx_xvaddwod_h_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 16, 8, true, true, true)
}
function loongv_lasx_xvaddwod_h_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 16, 8, false, false, true)
}
function loongv_lasx_xvaddwod_h_bu_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 16, 8, false, true, true)
}
function loongv_lasx_xvaddwod_q_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_ADD, true, true, true)
}
function loongv_lasx_xvaddwod_q_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_ADD, false, false, true)
}
function loongv_lasx_xvaddwod_q_du_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_ADD, false, true, true)
}
function loongv_lasx_xvaddwod_w_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 32, 16, true, true, true)
}
function loongv_lasx_xvaddwod_w_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 32, 16, false, false, true)
}
function loongv_lasx_xvaddwod_w_hu_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 32, 16, false, true, true)
}
function loongv_lasx_xvand_v(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AND, 8, false)
}
function loongv_lasx_xvandi_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_ANDI, 8, false)
}
function loongv_lasx_xvandn_v(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ANDN, 8, false)
}
function loongv_lasx_xvavg_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVG, 8, true)
}
function loongv_lasx_xvavg_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVG, 8, false)
}
function loongv_lasx_xvavg_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVG, 64, true)
}
function loongv_lasx_xvavg_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVG, 64, false)
}
function loongv_lasx_xvavg_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVG, 16, true)
}
function loongv_lasx_xvavg_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVG, 16, false)
}
function loongv_lasx_xvavg_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVG, 32, true)
}
function loongv_lasx_xvavg_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVG, 32, false)
}
function loongv_lasx_xvavgr_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVGR, 8, true)
}
function loongv_lasx_xvavgr_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVGR, 8, false)
}
function loongv_lasx_xvavgr_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVGR, 64, true)
}
function loongv_lasx_xvavgr_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVGR, 64, false)
}
function loongv_lasx_xvavgr_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVGR, 16, true)
}
function loongv_lasx_xvavgr_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVGR, 16, false)
}
function loongv_lasx_xvavgr_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVGR, 32, true)
}
function loongv_lasx_xvavgr_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVGR, 32, false)
}
function loongv_lasx_xvbitclr_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITCLR, 8, true)
}
function loongv_lasx_xvbitclr_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITCLR, 64, true)
}
function loongv_lasx_xvbitclr_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITCLR, 16, true)
}
function loongv_lasx_xvbitclr_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITCLR, 32, true)
}
function loongv_lasx_xvbitclri_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITCLR, 8, true)
}
function loongv_lasx_xvbitclri_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITCLR, 64, true)
}
function loongv_lasx_xvbitclri_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITCLR, 16, true)
}
function loongv_lasx_xvbitclri_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITCLR, 32, true)
}
function loongv_lasx_xvbitrev_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITREV, 8, true)
}
function loongv_lasx_xvbitrev_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITREV, 64, true)
}
function loongv_lasx_xvbitrev_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITREV, 16, true)
}
function loongv_lasx_xvbitrev_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITREV, 32, true)
}
function loongv_lasx_xvbitrevi_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITREV, 8, true)
}
function loongv_lasx_xvbitrevi_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITREV, 64, true)
}
function loongv_lasx_xvbitrevi_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITREV, 16, true)
}
function loongv_lasx_xvbitrevi_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITREV, 32, true)
}
function loongv_lasx_xvbitsel_v(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_bitsel(a, b, c)
}
function loongv_lasx_xvbitseli_b(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_bitseli(a, b, imm)
}
function loongv_lasx_xvbitset_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITSET, 8, true)
}
function loongv_lasx_xvbitset_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITSET, 64, true)
}
function loongv_lasx_xvbitset_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITSET, 16, true)
}
function loongv_lasx_xvbitset_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITSET, 32, true)
}
function loongv_lasx_xvbitseti_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITSET, 8, true)
}
function loongv_lasx_xvbitseti_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITSET, 64, true)
}
function loongv_lasx_xvbitseti_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITSET, 16, true)
}
function loongv_lasx_xvbitseti_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITSET, 32, true)
}
function loongv_lasx_xvbsll_v(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_bshift(a, imm, true, 2)
}
function loongv_lasx_xvbsrl_v(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_bshift(a, imm, false, 2)
}
function loongv_lasx_xvclo_b(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_CLO, 8, true)
}
function loongv_lasx_xvclo_d(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_CLO, 64, true)
}
function loongv_lasx_xvclo_h(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_CLO, 16, true)
}
function loongv_lasx_xvclo_w(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_CLO, 32, true)
}
function loongv_lasx_xvclz_b(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_CLZ, 8, true)
}
function loongv_lasx_xvclz_d(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_CLZ, 64, true)
}
function loongv_lasx_xvclz_h(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_CLZ, 16, true)
}
function loongv_lasx_xvclz_w(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_CLZ, 32, true)
}
function loongv_lasx_xvdiv_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_DIV, 8, true)
}
function loongv_lasx_xvdiv_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_DIV, 8, false)
}
function loongv_lasx_xvdiv_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_DIV, 64, true)
}
function loongv_lasx_xvdiv_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_DIV, 64, false)
}
function loongv_lasx_xvdiv_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_DIV, 16, true)
}
function loongv_lasx_xvdiv_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_DIV, 16, false)
}
function loongv_lasx_xvdiv_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_DIV, 32, true)
}
function loongv_lasx_xvdiv_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_DIV, 32, false)
}
function loongv_lasx_xvexth_d_w(a: [integer]) -> [integer] {
    return loongv_extwiden(a, 64, 32, true, true, false, 0)
}
function loongv_lasx_xvexth_du_wu(a: [integer]) -> [integer] {
    return loongv_extwiden(a, 64, 32, false, true, false, 0)
}
function loongv_lasx_xvexth_h_b(a: [integer]) -> [integer] {
    return loongv_extwiden(a, 16, 8, true, true, false, 0)
}
function loongv_lasx_xvexth_hu_bu(a: [integer]) -> [integer] {
    return loongv_extwiden(a, 16, 8, false, true, false, 0)
}
function loongv_lasx_xvexth_q_d(a: [integer]) -> [integer] {
    return loongv_q_extwiden(a, true, true)
}
function loongv_lasx_xvexth_qu_du(a: [integer]) -> [integer] {
    return loongv_q_extwiden(a, false, true)
}
function loongv_lasx_xvexth_w_h(a: [integer]) -> [integer] {
    return loongv_extwiden(a, 32, 16, true, true, false, 0)
}
function loongv_lasx_xvexth_wu_hu(a: [integer]) -> [integer] {
    return loongv_extwiden(a, 32, 16, false, true, false, 0)
}
function loongv_lasx_xvextl_q_d(a: [integer]) -> [integer] {
    return loongv_q_extwiden(a, true, false)
}
function loongv_lasx_xvextl_qu_du(a: [integer]) -> [integer] {
    return loongv_q_extwiden(a, false, false)
}
function loongv_lasx_xvextrins_b(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_extrins(a, b, imm, 8, 2)
}
function loongv_lasx_xvextrins_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_extrins(a, b, imm, 64, 2)
}
function loongv_lasx_xvextrins_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_extrins(a, b, imm, 16, 2)
}
function loongv_lasx_xvextrins_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_extrins(a, b, imm, 32, 2)
}
function loongv_lasx_xvfadd_d(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_ADD, false)
}
function loongv_lasx_xvfadd_s(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_ADD, true)
}
function loongv_lasx_xvfclass_d(a: [float]) -> [integer] {
    return loongv_fclass(a, false)
}
function loongv_lasx_xvfclass_s(a: [float]) -> [integer] {
    return loongv_fclass(a, true)
}
function loongv_lasx_xvfcmp_caf_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 1, false)
}
function loongv_lasx_xvfcmp_caf_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 1, true)
}
function loongv_lasx_xvfcmp_ceq_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 2, false)
}
function loongv_lasx_xvfcmp_ceq_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 2, true)
}
function loongv_lasx_xvfcmp_cle_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 3, false)
}
function loongv_lasx_xvfcmp_cle_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 3, true)
}
function loongv_lasx_xvfcmp_clt_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 4, false)
}
function loongv_lasx_xvfcmp_clt_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 4, true)
}
function loongv_lasx_xvfcmp_cne_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 5, false)
}
function loongv_lasx_xvfcmp_cne_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 5, true)
}
function loongv_lasx_xvfcmp_cor_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 6, false)
}
function loongv_lasx_xvfcmp_cor_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 6, true)
}
function loongv_lasx_xvfcmp_cueq_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 7, false)
}
function loongv_lasx_xvfcmp_cueq_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 7, true)
}
function loongv_lasx_xvfcmp_cule_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 8, false)
}
function loongv_lasx_xvfcmp_cule_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 8, true)
}
function loongv_lasx_xvfcmp_cult_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 9, false)
}
function loongv_lasx_xvfcmp_cult_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 9, true)
}
function loongv_lasx_xvfcmp_cun_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 10, false)
}
function loongv_lasx_xvfcmp_cun_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 10, true)
}
function loongv_lasx_xvfcmp_cune_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 11, false)
}
function loongv_lasx_xvfcmp_cune_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 11, true)
}
function loongv_lasx_xvfcmp_saf_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 1, false)
}
function loongv_lasx_xvfcmp_saf_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 1, true)
}
function loongv_lasx_xvfcmp_seq_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 2, false)
}
function loongv_lasx_xvfcmp_seq_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 2, true)
}
function loongv_lasx_xvfcmp_sle_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 3, false)
}
function loongv_lasx_xvfcmp_sle_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 3, true)
}
function loongv_lasx_xvfcmp_slt_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 4, false)
}
function loongv_lasx_xvfcmp_slt_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 4, true)
}
function loongv_lasx_xvfcmp_sne_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 5, false)
}
function loongv_lasx_xvfcmp_sne_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 5, true)
}
function loongv_lasx_xvfcmp_sor_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 6, false)
}
function loongv_lasx_xvfcmp_sor_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 6, true)
}
function loongv_lasx_xvfcmp_sueq_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 7, false)
}
function loongv_lasx_xvfcmp_sueq_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 7, true)
}
function loongv_lasx_xvfcmp_sule_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 8, false)
}
function loongv_lasx_xvfcmp_sule_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 8, true)
}
function loongv_lasx_xvfcmp_sult_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 9, false)
}
function loongv_lasx_xvfcmp_sult_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 9, true)
}
function loongv_lasx_xvfcmp_sun_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 10, false)
}
function loongv_lasx_xvfcmp_sun_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 10, true)
}
function loongv_lasx_xvfcmp_sune_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 11, false)
}
function loongv_lasx_xvfcmp_sune_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 11, true)
}
function loongv_lasx_xvfcvt_h_s(a: [float], b: [float]) -> [integer] {
    return loongv_fcvt_h_s(a, b, 2)
}
function loongv_lasx_xvfcvt_s_d(a: [float], b: [float]) -> [float] {
    return loongv_fcvt_s_d(a, b, 2)
}
function loongv_lasx_xvfcvth_d_s(a: [float]) -> [float] {
    return loongv_fcvt_f64_from_f32_half(a, true)
}
function loongv_lasx_xvfcvth_s_h(a: [integer]) -> [float] {
    return loongv_fcvt_f16_half(a, true)
}
function loongv_lasx_xvfcvtl_d_s(a: [float]) -> [float] {
    return loongv_fcvt_f64_from_f32_half(a, false)
}
function loongv_lasx_xvfcvtl_s_h(a: [integer]) -> [float] {
    return loongv_fcvt_f16_half(a, false)
}
function loongv_lasx_xvfdiv_d(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_DIV, false)
}
function loongv_lasx_xvfdiv_s(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_DIV, true)
}
function loongv_lasx_xvffint_d_l(a: [integer]) -> [float] {
    return loongv_i2f_same(a, 64, false, true)
}
function loongv_lasx_xvffint_d_lu(a: [integer]) -> [float] {
    return loongv_i2f_same(a, 64, false, false)
}
function loongv_lasx_xvffint_s_l(a: [integer], b: [integer]) -> [float] {
    return loongv_i2f_pair(a, b, 64, true, true)
}
function loongv_lasx_xvffint_s_w(a: [integer]) -> [float] {
    return loongv_i2f_same(a, 32, true, true)
}
function loongv_lasx_xvffint_s_wu(a: [integer]) -> [float] {
    return loongv_i2f_same(a, 32, true, false)
}
function loongv_lasx_xvffinth_d_w(a: [integer]) -> [float] {
    return loongv_i2f_half(a, 32, true, false, true)
}
function loongv_lasx_xvffintl_d_w(a: [integer]) -> [float] {
    return loongv_i2f_half(a, 32, true, false, false)
}
function loongv_lasx_xvflogb_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_LOGB, false)
}
function loongv_lasx_xvflogb_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_LOGB, true)
}
function loongv_lasx_xvfmadd_d(a: [float], b: [float], c: [float]) -> [float] {
    return loongv_f_tern(a, b, c, 1, false)
}
function loongv_lasx_xvfmadd_s(a: [float], b: [float], c: [float]) -> [float] {
    return loongv_f_tern(a, b, c, 1, true)
}
function loongv_lasx_xvfmax_d(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MAX, false)
}
function loongv_lasx_xvfmax_s(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MAX, true)
}
function loongv_lasx_xvfmaxa_d(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MAXA, false)
}
function loongv_lasx_xvfmaxa_s(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MAXA, true)
}
function loongv_lasx_xvfmin_d(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MIN, false)
}
function loongv_lasx_xvfmin_s(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MIN, true)
}
function loongv_lasx_xvfmina_d(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MINA, false)
}
function loongv_lasx_xvfmina_s(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MINA, true)
}
function loongv_lasx_xvfmsub_d(a: [float], b: [float], c: [float]) -> [float] {
    return loongv_f_tern(a, b, c, 2, false)
}
function loongv_lasx_xvfmsub_s(a: [float], b: [float], c: [float]) -> [float] {
    return loongv_f_tern(a, b, c, 2, true)
}
function loongv_lasx_xvfmul_d(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MUL, false)
}
function loongv_lasx_xvfmul_s(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MUL, true)
}
function loongv_lasx_xvfnmadd_d(a: [float], b: [float], c: [float]) -> [float] {
    return loongv_f_tern(a, b, c, 3, false)
}
function loongv_lasx_xvfnmadd_s(a: [float], b: [float], c: [float]) -> [float] {
    return loongv_f_tern(a, b, c, 3, true)
}
function loongv_lasx_xvfnmsub_d(a: [float], b: [float], c: [float]) -> [float] {
    return loongv_f_tern(a, b, c, 4, false)
}
function loongv_lasx_xvfnmsub_s(a: [float], b: [float], c: [float]) -> [float] {
    return loongv_f_tern(a, b, c, 4, true)
}
function loongv_lasx_xvfrecip_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RECIP, false)
}
function loongv_lasx_xvfrecip_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RECIP, true)
}
function loongv_lasx_xvfrecipe_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RECIPE, false)
}
function loongv_lasx_xvfrecipe_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RECIPE, true)
}
function loongv_lasx_xvfrint_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RINT, false)
}
function loongv_lasx_xvfrint_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RINT, true)
}
function loongv_lasx_xvfrintrm_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_FLOOR, false)
}
function loongv_lasx_xvfrintrm_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_FLOOR, true)
}
function loongv_lasx_xvfrintrne_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RNE, false)
}
function loongv_lasx_xvfrintrne_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RNE, true)
}
function loongv_lasx_xvfrintrp_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_CEIL, false)
}
function loongv_lasx_xvfrintrp_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_CEIL, true)
}
function loongv_lasx_xvfrintrz_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_TRUNC, false)
}
function loongv_lasx_xvfrintrz_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_TRUNC, true)
}
function loongv_lasx_xvfrsqrt_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RSQRT, false)
}
function loongv_lasx_xvfrsqrt_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RSQRT, true)
}
function loongv_lasx_xvfrsqrte_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RSQRTE, false)
}
function loongv_lasx_xvfrsqrte_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RSQRTE, true)
}
function loongv_lasx_xvfrstp_b(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_frstp(a, b, c, 8, 2)
}
function loongv_lasx_xvfrstp_h(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_frstp(a, b, c, 16, 2)
}
function loongv_lasx_xvfrstpi_b(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_frstp_i(a, b, imm, 8, 2)
}
function loongv_lasx_xvfrstpi_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_frstp_i(a, b, imm, 16, 2)
}
function loongv_lasx_xvfsqrt_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_SQRT, false)
}
function loongv_lasx_xvfsqrt_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_SQRT, true)
}
function loongv_lasx_xvfsub_d(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_SUB, false)
}
function loongv_lasx_xvfsub_s(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_SUB, true)
}
function loongv_lasx_xvftint_l_d(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 64, false, 0)
}
function loongv_lasx_xvftint_lu_d(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 64, true, 0)
}
function loongv_lasx_xvftint_w_d(a: [float], b: [float]) -> [integer] {
    return loongv_f2i_pair(a, b, 32, false, 0)
}
function loongv_lasx_xvftint_w_s(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 32, false, 0)
}
function loongv_lasx_xvftint_wu_s(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 32, true, 0)
}
function loongv_lasx_xvftinth_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 0, true)
}
function loongv_lasx_xvftintl_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 0, false)
}
function loongv_lasx_xvftintrm_l_d(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 64, false, 1)
}
function loongv_lasx_xvftintrm_w_d(a: [float], b: [float]) -> [integer] {
    return loongv_f2i_pair(a, b, 32, false, 1)
}
function loongv_lasx_xvftintrm_w_s(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 32, false, 1)
}
function loongv_lasx_xvftintrmh_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 1, true)
}
function loongv_lasx_xvftintrml_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 1, false)
}
function loongv_lasx_xvftintrne_l_d(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 64, false, 0)
}
function loongv_lasx_xvftintrne_w_d(a: [float], b: [float]) -> [integer] {
    return loongv_f2i_pair(a, b, 32, false, 0)
}
function loongv_lasx_xvftintrne_w_s(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 32, false, 0)
}
function loongv_lasx_xvftintrneh_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 0, true)
}
function loongv_lasx_xvftintrnel_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 0, false)
}
function loongv_lasx_xvftintrp_l_d(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 64, false, 2)
}
function loongv_lasx_xvftintrp_w_d(a: [float], b: [float]) -> [integer] {
    return loongv_f2i_pair(a, b, 32, false, 2)
}
function loongv_lasx_xvftintrp_w_s(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 32, false, 2)
}
function loongv_lasx_xvftintrph_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 2, true)
}
function loongv_lasx_xvftintrpl_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 2, false)
}
function loongv_lasx_xvftintrz_l_d(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 64, false, 3)
}
function loongv_lasx_xvftintrz_lu_d(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 64, true, 3)
}
function loongv_lasx_xvftintrz_w_d(a: [float], b: [float]) -> [integer] {
    return loongv_f2i_pair(a, b, 32, false, 3)
}
function loongv_lasx_xvftintrz_w_s(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 32, false, 3)
}
function loongv_lasx_xvftintrz_wu_s(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 32, true, 3)
}
function loongv_lasx_xvftintrzh_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 3, true)
}
function loongv_lasx_xvftintrzl_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 3, false)
}
function loongv_lasx_xvhaddw_d_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 64, 32, true, false)
}
function loongv_lasx_xvhaddw_du_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 64, 32, false, false)
}
function loongv_lasx_xvhaddw_h_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 16, 8, true, false)
}
function loongv_lasx_xvhaddw_hu_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 16, 8, false, false)
}
function loongv_lasx_xvhaddw_q_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_haddw(a, b, true, false)
}
function loongv_lasx_xvhaddw_qu_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_haddw(a, b, false, false)
}
function loongv_lasx_xvhaddw_w_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 32, 16, true, false)
}
function loongv_lasx_xvhaddw_wu_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 32, 16, false, false)
}
function loongv_lasx_xvhsubw_d_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 64, 32, true, true)
}
function loongv_lasx_xvhsubw_du_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 64, 32, false, true)
}
function loongv_lasx_xvhsubw_h_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 16, 8, true, true)
}
function loongv_lasx_xvhsubw_hu_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 16, 8, false, true)
}
function loongv_lasx_xvhsubw_q_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_haddw(a, b, true, true)
}
function loongv_lasx_xvhsubw_qu_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_haddw(a, b, false, true)
}
function loongv_lasx_xvhsubw_w_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 32, 16, true, true)
}
function loongv_lasx_xvhsubw_wu_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 32, 16, false, true)
}
function loongv_lasx_xvilvh_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 8, 2, LOONGV_PERM_ILVH)
}
function loongv_lasx_xvilvh_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 64, 2, LOONGV_PERM_ILVH)
}
function loongv_lasx_xvilvh_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 16, 2, LOONGV_PERM_ILVH)
}
function loongv_lasx_xvilvh_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 32, 2, LOONGV_PERM_ILVH)
}
function loongv_lasx_xvilvl_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 8, 2, LOONGV_PERM_ILVL)
}
function loongv_lasx_xvilvl_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 64, 2, LOONGV_PERM_ILVL)
}
function loongv_lasx_xvilvl_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 16, 2, LOONGV_PERM_ILVL)
}
function loongv_lasx_xvilvl_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 32, 2, LOONGV_PERM_ILVL)
}
function loongv_lasx_xvinsgr2vr_d(a: [integer], value: integer, imm: integer = 0) -> [integer] {
    return loongv_insgr2vr(a, value, imm, 64)
}
function loongv_lasx_xvinsgr2vr_w(a: [integer], value: integer, imm: integer = 0) -> [integer] {
    return loongv_insgr2vr(a, value, imm, 32)
}
function loongv_lasx_xvinsve0_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_insve0(a, b, imm)
}
function loongv_lasx_xvinsve0_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_insve0(a, b, imm)
}
function loongv_lasx_xvld(mem: [integer], offset: integer = 0) -> [integer] {
    return loongv_load_bytes(mem, offset, 32)
}
function loongv_lasx_xvldi(imm: integer = 0) -> [integer] {
    return loongv_vldi(imm, 256)
}
function loongv_lasx_xvldrepl_b(mem: [integer], offset: integer = 0) -> [integer] {
    return loongv_load_repl(mem, 0, offset, 8, 256)
}
function loongv_lasx_xvldrepl_d(mem: [integer], offset: integer = 0) -> [integer] {
    return loongv_load_repl(mem, 0, offset, 64, 256)
}
function loongv_lasx_xvldrepl_h(mem: [integer], offset: integer = 0) -> [integer] {
    return loongv_load_repl(mem, 0, offset, 16, 256)
}
function loongv_lasx_xvldrepl_w(mem: [integer], offset: integer = 0) -> [integer] {
    return loongv_load_repl(mem, 0, offset, 32, 256)
}
function loongv_lasx_xvldx(mem: [integer], offset: integer = 0) -> [integer] {
    return loongv_load_bytes(mem, offset, 32)
}
function loongv_lasx_xvmadd_b(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_i_tern(a, b, c, LOONGV_BIN_ADD, 8)
}
function loongv_lasx_xvmadd_d(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_i_tern(a, b, c, LOONGV_BIN_ADD, 64)
}
function loongv_lasx_xvmadd_h(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_i_tern(a, b, c, LOONGV_BIN_ADD, 16)
}
function loongv_lasx_xvmadd_w(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_i_tern(a, b, c, LOONGV_BIN_ADD, 32)
}
function loongv_lasx_xvmaddwev_d_w(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, true, 64, 32, true, true)
}
function loongv_lasx_xvmaddwev_d_wu(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, true, 64, 32, false, false)
}
function loongv_lasx_xvmaddwev_d_wu_w(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, true, 64, 32, false, true)
}
function loongv_lasx_xvmaddwev_h_b(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, true, 16, 8, true, true)
}
function loongv_lasx_xvmaddwev_h_bu(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, true, 16, 8, false, false)
}
function loongv_lasx_xvmaddwev_h_bu_b(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, true, 16, 8, false, true)
}
function loongv_lasx_xvmaddwev_q_d(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_q_madd_evenodd(a, b, c, true, true, true)
}
function loongv_lasx_xvmaddwev_q_du(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_q_madd_evenodd(a, b, c, false, false, true)
}
function loongv_lasx_xvmaddwev_q_du_d(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_q_madd_evenodd(a, b, c, false, true, true)
}
function loongv_lasx_xvmaddwev_w_h(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, true, 32, 16, true, true)
}
function loongv_lasx_xvmaddwev_w_hu(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, true, 32, 16, false, false)
}
function loongv_lasx_xvmaddwev_w_hu_h(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, true, 32, 16, false, true)
}
function loongv_lasx_xvmaddwod_d_w(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, false, 64, 32, true, true)
}
function loongv_lasx_xvmaddwod_d_wu(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, false, 64, 32, false, false)
}
function loongv_lasx_xvmaddwod_d_wu_w(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, false, 64, 32, false, true)
}
function loongv_lasx_xvmaddwod_h_b(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, false, 16, 8, true, true)
}
function loongv_lasx_xvmaddwod_h_bu(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, false, 16, 8, false, false)
}
function loongv_lasx_xvmaddwod_h_bu_b(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, false, 16, 8, false, true)
}
function loongv_lasx_xvmaddwod_q_d(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_q_madd_evenodd(a, b, c, true, true, false)
}
function loongv_lasx_xvmaddwod_q_du(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_q_madd_evenodd(a, b, c, false, false, false)
}
function loongv_lasx_xvmaddwod_q_du_d(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_q_madd_evenodd(a, b, c, false, true, false)
}
function loongv_lasx_xvmaddwod_w_h(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, false, 32, 16, true, true)
}
function loongv_lasx_xvmaddwod_w_hu(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, false, 32, 16, false, false)
}
function loongv_lasx_xvmaddwod_w_hu_h(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, false, 32, 16, false, true)
}
function loongv_lasx_xvmax_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MAX, 8, true)
}
function loongv_lasx_xvmax_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MAX, 8, false)
}
function loongv_lasx_xvmax_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MAX, 64, true)
}
function loongv_lasx_xvmax_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MAX, 64, false)
}
function loongv_lasx_xvmax_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MAX, 16, true)
}
function loongv_lasx_xvmax_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MAX, 16, false)
}
function loongv_lasx_xvmax_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MAX, 32, true)
}
function loongv_lasx_xvmax_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MAX, 32, false)
}
function loongv_lasx_xvmaxi_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MAXI, 8, true)
}
function loongv_lasx_xvmaxi_bu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MAXI, 8, false)
}
function loongv_lasx_xvmaxi_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MAXI, 64, true)
}
function loongv_lasx_xvmaxi_du(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MAXI, 64, false)
}
function loongv_lasx_xvmaxi_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MAXI, 16, true)
}
function loongv_lasx_xvmaxi_hu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MAXI, 16, false)
}
function loongv_lasx_xvmaxi_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MAXI, 32, true)
}
function loongv_lasx_xvmaxi_wu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MAXI, 32, false)
}
function loongv_lasx_xvmin_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MIN, 8, true)
}
function loongv_lasx_xvmin_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MIN, 8, false)
}
function loongv_lasx_xvmin_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MIN, 64, true)
}
function loongv_lasx_xvmin_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MIN, 64, false)
}
function loongv_lasx_xvmin_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MIN, 16, true)
}
function loongv_lasx_xvmin_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MIN, 16, false)
}
function loongv_lasx_xvmin_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MIN, 32, true)
}
function loongv_lasx_xvmin_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MIN, 32, false)
}
function loongv_lasx_xvmini_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MINI, 8, true)
}
function loongv_lasx_xvmini_bu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MINI, 8, false)
}
function loongv_lasx_xvmini_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MINI, 64, true)
}
function loongv_lasx_xvmini_du(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MINI, 64, false)
}
function loongv_lasx_xvmini_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MINI, 16, true)
}
function loongv_lasx_xvmini_hu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MINI, 16, false)
}
function loongv_lasx_xvmini_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MINI, 32, true)
}
function loongv_lasx_xvmini_wu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MINI, 32, false)
}
function loongv_lasx_xvmod_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MOD, 8, true)
}
function loongv_lasx_xvmod_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MOD, 8, false)
}
function loongv_lasx_xvmod_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MOD, 64, true)
}
function loongv_lasx_xvmod_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MOD, 64, false)
}
function loongv_lasx_xvmod_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MOD, 16, true)
}
function loongv_lasx_xvmod_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MOD, 16, false)
}
function loongv_lasx_xvmod_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MOD, 32, true)
}
function loongv_lasx_xvmod_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MOD, 32, false)
}
function loongv_lasx_xvmskgez_b(a: [integer]) -> [integer] {
    return loongv_mask_lanes(a, 8, 1, 2)
}
function loongv_lasx_xvmskltz_b(a: [integer]) -> [integer] {
    return loongv_mask_lanes(a, 8, 0, 2)
}
function loongv_lasx_xvmskltz_d(a: [integer]) -> [integer] {
    return loongv_mask_lanes(a, 64, 0, 2)
}
function loongv_lasx_xvmskltz_h(a: [integer]) -> [integer] {
    return loongv_mask_lanes(a, 16, 0, 2)
}
function loongv_lasx_xvmskltz_w(a: [integer]) -> [integer] {
    return loongv_mask_lanes(a, 32, 0, 2)
}
function loongv_lasx_xvmsknz_b(a: [integer]) -> [integer] {
    return loongv_mask_lanes(a, 8, 2, 2)
}
function loongv_lasx_xvmsub_b(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_i_tern(a, b, c, LOONGV_BIN_SUB, 8)
}
function loongv_lasx_xvmsub_d(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_i_tern(a, b, c, LOONGV_BIN_SUB, 64)
}
function loongv_lasx_xvmsub_h(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_i_tern(a, b, c, LOONGV_BIN_SUB, 16)
}
function loongv_lasx_xvmsub_w(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_i_tern(a, b, c, LOONGV_BIN_SUB, 32)
}
function loongv_lasx_xvmuh_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUH, 8, true)
}
function loongv_lasx_xvmuh_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUH, 8, false)
}
function loongv_lasx_xvmuh_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUH, 64, true)
}
function loongv_lasx_xvmuh_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUH, 64, false)
}
function loongv_lasx_xvmuh_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUH, 16, true)
}
function loongv_lasx_xvmuh_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUH, 16, false)
}
function loongv_lasx_xvmuh_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUH, 32, true)
}
function loongv_lasx_xvmuh_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUH, 32, false)
}
function loongv_lasx_xvmul_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUL, 8, true)
}
function loongv_lasx_xvmul_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUL, 64, true)
}
function loongv_lasx_xvmul_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUL, 16, true)
}
function loongv_lasx_xvmul_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUL, 32, true)
}
function loongv_lasx_xvmulwev_d_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 64, 32, true, true, false)
}
function loongv_lasx_xvmulwev_d_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 64, 32, false, false, false)
}
function loongv_lasx_xvmulwev_d_wu_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 64, 32, false, true, false)
}
function loongv_lasx_xvmulwev_h_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 16, 8, true, true, false)
}
function loongv_lasx_xvmulwev_h_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 16, 8, false, false, false)
}
function loongv_lasx_xvmulwev_h_bu_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 16, 8, false, true, false)
}
function loongv_lasx_xvmulwev_q_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_MUL, true, true, false)
}
function loongv_lasx_xvmulwev_q_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_MUL, false, false, false)
}
function loongv_lasx_xvmulwev_q_du_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_MUL, false, true, false)
}
function loongv_lasx_xvmulwev_w_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 32, 16, true, true, false)
}
function loongv_lasx_xvmulwev_w_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 32, 16, false, false, false)
}
function loongv_lasx_xvmulwev_w_hu_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 32, 16, false, true, false)
}
function loongv_lasx_xvmulwod_d_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 64, 32, true, true, true)
}
function loongv_lasx_xvmulwod_d_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 64, 32, false, false, true)
}
function loongv_lasx_xvmulwod_d_wu_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 64, 32, false, true, true)
}
function loongv_lasx_xvmulwod_h_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 16, 8, true, true, true)
}
function loongv_lasx_xvmulwod_h_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 16, 8, false, false, true)
}
function loongv_lasx_xvmulwod_h_bu_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 16, 8, false, true, true)
}
function loongv_lasx_xvmulwod_q_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_MUL, true, true, true)
}
function loongv_lasx_xvmulwod_q_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_MUL, false, false, true)
}
function loongv_lasx_xvmulwod_q_du_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_MUL, false, true, true)
}
function loongv_lasx_xvmulwod_w_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 32, 16, true, true, true)
}
function loongv_lasx_xvmulwod_w_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 32, 16, false, false, true)
}
function loongv_lasx_xvmulwod_w_hu_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 32, 16, false, true, true)
}
function loongv_lasx_xvneg_b(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_NEG, 8, true)
}
function loongv_lasx_xvneg_d(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_NEG, 64, true)
}
function loongv_lasx_xvneg_h(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_NEG, 16, true)
}
function loongv_lasx_xvneg_w(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_NEG, 32, true)
}
function loongv_lasx_xvnor_v(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_NOR, 8, false)
}
function loongv_lasx_xvnori_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_NORI, 8, false)
}
function loongv_lasx_xvor_v(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_OR, 8, false)
}
function loongv_lasx_xvori_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_ORI, 8, false)
}
function loongv_lasx_xvorn_v(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ORN, 8, false)
}
function loongv_lasx_xvpackev_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 8, 2, LOONGV_PERM_PACKEV)
}
function loongv_lasx_xvpackev_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 64, 2, LOONGV_PERM_PACKEV)
}
function loongv_lasx_xvpackev_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 16, 2, LOONGV_PERM_PACKEV)
}
function loongv_lasx_xvpackev_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 32, 2, LOONGV_PERM_PACKEV)
}
function loongv_lasx_xvpackod_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 8, 2, LOONGV_PERM_PACKOD)
}
function loongv_lasx_xvpackod_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 64, 2, LOONGV_PERM_PACKOD)
}
function loongv_lasx_xvpackod_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 16, 2, LOONGV_PERM_PACKOD)
}
function loongv_lasx_xvpackod_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 32, 2, LOONGV_PERM_PACKOD)
}
function loongv_lasx_xvpcnt_b(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_PCNT, 8, true)
}
function loongv_lasx_xvpcnt_d(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_PCNT, 64, true)
}
function loongv_lasx_xvpcnt_h(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_PCNT, 16, true)
}
function loongv_lasx_xvpcnt_w(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_PCNT, 32, true)
}
function loongv_lasx_xvperm_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_imm(a, b, 0, 4, false)
}
function loongv_lasx_xvpermi_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_perm_imm(a, a, imm, 1, false)
}
function loongv_lasx_xvpermi_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_perm_imm(a, b, imm, 2, false)
}
function loongv_lasx_xvpermi_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_perm_imm(a, b, imm, 3, false)
}
function loongv_lasx_xvpickev_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 8, 2, LOONGV_PERM_PICKEV)
}
function loongv_lasx_xvpickev_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 64, 2, LOONGV_PERM_PICKEV)
}
function loongv_lasx_xvpickev_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 16, 2, LOONGV_PERM_PICKEV)
}
function loongv_lasx_xvpickev_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 32, 2, LOONGV_PERM_PICKEV)
}
function loongv_lasx_xvpickod_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 8, 2, LOONGV_PERM_PICKOD)
}
function loongv_lasx_xvpickod_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 64, 2, LOONGV_PERM_PICKOD)
}
function loongv_lasx_xvpickod_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 16, 2, LOONGV_PERM_PICKOD)
}
function loongv_lasx_xvpickod_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 32, 2, LOONGV_PERM_PICKOD)
}
function loongv_lasx_xvpickve2gr_d(a: [integer], imm: integer = 0) -> integer {
    return loongv_pickve2gr(a, imm, 64, true)
}
function loongv_lasx_xvpickve2gr_du(a: [integer], imm: integer = 0) -> integer {
    return loongv_pickve2gr(a, imm, 64, false)
}
function loongv_lasx_xvpickve2gr_w(a: [integer], imm: integer = 0) -> integer {
    return loongv_pickve2gr(a, imm, 32, true)
}
function loongv_lasx_xvpickve2gr_wu(a: [integer], imm: integer = 0) -> integer {
    return loongv_pickve2gr(a, imm, 32, false)
}
function loongv_lasx_xvpickve_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_pickve_i(a, imm)
}
function loongv_lasx_xvpickve_d_f(a: [float], imm: integer = 0) -> [float] {
    return loongv_pickve_f(a, imm)
}
function loongv_lasx_xvpickve_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_pickve_i(a, imm)
}
function loongv_lasx_xvpickve_w_f(a: [float], imm: integer = 0) -> [float] {
    return loongv_pickve_f(a, imm)
}
function loongv_lasx_xvrepl128vei_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_repl_lane(a, imm, 1)
}
function loongv_lasx_xvrepl128vei_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_repl_lane(a, imm, 1)
}
function loongv_lasx_xvrepl128vei_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_repl_lane(a, imm, 1)
}
function loongv_lasx_xvrepl128vei_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_repl_lane(a, imm, 1)
}
function loongv_lasx_xvreplgr2vr_b(value: integer) -> [integer] {
    return loongv_splat_lanes(value, 32, 8)
}
function loongv_lasx_xvreplgr2vr_d(value: integer) -> [integer] {
    return loongv_splat_lanes(value, 4, 64)
}
function loongv_lasx_xvreplgr2vr_h(value: integer) -> [integer] {
    return loongv_splat_lanes(value, 16, 16)
}
function loongv_lasx_xvreplgr2vr_w(value: integer) -> [integer] {
    return loongv_splat_lanes(value, 8, 32)
}
function loongv_lasx_xvrepli_b(imm: integer = 0) -> [integer] {
    return loongv_repli(imm, 32, 8)
}
function loongv_lasx_xvrepli_d(imm: integer = 0) -> [integer] {
    return loongv_repli(imm, 4, 64)
}
function loongv_lasx_xvrepli_h(imm: integer = 0) -> [integer] {
    return loongv_repli(imm, 16, 16)
}
function loongv_lasx_xvrepli_w(imm: integer = 0) -> [integer] {
    return loongv_repli(imm, 8, 32)
}
function loongv_lasx_xvreplve0_b(a: [integer]) -> [integer] {
    return loongv_repl_lane(a, 0, 2)
}
function loongv_lasx_xvreplve0_d(a: [integer]) -> [integer] {
    return loongv_repl_lane(a, 0, 2)
}
function loongv_lasx_xvreplve0_h(a: [integer]) -> [integer] {
    return loongv_repl_lane(a, 0, 2)
}
function loongv_lasx_xvreplve0_q(a: [integer]) -> [integer] {
    return loongv_q_replve0(a)
}
function loongv_lasx_xvreplve0_w(a: [integer]) -> [integer] {
    return loongv_repl_lane(a, 0, 2)
}
function loongv_lasx_xvreplve_b(a: [integer], idx: integer = 0) -> [integer] {
    return loongv_repl_lane(a, idx, 0)
}
function loongv_lasx_xvreplve_d(a: [integer], idx: integer = 0) -> [integer] {
    return loongv_repl_lane(a, idx, 0)
}
function loongv_lasx_xvreplve_h(a: [integer], idx: integer = 0) -> [integer] {
    return loongv_repl_lane(a, idx, 0)
}
function loongv_lasx_xvreplve_w(a: [integer], idx: integer = 0) -> [integer] {
    return loongv_repl_lane(a, idx, 0)
}
function loongv_lasx_xvrotr_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_ROR, 8, true)
}
function loongv_lasx_xvrotr_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_ROR, 64, true)
}
function loongv_lasx_xvrotr_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_ROR, 16, true)
}
function loongv_lasx_xvrotr_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_ROR, 32, true)
}
function loongv_lasx_xvrotri_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_ROR, 8, true)
}
function loongv_lasx_xvrotri_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_ROR, 64, true)
}
function loongv_lasx_xvrotri_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_ROR, 16, true)
}
function loongv_lasx_xvrotri_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_ROR, 32, true)
}
function loongv_lasx_xvsadd_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SADD, 8, true)
}
function loongv_lasx_xvsadd_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SADD, 8, false)
}
function loongv_lasx_xvsadd_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SADD, 64, true)
}
function loongv_lasx_xvsadd_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SADD, 64, false)
}
function loongv_lasx_xvsadd_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SADD, 16, true)
}
function loongv_lasx_xvsadd_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SADD, 16, false)
}
function loongv_lasx_xvsadd_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SADD, 32, true)
}
function loongv_lasx_xvsadd_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SADD, 32, false)
}
function loongv_lasx_xvsat_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SAT, 8, true)
}
function loongv_lasx_xvsat_bu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SAT, 8, false)
}
function loongv_lasx_xvsat_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SAT, 64, true)
}
function loongv_lasx_xvsat_du(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SAT, 64, false)
}
function loongv_lasx_xvsat_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SAT, 16, true)
}
function loongv_lasx_xvsat_hu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SAT, 16, false)
}
function loongv_lasx_xvsat_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SAT, 32, true)
}
function loongv_lasx_xvsat_wu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SAT, 32, false)
}
function loongv_lasx_xvseq_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SEQ, 8, true)
}
function loongv_lasx_xvseq_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SEQ, 64, true)
}
function loongv_lasx_xvseq_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SEQ, 16, true)
}
function loongv_lasx_xvseq_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SEQ, 32, true)
}
function loongv_lasx_xvseqi_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SEQI, 8, true)
}
function loongv_lasx_xvseqi_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SEQI, 64, true)
}
function loongv_lasx_xvseqi_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SEQI, 16, true)
}
function loongv_lasx_xvseqi_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SEQI, 32, true)
}
function loongv_lasx_xvshuf4i_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_shuf4i(a, imm, 8, 2)
}
function loongv_lasx_xvshuf4i_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_shuf4i_d(a, b, false, imm)
}
function loongv_lasx_xvshuf4i_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_shuf4i(a, imm, 16, 2)
}
function loongv_lasx_xvshuf4i_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_shuf4i(a, imm, 32, 2)
}
function loongv_lasx_xvshuf_b(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_shuf_lanes(c, a, b, 8, 2)
}
function loongv_lasx_xvshuf_d(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_shuf_lanes(a, b, c, 64, 2)
}
function loongv_lasx_xvshuf_h(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_shuf_lanes(a, b, c, 16, 2)
}
function loongv_lasx_xvshuf_w(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_shuf_lanes(a, b, c, 32, 2)
}
function loongv_lasx_xvsigncov_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SIGNCOV, 8, true)
}
function loongv_lasx_xvsigncov_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SIGNCOV, 64, true)
}
function loongv_lasx_xvsigncov_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SIGNCOV, 16, true)
}
function loongv_lasx_xvsigncov_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SIGNCOV, 32, true)
}
function loongv_lasx_xvsle_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLE, 8, true)
}
function loongv_lasx_xvsle_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLE, 8, false)
}
function loongv_lasx_xvsle_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLE, 64, true)
}
function loongv_lasx_xvsle_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLE, 64, false)
}
function loongv_lasx_xvsle_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLE, 16, true)
}
function loongv_lasx_xvsle_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLE, 16, false)
}
function loongv_lasx_xvsle_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLE, 32, true)
}
function loongv_lasx_xvsle_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLE, 32, false)
}
function loongv_lasx_xvslei_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLEI, 8, true)
}
function loongv_lasx_xvslei_bu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLEI, 8, false)
}
function loongv_lasx_xvslei_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLEI, 64, true)
}
function loongv_lasx_xvslei_du(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLEI, 64, false)
}
function loongv_lasx_xvslei_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLEI, 16, true)
}
function loongv_lasx_xvslei_hu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLEI, 16, false)
}
function loongv_lasx_xvslei_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLEI, 32, true)
}
function loongv_lasx_xvslei_wu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLEI, 32, false)
}
function loongv_lasx_xvsll_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SHL, 8, true)
}
function loongv_lasx_xvsll_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SHL, 64, true)
}
function loongv_lasx_xvsll_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SHL, 16, true)
}
function loongv_lasx_xvsll_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SHL, 32, true)
}
function loongv_lasx_xvslli_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SHL, 8, true)
}
function loongv_lasx_xvslli_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SHL, 64, true)
}
function loongv_lasx_xvslli_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SHL, 16, true)
}
function loongv_lasx_xvslli_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SHL, 32, true)
}
function loongv_lasx_xvsllwil_d_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_extwiden(a, 64, 32, true, false, true, imm)
}
function loongv_lasx_xvsllwil_du_wu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_extwiden(a, 64, 32, false, false, true, imm)
}
function loongv_lasx_xvsllwil_h_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_extwiden(a, 16, 8, true, false, true, imm)
}
function loongv_lasx_xvsllwil_hu_bu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_extwiden(a, 16, 8, false, false, true, imm)
}
function loongv_lasx_xvsllwil_w_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_extwiden(a, 32, 16, true, false, true, imm)
}
function loongv_lasx_xvsllwil_wu_hu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_extwiden(a, 32, 16, false, false, true, imm)
}
function loongv_lasx_xvslt_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLT, 8, true)
}
function loongv_lasx_xvslt_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLT, 8, false)
}
function loongv_lasx_xvslt_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLT, 64, true)
}
function loongv_lasx_xvslt_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLT, 64, false)
}
function loongv_lasx_xvslt_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLT, 16, true)
}
function loongv_lasx_xvslt_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLT, 16, false)
}
function loongv_lasx_xvslt_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLT, 32, true)
}
function loongv_lasx_xvslt_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLT, 32, false)
}
function loongv_lasx_xvslti_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLTI, 8, true)
}
function loongv_lasx_xvslti_bu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLTI, 8, false)
}
function loongv_lasx_xvslti_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLTI, 64, true)
}
function loongv_lasx_xvslti_du(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLTI, 64, false)
}
function loongv_lasx_xvslti_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLTI, 16, true)
}
function loongv_lasx_xvslti_hu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLTI, 16, false)
}
function loongv_lasx_xvslti_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLTI, 32, true)
}
function loongv_lasx_xvslti_wu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLTI, 32, false)
}
function loongv_lasx_xvsra_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRA, 8, true)
}
function loongv_lasx_xvsra_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRA, 64, true)
}
function loongv_lasx_xvsra_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRA, 16, true)
}
function loongv_lasx_xvsra_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRA, 32, true)
}
function loongv_lasx_xvsrai_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRA, 8, true)
}
function loongv_lasx_xvsrai_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRA, 64, true)
}
function loongv_lasx_xvsrai_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRA, 16, true)
}
function loongv_lasx_xvsrai_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRA, 32, true)
}
function loongv_lasx_xvsran_b_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, true, 0)
}
function loongv_lasx_xvsran_h_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, true, 0)
}
function loongv_lasx_xvsran_w_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, true, 0)
}
function loongv_lasx_xvsrani_b_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, true, 0)
}
function loongv_lasx_xvsrani_d_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, true, 0)
}
function loongv_lasx_xvsrani_h_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, true, 0)
}
function loongv_lasx_xvsrani_w_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, true, 0)
}
function loongv_lasx_xvsrar_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRAR, 8, true)
}
function loongv_lasx_xvsrar_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRAR, 64, true)
}
function loongv_lasx_xvsrar_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRAR, 16, true)
}
function loongv_lasx_xvsrar_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRAR, 32, true)
}
function loongv_lasx_xvsrari_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRAR, 8, true)
}
function loongv_lasx_xvsrari_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRAR, 64, true)
}
function loongv_lasx_xvsrari_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRAR, 16, true)
}
function loongv_lasx_xvsrari_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRAR, 32, true)
}
function loongv_lasx_xvsrarn_b_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, true, 1)
}
function loongv_lasx_xvsrarn_h_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, true, 1)
}
function loongv_lasx_xvsrarn_w_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, true, 1)
}
function loongv_lasx_xvsrarni_b_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, true, 1)
}
function loongv_lasx_xvsrarni_d_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, true, 1)
}
function loongv_lasx_xvsrarni_h_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, true, 1)
}
function loongv_lasx_xvsrarni_w_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, true, 1)
}
function loongv_lasx_xvsrl_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRL, 8, true)
}
function loongv_lasx_xvsrl_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRL, 64, true)
}
function loongv_lasx_xvsrl_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRL, 16, true)
}
function loongv_lasx_xvsrl_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRL, 32, true)
}
function loongv_lasx_xvsrli_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRL, 8, true)
}
function loongv_lasx_xvsrli_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRL, 64, true)
}
function loongv_lasx_xvsrli_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRL, 16, true)
}
function loongv_lasx_xvsrli_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRL, 32, true)
}
function loongv_lasx_xvsrln_b_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, true, 2)
}
function loongv_lasx_xvsrln_h_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, true, 2)
}
function loongv_lasx_xvsrln_w_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, true, 2)
}
function loongv_lasx_xvsrlni_b_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, true, 2)
}
function loongv_lasx_xvsrlni_d_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, true, 2)
}
function loongv_lasx_xvsrlni_h_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, true, 2)
}
function loongv_lasx_xvsrlni_w_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, true, 2)
}
function loongv_lasx_xvsrlr_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRLR, 8, true)
}
function loongv_lasx_xvsrlr_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRLR, 64, true)
}
function loongv_lasx_xvsrlr_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRLR, 16, true)
}
function loongv_lasx_xvsrlr_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRLR, 32, true)
}
function loongv_lasx_xvsrlri_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRLR, 8, true)
}
function loongv_lasx_xvsrlri_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRLR, 64, true)
}
function loongv_lasx_xvsrlri_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRLR, 16, true)
}
function loongv_lasx_xvsrlri_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRLR, 32, true)
}
function loongv_lasx_xvsrlrn_b_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, true, 3)
}
function loongv_lasx_xvsrlrn_h_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, true, 3)
}
function loongv_lasx_xvsrlrn_w_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, true, 3)
}
function loongv_lasx_xvsrlrni_b_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, true, 3)
}
function loongv_lasx_xvsrlrni_d_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, true, 3)
}
function loongv_lasx_xvsrlrni_h_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, true, 3)
}
function loongv_lasx_xvsrlrni_w_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, true, 3)
}
function loongv_lasx_xvssran_b_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, true, 4)
}
function loongv_lasx_xvssran_bu_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, false, 4)
}
function loongv_lasx_xvssran_h_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, true, 4)
}
function loongv_lasx_xvssran_hu_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, false, 4)
}
function loongv_lasx_xvssran_w_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, true, 4)
}
function loongv_lasx_xvssran_wu_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, false, 4)
}
function loongv_lasx_xvssrani_b_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, true, 4)
}
function loongv_lasx_xvssrani_bu_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, false, 4)
}
function loongv_lasx_xvssrani_d_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, true, 4)
}
function loongv_lasx_xvssrani_du_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, false, 4)
}
function loongv_lasx_xvssrani_h_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, true, 4)
}
function loongv_lasx_xvssrani_hu_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, false, 4)
}
function loongv_lasx_xvssrani_w_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, true, 4)
}
function loongv_lasx_xvssrani_wu_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, false, 4)
}
function loongv_lasx_xvssrarn_b_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, true, 5)
}
function loongv_lasx_xvssrarn_bu_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, false, 5)
}
function loongv_lasx_xvssrarn_h_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, true, 5)
}
function loongv_lasx_xvssrarn_hu_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, false, 5)
}
function loongv_lasx_xvssrarn_w_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, true, 5)
}
function loongv_lasx_xvssrarn_wu_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, false, 5)
}
function loongv_lasx_xvssrarni_b_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, true, 5)
}
function loongv_lasx_xvssrarni_bu_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, false, 5)
}
function loongv_lasx_xvssrarni_d_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, true, 5)
}
function loongv_lasx_xvssrarni_du_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, false, 5)
}
function loongv_lasx_xvssrarni_h_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, true, 5)
}
function loongv_lasx_xvssrarni_hu_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, false, 5)
}
function loongv_lasx_xvssrarni_w_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, true, 5)
}
function loongv_lasx_xvssrarni_wu_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, false, 5)
}
function loongv_lasx_xvssrln_b_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, true, 6)
}
function loongv_lasx_xvssrln_bu_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, false, 6)
}
function loongv_lasx_xvssrln_h_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, true, 6)
}
function loongv_lasx_xvssrln_hu_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, false, 6)
}
function loongv_lasx_xvssrln_w_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, true, 6)
}
function loongv_lasx_xvssrln_wu_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, false, 6)
}
function loongv_lasx_xvssrlni_b_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, true, 6)
}
function loongv_lasx_xvssrlni_bu_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, false, 6)
}
function loongv_lasx_xvssrlni_d_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, true, 6)
}
function loongv_lasx_xvssrlni_du_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, false, 6)
}
function loongv_lasx_xvssrlni_h_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, true, 6)
}
function loongv_lasx_xvssrlni_hu_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, false, 6)
}
function loongv_lasx_xvssrlni_w_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, true, 6)
}
function loongv_lasx_xvssrlni_wu_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, false, 6)
}
function loongv_lasx_xvssrlrn_b_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, true, 7)
}
function loongv_lasx_xvssrlrn_bu_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, false, 7)
}
function loongv_lasx_xvssrlrn_h_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, true, 7)
}
function loongv_lasx_xvssrlrn_hu_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, false, 7)
}
function loongv_lasx_xvssrlrn_w_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, true, 7)
}
function loongv_lasx_xvssrlrn_wu_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, false, 7)
}
function loongv_lasx_xvssrlrni_b_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, true, 7)
}
function loongv_lasx_xvssrlrni_bu_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, false, 7)
}
function loongv_lasx_xvssrlrni_d_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, true, 7)
}
function loongv_lasx_xvssrlrni_du_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, false, 7)
}
function loongv_lasx_xvssrlrni_h_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, true, 7)
}
function loongv_lasx_xvssrlrni_hu_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, false, 7)
}
function loongv_lasx_xvssrlrni_w_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, true, 7)
}
function loongv_lasx_xvssrlrni_wu_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, false, 7)
}
function loongv_lasx_xvssub_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SSUB, 8, true)
}
function loongv_lasx_xvssub_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SSUB, 8, false)
}
function loongv_lasx_xvssub_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SSUB, 64, true)
}
function loongv_lasx_xvssub_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SSUB, 64, false)
}
function loongv_lasx_xvssub_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SSUB, 16, true)
}
function loongv_lasx_xvssub_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SSUB, 16, false)
}
function loongv_lasx_xvssub_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SSUB, 32, true)
}
function loongv_lasx_xvssub_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SSUB, 32, false)
}
function loongv_lasx_xvst(a: [integer], mutable mem: [integer], offset: integer = 0) -> unit {
    loongv_store_vec(a, mem, offset, 256)
    return
}
function loongv_lasx_xvstelm_b(a: [integer], mutable mem: [integer], offset: integer = 0, lane: integer = 0) -> unit {
    loongv_store_elm(a, mem, 0, offset, lane, 8)
    return
}
function loongv_lasx_xvstelm_d(a: [integer], mutable mem: [integer], offset: integer = 0, lane: integer = 0) -> unit {
    loongv_store_elm(a, mem, 0, offset, lane, 64)
    return
}
function loongv_lasx_xvstelm_h(a: [integer], mutable mem: [integer], offset: integer = 0, lane: integer = 0) -> unit {
    loongv_store_elm(a, mem, 0, offset, lane, 16)
    return
}
function loongv_lasx_xvstelm_w(a: [integer], mutable mem: [integer], offset: integer = 0, lane: integer = 0) -> unit {
    loongv_store_elm(a, mem, 0, offset, lane, 32)
    return
}
function loongv_lasx_xvstx(a: [integer], mutable mem: [integer], offset: integer = 0) -> unit {
    loongv_store_vec(a, mem, offset, 256)
    return
}
function loongv_lasx_xvsub_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SUB, 8, true)
}
function loongv_lasx_xvsub_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SUB, 64, true)
}
function loongv_lasx_xvsub_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SUB, 16, true)
}
function loongv_lasx_xvsub_q(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_add(a, b, true)
}
function loongv_lasx_xvsub_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SUB, 32, true)
}
function loongv_lasx_xvsubi_bu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SUBI, 8, false)
}
function loongv_lasx_xvsubi_du(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SUBI, 64, false)
}
function loongv_lasx_xvsubi_hu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SUBI, 16, false)
}
function loongv_lasx_xvsubi_wu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SUBI, 32, false)
}
function loongv_lasx_xvsubwev_d_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 64, 32, true, true, false)
}
function loongv_lasx_xvsubwev_d_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 64, 32, false, false, false)
}
function loongv_lasx_xvsubwev_h_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 16, 8, true, true, false)
}
function loongv_lasx_xvsubwev_h_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 16, 8, false, false, false)
}
function loongv_lasx_xvsubwev_q_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_SUB, true, true, false)
}
function loongv_lasx_xvsubwev_q_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_SUB, false, false, false)
}
function loongv_lasx_xvsubwev_w_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 32, 16, true, true, false)
}
function loongv_lasx_xvsubwev_w_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 32, 16, false, false, false)
}
function loongv_lasx_xvsubwod_d_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 64, 32, true, true, true)
}
function loongv_lasx_xvsubwod_d_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 64, 32, false, false, true)
}
function loongv_lasx_xvsubwod_h_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 16, 8, true, true, true)
}
function loongv_lasx_xvsubwod_h_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 16, 8, false, false, true)
}
function loongv_lasx_xvsubwod_q_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_SUB, true, true, true)
}
function loongv_lasx_xvsubwod_q_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_SUB, false, false, true)
}
function loongv_lasx_xvsubwod_w_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 32, 16, true, true, true)
}
function loongv_lasx_xvsubwod_w_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 32, 16, false, false, true)
}
function loongv_lasx_xvxor_v(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_XOR, 8, false)
}
function loongv_lasx_xvxori_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_XORI, 8, false)
}
function loongv_lsx_bnz_b(a: [integer]) -> integer {
    return loongv_testnz(a, 8, false, false)
}
function loongv_lsx_bnz_d(a: [integer]) -> integer {
    return loongv_testnz(a, 64, false, false)
}
function loongv_lsx_bnz_h(a: [integer]) -> integer {
    return loongv_testnz(a, 16, false, false)
}
function loongv_lsx_bnz_v(a: [integer]) -> integer {
    return loongv_testnz(a, 8, false, true)
}
function loongv_lsx_bnz_w(a: [integer]) -> integer {
    return loongv_testnz(a, 32, false, false)
}
function loongv_lsx_bz_b(a: [integer]) -> integer {
    return loongv_testnz(a, 8, true, false)
}
function loongv_lsx_bz_d(a: [integer]) -> integer {
    return loongv_testnz(a, 64, true, false)
}
function loongv_lsx_bz_h(a: [integer]) -> integer {
    return loongv_testnz(a, 16, true, false)
}
function loongv_lsx_bz_v(a: [integer]) -> integer {
    return loongv_testnz(a, 8, true, true)
}
function loongv_lsx_bz_w(a: [integer]) -> integer {
    return loongv_testnz(a, 32, true, false)
}
function loongv_lsx_vabsd_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ABSD, 8, true)
}
function loongv_lsx_vabsd_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ABSD, 8, false)
}
function loongv_lsx_vabsd_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ABSD, 64, true)
}
function loongv_lsx_vabsd_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ABSD, 64, false)
}
function loongv_lsx_vabsd_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ABSD, 16, true)
}
function loongv_lsx_vabsd_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ABSD, 16, false)
}
function loongv_lsx_vabsd_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ABSD, 32, true)
}
function loongv_lsx_vabsd_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ABSD, 32, false)
}
function loongv_lsx_vadd_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ADD, 8, true)
}
function loongv_lsx_vadd_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ADD, 64, true)
}
function loongv_lsx_vadd_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ADD, 16, true)
}
function loongv_lsx_vadd_q(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_add(a, b, false)
}
function loongv_lsx_vadd_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ADD, 32, true)
}
function loongv_lsx_vadda_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ADDA, 8, true)
}
function loongv_lsx_vadda_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ADDA, 64, true)
}
function loongv_lsx_vadda_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ADDA, 16, true)
}
function loongv_lsx_vadda_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ADDA, 32, true)
}
function loongv_lsx_vaddi_bu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_ADDI, 8, false)
}
function loongv_lsx_vaddi_du(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_ADDI, 64, false)
}
function loongv_lsx_vaddi_hu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_ADDI, 16, false)
}
function loongv_lsx_vaddi_wu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_ADDI, 32, false)
}
function loongv_lsx_vaddwev_d_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 64, 32, true, true, false)
}
function loongv_lsx_vaddwev_d_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 64, 32, false, false, false)
}
function loongv_lsx_vaddwev_d_wu_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 64, 32, false, true, false)
}
function loongv_lsx_vaddwev_h_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 16, 8, true, true, false)
}
function loongv_lsx_vaddwev_h_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 16, 8, false, false, false)
}
function loongv_lsx_vaddwev_h_bu_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 16, 8, false, true, false)
}
function loongv_lsx_vaddwev_q_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_ADD, true, true, false)
}
function loongv_lsx_vaddwev_q_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_ADD, false, false, false)
}
function loongv_lsx_vaddwev_q_du_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_ADD, false, true, false)
}
function loongv_lsx_vaddwev_w_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 32, 16, true, true, false)
}
function loongv_lsx_vaddwev_w_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 32, 16, false, false, false)
}
function loongv_lsx_vaddwev_w_hu_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 32, 16, false, true, false)
}
function loongv_lsx_vaddwod_d_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 64, 32, true, true, true)
}
function loongv_lsx_vaddwod_d_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 64, 32, false, false, true)
}
function loongv_lsx_vaddwod_d_wu_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 64, 32, false, true, true)
}
function loongv_lsx_vaddwod_h_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 16, 8, true, true, true)
}
function loongv_lsx_vaddwod_h_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 16, 8, false, false, true)
}
function loongv_lsx_vaddwod_h_bu_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 16, 8, false, true, true)
}
function loongv_lsx_vaddwod_q_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_ADD, true, true, true)
}
function loongv_lsx_vaddwod_q_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_ADD, false, false, true)
}
function loongv_lsx_vaddwod_q_du_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_ADD, false, true, true)
}
function loongv_lsx_vaddwod_w_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 32, 16, true, true, true)
}
function loongv_lsx_vaddwod_w_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 32, 16, false, false, true)
}
function loongv_lsx_vaddwod_w_hu_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_ADD, 32, 16, false, true, true)
}
function loongv_lsx_vand_v(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AND, 8, false)
}
function loongv_lsx_vandi_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_ANDI, 8, false)
}
function loongv_lsx_vandn_v(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ANDN, 8, false)
}
function loongv_lsx_vavg_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVG, 8, true)
}
function loongv_lsx_vavg_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVG, 8, false)
}
function loongv_lsx_vavg_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVG, 64, true)
}
function loongv_lsx_vavg_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVG, 64, false)
}
function loongv_lsx_vavg_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVG, 16, true)
}
function loongv_lsx_vavg_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVG, 16, false)
}
function loongv_lsx_vavg_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVG, 32, true)
}
function loongv_lsx_vavg_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVG, 32, false)
}
function loongv_lsx_vavgr_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVGR, 8, true)
}
function loongv_lsx_vavgr_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVGR, 8, false)
}
function loongv_lsx_vavgr_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVGR, 64, true)
}
function loongv_lsx_vavgr_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVGR, 64, false)
}
function loongv_lsx_vavgr_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVGR, 16, true)
}
function loongv_lsx_vavgr_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVGR, 16, false)
}
function loongv_lsx_vavgr_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVGR, 32, true)
}
function loongv_lsx_vavgr_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_AVGR, 32, false)
}
function loongv_lsx_vbitclr_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITCLR, 8, true)
}
function loongv_lsx_vbitclr_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITCLR, 64, true)
}
function loongv_lsx_vbitclr_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITCLR, 16, true)
}
function loongv_lsx_vbitclr_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITCLR, 32, true)
}
function loongv_lsx_vbitclri_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITCLR, 8, true)
}
function loongv_lsx_vbitclri_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITCLR, 64, true)
}
function loongv_lsx_vbitclri_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITCLR, 16, true)
}
function loongv_lsx_vbitclri_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITCLR, 32, true)
}
function loongv_lsx_vbitrev_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITREV, 8, true)
}
function loongv_lsx_vbitrev_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITREV, 64, true)
}
function loongv_lsx_vbitrev_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITREV, 16, true)
}
function loongv_lsx_vbitrev_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITREV, 32, true)
}
function loongv_lsx_vbitrevi_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITREV, 8, true)
}
function loongv_lsx_vbitrevi_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITREV, 64, true)
}
function loongv_lsx_vbitrevi_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITREV, 16, true)
}
function loongv_lsx_vbitrevi_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITREV, 32, true)
}
function loongv_lsx_vbitsel_v(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_bitsel(a, b, c)
}
function loongv_lsx_vbitseli_b(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_bitseli(a, b, imm)
}
function loongv_lsx_vbitset_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITSET, 8, true)
}
function loongv_lsx_vbitset_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITSET, 64, true)
}
function loongv_lsx_vbitset_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITSET, 16, true)
}
function loongv_lsx_vbitset_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_BITSET, 32, true)
}
function loongv_lsx_vbitseti_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITSET, 8, true)
}
function loongv_lsx_vbitseti_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITSET, 64, true)
}
function loongv_lsx_vbitseti_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITSET, 16, true)
}
function loongv_lsx_vbitseti_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_BITSET, 32, true)
}
function loongv_lsx_vbsll_v(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_bshift(a, imm, true, 1)
}
function loongv_lsx_vbsrl_v(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_bshift(a, imm, false, 1)
}
function loongv_lsx_vclo_b(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_CLO, 8, true)
}
function loongv_lsx_vclo_d(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_CLO, 64, true)
}
function loongv_lsx_vclo_h(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_CLO, 16, true)
}
function loongv_lsx_vclo_w(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_CLO, 32, true)
}
function loongv_lsx_vclz_b(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_CLZ, 8, true)
}
function loongv_lsx_vclz_d(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_CLZ, 64, true)
}
function loongv_lsx_vclz_h(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_CLZ, 16, true)
}
function loongv_lsx_vclz_w(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_CLZ, 32, true)
}
function loongv_lsx_vdiv_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_DIV, 8, true)
}
function loongv_lsx_vdiv_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_DIV, 8, false)
}
function loongv_lsx_vdiv_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_DIV, 64, true)
}
function loongv_lsx_vdiv_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_DIV, 64, false)
}
function loongv_lsx_vdiv_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_DIV, 16, true)
}
function loongv_lsx_vdiv_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_DIV, 16, false)
}
function loongv_lsx_vdiv_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_DIV, 32, true)
}
function loongv_lsx_vdiv_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_DIV, 32, false)
}
function loongv_lsx_vexth_d_w(a: [integer]) -> [integer] {
    return loongv_extwiden(a, 64, 32, true, true, false, 0)
}
function loongv_lsx_vexth_du_wu(a: [integer]) -> [integer] {
    return loongv_extwiden(a, 64, 32, false, true, false, 0)
}
function loongv_lsx_vexth_h_b(a: [integer]) -> [integer] {
    return loongv_extwiden(a, 16, 8, true, true, false, 0)
}
function loongv_lsx_vexth_hu_bu(a: [integer]) -> [integer] {
    return loongv_extwiden(a, 16, 8, false, true, false, 0)
}
function loongv_lsx_vexth_q_d(a: [integer]) -> [integer] {
    return loongv_q_extwiden(a, true, true)
}
function loongv_lsx_vexth_qu_du(a: [integer]) -> [integer] {
    return loongv_q_extwiden(a, false, true)
}
function loongv_lsx_vexth_w_h(a: [integer]) -> [integer] {
    return loongv_extwiden(a, 32, 16, true, true, false, 0)
}
function loongv_lsx_vexth_wu_hu(a: [integer]) -> [integer] {
    return loongv_extwiden(a, 32, 16, false, true, false, 0)
}
function loongv_lsx_vextl_q_d(a: [integer]) -> [integer] {
    return loongv_q_extwiden(a, true, false)
}
function loongv_lsx_vextl_qu_du(a: [integer]) -> [integer] {
    return loongv_q_extwiden(a, false, false)
}
function loongv_lsx_vextrins_b(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_extrins(a, b, imm, 8, 1)
}
function loongv_lsx_vextrins_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_extrins(a, b, imm, 64, 1)
}
function loongv_lsx_vextrins_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_extrins(a, b, imm, 16, 1)
}
function loongv_lsx_vextrins_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_extrins(a, b, imm, 32, 1)
}
function loongv_lsx_vfadd_d(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_ADD, false)
}
function loongv_lsx_vfadd_s(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_ADD, true)
}
function loongv_lsx_vfclass_d(a: [float]) -> [integer] {
    return loongv_fclass(a, false)
}
function loongv_lsx_vfclass_s(a: [float]) -> [integer] {
    return loongv_fclass(a, true)
}
function loongv_lsx_vfcmp_caf_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 1, false)
}
function loongv_lsx_vfcmp_caf_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 1, true)
}
function loongv_lsx_vfcmp_ceq_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 2, false)
}
function loongv_lsx_vfcmp_ceq_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 2, true)
}
function loongv_lsx_vfcmp_cle_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 3, false)
}
function loongv_lsx_vfcmp_cle_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 3, true)
}
function loongv_lsx_vfcmp_clt_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 4, false)
}
function loongv_lsx_vfcmp_clt_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 4, true)
}
function loongv_lsx_vfcmp_cne_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 5, false)
}
function loongv_lsx_vfcmp_cne_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 5, true)
}
function loongv_lsx_vfcmp_cor_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 6, false)
}
function loongv_lsx_vfcmp_cor_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 6, true)
}
function loongv_lsx_vfcmp_cueq_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 7, false)
}
function loongv_lsx_vfcmp_cueq_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 7, true)
}
function loongv_lsx_vfcmp_cule_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 8, false)
}
function loongv_lsx_vfcmp_cule_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 8, true)
}
function loongv_lsx_vfcmp_cult_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 9, false)
}
function loongv_lsx_vfcmp_cult_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 9, true)
}
function loongv_lsx_vfcmp_cun_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 10, false)
}
function loongv_lsx_vfcmp_cun_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 10, true)
}
function loongv_lsx_vfcmp_cune_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 11, false)
}
function loongv_lsx_vfcmp_cune_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 11, true)
}
function loongv_lsx_vfcmp_saf_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 1, false)
}
function loongv_lsx_vfcmp_saf_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 1, true)
}
function loongv_lsx_vfcmp_seq_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 2, false)
}
function loongv_lsx_vfcmp_seq_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 2, true)
}
function loongv_lsx_vfcmp_sle_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 3, false)
}
function loongv_lsx_vfcmp_sle_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 3, true)
}
function loongv_lsx_vfcmp_slt_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 4, false)
}
function loongv_lsx_vfcmp_slt_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 4, true)
}
function loongv_lsx_vfcmp_sne_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 5, false)
}
function loongv_lsx_vfcmp_sne_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 5, true)
}
function loongv_lsx_vfcmp_sor_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 6, false)
}
function loongv_lsx_vfcmp_sor_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 6, true)
}
function loongv_lsx_vfcmp_sueq_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 7, false)
}
function loongv_lsx_vfcmp_sueq_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 7, true)
}
function loongv_lsx_vfcmp_sule_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 8, false)
}
function loongv_lsx_vfcmp_sule_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 8, true)
}
function loongv_lsx_vfcmp_sult_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 9, false)
}
function loongv_lsx_vfcmp_sult_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 9, true)
}
function loongv_lsx_vfcmp_sun_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 10, false)
}
function loongv_lsx_vfcmp_sun_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 10, true)
}
function loongv_lsx_vfcmp_sune_d(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 11, false)
}
function loongv_lsx_vfcmp_sune_s(a: [float], b: [float]) -> [integer] {
    return loongv_f_cmp(a, b, 11, true)
}
function loongv_lsx_vfcvt_h_s(a: [float], b: [float]) -> [integer] {
    return loongv_fcvt_h_s(a, b, 1)
}
function loongv_lsx_vfcvt_s_d(a: [float], b: [float]) -> [float] {
    return loongv_fcvt_s_d(a, b, 1)
}
function loongv_lsx_vfcvth_d_s(a: [float]) -> [float] {
    return loongv_fcvt_f64_from_f32_half(a, true)
}
function loongv_lsx_vfcvth_s_h(a: [integer]) -> [float] {
    return loongv_fcvt_f16_half(a, true)
}
function loongv_lsx_vfcvtl_d_s(a: [float]) -> [float] {
    return loongv_fcvt_f64_from_f32_half(a, false)
}
function loongv_lsx_vfcvtl_s_h(a: [integer]) -> [float] {
    return loongv_fcvt_f16_half(a, false)
}
function loongv_lsx_vfdiv_d(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_DIV, false)
}
function loongv_lsx_vfdiv_s(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_DIV, true)
}
function loongv_lsx_vffint_d_l(a: [integer]) -> [float] {
    return loongv_i2f_same(a, 64, false, true)
}
function loongv_lsx_vffint_d_lu(a: [integer]) -> [float] {
    return loongv_i2f_same(a, 64, false, false)
}
function loongv_lsx_vffint_s_l(a: [integer], b: [integer]) -> [float] {
    return loongv_i2f_pair(a, b, 64, true, true)
}
function loongv_lsx_vffint_s_w(a: [integer]) -> [float] {
    return loongv_i2f_same(a, 32, true, true)
}
function loongv_lsx_vffint_s_wu(a: [integer]) -> [float] {
    return loongv_i2f_same(a, 32, true, false)
}
function loongv_lsx_vffinth_d_w(a: [integer]) -> [float] {
    return loongv_i2f_half(a, 32, true, false, true)
}
function loongv_lsx_vffintl_d_w(a: [integer]) -> [float] {
    return loongv_i2f_half(a, 32, true, false, false)
}
function loongv_lsx_vflogb_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_LOGB, false)
}
function loongv_lsx_vflogb_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_LOGB, true)
}
function loongv_lsx_vfmadd_d(a: [float], b: [float], c: [float]) -> [float] {
    return loongv_f_tern(a, b, c, 1, false)
}
function loongv_lsx_vfmadd_s(a: [float], b: [float], c: [float]) -> [float] {
    return loongv_f_tern(a, b, c, 1, true)
}
function loongv_lsx_vfmax_d(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MAX, false)
}
function loongv_lsx_vfmax_s(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MAX, true)
}
function loongv_lsx_vfmaxa_d(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MAXA, false)
}
function loongv_lsx_vfmaxa_s(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MAXA, true)
}
function loongv_lsx_vfmin_d(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MIN, false)
}
function loongv_lsx_vfmin_s(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MIN, true)
}
function loongv_lsx_vfmina_d(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MINA, false)
}
function loongv_lsx_vfmina_s(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MINA, true)
}
function loongv_lsx_vfmsub_d(a: [float], b: [float], c: [float]) -> [float] {
    return loongv_f_tern(a, b, c, 2, false)
}
function loongv_lsx_vfmsub_s(a: [float], b: [float], c: [float]) -> [float] {
    return loongv_f_tern(a, b, c, 2, true)
}
function loongv_lsx_vfmul_d(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MUL, false)
}
function loongv_lsx_vfmul_s(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_MUL, true)
}
function loongv_lsx_vfnmadd_d(a: [float], b: [float], c: [float]) -> [float] {
    return loongv_f_tern(a, b, c, 3, false)
}
function loongv_lsx_vfnmadd_s(a: [float], b: [float], c: [float]) -> [float] {
    return loongv_f_tern(a, b, c, 3, true)
}
function loongv_lsx_vfnmsub_d(a: [float], b: [float], c: [float]) -> [float] {
    return loongv_f_tern(a, b, c, 4, false)
}
function loongv_lsx_vfnmsub_s(a: [float], b: [float], c: [float]) -> [float] {
    return loongv_f_tern(a, b, c, 4, true)
}
function loongv_lsx_vfrecip_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RECIP, false)
}
function loongv_lsx_vfrecip_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RECIP, true)
}
function loongv_lsx_vfrecipe_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RECIPE, false)
}
function loongv_lsx_vfrecipe_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RECIPE, true)
}
function loongv_lsx_vfrint_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RINT, false)
}
function loongv_lsx_vfrint_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RINT, true)
}
function loongv_lsx_vfrintrm_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_FLOOR, false)
}
function loongv_lsx_vfrintrm_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_FLOOR, true)
}
function loongv_lsx_vfrintrne_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RNE, false)
}
function loongv_lsx_vfrintrne_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RNE, true)
}
function loongv_lsx_vfrintrp_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_CEIL, false)
}
function loongv_lsx_vfrintrp_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_CEIL, true)
}
function loongv_lsx_vfrintrz_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_TRUNC, false)
}
function loongv_lsx_vfrintrz_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_TRUNC, true)
}
function loongv_lsx_vfrsqrt_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RSQRT, false)
}
function loongv_lsx_vfrsqrt_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RSQRT, true)
}
function loongv_lsx_vfrsqrte_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RSQRTE, false)
}
function loongv_lsx_vfrsqrte_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_RSQRTE, true)
}
function loongv_lsx_vfrstp_b(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_frstp(a, b, c, 8, 1)
}
function loongv_lsx_vfrstp_h(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_frstp(a, b, c, 16, 1)
}
function loongv_lsx_vfrstpi_b(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_frstp_i(a, b, imm, 8, 1)
}
function loongv_lsx_vfrstpi_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_frstp_i(a, b, imm, 16, 1)
}
function loongv_lsx_vfsqrt_d(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_SQRT, false)
}
function loongv_lsx_vfsqrt_s(a: [float]) -> [float] {
    return loongv_f_un(a, LOONGV_FUN_SQRT, true)
}
function loongv_lsx_vfsub_d(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_SUB, false)
}
function loongv_lsx_vfsub_s(a: [float], b: [float]) -> [float] {
    return loongv_f_bin(a, b, LOONGV_FBIN_SUB, true)
}
function loongv_lsx_vftint_l_d(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 64, false, 0)
}
function loongv_lsx_vftint_lu_d(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 64, true, 0)
}
function loongv_lsx_vftint_w_d(a: [float], b: [float]) -> [integer] {
    return loongv_f2i_pair(a, b, 32, false, 0)
}
function loongv_lsx_vftint_w_s(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 32, false, 0)
}
function loongv_lsx_vftint_wu_s(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 32, true, 0)
}
function loongv_lsx_vftinth_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 0, true)
}
function loongv_lsx_vftintl_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 0, false)
}
function loongv_lsx_vftintrm_l_d(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 64, false, 1)
}
function loongv_lsx_vftintrm_w_d(a: [float], b: [float]) -> [integer] {
    return loongv_f2i_pair(a, b, 32, false, 1)
}
function loongv_lsx_vftintrm_w_s(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 32, false, 1)
}
function loongv_lsx_vftintrmh_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 1, true)
}
function loongv_lsx_vftintrml_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 1, false)
}
function loongv_lsx_vftintrne_l_d(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 64, false, 0)
}
function loongv_lsx_vftintrne_w_d(a: [float], b: [float]) -> [integer] {
    return loongv_f2i_pair(a, b, 32, false, 0)
}
function loongv_lsx_vftintrne_w_s(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 32, false, 0)
}
function loongv_lsx_vftintrneh_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 0, true)
}
function loongv_lsx_vftintrnel_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 0, false)
}
function loongv_lsx_vftintrp_l_d(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 64, false, 2)
}
function loongv_lsx_vftintrp_w_d(a: [float], b: [float]) -> [integer] {
    return loongv_f2i_pair(a, b, 32, false, 2)
}
function loongv_lsx_vftintrp_w_s(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 32, false, 2)
}
function loongv_lsx_vftintrph_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 2, true)
}
function loongv_lsx_vftintrpl_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 2, false)
}
function loongv_lsx_vftintrz_l_d(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 64, false, 3)
}
function loongv_lsx_vftintrz_lu_d(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 64, true, 3)
}
function loongv_lsx_vftintrz_w_d(a: [float], b: [float]) -> [integer] {
    return loongv_f2i_pair(a, b, 32, false, 3)
}
function loongv_lsx_vftintrz_w_s(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 32, false, 3)
}
function loongv_lsx_vftintrz_wu_s(a: [float]) -> [integer] {
    return loongv_f2i_same(a, 32, true, 3)
}
function loongv_lsx_vftintrzh_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 3, true)
}
function loongv_lsx_vftintrzl_l_s(a: [float]) -> [integer] {
    return loongv_f2i_half(a, 64, false, 3, false)
}
function loongv_lsx_vhaddw_d_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 64, 32, true, false)
}
function loongv_lsx_vhaddw_du_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 64, 32, false, false)
}
function loongv_lsx_vhaddw_h_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 16, 8, true, false)
}
function loongv_lsx_vhaddw_hu_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 16, 8, false, false)
}
function loongv_lsx_vhaddw_q_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_haddw(a, b, true, false)
}
function loongv_lsx_vhaddw_qu_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_haddw(a, b, false, false)
}
function loongv_lsx_vhaddw_w_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 32, 16, true, false)
}
function loongv_lsx_vhaddw_wu_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 32, 16, false, false)
}
function loongv_lsx_vhsubw_d_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 64, 32, true, true)
}
function loongv_lsx_vhsubw_du_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 64, 32, false, true)
}
function loongv_lsx_vhsubw_h_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 16, 8, true, true)
}
function loongv_lsx_vhsubw_hu_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 16, 8, false, true)
}
function loongv_lsx_vhsubw_q_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_haddw(a, b, true, true)
}
function loongv_lsx_vhsubw_qu_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_haddw(a, b, false, true)
}
function loongv_lsx_vhsubw_w_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 32, 16, true, true)
}
function loongv_lsx_vhsubw_wu_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_haddw(a, b, 32, 16, false, true)
}
function loongv_lsx_vilvh_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 8, 1, LOONGV_PERM_ILVH)
}
function loongv_lsx_vilvh_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 64, 1, LOONGV_PERM_ILVH)
}
function loongv_lsx_vilvh_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 16, 1, LOONGV_PERM_ILVH)
}
function loongv_lsx_vilvh_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 32, 1, LOONGV_PERM_ILVH)
}
function loongv_lsx_vilvl_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 8, 1, LOONGV_PERM_ILVL)
}
function loongv_lsx_vilvl_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 64, 1, LOONGV_PERM_ILVL)
}
function loongv_lsx_vilvl_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 16, 1, LOONGV_PERM_ILVL)
}
function loongv_lsx_vilvl_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 32, 1, LOONGV_PERM_ILVL)
}
function loongv_lsx_vinsgr2vr_b(a: [integer], value: integer, imm: integer = 0) -> [integer] {
    return loongv_insgr2vr(a, value, imm, 8)
}
function loongv_lsx_vinsgr2vr_d(a: [integer], value: integer, imm: integer = 0) -> [integer] {
    return loongv_insgr2vr(a, value, imm, 64)
}
function loongv_lsx_vinsgr2vr_h(a: [integer], value: integer, imm: integer = 0) -> [integer] {
    return loongv_insgr2vr(a, value, imm, 16)
}
function loongv_lsx_vinsgr2vr_w(a: [integer], value: integer, imm: integer = 0) -> [integer] {
    return loongv_insgr2vr(a, value, imm, 32)
}
function loongv_lsx_vld(mem: [integer], offset: integer = 0) -> [integer] {
    return loongv_load_bytes(mem, offset, 16)
}
function loongv_lsx_vldi(imm: integer = 0) -> [integer] {
    return loongv_vldi(imm, 128)
}
function loongv_lsx_vldrepl_b(mem: [integer], offset: integer = 0) -> [integer] {
    return loongv_load_repl(mem, 0, offset, 8, 128)
}
function loongv_lsx_vldrepl_d(mem: [integer], offset: integer = 0) -> [integer] {
    return loongv_load_repl(mem, 0, offset, 64, 128)
}
function loongv_lsx_vldrepl_h(mem: [integer], offset: integer = 0) -> [integer] {
    return loongv_load_repl(mem, 0, offset, 16, 128)
}
function loongv_lsx_vldrepl_w(mem: [integer], offset: integer = 0) -> [integer] {
    return loongv_load_repl(mem, 0, offset, 32, 128)
}
function loongv_lsx_vldx(mem: [integer], offset: integer = 0) -> [integer] {
    return loongv_load_bytes(mem, offset, 16)
}
function loongv_lsx_vmadd_b(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_i_tern(a, b, c, LOONGV_BIN_ADD, 8)
}
function loongv_lsx_vmadd_d(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_i_tern(a, b, c, LOONGV_BIN_ADD, 64)
}
function loongv_lsx_vmadd_h(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_i_tern(a, b, c, LOONGV_BIN_ADD, 16)
}
function loongv_lsx_vmadd_w(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_i_tern(a, b, c, LOONGV_BIN_ADD, 32)
}
function loongv_lsx_vmaddwev_d_w(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, true, 64, 32, true, true)
}
function loongv_lsx_vmaddwev_d_wu(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, true, 64, 32, false, false)
}
function loongv_lsx_vmaddwev_d_wu_w(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, true, 64, 32, false, true)
}
function loongv_lsx_vmaddwev_h_b(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, true, 16, 8, true, true)
}
function loongv_lsx_vmaddwev_h_bu(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, true, 16, 8, false, false)
}
function loongv_lsx_vmaddwev_h_bu_b(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, true, 16, 8, false, true)
}
function loongv_lsx_vmaddwev_q_d(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_q_madd_evenodd(a, b, c, true, true, true)
}
function loongv_lsx_vmaddwev_q_du(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_q_madd_evenodd(a, b, c, false, false, true)
}
function loongv_lsx_vmaddwev_q_du_d(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_q_madd_evenodd(a, b, c, false, true, true)
}
function loongv_lsx_vmaddwev_w_h(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, true, 32, 16, true, true)
}
function loongv_lsx_vmaddwev_w_hu(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, true, 32, 16, false, false)
}
function loongv_lsx_vmaddwev_w_hu_h(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, true, 32, 16, false, true)
}
function loongv_lsx_vmaddwod_d_w(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, false, 64, 32, true, true)
}
function loongv_lsx_vmaddwod_d_wu(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, false, 64, 32, false, false)
}
function loongv_lsx_vmaddwod_d_wu_w(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, false, 64, 32, false, true)
}
function loongv_lsx_vmaddwod_h_b(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, false, 16, 8, true, true)
}
function loongv_lsx_vmaddwod_h_bu(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, false, 16, 8, false, false)
}
function loongv_lsx_vmaddwod_h_bu_b(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, false, 16, 8, false, true)
}
function loongv_lsx_vmaddwod_q_d(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_q_madd_evenodd(a, b, c, true, true, false)
}
function loongv_lsx_vmaddwod_q_du(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_q_madd_evenodd(a, b, c, false, false, false)
}
function loongv_lsx_vmaddwod_q_du_d(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_q_madd_evenodd(a, b, c, false, true, false)
}
function loongv_lsx_vmaddwod_w_h(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, false, 32, 16, true, true)
}
function loongv_lsx_vmaddwod_w_hu(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, false, 32, 16, false, false)
}
function loongv_lsx_vmaddwod_w_hu_h(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_widen_madd(a, b, c, false, 32, 16, false, true)
}
function loongv_lsx_vmax_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MAX, 8, true)
}
function loongv_lsx_vmax_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MAX, 8, false)
}
function loongv_lsx_vmax_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MAX, 64, true)
}
function loongv_lsx_vmax_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MAX, 64, false)
}
function loongv_lsx_vmax_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MAX, 16, true)
}
function loongv_lsx_vmax_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MAX, 16, false)
}
function loongv_lsx_vmax_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MAX, 32, true)
}
function loongv_lsx_vmax_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MAX, 32, false)
}
function loongv_lsx_vmaxi_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MAXI, 8, true)
}
function loongv_lsx_vmaxi_bu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MAXI, 8, false)
}
function loongv_lsx_vmaxi_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MAXI, 64, true)
}
function loongv_lsx_vmaxi_du(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MAXI, 64, false)
}
function loongv_lsx_vmaxi_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MAXI, 16, true)
}
function loongv_lsx_vmaxi_hu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MAXI, 16, false)
}
function loongv_lsx_vmaxi_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MAXI, 32, true)
}
function loongv_lsx_vmaxi_wu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MAXI, 32, false)
}
function loongv_lsx_vmin_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MIN, 8, true)
}
function loongv_lsx_vmin_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MIN, 8, false)
}
function loongv_lsx_vmin_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MIN, 64, true)
}
function loongv_lsx_vmin_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MIN, 64, false)
}
function loongv_lsx_vmin_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MIN, 16, true)
}
function loongv_lsx_vmin_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MIN, 16, false)
}
function loongv_lsx_vmin_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MIN, 32, true)
}
function loongv_lsx_vmin_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MIN, 32, false)
}
function loongv_lsx_vmini_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MINI, 8, true)
}
function loongv_lsx_vmini_bu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MINI, 8, false)
}
function loongv_lsx_vmini_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MINI, 64, true)
}
function loongv_lsx_vmini_du(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MINI, 64, false)
}
function loongv_lsx_vmini_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MINI, 16, true)
}
function loongv_lsx_vmini_hu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MINI, 16, false)
}
function loongv_lsx_vmini_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MINI, 32, true)
}
function loongv_lsx_vmini_wu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_MINI, 32, false)
}
function loongv_lsx_vmod_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MOD, 8, true)
}
function loongv_lsx_vmod_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MOD, 8, false)
}
function loongv_lsx_vmod_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MOD, 64, true)
}
function loongv_lsx_vmod_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MOD, 64, false)
}
function loongv_lsx_vmod_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MOD, 16, true)
}
function loongv_lsx_vmod_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MOD, 16, false)
}
function loongv_lsx_vmod_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MOD, 32, true)
}
function loongv_lsx_vmod_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MOD, 32, false)
}
function loongv_lsx_vmskgez_b(a: [integer]) -> [integer] {
    return loongv_mask_lanes(a, 8, 1, 1)
}
function loongv_lsx_vmskltz_b(a: [integer]) -> [integer] {
    return loongv_mask_lanes(a, 8, 0, 1)
}
function loongv_lsx_vmskltz_d(a: [integer]) -> [integer] {
    return loongv_mask_lanes(a, 64, 0, 1)
}
function loongv_lsx_vmskltz_h(a: [integer]) -> [integer] {
    return loongv_mask_lanes(a, 16, 0, 1)
}
function loongv_lsx_vmskltz_w(a: [integer]) -> [integer] {
    return loongv_mask_lanes(a, 32, 0, 1)
}
function loongv_lsx_vmsknz_b(a: [integer]) -> [integer] {
    return loongv_mask_lanes(a, 8, 2, 1)
}
function loongv_lsx_vmsub_b(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_i_tern(a, b, c, LOONGV_BIN_SUB, 8)
}
function loongv_lsx_vmsub_d(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_i_tern(a, b, c, LOONGV_BIN_SUB, 64)
}
function loongv_lsx_vmsub_h(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_i_tern(a, b, c, LOONGV_BIN_SUB, 16)
}
function loongv_lsx_vmsub_w(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_i_tern(a, b, c, LOONGV_BIN_SUB, 32)
}
function loongv_lsx_vmuh_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUH, 8, true)
}
function loongv_lsx_vmuh_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUH, 8, false)
}
function loongv_lsx_vmuh_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUH, 64, true)
}
function loongv_lsx_vmuh_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUH, 64, false)
}
function loongv_lsx_vmuh_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUH, 16, true)
}
function loongv_lsx_vmuh_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUH, 16, false)
}
function loongv_lsx_vmuh_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUH, 32, true)
}
function loongv_lsx_vmuh_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUH, 32, false)
}
function loongv_lsx_vmul_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUL, 8, true)
}
function loongv_lsx_vmul_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUL, 64, true)
}
function loongv_lsx_vmul_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUL, 16, true)
}
function loongv_lsx_vmul_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_MUL, 32, true)
}
function loongv_lsx_vmulwev_d_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 64, 32, true, true, false)
}
function loongv_lsx_vmulwev_d_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 64, 32, false, false, false)
}
function loongv_lsx_vmulwev_d_wu_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 64, 32, false, true, false)
}
function loongv_lsx_vmulwev_h_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 16, 8, true, true, false)
}
function loongv_lsx_vmulwev_h_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 16, 8, false, false, false)
}
function loongv_lsx_vmulwev_h_bu_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 16, 8, false, true, false)
}
function loongv_lsx_vmulwev_q_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_MUL, true, true, false)
}
function loongv_lsx_vmulwev_q_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_MUL, false, false, false)
}
function loongv_lsx_vmulwev_q_du_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_MUL, false, true, false)
}
function loongv_lsx_vmulwev_w_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 32, 16, true, true, false)
}
function loongv_lsx_vmulwev_w_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 32, 16, false, false, false)
}
function loongv_lsx_vmulwev_w_hu_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 32, 16, false, true, false)
}
function loongv_lsx_vmulwod_d_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 64, 32, true, true, true)
}
function loongv_lsx_vmulwod_d_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 64, 32, false, false, true)
}
function loongv_lsx_vmulwod_d_wu_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 64, 32, false, true, true)
}
function loongv_lsx_vmulwod_h_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 16, 8, true, true, true)
}
function loongv_lsx_vmulwod_h_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 16, 8, false, false, true)
}
function loongv_lsx_vmulwod_h_bu_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 16, 8, false, true, true)
}
function loongv_lsx_vmulwod_q_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_MUL, true, true, true)
}
function loongv_lsx_vmulwod_q_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_MUL, false, false, true)
}
function loongv_lsx_vmulwod_q_du_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_MUL, false, true, true)
}
function loongv_lsx_vmulwod_w_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 32, 16, true, true, true)
}
function loongv_lsx_vmulwod_w_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 32, 16, false, false, true)
}
function loongv_lsx_vmulwod_w_hu_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_MUL, 32, 16, false, true, true)
}
function loongv_lsx_vneg_b(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_NEG, 8, true)
}
function loongv_lsx_vneg_d(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_NEG, 64, true)
}
function loongv_lsx_vneg_h(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_NEG, 16, true)
}
function loongv_lsx_vneg_w(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_NEG, 32, true)
}
function loongv_lsx_vnor_v(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_NOR, 8, false)
}
function loongv_lsx_vnori_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_NORI, 8, false)
}
function loongv_lsx_vor_v(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_OR, 8, false)
}
function loongv_lsx_vori_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_ORI, 8, false)
}
function loongv_lsx_vorn_v(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_ORN, 8, false)
}
function loongv_lsx_vpackev_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 8, 1, LOONGV_PERM_PACKEV)
}
function loongv_lsx_vpackev_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 64, 1, LOONGV_PERM_PACKEV)
}
function loongv_lsx_vpackev_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 16, 1, LOONGV_PERM_PACKEV)
}
function loongv_lsx_vpackev_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 32, 1, LOONGV_PERM_PACKEV)
}
function loongv_lsx_vpackod_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 8, 1, LOONGV_PERM_PACKOD)
}
function loongv_lsx_vpackod_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 64, 1, LOONGV_PERM_PACKOD)
}
function loongv_lsx_vpackod_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 16, 1, LOONGV_PERM_PACKOD)
}
function loongv_lsx_vpackod_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 32, 1, LOONGV_PERM_PACKOD)
}
function loongv_lsx_vpcnt_b(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_PCNT, 8, true)
}
function loongv_lsx_vpcnt_d(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_PCNT, 64, true)
}
function loongv_lsx_vpcnt_h(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_PCNT, 16, true)
}
function loongv_lsx_vpcnt_w(a: [integer]) -> [integer] {
    return loongv_i_un(a, LOONGV_UN_PCNT, 32, true)
}
function loongv_lsx_vpermi_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_perm_imm(a, b, imm, 3, true)
}
function loongv_lsx_vpickev_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 8, 1, LOONGV_PERM_PICKEV)
}
function loongv_lsx_vpickev_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 64, 1, LOONGV_PERM_PICKEV)
}
function loongv_lsx_vpickev_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 16, 1, LOONGV_PERM_PICKEV)
}
function loongv_lsx_vpickev_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 32, 1, LOONGV_PERM_PICKEV)
}
function loongv_lsx_vpickod_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 8, 1, LOONGV_PERM_PICKOD)
}
function loongv_lsx_vpickod_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 64, 1, LOONGV_PERM_PICKOD)
}
function loongv_lsx_vpickod_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 16, 1, LOONGV_PERM_PICKOD)
}
function loongv_lsx_vpickod_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_perm_pair(a, b, 32, 1, LOONGV_PERM_PICKOD)
}
function loongv_lsx_vpickve2gr_b(a: [integer], imm: integer = 0) -> integer {
    return loongv_pickve2gr(a, imm, 8, true)
}
function loongv_lsx_vpickve2gr_bu(a: [integer], imm: integer = 0) -> integer {
    return loongv_pickve2gr(a, imm, 8, false)
}
function loongv_lsx_vpickve2gr_d(a: [integer], imm: integer = 0) -> integer {
    return loongv_pickve2gr(a, imm, 64, true)
}
function loongv_lsx_vpickve2gr_du(a: [integer], imm: integer = 0) -> integer {
    return loongv_pickve2gr(a, imm, 64, false)
}
function loongv_lsx_vpickve2gr_h(a: [integer], imm: integer = 0) -> integer {
    return loongv_pickve2gr(a, imm, 16, true)
}
function loongv_lsx_vpickve2gr_hu(a: [integer], imm: integer = 0) -> integer {
    return loongv_pickve2gr(a, imm, 16, false)
}
function loongv_lsx_vpickve2gr_w(a: [integer], imm: integer = 0) -> integer {
    return loongv_pickve2gr(a, imm, 32, true)
}
function loongv_lsx_vpickve2gr_wu(a: [integer], imm: integer = 0) -> integer {
    return loongv_pickve2gr(a, imm, 32, false)
}
function loongv_lsx_vreplgr2vr_b(value: integer) -> [integer] {
    return loongv_splat_lanes(value, 16, 8)
}
function loongv_lsx_vreplgr2vr_d(value: integer) -> [integer] {
    return loongv_splat_lanes(value, 2, 64)
}
function loongv_lsx_vreplgr2vr_h(value: integer) -> [integer] {
    return loongv_splat_lanes(value, 8, 16)
}
function loongv_lsx_vreplgr2vr_w(value: integer) -> [integer] {
    return loongv_splat_lanes(value, 4, 32)
}
function loongv_lsx_vrepli_b(imm: integer = 0) -> [integer] {
    return loongv_repli(imm, 16, 8)
}
function loongv_lsx_vrepli_d(imm: integer = 0) -> [integer] {
    return loongv_repli(imm, 2, 64)
}
function loongv_lsx_vrepli_h(imm: integer = 0) -> [integer] {
    return loongv_repli(imm, 8, 16)
}
function loongv_lsx_vrepli_w(imm: integer = 0) -> [integer] {
    return loongv_repli(imm, 4, 32)
}
function loongv_lsx_vreplve_b(a: [integer], idx: integer = 0) -> [integer] {
    return loongv_repl_lane(a, idx, 0)
}
function loongv_lsx_vreplve_d(a: [integer], idx: integer = 0) -> [integer] {
    return loongv_repl_lane(a, idx, 0)
}
function loongv_lsx_vreplve_h(a: [integer], idx: integer = 0) -> [integer] {
    return loongv_repl_lane(a, idx, 0)
}
function loongv_lsx_vreplve_w(a: [integer], idx: integer = 0) -> [integer] {
    return loongv_repl_lane(a, idx, 0)
}
function loongv_lsx_vreplvei_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_repl_lane(a, imm, 0)
}
function loongv_lsx_vreplvei_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_repl_lane(a, imm, 0)
}
function loongv_lsx_vreplvei_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_repl_lane(a, imm, 0)
}
function loongv_lsx_vreplvei_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_repl_lane(a, imm, 0)
}
function loongv_lsx_vrotr_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_ROR, 8, true)
}
function loongv_lsx_vrotr_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_ROR, 64, true)
}
function loongv_lsx_vrotr_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_ROR, 16, true)
}
function loongv_lsx_vrotr_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_ROR, 32, true)
}
function loongv_lsx_vrotri_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_ROR, 8, true)
}
function loongv_lsx_vrotri_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_ROR, 64, true)
}
function loongv_lsx_vrotri_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_ROR, 16, true)
}
function loongv_lsx_vrotri_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_ROR, 32, true)
}
function loongv_lsx_vsadd_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SADD, 8, true)
}
function loongv_lsx_vsadd_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SADD, 8, false)
}
function loongv_lsx_vsadd_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SADD, 64, true)
}
function loongv_lsx_vsadd_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SADD, 64, false)
}
function loongv_lsx_vsadd_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SADD, 16, true)
}
function loongv_lsx_vsadd_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SADD, 16, false)
}
function loongv_lsx_vsadd_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SADD, 32, true)
}
function loongv_lsx_vsadd_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SADD, 32, false)
}
function loongv_lsx_vsat_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SAT, 8, true)
}
function loongv_lsx_vsat_bu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SAT, 8, false)
}
function loongv_lsx_vsat_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SAT, 64, true)
}
function loongv_lsx_vsat_du(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SAT, 64, false)
}
function loongv_lsx_vsat_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SAT, 16, true)
}
function loongv_lsx_vsat_hu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SAT, 16, false)
}
function loongv_lsx_vsat_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SAT, 32, true)
}
function loongv_lsx_vsat_wu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SAT, 32, false)
}
function loongv_lsx_vseq_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SEQ, 8, true)
}
function loongv_lsx_vseq_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SEQ, 64, true)
}
function loongv_lsx_vseq_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SEQ, 16, true)
}
function loongv_lsx_vseq_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SEQ, 32, true)
}
function loongv_lsx_vseqi_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SEQI, 8, true)
}
function loongv_lsx_vseqi_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SEQI, 64, true)
}
function loongv_lsx_vseqi_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SEQI, 16, true)
}
function loongv_lsx_vseqi_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SEQI, 32, true)
}
function loongv_lsx_vshuf4i_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_shuf4i(a, imm, 8, 1)
}
function loongv_lsx_vshuf4i_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_shuf4i_d(a, b, true, imm)
}
function loongv_lsx_vshuf4i_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_shuf4i(a, imm, 16, 1)
}
function loongv_lsx_vshuf4i_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_shuf4i(a, imm, 32, 1)
}
function loongv_lsx_vshuf_b(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_shuf_lanes(c, a, b, 8, 1)
}
function loongv_lsx_vshuf_d(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_shuf_lanes(a, b, c, 64, 1)
}
function loongv_lsx_vshuf_h(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_shuf_lanes(a, b, c, 16, 1)
}
function loongv_lsx_vshuf_w(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return loongv_shuf_lanes(a, b, c, 32, 1)
}
function loongv_lsx_vsigncov_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SIGNCOV, 8, true)
}
function loongv_lsx_vsigncov_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SIGNCOV, 64, true)
}
function loongv_lsx_vsigncov_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SIGNCOV, 16, true)
}
function loongv_lsx_vsigncov_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SIGNCOV, 32, true)
}
function loongv_lsx_vsle_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLE, 8, true)
}
function loongv_lsx_vsle_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLE, 8, false)
}
function loongv_lsx_vsle_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLE, 64, true)
}
function loongv_lsx_vsle_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLE, 64, false)
}
function loongv_lsx_vsle_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLE, 16, true)
}
function loongv_lsx_vsle_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLE, 16, false)
}
function loongv_lsx_vsle_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLE, 32, true)
}
function loongv_lsx_vsle_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLE, 32, false)
}
function loongv_lsx_vslei_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLEI, 8, true)
}
function loongv_lsx_vslei_bu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLEI, 8, false)
}
function loongv_lsx_vslei_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLEI, 64, true)
}
function loongv_lsx_vslei_du(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLEI, 64, false)
}
function loongv_lsx_vslei_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLEI, 16, true)
}
function loongv_lsx_vslei_hu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLEI, 16, false)
}
function loongv_lsx_vslei_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLEI, 32, true)
}
function loongv_lsx_vslei_wu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLEI, 32, false)
}
function loongv_lsx_vsll_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SHL, 8, true)
}
function loongv_lsx_vsll_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SHL, 64, true)
}
function loongv_lsx_vsll_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SHL, 16, true)
}
function loongv_lsx_vsll_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SHL, 32, true)
}
function loongv_lsx_vslli_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SHL, 8, true)
}
function loongv_lsx_vslli_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SHL, 64, true)
}
function loongv_lsx_vslli_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SHL, 16, true)
}
function loongv_lsx_vslli_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SHL, 32, true)
}
function loongv_lsx_vsllwil_d_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_extwiden(a, 64, 32, true, false, true, imm)
}
function loongv_lsx_vsllwil_du_wu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_extwiden(a, 64, 32, false, false, true, imm)
}
function loongv_lsx_vsllwil_h_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_extwiden(a, 16, 8, true, false, true, imm)
}
function loongv_lsx_vsllwil_hu_bu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_extwiden(a, 16, 8, false, false, true, imm)
}
function loongv_lsx_vsllwil_w_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_extwiden(a, 32, 16, true, false, true, imm)
}
function loongv_lsx_vsllwil_wu_hu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_extwiden(a, 32, 16, false, false, true, imm)
}
function loongv_lsx_vslt_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLT, 8, true)
}
function loongv_lsx_vslt_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLT, 8, false)
}
function loongv_lsx_vslt_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLT, 64, true)
}
function loongv_lsx_vslt_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLT, 64, false)
}
function loongv_lsx_vslt_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLT, 16, true)
}
function loongv_lsx_vslt_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLT, 16, false)
}
function loongv_lsx_vslt_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLT, 32, true)
}
function loongv_lsx_vslt_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SLT, 32, false)
}
function loongv_lsx_vslti_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLTI, 8, true)
}
function loongv_lsx_vslti_bu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLTI, 8, false)
}
function loongv_lsx_vslti_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLTI, 64, true)
}
function loongv_lsx_vslti_du(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLTI, 64, false)
}
function loongv_lsx_vslti_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLTI, 16, true)
}
function loongv_lsx_vslti_hu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLTI, 16, false)
}
function loongv_lsx_vslti_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLTI, 32, true)
}
function loongv_lsx_vslti_wu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SLTI, 32, false)
}
function loongv_lsx_vsra_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRA, 8, true)
}
function loongv_lsx_vsra_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRA, 64, true)
}
function loongv_lsx_vsra_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRA, 16, true)
}
function loongv_lsx_vsra_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRA, 32, true)
}
function loongv_lsx_vsrai_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRA, 8, true)
}
function loongv_lsx_vsrai_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRA, 64, true)
}
function loongv_lsx_vsrai_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRA, 16, true)
}
function loongv_lsx_vsrai_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRA, 32, true)
}
function loongv_lsx_vsran_b_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, true, 0)
}
function loongv_lsx_vsran_h_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, true, 0)
}
function loongv_lsx_vsran_w_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, true, 0)
}
function loongv_lsx_vsrani_b_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, true, 0)
}
function loongv_lsx_vsrani_d_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, true, 0)
}
function loongv_lsx_vsrani_h_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, true, 0)
}
function loongv_lsx_vsrani_w_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, true, 0)
}
function loongv_lsx_vsrar_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRAR, 8, true)
}
function loongv_lsx_vsrar_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRAR, 64, true)
}
function loongv_lsx_vsrar_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRAR, 16, true)
}
function loongv_lsx_vsrar_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRAR, 32, true)
}
function loongv_lsx_vsrari_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRAR, 8, true)
}
function loongv_lsx_vsrari_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRAR, 64, true)
}
function loongv_lsx_vsrari_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRAR, 16, true)
}
function loongv_lsx_vsrari_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRAR, 32, true)
}
function loongv_lsx_vsrarn_b_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, true, 1)
}
function loongv_lsx_vsrarn_h_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, true, 1)
}
function loongv_lsx_vsrarn_w_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, true, 1)
}
function loongv_lsx_vsrarni_b_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, true, 1)
}
function loongv_lsx_vsrarni_d_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, true, 1)
}
function loongv_lsx_vsrarni_h_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, true, 1)
}
function loongv_lsx_vsrarni_w_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, true, 1)
}
function loongv_lsx_vsrl_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRL, 8, true)
}
function loongv_lsx_vsrl_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRL, 64, true)
}
function loongv_lsx_vsrl_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRL, 16, true)
}
function loongv_lsx_vsrl_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRL, 32, true)
}
function loongv_lsx_vsrli_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRL, 8, true)
}
function loongv_lsx_vsrli_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRL, 64, true)
}
function loongv_lsx_vsrli_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRL, 16, true)
}
function loongv_lsx_vsrli_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRL, 32, true)
}
function loongv_lsx_vsrln_b_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, true, 2)
}
function loongv_lsx_vsrln_h_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, true, 2)
}
function loongv_lsx_vsrln_w_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, true, 2)
}
function loongv_lsx_vsrlni_b_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, true, 2)
}
function loongv_lsx_vsrlni_d_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, true, 2)
}
function loongv_lsx_vsrlni_h_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, true, 2)
}
function loongv_lsx_vsrlni_w_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, true, 2)
}
function loongv_lsx_vsrlr_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRLR, 8, true)
}
function loongv_lsx_vsrlr_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRLR, 64, true)
}
function loongv_lsx_vsrlr_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRLR, 16, true)
}
function loongv_lsx_vsrlr_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_shift(a, b, false, 0, LOONGV_SH_SRLR, 32, true)
}
function loongv_lsx_vsrlri_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRLR, 8, true)
}
function loongv_lsx_vsrlri_d(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRLR, 64, true)
}
function loongv_lsx_vsrlri_h(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRLR, 16, true)
}
function loongv_lsx_vsrlri_w(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_shift(a, a, true, imm, LOONGV_SH_SRLR, 32, true)
}
function loongv_lsx_vsrlrn_b_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, true, 3)
}
function loongv_lsx_vsrlrn_h_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, true, 3)
}
function loongv_lsx_vsrlrn_w_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, true, 3)
}
function loongv_lsx_vsrlrni_b_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, true, 3)
}
function loongv_lsx_vsrlrni_d_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, true, 3)
}
function loongv_lsx_vsrlrni_h_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, true, 3)
}
function loongv_lsx_vsrlrni_w_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, true, 3)
}
function loongv_lsx_vssran_b_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, true, 4)
}
function loongv_lsx_vssran_bu_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, false, 4)
}
function loongv_lsx_vssran_h_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, true, 4)
}
function loongv_lsx_vssran_hu_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, false, 4)
}
function loongv_lsx_vssran_w_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, true, 4)
}
function loongv_lsx_vssran_wu_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, false, 4)
}
function loongv_lsx_vssrani_b_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, true, 4)
}
function loongv_lsx_vssrani_bu_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, false, 4)
}
function loongv_lsx_vssrani_d_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, true, 4)
}
function loongv_lsx_vssrani_du_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, false, 4)
}
function loongv_lsx_vssrani_h_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, true, 4)
}
function loongv_lsx_vssrani_hu_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, false, 4)
}
function loongv_lsx_vssrani_w_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, true, 4)
}
function loongv_lsx_vssrani_wu_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, false, 4)
}
function loongv_lsx_vssrarn_b_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, true, 5)
}
function loongv_lsx_vssrarn_bu_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, false, 5)
}
function loongv_lsx_vssrarn_h_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, true, 5)
}
function loongv_lsx_vssrarn_hu_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, false, 5)
}
function loongv_lsx_vssrarn_w_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, true, 5)
}
function loongv_lsx_vssrarn_wu_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, false, 5)
}
function loongv_lsx_vssrarni_b_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, true, 5)
}
function loongv_lsx_vssrarni_bu_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, false, 5)
}
function loongv_lsx_vssrarni_d_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, true, 5)
}
function loongv_lsx_vssrarni_du_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, false, 5)
}
function loongv_lsx_vssrarni_h_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, true, 5)
}
function loongv_lsx_vssrarni_hu_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, false, 5)
}
function loongv_lsx_vssrarni_w_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, true, 5)
}
function loongv_lsx_vssrarni_wu_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, false, 5)
}
function loongv_lsx_vssrln_b_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, true, 6)
}
function loongv_lsx_vssrln_bu_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, false, 6)
}
function loongv_lsx_vssrln_h_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, true, 6)
}
function loongv_lsx_vssrln_hu_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, false, 6)
}
function loongv_lsx_vssrln_w_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, true, 6)
}
function loongv_lsx_vssrln_wu_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, false, 6)
}
function loongv_lsx_vssrlni_b_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, true, 6)
}
function loongv_lsx_vssrlni_bu_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, false, 6)
}
function loongv_lsx_vssrlni_d_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, true, 6)
}
function loongv_lsx_vssrlni_du_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, false, 6)
}
function loongv_lsx_vssrlni_h_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, true, 6)
}
function loongv_lsx_vssrlni_hu_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, false, 6)
}
function loongv_lsx_vssrlni_w_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, true, 6)
}
function loongv_lsx_vssrlni_wu_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, false, 6)
}
function loongv_lsx_vssrlrn_b_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, true, 7)
}
function loongv_lsx_vssrlrn_bu_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 8, 16, false, 7)
}
function loongv_lsx_vssrlrn_h_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, true, 7)
}
function loongv_lsx_vssrlrn_hu_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 16, 32, false, 7)
}
function loongv_lsx_vssrlrn_w_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, true, 7)
}
function loongv_lsx_vssrlrn_wu_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_narrow_reg(a, b, 32, 64, false, 7)
}
function loongv_lsx_vssrlrni_b_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, true, 7)
}
function loongv_lsx_vssrlrni_bu_h(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 8, 16, false, 7)
}
function loongv_lsx_vssrlrni_d_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, true, 7)
}
function loongv_lsx_vssrlrni_du_q(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_q_narrow_imm(a, b, imm, false, 7)
}
function loongv_lsx_vssrlrni_h_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, true, 7)
}
function loongv_lsx_vssrlrni_hu_w(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 16, 32, false, 7)
}
function loongv_lsx_vssrlrni_w_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, true, 7)
}
function loongv_lsx_vssrlrni_wu_d(a: [integer], b: [integer], imm: integer = 0) -> [integer] {
    return loongv_narrow_imm(a, b, imm, 32, 64, false, 7)
}
function loongv_lsx_vssub_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SSUB, 8, true)
}
function loongv_lsx_vssub_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SSUB, 8, false)
}
function loongv_lsx_vssub_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SSUB, 64, true)
}
function loongv_lsx_vssub_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SSUB, 64, false)
}
function loongv_lsx_vssub_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SSUB, 16, true)
}
function loongv_lsx_vssub_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SSUB, 16, false)
}
function loongv_lsx_vssub_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SSUB, 32, true)
}
function loongv_lsx_vssub_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SSUB, 32, false)
}
function loongv_lsx_vst(a: [integer], mutable mem: [integer], offset: integer = 0) -> unit {
    loongv_store_vec(a, mem, offset, 128)
    return
}
function loongv_lsx_vstelm_b(a: [integer], mutable mem: [integer], offset: integer = 0, lane: integer = 0) -> unit {
    loongv_store_elm(a, mem, 0, offset, lane, 8)
    return
}
function loongv_lsx_vstelm_d(a: [integer], mutable mem: [integer], offset: integer = 0, lane: integer = 0) -> unit {
    loongv_store_elm(a, mem, 0, offset, lane, 64)
    return
}
function loongv_lsx_vstelm_h(a: [integer], mutable mem: [integer], offset: integer = 0, lane: integer = 0) -> unit {
    loongv_store_elm(a, mem, 0, offset, lane, 16)
    return
}
function loongv_lsx_vstelm_w(a: [integer], mutable mem: [integer], offset: integer = 0, lane: integer = 0) -> unit {
    loongv_store_elm(a, mem, 0, offset, lane, 32)
    return
}
function loongv_lsx_vstx(a: [integer], mutable mem: [integer], offset: integer = 0) -> unit {
    loongv_store_vec(a, mem, offset, 128)
    return
}
function loongv_lsx_vsub_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SUB, 8, true)
}
function loongv_lsx_vsub_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SUB, 64, true)
}
function loongv_lsx_vsub_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SUB, 16, true)
}
function loongv_lsx_vsub_q(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_add(a, b, true)
}
function loongv_lsx_vsub_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_SUB, 32, true)
}
function loongv_lsx_vsubi_bu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SUBI, 8, false)
}
function loongv_lsx_vsubi_du(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SUBI, 64, false)
}
function loongv_lsx_vsubi_hu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SUBI, 16, false)
}
function loongv_lsx_vsubi_wu(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_SUBI, 32, false)
}
function loongv_lsx_vsubwev_d_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 64, 32, true, true, false)
}
function loongv_lsx_vsubwev_d_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 64, 32, false, false, false)
}
function loongv_lsx_vsubwev_h_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 16, 8, true, true, false)
}
function loongv_lsx_vsubwev_h_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 16, 8, false, false, false)
}
function loongv_lsx_vsubwev_q_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_SUB, true, true, false)
}
function loongv_lsx_vsubwev_q_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_SUB, false, false, false)
}
function loongv_lsx_vsubwev_w_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 32, 16, true, true, false)
}
function loongv_lsx_vsubwev_w_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 32, 16, false, false, false)
}
function loongv_lsx_vsubwod_d_w(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 64, 32, true, true, true)
}
function loongv_lsx_vsubwod_d_wu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 64, 32, false, false, true)
}
function loongv_lsx_vsubwod_h_b(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 16, 8, true, true, true)
}
function loongv_lsx_vsubwod_h_bu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 16, 8, false, false, true)
}
function loongv_lsx_vsubwod_q_d(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_SUB, true, true, true)
}
function loongv_lsx_vsubwod_q_du(a: [integer], b: [integer]) -> [integer] {
    return loongv_q_evenodd(a, b, LOONGV_BIN_SUB, false, false, true)
}
function loongv_lsx_vsubwod_w_h(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 32, 16, true, true, true)
}
function loongv_lsx_vsubwod_w_hu(a: [integer], b: [integer]) -> [integer] {
    return loongv_widen_evenodd(a, b, LOONGV_BIN_SUB, 32, 16, false, false, true)
}
function loongv_lsx_vxor_v(a: [integer], b: [integer]) -> [integer] {
    return loongv_i_bin(a, b, LOONGV_BIN_XOR, 8, false)
}
function loongv_lsx_vxori_b(a: [integer], imm: integer = 0) -> [integer] {
    return loongv_i_imm(a, imm, LOONGV_IMM_XORI, 8, false)
}

// ---- privileged/system instruction software model ---------------------------
//
// LoongArch privileged state (CSRs, IO-CSRs, FCSR registers, software
// page-walk and trap counters) is not reachable from ordinary portable X
// code, so this module maintains a deterministic software architectural
// state (sparse maps for the 14-bit CSR and IO-CSR address spaces).  Timer
// reads use the runtime monotonic nanosecond clock (stable counter); the
// counter id is 0 for the software core.
record LoongvState {
    csr: [{integer: integer}],
    iocsr: [{integer: integer}],
    fcsr: [integer],
    control: [integer],
}

// control slots: 0 syscall_count, 1 syscall_last, 2 dbar_count,
// 3 ibar_count, 4 cacop_count, 5 last_dir, 6 last_pte, 7 barrier_epoch
constant LOONGV_STATE = LoongvState(csr: [{}], iocsr: [{}], fcsr: [0, 0, 0, 0, 0, 0, 0, 0], control: [0, 0, 0, 0, 0, 0, 0, 0])

function loongv_state_csr_map() -> {integer: integer} {
    let m = LOONGV_STATE.csr[0]
    return m
}

function loongv_csr_read_raw(csr: integer) -> integer {
    let key = csr & 16383
    let m = LOONGV_STATE.csr[0]
    if key in m then { return m[key] }
    return 0
}

function loongv_csr_write_raw(csr: integer, value: integer) -> unit {
    let mutable maps = LOONGV_STATE.csr
    let mutable m = maps[0]
    m[csr & 16383] = value
}

function loongv_cpucfg(index: integer) -> integer {
    // Software core CPUCFG model: word 0 is the model PRID, word 1 the
    // feature bitmap (CPUCFG|FPU|LSX|LASX|CRC), words 4/5/6 report a
    // 64-byte cache line and 64-entry TLB/ICache geometry.
    if index == 0 then { return 1 }
    if index == 1 then { return 31 }
    if index == 4 then { return 64 }
    if index == 5 then { return 64 }
    if index == 6 then { return 64 }
    return 0
}
function loongv_brk(imm: integer = 0) -> unit {
    _runtime_fail("loongv: brk")
}
function loongv_dbar(imm: integer = 0) -> unit {
    let (status, payload) = _runtime_sync_fence(4)
    let mutable c = LOONGV_STATE.control
    c[2] = c[2] + 1
    return
}
function loongv_ibar(imm: integer = 0) -> unit {
    let (status, payload) = _runtime_sync_fence(4)
    let mutable c = LOONGV_STATE.control
    c[3] = c[3] + 1
    return
}
function loongv_syscall(imm: integer = 0) -> unit {
    let mutable c = LOONGV_STATE.control
    c[0] = c[0] + 1
    c[1] = imm
    return
}
function loongv_asrtle(a: integer, b: integer) -> unit {
    if a > b then { _runtime_fail("loongv: asrtle assertion failed") }
    return
}
function loongv_asrtgt(a: integer, b: integer) -> unit {
    if a <= b then { _runtime_fail("loongv: asrtgt assertion failed") }
    return
}
function loongv_cacop(addr: integer, imm5: integer = 0, imm12: integer = 0) -> unit {
    let (status, payload) = _runtime_sync_fence(4)
    let mutable c = LOONGV_STATE.control
    c[4] = c[4] + 1
    return
}
function loongv_csrrd(imm: integer = 0) -> integer {
    return loongv_csr_read_raw(imm)
}
function loongv_csrwr(value: integer, imm: integer = 0) -> integer {
    let old = loongv_csr_read_raw(imm)
    loongv_csr_write_raw(imm, value)
    return old
}
function loongv_csrxchg(value: integer, mask: integer, imm: integer = 0) -> integer {
    let old = loongv_csr_read_raw(imm)
    let next = (old & (mask ^ -1)) | (value & mask)
    loongv_csr_write_raw(imm, next)
    return old
}
function loongv_frecipe_s(x: float) -> float {
    return arch.f32(1.0 / x)
}
function loongv_frecipe_d(x: float) -> float {
    return 1.0 / x
}
function loongv_frsqrte_s(x: float) -> float {
    return arch.f32(1.0 / math.sqrt(x))
}
function loongv_frsqrte_d(x: float) -> float {
    return 1.0 / math.sqrt(x)
}
function loongv_iocsr_read_raw(addr: integer) -> integer {
    let m = LOONGV_STATE.iocsr[0]
    if addr in m then { return m[addr] }
    return 0
}
function loongv_iocsr_write_raw(addr: integer, value: integer) -> unit {
    let mutable maps = LOONGV_STATE.iocsr
    let mutable m = maps[0]
    m[addr] = value
}
function loongv_iocsrrd_b(addr: integer) -> integer {
    return arch.ux(loongv_iocsr_read_raw(addr), 8)
}
function loongv_iocsrrd_h(addr: integer) -> integer {
    return arch.ux(loongv_iocsr_read_raw(addr), 16)
}
function loongv_iocsrrd_w(addr: integer) -> integer {
    return arch.ux(loongv_iocsr_read_raw(addr), 32)
}
function loongv_iocsrrd_d(addr: integer) -> integer {
    return loongv_iocsr_read_raw(addr)
}
function loongv_iocsrwr_b(value: integer, addr: integer) -> unit {
    let old = loongv_iocsr_read_raw(addr) & (255 ^ -1)
    loongv_iocsr_write_raw(addr, old | arch.ux(value, 8))
}
function loongv_iocsrwr_h(value: integer, addr: integer) -> unit {
    let old = loongv_iocsr_read_raw(addr) & (65535 ^ -1)
    loongv_iocsr_write_raw(addr, old | arch.ux(value, 16))
}
function loongv_iocsrwr_w(value: integer, addr: integer) -> unit {
    let old = loongv_iocsr_read_raw(addr) & (4294967295 ^ -1)
    loongv_iocsr_write_raw(addr, old | arch.ux(value, 32))
}
function loongv_iocsrwr_d(value: integer, addr: integer) -> unit {
    loongv_iocsr_write_raw(addr, value)
}
function loongv_ldpte(addr: integer, imm: integer = 0) -> unit {
    let mutable c = LOONGV_STATE.control
    let dir = c[5]
    let pte = (dir & (4095 ^ -1)) | (addr & 4095) | 1
    c[6] = pte
    return
}
function loongv_lddir(addr: integer, imm: integer = 0) -> integer {
    let page = (addr >> 12) & 281474976710655
    let entry = ((page << 12) | ((imm & 3) << 3) | 1) & 9223372036854775807
    let mutable c = LOONGV_STATE.control
    c[5] = entry
    return entry
}
function loongv_movfcsr2gr(imm: integer = 0) -> integer {
    let idx = imm & 7
    return LOONGV_STATE.fcsr[idx]
}
function loongv_movgr2fcsr(value: integer, imm: integer = 0) -> unit {
    let idx = imm & 7
    let mutable f = LOONGV_STATE.fcsr
    f[idx] = value & 4294967295
    return
}
function loongv_rdtimel_w() -> (integer, integer) {
    let t = _runtime_time_monotonic_ns() & 4294967295
    return (arch.sx(arch.ux(t, 32), 32), 0)
}
function loongv_rdtimeh_w() -> (integer, integer) {
    let t = _runtime_time_monotonic_ns()
    let hi = arch.ushr(t, 32, 64) & 4294967295
    return (arch.sx(arch.ux(hi, 32), 32), 0)
}
function loongv_rdtime_d() -> (integer, integer) {
    let t = _runtime_time_monotonic_ns()
    return (t, 0)
}
function loongv_syscall_count() -> integer {
    return LOONGV_STATE.control[0]
}
function loongv_syscall_last() -> integer {
    return LOONGV_STATE.control[1]
}
function loongv_barrier_count(kind: integer = 2) -> integer {
    let idx = kind & 7
    return LOONGV_STATE.control[idx]
}
function loongv_ldpte_value() -> integer {
    return LOONGV_STATE.control[6]
}
function loongv_crc_w_b_w(data: integer, crc: integer = 0) -> integer {
    return loongv_crc_step(crc, data, 1, 3988292384)
}
function loongv_crc_w_h_w(data: integer, crc: integer = 0) -> integer {
    return loongv_crc_step(crc, data, 2, 3988292384)
}
function loongv_crc_w_w_w(data: integer, crc: integer = 0) -> integer {
    return loongv_crc_step(crc, data, 4, 3988292384)
}
function loongv_crc_w_d_w(data: integer, crc: integer = 0) -> integer {
    return loongv_crc_step(crc, data, 8, 3988292384)
}
function loongv_crcc_w_b_w(data: integer, crc: integer = 0) -> integer {
    return loongv_crc_step(crc, data, 1, 2197175160)
}
function loongv_crcc_w_h_w(data: integer, crc: integer = 0) -> integer {
    return loongv_crc_step(crc, data, 2, 2197175160)
}
function loongv_crcc_w_w_w(data: integer, crc: integer = 0) -> integer {
    return loongv_crc_step(crc, data, 4, 2197175160)
}
function loongv_crcc_w_d_w(data: integer, crc: integer = 0) -> integer {
    return loongv_crc_step(crc, data, 8, 2197175160)
}
