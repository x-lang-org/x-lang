// X standard library: Rust core::arch::x86/x86_64 remaining capability layer
// (module x86half)
//
// Representation:
//   * Binary16 / bfloat16 packed vectors (__m128h/__m256h/__m512h and
//     __m128bh/__m256bh/__m512bh) are X lists of 16-bit lane bit patterns
//     (integers 0..65535); __m128 has 8 lanes, __m256 has 16, __m512 has 32.
//   * Scalar f16 uses f16x.F16; scalar bf16 uses X86BF16.
//   * Integer/float vectors follow the arch.x conventions ([integer] lanes or
//     [float] binary32 lanes). Masks are integers (bit i selects lane i).
//   * Memory is a list of bytes ([integer]) plus a byte offset; pointers are
//     represented by (mem, offset) and mutable memory parameters permit writes.
//   * Immediates (Rust const generics) are trailing integer parameters.
//   * AMX tile state is either an explicit X86Tile1024i (16 rows of 64 bytes,
//     flat byte list) or the modeled architectural tile file used by the
//     high-level _tile_* intrinsics.

module x86half

import arch
import bits
import f16x
import int128
import limits
import math
import sync
import threadx

alias X86Half128 = [integer]
alias X86Half256 = [integer]
alias X86Half512 = [integer]
alias X86Bf16x8 = [integer]
alias X86Bf16x16 = [integer]
alias X86Bf16x32 = [integer]

record X86BF16 {
    bits: integer,
}

record X86CpuidResult {
    eax: integer,
    ebx: integer,
    ecx: integer,
    edx: integer,
}

record X86Tile1024i {
    data: [integer],
}

// Shadow/fallback state.  MXCSR and XCR0 are read/written with the real x86
// primitives; the transactional-memory shadow is a deterministic software
// fallback used only when CPUID reports RTM is unavailable (and XCR0 shadow is
// used only on platforms without OSXSAVE).
constant X86HALF_MXCSR: [integer] = [8064]
constant X86HALF_XCR: [integer] = [7]
constant X86HALF_TXN: [integer] = [0, 0]
constant X86HALF_TILES: [[integer]] = []
constant X86HALF_TILE_CFG: [integer] = []
constant X86HALF_IWKEY: [integer] = []
constant X86HALF_CMPXCHG_LOCK: [SyncAtomicInteger] = []

// ---------------------------------------------------------------------------
// binary32 / binary16 / bfloat16 scalar software primitives
// ---------------------------------------------------------------------------

function x86half_f32(x: float) -> float {
    return math_f32_from_bits((math_f32_bits_from_float(x) as integer) & 4294967295) as float
}

function x86half_f32_bits(x: float) -> integer {
    return (math_f32_bits_from_float(x) as integer) & 4294967295
}

function x86half_f32_of_bits(b: integer) -> float {
    return math_f32_from_bits(b & 4294967295) as float
}

function x86half_f16_bits(x: F16) -> integer {
    return x.bits & 65535
}

function x86half_mkf16(bits: integer) -> F16 {
    return F16(bits: bits & 65535)
}

function x86half_bf16_to_bits(x: X86BF16) -> integer {
    return x.bits & 65535
}

function x86half_bf16_from_bits(bits: integer) -> X86BF16 {
    return X86BF16(bits: bits & 65535)
}

function x86half_mxcsr_get() -> integer {
    // Real STMXCSR through the runtime primitive; mirror the value in the
    // software shadow so internal helpers stay consistent.
    let v = _runtime_x86_get_mxcsr() & 65535
    let mutable g = X86HALF_MXCSR
    g[0] = v
    return v
}

function x86half_mxcsr_set(val: integer) {
    let v = val & 65535
    // Real LDMXCSR through the runtime primitive.  All 16 low bits are
    // architectural MXCSR state; mask reserved upper bits before loading.
    _runtime_x86_set_mxcsr(v)
    let mutable g = X86HALF_MXCSR
    g[0] = v
}

function x86half_rc(imm: integer) -> integer {
    if (imm & 4) != 0 then {
        return (_runtime_x86_get_mxcsr() >> 13) & 3
    }
    return imm & 3
}

function x86half_h2f(h: integer) -> float {
    let b = h & 65535
    let s = (b >> 15) & 1
    let e = (b >> 10) & 31
    let f = b & 1023
    if e == 0 then {
        if f == 0 then {
            if s == 1 then { return -0.0 }
            return 0.0
        }
        let v = math.ldexp(f as float, -24)
        if s == 1 then { return -v }
        return v
    }
    if e == 31 then {
        if f == 0 then {
            if s == 1 then { return -math.inf(0) }
            return math.inf(0)
        }
        return math.nan()
    }
    let v = math.ldexp(1024.0 + (f as float), e - 25)
    if s == 1 then { return -v }
    return v
}

function x86half_f2h_tiny(sign: integer, rc: integer) -> integer {
    if rc == 1 and sign == 1 then {
        return 32769
    }
    if rc == 2 and sign == 0 then {
        return 1
    }
    return sign << 15
}

function x86half_f2h_ovf(sign: integer, rc: integer) -> integer {
    let mutable inf = false
    if rc == 0 then {
        inf = true
    } else if rc == 1 then {
        if sign == 1 then { inf = true }
    } else if rc == 2 then {
        if sign == 0 then { inf = true }
    }
    if inf then {
        return (sign << 15) | 31744
    }
    return (sign << 15) | 31743
}

function x86half_rshift_round(sig: integer, shift: integer, rc: integer, sign: integer) -> integer {
    if shift <= 0 then {
        return sig
    }
    let q = arch.ushr(sig, shift, 64)
    let rem = sig - (q << shift)
    let mutable inc = false
    if rc == 0 then {
        let half = 1 << (shift - 1)
        if rem > half or (rem == half and (q & 1) == 1) then {
            inc = true
        }
    } else if rc == 1 then {
        if sign == 1 and rem != 0 then { inc = true }
    } else if rc == 2 then {
        if sign == 0 and rem != 0 then { inc = true }
    }
    if inc then { return q + 1 }
    return q
}

// Convert an X float (double value) to IEEE binary16 bits using rounding mode:
// 0 nearest-even, 1 floor/down, 2 ceil/up, 3 truncate/toward zero.
function x86half_f2h_bits(x: float, rc: integer) -> integer {
    let b = math.to_bits(x)
    let sign = arch.ushr(b, 63, 64) & 1
    let exp = arch.ushr(b, 52, 64) & 2047
    let frac = b & 4503599627370495
    if exp == 2047 then {
        if frac != 0 then {
            return (sign << 15) | 32256
        }
        return (sign << 15) | 31744
    }
    if exp == 0 then {
        if frac == 0 then {
            return sign << 15
        }
        return x86half_f2h_tiny(sign, rc)
    }
    let e = exp - 1023
    let sig = 4503599627370496 | frac
    if e > 15 then {
        return x86half_f2h_ovf(sign, rc)
    }
    if e >= -14 then {
        let hsig0 = x86half_rshift_round(sig, 42, rc, sign)
        let mutable hsig = hsig0
        let mutable ee = e
        if hsig >= 2048 then {
            hsig = 1024
            ee += 1
        }
        if ee > 15 then {
            return x86half_f2h_ovf(sign, rc)
        }
        return (sign << 15) | ((ee + 15) << 10) | (hsig & 1023)
    }
    if e < -25 then {
        return x86half_f2h_tiny(sign, rc)
    }
    let shift = 28 - e
    let m = x86half_rshift_round(sig, shift, rc, sign)
    if m >= 1024 then {
        return (sign << 15) | 1024
    }
    return (sign << 15) | m
}

function x86half_f32_to_hbits(x: float, rc: integer) -> integer {
    return x86half_f2h_bits(x86half_f32(x), rc)
}

function x86half_h2f32(h: integer) -> float {
    return x86half_h2f(h)
}

function x86half_bf16_to_f32(h: integer) -> float {
    return x86half_f32_of_bits((h & 65535) << 16)
}

function x86half_bf16_ovf(sign: integer, rc: integer) -> integer {
    let mutable inf = false
    if rc == 0 then {
        inf = true
    } else if rc == 1 then {
        if sign == 1 then { inf = true }
    } else if rc == 2 then {
        if sign == 0 then { inf = true }
    }
    if inf then {
        return (sign << 15) | 32640
    }
    return (sign << 15) | 32639
}

function x86half_f32_to_bf16_bits(x: float, rc: integer) -> integer {
    let xf = x86half_f32(x)
    let b = x86half_f32_bits(xf)
    let sign = (b >> 31) & 1
    let exp = (b >> 23) & 255
    let frac = b & 8388607
    if exp == 255 then {
        if frac != 0 then {
            return (sign << 15) | ((b >> 16) & 32767) | 64
        }
        return (sign << 15) | 32640
    }
    let q0 = (b >> 16) & 32767
    let rem = b & 65535
    let mutable inc = false
    if rc == 0 then {
        if rem > 32768 or (rem == 32768 and (q0 & 1) == 1) then { inc = true }
    } else if rc == 1 then {
        if sign == 1 and rem != 0 then { inc = true }
    } else if rc == 2 then {
        if sign == 0 and rem != 0 then { inc = true }
    }
    let mutable q = q0
    if inc then { q += 1 }
    if q >= 32640 then {
        return x86half_bf16_ovf(sign, rc)
    }
    return (sign << 15) | q
}

// Float/double -> integer conversion with x86 indefinite/out-of-range handling.
function x86half_rint(x: float, rc: integer) -> float {
    if rc == 0 then {
        return math.round_ties_even(x)
    }
    if rc == 1 then {
        return math.floor(x)
    }
    if rc == 2 then {
        return math.ceil(x)
    }
    return math.trunc(x)
}

function x86half_f2i_one(x: float, dst_w: integer, unsigned: boolean, rc: integer) -> integer {
    if math.is_nan(x) then {
        if dst_w >= 64 then { return limits.INTEGER_MIN }
        if dst_w == 32 then { return 2147483648 }
        return 32768
    }
    let r = x86half_rint(x, rc)
    if unsigned then {
        if r <= -1.0 then {
            return 0
        }
        if dst_w <= 16 then {
            if r >= 65536.0 then { return 65535 }
            return (r as integer) & 65535
        }
        if dst_w == 32 then {
            if r >= 4294967296.0 then { return 4294967295 }
            return (r as integer) & 4294967295
        }
        if r >= 18446744073709551616.0 then {
            return -1
        }
        if r >= 9223372036854775808.0 then {
            let low = (r - 9223372036854775808.0) as integer
            let (sum, _carry) = bits.add(limits.INTEGER_MIN, low)
            return sum
        }
        return r as integer
    }
    if dst_w <= 16 then {
        if r >= 32768.0 or r < -32768.0 then { return 32768 }
        return (r as integer) & 65535
    }
    if dst_w == 32 then {
        if r >= 2147483648.0 or r < -2147483648.0 then { return 2147483648 }
        return (r as integer) & 4294967295
    }
    if r >= 9223372036854775808.0 or r < -9223372036854775808.0 then {
        return limits.INTEGER_MIN
    }
    return r as integer
}

function x86half_i_to_f(v: integer, src_w: integer, unsigned: boolean) -> float {
    if unsigned then {
        if src_w >= 64 and v < 0 then {
            let low = v - limits.INTEGER_MIN
            return (low as float) + 9223372036854775808.0
        }
        if src_w < 64 then {
            return (v & bits.mask(src_w)) as float
        }
        return v as float
    }
    if src_w < 64 then {
        return arch.sx(v, src_w) as float
    }
    return v as float
}

function x86half_i_to_hbits(v: integer, src_w: integer, unsigned: boolean, rc: integer) -> integer {
    return x86half_f2h_bits(x86half_i_to_f(v, src_w, unsigned), rc)
}

function x86half_lane16(v: [integer], i: integer, nlanes: integer) -> integer {
    if v.length() >= nlanes and i < v.length() then {
        return v[i] & 65535
    }
    let j = i / 2
    if j < v.length() then {
        if (i & 1) == 0 then {
            return v[j] & 65535
        }
        return (v[j] >> 16) & 65535
    }
    return 0
}

function x86half_list_i(v: [integer], i: integer, fallback: integer) -> integer {
    if i >= 0 and i < v.length() then { return v[i] }
    return fallback
}

function x86half_list_f(v: [float], i: integer, fallback: float) -> float {
    if i >= 0 and i < v.length() then { return v[i] }
    return fallback
}

function x86half_unpack16(v: [integer], n: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    if v.length() >= n then {
        while i < n {
            out.push(v[i] & 65535)
            i += 1
        }
        return out
    }
    let mutable j = 0
    while j < v.length() and out.length() < n {
        out.push(v[j] & 65535)
        if out.length() < n then {
            out.push((v[j] >> 16) & 65535)
        }
        j += 1
    }
    while out.length() < n {
        out.push(0)
    }
    return out
}

function x86half_hmin_bits(a: integer, b: integer) -> integer {
    let x = x86half_h2f(a)
    let y = x86half_h2f(b)
    if math.is_nan(x) or math.is_nan(y) then { return b }
    if x == 0.0 and y == 0.0 then {
        if ((a | b) & 32768) != 0 then { return 32768 }
        return 0
    }
    if x < y then { return a }
    return b
}

function x86half_hmax_bits(a: integer, b: integer) -> integer {
    let x = x86half_h2f(a)
    let y = x86half_h2f(b)
    if math.is_nan(x) or math.is_nan(y) then { return b }
    if x == 0.0 and y == 0.0 then {
        if (a & 32768) != 0 and (b & 32768) != 0 then { return 32768 }
        return 0
    }
    if x > y then { return a }
    return b
}

function x86half_hbin(a: integer, b: integer, op: integer, rc: integer) -> integer {
    if op == 4 then { return x86half_hmin_bits(a, b) }
    if op == 5 then { return x86half_hmax_bits(a, b) }
    let x = x86half_h2f(a)
    let y = x86half_h2f(b)
    let mutable r = 0.0
    if op == 0 then {
        r = x + y
    } else if op == 1 then {
        r = x - y
    } else if op == 2 then {
        r = x * y
    } else if op == 3 then {
        r = x / y
    } else {
        r = x
    }
    return x86half_f2h_bits(r, rc)
}

function x86half_hun(a: integer, op: integer, rc: integer, imm: integer, norm: integer, sign: integer) -> integer {
    if op == 3 then { return a & 32767 }
    if op == 4 then { return (a & 65535) ^ 32768 }
    let x = x86half_h2f(a)
    if op == 0 then {
        return x86half_f2h_bits(math.sqrt(x), rc)
    }
    if op == 1 then {
        return x86half_f2h_bits(1.0 / x, rc)
    }
    if op == 2 then {
        return x86half_f2h_bits(1.0 / math.sqrt(x), rc)
    }
    if op == 5 then {
        let r = arch.r2_roundscale_one(x, imm, false)
        return x86half_f2h_bits(r, 0)
    }
    if op == 6 then {
        let r = arch.r2_reduce_one(x, imm, false)
        return x86half_f2h_bits(r, 0)
    }
    if op == 7 then {
        let r = math.logb(x)
        return x86half_f2h_bits(r, 0)
    }
    if op == 8 then {
        let mix = (sign << 2) | norm
        let r = arch.r2_getmant_one(x, mix, false)
        return x86half_f2h_bits(r, 0)
    }
    return a
}

function x86half_hfma3(a: integer, b: integer, c: integer, op: integer, rc: integer, odd: boolean) -> integer {
    let x = x86half_h2f(a)
    let y = x86half_h2f(b)
    let z = x86half_h2f(c)
    let mutable addend = z
    let mutable negprod = false
    if op == 1 then {
        addend = -z
    } else if op == 2 then {
        negprod = true
    } else if op == 3 then {
        negprod = true
        addend = -z
    } else if op == 4 then {
        if odd then { addend = -z }
    } else if op == 5 then {
        if arch.notb(odd) then { addend = -z }
    }
    let mutable r = 0.0
    if negprod then {
        r = math.fma(-x, y, addend)
    } else {
        r = math.fma(x, y, addend)
    }
    return x86half_f2h_bits(r, rc)
}

function x86half_hscalef(a: integer, b: integer, rc: integer) -> integer {
    let x = x86half_h2f(a)
    let y = x86half_h2f(b)
    if math.is_nan(x) or math.is_nan(y) then {
        return x86half_f2h_bits(math.nan(), rc)
    }
    if math.is_infinite(y) then {
        if y > 0.0 then { return x86half_f2h_bits(math.copysign(math.inf(0), x), rc) }
        return x86half_f2h_bits(math.copysign(0.0, x), rc)
    }
    let e = math.floor(y) as integer
    if e > 1000 then {
        return x86half_f2h_bits(math.copysign(math.inf(0), x), rc)
    }
    if e < -1000 then {
        return x86half_f2h_bits(math.copysign(0.0, x), rc)
    }
    return x86half_f2h_bits(math.ldexp(x, e), rc)
}

function x86half_cmp_f(a: float, b: float, imm: integer) -> boolean {
    let p = imm & 31
    let unord = math.is_nan(a) or math.is_nan(b)
    let eq = arch.notb(unord) and a == b
    let lt = arch.notb(unord) and a < b
    let le = arch.notb(unord) and a <= b
    let gt = arch.notb(unord) and a > b
    let ge = arch.notb(unord) and a >= b
    if p == 0 then { return eq }
    if p == 1 then { return lt }
    if p == 2 then { return le }
    if p == 3 then { return unord }
    if p == 4 then { return arch.notb(eq) }
    if p == 5 then { return arch.notb(lt) }
    if p == 6 then { return arch.notb(le) }
    if p == 7 then { return arch.notb(unord) }
    if p == 8 then { return eq or unord }
    if p == 9 then { return arch.notb(ge) }
    if p == 10 then { return arch.notb(gt) }
    if p == 11 then { return false }
    if p == 12 then { return arch.notb(unord) and arch.notb(eq) }
    if p == 13 then { return ge }
    if p == 14 then { return gt }
    if p == 15 then { return true }
    if p == 16 then { return eq }
    if p == 17 then { return lt }
    if p == 18 then { return le }
    if p == 19 then { return unord }
    if p == 20 then { return arch.notb(eq) }
    if p == 21 then { return arch.notb(lt) }
    if p == 22 then { return arch.notb(le) }
    if p == 23 then { return arch.notb(unord) }
    if p == 24 then { return eq or unord }
    if p == 25 then { return arch.notb(ge) }
    if p == 26 then { return arch.notb(gt) }
    if p == 27 then { return false }
    if p == 28 then { return arch.notb(unord) and arch.notb(eq) }
    if p == 29 then { return ge }
    if p == 30 then { return gt }
    return true
}

function x86half_fpclass_one(h: integer, imm: integer) -> boolean {
    let b = h & 65535
    let s = (b >> 15) & 1
    let e = (b >> 10) & 31
    let f = b & 1023
    let is_nan = e == 31 and f != 0
    let is_snan = is_nan and (f & 512) == 0
    let is_qnan = is_nan and (f & 512) != 0
    let is_zero = e == 0 and f == 0
    let is_inf = e == 31 and f == 0
    let is_denorm = e == 0 and f != 0
    let is_finite = arch.notb(is_nan) and arch.notb(is_inf)
    let is_neg_finite = is_finite and s == 1
    let mutable m = false
    if (imm & 1) != 0 and is_qnan then { m = true }
    if (imm & 2) != 0 and is_zero and s == 0 then { m = true }
    if (imm & 4) != 0 and is_zero and s == 1 then { m = true }
    if (imm & 8) != 0 and is_inf and s == 0 then { m = true }
    if (imm & 16) != 0 and is_inf and s == 1 then { m = true }
    if (imm & 32) != 0 and is_denorm then { m = true }
    if (imm & 64) != 0 and is_neg_finite then { m = true }
    if (imm & 128) != 0 and is_snan then { m = true }
    return m
}


// ---------------------------------------------------------------------------
// Packed binary16 / bfloat16 vector helpers
// ---------------------------------------------------------------------------

function x86half_hget(v: [integer], i: integer, nlanes: integer) -> integer {
    return x86half_lane16(v, i, nlanes)
}

function x86half_hvec_bin(a: [integer], b: [integer], nlanes: integer, op: integer, rc: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < nlanes {
        let x = x86half_hget(a, i, nlanes)
        let y = x86half_hget(b, i, nlanes)
        out.push(x86half_hbin(x, y, op, rc))
        i += 1
    }
    return out
}

function x86half_hvec_scalef(a: [integer], b: [integer], nlanes: integer, rc: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < nlanes {
        out.push(x86half_hscalef(x86half_hget(a, i, nlanes), x86half_hget(b, i, nlanes), rc))
        i += 1
    }
    return out
}

function x86half_hvec_fma(a: [integer], b: [integer], c: [integer], nlanes: integer, op: integer, rc: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < nlanes {
        let odd = (i & 1) == 1
        out.push(x86half_hfma3(
            x86half_hget(a, i, nlanes),
            x86half_hget(b, i, nlanes),
            x86half_hget(c, i, nlanes),
            op, rc, odd))
        i += 1
    }
    return out
}

function x86half_hvec_un(a: [integer], nlanes: integer, op: integer, rc: integer, imm: integer, norm: integer, sign: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < nlanes {
        out.push(x86half_hun(x86half_hget(a, i, nlanes), op, rc, imm, norm, sign))
        i += 1
    }
    return out
}

function x86half_hvec_cmp(a: [integer], b: [integer], nlanes: integer, imm: integer) -> integer {
    let mutable mask = 0
    let mutable i = 0
    while i < nlanes {
        if x86half_cmp_f(x86half_h2f(x86half_hget(a, i, nlanes)), x86half_h2f(x86half_hget(b, i, nlanes)), imm) then {
            mask = mask | (1 << i)
        }
        i += 1
    }
    return mask
}

function x86half_hvec_fpclass(a: [integer], nlanes: integer, imm: integer) -> integer {
    let mutable mask = 0
    let mutable i = 0
    while i < nlanes {
        if x86half_fpclass_one(x86half_hget(a, i, nlanes), imm) then {
            mask = mask | (1 << i)
        }
        i += 1
    }
    return mask
}

function x86half_hreduce(a: [integer], nlanes: integer, op: integer) -> integer {
    if nlanes <= 0 then { return 0 }
    let mutable acc = x86half_hget(a, 0, nlanes)
    let mutable i = 1
    while i < nlanes {
        acc = x86half_hbin(acc, x86half_hget(a, i, nlanes), op, 0)
        i += 1
    }
    return acc
}

function x86half_hsplat(bits: integer, nlanes: integer) -> [integer] {
    let b = bits & 65535
    let mutable out: [integer] = []
    let mutable i = 0
    while i < nlanes {
        out.push(b)
        i += 1
    }
    return out
}

function x86half_read16(mem: [integer], pos: integer) -> integer {
    let mutable v = 0
    let mutable k = 0
    while k < 2 {
        let mutable b = 0
        if pos + k >= 0 and pos + k < mem.length() then {
            b = mem[pos + k] & 255
        }
        v = v | (b << (8 * k))
        k += 1
    }
    return v
}

function x86half_write16(mutable mem: [integer], pos: integer, val: integer) {
    if pos >= 0 and pos + 1 < mem.length() then {
        mem[pos] = val & 255
        mem[pos + 1] = (val >> 8) & 255
    }
}

function x86half_write32(mutable mem: [integer], pos: integer, val: integer) {
    let mutable k = 0
    while k < 4 {
        if pos + k >= 0 and pos + k < mem.length() then {
            mem[pos + k] = (arch.ushr(val, 8 * k, 64)) & 255
        }
        k += 1
    }
}

function x86half_read32(mem: [integer], pos: integer) -> integer {
    let mutable v = 0
    let mutable k = 0
    while k < 4 {
        let mutable b = 0
        if pos + k >= 0 and pos + k < mem.length() then {
            b = mem[pos + k] & 255
        }
        v = v | (b << (8 * k))
        k += 1
    }
    return v
}

function x86half_hvload(mem: [integer], offset: integer, nlanes: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < nlanes {
        out.push(x86half_read16(mem, offset + 2 * i))
        i += 1
    }
    return out
}

function x86half_hvstore(mutable mem: [integer], offset: integer, a: [integer], nlanes: integer) {
    while mem.length() < offset + 2 * nlanes {
        mem.push(0)
    }
    let mutable i = 0
    while i < nlanes {
        x86half_write16(mem, offset + 2 * i, x86half_hget(a, i, nlanes))
        i += 1
    }
}

function x86half_hvload_sh(mem: [integer], offset: integer) -> [integer] {
    let mutable out: [integer] = []
    out.push(x86half_read16(mem, offset))
    let mutable i = 1
    while i < 8 {
        out.push(0)
        i += 1
    }
    return out
}

function x86half_hvstore_sh(mutable mem: [integer], offset: integer, a: [integer]) {
    while mem.length() < offset + 2 {
        mem.push(0)
    }
    x86half_write16(mem, offset, x86half_hget(a, 0, 8))
}

function x86half_resize_half(v: [integer], n: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n {
        if i < v.length() then {
            out.push(v[i] & 65535)
        } else {
            out.push(0)
        }
        i += 1
    }
    return out
}

function x86half_cast_ph_ps(a: [integer], nfloat: integer) -> [float] {
    let nl = nfloat * 2
    let mutable out: [float] = []
    let mutable i = 0
    while i < nfloat {
        let lo = x86half_hget(a, 2 * i, nl)
        let hi = x86half_hget(a, 2 * i + 1, nl)
        let word = lo | (hi << 16)
        out.push(x86half_f32_of_bits(word))
        i += 1
    }
    return out
}

function x86half_cast_ps_ph(a: [float], nfloat: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < nfloat {
        let x = 0.0
        let mutable v = x
        if i < a.length() then { v = a[i] }
        let b = x86half_f32_bits(v)
        out.push(b & 65535)
        out.push((b >> 16) & 65535)
        i += 1
    }
    return out
}

function x86half_word64_u16(l0: integer, l1: integer, l2: integer, l3: integer) -> integer {
    let lo = (l0 & 65535) | ((l1 & 65535) << 16)
    let hi = (l2 & 65535) | ((l3 & 65535) << 16)
    return lo | arch.ushl(hi, 32, 64)
}

function x86half_cast_ph_pd(a: [integer], ndouble: integer) -> [float] {
    let nl = ndouble * 4
    let mutable out: [float] = []
    let mutable i = 0
    while i < ndouble {
        let w = x86half_word64_u16(
            x86half_hget(a, 4 * i, nl),
            x86half_hget(a, 4 * i + 1, nl),
            x86half_hget(a, 4 * i + 2, nl),
            x86half_hget(a, 4 * i + 3, nl))
        out.push(math.from_bits(w))
        i += 1
    }
    return out
}

function x86half_cast_pd_ph(a: [float], ndouble: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < ndouble {
        let x = 0.0
        let mutable v = x
        if i < a.length() then { v = a[i] }
        let b = math.to_bits(v)
        let mutable k = 0
        while k < 4 {
            out.push(arch.ushr(b, 16 * k, 64) & 65535)
            k += 1
        }
        i += 1
    }
    return out
}

function x86half_idx_at(idx: [integer], i: integer, n: integer) -> integer {
    if idx.length() >= n then {
        if i < idx.length() then { return idx[i] & 65535 }
        return 0
    }
    let j = i / 2
    if j < idx.length() then {
        if (i & 1) == 0 then { return idx[j] & 65535 }
        return (idx[j] >> 16) & 65535
    }
    return 0
}

function x86half_permutexvar(idx: [integer], a: [integer], n: integer) -> [integer] {
    let mutmask = n - 1
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n {
        let k = x86half_idx_at(idx, i, n) & mutmask
        out.push(x86half_hget(a, k, n))
        i += 1
    }
    return out
}

function x86half_permutex2var(a: [integer], idx: [integer], b: [integer], n: integer) -> [integer] {
    let mutmask = 2 * n - 1
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n {
        let k = x86half_idx_at(idx, i, n) & mutmask
        if k < n then {
            out.push(x86half_hget(a, k, n))
        } else {
            out.push(x86half_hget(b, k - n, n))
        }
        i += 1
    }
    return out
}

function x86half_blend(a: [integer], b: [integer], k: integer, n: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n {
        if ((k >> i) & 1) == 1 then {
            out.push(x86half_hget(b, i, n))
        } else {
            out.push(x86half_hget(a, i, n))
        }
        i += 1
    }
    return out
}

// ---------------------------------------------------------------------------
// Half / bf16 conversion families
// ---------------------------------------------------------------------------

function x86half_conv_h2i(a: [integer], a_lanes: integer, n: integer, src_lanes: integer, dst_w: integer, unsigned: boolean, mode: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < src_lanes {
        let h = x86half_hget(a, i, a_lanes)
        out.push(x86half_f2i_one(x86half_h2f(h), dst_w, unsigned, mode))
        i += 1
    }
    while out.length() < n {
        out.push(0)
    }
    return out
}

function x86half_conv_h2f(a: [integer], a_lanes: integer, n: integer, src_lanes: integer) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < src_lanes {
        out.push(x86half_h2f(x86half_hget(a, i, a_lanes)))
        i += 1
    }
    while out.length() < n {
        out.push(0.0)
    }
    return out
}

function x86half_conv_i2h(a: [integer], src_lanes: integer, n: integer, src_w: integer, unsigned: boolean, rc: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < src_lanes {
        let v = x86half_list_i(a, i, 0)
        out.push(x86half_i_to_hbits(v, src_w, unsigned, rc))
        i += 1
    }
    while out.length() < n {
        out.push(0)
    }
    return out
}

function x86half_conv_f2h(a: [float], src_lanes: integer, n: integer, from_f64: boolean, rc: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < src_lanes {
        let v = x86half_list_f(a, i, 0.0)
        if from_f64 then {
            out.push(x86half_f2h_bits(v, rc))
        } else {
            out.push(x86half_f32_to_hbits(v, rc))
        }
        i += 1
    }
    while out.length() < n {
        out.push(0)
    }
    return out
}

function x86half_conv_h2i_scalar(h: integer, dst_w: integer, unsigned: boolean, mode: integer) -> integer {
    let v = x86half_f2i_one(x86half_h2f(h), dst_w, unsigned, mode)
    if not unsigned and dst_w == 32 and (v & 0x80000000) != 0 then {
        return v - 4294967296
    }
    return v
}

// bf16 packed conversions
function x86half_bf16_from_fvec(a: [float], n: integer, rc: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n {
        let v = x86half_list_f(a, i, 0.0)
        out.push(x86half_f32_to_bf16_bits(v, rc))
        i += 1
    }
    return out
}

function x86half_bf16_to_fvec(a: [integer], a_lanes: integer, n: integer) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < n {
        out.push(x86half_bf16_to_f32(x86half_hget(a, i, a_lanes)))
        i += 1
    }
    return out
}

function x86half_bf16_cvtne2(a: [float], b: [float], n_in: integer) -> [integer] {
    // lower destination half comes from b, upper half from a
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n_in {
        let v = x86half_list_f(b, i, 0.0)
        out.push(x86half_f32_to_bf16_bits(v, 0))
        i += 1
    }
    i = 0
    while i < n_in {
        let v = x86half_list_f(a, i, 0.0)
        out.push(x86half_f32_to_bf16_bits(v, 0))
        i += 1
    }
    return out
}

function x86half_bf16_dp(src: [float], a: [integer], b: [integer], nout: integer, a_lanes: integer) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < nout {
        let s = x86half_list_f(src, i, 0.0)
        let a0 = x86half_bf16_to_f32(x86half_hget(a, 2 * i, a_lanes))
        let a1 = x86half_bf16_to_f32(x86half_hget(a, 2 * i + 1, a_lanes))
        let b0 = x86half_bf16_to_f32(x86half_hget(b, 2 * i, a_lanes))
        let b1 = x86half_bf16_to_f32(x86half_hget(b, 2 * i + 1, a_lanes))
        out.push(x86half_f32(s + a0 * b0 + a1 * b1))
        i += 1
    }
    return out
}

function x86half_bf16_evodd_ps(mem: [integer], offset: integer, nfloat: integer, odd: boolean, half_kind: boolean) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < nfloat {
        let idx = 2 * i
        let mutable j = idx
        if odd then { j = idx + 1 }
        let h = x86half_read16(mem, offset + 2 * j)
        if half_kind then {
            out.push(x86half_h2f(h))
        } else {
            out.push(x86half_bf16_to_f32(h))
        }
        i += 1
    }
    return out
}

function x86half_bcstne_ps(mem: [integer], offset: integer, nfloat: integer, half_kind: boolean) -> [float] {
    let h = x86half_read16(mem, offset)
    let mutable x = 0.0
    if half_kind then {
        x = x86half_h2f(h)
    } else {
        x = x86half_bf16_to_f32(h)
    }
    let mutable out: [float] = []
    let mutable i = 0
    while i < nfloat {
        out.push(x)
        i += 1
    }
    return out
}

// ---------------------------------------------------------------------------
// Complex FP16 packed / scalar helpers
// A complex number occupies adjacent half lanes (real, imag).
// ---------------------------------------------------------------------------

function x86half_creal_mul(ar: integer, ai: integer, br: integer, bi: integer, conj_b: boolean, fused: boolean, is_imag: boolean, rc: integer) -> integer {
    let xr = x86half_h2f(ar)
    let xi = x86half_h2f(ai)
    let yr = x86half_h2f(br)
    let mutable yhalf = bi
    let mutable yi = x86half_h2f(bi)
    if conj_b then {
        yhalf = bi ^ 32768
        yi = -yi
    }
    let mutable r = 0.0
    if arch.notb(fused) then {
        if arch.notb(is_imag) then {
            let pr = x86half_h2f(x86half_hbin(ar, br, 2, rc))
            let pi = x86half_h2f(x86half_hbin(ai, yhalf, 2, rc))
            r = pr - pi
        } else {
            let p1 = x86half_h2f(x86half_hbin(ar, yhalf, 2, rc))
            let p2 = x86half_h2f(x86half_hbin(ai, br, 2, rc))
            r = p1 + p2
        }
    } else {
        if arch.notb(is_imag) then {
            r = math.fma(xr, yr, -(xi * yi))
        } else {
            r = math.fma(xr, yi, xi * yr)
        }
    }
    return x86half_f2h_bits(r, rc)
}

function x86half_cmul_vec(a: [integer], b: [integer], n: integer, conj_b: boolean, fused: boolean, rc: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable d = 0
    while d < n / 2 {
        let ar = x86half_hget(a, 2 * d, n)
        let ai = x86half_hget(a, 2 * d + 1, n)
        let br = x86half_hget(b, 2 * d, n)
        let bi = x86half_hget(b, 2 * d + 1, n)
        out.push(x86half_creal_mul(ar, ai, br, bi, conj_b, fused, false, rc))
        out.push(x86half_creal_mul(ar, ai, br, bi, conj_b, fused, true, rc))
        d += 1
    }
    return out
}

function x86half_cadd_vec(a: [integer], b: [integer], c: [integer], n: integer, conj_b: boolean, fused: boolean, rc: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable d = 0
    while d < n / 2 {
        let ar = x86half_hget(a, 2 * d, n)
        let ai = x86half_hget(a, 2 * d + 1, n)
        let br = x86half_hget(b, 2 * d, n)
        let bi = x86half_hget(b, 2 * d + 1, n)
        let cr = x86half_hget(c, 2 * d, n)
        let ci = x86half_hget(c, 2 * d + 1, n)
        let pr = x86half_creal_mul(ar, ai, br, bi, conj_b, fused, false, rc)
        let pi = x86half_creal_mul(ar, ai, br, bi, conj_b, fused, true, rc)
        out.push(x86half_hbin(pr, cr, 0, rc))
        out.push(x86half_hbin(pi, ci, 0, rc))
        d += 1
    }
    return out
}

function x86half_conj_vec(a: [integer], n: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n {
        let v = x86half_hget(a, i, n)
        if (i & 1) == 1 then {
            out.push(v ^ 32768)
        } else {
            out.push(v)
        }
        i += 1
    }
    return out
}

function x86half_cmerge(src: [integer], k: integer, res: [integer], n: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable d = 0
    while d < n / 2 {
        if ((k >> d) & 1) == 1 then {
            out.push(x86half_hget(res, 2 * d, n))
            out.push(x86half_hget(res, 2 * d + 1, n))
        } else {
            out.push(x86half_hget(src, 2 * d, n))
            out.push(x86half_hget(src, 2 * d + 1, n))
        }
        d += 1
    }
    return out
}

function x86half_czero(k: integer, res: [integer], n: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable d = 0
    while d < n / 2 {
        if ((k >> d) & 1) == 1 then {
            out.push(x86half_hget(res, 2 * d, n))
            out.push(x86half_hget(res, 2 * d + 1, n))
        } else {
            out.push(0)
            out.push(0)
        }
        d += 1
    }
    return out
}

function x86half_scalar_merge_bin(src: [integer], k: integer, a: [integer], b: [integer], op: integer, rc: integer) -> [integer] {
    let mutable out: [integer] = []
    let a0 = x86half_hget(a, 0, 8)
    let b0 = x86half_hget(b, 0, 8)
    if (k & 1) == 1 then {
        out.push(x86half_hbin(a0, b0, op, rc))
    } else {
        out.push(x86half_hget(src, 0, 8))
    }
    let mutable i = 1
    while i < 8 {
        out.push(x86half_hget(a, i, 8))
        i += 1
    }
    return out
}

function x86half_scalar_zerom_bin(k: integer, a: [integer], b: [integer], op: integer, rc: integer) -> [integer] {
    let mutable out: [integer] = []
    if (k & 1) == 1 then {
        out.push(x86half_hbin(x86half_hget(a, 0, 8), x86half_hget(b, 0, 8), op, rc))
    } else {
        out.push(0)
    }
    let mutable i = 1
    while i < 8 {
        out.push(x86half_hget(a, i, 8))
        i += 1
    }
    return out
}

function x86half_scalar_unary_merge(src: [integer], k: integer, a: [integer], b: [integer], op: integer, rc: integer, imm: integer, norm: integer, sign: integer) -> [integer] {
    let mutable out: [integer] = []
    if (k & 1) == 1 then {
        out.push(x86half_hun(x86half_hget(b, 0, 8), op, rc, imm, norm, sign))
    } else {
        out.push(x86half_hget(src, 0, 8))
    }
    let mutable i = 1
    while i < 8 {
        out.push(x86half_hget(a, i, 8))
        i += 1
    }
    return out
}

function x86half_scalar_unary_zerom(k: integer, a: [integer], b: [integer], op: integer, rc: integer, imm: integer, norm: integer, sign: integer) -> [integer] {
    let mutable out: [integer] = []
    if (k & 1) == 1 then {
        out.push(x86half_hun(x86half_hget(b, 0, 8), op, rc, imm, norm, sign))
    } else {
        out.push(0)
    }
    let mutable i = 1
    while i < 8 {
        out.push(x86half_hget(a, i, 8))
        i += 1
    }
    return out
}

function x86half_scalar_fma3(a: [integer], b: [integer], c: [integer], op: integer, rc: integer) -> [integer] {
    let mutable out: [integer] = []
    out.push(x86half_hfma3(
        x86half_hget(a, 0, 8),
        x86half_hget(b, 0, 8),
        x86half_hget(c, 0, 8),
        op, rc, false))
    let mutable i = 1
    while i < 8 {
        out.push(x86half_hget(a, i, 8))
        i += 1
    }
    return out
}

function x86half_scalar_fma_merge(a: [integer], k: integer, b: [integer], c: [integer], op: integer, rc: integer) -> [integer] {
    let mutable out: [integer] = []
    let a0 = x86half_hget(a, 0, 8)
    if (k & 1) == 1 then {
        out.push(x86half_hfma3(a0, x86half_hget(b, 0, 8), x86half_hget(c, 0, 8), op, rc, false))
    } else {
        out.push(a0)
    }
    let mutable i = 1
    while i < 8 {
        out.push(x86half_hget(a, i, 8))
        i += 1
    }
    return out
}

function x86half_scalar_fma_zerom(k: integer, a: [integer], b: [integer], c: [integer], op: integer, rc: integer) -> [integer] {
    let mutable out: [integer] = []
    if (k & 1) == 1 then {
        out.push(x86half_hfma3(x86half_hget(a, 0, 8), x86half_hget(b, 0, 8), x86half_hget(c, 0, 8), op, rc, false))
    } else {
        out.push(0)
    }
    let mutable i = 1
    while i < 8 {
        out.push(x86half_hget(a, i, 8))
        i += 1
    }
    return out
}

function x86half_scalar_fma3_mask3(a: [integer], b: [integer], c: [integer], k: integer, op: integer, rc: integer) -> [integer] {
    let mutable out: [integer] = []
    let c0 = x86half_hget(c, 0, 8)
    if (k & 1) == 1 then {
        out.push(x86half_hfma3(x86half_hget(a, 0, 8), x86half_hget(b, 0, 8), c0, op, rc, false))
    } else {
        out.push(c0)
    }
    let mutable i = 1
    while i < 8 {
        out.push(x86half_hget(c, i, 8))
        i += 1
    }
    return out
}


// ---------------------------------------------------------------------------
// VFIXUPIMM software table lookup
// ---------------------------------------------------------------------------

function x86half_fixup_lane_f32(a: float, b: float, tbl: integer, imm: integer) -> float {
    let bbits = x86half_f32_bits(b)
    let sign = (bbits >> 31) & 1
    let exp = (bbits >> 23) & 255
    let frac = bbits & 8388607
    let is_nan = exp == 255 and frac != 0
    let is_snan = is_nan and (frac & 4194304) == 0
    let is_qnan = is_nan and (frac & 4194304) != 0
    let is_zero = (bbits & 2147483647) == 0
    let is_pos_one = bbits == 1065353216
    let is_neg_inf = bbits == 4286578688
    let is_pos_inf = bbits == 2139095040
    let is_neg = sign == 1
    let mutable tok = 7
    if is_qnan then {
        tok = 0
    } else if is_snan then {
        tok = 1
    } else if is_zero then {
        tok = 2
    } else if is_pos_one then {
        tok = 3
    } else if is_neg_inf then {
        tok = 4
    } else if is_pos_inf then {
        tok = 5
    } else if is_neg then {
        tok = 6
    } else {
        tok = 7
    }
    let nib = (arch.ushr(tbl, 4 * tok, 64)) & 15
    let mutable out = a
    if nib == 0 then {
        out = a
    } else if nib == 1 then {
        out = b
    } else if nib == 2 then {
        if is_nan then {
            out = x86half_f32_of_bits(bbits | 4194304)
        } else {
            out = x86half_f32_of_bits((sign << 31) | 2143289344)
        }
    } else if nib == 3 then {
        out = x86half_f32_of_bits(4286578688)
    } else if nib == 4 then {
        out = -math.inf(0)
    } else if nib == 5 then {
        out = math.inf(0)
    } else if nib == 6 then {
        if sign == 1 then { out = -math.inf(0) } else { out = math.inf(0) }
    } else if nib == 7 then {
        out = -0.0
    } else if nib == 8 then {
        out = 0.0
    } else if nib == 9 then {
        out = -1.0
    } else if nib == 10 then {
        out = 1.0
    } else if nib == 11 then {
        out = 0.5
    } else if nib == 12 then {
        out = 90.0
    } else if nib == 13 then {
        out = 1.5707963705062866
    } else if nib == 14 then {
        out = x86half_f32_of_bits(2139095039)
    } else {
        out = -x86half_f32_of_bits(2139095039)
    }
    let _ = imm
    return x86half_f32(out)
}

function x86half_fixup_lane_f64(a: float, b: float, tbl: integer, imm: integer) -> float {
    let bbits = math.to_bits(b)
    let sign = arch.ushr(bbits, 63, 64) & 1
    let exp = arch.ushr(bbits, 52, 64) & 2047
    let frac = bbits & 4503599627370495
    let is_nan = exp == 2047 and frac != 0
    let is_snan = is_nan and (frac & 2251799813685248) == 0
    let is_qnan = is_nan and (frac & 2251799813685248) != 0
    let is_zero = exp == 0 and frac == 0
    let is_pos_one = bbits == 4607182418800017408
    let is_neg_inf = sign == 1 and exp == 2047 and frac == 0
    let is_pos_inf = sign == 0 and exp == 2047 and frac == 0
    let is_neg = sign == 1
    let mutable tok = 7
    if is_qnan then {
        tok = 0
    } else if is_snan then {
        tok = 1
    } else if is_zero then {
        tok = 2
    } else if is_pos_one then {
        tok = 3
    } else if is_neg_inf then {
        tok = 4
    } else if is_pos_inf then {
        tok = 5
    } else if is_neg then {
        tok = 6
    } else {
        tok = 7
    }
    let nib = (arch.ushr(tbl, 4 * tok, 64)) & 15
    let mutable out = a
    if nib == 0 then {
        out = a
    } else if nib == 1 then {
        out = b
    } else if nib == 2 then {
        if is_nan then {
            out = math.from_bits(bbits | 2251799813685248)
        } else {
            out = math.from_bits((sign << 63) | 9221120237041090560)
        }
    } else if nib == 3 then {
        out = math.from_bits(-2251799813685248)
    } else if nib == 4 then {
        out = -math.inf(0)
    } else if nib == 5 then {
        out = math.inf(0)
    } else if nib == 6 then {
        if sign == 1 then { out = -math.inf(0) } else { out = math.inf(0) }
    } else if nib == 7 then {
        out = -0.0
    } else if nib == 8 then {
        out = 0.0
    } else if nib == 9 then {
        out = -1.0
    } else if nib == 10 then {
        out = 1.0
    } else if nib == 11 then {
        out = 0.5
    } else if nib == 12 then {
        out = 90.0
    } else if nib == 13 then {
        out = 1.5707963267948966
    } else if nib == 14 then {
        out = 1.7976931348623157e308
    } else {
        out = -1.7976931348623157e308
    }
    let _ = imm
    return out
}

function x86half_fixup_vec_f32(a: [float], b: [float], c: [integer], n: integer, imm: integer) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < n {
        let av = x86half_list_f(a, i, 0.0)
        let bv = x86half_list_f(b, i, 0.0)
        let cv = x86half_list_i(c, i, 0)
        out.push(x86half_fixup_lane_f32(av, bv, cv, imm))
        i += 1
    }
    return out
}

function x86half_fixup_vec_f64(a: [float], b: [float], c: [integer], n: integer, imm: integer) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < n {
        let av = x86half_list_f(a, i, 0.0)
        let bv = x86half_list_f(b, i, 0.0)
        let cv = x86half_list_i(c, i, 0)
        out.push(x86half_fixup_lane_f64(av, bv, cv, imm))
        i += 1
    }
    return out
}

function x86half_fixup_ss_core(a: [float], b: [float], c: [integer], imm: integer) -> [float] {
    let av = x86half_list_f(a, 0, 0.0)
    let bv = x86half_list_f(b, 0, 0.0)
    let cv = x86half_list_i(c, 0, 0)
    let mutable out: [float] = []
    out.push(x86half_fixup_lane_f32(av, bv, cv, imm))
    let mutable i = 1
    while i < 4 {
        if i < b.length() then { out.push(b[i]) } else { out.push(0.0) }
        i += 1
    }
    return out
}

function x86half_fixup_ss_merge(a: [float], k: integer, b: [float], c: [integer], imm: integer) -> [float] {
    let av = x86half_list_f(a, 0, 0.0)
    let bv = x86half_list_f(b, 0, 0.0)
    let cv = x86half_list_i(c, 0, 0)
    let mutable out: [float] = []
    if (k & 1) == 1 then {
        out.push(x86half_fixup_lane_f32(av, bv, cv, imm))
    } else {
        out.push(av)
    }
    let mutable i = 1
    while i < 4 {
        if i < b.length() then { out.push(b[i]) } else { out.push(0.0) }
        i += 1
    }
    return out
}

function x86half_fixup_ss_zerom(k: integer, a: [float], b: [float], c: [integer], imm: integer) -> [float] {
    let av = x86half_list_f(a, 0, 0.0)
    let bv = x86half_list_f(b, 0, 0.0)
    let cv = x86half_list_i(c, 0, 0)
    let mutable out: [float] = []
    if (k & 1) == 1 then {
        out.push(x86half_fixup_lane_f32(av, bv, cv, imm))
    } else {
        out.push(0.0)
    }
    while out.length() < 4 {
        let j = out.length()
        if j < b.length() then { out.push(b[j]) } else { out.push(0.0) }
    }
    return out
}

function x86half_fixup_sd_core(a: [float], b: [float], c: [integer], imm: integer) -> [float] {
    let av = x86half_list_f(a, 0, 0.0)
    let bv = x86half_list_f(b, 0, 0.0)
    let cv = x86half_list_i(c, 0, 0)
    let mutable out: [float] = []
    out.push(x86half_fixup_lane_f64(av, bv, cv, imm))
    if b.length() > 1 then { out.push(b[1]) } else { out.push(0.0) }
    return out
}

function x86half_fixup_sd_merge(a: [float], k: integer, b: [float], c: [integer], imm: integer) -> [float] {
    let av = x86half_list_f(a, 0, 0.0)
    let bv = x86half_list_f(b, 0, 0.0)
    let cv = x86half_list_i(c, 0, 0)
    let mutable out: [float] = []
    if (k & 1) == 1 then {
        out.push(x86half_fixup_lane_f64(av, bv, cv, imm))
    } else {
        out.push(av)
    }
    if b.length() > 1 then { out.push(b[1]) } else { out.push(0.0) }
    return out
}

function x86half_fixup_sd_zerom(k: integer, a: [float], b: [float], c: [integer], imm: integer) -> [float] {
    let av = x86half_list_f(a, 0, 0.0)
    let bv = x86half_list_f(b, 0, 0.0)
    let cv = x86half_list_i(c, 0, 0)
    let mutable out: [float] = []
    if (k & 1) == 1 then {
        out.push(x86half_fixup_lane_f64(av, bv, cv, imm))
    } else {
        out.push(0.0)
    }
    while out.length() < 2 {
        let j = out.length()
        if j < b.length() then { out.push(b[j]) } else { out.push(0.0) }
    }
    return out
}

// ---------------------------------------------------------------------------
// GF(2^8) affine / affine-inverse transforms
// ---------------------------------------------------------------------------

function x86half_byte_at(v: [integer], i: integer) -> integer {
    if i >= 0 and i < v.length() then { return v[i] & 255 }
    return 0
}

function x86half_parity8(x: integer) -> integer {
    return bits.count_ones_width(x & 255, 8) & 1
}

function x86half_gf2p8_affine(x: [integer], a: [integer], nbytes: integer, imm: integer, inv: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < nbytes {
        let xb0 = x86half_byte_at(x, i)
        let mutable xb = xb0
        if inv then { xb = arch.r2_gfinv8(xb0) }
        let base = (i / 8) * 8
        let mutable r = 0
        let mutable bit = 0
        while bit < 8 {
            let row = x86half_byte_at(a, base + (7 - bit))
            let par = x86half_parity8(row & xb)
            let ib = (imm >> bit) & 1
            if (par ^ ib) != 0 then {
                r = r | (1 << bit)
            }
            bit += 1
        }
        out.push(r & 255)
        i += 1
    }
    return out
}

// ---------------------------------------------------------------------------
// DBSAD (VDBPSADBW) software implementation
// ---------------------------------------------------------------------------

function x86half_absdiff_i(a: integer, b: integer) -> integer {
    if a >= b then { return a - b }
    return b - a
}

function x86half_dbsad_vec(a: [integer], b: [integer], nbytes: integer, imm: integer) -> [integer] {
    let mutable t: [integer] = []
    let nlane = nbytes / 16
    let mutable l = 0
    while l < nlane {
        let mutable i = 0
        while i < 4 {
            let sel = (imm >> (2 * i)) & 3
            let mutable j = 0
            while j < 4 {
                t.push(x86half_byte_at(b, l * 16 + sel * 4 + j))
                j += 1
            }
            i += 1
        }
        l += 1
    }
    let nwords = nbytes / 2
    let mutable out: [integer] = []
    let mutable i = 0
    while i < nwords {
        let quad = i / 4
        let w = i % 4
        let astart = 8 * quad + 4 * (w / 2)
        let bstart = 8 * quad + w
        let mutable s = 0
        let mutable j = 0
        while j < 4 {
            s += x86half_absdiff_i(x86half_byte_at(a, astart + j), x86half_byte_at(t, bstart + j))
            j += 1
        }
        out.push(s & 65535)
        i += 1
    }
    return out
}

// ---------------------------------------------------------------------------
// PCMPSTRx (explicit/implicit string comparisons)
// ---------------------------------------------------------------------------

function x86half_str_n(imm: integer) -> integer {
    if (imm & 1) == 1 then { return 8 }
    return 16
}

function x86half_str_elem(v: [integer], i: integer, imm: integer) -> integer {
    let n = x86half_str_n(imm)
    if i < 0 or i >= n then { return 0 }
    if (imm & 1) == 0 then {
        return x86half_byte_at(v, i)
    }
    if v.length() <= 8 then {
        if i < v.length() then { return v[i] & 65535 }
        return 0
    }
    let lo = x86half_byte_at(v, 2 * i)
    let hi = x86half_byte_at(v, 2 * i + 1)
    return lo | (hi << 8)
}

function x86half_str_width(imm: integer) -> integer {
    if (imm & 1) == 0 then { return 8 }
    return 16
}

function x86half_str_nullpos(v: [integer], imm: integer) -> integer {
    let n = x86half_str_n(imm)
    let mutable i = 0
    while i < n {
        if (x86half_str_elem(v, i, imm) & bits.mask(x86half_str_width(imm))) == 0 then {
            return i
        }
        i += 1
    }
    return -1
}

function x86half_str_sval(v: integer, signed: boolean, imm: integer) -> integer {
    let w = 8
    let mutable w2 = w
    if (imm & 1) == 1 then { w2 = 16 }
    if signed then { return arch.sx(v, w2) }
    return v & bits.mask(w2)
}

function x86half_str_pair_eq(av: integer, aok: boolean, bv: integer, bok: boolean, mode: integer, signed: boolean, imm: integer) -> boolean {
    if arch.notb(aok) or arch.notb(bok) then {
        if mode == 2 then {
            return arch.notb(aok) and arch.notb(bok)
        }
        if mode == 3 then {
            return arch.notb(aok)
        }
        return false
    }
    return x86half_str_sval(av, signed, imm) == x86half_str_sval(bv, signed, imm)
}

function x86half_str_mask(a: [integer], b: [integer], imm: integer, la: integer, lb: integer, explicit: boolean) -> integer {
    let n = x86half_str_n(imm)
    let mode = (imm >> 2) & 3
    let signed = (imm & 2) != 0
    let allmask = (1 << n) - 1
    let pa = x86half_str_nullpos(a, imm)
    let pb = x86half_str_nullpos(b, imm)
    let mutable va_len = n
    let mutable vb_len = n
    if explicit then {
        let mutable ala = la
        if ala < 0 then { ala = -ala }
        if ala < n then { va_len = ala } else { va_len = n }
        let mutable alb = lb
        if alb < 0 then { alb = -alb }
        if alb < n then { vb_len = alb } else { vb_len = n }
    } else {
        if pa >= 0 then { va_len = pa + 1 } else { va_len = n }
        if pb >= 0 then { vb_len = pb + 1 } else { vb_len = n }
    }
    let mutable res1 = 0
    let mutable j = 0
    if mode == 0 then {
        while j < n {
            let bv = x86half_str_elem(b, j, imm)
            let bok = j < vb_len
            let mutable hit = false
            let mutable i = 0
            while i < n {
                let av = x86half_str_elem(a, i, imm)
                let aok = i < va_len
                if aok and bok and x86half_str_sval(av, signed, imm) == x86half_str_sval(bv, signed, imm) then {
                    hit = true
                }
                i += 1
            }
            if hit then { res1 = res1 | (1 << j) }
            j += 1
        }
    } else if mode == 1 then {
        while j < n {
            let bv = x86half_str_elem(b, j, imm)
            let bok = j < vb_len
            let mutable hit = false
            let mutable i = 0
            while i + 1 < n {
                let a0 = x86half_str_elem(a, i, imm)
                let a1 = x86half_str_elem(a, i + 1, imm)
                let a0ok = i < va_len
                let a1ok = i + 1 < va_len
                if a0ok and a1ok and bok then {
                    let sv = x86half_str_sval(bv, signed, imm)
                    let s0 = x86half_str_sval(a0, signed, imm)
                    let s1 = x86half_str_sval(a1, signed, imm)
                    if sv >= s0 and sv <= s1 then { hit = true }
                }
                i += 2
            }
            if hit then { res1 = res1 | (1 << j) }
            j += 1
        }
    } else if mode == 2 then {
        let mutable i = 0
        while i < n {
            let av = x86half_str_elem(a, i, imm)
            let bv = x86half_str_elem(b, i, imm)
            if x86half_str_pair_eq(av, i < va_len, bv, i < vb_len, 2, signed, imm) then {
                res1 = res1 | (1 << i)
            }
            i += 1
        }
    } else {
        while j < n {
            let mutable ok = true
            let mutable i = 0
            while i + j < n {
                let av = x86half_str_elem(a, i, imm)
                let bv = x86half_str_elem(b, i + j, imm)
                if arch.notb(x86half_str_pair_eq(av, i < va_len, bv, (i + j) < vb_len, 3, signed, imm)) then {
                    ok = false
                }
                i += 1
            }
            if ok then { res1 = res1 | (1 << j) }
            j += 1
        }
    }
    let pol = (imm >> 4) & 3
    let mutable res2 = res1
    if pol == 1 then {
        res2 = allmask ^ res1
    } else if pol == 3 then {
        let mutable t = 0
        let mutable j2 = 0
        while j2 < n {
            let bit = (res1 >> j2) & 1
            if j2 >= vb_len then {
                if bit == 1 then { t = t | (1 << j2) }
            } else {
                if bit == 0 then { t = t | (1 << j2) }
            }
            j2 += 1
        }
        res2 = t
    }
    return res2 & allmask
}

function x86half_str_index(a: [integer], b: [integer], imm: integer, la: integer, lb: integer, explicit: boolean) -> integer {
    let n = x86half_str_n(imm)
    let mask = x86half_str_mask(a, b, imm, la, lb, explicit)
    if mask == 0 then { return n }
    if (imm & 64) == 0 then {
        let mutable i = 0
        while i < n {
            if ((mask >> i) & 1) == 1 then { return i }
            i += 1
        }
    } else {
        let mutable i = n - 1
        while i >= 0 {
            if ((mask >> i) & 1) == 1 then { return i }
            i -= 1
        }
    }
    return n
}

function x86half_str_maskvec(a: [integer], b: [integer], imm: integer, la: integer, lb: integer, explicit: boolean) -> [integer] {
    let n = x86half_str_n(imm)
    let mask = x86half_str_mask(a, b, imm, la, lb, explicit)
    let mutable out: [integer] = []
    if (imm & 64) == 0 then {
        out.push(mask & 255)
        out.push((mask >> 8) & 255)
        while out.length() < 16 {
            out.push(0)
        }
    } else if (imm & 1) == 0 then {
        let mutable i = 0
        while i < 16 {
            if ((mask >> i) & 1) == 1 then { out.push(255) } else { out.push(0) }
            i += 1
        }
    } else {
        let mutable i = 0
        while i < 8 {
            if ((mask >> i) & 1) == 1 then {
                out.push(255)
                out.push(255)
            } else {
                out.push(0)
                out.push(0)
            }
            i += 1
        }
    }
    return out
}

function x86half_str_null_flag(v: [integer], imm: integer, la: integer, explicit: boolean) -> integer {
    if explicit then {
        let w = x86half_str_n(imm)
        let mutable al = la
        if al < 0 then { al = -al }
        if al < w then { return 1 }
        return 0
    }
    if x86half_str_nullpos(v, imm) >= 0 then { return 1 }
    return 0
}


// ---------------------------------------------------------------------------
// AES keygen assist and AES key locker (software key handles)
// ---------------------------------------------------------------------------

function x86half_vec_bytes(v: [integer], nbytes: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    if v.length() >= nbytes then {
        while i < nbytes {
            out.push(v[i] & 255)
            i += 1
        }
        return out
    }
    while i < nbytes {
        let wi = i / 4
        let bi = i % 4
        let mutable w = 0
        if wi < v.length() then { w = v[wi] }
        out.push(arch.ushr(w, 8 * bi, 64) & 255)
        i += 1
    }
    return out
}

function x86half_bytes_dwords(bs: [integer], nbytes: integer) -> [integer] {
    let n = nbytes / 4
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n {
        let b0 = x86half_list_i(bs, 4 * i, 0) & 255
        let b1 = x86half_list_i(bs, 4 * i + 1, 0) & 255
        let b2 = x86half_list_i(bs, 4 * i + 2, 0) & 255
        let b3 = x86half_list_i(bs, 4 * i + 3, 0) & 255
        out.push((b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)) & 4294967295)
        i += 1
    }
    return out
}

function x86half_bytes_to_u32(bs: [integer], pos: integer) -> integer {
    let b0 = x86half_list_i(bs, pos, 0) & 255
    let b1 = x86half_list_i(bs, pos + 1, 0) & 255
    let b2 = x86half_list_i(bs, pos + 2, 0) & 255
    let b3 = x86half_list_i(bs, pos + 3, 0) & 255
    return (b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)) & 4294967295
}

function x86half_aes_subword(w: integer) -> integer {
    let b0 = arch.r2_aes_sbox(w & 255)
    let b1 = arch.r2_aes_sbox((w >> 8) & 255)
    let b2 = arch.r2_aes_sbox((w >> 16) & 255)
    let b3 = arch.r2_aes_sbox((w >> 24) & 255)
    return (b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)) & 4294967295
}

function x86half_aes_rotword(w: integer) -> integer {
    return arch.rotr(w & 4294967295, 8, 32)
}

function x86half_aeskeygenassist(a: [integer], imm: integer) -> [integer] {
    let bs = x86half_vec_bytes(a, 16)
    let x1 = x86half_bytes_to_u32(bs, 4)
    let x3 = x86half_bytes_to_u32(bs, 12)
    let s1 = x86half_aes_subword(x1)
    let s3 = x86half_aes_subword(x3)
    let rcon = imm & 255
    let d0 = s1 & 4294967295
    let d1 = (x86half_aes_rotword(s1) ^ rcon) & 4294967295
    let d2 = s3 & 4294967295
    let d3 = (x86half_aes_rotword(s3) ^ rcon) & 4294967295
    return [d0, d1, d2, d3]
}

function x86half_aes_rcon(round: integer) -> integer {
    let tbl: [integer] = [0, 1, 2, 4, 8, 16, 32, 64, 128, 27, 54, 108, 216, 171, 77]
    if round >= 0 and round < tbl.length() then { return tbl[round] }
    return 0
}

function x86half_aes_key_expand(keybytes: [integer], nk: integer) -> [[integer]] {
    let mutable nr = 10
    if nk == 8 then { nr = 14 }
    let total = 4 * (nr + 1)
    let mutable words: [integer] = []
    let mutable i = 0
    while i < nk {
        let w = x86half_bytes_to_u32(keybytes, 4 * i)
        words.push(w)
        i += 1
    }
    i = nk
    while i < total {
        let mutable temp = words[i - 1]
        if (i % nk) == 0 then {
            temp = x86half_aes_subword(x86half_aes_rotword(temp)) ^ x86half_aes_rcon(i / nk)
        } else if nk > 6 and (i % nk) == 4 then {
            temp = x86half_aes_subword(temp)
        }
        let w = (words[i - nk] ^ temp) & 4294967295
        words.push(w)
        i += 1
    }
    let mutable rks: [[integer]] = []
    let mutable r = 0
    while r <= nr {
        let mutable rk: [integer] = []
        let mutable j = 0
        while j < 4 {
            let w = words[4 * r + j]
            rk.push(w & 255)
            rk.push((w >> 8) & 255)
            rk.push((w >> 16) & 255)
            rk.push((w >> 24) & 255)
            j += 1
        }
        rks.push(rk)
        r += 1
    }
    return rks
}

function x86half_aes_xor16(a: [integer], b: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < 16 {
        out.push((x86half_list_i(a, i, 0) ^ x86half_list_i(b, i, 0)) & 255)
        i += 1
    }
    return out
}

function x86half_aes_encrypt_block(input: [integer], keybytes: [integer], nk: integer) -> [integer] {
    let rks = x86half_aes_key_expand(keybytes, nk)
    let nr = rks.length() - 1
    let mutable state = x86half_aes_xor16(input, rks[0])
    let mutable r = 1
    while r < nr {
        state = arch.r2_aes_block_enc(state, rks[r], false)
        r += 1
    }
    state = arch.r2_aes_block_enc(state, rks[nr], true)
    return state
}

function x86half_aes_decrypt_block(input: [integer], keybytes: [integer], nk: integer) -> [integer] {
    let rks = x86half_aes_key_expand(keybytes, nk)
    let nr = rks.length() - 1
    let mutable state = x86half_aes_xor16(input, rks[nr])
    let mutable r = nr - 1
    while r >= 1 {
        state = arch.r2_aes_invshiftrows(state)
        state = arch.r2_aes_invsubbytes(state)
        state = x86half_aes_xor16(state, rks[r])
        state = arch.r2_aes_invmixcolumns(state)
        r -= 1
    }
    state = arch.r2_aes_invshiftrows(state)
    state = arch.r2_aes_invsubbytes(state)
    state = x86half_aes_xor16(state, rks[0])
    return state
}

function x86half_iwkey_ensure() {
    let mutable g = X86HALF_IWKEY
    while g.length() < 52 {
        g.push(0)
    }
}

function x86half_loadiwkey(control: integer, integrity_key: [integer], key_lo: [integer], key_hi: [integer]) {
    x86half_iwkey_ensure()
    let c0 = control & 255
    let c1 = (control >> 8) & 255
    let c2 = (control >> 16) & 255
    let c3 = (control >> 24) & 255
    let mutable g = X86HALF_IWKEY
    g[0] = c0
    g[1] = c1
    g[2] = c2
    g[3] = c3
    let ik = x86half_vec_bytes(integrity_key, 16)
    let kl = x86half_vec_bytes(key_lo, 16)
    let kh = x86half_vec_bytes(key_hi, 16)
    let mutable i = 0
    while i < 16 {
        g[4 + i] = x86half_list_i(ik, i, 0) & 255
        g[20 + i] = x86half_list_i(kl, i, 0) & 255
        g[36 + i] = x86half_list_i(kh, i, 0) & 255
        i += 1
    }
}

function x86half_keylock_stream(i: integer, params: integer) -> integer {
    x86half_iwkey_ensure()
    let p = params & 4294967295
    let idx = (i + (p & 15)) % 16
    let b1 = X86HALF_IWKEY[4 + idx] & 255
    let b2 = ((arch.ushr(p, 8, 32)) + i * 29) & 255
    return (b1 ^ b2 ^ ((i * 73 + 19) & 255)) & 255
}

function x86half_keylock_checksum(params: integer, kb: [integer], nbytes: integer) -> integer {
    let mutable s = 90 + (params & 255) + ((params >> 8) & 255) + ((params >> 16) & 255) + ((params >> 24) & 255)
    let mutable i = 0
    while i < nbytes {
        s += x86half_list_i(kb, i, 0) & 255
        i += 1
    }
    return s & 4294967295
}

function x86half_keylock_write_u32(mutable mem: [integer], pos: integer, val: integer) {
    let mutable k = 0
    while k < 4 {
        mem[pos + k] = arch.ushr(val & 4294967295, 8 * k, 32) & 255
        k += 1
    }
}

function x86half_keylock_write_handle(mutable mem: [integer], offset: integer, params: integer, keybytes: [integer], nbytes: integer, is256: boolean) {
    let mutable total = 64
    if arch.notb(is256) then { total = 48 }
    while mem.length() < offset + total {
        mem.push(0)
    }
    let mutable i = 0
    while i < total {
        mem[offset + i] = 0
        i += 1
    }
    mem[offset] = 88
    if is256 then { mem[offset + 1] = 2 } else { mem[offset + 1] = 1 }
    x86half_keylock_write_u32(mem, offset + 2, params & 4294967295)
    i = 0
    while i < nbytes {
        let b = x86half_list_i(keybytes, i, 0) & 255
        mem[offset + 6 + i] = b ^ x86half_keylock_stream(i, params)
        i += 1
    }
    let csum = x86half_keylock_checksum(params, keybytes, nbytes)
    x86half_keylock_write_u32(mem, offset + 38, csum)
}

function x86half_encodekey(key_params: integer, key: [integer], key_hi: [integer], mutable mem: [integer], offset: integer, is256: boolean) -> integer {
    let kb = x86half_vec_bytes(key, 16)
    let mutable all: [integer] = []
    let mutable i = 0
    while i < 16 {
        all.push(x86half_list_i(kb, i, 0) & 255)
        i += 1
    }
    if is256 then {
        let kh = x86half_vec_bytes(key_hi, 16)
        i = 0
        while i < 16 {
            all.push(x86half_list_i(kh, i, 0) & 255)
            i += 1
        }
    }
    let nbytes = 16
    let mutable n2 = nbytes
    if is256 then { n2 = 32 }
    x86half_keylock_write_handle(mem, offset, key_params, all, n2, is256)
    return key_params & 4294967295
}

function x86half_keylock_read_u32(mem: [integer], pos: integer) -> integer {
    return x86half_read32(mem, pos) & 4294967295
}

function x86half_keylock_decode(mem: [integer], offset: integer, is256: boolean) -> [integer] {
    if offset < 0 or offset + 6 > mem.length() then { return [] }
    if (mem[offset] & 255) != 88 then { return [] }
    let kind = mem[offset + 1] & 255
    if is256 then {
        if kind != 2 then { return [] }
    } else {
        if kind != 1 then { return [] }
    }
    let params = x86half_keylock_read_u32(mem, offset + 2)
    let nbytes = 32
    let mutable nb = nbytes
    if arch.notb(is256) then { nb = 16 }
    if offset + 42 > mem.length() then { return [] }
    let mutable kb: [integer] = []
    let mutable i = 0
    while i < nb {
        if offset + 6 + i >= mem.length() then { return [] }
        let b = mem[offset + 6 + i] & 255
        kb.push(b ^ x86half_keylock_stream(i, params))
        i += 1
    }
    let csum = x86half_keylock_checksum(params, kb, nb)
    if csum != x86half_keylock_read_u32(mem, offset + 38) then { return [] }
    return kb
}

function x86half_aeskl_single(mutable mem_out: [integer], out_off: integer, input: [integer], mem_handle: [integer], handle_off: integer, is256: boolean, dec: boolean) -> integer {
    let kb = x86half_keylock_decode(mem_handle, handle_off, is256)
    let mutable nb = 16
    if is256 then { nb = 32 }
    if kb.length() < nb then { return 1 }
    let inb = x86half_vec_bytes(input, 16)
    let nk = 4
    let mutable nk2 = nk
    if is256 then { nk2 = 8 }
    let mutable res: [integer] = []
    if dec then {
        res = x86half_aes_decrypt_block(inb, kb, nk2)
    } else {
        res = x86half_aes_encrypt_block(inb, kb, nk2)
    }
    while mem_out.length() < out_off + 16 {
        mem_out.push(0)
    }
    let mutable i = 0
    while i < 16 {
        mem_out[out_off + i] = x86half_list_i(res, i, 0) & 255
        i += 1
    }
    return 0
}

function x86half_aeskl_wide(mutable mem_out: [integer], out_off: integer, mem_in: [integer], in_off: integer, mem_handle: [integer], handle_off: integer, is256: boolean, dec: boolean) -> integer {
    let kb = x86half_keylock_decode(mem_handle, handle_off, is256)
    let mutable nb = 16
    if is256 then { nb = 32 }
    if kb.length() < nb then { return 1 }
    let nk = 4
    let mutable nk2 = nk
    if is256 then { nk2 = 8 }
    let mutable b = 0
    while b < 8 {
        let mutable inb: [integer] = []
        let mutable i = 0
        while i < 16 {
            let mutable x = 0
            if in_off + b * 16 + i < mem_in.length() then { x = mem_in[in_off + b * 16 + i] }
            inb.push(x & 255)
            i += 1
        }
        let mutable res: [integer] = []
        if dec then {
            res = x86half_aes_decrypt_block(inb, kb, nk2)
        } else {
            res = x86half_aes_encrypt_block(inb, kb, nk2)
        }
        while mem_out.length() < out_off + (b + 1) * 16 {
            mem_out.push(0)
        }
        i = 0
        while i < 16 {
            mem_out[out_off + b * 16 + i] = x86half_list_i(res, i, 0) & 255
            i += 1
        }
        b += 1
    }
    return 0
}


// ---------------------------------------------------------------------------
// AMX tile state and operations (X86Tile1024i / architectural tile file)
// ---------------------------------------------------------------------------

function x86half_tile_zero_data(n: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n {
        out.push(0)
        i += 1
    }
    return out
}

function x86half_tiles_ensure() {
    let mutable tiles = X86HALF_TILES
    while tiles.length() < 8 {
        tiles.push(x86half_tile_zero_data(1024))
    }
    let mutable cfg = X86HALF_TILE_CFG
    while cfg.length() < 64 {
        cfg.push(0)
    }
}

function x86half_tile_global(i: integer) -> [integer] {
    x86half_tiles_ensure()
    return X86HALF_TILES[i & 7]
}

function x86half_tile_cfg_rows(i: integer) -> integer {
    x86half_tiles_ensure()
    let r = X86HALF_TILE_CFG[48 + (i & 7)]
    if r > 16 then { return 16 }
    return r
}

function x86half_tile_cfg_colsb(i: integer) -> integer {
    x86half_tiles_ensure()
    let j = i & 7
    let c = X86HALF_TILE_CFG[16 + 2 * j] | (X86HALF_TILE_CFG[17 + 2 * j] << 8)
    let mutable cc = c
    if cc > 64 then { cc = 64 }
    if (cc % 4) != 0 then { cc = cc - (cc % 4) }
    return cc
}

function x86half_tile_hw_active() -> boolean {
    if not x86half_hw_amx_ok() then { return false }
    x86half_tiles_ensure()
    return (X86HALF_TILE_CFG[0] & 255) == 1
}

function x86half_tile_cfg_load_model(mem: [integer], offset: integer) {
    x86half_tiles_ensure()
    let mutable i = 0
    while i < 64 {
        let mutable b = 0
        if offset + i >= 0 and offset + i < mem.length() then { b = mem[offset + i] & 255 }
        let mutable cfgw = X86HALF_TILE_CFG
        cfgw[i] = b
        i += 1
    }
    if X86HALF_TILE_CFG[0] == 0 then {
        let mutable t = 0
        while t < 8 {
            let mutable tl = X86HALF_TILES[t]
            let mutable k = 0
            while k < 1024 {
                tl[k] = 0
                k += 1
            }
            t += 1
        }
    }
}

function x86half_tile_set_cfg_from_mem(mem: [integer], offset: integer) {
    let valid = x86half_hw_tile_cfg_valid(mem, offset)
    x86half_tile_cfg_load_model(mem, offset)
    if valid and x86half_hw_amx_ok() then {
        // Real LDTILECFG over a 64-byte aligned copy of the config image.
        let (raw, base) = x86half_native_alloc(64, 64)
        x86half_native_write(mem, offset, base, 64)
        _runtime_x86_tile_loadconfig(base, 0)
        x86half_native_free(raw)
    }
}

function x86half_tile_get_cfg_to_mem(mutable mem: [integer], offset: integer) {
    x86half_tiles_ensure()
    while mem.length() < offset + 64 {
        mem.push(0)
    }
    if x86half_hw_amx_ok() then {
        // Real STTILECFG into an aligned scratch buffer, copied to list memory.
        let (raw, base) = x86half_native_alloc(64, 64)
        _runtime_x86_tile_storeconfig(base, 0)
        x86half_native_read(mem, offset, base, 64)
        x86half_native_free(raw)
        let mutable cfgw = X86HALF_TILE_CFG
        let mutable i = 0
        while i < 64 {
            cfgw[i] = mem[offset + i] & 255
            i += 1
        }
        return
    }
    let mutable i = 0
    while i < 64 {
        mem[offset + i] = X86HALF_TILE_CFG[i] & 255
        i += 1
    }
}

function x86half_tile_release_global() {
    if x86half_hw_amx_ok() then {
        // Real TILERELEASE.
        _runtime_x86_tile_release()
    }
    x86half_tiles_ensure()
    let mutable cfgw = X86HALF_TILE_CFG
    let mutable i = 0
    while i < 64 {
        cfgw[i] = 0
        i += 1
    }
    let mutable t = 0
    while t < 8 {
        let mutable tl = X86HALF_TILES[t]
        let mutable k = 0
        while k < 1024 {
            tl[k] = 0
            k += 1
        }
        t += 1
    }
}

function x86half_tile_zero_global(i: integer) {
    if x86half_tile_hw_active() then {
        // Real TILEZERO on tmm(i); the software mirror below stays in sync.
        _runtime_x86_tile_zero(i & 7)
    }
    let mutable tl = x86half_tile_global(i)
    let mutable k = 0
    while k < 1024 {
        tl[k] = 0
        k += 1
    }
}

function x86half_tile_load_global(i: integer, mem: [integer], base_off: integer, stride: integer) {
    let rows = x86half_tile_cfg_rows(i)
    let colsb = x86half_tile_cfg_colsb(i)
    let mutable hw_done = false
    if x86half_tile_hw_active() and rows > 0 and colsb > 0 and stride >= 0 then {
        let span = (rows - 1) * stride + colsb
        if span > 0 and span <= 1048576 then {
            // Real TILELOADD from an aligned native copy of the row span.
            let (raw, base) = x86half_native_alloc(span, 64)
            x86half_native_write(mem, base_off, base, span)
            _runtime_x86_tile_loadd(i & 7, base, 0, stride)
            x86half_native_free(raw)
            hw_done = true
        }
    }
    // Software mirror (and fallback when AMX is unavailable) keeps explicit
    // row-inspection helpers coherent with the loaded tile contents.
    let mutable tl = x86half_tile_global(i)
    let mutable k = 0
    while k < 1024 {
        tl[k] = 0
        k += 1
    }
    let mutable r = 0
    while r < rows {
        let mutable c = 0
        while c < colsb {
            let pos = base_off + r * stride + c
            let mutable b = 0
            if pos >= 0 and pos < mem.length() then { b = mem[pos] & 255 }
            tl[r * 64 + c] = b
            c += 1
        }
        r += 1
    }
    let _ = hw_done
}

function x86half_tile_store_global(i: integer, mutable mem: [integer], base_off: integer, stride: integer) {
    let rows = x86half_tile_cfg_rows(i)
    let colsb = x86half_tile_cfg_colsb(i)
    if rows > 0 and colsb > 0 then {
        if x86half_tile_hw_active() and stride >= 0 then {
            let span = (rows - 1) * stride + colsb
            if span > 0 and span <= 1048576 then {
                // Real TILESTORED into an aligned native buffer.
                let (raw, base) = x86half_native_alloc(span, 64)
                _runtime_x86_tile_stored(i & 7, base, 0, stride)
                x86half_native_read(mem, base_off, base, span)
                x86half_native_free(raw)
                let mutable tl = x86half_tile_global(i)
                let mutable r = 0
                while r < rows {
                    let mutable cc = 0
                    while cc < colsb {
                        tl[r * 64 + cc] = mem[base_off + r * stride + cc] & 255
                        cc += 1
                    }
                    r += 1
                }
                return
            }
        }
        // Software fallback when AMX is unavailable.
        let tl = x86half_tile_global(i)
        let need = base_off + (rows - 1) * stride + colsb
        while mem.length() < need {
            mem.push(0)
        }
        let mutable r = 0
        while r < rows {
            let mutable c = 0
            while c < colsb {
                mem[base_off + r * stride + c] = tl[r * 64 + c] & 255
                c += 1
            }
            r += 1
        }
    }
}

function x86half_tile_byte(t: [integer], row: integer, col: integer) -> integer {
    if row < 0 or row >= 16 or col < 0 or col >= 64 then { return 0 }
    return x86half_list_i(t, row * 64 + col, 0) & 255
}

function x86half_tile_u16(t: [integer], row: integer, col: integer) -> integer {
    return x86half_tile_byte(t, row, col) | (x86half_tile_byte(t, row, col + 1) << 8)
}

function x86half_tile_u32(t: [integer], row: integer, col: integer) -> integer {
    return (x86half_tile_byte(t, row, col) |
            (x86half_tile_byte(t, row, col + 1) << 8) |
            (x86half_tile_byte(t, row, col + 2) << 16) |
            (x86half_tile_byte(t, row, col + 3) << 24)) & 4294967295
}

function x86half_tile_set_byte(mutable t: [integer], row: integer, col: integer, val: integer) {
    if row >= 0 and row < 16 and col >= 0 and col < 64 then {
        t[row * 64 + col] = val & 255
    }
}

function x86half_tile_set_u32(mutable t: [integer], row: integer, col: integer, val: integer) {
    let mutable k = 0
    while k < 4 {
        x86half_tile_set_byte(t, row, col + k, arch.ushr(val & 4294967295, 8 * k, 32) & 255)
        k += 1
    }
}

function x86half_fp8_e5m2(b: integer) -> float {
    let x = b & 255
    let sign = (x >> 7) & 1
    let exp = (x >> 2) & 31
    let frac = x & 3
    let mutable v = 0.0
    if exp == 31 then {
        if frac != 0 then { v = math.nan() } else { v = math.inf(0) }
    } else if exp == 0 then {
        v = math.ldexp(frac as float, -16)
    } else {
        v = math.ldexp(1.0 + (frac as float) / 4.0, exp - 15)
    }
    if sign == 1 then { v = -v }
    return v
}

function x86half_fp8_e4m3(b: integer) -> float {
    let x = b & 255
    let sign = (x >> 7) & 1
    let exp = (x >> 3) & 15
    let frac = x & 7
    let mutable v = 0.0
    if exp == 15 and frac == 7 then {
        v = math.nan()
    } else if exp == 0 then {
        v = math.ldexp(frac as float, -9)
    } else {
        v = math.ldexp(1.0 + (frac as float) / 8.0, exp - 7)
    }
    if sign == 1 then { v = -v }
    return v
}

function x86half_tile_dp(mutable dst: [integer], a: [integer], b: [integer], rows_d: integer, colsb_d: integer, colsb_a: integer, kind: integer) {
    let nd = colsb_d / 4
    let mutable m = 0
    while m < rows_d {
        let mutable n = 0
        while n < nd {
            let oldbits = x86half_tile_u32(dst, m, 4 * n)
            let oldf = x86half_f32_of_bits(oldbits)
            let mutable sum = oldf as float
            if kind == 0 or kind == 1 then {
                let pairs = colsb_a / 4
                let mutable k = 0
                while k < pairs {
                    let a0 = x86half_tile_u16(a, m, 4 * k)
                    let a1 = x86half_tile_u16(a, m, 4 * k + 2)
                    let b0 = x86half_tile_u16(b, k, 4 * n)
                    let b1 = x86half_tile_u16(b, k, 4 * n + 2)
                    let mutable fa0 = 0.0
                    let mutable fa1 = 0.0
                    let mutable fb0 = 0.0
                    let mutable fb1 = 0.0
                    if kind == 0 then {
                        fa0 = x86half_bf16_to_f32(a0)
                        fa1 = x86half_bf16_to_f32(a1)
                        fb0 = x86half_bf16_to_f32(b0)
                        fb1 = x86half_bf16_to_f32(b1)
                    } else {
                        fa0 = x86half_h2f(a0)
                        fa1 = x86half_h2f(a1)
                        fb0 = x86half_h2f(b0)
                        fb1 = x86half_h2f(b1)
                    }
                    sum += fa0 * fb0 + fa1 * fb1
                    k += 1
                }
            } else if kind >= 2 and kind <= 5 then {
                let mutable i = 0
                while i < colsb_a {
                    let ab = x86half_tile_byte(a, m, i)
                    let bb = x86half_tile_byte(b, i / 4, 4 * n + (i % 4))
                    let mutable av = 0
                    let mutable bv = 0
                    if kind == 2 or kind == 3 then {
                        av = arch.sx(ab, 8)
                    } else {
                        av = ab & 255
                    }
                    if kind == 2 or kind == 4 then {
                        bv = arch.sx(bb, 8)
                    } else {
                        bv = bb & 255
                    }
                    sum += (av * bv) as float
                    i += 1
                }
            } else if kind >= 6 and kind <= 9 then {
                let mutable i = 0
                while i < colsb_a {
                    let ab = x86half_tile_byte(a, m, i)
                    let bb = x86half_tile_byte(b, i / 4, 4 * n + (i % 4))
                    let mutable fa = 0.0
                    let mutable fb = 0.0
                    if kind == 6 then {
                        fa = x86half_fp8_e5m2(ab)
                        fb = x86half_fp8_e5m2(bb)
                    } else if kind == 7 then {
                        fa = x86half_fp8_e4m3(ab)
                        fb = x86half_fp8_e4m3(bb)
                    } else if kind == 8 then {
                        fa = x86half_fp8_e5m2(ab)
                        fb = x86half_fp8_e4m3(bb)
                    } else {
                        fa = x86half_fp8_e4m3(ab)
                        fb = x86half_fp8_e5m2(bb)
                    }
                    sum += fa * fb
                    i += 1
                }
            } else {
                let cpx = colsb_a / 4
                let mutable sumr = 0.0
                let mutable sumi = 0.0
                let mutable k = 0
                while k < cpx {
                    let ar = x86half_h2f(x86half_tile_u16(a, m, 4 * k))
                    let ai = x86half_h2f(x86half_tile_u16(a, m, 4 * k + 2))
                    let br = x86half_h2f(x86half_tile_u16(b, k, 4 * n))
                    let bi = x86half_h2f(x86half_tile_u16(b, k, 4 * n + 2))
                    sumr += ar * br - ai * bi
                    sumi += ai * br + ar * bi
                    k += 1
                }
                if kind == 10 then { sum += sumr } else { sum += sumi }
            }
            x86half_tile_set_u32(dst, m, 4 * n, x86half_f32_bits(sum))
            n += 1
        }
        let mutable c = colsb_d
        while c < 64 {
            x86half_tile_set_byte(dst, m, c, 0)
            c += 1
        }
        m += 1
    }
    let mutable r = rows_d
    while r < 16 {
        let mutable c = 0
        while c < 64 {
            x86half_tile_set_byte(dst, r, c, 0)
            c += 1
        }
        r += 1
    }
}

function x86half_tile_dp_global(dst_i: integer, a_i: integer, b_i: integer, kind: integer) {
    if x86half_tile_hw_active() and kind >= 0 and kind <= 5 then {
        // Real TDP instructions for the six legacy AMX tile dot-product forms.
        // Kinds 6..11 are AMX-FP8/complex forms with no runtime primitive and
        // stay in the software tile model below.
        let d = dst_i & 7
        let a = a_i & 7
        let b = b_i & 7
        if kind == 0 then {
            _runtime_x86_tile_dpbf16ps(d, a, b)
        } else if kind == 1 then {
            _runtime_x86_tile_dpfp16ps(d, a, b)
        } else if kind == 2 then {
            _runtime_x86_tile_dpbssd(d, a, b)
        } else if kind == 3 then {
            _runtime_x86_tile_dpbsud(d, a, b)
        } else if kind == 4 then {
            _runtime_x86_tile_dpbusd(d, a, b)
        } else {
            _runtime_x86_tile_dpbuud(d, a, b)
        }
    }
    // Software mirror (also fallback when AMX is unavailable).  Keeping the
    // mirror updated lets cvtrow/movrow helpers and deterministic AMX tests
    // observe the result even though hardware TMM registers are authoritative.
    let td = x86half_tile_global(dst_i)
    let ta = x86half_tile_global(a_i)
    let tb = x86half_tile_global(b_i)
    x86half_tile_dp(td, ta, tb, x86half_tile_cfg_rows(dst_i), x86half_tile_cfg_colsb(dst_i), x86half_tile_cfg_colsb(a_i), kind)
}

// Low-level __tile* intrinsics operate on explicit 1024-byte architectural
// tile records (not numbered TMM registers), so these remain the software
// tile model; the high-level _tile_* numbered-tile API above uses hardware.
function x86half_tile_rec_load(mem: [integer], offset: integer) -> X86Tile1024i {
    let mutable d: [integer] = []
    let mutable i = 0
    while i < 1024 {
        let mutable b = 0
        if offset + i >= 0 and offset + i < mem.length() then { b = mem[offset + i] & 255 }
        d.push(b)
        i += 1
    }
    return X86Tile1024i(data: d)
}

function x86half_tile_rec_store(mutable mem: [integer], offset: integer, t: X86Tile1024i) {
    while mem.length() < offset + 1024 {
        mem.push(0)
    }
    let d = t.data
    let mutable i = 0
    while i < 1024 {
        mem[offset + i] = x86half_list_i(d, i, 0) & 255
        i += 1
    }
}

function x86half_tile_low_loadd(mutable mem: [integer], offset: integer, base: [integer], base_off: integer, stride: integer) {
    let mutable d: [integer] = []
    let mutable i = 0
    while i < 1024 {
        d.push(0)
        i += 1
    }
    let mutable r = 0
    while r < 16 {
        let mutable c = 0
        while c < 64 {
            let pos = base_off + r * stride + c
            let mutable b = 0
            if pos >= 0 and pos < base.length() then { b = base[pos] & 255 }
            d[r * 64 + c] = b
            c += 1
        }
        r += 1
    }
    while mem.length() < offset + 1024 {
        mem.push(0)
    }
    i = 0
    while i < 1024 {
        mem[offset + i] = d[i] & 255
        i += 1
    }
}

function x86half_tile_low_stored(mutable mem: [integer], base_off: integer, stride: integer, src: X86Tile1024i) {
    let need = base_off + 15 * stride + 64
    while mem.length() < need {
        mem.push(0)
    }
    let d = src.data
    let mutable r = 0
    while r < 16 {
        let mutable c = 0
        while c < 64 {
            mem[base_off + r * stride + c] = x86half_list_i(d, r * 64 + c, 0) & 255
            c += 1
        }
        r += 1
    }
}

function x86half_tile_low_zero(mutable mem: [integer], offset: integer) {
    while mem.length() < offset + 1024 {
        mem.push(0)
    }
    let mutable i = 0
    while i < 1024 {
        mem[offset + i] = 0
        i += 1
    }
}

function x86half_tile_low_dp(mutable mem: [integer], offset: integer, a: X86Tile1024i, b: X86Tile1024i, kind: integer) {
    let dtile = x86half_tile_rec_load(mem, offset)
    let ad = a.data
    let bd = b.data
    let dd = dtile.data
    x86half_tile_dp(dd, ad, bd, 16, 64, 64, kind)
    let outrec = X86Tile1024i(data: dd)
    x86half_tile_rec_store(mem, offset, outrec)
}

function x86half_tile_movrow_data(t: [integer], row: integer, rows: integer, colsb: integer) -> [integer] {
    let mutable out: [integer] = []
    if row < 0 or row >= rows then {
        let mutable z = 0
        while z < 16 {
            out.push(0)
            z += 1
        }
        return out
    }
    let nd = colsb / 4
    let mutable i = 0
    while i < 16 {
        if i < nd then {
            out.push(x86half_tile_u32(t, row, 4 * i))
        } else {
            out.push(0)
        }
        i += 1
    }
    return out
}

function x86half_tile_cvtrowd2ps_data(t: [integer], row: integer, rows: integer, colsb: integer) -> [float] {
    let mutable out: [float] = []
    let nd = colsb / 4
    let mutable i = 0
    while i < 16 {
        if row >= 0 and row < rows and i < nd then {
            let bits = x86half_tile_u32(t, row, 4 * i)
            let sv = arch.sx(bits, 32)
            out.push(x86half_f32(sv as float))
        } else {
            out.push(0.0)
        }
        i += 1
    }
    return out
}

function x86half_tile_cvtrowps2_data(t: [integer], row: integer, rows: integer, colsb: integer, kind: integer) -> [integer] {
    let mutable out: [integer] = []
    let nd = colsb / 4
    let mutable i = 0
    while i < 16 {
        if row >= 0 and row < rows and i < nd then {
            let bits = x86half_tile_u32(t, row, 4 * i)
            let x = x86half_f32_of_bits(bits)
            let mutable conv = 0
            if kind <= 1 then {
                conv = x86half_f32_to_bf16_bits(x, 0)
            } else {
                conv = x86half_f32_to_hbits(x, 0)
            }
            if kind == 0 or kind == 2 then {
                out.push(0)
                out.push(conv)
            } else {
                out.push(conv)
                out.push(0)
            }
        } else {
            out.push(0)
            out.push(0)
        }
        i += 1
    }
    return out
}

function x86half_tile_movrow_global(tile: integer, row: integer) -> [integer] {
    let t = x86half_tile_global(tile)
    return x86half_tile_movrow_data(t, row, x86half_tile_cfg_rows(tile), x86half_tile_cfg_colsb(tile))
}

function x86half_tile_cvtrowd2ps_global(tile: integer, row: integer) -> [float] {
    let t = x86half_tile_global(tile)
    return x86half_tile_cvtrowd2ps_data(t, row, x86half_tile_cfg_rows(tile), x86half_tile_cfg_colsb(tile))
}

function x86half_tile_cvtrowps2_global(tile: integer, row: integer, kind: integer) -> [integer] {
    let t = x86half_tile_global(tile)
    return x86half_tile_cvtrowps2_data(t, row, x86half_tile_cfg_rows(tile), x86half_tile_cfg_colsb(tile), kind)
}


// ---------------------------------------------------------------------------
// System / control / CPU-state helpers
// ---------------------------------------------------------------------------

function x86half_getcsr() -> integer {
    return x86half_mxcsr_get()
}

function x86half_setcsr(val: integer) {
    x86half_mxcsr_set(val)
}

function x86half_mxcsr_mask_bits() -> integer {
    return 8064
}

function x86half_get_exception_mask() -> integer {
    return x86half_mxcsr_get() & 8064
}

function x86half_set_exception_mask(x: integer) {
    let cur = x86half_mxcsr_get()
    x86half_mxcsr_set((cur & (65535 - 8064)) | (x & 8064))
}

function x86half_get_exception_state() -> integer {
    return x86half_mxcsr_get() & 63
}

function x86half_set_exception_state(x: integer) {
    let cur = x86half_mxcsr_get()
    x86half_mxcsr_set((cur & (65535 - 63)) | (x & 63))
}

function x86half_get_flush_zero() -> integer {
    return x86half_mxcsr_get() & 32768
}

function x86half_set_flush_zero(x: integer) {
    let cur = x86half_mxcsr_get()
    x86half_mxcsr_set((cur & (65535 - 32768)) | (x & 32768))
}

function x86half_get_rounding_mode() -> integer {
    return x86half_mxcsr_get() & 24576
}

function x86half_set_rounding_mode(x: integer) {
    let cur = x86half_mxcsr_get()
    x86half_mxcsr_set((cur & (65535 - 24576)) | (x & 24576))
}

function x86half_xgetbv_state(xcr: integer) -> integer {
    if x86half_hw_osxsave_ok() then {
        // Real XGETBV (runtime verifies XCR0 is enabled by the OS).
        return _runtime_x86_xgetbv(xcr & 4294967295)
    }
    // OSXSAVE unavailable: XCR0 does not exist; keep deterministic fallback.
    if (xcr & 4294967295) == 0 then {
        return X86HALF_XCR[0]
    }
    return 0
}

function x86half_xsetbv_state(a: integer, val: integer) {
    if (a & 4294967295) != 0 then { return }
    if not x86half_hw_osxsave_ok() then {
        // Legacy software fallback when the platform has no XCR0.
        let mutable x = X86HALF_XCR
        x[0] = val & 4294967295
        return
    }
    // XSETBV is privileged.  Guard against #GP by only issuing it for an
    // XCR0 value whose bits are a subset of CPUID.(EAX=0xD,ECX=0):EAX and
    // which keeps the mandatory x87/SSE bits set.  In user mode the runtime
    // primitive reports false without modifying state.
    let supported = x86half_hw_xcr0_supported()
    let low = val & 4294967295
    let high = (val >> 32) & 4294967295
    if high == 0 and (low & (4294967295 - supported)) == 0 and (low & 3) == 3 then {
        let ok = _runtime_x86_xsetbv(0, low)
        if ok then {
            let mutable x = X86HALF_XCR
            x[0] = low
        }
    }
}

function x86half_fence() {
    let r = threadx.fence(MemoryOrder.sequential)
    when r is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { _runtime_fail("x86half: fence failed") }
    }
}

function x86half_cache_flush(mem: [integer], offset: integer, op: integer) {
    x86half_fence()
    // Program-visible X lists do not expose their internal data address.
    // Flush a native 64-byte-aligned buffer holding the same line bytes so
    // the real CLFLUSH/CLFLUSHOPT/CLWB instruction executes; this does not
    // alter runtime-owned list cache lines.  CPUID guards use the legacy
    // CLFLUSH encoding when an optional instruction is unavailable.
    let (raw, base) = x86half_native_alloc(64, 64)
    x86half_native_write(mem, offset, base, 64)
    if op == 1 and x86half_hw_clflushopt_ok() then {
        _runtime_x86_clflushopt(base, 0)
    } else if op == 2 and x86half_hw_clwb_ok() then {
        _runtime_x86_clwb(base, 0)
    } else {
        _runtime_x86_clflush(base, 0)
    }
    x86half_native_free(raw)
}

function x86half_mem_zero(mutable mem: [integer], pos: integer, nbytes: integer) {
    while mem.length() < pos + nbytes {
        mem.push(0)
    }
    let mutable i = 0
    while i < nbytes {
        mem[pos + i] = 0
        i += 1
    }
}

function x86half_fxsave(mem: [integer], offset: integer, is64: boolean) {
    let _ = is64
    if x86half_hw_fxsr_ok() then {
        // Real FXSAVE(.64) into a 16-byte aligned native buffer.
        let (raw, base) = x86half_native_alloc(512, 16)
        _runtime_x86_fxsave(base, 0)
        x86half_native_read(mem, offset, base, 512)
        x86half_native_free(raw)
        let mutable g = X86HALF_MXCSR
        g[0] = x86half_read32(mem, offset + 24) & 65535
        return
    }
    // Fallback descriptor when CPUID reports FXSR unavailable.
    let mutable m = mem
    x86half_mem_zero(m, offset, 512)
    m[offset] = 127
    m[offset + 1] = 3
    x86half_write32(m, offset + 24, x86half_mxcsr_get())
    x86half_write32(m, offset + 28, 65535)
}

function x86half_fxrstor(mem: [integer], offset: integer, is64: boolean) {
    let _ = is64
    if x86half_hw_fxsr_ok() then {
        // Real FXRSTOR(.64) from a native aligned image of the list memory.
        let (raw, base) = x86half_native_alloc(512, 16)
        x86half_native_write(mem, offset, base, 512)
        _runtime_x86_fxrstor(base, 0)
        x86half_native_free(raw)
        let mutable g = X86HALF_MXCSR
        g[0] = _runtime_x86_get_mxcsr() & 65535
        return
    }
    if offset >= 0 and offset + 28 <= mem.length() then {
        let v = x86half_read32(mem, offset + 24) & 65535
        x86half_mxcsr_set(v)
    }
}

function x86half_xsave_state(mutable mem: [integer], offset: integer, mask: integer, is64: boolean, variant: integer) {
    let _ = is64
    if x86half_hw_osxsave_ok() then {
        let size = x86half_hw_xsave_size()
        let (raw, base) = x86half_native_alloc(size, 64)
        // variant: 0 XSAVE, 1 XSAVEOPT, 2 XSAVEC, 3 XSAVES.
        // XSAVES is ring-0 only; in user mode use the non-privileged XSAVE
        // hardware instruction instead of risking a privileged #GP.
        if variant == 1 and x86half_hw_xsaveopt_ok() then {
            _runtime_x86_xsaveopt(base, 0, mask)
        } else if variant == 2 and x86half_hw_xsavec_ok() then {
            _runtime_x86_xsavec(base, 0, mask)
        } else if variant == 3 then {
            _runtime_x86_xsave(base, 0, mask)
        } else {
            _runtime_x86_xsave(base, 0, mask)
        }
        x86half_native_read(mem, offset, base, size)
        x86half_native_free(raw)
        if offset + 28 <= mem.length() then {
            let mutable g = X86HALF_MXCSR
            g[0] = x86half_read32(mem, offset + 24) & 65535
        }
        return
    }
    // Fallback descriptor when OSXSAVE is unavailable.
    x86half_fxsave(mem, offset, is64)
    while mem.length() < offset + 576 {
        mem.push(0)
    }
    let saved = mask & 3
    x86half_write32(mem, offset + 512, saved)
    x86half_write32(mem, offset + 516, 0)
    let mutable i = 0
    while i < 48 {
        mem[offset + 520 + i] = 0
        i += 1
    }
}

function x86half_xrstor_state(mem: [integer], offset: integer, mask: integer, is64: boolean, variant: integer) {
    let _ = is64
    if x86half_hw_osxsave_ok() then {
        let size = x86half_hw_xsave_size()
        let (raw, base) = x86half_native_alloc(size, 64)
        x86half_native_write(mem, offset, base, size)
        // XRSTORS is ring-0 only; use XRSTOR hardware path from user mode.
        let _ = variant
        _runtime_x86_xrstor(base, 0, mask)
        x86half_native_free(raw)
        let mutable g = X86HALF_MXCSR
        g[0] = _runtime_x86_get_mxcsr() & 65535
        return
    }
    if (mask & 2) != 0 then {
        x86half_fxrstor(mem, offset, is64)
    }
    if offset >= 0 and offset + 528 <= mem.length() then {
        let bv = x86half_read32(mem, offset + 512)
        if (bv & 2) != 0 and offset + 28 <= mem.length() then {
            let v = x86half_read32(mem, offset + 24) & 65535
            x86half_mxcsr_set(v)
        }
    }
}

function x86half_cpuid_model(leaf: integer, subleaf: integer) -> X86CpuidResult {
    // Real CPUID instruction via the runtime primitive.
    let (eax, ebx, ecx, edx) = _runtime_x86_cpuid(leaf & 4294967295, subleaf & 4294967295)
    return X86CpuidResult(eax: eax & 4294967295, ebx: ebx & 4294967295,
                          ecx: ecx & 4294967295, edx: edx & 4294967295)
}

function x86half_rdtsc() -> integer {
    // Real RDTSC cycle counter.
    return _runtime_x86_rdtsc()
}

function x86half_rdtscp(mutable mem: [integer], offset: integer) -> integer {
    // Real RDTSCP (falls back to RDTSC inside the runtime if CPUID says the
    // instruction is absent).  Writes IA32_TSC_AUX to memory.
    let (tsc, aux) = _runtime_x86_rdtscp()
    while mem.length() < offset + 4 {
        mem.push(0)
    }
    x86half_write32(mem, offset, aux & 4294967295)
    return tsc
}

function x86half_rand_step(mutable mem: [integer], offset: integer, nbytes: integer, seed: boolean) -> integer {
    // Real RDRAND/RDSEED instruction through the runtime primitive when the
    // CPU enumerates the feature.  No fake RNG fallback: an unsupported CPU or
    // a failed retry loop returns 0 (matching the *_step success flag).
    let width = nbytes * 8
    let mutable ok = false
    let mutable v = 0
    if seed then {
        let (s, value) = _runtime_x86_rdseed(width)
        ok = s
        v = value
    } else {
        let (s, value) = _runtime_x86_rdrand(width)
        ok = s
        v = value
    }
    if not ok then { return 0 }
    while mem.length() < offset + nbytes {
        mem.push(0)
    }
    let mutable i = 0
    while i < nbytes {
        mem[offset + i] = (v >> (8 * i)) & 255
        i += 1
    }
    return 1
}

function x86half_xbegin() -> integer {
    if x86half_hw_rtm_ok() then {
        // Real XBEGIN when the CPU enumerates RTM.
        return _runtime_x86_xbegin()
    }
    // Deterministic software transaction-status model is used only on CPUs
    // that do not enumerate RTM; it models begin/end/abort bookkeeping for
    // API coverage and does not claim hardware transactional rollback.
    let mutable t = X86HALF_TXN
    if t[1] != 0 then {
        let code = t[1]
        t[1] = 0
        t[0] = 0
        return 1 | (code << 24)
    }
    t[0] = 1
    return 4294967295
}

function x86half_xend() {
    if x86half_hw_rtm_ok() then {
        _runtime_x86_xend()
        return
    }
    let mutable t = X86HALF_TXN
    t[0] = 0
}

function x86half_xtest() -> integer {
    if x86half_hw_rtm_ok() then {
        if _runtime_x86_xtest() then { return 1 }
        return 0
    }
    if X86HALF_TXN[0] != 0 then { return 1 }
    return 0
}

function x86half_xabort(code: integer) {
    if x86half_hw_rtm_ok() then {
        _runtime_x86_xabort(code & 255)
        return
    }
    let mutable t = X86HALF_TXN
    t[1] = code & 255
    t[0] = 0
}

function x86half_xabort_code(status: integer) -> integer {
    return arch.ushr(status & 4294967295, 24, 32) & 255
}

function x86half_lock_acquire() -> SyncAtomicInteger {
    let mutable lock = X86HALF_CMPXCHG_LOCK
    if lock.length() == 0 then {
        lock.push(sync.atomic_integer(0))
    }
    let atom = lock[0]
    let mutable done = false
    while arch.notb(done) {
        let r = sync.atomic_integer_compare_exchange(atom, 0, 1)
        when r is {
            Result.ok(value: ex) => {
                if ex.swapped then { done = true }
            }
            Result.error(problem: _) => { done = true }
        }
    }
    return atom
}

function x86half_lock_release(atom: SyncAtomicInteger) {
    let r = sync.atomic_integer_store(atom, 0)
    when r is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { _runtime_fail("x86half: lock release failed") }
    }
}

function x86half_cmpxchg16b(mutable mem: [integer], offset: integer, oldv: Int128, newv: Int128, success: integer, failure: integer) -> Int128 {
    let _ = success
    let _ = failure
    if x86half_hw_cmpxchg16b_ok() then {
        // Real LOCK CMPXCHG16B on a 16-byte aligned native copy of memory.
        let (raw, base) = x86half_native_alloc(16, 16)
        x86half_native_write(mem, offset, base, 16)
        let old_lo = int128.lo(oldv)
        let old_hi = int128.hi(oldv)
        let new_lo = int128.lo(newv)
        let new_hi = int128.hi(newv)
        let (ok, cur_lo, cur_hi) = _runtime_x86_cmpxchg16b(base, 0, old_lo, old_hi, new_lo, new_hi)
        if ok then {
            x86half_native_read(mem, offset, base, 16)
        }
        x86half_native_free(raw)
        return int128.from_parts(cur_hi, cur_lo)
    }
    // Software spinlock fallback only when CPUID doesn't enumerate CMPXCHG16B.
    let atom = x86half_lock_acquire()
    let l0 = x86half_read32(mem, offset) & 4294967295
    let l1 = x86half_read32(mem, offset + 4) & 4294967295
    let l2 = x86half_read32(mem, offset + 8) & 4294967295
    let l3 = x86half_read32(mem, offset + 12) & 4294967295
    let cur = int128.make(l0, l1, l2, l3)
    if int128.eq(cur, oldv) then {
        while mem.length() < offset + 16 {
            mem.push(0)
        }
        x86half_write32(mem, offset, newv.l0)
        x86half_write32(mem, offset + 4, newv.l1)
        x86half_write32(mem, offset + 8, newv.l2)
        x86half_write32(mem, offset + 12, newv.l3)
    }
    x86half_lock_release(atom)
    return cur
}

function x86half_si_dwords(v: [integer]) -> [integer] {
    let mutable out: [integer] = []
    if v.length() == 8 then {
        let b0 = (x86half_list_i(v, 0, 0) & 65535) | ((x86half_list_i(v, 1, 0) & 65535) << 16)
        let b1 = (x86half_list_i(v, 2, 0) & 65535) | ((x86half_list_i(v, 3, 0) & 65535) << 16)
        let b2 = (x86half_list_i(v, 4, 0) & 65535) | ((x86half_list_i(v, 5, 0) & 65535) << 16)
        let b3 = (x86half_list_i(v, 6, 0) & 65535) | ((x86half_list_i(v, 7, 0) & 65535) << 16)
        out.push(b0 & 4294967295)
        out.push(b1 & 4294967295)
        out.push(b2 & 4294967295)
        out.push(b3 & 4294967295)
        return out
    }
    if v.length() >= 16 then {
        let mutable i = 0
        while i < 4 {
            let w = x86half_bytes_to_u32(v, 4 * i)
            out.push(w)
            i += 1
        }
        return out
    }
    let mutable i = 0
    while i < 4 {
        out.push(x86half_list_i(v, i, 0) & 4294967295)
        i += 1
    }
    return out
}

function x86half_bit64(lo: integer, hi: integer, pos: integer) -> integer {
    if pos < 0 or pos >= 64 then { return 0 }
    if pos < 32 then { return (arch.ushr(lo & 4294967295, pos, 32)) & 1 }
    return (arch.ushr(hi & 4294967295, pos - 32, 32)) & 1
}

function x86half_extract_si64(x: [integer], y: [integer]) -> [integer] {
    let xd = x86half_si_dwords(x)
    let yd = x86half_si_dwords(y)
    let xlo = xd[0]
    let xhi = xd[1]
    let ctrl = yd[0]
    let idx = (arch.ushr(ctrl & 4294967295, 8, 32)) & 63
    let mutable length = ctrl & 63
    if length == 0 then { length = 64 }
    let mutable rlo = 0
    let mutable rhi = 0
    let mutable i = 0
    while i < length {
        let bit = x86half_bit64(xlo, xhi, idx + i)
        if bit == 1 then {
            if i < 32 then {
                rlo = rlo | (1 << i)
            } else {
                rhi = rhi | (1 << (i - 32))
            }
        }
        i += 1
    }
    return [rlo & 4294967295, rhi & 4294967295, 0, 0]
}

function x86half_insert_si64(x: [integer], y: [integer]) -> [integer] {
    let xd = x86half_si_dwords(x)
    let yd = x86half_si_dwords(y)
    let xlo = xd[0]
    let xhi = xd[1]
    let ylo = yd[0]
    let yhi = yd[1]
    let ctrl = yd[2]
    let mutable length = ctrl & 63
    if length == 0 then { length = 64 }
    let idx = (arch.ushr(ctrl & 4294967295, 8, 32)) & 63
    let mutable rlo = 0
    let mutable rhi = 0
    let mutable pos = 0
    while pos < 64 {
        let mutable bit = x86half_bit64(xlo, xhi, pos)
        if pos >= idx and pos < idx + length then {
            bit = x86half_bit64(ylo, yhi, pos - idx)
        }
        if bit == 1 then {
            if pos < 32 then {
                rlo = rlo | (1 << pos)
            } else {
                rhi = rhi | (1 << (pos - 32))
            }
        }
        pos += 1
    }
    return [rlo & 4294967295, rhi & 4294967295, 0, 0]
}

// ---------------------------------------------------------------------------
// Additional scalar / complex scalar merge helpers
// ---------------------------------------------------------------------------

function x86half_scalar_bits_merge(src: [integer], k: integer, a: [integer], val: integer) -> [integer] {
    let mutable out: [integer] = []
    if (k & 1) == 1 then { out.push(val & 65535) } else { out.push(x86half_hget(src, 0, 8)) }
    let mutable i = 1
    while i < 8 {
        out.push(x86half_hget(a, i, 8))
        i += 1
    }
    return out
}

function x86half_scalar_bits_zerom(k: integer, a: [integer], val: integer) -> [integer] {
    let mutable out: [integer] = []
    if (k & 1) == 1 then { out.push(val & 65535) } else { out.push(0) }
    let mutable i = 1
    while i < 8 {
        out.push(x86half_hget(a, i, 8))
        i += 1
    }
    return out
}

function x86half_scalar_select(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_bits_merge(src, k, a, x86half_hget(b, 0, 8))
}

function x86half_scalar_select_zero_lane(k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_bits_zerom(k, a, x86half_hget(b, 0, 8))
}

function x86half_scalar_f_merge(src: [float], k: integer, a: [float], val: float) -> [float] {
    let mutable out: [float] = []
    if (k & 1) == 1 then { out.push(val) } else { out.push(x86half_list_f(src, 0, 0.0)) }
    let mutable i = 1
    while i < a.length() {
        out.push(a[i])
        i += 1
    }
    let mutable target = a.length()
    if target < 2 then { target = 2 }
    while out.length() < target {
        out.push(0.0)
    }
    return out
}

function x86half_scalar_f_zerom(k: integer, a: [float], val: float) -> [float] {
    let mutable out: [float] = []
    if (k & 1) == 1 then { out.push(val) } else { out.push(0.0) }
    let mutable i = 1
    while i < a.length() {
        out.push(a[i])
        i += 1
    }
    let mutable target = a.length()
    if target < 2 then { target = 2 }
    while out.length() < target {
        out.push(0.0)
    }
    return out
}

function x86half_scalar_scalef_merge(src: [integer], k: integer, a: [integer], b: [integer], rc: integer) -> [integer] {
    let mutable out: [integer] = []
    if (k & 1) == 1 then {
        out.push(x86half_hscalef(x86half_hget(a, 0, 8), x86half_hget(b, 0, 8), rc))
    } else {
        out.push(x86half_hget(src, 0, 8))
    }
    let mutable i = 1
    while i < 8 {
        out.push(x86half_hget(a, i, 8))
        i += 1
    }
    return out
}

function x86half_scalar_scalef_zerom(k: integer, a: [integer], b: [integer], rc: integer) -> [integer] {
    let mutable out: [integer] = []
    if (k & 1) == 1 then {
        out.push(x86half_hscalef(x86half_hget(a, 0, 8), x86half_hget(b, 0, 8), rc))
    } else {
        out.push(0)
    }
    let mutable i = 1
    while i < 8 {
        out.push(x86half_hget(a, i, 8))
        i += 1
    }
    return out
}

function x86half_cpair_mul(a: [integer], b: [integer], conj_b: boolean, fused: boolean, rc: integer) -> [integer] {
    let ar = x86half_hget(a, 0, 8)
    let ai = x86half_hget(a, 1, 8)
    let br = x86half_hget(b, 0, 8)
    let bi = x86half_hget(b, 1, 8)
    let mutable out: [integer] = []
    out.push(x86half_creal_mul(ar, ai, br, bi, conj_b, fused, false, rc))
    out.push(x86half_creal_mul(ar, ai, br, bi, conj_b, fused, true, rc))
    let mutable i = 2
    while i < 8 {
        out.push(x86half_hget(a, i, 8))
        i += 1
    }
    return out
}

function x86half_cpair_add(a: [integer], b: [integer], c: [integer], conj_b: boolean, fused: boolean, rc: integer) -> [integer] {
    let pair = x86half_cadd_vec(a, b, c, 2, conj_b, fused, rc)
    let mutable out: [integer] = []
    out.push(x86half_hget(pair, 0, 2))
    out.push(x86half_hget(pair, 1, 2))
    let mutable i = 2
    while i < 8 {
        out.push(x86half_hget(a, i, 8))
        i += 1
    }
    return out
}

function x86half_cpair_merge(src: [integer], k: integer, a: [integer], res: [integer]) -> [integer] {
    let mutable out: [integer] = []
    if (k & 1) == 1 then {
        out.push(x86half_hget(res, 0, 8))
        out.push(x86half_hget(res, 1, 8))
    } else {
        out.push(x86half_hget(src, 0, 8))
        out.push(x86half_hget(src, 1, 8))
    }
    let mutable i = 2
    while i < 8 {
        out.push(x86half_hget(a, i, 8))
        i += 1
    }
    return out
}

function x86half_cpair_zero(k: integer, a: [integer], res: [integer]) -> [integer] {
    let mutable out: [integer] = []
    if (k & 1) == 1 then {
        out.push(x86half_hget(res, 0, 8))
        out.push(x86half_hget(res, 1, 8))
    } else {
        out.push(0)
        out.push(0)
    }
    let mutable i = 2
    while i < 8 {
        out.push(x86half_hget(a, i, 8))
        i += 1
    }
    return out
}

// ---------------------------------------------------------------------------
// Real x86 hardware primitive bridge
//
// These helpers call the compiler/runtime x86 primitives where the host CPU
// and OS actually support the feature.  CPUID is always queried at runtime
// (never a canned model).  Software models remain only for features the CPU
// does not enumerate, for deterministic transaction-status testing when RTM is
// absent, and for explicit architectural tile records that do not address the
// hardware TMM register file.
// ---------------------------------------------------------------------------

function x86half_hw_cpuid(leaf: integer, sub: integer) -> (integer, integer, integer, integer) {
    return _runtime_x86_cpuid(leaf & 4294967295, sub & 4294967295)
}

function x86half_hw_leaf0_max() -> integer {
    let (a, b, c, d) = _runtime_x86_cpuid(0, 0)
    return a & 4294967295
}

function x86half_hw_feat1_ecx(bit: integer) -> integer {
    if x86half_hw_leaf0_max() < 1 then { return 0 }
    let (a, b, c, d) = _runtime_x86_cpuid(1, 0)
    return (c >> bit) & 1
}

function x86half_hw_feat1_edx(bit: integer) -> integer {
    if x86half_hw_leaf0_max() < 1 then { return 0 }
    let (a, b, c, d) = _runtime_x86_cpuid(1, 0)
    return (d >> bit) & 1
}

function x86half_hw_feat7_ebx(bit: integer) -> integer {
    if x86half_hw_leaf0_max() < 7 then { return 0 }
    let (a, b, c, d) = _runtime_x86_cpuid(7, 0)
    return (b >> bit) & 1
}

function x86half_hw_feat7_edx(bit: integer) -> integer {
    if x86half_hw_leaf0_max() < 7 then { return 0 }
    let (a, b, c, d) = _runtime_x86_cpuid(7, 0)
    return (d >> bit) & 1
}

function x86half_hw_osxsave_ok() -> boolean {
    return x86half_hw_feat1_ecx(26) != 0 and x86half_hw_feat1_ecx(27) != 0
}

function x86half_hw_fxsr_ok() -> boolean {
    return x86half_hw_feat1_edx(24) != 0
}

function x86half_hw_cmpxchg16b_ok() -> boolean {
    return x86half_hw_feat1_edx(13) != 0
}

function x86half_hw_clflushopt_ok() -> boolean {
    return x86half_hw_feat7_ebx(23) != 0
}

function x86half_hw_clwb_ok() -> boolean {
    return x86half_hw_feat7_ebx(24) != 0
}

function x86half_hw_rtm_ok() -> boolean {
    return x86half_hw_feat7_ebx(11) != 0
}

function x86half_hw_rdrand_ok() -> boolean {
    return x86half_hw_feat1_ecx(30) != 0
}

function x86half_hw_rdseed_ok() -> boolean {
    return x86half_hw_feat7_ebx(18) != 0
}

function x86half_hw_xcr0_supported() -> integer {
    if x86half_hw_leaf0_max() < 13 then { return 0 }
    let (a, b, c, d) = _runtime_x86_cpuid(13, 0)
    return a & 4294967295
}

function x86half_hw_xsaveopt_ok() -> boolean {
    if x86half_hw_leaf0_max() < 13 then { return false }
    let (a, b, c, d) = _runtime_x86_cpuid(13, 1)
    return (a & 1) != 0
}

function x86half_hw_xsavec_ok() -> boolean {
    if x86half_hw_leaf0_max() < 13 then { return false }
    let (a, b, c, d) = _runtime_x86_cpuid(13, 1)
    return (a & 2) != 0
}

function x86half_hw_xsaves_ok() -> boolean {
    if x86half_hw_leaf0_max() < 13 then { return false }
    let (a, b, c, d) = _runtime_x86_cpuid(13, 1)
    return (a & 8) != 0
}

function x86half_hw_xsave_size() -> integer {
    if x86half_hw_leaf0_max() < 13 then { return 576 }
    let (a, b, c, d) = _runtime_x86_cpuid(13, 0)
    let enabled = b & 4294967295
    let maximum = c & 4294967295
    let mutable n = 576
    if enabled > n then { n = enabled }
    if maximum > n then { n = maximum }
    return n
}

function x86half_hw_amx_ok() -> boolean {
    if x86half_hw_feat7_edx(24) == 0 then { return false }
    if not x86half_hw_osxsave_ok() then { return false }
    let xcr0 = _runtime_x86_xgetbv(0)
    return (xcr0 & 393216) == 393216
}

// Native scratch buffer helpers.  X list storage addresses are not exposed to
// programs, so pointer-taking x86 primitives operate on a native aligned
// buffer whose bytes are copied from/to the X list memory image.  This makes
// the real instruction execute on the same bytes while preserving the public
// list-based memory representation.
function x86half_native_alloc(size: integer, align: integer) -> (integer, integer) {
    let raw = _runtime_mem_alloc(size + align + 8)
    let pad = (align - (raw % align)) % align
    return (raw, raw + pad)
}

function x86half_native_free(raw: integer) {
    _runtime_mem_free(raw)
}

function x86half_native_write(mem: [integer], offset: integer, base: integer, nbytes: integer) {
    let bs = _runtime_bytes_new(nbytes)
    let mutable i = 0
    while i < nbytes {
        let mutable b = 0
        let pos = offset + i
        if pos >= 0 and pos < mem.length() then { b = mem[pos] & 255 }
        _runtime_bytes_append_byte(bs, b)
        i += 1
    }
    _runtime_mem_write(base, bs)
}

function x86half_native_read(mutable mem: [integer], offset: integer, base: integer, nbytes: integer) {
    let data = _runtime_mem_read(base, nbytes)
    while mem.length() < offset + nbytes {
        mem.push(0)
    }
    let mutable i = 0
    while i < nbytes {
        mem[offset + i] = _runtime_bytes_get(data, i) & 255
        i += 1
    }
}

function x86half_hw_tile_cfg_valid(mem: [integer], offset: integer) -> boolean {
    let mutable palette = 0
    if offset >= 0 and offset < mem.length() then { palette = mem[offset] & 255 }
    if palette != 0 and palette != 1 then { return false }
    let mutable i = 0
    while i < 15 {
        let p = offset + 1 + i
        let mutable b = 0
        if p >= 0 and p < mem.length() then { b = mem[p] & 255 }
        if b != 0 then { return false }
        i += 1
    }
    i = 0
    while i < 8 {
        let p = offset + 56 + i
        let mutable b = 0
        if p >= 0 and p < mem.length() then { b = mem[p] & 255 }
        if b != 0 then { return false }
        i += 1
    }
    if palette == 1 then {
        let mutable t = 0
        while t < 8 {
            let p = offset + 16 + 2 * t
            let mutable b0 = 0
            let mutable b1 = 0
            if p >= 0 and p < mem.length() then { b0 = mem[p] & 255 }
            if p + 1 >= 0 and p + 1 < mem.length() then { b1 = mem[p + 1] & 255 }
            let colsb = b0 | (b1 << 8)
            if colsb > 64 or (colsb % 4) != 0 then { return false }
            let rp = offset + 48 + t
            let mutable rv = 0
            if rp >= 0 and rp < mem.length() then { rv = mem[rp] & 255 }
            if rv > 16 then { return false }
            t += 1
        }
    }
    return true
}

function x86half_MM_GET_EXCEPTION_MASK() -> integer {
    return x86half_get_exception_mask()
}
function x86half_MM_GET_EXCEPTION_STATE() -> integer {
    return x86half_get_exception_state()
}
function x86half_MM_GET_FLUSH_ZERO_MODE() -> integer {
    return x86half_get_flush_zero()
}
function x86half_MM_GET_ROUNDING_MODE() -> integer {
    return x86half_get_rounding_mode()
}
function x86half_MM_SET_EXCEPTION_MASK(x: integer) -> unit {
    x86half_set_exception_mask(x)
}
function x86half_MM_SET_EXCEPTION_STATE(x: integer) -> unit {
    x86half_set_exception_state(x)
}
function x86half_MM_SET_FLUSH_ZERO_MODE(x: integer) -> unit {
    x86half_set_flush_zero(x)
}
function x86half_MM_SET_ROUNDING_MODE(x: integer) -> unit {
    x86half_set_rounding_mode(x)
}
function x86half__cpuid(leaf: integer) -> X86CpuidResult {
    return x86half_cpuid_model(leaf, 0)
}
function x86half__cpuid_count(leaf: integer, sub_leaf: integer) -> X86CpuidResult {
    return x86half_cpuid_model(leaf, sub_leaf)
}
function x86half__get_cpuid_max(leaf: integer) -> (integer, integer) {
    let _r = x86half_cpuid_model(leaf, 0)
    return (_r.eax, _r.ebx)
}
function x86half__rdtscp(mutable mem: [integer], offset: integer) -> integer {
    return x86half_rdtscp(mem, offset)
}
function x86half__tile_cmmimfp16ps(mutable mem: [integer], offset: integer, a: X86Tile1024i, b: X86Tile1024i) -> unit {
    x86half_tile_low_dp(mem, offset, a, b, 11)
}
function x86half__tile_cmmrlfp16ps(mutable mem: [integer], offset: integer, a: X86Tile1024i, b: X86Tile1024i) -> unit {
    x86half_tile_low_dp(mem, offset, a, b, 10)
}
function x86half__tile_cvtrowd2ps(src: X86Tile1024i, row: integer) -> [float] {
    return x86half_tile_cvtrowd2ps_data(src.data, row, 16, 64)
}
function x86half__tile_cvtrowps2bf16h(src: X86Tile1024i, row: integer) -> [integer] {
    return x86half_tile_cvtrowps2_data(src.data, row, 16, 64, 0)
}
function x86half__tile_cvtrowps2bf16l(src: X86Tile1024i, row: integer) -> [integer] {
    return x86half_tile_cvtrowps2_data(src.data, row, 16, 64, 1)
}
function x86half__tile_cvtrowps2phh(src: X86Tile1024i, row: integer) -> [integer] {
    return x86half_tile_cvtrowps2_data(src.data, row, 16, 64, 2)
}
function x86half__tile_cvtrowps2phl(src: X86Tile1024i, row: integer) -> [integer] {
    return x86half_tile_cvtrowps2_data(src.data, row, 16, 64, 3)
}
function x86half__tile_dpbf16ps(mutable mem: [integer], offset: integer, a: X86Tile1024i, b: X86Tile1024i) -> unit {
    x86half_tile_low_dp(mem, offset, a, b, 0)
}
function x86half__tile_dpbf8ps(mutable mem: [integer], offset: integer, a: X86Tile1024i, b: X86Tile1024i) -> unit {
    x86half_tile_low_dp(mem, offset, a, b, 6)
}
function x86half__tile_dpbhf8ps(mutable mem: [integer], offset: integer, a: X86Tile1024i, b: X86Tile1024i) -> unit {
    x86half_tile_low_dp(mem, offset, a, b, 8)
}
function x86half__tile_dpbssd(mutable mem: [integer], offset: integer, a: X86Tile1024i, b: X86Tile1024i) -> unit {
    x86half_tile_low_dp(mem, offset, a, b, 2)
}
function x86half__tile_dpbsud(mutable mem: [integer], offset: integer, a: X86Tile1024i, b: X86Tile1024i) -> unit {
    x86half_tile_low_dp(mem, offset, a, b, 3)
}
function x86half__tile_dpbusd(mutable mem: [integer], offset: integer, a: X86Tile1024i, b: X86Tile1024i) -> unit {
    x86half_tile_low_dp(mem, offset, a, b, 4)
}
function x86half__tile_dpbuud(mutable mem: [integer], offset: integer, a: X86Tile1024i, b: X86Tile1024i) -> unit {
    x86half_tile_low_dp(mem, offset, a, b, 5)
}
function x86half__tile_dpfp16ps(mutable mem: [integer], offset: integer, a: X86Tile1024i, b: X86Tile1024i) -> unit {
    x86half_tile_low_dp(mem, offset, a, b, 1)
}
function x86half__tile_dphbf8ps(mutable mem: [integer], offset: integer, a: X86Tile1024i, b: X86Tile1024i) -> unit {
    x86half_tile_low_dp(mem, offset, a, b, 9)
}
function x86half__tile_dphf8ps(mutable mem: [integer], offset: integer, a: X86Tile1024i, b: X86Tile1024i) -> unit {
    x86half_tile_low_dp(mem, offset, a, b, 7)
}
function x86half__tile_loadd(mutable mem: [integer], offset: integer, mem2: [integer], offset2: integer, stride: integer) -> unit {
    x86half_tile_low_loadd(mem, offset, mem2, offset2, stride)
}
function x86half__tile_loaddrs(mutable mem: [integer], offset: integer, mem2: [integer], offset2: integer, stride: integer) -> unit {
    x86half_tile_low_loadd(mem, offset, mem2, offset2, stride)
}
function x86half__tile_movrow(src: X86Tile1024i, row: integer) -> [integer] {
    return x86half_tile_movrow_data(src.data, row, 16, 64)
}
function x86half__tile_stored(mutable mem: [integer], offset: integer, stride: integer, src: X86Tile1024i) -> unit {
    x86half_tile_low_stored(mem, offset, stride, src)
}
function x86half__tile_stream_loadd(mutable mem: [integer], offset: integer, mem2: [integer], offset2: integer, stride: integer) -> unit {
    x86half_tile_low_loadd(mem, offset, mem2, offset2, stride)
}
function x86half__tile_stream_loaddrs(mutable mem: [integer], offset: integer, mem2: [integer], offset2: integer, stride: integer) -> unit {
    x86half_tile_low_loadd(mem, offset, mem2, offset2, stride)
}
function x86half__tile_zero(mutable mem: [integer], offset: integer) -> unit {
    x86half_tile_low_zero(mem, offset)
}
function x86half_w_fxrstor(mem: [integer], offset: integer) -> unit {
    x86half_fxrstor(mem, offset, false)
}
function x86half_fxrstor64(mem: [integer], offset: integer) -> unit {
    x86half_fxrstor(mem, offset, true)
}
function x86half_w_fxsave(mutable mem: [integer], offset: integer) -> unit {
    x86half_fxsave(mem, offset, false)
}
function x86half_fxsave64(mutable mem: [integer], offset: integer) -> unit {
    x86half_fxsave(mem, offset, true)
}
function x86half_mm256_abs_ph(v2: [integer]) -> [integer] {
    return x86half_hvec_un(v2, 16, 3, x86half_rc(4), 0, 0, 0)
}
function x86half_mm256_add_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_bin(a, b, 16, 0, x86half_rc(4))
}
function x86half_mm256_bcstnebf16_ps(mem: [integer], offset: integer) -> [float] {
    return x86half_bcstne_ps(mem, offset, 8, false)
}
function x86half_mm256_bcstnesh_ps(mem: [integer], offset: integer) -> [float] {
    return x86half_bcstne_ps(mem, offset, 8, true)
}
function x86half_mm256_castpd_ph(a: [float]) -> [integer] {
    return x86half_cast_pd_ph(a, 4)
}
function x86half_mm256_castph128_ph256(a: [integer]) -> [integer] {
    return x86half_resize_half(a, 16)
}
function x86half_mm256_castph256_ph128(a: [integer]) -> [integer] {
    return x86half_resize_half(a, 8)
}
function x86half_mm256_castph_pd(a: [integer]) -> [float] {
    return x86half_cast_ph_pd(a, 4)
}
function x86half_mm256_castph_ps(a: [integer]) -> [float] {
    return x86half_cast_ph_ps(a, 8)
}
function x86half_mm256_castph_si256(a: [integer]) -> [integer] {
    return x86half_resize_half(a, 16)
}
function x86half_mm256_castps_ph(a: [float]) -> [integer] {
    return x86half_cast_ps_ph(a, 8)
}
function x86half_mm256_castsi256_ph(a: [integer]) -> [integer] {
    return x86half_unpack16(a, 16)
}
function x86half_mm256_cmp_ph_mask(a: [integer], b: [integer], imm5: integer) -> integer {
    return x86half_hvec_cmp(a, b, 16, imm5)
}
function x86half_mm256_cmul_pch(a: [integer], b: [integer]) -> [integer] {
    return x86half_cmul_vec(a, b, 16, true, false, x86half_rc(4))
}
function x86half_mm256_conj_pch(a: [integer]) -> [integer] {
    return x86half_conj_vec(a, 16)
}
function x86half_mm256_cvtepi16_ph(a: [integer]) -> [integer] {
    return x86half_conv_i2h(a, 16, 16, 16, false, x86half_rc(4))
}
function x86half_mm256_cvtepi32_ph(a: [integer]) -> [integer] {
    return x86half_conv_i2h(a, 8, 8, 32, false, x86half_rc(4))
}
function x86half_mm256_cvtepi64_ph(a: [integer]) -> [integer] {
    return x86half_conv_i2h(a, 4, 8, 64, false, x86half_rc(4))
}
function x86half_mm256_cvtepu16_ph(a: [integer]) -> [integer] {
    return x86half_conv_i2h(a, 16, 16, 16, true, x86half_rc(4))
}
function x86half_mm256_cvtepu32_ph(a: [integer]) -> [integer] {
    return x86half_conv_i2h(a, 8, 8, 32, true, x86half_rc(4))
}
function x86half_mm256_cvtepu64_ph(a: [integer]) -> [integer] {
    return x86half_conv_i2h(a, 4, 8, 64, true, x86half_rc(4))
}
function x86half_mm256_cvtne2ps_pbh(a: [float], b: [float]) -> [integer] {
    return x86half_bf16_cvtne2(a, b, 8)
}
function x86half_mm256_cvtneebf16_ps(mem: [integer], offset: integer) -> [float] {
    return x86half_bf16_evodd_ps(mem, offset, 8, false, false)
}
function x86half_mm256_cvtneeph_ps(mem: [integer], offset: integer) -> [float] {
    return x86half_bf16_evodd_ps(mem, offset, 8, false, true)
}
function x86half_mm256_cvtneobf16_ps(mem: [integer], offset: integer) -> [float] {
    return x86half_bf16_evodd_ps(mem, offset, 8, true, false)
}
function x86half_mm256_cvtneoph_ps(mem: [integer], offset: integer) -> [float] {
    return x86half_bf16_evodd_ps(mem, offset, 8, true, true)
}
function x86half_mm256_cvtneps_avx_pbh(a: [float]) -> [integer] {
    return x86half_resize_half(x86half_bf16_from_fvec(a, 8, 0), 8)
}
function x86half_mm256_cvtneps_pbh(a: [float]) -> [integer] {
    return x86half_resize_half(x86half_bf16_from_fvec(a, 8, 0), 8)
}
function x86half_mm256_cvtpbh_ps(a: [integer]) -> [float] {
    return x86half_bf16_to_fvec(a, 16, 8)
}
function x86half_mm256_cvtpd_ph(a: [float]) -> [integer] {
    return x86half_conv_f2h(a, 4, 8, true, x86half_rc(4))
}
function x86half_mm256_cvtph_epi16(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 16, 16, 16, 16, false, x86half_rc(4))
}
function x86half_mm256_cvtph_epi32(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 8, 8, 32, false, x86half_rc(4))
}
function x86half_mm256_cvtph_epi64(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 4, 4, 64, false, x86half_rc(4))
}
function x86half_mm256_cvtph_epu16(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 16, 16, 16, 16, true, x86half_rc(4))
}
function x86half_mm256_cvtph_epu32(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 8, 8, 32, true, x86half_rc(4))
}
function x86half_mm256_cvtph_epu64(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 4, 4, 64, true, x86half_rc(4))
}
function x86half_mm256_cvtph_pd(a: [integer]) -> [float] {
    return x86half_conv_h2f(a, 8, 4, 4)
}
function x86half_mm256_cvtph_ps(a: [integer]) -> [float] {
    return x86half_conv_h2f(a, 8, 8, 8)
}
function x86half_mm256_cvtps_ph(a: [float], imm_rounding: integer) -> [integer] {
    return x86half_conv_f2h(a, 8, 8, false, x86half_rc(imm_rounding))
}
function x86half_mm256_cvtsh_h(a: [integer]) -> F16 {
    return x86half_mkf16(x86half_hget(a, 0, 8))
}
function x86half_mm256_cvttph_epi16(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 16, 16, 16, 16, false, 3)
}
function x86half_mm256_cvttph_epi32(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 8, 8, 32, false, 3)
}
function x86half_mm256_cvttph_epi64(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 4, 4, 64, false, 3)
}
function x86half_mm256_cvttph_epu16(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 16, 16, 16, 16, true, 3)
}
function x86half_mm256_cvttph_epu32(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 8, 8, 32, true, 3)
}
function x86half_mm256_cvttph_epu64(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 4, 4, 64, true, 3)
}
function x86half_mm256_cvtxph_ps(a: [integer]) -> [float] {
    return x86half_conv_h2f(a, 8, 8, 8)
}
function x86half_mm256_cvtxps_ph(a: [float]) -> [integer] {
    return x86half_conv_f2h(a, 8, 8, false, x86half_rc(4))
}
function x86half_mm256_dbsad_epu8(a: [integer], b: [integer], imm8: integer) -> [integer] {
    return x86half_dbsad_vec(a, b, 32, imm8)
}
function x86half_mm256_div_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_bin(a, b, 16, 3, x86half_rc(4))
}
function x86half_mm256_dpbf16_ps(src: [float], a: [integer], b: [integer]) -> [float] {
    return x86half_bf16_dp(src, a, b, 8, 16)
}
function x86half_mm256_fcmadd_pch(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_cadd_vec(a, b, c, 16, true, true, x86half_rc(4))
}
function x86half_mm256_fcmul_pch(a: [integer], b: [integer]) -> [integer] {
    return x86half_cmul_vec(a, b, 16, true, true, x86half_rc(4))
}
function x86half_mm256_fixupimm_pd(a: [float], b: [float], c: [integer], imm8: integer) -> [float] {
    return x86half_fixup_vec_f64(a, b, c, 4, imm8)
}
function x86half_mm256_fixupimm_ps(a: [float], b: [float], c: [integer], imm8: integer) -> [float] {
    return x86half_fixup_vec_f32(a, b, c, 8, imm8)
}
function x86half_mm256_fmadd_pch(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_cadd_vec(a, b, c, 16, false, true, x86half_rc(4))
}
function x86half_mm256_fmadd_ph(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_hvec_fma(a, b, c, 16, 0, x86half_rc(4))
}
function x86half_mm256_fmaddsub_ph(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_hvec_fma(a, b, c, 16, 4, x86half_rc(4))
}
function x86half_mm256_fmsub_ph(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_hvec_fma(a, b, c, 16, 1, x86half_rc(4))
}
function x86half_mm256_fmsubadd_ph(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_hvec_fma(a, b, c, 16, 5, x86half_rc(4))
}
function x86half_mm256_fmul_pch(a: [integer], b: [integer]) -> [integer] {
    return x86half_cmul_vec(a, b, 16, false, true, x86half_rc(4))
}
function x86half_mm256_fnmadd_ph(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_hvec_fma(a, b, c, 16, 2, x86half_rc(4))
}
function x86half_mm256_fnmsub_ph(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_hvec_fma(a, b, c, 16, 3, x86half_rc(4))
}
function x86half_mm256_fpclass_ph_mask(a: [integer], imm8: integer) -> integer {
    return x86half_hvec_fpclass(a, 16, imm8)
}
function x86half_mm256_getexp_ph(a: [integer]) -> [integer] {
    return x86half_hvec_un(a, 16, 7, x86half_rc(4), 0, 0, 0)
}
function x86half_mm256_getmant_ph(a: [integer], norm: integer, sign: integer) -> [integer] {
    return x86half_hvec_un(a, 16, 8, x86half_rc(4), 0, norm, sign)
}
function x86half_mm256_gf2p8affine_epi64_epi8(x: [integer], a: [integer], b: integer) -> [integer] {
    return x86half_gf2p8_affine(x, a, 32, b, false)
}
function x86half_mm256_gf2p8affineinv_epi64_epi8(x: [integer], a: [integer], b: integer) -> [integer] {
    return x86half_gf2p8_affine(x, a, 32, b, true)
}
function x86half_mm256_load_ph(mem: [integer], offset: integer) -> [integer] {
    return x86half_hvload(mem, offset, 16)
}
function x86half_mm256_loadu_ph(mem: [integer], offset: integer) -> [integer] {
    return x86half_hvload(mem, offset, 16)
}
function x86half_mm256_mask3_fcmadd_pch(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 16, true, true, x86half_rc(4))
    return x86half_cmerge(c, k, _r_ca, 16)
}
function x86half_mm256_mask3_fmadd_pch(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 16, false, true, x86half_rc(4))
    return x86half_cmerge(c, k, _r_ca, 16)
}
function x86half_mm256_mask3_fmadd_ph(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 16, 0, x86half_rc(4))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm256_mask3_fmaddsub_ph(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 16, 4, x86half_rc(4))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm256_mask3_fmsub_ph(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 16, 1, x86half_rc(4))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm256_mask3_fmsubadd_ph(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 16, 5, x86half_rc(4))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm256_mask3_fnmadd_ph(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 16, 2, x86half_rc(4))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm256_mask3_fnmsub_ph(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 16, 3, x86half_rc(4))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm256_mask_add_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 16, 0, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm256_mask_blend_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_blend(a, b, k, 16)
}
function x86half_mm256_mask_cmp_ph_mask(k1: integer, a: [integer], b: [integer], imm5: integer) -> integer {
    return k1 & x86half_hvec_cmp(a, b, 16, imm5)
}
function x86half_mm256_mask_cmul_pch(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 16, true, false, x86half_rc(4))
    return x86half_cmerge(src, k, _r_cm, 16)
}
function x86half_mm256_mask_conj_pch(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cj = x86half_conj_vec(a, 16)
    return x86half_cmerge(src, k, _r_cj, 16)
}
function x86half_mm256_mask_cvt_roundps_ph(src: [integer], k: integer, a: [float], imm8: integer) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 8, 8, false, x86half_rc(imm8))
    return arch.r2_merge_i(src, k, _r_fc)
}
function x86half_mm256_mask_cvtepi16_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 16, 16, 16, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm256_mask_cvtepi32_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 8, 8, 32, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm256_mask_cvtepi64_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 4, 8, 64, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm256_mask_cvtepu16_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 16, 16, 16, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm256_mask_cvtepu32_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 8, 8, 32, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm256_mask_cvtepu64_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 4, 8, 64, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm256_mask_cvtne2ps_pbh(src: [integer], k: integer, a: [float], b: [float]) -> [integer] {
    let _r_b2 = x86half_bf16_cvtne2(a, b, 8)
    return arch.r2_merge_i(src, k, _r_b2)
}
function x86half_mm256_mask_cvtneps_pbh(src: [integer], k: integer, a: [float]) -> [integer] {
    let _r_bn = x86half_resize_half(x86half_bf16_from_fvec(a, 8, 0), 8)
    return arch.r2_merge_i(src, k, _r_bn)
}
function x86half_mm256_mask_cvtpbh_ps(src: [float], k: integer, a: [integer]) -> [float] {
    let _r_bh = x86half_bf16_to_fvec(a, 16, 8)
    return arch.r2_merge_f(src, k, _r_bh)
}
function x86half_mm256_mask_cvtpd_ph(src: [integer], k: integer, a: [float]) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 4, 8, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_fc)
}
function x86half_mm256_mask_cvtph_epi16(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 16, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm256_mask_cvtph_epi32(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 32, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm256_mask_cvtph_epi64(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 4, 4, 64, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm256_mask_cvtph_epu16(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 16, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm256_mask_cvtph_epu32(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 32, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm256_mask_cvtph_epu64(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 4, 4, 64, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm256_mask_cvtph_pd(src: [float], k: integer, a: [integer]) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 8, 4, 4)
    return arch.r2_merge_f(src, k, _r_hf)
}
function x86half_mm256_mask_cvtph_ps(src: [float], k: integer, a: [integer]) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 8, 8, 8)
    return arch.r2_merge_f(src, k, _r_hf)
}
function x86half_mm256_mask_cvtps_ph(src: [integer], k: integer, a: [float], imm8: integer) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 8, 8, false, x86half_rc(imm8))
    return arch.r2_merge_i(src, k, _r_fc)
}
function x86half_mm256_mask_cvttph_epi16(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 16, false, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm256_mask_cvttph_epi32(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 32, false, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm256_mask_cvttph_epi64(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 4, 4, 64, false, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm256_mask_cvttph_epu16(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 16, true, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm256_mask_cvttph_epu32(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 32, true, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm256_mask_cvttph_epu64(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 4, 4, 64, true, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm256_mask_cvtxph_ps(src: [float], k: integer, a: [integer]) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 8, 8, 8)
    return arch.r2_merge_f(src, k, _r_hf)
}
function x86half_mm256_mask_cvtxps_ph(src: [integer], k: integer, a: [float]) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 8, 8, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_fc)
}
function x86half_mm256_mask_dbsad_epu8(src: [integer], k: integer, a: [integer], b: [integer], imm8: integer) -> [integer] {
    let _r_db = x86half_dbsad_vec(a, b, 32, imm8)
    return arch.r2_merge_i(src, k, _r_db)
}
function x86half_mm256_mask_div_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 16, 3, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm256_mask_dpbf16_ps(src: [float], k: integer, a: [integer], b: [integer]) -> [float] {
    let _r_dp = x86half_bf16_dp(src, a, b, 8, 16)
    return arch.r2_merge_f(src, k, _r_dp)
}
function x86half_mm256_mask_fcmadd_pch(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 16, true, true, x86half_rc(4))
    return x86half_cmerge(a, k, _r_ca, 16)
}
function x86half_mm256_mask_fcmul_pch(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 16, true, true, x86half_rc(4))
    return x86half_cmerge(src, k, _r_cm, 16)
}
function x86half_mm256_mask_fixupimm_pd(a: [float], k: integer, b: [float], c: [integer], imm8: integer) -> [float] {
    let _r_fx = x86half_fixup_vec_f64(a, b, c, 4, imm8)
    return arch.r2_merge_f(a, k, _r_fx)
}
function x86half_mm256_mask_fixupimm_ps(a: [float], k: integer, b: [float], c: [integer], imm8: integer) -> [float] {
    let _r_fx = x86half_fixup_vec_f32(a, b, c, 8, imm8)
    return arch.r2_merge_f(a, k, _r_fx)
}
function x86half_mm256_mask_fmadd_pch(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 16, false, true, x86half_rc(4))
    return x86half_cmerge(a, k, _r_ca, 16)
}
function x86half_mm256_mask_fmadd_ph(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 16, 0, x86half_rc(4))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm256_mask_fmaddsub_ph(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 16, 4, x86half_rc(4))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm256_mask_fmsub_ph(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 16, 1, x86half_rc(4))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm256_mask_fmsubadd_ph(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 16, 5, x86half_rc(4))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm256_mask_fmul_pch(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 16, false, true, x86half_rc(4))
    return x86half_cmerge(src, k, _r_cm, 16)
}
function x86half_mm256_mask_fnmadd_ph(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 16, 2, x86half_rc(4))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm256_mask_fnmsub_ph(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 16, 3, x86half_rc(4))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm256_mask_fpclass_ph_mask(k1: integer, a: [integer], imm8: integer) -> integer {
    return k1 & x86half_hvec_fpclass(a, 16, imm8)
}
function x86half_mm256_mask_getexp_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 16, 7, x86half_rc(4), 0, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm256_mask_getmant_ph(src: [integer], k: integer, a: [integer], norm: integer, sign: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 16, 8, x86half_rc(4), 0, norm, sign)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm256_mask_gf2p8affine_epi64_epi8(src: [integer], k: integer, x: [integer], a: [integer], b: integer) -> [integer] {
    let _r_gf = x86half_gf2p8_affine(x, a, 32, b, false)
    return arch.r2_merge_i(src, k, _r_gf)
}
function x86half_mm256_mask_gf2p8affineinv_epi64_epi8(src: [integer], k: integer, x: [integer], a: [integer], b: integer) -> [integer] {
    let _r_gf = x86half_gf2p8_affine(x, a, 32, b, true)
    return arch.r2_merge_i(src, k, _r_gf)
}
function x86half_mm256_mask_max_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 16, 5, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm256_mask_min_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 16, 4, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm256_mask_mul_pch(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 16, false, false, x86half_rc(4))
    return x86half_cmerge(src, k, _r_cm, 16)
}
function x86half_mm256_mask_mul_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 16, 2, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm256_mask_rcp_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 16, 1, x86half_rc(4), 0, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm256_mask_reduce_ph(src: [integer], k: integer, a: [integer], imm8: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 16, 6, x86half_rc(imm8), imm8, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm256_mask_roundscale_ph(src: [integer], k: integer, a: [integer], imm8: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 16, 5, x86half_rc(imm8), imm8, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm256_mask_rsqrt_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 16, 2, x86half_rc(4), 0, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm256_mask_scalef_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hs = x86half_hvec_scalef(a, b, 16, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hs)
}
function x86half_mm256_mask_sqrt_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 16, 0, x86half_rc(4), 0, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm256_mask_sub_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 16, 1, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm256_maskz_add_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 16, 0, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm256_maskz_cmul_pch(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 16, true, false, x86half_rc(4))
    return x86half_czero(k, _r_cm, 16)
}
function x86half_mm256_maskz_conj_pch(k: integer, a: [integer]) -> [integer] {
    let _r_cj = x86half_conj_vec(a, 16)
    return x86half_czero(k, _r_cj, 16)
}
function x86half_mm256_maskz_cvt_roundps_ph(k: integer, a: [float], imm8: integer) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 8, 8, false, x86half_rc(imm8))
    return arch.r2_zerom_i(k, _r_fc)
}
function x86half_mm256_maskz_cvtepi16_ph(k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 16, 16, 16, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm256_maskz_cvtepi32_ph(k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 8, 8, 32, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm256_maskz_cvtepi64_ph(k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 4, 8, 64, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm256_maskz_cvtepu16_ph(k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 16, 16, 16, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm256_maskz_cvtepu32_ph(k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 8, 8, 32, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm256_maskz_cvtepu64_ph(k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 4, 8, 64, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm256_maskz_cvtne2ps_pbh(k: integer, a: [float], b: [float]) -> [integer] {
    let _r_b2 = x86half_bf16_cvtne2(a, b, 8)
    return arch.r2_zerom_i(k, _r_b2)
}
function x86half_mm256_maskz_cvtneps_pbh(k: integer, a: [float]) -> [integer] {
    let _r_bn = x86half_resize_half(x86half_bf16_from_fvec(a, 8, 0), 8)
    return arch.r2_zerom_i(k, _r_bn)
}
function x86half_mm256_maskz_cvtpbh_ps(k: integer, a: [integer]) -> [float] {
    let _r_bh = x86half_bf16_to_fvec(a, 16, 8)
    return arch.r2_zerom_f(k, _r_bh)
}
function x86half_mm256_maskz_cvtpd_ph(k: integer, a: [float]) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 4, 8, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_fc)
}
function x86half_mm256_maskz_cvtph_epi16(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 16, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm256_maskz_cvtph_epi32(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 32, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm256_maskz_cvtph_epi64(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 4, 4, 64, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm256_maskz_cvtph_epu16(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 16, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm256_maskz_cvtph_epu32(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 32, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm256_maskz_cvtph_epu64(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 4, 4, 64, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm256_maskz_cvtph_pd(k: integer, a: [integer]) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 8, 4, 4)
    return arch.r2_zerom_f(k, _r_hf)
}
function x86half_mm256_maskz_cvtph_ps(k: integer, a: [integer]) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 8, 8, 8)
    return arch.r2_zerom_f(k, _r_hf)
}
function x86half_mm256_maskz_cvtps_ph(k: integer, a: [float], imm8: integer) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 8, 8, false, x86half_rc(imm8))
    return arch.r2_zerom_i(k, _r_fc)
}
function x86half_mm256_maskz_cvttph_epi16(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 16, false, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm256_maskz_cvttph_epi32(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 32, false, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm256_maskz_cvttph_epi64(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 4, 4, 64, false, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm256_maskz_cvttph_epu16(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 16, true, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm256_maskz_cvttph_epu32(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 32, true, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm256_maskz_cvttph_epu64(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 4, 4, 64, true, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm256_maskz_cvtxph_ps(k: integer, a: [integer]) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 8, 8, 8)
    return arch.r2_zerom_f(k, _r_hf)
}
function x86half_mm256_maskz_cvtxps_ph(k: integer, a: [float]) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 8, 8, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_fc)
}
function x86half_mm256_maskz_dbsad_epu8(k: integer, a: [integer], b: [integer], imm8: integer) -> [integer] {
    let _r_db = x86half_dbsad_vec(a, b, 32, imm8)
    return arch.r2_zerom_i(k, _r_db)
}
function x86half_mm256_maskz_div_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 16, 3, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm256_maskz_dpbf16_ps(k: integer, src: [float], a: [integer], b: [integer]) -> [float] {
    let _r_dp = x86half_bf16_dp(src, a, b, 8, 16)
    return arch.r2_zerom_f(k, _r_dp)
}
function x86half_mm256_maskz_fcmadd_pch(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 16, true, true, x86half_rc(4))
    return x86half_czero(k, _r_ca, 16)
}
function x86half_mm256_maskz_fcmul_pch(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 16, true, true, x86half_rc(4))
    return x86half_czero(k, _r_cm, 16)
}
function x86half_mm256_maskz_fixupimm_pd(k: integer, a: [float], b: [float], c: [integer], imm8: integer) -> [float] {
    let _r_fx = x86half_fixup_vec_f64(a, b, c, 4, imm8)
    return arch.r2_zerom_f(k, _r_fx)
}
function x86half_mm256_maskz_fixupimm_ps(k: integer, a: [float], b: [float], c: [integer], imm8: integer) -> [float] {
    let _r_fx = x86half_fixup_vec_f32(a, b, c, 8, imm8)
    return arch.r2_zerom_f(k, _r_fx)
}
function x86half_mm256_maskz_fmadd_pch(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 16, false, true, x86half_rc(4))
    return x86half_czero(k, _r_ca, 16)
}
function x86half_mm256_maskz_fmadd_ph(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 16, 0, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm256_maskz_fmaddsub_ph(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 16, 4, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm256_maskz_fmsub_ph(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 16, 1, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm256_maskz_fmsubadd_ph(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 16, 5, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm256_maskz_fmul_pch(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 16, false, true, x86half_rc(4))
    return x86half_czero(k, _r_cm, 16)
}
function x86half_mm256_maskz_fnmadd_ph(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 16, 2, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm256_maskz_fnmsub_ph(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 16, 3, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm256_maskz_getexp_ph(k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 16, 7, x86half_rc(4), 0, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm256_maskz_getmant_ph(k: integer, a: [integer], norm: integer, sign: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 16, 8, x86half_rc(4), 0, norm, sign)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm256_maskz_gf2p8affine_epi64_epi8(k: integer, x: [integer], a: [integer], b: integer) -> [integer] {
    let _r_gf = x86half_gf2p8_affine(x, a, 32, b, false)
    return arch.r2_zerom_i(k, _r_gf)
}
function x86half_mm256_maskz_gf2p8affineinv_epi64_epi8(k: integer, x: [integer], a: [integer], b: integer) -> [integer] {
    let _r_gf = x86half_gf2p8_affine(x, a, 32, b, true)
    return arch.r2_zerom_i(k, _r_gf)
}
function x86half_mm256_maskz_max_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 16, 5, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm256_maskz_min_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 16, 4, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm256_maskz_mul_pch(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 16, false, false, x86half_rc(4))
    return x86half_czero(k, _r_cm, 16)
}
function x86half_mm256_maskz_mul_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 16, 2, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm256_maskz_rcp_ph(k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 16, 1, x86half_rc(4), 0, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm256_maskz_reduce_ph(k: integer, a: [integer], imm8: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 16, 6, x86half_rc(imm8), imm8, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm256_maskz_roundscale_ph(k: integer, a: [integer], imm8: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 16, 5, x86half_rc(imm8), imm8, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm256_maskz_rsqrt_ph(k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 16, 2, x86half_rc(4), 0, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm256_maskz_scalef_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hs = x86half_hvec_scalef(a, b, 16, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hs)
}
function x86half_mm256_maskz_sqrt_ph(k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 16, 0, x86half_rc(4), 0, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm256_maskz_sub_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 16, 1, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm256_max_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_bin(a, b, 16, 5, x86half_rc(4))
}
function x86half_mm256_min_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_bin(a, b, 16, 4, x86half_rc(4))
}
function x86half_mm256_mul_pch(a: [integer], b: [integer]) -> [integer] {
    return x86half_cmul_vec(a, b, 16, false, false, x86half_rc(4))
}
function x86half_mm256_mul_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_bin(a, b, 16, 2, x86half_rc(4))
}
function x86half_mm256_permutex2var_ph(a: [integer], idx: [integer], b: [integer]) -> [integer] {
    return x86half_permutex2var(a, idx, b, 16)
}
function x86half_mm256_permutexvar_ph(idx: [integer], a: [integer]) -> [integer] {
    return x86half_permutexvar(idx, a, 16)
}
function x86half_mm256_rcp_ph(a: [integer]) -> [integer] {
    return x86half_hvec_un(a, 16, 1, x86half_rc(4), 0, 0, 0)
}
function x86half_mm256_reduce_add_ph(a: [integer]) -> F16 {
    return x86half_mkf16(x86half_hreduce(a, 16, 0))
}
function x86half_mm256_reduce_max_ph(a: [integer]) -> F16 {
    return x86half_mkf16(x86half_hreduce(a, 16, 5))
}
function x86half_mm256_reduce_min_ph(a: [integer]) -> F16 {
    return x86half_mkf16(x86half_hreduce(a, 16, 4))
}
function x86half_mm256_reduce_mul_ph(a: [integer]) -> F16 {
    return x86half_mkf16(x86half_hreduce(a, 16, 2))
}
function x86half_mm256_reduce_ph(a: [integer], imm8: integer) -> [integer] {
    return x86half_hvec_un(a, 16, 6, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm256_roundscale_ph(a: [integer], imm8: integer) -> [integer] {
    return x86half_hvec_un(a, 16, 5, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm256_rsqrt_ph(a: [integer]) -> [integer] {
    return x86half_hvec_un(a, 16, 2, x86half_rc(4), 0, 0, 0)
}
function x86half_mm256_scalef_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_scalef(a, b, 16, x86half_rc(4))
}
function x86half_mm256_set1_ph(a: F16) -> [integer] {
    return x86half_hsplat(x86half_f16_bits(a), 16)
}
function x86half_mm256_set_ph(e15: F16, e14: F16, e13: F16, e12: F16, e11: F16, e10: F16, e9: F16, e8: F16, e7: F16, e6: F16, e5: F16, e4: F16, e3: F16, e2: F16, e1: F16, e0: F16) -> [integer] {
    return [x86half_f16_bits(e0), x86half_f16_bits(e1), x86half_f16_bits(e2), x86half_f16_bits(e3), x86half_f16_bits(e4), x86half_f16_bits(e5), x86half_f16_bits(e6), x86half_f16_bits(e7), x86half_f16_bits(e8), x86half_f16_bits(e9), x86half_f16_bits(e10), x86half_f16_bits(e11), x86half_f16_bits(e12), x86half_f16_bits(e13), x86half_f16_bits(e14), x86half_f16_bits(e15)]
}
function x86half_mm256_setr_ph(e0: F16, e1: F16, e2: F16, e3: F16, e4: F16, e5: F16, e6: F16, e7: F16, e8: F16, e9: F16, e10: F16, e11: F16, e12: F16, e13: F16, e14: F16, e15: F16) -> [integer] {
    return [x86half_f16_bits(e0), x86half_f16_bits(e1), x86half_f16_bits(e2), x86half_f16_bits(e3), x86half_f16_bits(e4), x86half_f16_bits(e5), x86half_f16_bits(e6), x86half_f16_bits(e7), x86half_f16_bits(e8), x86half_f16_bits(e9), x86half_f16_bits(e10), x86half_f16_bits(e11), x86half_f16_bits(e12), x86half_f16_bits(e13), x86half_f16_bits(e14), x86half_f16_bits(e15)]
}
function x86half_mm256_setzero_ph() -> [integer] {
    return x86half_hsplat(0, 16)
}
function x86half_mm256_sqrt_ph(a: [integer]) -> [integer] {
    return x86half_hvec_un(a, 16, 0, x86half_rc(4), 0, 0, 0)
}
function x86half_mm256_store_ph(mutable mem: [integer], offset: integer, a: [integer]) -> unit {
    x86half_hvstore(mem, offset, a, 16)
}
function x86half_mm256_storeu_ph(mutable mem: [integer], offset: integer, a: [integer]) -> unit {
    x86half_hvstore(mem, offset, a, 16)
}
function x86half_mm256_sub_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_bin(a, b, 16, 1, x86half_rc(4))
}
function x86half_mm256_undefined_ph() -> [integer] {
    return x86half_hsplat(0, 16)
}
function x86half_mm256_zextph128_ph256(a: [integer]) -> [integer] {
    return x86half_resize_half(a, 16)
}
function x86half_mm512_abs_ph(v2: [integer]) -> [integer] {
    return x86half_hvec_un(v2, 32, 3, x86half_rc(4), 0, 0, 0)
}
function x86half_mm512_add_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_bin(a, b, 32, 0, x86half_rc(4))
}
function x86half_mm512_add_round_ph(a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_hvec_bin(a, b, 32, 0, x86half_rc(rounding))
}
function x86half_mm512_castpd_ph(a: [float]) -> [integer] {
    return x86half_cast_pd_ph(a, 8)
}
function x86half_mm512_castph128_ph512(a: [integer]) -> [integer] {
    return x86half_resize_half(a, 32)
}
function x86half_mm512_castph256_ph512(a: [integer]) -> [integer] {
    return x86half_resize_half(a, 32)
}
function x86half_mm512_castph512_ph128(a: [integer]) -> [integer] {
    return x86half_resize_half(a, 8)
}
function x86half_mm512_castph512_ph256(a: [integer]) -> [integer] {
    return x86half_resize_half(a, 16)
}
function x86half_mm512_castph_pd(a: [integer]) -> [float] {
    return x86half_cast_ph_pd(a, 8)
}
function x86half_mm512_castph_ps(a: [integer]) -> [float] {
    return x86half_cast_ph_ps(a, 16)
}
function x86half_mm512_castph_si512(a: [integer]) -> [integer] {
    return x86half_resize_half(a, 32)
}
function x86half_mm512_castps_ph(a: [float]) -> [integer] {
    return x86half_cast_ps_ph(a, 16)
}
function x86half_mm512_castsi512_ph(a: [integer]) -> [integer] {
    return x86half_unpack16(a, 32)
}
function x86half_mm512_cmp_ph_mask(a: [integer], b: [integer], imm5: integer) -> integer {
    return x86half_hvec_cmp(a, b, 32, imm5)
}
function x86half_mm512_cmp_round_ph_mask(a: [integer], b: [integer], imm5: integer, sae: integer) -> integer {
    return x86half_hvec_cmp(a, b, 32, imm5)
}
function x86half_mm512_cmul_pch(a: [integer], b: [integer]) -> [integer] {
    return x86half_cmul_vec(a, b, 32, true, false, x86half_rc(4))
}
function x86half_mm512_cmul_round_pch(a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_cmul_vec(a, b, 32, true, false, x86half_rc(rounding))
}
function x86half_mm512_conj_pch(a: [integer]) -> [integer] {
    return x86half_conj_vec(a, 32)
}
function x86half_mm512_cvt_roundepi16_ph(a: [integer], rounding: integer) -> [integer] {
    return x86half_conv_i2h(a, 32, 32, 16, false, x86half_rc(rounding))
}
function x86half_mm512_cvt_roundepi32_ph(a: [integer], rounding: integer) -> [integer] {
    return x86half_conv_i2h(a, 16, 16, 32, false, x86half_rc(rounding))
}
function x86half_mm512_cvt_roundepi64_ph(a: [integer], rounding: integer) -> [integer] {
    return x86half_conv_i2h(a, 8, 8, 64, false, x86half_rc(rounding))
}
function x86half_mm512_cvt_roundepu16_ph(a: [integer], rounding: integer) -> [integer] {
    return x86half_conv_i2h(a, 32, 32, 16, true, x86half_rc(rounding))
}
function x86half_mm512_cvt_roundepu32_ph(a: [integer], rounding: integer) -> [integer] {
    return x86half_conv_i2h(a, 16, 16, 32, true, x86half_rc(rounding))
}
function x86half_mm512_cvt_roundepu64_ph(a: [integer], rounding: integer) -> [integer] {
    return x86half_conv_i2h(a, 8, 8, 64, true, x86half_rc(rounding))
}
function x86half_mm512_cvt_roundpd_ph(a: [float], rounding: integer) -> [integer] {
    return x86half_conv_f2h(a, 8, 8, true, x86half_rc(rounding))
}
function x86half_mm512_cvt_roundph_epi16(a: [integer], rounding: integer) -> [integer] {
    return x86half_conv_h2i(a, 32, 32, 32, 16, false, x86half_rc(rounding))
}
function x86half_mm512_cvt_roundph_epi32(a: [integer], rounding: integer) -> [integer] {
    return x86half_conv_h2i(a, 16, 16, 16, 32, false, x86half_rc(rounding))
}
function x86half_mm512_cvt_roundph_epi64(a: [integer], rounding: integer) -> [integer] {
    return x86half_conv_h2i(a, 8, 8, 8, 64, false, x86half_rc(rounding))
}
function x86half_mm512_cvt_roundph_epu16(a: [integer], sae: integer) -> [integer] {
    return x86half_conv_h2i(a, 32, 32, 32, 16, true, x86half_rc(4))
}
function x86half_mm512_cvt_roundph_epu32(a: [integer], rounding: integer) -> [integer] {
    return x86half_conv_h2i(a, 16, 16, 16, 32, true, x86half_rc(rounding))
}
function x86half_mm512_cvt_roundph_epu64(a: [integer], rounding: integer) -> [integer] {
    return x86half_conv_h2i(a, 8, 8, 8, 64, true, x86half_rc(rounding))
}
function x86half_mm512_cvt_roundph_pd(a: [integer], sae: integer) -> [float] {
    return x86half_conv_h2f(a, 8, 8, 8)
}
function x86half_mm512_cvt_roundph_ps(a: [integer], sae: integer) -> [float] {
    return x86half_conv_h2f(a, 16, 16, 16)
}
function x86half_mm512_cvt_roundps_ph(a: [float], rounding: integer) -> [integer] {
    return x86half_conv_f2h(a, 16, 16, false, x86half_rc(rounding))
}
function x86half_mm512_cvtepi16_ph(a: [integer]) -> [integer] {
    return x86half_conv_i2h(a, 32, 32, 16, false, x86half_rc(4))
}
function x86half_mm512_cvtepi32_ph(a: [integer]) -> [integer] {
    return x86half_conv_i2h(a, 16, 16, 32, false, x86half_rc(4))
}
function x86half_mm512_cvtepi64_ph(a: [integer]) -> [integer] {
    return x86half_conv_i2h(a, 8, 8, 64, false, x86half_rc(4))
}
function x86half_mm512_cvtepu16_ph(a: [integer]) -> [integer] {
    return x86half_conv_i2h(a, 32, 32, 16, true, x86half_rc(4))
}
function x86half_mm512_cvtepu32_ph(a: [integer]) -> [integer] {
    return x86half_conv_i2h(a, 16, 16, 32, true, x86half_rc(4))
}
function x86half_mm512_cvtepu64_ph(a: [integer]) -> [integer] {
    return x86half_conv_i2h(a, 8, 8, 64, true, x86half_rc(4))
}
function x86half_mm512_cvtne2ps_pbh(a: [float], b: [float]) -> [integer] {
    return x86half_bf16_cvtne2(a, b, 16)
}
function x86half_mm512_cvtneps_pbh(a: [float]) -> [integer] {
    return x86half_resize_half(x86half_bf16_from_fvec(a, 16, 0), 16)
}
function x86half_mm512_cvtpbh_ps(a: [integer]) -> [float] {
    return x86half_bf16_to_fvec(a, 32, 16)
}
function x86half_mm512_cvtpd_ph(a: [float]) -> [integer] {
    return x86half_conv_f2h(a, 8, 8, true, x86half_rc(4))
}
function x86half_mm512_cvtph_epi16(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 32, 32, 32, 16, false, x86half_rc(4))
}
function x86half_mm512_cvtph_epi32(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 16, 16, 16, 32, false, x86half_rc(4))
}
function x86half_mm512_cvtph_epi64(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 8, 8, 64, false, x86half_rc(4))
}
function x86half_mm512_cvtph_epu16(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 32, 32, 32, 16, true, x86half_rc(4))
}
function x86half_mm512_cvtph_epu32(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 16, 16, 16, 32, true, x86half_rc(4))
}
function x86half_mm512_cvtph_epu64(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 8, 8, 64, true, x86half_rc(4))
}
function x86half_mm512_cvtph_pd(a: [integer]) -> [float] {
    return x86half_conv_h2f(a, 8, 8, 8)
}
function x86half_mm512_cvtph_ps(a: [integer]) -> [float] {
    return x86half_conv_h2f(a, 16, 16, 16)
}
function x86half_mm512_cvtps_ph(a: [float], rounding: integer) -> [integer] {
    return x86half_conv_f2h(a, 16, 16, false, x86half_rc(rounding))
}
function x86half_mm512_cvtsh_h(a: [integer]) -> F16 {
    return x86half_mkf16(x86half_hget(a, 0, 8))
}
function x86half_mm512_cvtt_roundph_epi16(a: [integer], sae: integer) -> [integer] {
    return x86half_conv_h2i(a, 32, 32, 32, 16, false, 3)
}
function x86half_mm512_cvtt_roundph_epi32(a: [integer], sae: integer) -> [integer] {
    return x86half_conv_h2i(a, 16, 16, 16, 32, false, 3)
}
function x86half_mm512_cvtt_roundph_epi64(a: [integer], sae: integer) -> [integer] {
    return x86half_conv_h2i(a, 8, 8, 8, 64, false, 3)
}
function x86half_mm512_cvtt_roundph_epu16(a: [integer], sae: integer) -> [integer] {
    return x86half_conv_h2i(a, 32, 32, 32, 16, true, 3)
}
function x86half_mm512_cvtt_roundph_epu32(a: [integer], sae: integer) -> [integer] {
    return x86half_conv_h2i(a, 16, 16, 16, 32, true, 3)
}
function x86half_mm512_cvtt_roundph_epu64(a: [integer], sae: integer) -> [integer] {
    return x86half_conv_h2i(a, 8, 8, 8, 64, true, 3)
}
function x86half_mm512_cvttph_epi16(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 32, 32, 32, 16, false, 3)
}
function x86half_mm512_cvttph_epi32(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 16, 16, 16, 32, false, 3)
}
function x86half_mm512_cvttph_epi64(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 8, 8, 64, false, 3)
}
function x86half_mm512_cvttph_epu16(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 32, 32, 32, 16, true, 3)
}
function x86half_mm512_cvttph_epu32(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 16, 16, 16, 32, true, 3)
}
function x86half_mm512_cvttph_epu64(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 8, 8, 64, true, 3)
}
function x86half_mm512_cvtx_roundph_ps(a: [integer], sae: integer) -> [float] {
    return x86half_conv_h2f(a, 16, 16, 16)
}
function x86half_mm512_cvtx_roundps_ph(a: [float], rounding: integer) -> [integer] {
    return x86half_conv_f2h(a, 16, 16, false, x86half_rc(rounding))
}
function x86half_mm512_cvtxph_ps(a: [integer]) -> [float] {
    return x86half_conv_h2f(a, 16, 16, 16)
}
function x86half_mm512_cvtxps_ph(a: [float]) -> [integer] {
    return x86half_conv_f2h(a, 16, 16, false, x86half_rc(4))
}
function x86half_mm512_dbsad_epu8(a: [integer], b: [integer], imm8: integer) -> [integer] {
    return x86half_dbsad_vec(a, b, 64, imm8)
}
function x86half_mm512_div_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_bin(a, b, 32, 3, x86half_rc(4))
}
function x86half_mm512_div_round_ph(a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_hvec_bin(a, b, 32, 3, x86half_rc(rounding))
}
function x86half_mm512_dpbf16_ps(src: [float], a: [integer], b: [integer]) -> [float] {
    return x86half_bf16_dp(src, a, b, 16, 32)
}
function x86half_mm512_fcmadd_pch(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_cadd_vec(a, b, c, 32, true, true, x86half_rc(4))
}
function x86half_mm512_fcmadd_round_pch(a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_cadd_vec(a, b, c, 32, true, true, x86half_rc(rounding))
}
function x86half_mm512_fcmul_pch(a: [integer], b: [integer]) -> [integer] {
    return x86half_cmul_vec(a, b, 32, true, true, x86half_rc(4))
}
function x86half_mm512_fcmul_round_pch(a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_cmul_vec(a, b, 32, true, true, x86half_rc(rounding))
}
function x86half_mm512_fixupimm_pd(a: [float], b: [float], c: [integer], imm8: integer) -> [float] {
    return x86half_fixup_vec_f64(a, b, c, 8, imm8)
}
function x86half_mm512_fixupimm_ps(a: [float], b: [float], c: [integer], imm8: integer) -> [float] {
    return x86half_fixup_vec_f32(a, b, c, 16, imm8)
}
function x86half_mm512_fixupimm_round_pd(a: [float], b: [float], c: [integer], imm8: integer, sae: integer) -> [float] {
    return x86half_fixup_vec_f64(a, b, c, 8, imm8)
}
function x86half_mm512_fixupimm_round_ps(a: [float], b: [float], c: [integer], imm8: integer, sae: integer) -> [float] {
    return x86half_fixup_vec_f32(a, b, c, 16, imm8)
}
function x86half_mm512_fmadd_pch(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_cadd_vec(a, b, c, 32, false, true, x86half_rc(4))
}
function x86half_mm512_fmadd_ph(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_hvec_fma(a, b, c, 32, 0, x86half_rc(4))
}
function x86half_mm512_fmadd_round_pch(a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_cadd_vec(a, b, c, 32, false, true, x86half_rc(rounding))
}
function x86half_mm512_fmadd_round_ph(a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_hvec_fma(a, b, c, 32, 0, x86half_rc(rounding))
}
function x86half_mm512_fmaddsub_ph(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_hvec_fma(a, b, c, 32, 4, x86half_rc(4))
}
function x86half_mm512_fmaddsub_round_ph(a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_hvec_fma(a, b, c, 32, 4, x86half_rc(rounding))
}
function x86half_mm512_fmsub_ph(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_hvec_fma(a, b, c, 32, 1, x86half_rc(4))
}
function x86half_mm512_fmsub_round_ph(a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_hvec_fma(a, b, c, 32, 1, x86half_rc(rounding))
}
function x86half_mm512_fmsubadd_ph(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_hvec_fma(a, b, c, 32, 5, x86half_rc(4))
}
function x86half_mm512_fmsubadd_round_ph(a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_hvec_fma(a, b, c, 32, 5, x86half_rc(rounding))
}
function x86half_mm512_fmul_pch(a: [integer], b: [integer]) -> [integer] {
    return x86half_cmul_vec(a, b, 32, false, true, x86half_rc(4))
}
function x86half_mm512_fmul_round_pch(a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_cmul_vec(a, b, 32, false, true, x86half_rc(rounding))
}
function x86half_mm512_fnmadd_ph(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_hvec_fma(a, b, c, 32, 2, x86half_rc(4))
}
function x86half_mm512_fnmadd_round_ph(a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_hvec_fma(a, b, c, 32, 2, x86half_rc(rounding))
}
function x86half_mm512_fnmsub_ph(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_hvec_fma(a, b, c, 32, 3, x86half_rc(4))
}
function x86half_mm512_fnmsub_round_ph(a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_hvec_fma(a, b, c, 32, 3, x86half_rc(rounding))
}
function x86half_mm512_fpclass_ph_mask(a: [integer], imm8: integer) -> integer {
    return x86half_hvec_fpclass(a, 32, imm8)
}
function x86half_mm512_getexp_ph(a: [integer]) -> [integer] {
    return x86half_hvec_un(a, 32, 7, x86half_rc(4), 0, 0, 0)
}
function x86half_mm512_getexp_round_ph(a: [integer], sae: integer) -> [integer] {
    return x86half_hvec_un(a, 32, 7, x86half_rc(4), 0, 0, 0)
}
function x86half_mm512_getmant_ph(a: [integer], norm: integer, sign: integer) -> [integer] {
    return x86half_hvec_un(a, 32, 8, x86half_rc(4), 0, norm, sign)
}
function x86half_mm512_getmant_round_ph(a: [integer], norm: integer, sign: integer, sae: integer) -> [integer] {
    return x86half_hvec_un(a, 32, 8, x86half_rc(4), 0, norm, sign)
}
function x86half_mm512_gf2p8affine_epi64_epi8(x: [integer], a: [integer], b: integer) -> [integer] {
    return x86half_gf2p8_affine(x, a, 64, b, false)
}
function x86half_mm512_gf2p8affineinv_epi64_epi8(x: [integer], a: [integer], b: integer) -> [integer] {
    return x86half_gf2p8_affine(x, a, 64, b, true)
}
function x86half_mm512_load_ph(mem: [integer], offset: integer) -> [integer] {
    return x86half_hvload(mem, offset, 32)
}
function x86half_mm512_loadu_ph(mem: [integer], offset: integer) -> [integer] {
    return x86half_hvload(mem, offset, 32)
}
function x86half_mm512_mask3_fcmadd_pch(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 32, true, true, x86half_rc(4))
    return x86half_cmerge(c, k, _r_ca, 32)
}
function x86half_mm512_mask3_fcmadd_round_pch(a: [integer], b: [integer], c: [integer], k: integer, rounding: integer) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 32, true, true, x86half_rc(rounding))
    return x86half_cmerge(c, k, _r_ca, 32)
}
function x86half_mm512_mask3_fmadd_pch(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 32, false, true, x86half_rc(4))
    return x86half_cmerge(c, k, _r_ca, 32)
}
function x86half_mm512_mask3_fmadd_ph(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 0, x86half_rc(4))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm512_mask3_fmadd_round_pch(a: [integer], b: [integer], c: [integer], k: integer, rounding: integer) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 32, false, true, x86half_rc(rounding))
    return x86half_cmerge(c, k, _r_ca, 32)
}
function x86half_mm512_mask3_fmadd_round_ph(a: [integer], b: [integer], c: [integer], k: integer, rounding: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 0, x86half_rc(rounding))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm512_mask3_fmaddsub_ph(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 4, x86half_rc(4))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm512_mask3_fmaddsub_round_ph(a: [integer], b: [integer], c: [integer], k: integer, rounding: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 4, x86half_rc(rounding))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm512_mask3_fmsub_ph(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 1, x86half_rc(4))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm512_mask3_fmsub_round_ph(a: [integer], b: [integer], c: [integer], k: integer, rounding: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 1, x86half_rc(rounding))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm512_mask3_fmsubadd_ph(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 5, x86half_rc(4))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm512_mask3_fmsubadd_round_ph(a: [integer], b: [integer], c: [integer], k: integer, rounding: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 5, x86half_rc(rounding))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm512_mask3_fnmadd_ph(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 2, x86half_rc(4))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm512_mask3_fnmadd_round_ph(a: [integer], b: [integer], c: [integer], k: integer, rounding: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 2, x86half_rc(rounding))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm512_mask3_fnmsub_ph(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 3, x86half_rc(4))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm512_mask3_fnmsub_round_ph(a: [integer], b: [integer], c: [integer], k: integer, rounding: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 3, x86half_rc(rounding))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm512_mask_add_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 0, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm512_mask_add_round_ph(src: [integer], k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 0, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm512_mask_blend_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_blend(a, b, k, 32)
}
function x86half_mm512_mask_cmp_ph_mask(k1: integer, a: [integer], b: [integer], imm5: integer) -> integer {
    return k1 & x86half_hvec_cmp(a, b, 32, imm5)
}
function x86half_mm512_mask_cmp_round_ph_mask(k1: integer, a: [integer], b: [integer], imm5: integer, sae: integer) -> integer {
    return k1 & x86half_hvec_cmp(a, b, 32, imm5)
}
function x86half_mm512_mask_cmul_pch(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 32, true, false, x86half_rc(4))
    return x86half_cmerge(src, k, _r_cm, 32)
}
function x86half_mm512_mask_cmul_round_pch(src: [integer], k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 32, true, false, x86half_rc(rounding))
    return x86half_cmerge(src, k, _r_cm, 32)
}
function x86half_mm512_mask_conj_pch(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cj = x86half_conj_vec(a, 32)
    return x86half_cmerge(src, k, _r_cj, 32)
}
function x86half_mm512_mask_cvt_roundepi16_ph(src: [integer], k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 32, 32, 16, false, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm512_mask_cvt_roundepi32_ph(src: [integer], k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 16, 16, 32, false, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm512_mask_cvt_roundepi64_ph(src: [integer], k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 8, 8, 64, false, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm512_mask_cvt_roundepu16_ph(src: [integer], k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 32, 32, 16, true, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm512_mask_cvt_roundepu32_ph(src: [integer], k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 16, 16, 32, true, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm512_mask_cvt_roundepu64_ph(src: [integer], k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 8, 8, 64, true, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm512_mask_cvt_roundpd_ph(src: [integer], k: integer, a: [float], rounding: integer) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 8, 8, true, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_fc)
}
function x86half_mm512_mask_cvt_roundph_epi16(src: [integer], k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 32, 32, 32, 16, false, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvt_roundph_epi32(src: [integer], k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 32, false, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvt_roundph_epi64(src: [integer], k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 64, false, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvt_roundph_epu16(src: [integer], k: integer, a: [integer], sae: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 32, 32, 32, 16, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvt_roundph_epu32(src: [integer], k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 32, true, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvt_roundph_epu64(src: [integer], k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 64, true, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvt_roundph_pd(src: [float], k: integer, a: [integer], sae: integer) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 8, 8, 8)
    return arch.r2_merge_f(src, k, _r_hf)
}
function x86half_mm512_mask_cvt_roundph_ps(src: [float], k: integer, a: [integer], sae: integer) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 16, 16, 16)
    return arch.r2_merge_f(src, k, _r_hf)
}
function x86half_mm512_mask_cvt_roundps_ph(src: [integer], k: integer, a: [float], rounding: integer) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 16, 16, false, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_fc)
}
function x86half_mm512_mask_cvtepi16_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 32, 32, 16, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm512_mask_cvtepi32_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 16, 16, 32, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm512_mask_cvtepi64_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 8, 8, 64, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm512_mask_cvtepu16_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 32, 32, 16, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm512_mask_cvtepu32_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 16, 16, 32, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm512_mask_cvtepu64_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 8, 8, 64, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm512_mask_cvtne2ps_pbh(src: [integer], k: integer, a: [float], b: [float]) -> [integer] {
    let _r_b2 = x86half_bf16_cvtne2(a, b, 16)
    return arch.r2_merge_i(src, k, _r_b2)
}
function x86half_mm512_mask_cvtneps_pbh(src: [integer], k: integer, a: [float]) -> [integer] {
    let _r_bn = x86half_resize_half(x86half_bf16_from_fvec(a, 16, 0), 16)
    return arch.r2_merge_i(src, k, _r_bn)
}
function x86half_mm512_mask_cvtpbh_ps(src: [float], k: integer, a: [integer]) -> [float] {
    let _r_bh = x86half_bf16_to_fvec(a, 32, 16)
    return arch.r2_merge_f(src, k, _r_bh)
}
function x86half_mm512_mask_cvtpd_ph(src: [integer], k: integer, a: [float]) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 8, 8, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_fc)
}
function x86half_mm512_mask_cvtph_epi16(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 32, 32, 32, 16, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvtph_epi32(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 32, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvtph_epi64(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 64, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvtph_epu16(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 32, 32, 32, 16, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvtph_epu32(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 32, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvtph_epu64(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 64, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvtph_pd(src: [float], k: integer, a: [integer]) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 8, 8, 8)
    return arch.r2_merge_f(src, k, _r_hf)
}
function x86half_mm512_mask_cvtph_ps(src: [float], k: integer, a: [integer]) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 16, 16, 16)
    return arch.r2_merge_f(src, k, _r_hf)
}
function x86half_mm512_mask_cvtps_ph(src: [integer], k: integer, a: [float], rounding: integer) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 16, 16, false, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_fc)
}
function x86half_mm512_mask_cvtt_roundph_epi16(src: [integer], k: integer, a: [integer], sae: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 32, 32, 32, 16, false, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvtt_roundph_epi32(src: [integer], k: integer, a: [integer], sae: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 32, false, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvtt_roundph_epi64(src: [integer], k: integer, a: [integer], sae: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 64, false, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvtt_roundph_epu16(src: [integer], k: integer, a: [integer], sae: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 32, 32, 32, 16, true, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvtt_roundph_epu32(src: [integer], k: integer, a: [integer], sae: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 32, true, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvtt_roundph_epu64(src: [integer], k: integer, a: [integer], sae: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 64, true, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvttph_epi16(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 32, 32, 32, 16, false, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvttph_epi32(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 32, false, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvttph_epi64(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 64, false, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvttph_epu16(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 32, 32, 32, 16, true, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvttph_epu32(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 32, true, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvttph_epu64(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 64, true, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm512_mask_cvtx_roundph_ps(src: [float], k: integer, a: [integer], sae: integer) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 16, 16, 16)
    return arch.r2_merge_f(src, k, _r_hf)
}
function x86half_mm512_mask_cvtx_roundps_ph(src: [integer], k: integer, a: [float], rounding: integer) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 16, 16, false, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_fc)
}
function x86half_mm512_mask_cvtxph_ps(src: [float], k: integer, a: [integer]) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 16, 16, 16)
    return arch.r2_merge_f(src, k, _r_hf)
}
function x86half_mm512_mask_cvtxps_ph(src: [integer], k: integer, a: [float]) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 16, 16, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_fc)
}
function x86half_mm512_mask_dbsad_epu8(src: [integer], k: integer, a: [integer], b: [integer], imm8: integer) -> [integer] {
    let _r_db = x86half_dbsad_vec(a, b, 64, imm8)
    return arch.r2_merge_i(src, k, _r_db)
}
function x86half_mm512_mask_div_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 3, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm512_mask_div_round_ph(src: [integer], k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 3, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm512_mask_dpbf16_ps(src: [float], k: integer, a: [integer], b: [integer]) -> [float] {
    let _r_dp = x86half_bf16_dp(src, a, b, 16, 32)
    return arch.r2_merge_f(src, k, _r_dp)
}
function x86half_mm512_mask_fcmadd_pch(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 32, true, true, x86half_rc(4))
    return x86half_cmerge(a, k, _r_ca, 32)
}
function x86half_mm512_mask_fcmadd_round_pch(a: [integer], k: integer, b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 32, true, true, x86half_rc(rounding))
    return x86half_cmerge(a, k, _r_ca, 32)
}
function x86half_mm512_mask_fcmul_pch(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 32, true, true, x86half_rc(4))
    return x86half_cmerge(src, k, _r_cm, 32)
}
function x86half_mm512_mask_fcmul_round_pch(src: [integer], k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 32, true, true, x86half_rc(rounding))
    return x86half_cmerge(src, k, _r_cm, 32)
}
function x86half_mm512_mask_fixupimm_pd(a: [float], k: integer, b: [float], c: [integer], imm8: integer) -> [float] {
    let _r_fx = x86half_fixup_vec_f64(a, b, c, 8, imm8)
    return arch.r2_merge_f(a, k, _r_fx)
}
function x86half_mm512_mask_fixupimm_ps(a: [float], k: integer, b: [float], c: [integer], imm8: integer) -> [float] {
    let _r_fx = x86half_fixup_vec_f32(a, b, c, 16, imm8)
    return arch.r2_merge_f(a, k, _r_fx)
}
function x86half_mm512_mask_fixupimm_round_pd(a: [float], k: integer, b: [float], c: [integer], imm8: integer, sae: integer) -> [float] {
    let _r_fx = x86half_fixup_vec_f64(a, b, c, 8, imm8)
    return arch.r2_merge_f(a, k, _r_fx)
}
function x86half_mm512_mask_fixupimm_round_ps(a: [float], k: integer, b: [float], c: [integer], imm8: integer, sae: integer) -> [float] {
    let _r_fx = x86half_fixup_vec_f32(a, b, c, 16, imm8)
    return arch.r2_merge_f(a, k, _r_fx)
}
function x86half_mm512_mask_fmadd_pch(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 32, false, true, x86half_rc(4))
    return x86half_cmerge(a, k, _r_ca, 32)
}
function x86half_mm512_mask_fmadd_ph(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 0, x86half_rc(4))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm512_mask_fmadd_round_pch(a: [integer], k: integer, b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 32, false, true, x86half_rc(rounding))
    return x86half_cmerge(a, k, _r_ca, 32)
}
function x86half_mm512_mask_fmadd_round_ph(a: [integer], k: integer, b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 0, x86half_rc(rounding))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm512_mask_fmaddsub_ph(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 4, x86half_rc(4))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm512_mask_fmaddsub_round_ph(a: [integer], k: integer, b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 4, x86half_rc(rounding))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm512_mask_fmsub_ph(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 1, x86half_rc(4))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm512_mask_fmsub_round_ph(a: [integer], k: integer, b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 1, x86half_rc(rounding))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm512_mask_fmsubadd_ph(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 5, x86half_rc(4))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm512_mask_fmsubadd_round_ph(a: [integer], k: integer, b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 5, x86half_rc(rounding))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm512_mask_fmul_pch(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 32, false, true, x86half_rc(4))
    return x86half_cmerge(src, k, _r_cm, 32)
}
function x86half_mm512_mask_fmul_round_pch(src: [integer], k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 32, false, true, x86half_rc(rounding))
    return x86half_cmerge(src, k, _r_cm, 32)
}
function x86half_mm512_mask_fnmadd_ph(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 2, x86half_rc(4))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm512_mask_fnmadd_round_ph(a: [integer], k: integer, b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 2, x86half_rc(rounding))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm512_mask_fnmsub_ph(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 3, x86half_rc(4))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm512_mask_fnmsub_round_ph(a: [integer], k: integer, b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 3, x86half_rc(rounding))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm512_mask_fpclass_ph_mask(k1: integer, a: [integer], imm8: integer) -> integer {
    return k1 & x86half_hvec_fpclass(a, 32, imm8)
}
function x86half_mm512_mask_getexp_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 7, x86half_rc(4), 0, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm512_mask_getexp_round_ph(src: [integer], k: integer, a: [integer], sae: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 7, x86half_rc(4), 0, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm512_mask_getmant_ph(src: [integer], k: integer, a: [integer], norm: integer, sign: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 8, x86half_rc(4), 0, norm, sign)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm512_mask_getmant_round_ph(src: [integer], k: integer, a: [integer], norm: integer, sign: integer, sae: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 8, x86half_rc(4), 0, norm, sign)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm512_mask_gf2p8affine_epi64_epi8(src: [integer], k: integer, x: [integer], a: [integer], b: integer) -> [integer] {
    let _r_gf = x86half_gf2p8_affine(x, a, 64, b, false)
    return arch.r2_merge_i(src, k, _r_gf)
}
function x86half_mm512_mask_gf2p8affineinv_epi64_epi8(src: [integer], k: integer, x: [integer], a: [integer], b: integer) -> [integer] {
    let _r_gf = x86half_gf2p8_affine(x, a, 64, b, true)
    return arch.r2_merge_i(src, k, _r_gf)
}
function x86half_mm512_mask_max_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 5, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm512_mask_max_round_ph(src: [integer], k: integer, a: [integer], b: [integer], sae: integer) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 5, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm512_mask_min_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 4, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm512_mask_min_round_ph(src: [integer], k: integer, a: [integer], b: [integer], sae: integer) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 4, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm512_mask_mul_pch(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 32, false, false, x86half_rc(4))
    return x86half_cmerge(src, k, _r_cm, 32)
}
function x86half_mm512_mask_mul_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 2, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm512_mask_mul_round_pch(src: [integer], k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 32, false, false, x86half_rc(rounding))
    return x86half_cmerge(src, k, _r_cm, 32)
}
function x86half_mm512_mask_mul_round_ph(src: [integer], k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 2, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm512_mask_rcp_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 1, x86half_rc(4), 0, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm512_mask_reduce_ph(src: [integer], k: integer, a: [integer], imm8: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 6, x86half_rc(imm8), imm8, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm512_mask_reduce_round_ph(src: [integer], k: integer, a: [integer], imm8: integer, sae: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 6, x86half_rc(imm8), imm8, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm512_mask_roundscale_ph(src: [integer], k: integer, a: [integer], imm8: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 5, x86half_rc(imm8), imm8, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm512_mask_roundscale_round_ph(src: [integer], k: integer, a: [integer], imm8: integer, sae: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 5, x86half_rc(imm8), imm8, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm512_mask_rsqrt_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 2, x86half_rc(4), 0, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm512_mask_scalef_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hs = x86half_hvec_scalef(a, b, 32, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hs)
}
function x86half_mm512_mask_scalef_round_ph(src: [integer], k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_hs = x86half_hvec_scalef(a, b, 32, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_hs)
}
function x86half_mm512_mask_sqrt_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 0, x86half_rc(4), 0, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm512_mask_sqrt_round_ph(src: [integer], k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 0, x86half_rc(rounding), 0, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm512_mask_sub_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 1, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm512_mask_sub_round_ph(src: [integer], k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 1, x86half_rc(rounding))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm512_maskz_add_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 0, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm512_maskz_add_round_ph(k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 0, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm512_maskz_cmul_pch(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 32, true, false, x86half_rc(4))
    return x86half_czero(k, _r_cm, 32)
}
function x86half_mm512_maskz_cmul_round_pch(k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 32, true, false, x86half_rc(rounding))
    return x86half_czero(k, _r_cm, 32)
}
function x86half_mm512_maskz_conj_pch(k: integer, a: [integer]) -> [integer] {
    let _r_cj = x86half_conj_vec(a, 32)
    return x86half_czero(k, _r_cj, 32)
}
function x86half_mm512_maskz_cvt_roundepi16_ph(k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 32, 32, 16, false, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm512_maskz_cvt_roundepi32_ph(k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 16, 16, 32, false, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm512_maskz_cvt_roundepi64_ph(k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 8, 8, 64, false, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm512_maskz_cvt_roundepu16_ph(k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 32, 32, 16, true, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm512_maskz_cvt_roundepu32_ph(k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 16, 16, 32, true, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm512_maskz_cvt_roundepu64_ph(k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 8, 8, 64, true, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm512_maskz_cvt_roundpd_ph(k: integer, a: [float], rounding: integer) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 8, 8, true, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_fc)
}
function x86half_mm512_maskz_cvt_roundph_epi16(k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 32, 32, 32, 16, false, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvt_roundph_epi32(k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 32, false, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvt_roundph_epi64(k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 64, false, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvt_roundph_epu16(k: integer, a: [integer], sae: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 32, 32, 32, 16, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvt_roundph_epu32(k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 32, true, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvt_roundph_epu64(k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 64, true, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvt_roundph_pd(k: integer, a: [integer], sae: integer) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 8, 8, 8)
    return arch.r2_zerom_f(k, _r_hf)
}
function x86half_mm512_maskz_cvt_roundph_ps(k: integer, a: [integer], sae: integer) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 16, 16, 16)
    return arch.r2_zerom_f(k, _r_hf)
}
function x86half_mm512_maskz_cvt_roundps_ph(k: integer, a: [float], rounding: integer) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 16, 16, false, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_fc)
}
function x86half_mm512_maskz_cvtepi16_ph(k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 32, 32, 16, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm512_maskz_cvtepi32_ph(k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 16, 16, 32, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm512_maskz_cvtepi64_ph(k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 8, 8, 64, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm512_maskz_cvtepu16_ph(k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 32, 32, 16, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm512_maskz_cvtepu32_ph(k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 16, 16, 32, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm512_maskz_cvtepu64_ph(k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 8, 8, 64, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm512_maskz_cvtne2ps_pbh(k: integer, a: [float], b: [float]) -> [integer] {
    let _r_b2 = x86half_bf16_cvtne2(a, b, 16)
    return arch.r2_zerom_i(k, _r_b2)
}
function x86half_mm512_maskz_cvtneps_pbh(k: integer, a: [float]) -> [integer] {
    let _r_bn = x86half_resize_half(x86half_bf16_from_fvec(a, 16, 0), 16)
    return arch.r2_zerom_i(k, _r_bn)
}
function x86half_mm512_maskz_cvtpbh_ps(k: integer, a: [integer]) -> [float] {
    let _r_bh = x86half_bf16_to_fvec(a, 32, 16)
    return arch.r2_zerom_f(k, _r_bh)
}
function x86half_mm512_maskz_cvtpd_ph(k: integer, a: [float]) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 8, 8, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_fc)
}
function x86half_mm512_maskz_cvtph_epi16(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 32, 32, 32, 16, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvtph_epi32(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 32, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvtph_epi64(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 64, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvtph_epu16(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 32, 32, 32, 16, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvtph_epu32(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 32, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvtph_epu64(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 64, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvtph_pd(k: integer, a: [integer]) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 8, 8, 8)
    return arch.r2_zerom_f(k, _r_hf)
}
function x86half_mm512_maskz_cvtph_ps(k: integer, a: [integer]) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 16, 16, 16)
    return arch.r2_zerom_f(k, _r_hf)
}
function x86half_mm512_maskz_cvtps_ph(k: integer, a: [float], rounding: integer) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 16, 16, false, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_fc)
}
function x86half_mm512_maskz_cvtt_roundph_epi16(k: integer, a: [integer], sae: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 32, 32, 32, 16, false, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvtt_roundph_epi32(k: integer, a: [integer], sae: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 32, false, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvtt_roundph_epi64(k: integer, a: [integer], sae: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 64, false, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvtt_roundph_epu16(k: integer, a: [integer], sae: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 32, 32, 32, 16, true, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvtt_roundph_epu32(k: integer, a: [integer], sae: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 32, true, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvtt_roundph_epu64(k: integer, a: [integer], sae: integer) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 64, true, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvttph_epi16(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 32, 32, 32, 16, false, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvttph_epi32(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 32, false, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvttph_epi64(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 64, false, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvttph_epu16(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 32, 32, 32, 16, true, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvttph_epu32(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 16, 16, 16, 32, true, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvttph_epu64(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 64, true, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm512_maskz_cvtx_roundph_ps(k: integer, a: [integer], sae: integer) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 16, 16, 16)
    return arch.r2_zerom_f(k, _r_hf)
}
function x86half_mm512_maskz_cvtx_roundps_ph(k: integer, a: [float], rounding: integer) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 16, 16, false, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_fc)
}
function x86half_mm512_maskz_cvtxph_ps(k: integer, a: [integer]) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 16, 16, 16)
    return arch.r2_zerom_f(k, _r_hf)
}
function x86half_mm512_maskz_cvtxps_ph(k: integer, a: [float]) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 16, 16, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_fc)
}
function x86half_mm512_maskz_dbsad_epu8(k: integer, a: [integer], b: [integer], imm8: integer) -> [integer] {
    let _r_db = x86half_dbsad_vec(a, b, 64, imm8)
    return arch.r2_zerom_i(k, _r_db)
}
function x86half_mm512_maskz_div_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 3, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm512_maskz_div_round_ph(k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 3, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm512_maskz_dpbf16_ps(k: integer, src: [float], a: [integer], b: [integer]) -> [float] {
    let _r_dp = x86half_bf16_dp(src, a, b, 16, 32)
    return arch.r2_zerom_f(k, _r_dp)
}
function x86half_mm512_maskz_fcmadd_pch(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 32, true, true, x86half_rc(4))
    return x86half_czero(k, _r_ca, 32)
}
function x86half_mm512_maskz_fcmadd_round_pch(k: integer, a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 32, true, true, x86half_rc(rounding))
    return x86half_czero(k, _r_ca, 32)
}
function x86half_mm512_maskz_fcmul_pch(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 32, true, true, x86half_rc(4))
    return x86half_czero(k, _r_cm, 32)
}
function x86half_mm512_maskz_fcmul_round_pch(k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 32, true, true, x86half_rc(rounding))
    return x86half_czero(k, _r_cm, 32)
}
function x86half_mm512_maskz_fixupimm_pd(k: integer, a: [float], b: [float], c: [integer], imm8: integer) -> [float] {
    let _r_fx = x86half_fixup_vec_f64(a, b, c, 8, imm8)
    return arch.r2_zerom_f(k, _r_fx)
}
function x86half_mm512_maskz_fixupimm_ps(k: integer, a: [float], b: [float], c: [integer], imm8: integer) -> [float] {
    let _r_fx = x86half_fixup_vec_f32(a, b, c, 16, imm8)
    return arch.r2_zerom_f(k, _r_fx)
}
function x86half_mm512_maskz_fixupimm_round_pd(k: integer, a: [float], b: [float], c: [integer], imm8: integer, sae: integer) -> [float] {
    let _r_fx = x86half_fixup_vec_f64(a, b, c, 8, imm8)
    return arch.r2_zerom_f(k, _r_fx)
}
function x86half_mm512_maskz_fixupimm_round_ps(k: integer, a: [float], b: [float], c: [integer], imm8: integer, sae: integer) -> [float] {
    let _r_fx = x86half_fixup_vec_f32(a, b, c, 16, imm8)
    return arch.r2_zerom_f(k, _r_fx)
}
function x86half_mm512_maskz_fmadd_pch(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 32, false, true, x86half_rc(4))
    return x86half_czero(k, _r_ca, 32)
}
function x86half_mm512_maskz_fmadd_ph(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 0, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm512_maskz_fmadd_round_pch(k: integer, a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 32, false, true, x86half_rc(rounding))
    return x86half_czero(k, _r_ca, 32)
}
function x86half_mm512_maskz_fmadd_round_ph(k: integer, a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 0, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm512_maskz_fmaddsub_ph(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 4, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm512_maskz_fmaddsub_round_ph(k: integer, a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 4, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm512_maskz_fmsub_ph(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 1, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm512_maskz_fmsub_round_ph(k: integer, a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 1, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm512_maskz_fmsubadd_ph(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 5, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm512_maskz_fmsubadd_round_ph(k: integer, a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 5, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm512_maskz_fmul_pch(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 32, false, true, x86half_rc(4))
    return x86half_czero(k, _r_cm, 32)
}
function x86half_mm512_maskz_fmul_round_pch(k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 32, false, true, x86half_rc(rounding))
    return x86half_czero(k, _r_cm, 32)
}
function x86half_mm512_maskz_fnmadd_ph(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 2, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm512_maskz_fnmadd_round_ph(k: integer, a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 2, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm512_maskz_fnmsub_ph(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 3, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm512_maskz_fnmsub_round_ph(k: integer, a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 32, 3, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm512_maskz_getexp_ph(k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 7, x86half_rc(4), 0, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm512_maskz_getexp_round_ph(k: integer, a: [integer], sae: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 7, x86half_rc(4), 0, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm512_maskz_getmant_ph(k: integer, a: [integer], norm: integer, sign: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 8, x86half_rc(4), 0, norm, sign)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm512_maskz_getmant_round_ph(k: integer, a: [integer], norm: integer, sign: integer, sae: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 8, x86half_rc(4), 0, norm, sign)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm512_maskz_gf2p8affine_epi64_epi8(k: integer, x: [integer], a: [integer], b: integer) -> [integer] {
    let _r_gf = x86half_gf2p8_affine(x, a, 64, b, false)
    return arch.r2_zerom_i(k, _r_gf)
}
function x86half_mm512_maskz_gf2p8affineinv_epi64_epi8(k: integer, x: [integer], a: [integer], b: integer) -> [integer] {
    let _r_gf = x86half_gf2p8_affine(x, a, 64, b, true)
    return arch.r2_zerom_i(k, _r_gf)
}
function x86half_mm512_maskz_max_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 5, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm512_maskz_max_round_ph(k: integer, a: [integer], b: [integer], sae: integer) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 5, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm512_maskz_min_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 4, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm512_maskz_min_round_ph(k: integer, a: [integer], b: [integer], sae: integer) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 4, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm512_maskz_mul_pch(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 32, false, false, x86half_rc(4))
    return x86half_czero(k, _r_cm, 32)
}
function x86half_mm512_maskz_mul_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 2, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm512_maskz_mul_round_pch(k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 32, false, false, x86half_rc(rounding))
    return x86half_czero(k, _r_cm, 32)
}
function x86half_mm512_maskz_mul_round_ph(k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 2, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm512_maskz_rcp_ph(k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 1, x86half_rc(4), 0, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm512_maskz_reduce_ph(k: integer, a: [integer], imm8: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 6, x86half_rc(imm8), imm8, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm512_maskz_reduce_round_ph(k: integer, a: [integer], imm8: integer, sae: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 6, x86half_rc(imm8), imm8, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm512_maskz_roundscale_ph(k: integer, a: [integer], imm8: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 5, x86half_rc(imm8), imm8, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm512_maskz_roundscale_round_ph(k: integer, a: [integer], imm8: integer, sae: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 5, x86half_rc(imm8), imm8, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm512_maskz_rsqrt_ph(k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 2, x86half_rc(4), 0, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm512_maskz_scalef_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hs = x86half_hvec_scalef(a, b, 32, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hs)
}
function x86half_mm512_maskz_scalef_round_ph(k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_hs = x86half_hvec_scalef(a, b, 32, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_hs)
}
function x86half_mm512_maskz_sqrt_ph(k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 0, x86half_rc(4), 0, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm512_maskz_sqrt_round_ph(k: integer, a: [integer], rounding: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 32, 0, x86half_rc(rounding), 0, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm512_maskz_sub_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 1, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm512_maskz_sub_round_ph(k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 32, 1, x86half_rc(rounding))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm512_max_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_bin(a, b, 32, 5, x86half_rc(4))
}
function x86half_mm512_max_round_ph(a: [integer], b: [integer], sae: integer) -> [integer] {
    return x86half_hvec_bin(a, b, 32, 5, x86half_rc(4))
}
function x86half_mm512_min_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_bin(a, b, 32, 4, x86half_rc(4))
}
function x86half_mm512_min_round_ph(a: [integer], b: [integer], sae: integer) -> [integer] {
    return x86half_hvec_bin(a, b, 32, 4, x86half_rc(4))
}
function x86half_mm512_mul_pch(a: [integer], b: [integer]) -> [integer] {
    return x86half_cmul_vec(a, b, 32, false, false, x86half_rc(4))
}
function x86half_mm512_mul_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_bin(a, b, 32, 2, x86half_rc(4))
}
function x86half_mm512_mul_round_pch(a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_cmul_vec(a, b, 32, false, false, x86half_rc(rounding))
}
function x86half_mm512_mul_round_ph(a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_hvec_bin(a, b, 32, 2, x86half_rc(rounding))
}
function x86half_mm512_permutex2var_ph(a: [integer], idx: [integer], b: [integer]) -> [integer] {
    return x86half_permutex2var(a, idx, b, 32)
}
function x86half_mm512_permutexvar_ph(idx: [integer], a: [integer]) -> [integer] {
    return x86half_permutexvar(idx, a, 32)
}
function x86half_mm512_rcp_ph(a: [integer]) -> [integer] {
    return x86half_hvec_un(a, 32, 1, x86half_rc(4), 0, 0, 0)
}
function x86half_mm512_reduce_add_ph(a: [integer]) -> F16 {
    return x86half_mkf16(x86half_hreduce(a, 32, 0))
}
function x86half_mm512_reduce_max_ph(a: [integer]) -> F16 {
    return x86half_mkf16(x86half_hreduce(a, 32, 5))
}
function x86half_mm512_reduce_min_ph(a: [integer]) -> F16 {
    return x86half_mkf16(x86half_hreduce(a, 32, 4))
}
function x86half_mm512_reduce_mul_ph(a: [integer]) -> F16 {
    return x86half_mkf16(x86half_hreduce(a, 32, 2))
}
function x86half_mm512_reduce_ph(a: [integer], imm8: integer) -> [integer] {
    return x86half_hvec_un(a, 32, 6, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm512_reduce_round_ph(a: [integer], imm8: integer, sae: integer) -> [integer] {
    return x86half_hvec_un(a, 32, 6, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm512_roundscale_ph(a: [integer], imm8: integer) -> [integer] {
    return x86half_hvec_un(a, 32, 5, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm512_roundscale_round_ph(a: [integer], imm8: integer, sae: integer) -> [integer] {
    return x86half_hvec_un(a, 32, 5, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm512_rsqrt_ph(a: [integer]) -> [integer] {
    return x86half_hvec_un(a, 32, 2, x86half_rc(4), 0, 0, 0)
}
function x86half_mm512_scalef_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_scalef(a, b, 32, x86half_rc(4))
}
function x86half_mm512_scalef_round_ph(a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_hvec_scalef(a, b, 32, x86half_rc(rounding))
}
function x86half_mm512_set1_ph(a: F16) -> [integer] {
    return x86half_hsplat(x86half_f16_bits(a), 32)
}
function x86half_mm512_set_ph(e31: F16, e30: F16, e29: F16, e28: F16, e27: F16, e26: F16, e25: F16, e24: F16, e23: F16, e22: F16, e21: F16, e20: F16, e19: F16, e18: F16, e17: F16, e16: F16, e15: F16, e14: F16, e13: F16, e12: F16, e11: F16, e10: F16, e9: F16, e8: F16, e7: F16, e6: F16, e5: F16, e4: F16, e3: F16, e2: F16, e1: F16, e0: F16) -> [integer] {
    return [x86half_f16_bits(e0), x86half_f16_bits(e1), x86half_f16_bits(e2), x86half_f16_bits(e3), x86half_f16_bits(e4), x86half_f16_bits(e5), x86half_f16_bits(e6), x86half_f16_bits(e7), x86half_f16_bits(e8), x86half_f16_bits(e9), x86half_f16_bits(e10), x86half_f16_bits(e11), x86half_f16_bits(e12), x86half_f16_bits(e13), x86half_f16_bits(e14), x86half_f16_bits(e15), x86half_f16_bits(e16), x86half_f16_bits(e17), x86half_f16_bits(e18), x86half_f16_bits(e19), x86half_f16_bits(e20), x86half_f16_bits(e21), x86half_f16_bits(e22), x86half_f16_bits(e23), x86half_f16_bits(e24), x86half_f16_bits(e25), x86half_f16_bits(e26), x86half_f16_bits(e27), x86half_f16_bits(e28), x86half_f16_bits(e29), x86half_f16_bits(e30), x86half_f16_bits(e31)]
}
function x86half_mm512_setr_ph(e0: F16, e1: F16, e2: F16, e3: F16, e4: F16, e5: F16, e6: F16, e7: F16, e8: F16, e9: F16, e10: F16, e11: F16, e12: F16, e13: F16, e14: F16, e15: F16, e16: F16, e17: F16, e18: F16, e19: F16, e20: F16, e21: F16, e22: F16, e23: F16, e24: F16, e25: F16, e26: F16, e27: F16, e28: F16, e29: F16, e30: F16, e31: F16) -> [integer] {
    return [x86half_f16_bits(e0), x86half_f16_bits(e1), x86half_f16_bits(e2), x86half_f16_bits(e3), x86half_f16_bits(e4), x86half_f16_bits(e5), x86half_f16_bits(e6), x86half_f16_bits(e7), x86half_f16_bits(e8), x86half_f16_bits(e9), x86half_f16_bits(e10), x86half_f16_bits(e11), x86half_f16_bits(e12), x86half_f16_bits(e13), x86half_f16_bits(e14), x86half_f16_bits(e15), x86half_f16_bits(e16), x86half_f16_bits(e17), x86half_f16_bits(e18), x86half_f16_bits(e19), x86half_f16_bits(e20), x86half_f16_bits(e21), x86half_f16_bits(e22), x86half_f16_bits(e23), x86half_f16_bits(e24), x86half_f16_bits(e25), x86half_f16_bits(e26), x86half_f16_bits(e27), x86half_f16_bits(e28), x86half_f16_bits(e29), x86half_f16_bits(e30), x86half_f16_bits(e31)]
}
function x86half_mm512_setzero_ph() -> [integer] {
    return x86half_hsplat(0, 32)
}
function x86half_mm512_sqrt_ph(a: [integer]) -> [integer] {
    return x86half_hvec_un(a, 32, 0, x86half_rc(4), 0, 0, 0)
}
function x86half_mm512_sqrt_round_ph(a: [integer], rounding: integer) -> [integer] {
    return x86half_hvec_un(a, 32, 0, x86half_rc(rounding), 0, 0, 0)
}
function x86half_mm512_store_ph(mutable mem: [integer], offset: integer, a: [integer]) -> unit {
    x86half_hvstore(mem, offset, a, 32)
}
function x86half_mm512_storeu_ph(mutable mem: [integer], offset: integer, a: [integer]) -> unit {
    x86half_hvstore(mem, offset, a, 32)
}
function x86half_mm512_sub_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_bin(a, b, 32, 1, x86half_rc(4))
}
function x86half_mm512_sub_round_ph(a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_hvec_bin(a, b, 32, 1, x86half_rc(rounding))
}
function x86half_mm512_undefined_ph() -> [integer] {
    return x86half_hsplat(0, 32)
}
function x86half_mm512_zextph128_ph512(a: [integer]) -> [integer] {
    return x86half_resize_half(a, 32)
}
function x86half_mm512_zextph256_ph512(a: [integer]) -> [integer] {
    return x86half_resize_half(a, 32)
}
function x86half_mm_abs_ph(v2: [integer]) -> [integer] {
    return x86half_hvec_un(v2, 8, 3, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_add_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_bin(a, b, 8, 0, x86half_rc(4))
}
function x86half_mm_add_round_sh(a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_merge_bin(a, 1, a, b, 0, x86half_rc(rounding))
}
function x86half_mm_add_sh(a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_merge_bin(a, 1, a, b, 0, x86half_rc(4))
}
function x86half_mm_aesdec128kl_u8(mutable mem: [integer], offset: integer, input: [integer], mem2: [integer], offset2: integer) -> integer {
    return x86half_aeskl_single(mem, offset, input, mem2, offset2, false, true)
}
function x86half_mm_aesdec256kl_u8(mutable mem: [integer], offset: integer, input: [integer], mem2: [integer], offset2: integer) -> integer {
    return x86half_aeskl_single(mem, offset, input, mem2, offset2, true, true)
}
function x86half_mm_aesdecwide128kl_u8(mutable mem: [integer], offset: integer, mem2: [integer], offset2: integer, mem3: [integer], offset3: integer) -> integer {
    return x86half_aeskl_wide(mem, offset, mem2, offset2, mem3, offset3, false, true)
}
function x86half_mm_aesdecwide256kl_u8(mutable mem: [integer], offset: integer, mem2: [integer], offset2: integer, mem3: [integer], offset3: integer) -> integer {
    return x86half_aeskl_wide(mem, offset, mem2, offset2, mem3, offset3, true, true)
}
function x86half_mm_aesenc128kl_u8(mutable mem: [integer], offset: integer, input: [integer], mem2: [integer], offset2: integer) -> integer {
    return x86half_aeskl_single(mem, offset, input, mem2, offset2, false, false)
}
function x86half_mm_aesenc256kl_u8(mutable mem: [integer], offset: integer, input: [integer], mem2: [integer], offset2: integer) -> integer {
    return x86half_aeskl_single(mem, offset, input, mem2, offset2, true, false)
}
function x86half_mm_aesencwide128kl_u8(mutable mem: [integer], offset: integer, mem2: [integer], offset2: integer, mem3: [integer], offset3: integer) -> integer {
    return x86half_aeskl_wide(mem, offset, mem2, offset2, mem3, offset3, false, false)
}
function x86half_mm_aesencwide256kl_u8(mutable mem: [integer], offset: integer, mem2: [integer], offset2: integer, mem3: [integer], offset3: integer) -> integer {
    return x86half_aeskl_wide(mem, offset, mem2, offset2, mem3, offset3, true, false)
}
function x86half_mm_aeskeygenassist_si128(a: [integer], imm8: integer) -> [integer] {
    return x86half_aeskeygenassist(a, imm8)
}
function x86half_mm_bcstnebf16_ps(mem: [integer], offset: integer) -> [float] {
    return x86half_bcstne_ps(mem, offset, 4, false)
}
function x86half_mm_bcstnesh_ps(mem: [integer], offset: integer) -> [float] {
    return x86half_bcstne_ps(mem, offset, 4, true)
}
function x86half_mm_castpd_ph(a: [float]) -> [integer] {
    return x86half_cast_pd_ph(a, 2)
}
function x86half_mm_castph_pd(a: [integer]) -> [float] {
    return x86half_cast_ph_pd(a, 2)
}
function x86half_mm_castph_ps(a: [integer]) -> [float] {
    return x86half_cast_ph_ps(a, 4)
}
function x86half_mm_castph_si128(a: [integer]) -> [integer] {
    return x86half_resize_half(a, 8)
}
function x86half_mm_castps_ph(a: [float]) -> [integer] {
    return x86half_cast_ps_ph(a, 4)
}
function x86half_mm_castsi128_ph(a: [integer]) -> [integer] {
    return x86half_unpack16(a, 8)
}
function x86half_mm_clflush(mem: [integer], offset: integer) -> unit {
    x86half_cache_flush(mem, offset, 0)
}
function x86half_mm_clflushopt(mem: [integer], offset: integer) -> unit {
    x86half_cache_flush(mem, offset, 1)
}
function x86half_mm_cmp_ph_mask(a: [integer], b: [integer], imm5: integer) -> integer {
    return x86half_hvec_cmp(a, b, 8, imm5)
}
function x86half_mm_cmp_round_sh_mask(a: [integer], b: [integer], imm5: integer, sae: integer) -> integer {
    return x86half_hvec_cmp(a, b, 1, imm5)
}
function x86half_mm_cmp_sh_mask(a: [integer], b: [integer], imm5: integer) -> integer {
    return x86half_hvec_cmp(a, b, 1, imm5)
}
function x86half_mm_cmpestra(a: [integer], la: integer, b: [integer], lb: integer, imm8: integer) -> integer {
    let _m = x86half_str_mask(a, b, imm8, la, lb, true)
    let _z = x86half_str_null_flag(b, imm8, lb, true)
    if _m == 0 and _z == 0 then { return 1 }
    return 0
}
function x86half_mm_cmpestrc(a: [integer], la: integer, b: [integer], lb: integer, imm8: integer) -> integer {
    let _m = x86half_str_mask(a, b, imm8, la, lb, true)
    if _m != 0 then { return 1 }
    return 0
}
function x86half_mm_cmpestri(a: [integer], la: integer, b: [integer], lb: integer, imm8: integer) -> integer {
    return x86half_str_index(a, b, imm8, la, lb, true)
}
function x86half_mm_cmpestrm(a: [integer], la: integer, b: [integer], lb: integer, imm8: integer) -> [integer] {
    return x86half_str_maskvec(a, b, imm8, la, lb, true)
}
function x86half_mm_cmpestro(a: [integer], la: integer, b: [integer], lb: integer, imm8: integer) -> integer {
    let _m = x86half_str_mask(a, b, imm8, la, lb, true)
    return _m & 1
}
function x86half_mm_cmpestrs(a: [integer], la: integer, b: [integer], lb: integer, imm8: integer) -> integer {
    return x86half_str_null_flag(a, imm8, la, true)
}
function x86half_mm_cmpestrz(a: [integer], la: integer, b: [integer], lb: integer, imm8: integer) -> integer {
    return x86half_str_null_flag(b, imm8, lb, true)
}
function x86half_mm_cmpistra(a: [integer], b: [integer], imm8: integer) -> integer {
    let _m = x86half_str_mask(a, b, imm8, 0, 0, false)
    let _z = x86half_str_null_flag(b, imm8, 0, false)
    if _m == 0 and _z == 0 then { return 1 }
    return 0
}
function x86half_mm_cmpistrc(a: [integer], b: [integer], imm8: integer) -> integer {
    let _m = x86half_str_mask(a, b, imm8, 0, 0, false)
    if _m != 0 then { return 1 }
    return 0
}
function x86half_mm_cmpistri(a: [integer], b: [integer], imm8: integer) -> integer {
    return x86half_str_index(a, b, imm8, 0, 0, false)
}
function x86half_mm_cmpistrm(a: [integer], b: [integer], imm8: integer) -> [integer] {
    return x86half_str_maskvec(a, b, imm8, 0, 0, false)
}
function x86half_mm_cmpistro(a: [integer], b: [integer], imm8: integer) -> integer {
    let _m = x86half_str_mask(a, b, imm8, 0, 0, false)
    return _m & 1
}
function x86half_mm_cmpistrs(a: [integer], b: [integer], imm8: integer) -> integer {
    return x86half_str_null_flag(a, imm8, 0, false)
}
function x86half_mm_cmpistrz(a: [integer], b: [integer], imm8: integer) -> integer {
    return x86half_str_null_flag(b, imm8, 0, false)
}
function x86half_mm_cmul_pch(a: [integer], b: [integer]) -> [integer] {
    return x86half_cmul_vec(a, b, 8, true, false, x86half_rc(4))
}
function x86half_mm_cmul_round_sch(a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_cpair_mul(a, b, true, false, x86half_rc(rounding))
}
function x86half_mm_cmul_sch(a: [integer], b: [integer]) -> [integer] {
    return x86half_cpair_mul(a, b, true, false, x86half_rc(4))
}
function x86half_mm_comi_round_sh(a: [integer], b: [integer], imm5: integer, sae: integer) -> integer {
    return x86half_hvec_cmp(a, b, 1, imm5) & 1
}
function x86half_mm_comi_sh(a: [integer], b: [integer], imm5: integer) -> integer {
    return x86half_hvec_cmp(a, b, 1, imm5) & 1
}
function x86half_mm_comieq_sh(a: [integer], b: [integer]) -> integer {
    return x86half_hvec_cmp(a, b, 1, 16) & 1
}
function x86half_mm_comige_sh(a: [integer], b: [integer]) -> integer {
    return x86half_hvec_cmp(a, b, 1, 13) & 1
}
function x86half_mm_comigt_sh(a: [integer], b: [integer]) -> integer {
    return x86half_hvec_cmp(a, b, 1, 14) & 1
}
function x86half_mm_comile_sh(a: [integer], b: [integer]) -> integer {
    return x86half_hvec_cmp(a, b, 1, 2) & 1
}
function x86half_mm_comilt_sh(a: [integer], b: [integer]) -> integer {
    return x86half_hvec_cmp(a, b, 1, 1) & 1
}
function x86half_mm_comineq_sh(a: [integer], b: [integer]) -> integer {
    return x86half_hvec_cmp(a, b, 1, 20) & 1
}
function x86half_mm_conj_pch(a: [integer]) -> [integer] {
    return x86half_conj_vec(a, 8)
}
function x86half_mm_cvt_roundi32_sh(a: [integer], b: integer, rounding: integer) -> [integer] {
    let _v = x86half_i_to_hbits(b, 32, false, x86half_rc(rounding))
    return x86half_scalar_bits_merge(a, 1, a, _v)
}
function x86half_mm_cvt_roundi64_sh(a: [integer], b: integer, rounding: integer) -> [integer] {
    let _v = x86half_i_to_hbits(b, 64, false, x86half_rc(rounding))
    return x86half_scalar_bits_merge(a, 1, a, _v)
}
function x86half_mm_cvt_roundsd_sh(a: [integer], b: [float], rounding: integer) -> [integer] {
    let _v = x86half_hget(x86half_conv_f2h(b, 1, 1, true, x86half_rc(rounding)), 0, 1)
    return x86half_scalar_bits_merge(a, 1, a, _v)
}
function x86half_mm_cvt_roundsh_i32(a: [integer], rounding: integer) -> integer {
    let _h = x86half_hget(a, 0, 8)
    return x86half_conv_h2i_scalar(_h, 32, false, x86half_rc(rounding))
}
function x86half_mm_cvt_roundsh_i64(a: [integer], rounding: integer) -> integer {
    let _h = x86half_hget(a, 0, 8)
    return x86half_conv_h2i_scalar(_h, 64, false, x86half_rc(rounding))
}
function x86half_mm_cvt_roundsh_sd(a: [float], b: [integer], sae: integer) -> [float] {
    let _v = x86half_h2f(x86half_hget(b, 0, 8))
    return x86half_scalar_f_merge(a, 1, a, _v)
}
function x86half_mm_cvt_roundsh_ss(a: [float], b: [integer], sae: integer) -> [float] {
    let _v = x86half_h2f(x86half_hget(b, 0, 8))
    return x86half_scalar_f_merge(a, 1, a, _v)
}
function x86half_mm_cvt_roundsh_u32(a: [integer], sae: integer) -> integer {
    let _h = x86half_hget(a, 0, 8)
    return x86half_conv_h2i_scalar(_h, 32, true, x86half_rc(sae))
}
function x86half_mm_cvt_roundsh_u64(a: [integer], rounding: integer) -> integer {
    let _h = x86half_hget(a, 0, 8)
    return x86half_conv_h2i_scalar(_h, 64, true, x86half_rc(rounding))
}
function x86half_mm_cvt_roundss_sh(a: [integer], b: [float], rounding: integer) -> [integer] {
    let _v = x86half_hget(x86half_conv_f2h(b, 1, 1, false, x86half_rc(rounding)), 0, 1)
    return x86half_scalar_bits_merge(a, 1, a, _v)
}
function x86half_mm_cvt_roundu32_sh(a: [integer], b: integer, rounding: integer) -> [integer] {
    let _v = x86half_i_to_hbits(b, 32, true, x86half_rc(rounding))
    return x86half_scalar_bits_merge(a, 1, a, _v)
}
function x86half_mm_cvt_roundu64_sh(a: [integer], b: integer, rounding: integer) -> [integer] {
    let _v = x86half_i_to_hbits(b, 64, true, x86half_rc(rounding))
    return x86half_scalar_bits_merge(a, 1, a, _v)
}
function x86half_mm_cvtepi16_ph(a: [integer]) -> [integer] {
    return x86half_conv_i2h(a, 8, 8, 16, false, x86half_rc(4))
}
function x86half_mm_cvtepi32_ph(a: [integer]) -> [integer] {
    return x86half_conv_i2h(a, 4, 8, 32, false, x86half_rc(4))
}
function x86half_mm_cvtepi64_ph(a: [integer]) -> [integer] {
    return x86half_conv_i2h(a, 2, 8, 64, false, x86half_rc(4))
}
function x86half_mm_cvtepu16_ph(a: [integer]) -> [integer] {
    return x86half_conv_i2h(a, 8, 8, 16, true, x86half_rc(4))
}
function x86half_mm_cvtepu32_ph(a: [integer]) -> [integer] {
    return x86half_conv_i2h(a, 4, 8, 32, true, x86half_rc(4))
}
function x86half_mm_cvtepu64_ph(a: [integer]) -> [integer] {
    return x86half_conv_i2h(a, 2, 8, 64, true, x86half_rc(4))
}
function x86half_mm_cvti32_sh(a: [integer], b: integer) -> [integer] {
    let _v = x86half_i_to_hbits(b, 32, false, x86half_rc(4))
    return x86half_scalar_bits_merge(a, 1, a, _v)
}
function x86half_mm_cvti64_sh(a: [integer], b: integer) -> [integer] {
    let _v = x86half_i_to_hbits(b, 64, false, x86half_rc(4))
    return x86half_scalar_bits_merge(a, 1, a, _v)
}
function x86half_mm_cvtne2ps_pbh(a: [float], b: [float]) -> [integer] {
    return x86half_bf16_cvtne2(a, b, 4)
}
function x86half_mm_cvtneebf16_ps(mem: [integer], offset: integer) -> [float] {
    return x86half_bf16_evodd_ps(mem, offset, 4, false, false)
}
function x86half_mm_cvtneeph_ps(mem: [integer], offset: integer) -> [float] {
    return x86half_bf16_evodd_ps(mem, offset, 4, false, true)
}
function x86half_mm_cvtneobf16_ps(mem: [integer], offset: integer) -> [float] {
    return x86half_bf16_evodd_ps(mem, offset, 4, true, false)
}
function x86half_mm_cvtneoph_ps(mem: [integer], offset: integer) -> [float] {
    return x86half_bf16_evodd_ps(mem, offset, 4, true, true)
}
function x86half_mm_cvtneps_avx_pbh(a: [float]) -> [integer] {
    return x86half_resize_half(x86half_bf16_from_fvec(a, 4, 0), 8)
}
function x86half_mm_cvtneps_pbh(a: [float]) -> [integer] {
    return x86half_resize_half(x86half_bf16_from_fvec(a, 4, 0), 8)
}
function x86half_mm_cvtness_sbh(a: float) -> X86BF16 {
    return x86half_bf16_from_bits(x86half_f32_to_bf16_bits(a, 0))
}
function x86half_mm_cvtpbh_ps(a: [integer]) -> [float] {
    return x86half_bf16_to_fvec(a, 8, 4)
}
function x86half_mm_cvtpd_ph(a: [float]) -> [integer] {
    return x86half_conv_f2h(a, 2, 8, true, x86half_rc(4))
}
function x86half_mm_cvtph_epi16(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 8, 8, 16, false, x86half_rc(4))
}
function x86half_mm_cvtph_epi32(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 4, 4, 32, false, x86half_rc(4))
}
function x86half_mm_cvtph_epi64(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 2, 2, 64, false, x86half_rc(4))
}
function x86half_mm_cvtph_epu16(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 8, 8, 16, true, x86half_rc(4))
}
function x86half_mm_cvtph_epu32(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 4, 4, 32, true, x86half_rc(4))
}
function x86half_mm_cvtph_epu64(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 2, 2, 64, true, x86half_rc(4))
}
function x86half_mm_cvtph_pd(a: [integer]) -> [float] {
    return x86half_conv_h2f(a, 8, 2, 2)
}
function x86half_mm_cvtph_ps(a: [integer]) -> [float] {
    return x86half_conv_h2f(a, 8, 4, 4)
}
function x86half_mm_cvtps_ph(a: [float], imm_rounding: integer) -> [integer] {
    return x86half_conv_f2h(a, 4, 8, false, x86half_rc(imm_rounding))
}
function x86half_mm_cvtsbh_ss(a: X86BF16) -> float {
    return x86half_bf16_to_f32(x86half_bf16_to_bits(a))
}
function x86half_mm_cvtsd_sh(a: [integer], b: [float]) -> [integer] {
    let _v = x86half_hget(x86half_conv_f2h(b, 1, 1, true, x86half_rc(4)), 0, 1)
    return x86half_scalar_bits_merge(a, 1, a, _v)
}
function x86half_mm_cvtsh_h(a: [integer]) -> F16 {
    return x86half_mkf16(x86half_hget(a, 0, 8))
}
function x86half_mm_cvtsh_i32(a: [integer]) -> integer {
    let _h = x86half_hget(a, 0, 8)
    return x86half_conv_h2i_scalar(_h, 32, false, x86half_rc(4))
}
function x86half_mm_cvtsh_i64(a: [integer]) -> integer {
    let _h = x86half_hget(a, 0, 8)
    return x86half_conv_h2i_scalar(_h, 64, false, x86half_rc(4))
}
function x86half_mm_cvtsh_sd(a: [float], b: [integer]) -> [float] {
    let _v = x86half_h2f(x86half_hget(b, 0, 8))
    return x86half_scalar_f_merge(a, 1, a, _v)
}
function x86half_mm_cvtsh_ss(a: [float], b: [integer]) -> [float] {
    let _v = x86half_h2f(x86half_hget(b, 0, 8))
    return x86half_scalar_f_merge(a, 1, a, _v)
}
function x86half_mm_cvtsh_u32(a: [integer]) -> integer {
    let _h = x86half_hget(a, 0, 8)
    return x86half_conv_h2i_scalar(_h, 32, true, x86half_rc(4))
}
function x86half_mm_cvtsh_u64(a: [integer]) -> integer {
    let _h = x86half_hget(a, 0, 8)
    return x86half_conv_h2i_scalar(_h, 64, true, x86half_rc(4))
}
function x86half_mm_cvtss_sh(a: [integer], b: [float]) -> [integer] {
    let _v = x86half_hget(x86half_conv_f2h(b, 1, 1, false, x86half_rc(4)), 0, 1)
    return x86half_scalar_bits_merge(a, 1, a, _v)
}
function x86half_mm_cvtt_roundsh_i32(a: [integer], sae: integer) -> integer {
    let _h = x86half_hget(a, 0, 8)
    return x86half_conv_h2i_scalar(_h, 32, false, 3)
}
function x86half_mm_cvtt_roundsh_i64(a: [integer], sae: integer) -> integer {
    let _h = x86half_hget(a, 0, 8)
    return x86half_conv_h2i_scalar(_h, 64, false, 3)
}
function x86half_mm_cvtt_roundsh_u32(a: [integer], sae: integer) -> integer {
    let _h = x86half_hget(a, 0, 8)
    return x86half_conv_h2i_scalar(_h, 32, true, 3)
}
function x86half_mm_cvtt_roundsh_u64(a: [integer], sae: integer) -> integer {
    let _h = x86half_hget(a, 0, 8)
    return x86half_conv_h2i_scalar(_h, 64, true, 3)
}
function x86half_mm_cvttph_epi16(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 8, 8, 16, false, 3)
}
function x86half_mm_cvttph_epi32(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 4, 4, 32, false, 3)
}
function x86half_mm_cvttph_epi64(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 2, 2, 64, false, 3)
}
function x86half_mm_cvttph_epu16(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 8, 8, 16, true, 3)
}
function x86half_mm_cvttph_epu32(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 4, 4, 32, true, 3)
}
function x86half_mm_cvttph_epu64(a: [integer]) -> [integer] {
    return x86half_conv_h2i(a, 8, 2, 2, 64, true, 3)
}
function x86half_mm_cvttsh_i32(a: [integer]) -> integer {
    let _h = x86half_hget(a, 0, 8)
    return x86half_conv_h2i_scalar(_h, 32, false, 3)
}
function x86half_mm_cvttsh_i64(a: [integer]) -> integer {
    let _h = x86half_hget(a, 0, 8)
    return x86half_conv_h2i_scalar(_h, 64, false, 3)
}
function x86half_mm_cvttsh_u32(a: [integer]) -> integer {
    let _h = x86half_hget(a, 0, 8)
    return x86half_conv_h2i_scalar(_h, 32, true, 3)
}
function x86half_mm_cvttsh_u64(a: [integer]) -> integer {
    let _h = x86half_hget(a, 0, 8)
    return x86half_conv_h2i_scalar(_h, 64, true, 3)
}
function x86half_mm_cvtu32_sh(a: [integer], b: integer) -> [integer] {
    let _v = x86half_i_to_hbits(b, 32, true, x86half_rc(4))
    return x86half_scalar_bits_merge(a, 1, a, _v)
}
function x86half_mm_cvtu64_sh(a: [integer], b: integer) -> [integer] {
    let _v = x86half_i_to_hbits(b, 64, true, x86half_rc(4))
    return x86half_scalar_bits_merge(a, 1, a, _v)
}
function x86half_mm_cvtxph_ps(a: [integer]) -> [float] {
    return x86half_conv_h2f(a, 8, 4, 4)
}
function x86half_mm_cvtxps_ph(a: [float]) -> [integer] {
    return x86half_conv_f2h(a, 4, 8, false, x86half_rc(4))
}
function x86half_mm_dbsad_epu8(a: [integer], b: [integer], imm8: integer) -> [integer] {
    return x86half_dbsad_vec(a, b, 16, imm8)
}
function x86half_mm_div_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_bin(a, b, 8, 3, x86half_rc(4))
}
function x86half_mm_div_round_sh(a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_merge_bin(a, 1, a, b, 3, x86half_rc(rounding))
}
function x86half_mm_div_sh(a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_merge_bin(a, 1, a, b, 3, x86half_rc(4))
}
function x86half_mm_dpbf16_ps(src: [float], a: [integer], b: [integer]) -> [float] {
    return x86half_bf16_dp(src, a, b, 4, 8)
}
function x86half_mm_encodekey128_u32(key_params: integer, key: [integer], mutable mem: [integer], offset: integer) -> integer {
    return x86half_encodekey(key_params, key, key, mem, offset, false)
}
function x86half_mm_encodekey256_u32(key_params: integer, key_lo: [integer], key_hi: [integer], mutable mem: [integer], offset: integer) -> integer {
    return x86half_encodekey(key_params, key_lo, key_hi, mem, offset, true)
}
function x86half_mm_extract_si64(x: [integer], y: [integer]) -> [integer] {
    return x86half_extract_si64(x, y)
}
function x86half_mm_fcmadd_pch(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_cadd_vec(a, b, c, 8, true, true, x86half_rc(4))
}
function x86half_mm_fcmadd_round_sch(a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_cpair_add(a, b, c, true, true, x86half_rc(rounding))
}
function x86half_mm_fcmadd_sch(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_cpair_add(a, b, c, true, true, x86half_rc(4))
}
function x86half_mm_fcmul_pch(a: [integer], b: [integer]) -> [integer] {
    return x86half_cmul_vec(a, b, 8, true, true, x86half_rc(4))
}
function x86half_mm_fcmul_round_sch(a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_cpair_mul(a, b, true, true, x86half_rc(rounding))
}
function x86half_mm_fcmul_sch(a: [integer], b: [integer]) -> [integer] {
    return x86half_cpair_mul(a, b, true, true, x86half_rc(4))
}
function x86half_mm_fixupimm_pd(a: [float], b: [float], c: [integer], imm8: integer) -> [float] {
    return x86half_fixup_vec_f64(a, b, c, 2, imm8)
}
function x86half_mm_fixupimm_ps(a: [float], b: [float], c: [integer], imm8: integer) -> [float] {
    return x86half_fixup_vec_f32(a, b, c, 4, imm8)
}
function x86half_mm_fixupimm_round_sd(a: [float], b: [float], c: [integer], imm8: integer, sae: integer) -> [float] {
    return x86half_fixup_sd_core(a, b, c, imm8)
}
function x86half_mm_fixupimm_round_ss(a: [float], b: [float], c: [integer], imm8: integer, sae: integer) -> [float] {
    return x86half_fixup_ss_core(a, b, c, imm8)
}
function x86half_mm_fixupimm_sd(a: [float], b: [float], c: [integer], imm8: integer) -> [float] {
    return x86half_fixup_sd_core(a, b, c, imm8)
}
function x86half_mm_fixupimm_ss(a: [float], b: [float], c: [integer], imm8: integer) -> [float] {
    return x86half_fixup_ss_core(a, b, c, imm8)
}
function x86half_mm_fmadd_pch(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_cadd_vec(a, b, c, 8, false, true, x86half_rc(4))
}
function x86half_mm_fmadd_ph(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_hvec_fma(a, b, c, 8, 0, x86half_rc(4))
}
function x86half_mm_fmadd_round_sch(a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_cpair_add(a, b, c, false, true, x86half_rc(rounding))
}
function x86half_mm_fmadd_round_sh(a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_fma3(a, b, c, 0, x86half_rc(rounding))
}
function x86half_mm_fmadd_sch(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_cpair_add(a, b, c, false, true, x86half_rc(4))
}
function x86half_mm_fmadd_sh(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_scalar_fma3(a, b, c, 0, x86half_rc(4))
}
function x86half_mm_fmaddsub_ph(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_hvec_fma(a, b, c, 8, 4, x86half_rc(4))
}
function x86half_mm_fmsub_ph(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_hvec_fma(a, b, c, 8, 1, x86half_rc(4))
}
function x86half_mm_fmsub_round_sh(a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_fma3(a, b, c, 1, x86half_rc(rounding))
}
function x86half_mm_fmsub_sh(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_scalar_fma3(a, b, c, 1, x86half_rc(4))
}
function x86half_mm_fmsubadd_ph(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_hvec_fma(a, b, c, 8, 5, x86half_rc(4))
}
function x86half_mm_fmul_pch(a: [integer], b: [integer]) -> [integer] {
    return x86half_cmul_vec(a, b, 8, false, true, x86half_rc(4))
}
function x86half_mm_fmul_round_sch(a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_cpair_mul(a, b, false, true, x86half_rc(rounding))
}
function x86half_mm_fmul_sch(a: [integer], b: [integer]) -> [integer] {
    return x86half_cpair_mul(a, b, false, true, x86half_rc(4))
}
function x86half_mm_fnmadd_ph(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_hvec_fma(a, b, c, 8, 2, x86half_rc(4))
}
function x86half_mm_fnmadd_round_sh(a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_fma3(a, b, c, 2, x86half_rc(rounding))
}
function x86half_mm_fnmadd_sh(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_scalar_fma3(a, b, c, 2, x86half_rc(4))
}
function x86half_mm_fnmsub_ph(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_hvec_fma(a, b, c, 8, 3, x86half_rc(4))
}
function x86half_mm_fnmsub_round_sh(a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_fma3(a, b, c, 3, x86half_rc(rounding))
}
function x86half_mm_fnmsub_sh(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_scalar_fma3(a, b, c, 3, x86half_rc(4))
}
function x86half_mm_fpclass_ph_mask(a: [integer], imm8: integer) -> integer {
    return x86half_hvec_fpclass(a, 8, imm8)
}
function x86half_mm_fpclass_sh_mask(a: [integer], imm8: integer) -> integer {
    return x86half_hvec_fpclass(a, 1, imm8) & 1
}
function x86half_mm_getcsr() -> integer {
    return x86half_getcsr()
}
function x86half_mm_getexp_ph(a: [integer]) -> [integer] {
    return x86half_hvec_un(a, 8, 7, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_getexp_round_sh(a: [integer], b: [integer], sae: integer) -> [integer] {
    return x86half_scalar_unary_merge(a, 1, a, b, 7, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_getexp_sh(a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_unary_merge(a, 1, a, b, 7, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_getmant_ph(a: [integer], norm: integer, sign: integer) -> [integer] {
    return x86half_hvec_un(a, 8, 8, x86half_rc(4), 0, norm, sign)
}
function x86half_mm_getmant_round_sh(a: [integer], b: [integer], norm: integer, sign: integer, sae: integer) -> [integer] {
    return x86half_scalar_unary_merge(a, 1, a, b, 8, x86half_rc(4), 0, norm, sign)
}
function x86half_mm_getmant_sh(a: [integer], b: [integer], norm: integer, sign: integer) -> [integer] {
    return x86half_scalar_unary_merge(a, 1, a, b, 8, x86half_rc(4), 0, norm, sign)
}
function x86half_mm_gf2p8affine_epi64_epi8(x: [integer], a: [integer], b: integer) -> [integer] {
    return x86half_gf2p8_affine(x, a, 16, b, false)
}
function x86half_mm_gf2p8affineinv_epi64_epi8(x: [integer], a: [integer], b: integer) -> [integer] {
    return x86half_gf2p8_affine(x, a, 16, b, true)
}
function x86half_mm_insert_si64(x: [integer], y: [integer]) -> [integer] {
    return x86half_insert_si64(x, y)
}
function x86half_mm_lfence() -> unit {
    x86half_fence()
}
function x86half_mm_load_ph(mem: [integer], offset: integer) -> [integer] {
    return x86half_hvload(mem, offset, 8)
}
function x86half_mm_load_sh(mem: [integer], offset: integer) -> [integer] {
    return x86half_hvload_sh(mem, offset)
}
function x86half_mm_loadiwkey(control: integer, integrity_key: [integer], key_lo: [integer], key_hi: [integer]) -> unit {
    x86half_loadiwkey(control, integrity_key, key_lo, key_hi)
}
function x86half_mm_loadu_ph(mem: [integer], offset: integer) -> [integer] {
    return x86half_hvload(mem, offset, 8)
}
function x86half_mm_mask3_fcmadd_pch(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 8, true, true, x86half_rc(4))
    return x86half_cmerge(c, k, _r_ca, 8)
}
function x86half_mm_mask3_fcmadd_round_sch(a: [integer], b: [integer], c: [integer], k: integer, rounding: integer) -> [integer] {
    let _r_ca = x86half_cpair_add(a, b, c, true, true, x86half_rc(rounding))
    return x86half_cpair_merge(c, k, c, _r_ca)
}
function x86half_mm_mask3_fcmadd_sch(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_ca = x86half_cpair_add(a, b, c, true, true, x86half_rc(4))
    return x86half_cpair_merge(c, k, c, _r_ca)
}
function x86half_mm_mask3_fmadd_pch(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 8, false, true, x86half_rc(4))
    return x86half_cmerge(c, k, _r_ca, 8)
}
function x86half_mm_mask3_fmadd_ph(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 8, 0, x86half_rc(4))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm_mask3_fmadd_round_sch(a: [integer], b: [integer], c: [integer], k: integer, rounding: integer) -> [integer] {
    let _r_ca = x86half_cpair_add(a, b, c, false, true, x86half_rc(rounding))
    return x86half_cpair_merge(c, k, c, _r_ca)
}
function x86half_mm_mask3_fmadd_round_sh(a: [integer], b: [integer], c: [integer], k: integer, rounding: integer) -> [integer] {
    return x86half_scalar_fma3_mask3(a, b, c, k, 0, x86half_rc(rounding))
}
function x86half_mm_mask3_fmadd_sch(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_ca = x86half_cpair_add(a, b, c, false, true, x86half_rc(4))
    return x86half_cpair_merge(c, k, c, _r_ca)
}
function x86half_mm_mask3_fmadd_sh(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    return x86half_scalar_fma3_mask3(a, b, c, k, 0, x86half_rc(4))
}
function x86half_mm_mask3_fmaddsub_ph(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 8, 4, x86half_rc(4))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm_mask3_fmsub_ph(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 8, 1, x86half_rc(4))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm_mask3_fmsub_round_sh(a: [integer], b: [integer], c: [integer], k: integer, rounding: integer) -> [integer] {
    return x86half_scalar_fma3_mask3(a, b, c, k, 1, x86half_rc(rounding))
}
function x86half_mm_mask3_fmsub_sh(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    return x86half_scalar_fma3_mask3(a, b, c, k, 1, x86half_rc(4))
}
function x86half_mm_mask3_fmsubadd_ph(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 8, 5, x86half_rc(4))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm_mask3_fnmadd_ph(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 8, 2, x86half_rc(4))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm_mask3_fnmadd_round_sh(a: [integer], b: [integer], c: [integer], k: integer, rounding: integer) -> [integer] {
    return x86half_scalar_fma3_mask3(a, b, c, k, 2, x86half_rc(rounding))
}
function x86half_mm_mask3_fnmadd_sh(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    return x86half_scalar_fma3_mask3(a, b, c, k, 2, x86half_rc(4))
}
function x86half_mm_mask3_fnmsub_ph(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 8, 3, x86half_rc(4))
    return arch.r2_merge_i(c, k, _r_hf)
}
function x86half_mm_mask3_fnmsub_round_sh(a: [integer], b: [integer], c: [integer], k: integer, rounding: integer) -> [integer] {
    return x86half_scalar_fma3_mask3(a, b, c, k, 3, x86half_rc(rounding))
}
function x86half_mm_mask3_fnmsub_sh(a: [integer], b: [integer], c: [integer], k: integer) -> [integer] {
    return x86half_scalar_fma3_mask3(a, b, c, k, 3, x86half_rc(4))
}
function x86half_mm_mask_add_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 8, 0, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm_mask_add_round_sh(src: [integer], k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_merge_bin(src, k, a, b, 0, x86half_rc(rounding))
}
function x86half_mm_mask_add_sh(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_merge_bin(src, k, a, b, 0, x86half_rc(4))
}
function x86half_mm_mask_blend_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_blend(a, b, k, 8)
}
function x86half_mm_mask_cmp_ph_mask(k1: integer, a: [integer], b: [integer], imm5: integer) -> integer {
    return k1 & x86half_hvec_cmp(a, b, 8, imm5)
}
function x86half_mm_mask_cmp_round_sh_mask(k1: integer, a: [integer], b: [integer], imm5: integer, sae: integer) -> integer {
    return k1 & x86half_hvec_cmp(a, b, 1, imm5)
}
function x86half_mm_mask_cmp_sh_mask(k1: integer, a: [integer], b: [integer], imm5: integer) -> integer {
    return k1 & x86half_hvec_cmp(a, b, 1, imm5)
}
function x86half_mm_mask_cmul_pch(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 8, true, false, x86half_rc(4))
    return x86half_cmerge(src, k, _r_cm, 8)
}
function x86half_mm_mask_cmul_round_sch(src: [integer], k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_cm = x86half_cpair_mul(a, b, true, false, x86half_rc(rounding))
    return x86half_cpair_merge(src, k, a, _r_cm)
}
function x86half_mm_mask_cmul_sch(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cpair_mul(a, b, true, false, x86half_rc(4))
    return x86half_cpair_merge(src, k, a, _r_cm)
}
function x86half_mm_mask_conj_pch(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cj = x86half_conj_vec(a, 8)
    return x86half_cmerge(src, k, _r_cj, 8)
}
function x86half_mm_mask_cvt_roundps_ph(src: [integer], k: integer, a: [float], imm8: integer) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 4, 8, false, x86half_rc(imm8))
    return arch.r2_merge_i(src, k, _r_fc)
}
function x86half_mm_mask_cvt_roundsd_sh(src: [integer], k: integer, a: [integer], b: [float], rounding: integer) -> [integer] {
    let _v = x86half_hget(x86half_conv_f2h(b, 1, 1, true, x86half_rc(rounding)), 0, 1)
    return x86half_scalar_bits_merge(src, k, a, _v)
}
function x86half_mm_mask_cvt_roundsh_sd(src: [float], k: integer, a: [float], b: [integer], sae: integer) -> [float] {
    let _v = x86half_h2f(x86half_hget(b, 0, 8))
    return x86half_scalar_f_merge(src, k, a, _v)
}
function x86half_mm_mask_cvt_roundsh_ss(src: [float], k: integer, a: [float], b: [integer], sae: integer) -> [float] {
    let _v = x86half_h2f(x86half_hget(b, 0, 8))
    return x86half_scalar_f_merge(src, k, a, _v)
}
function x86half_mm_mask_cvt_roundss_sh(src: [integer], k: integer, a: [integer], b: [float], rounding: integer) -> [integer] {
    let _v = x86half_hget(x86half_conv_f2h(b, 1, 1, false, x86half_rc(rounding)), 0, 1)
    return x86half_scalar_bits_merge(src, k, a, _v)
}
function x86half_mm_mask_cvtepi16_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 8, 8, 16, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm_mask_cvtepi32_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 4, 8, 32, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm_mask_cvtepi64_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 2, 8, 64, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm_mask_cvtepu16_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 8, 8, 16, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm_mask_cvtepu32_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 4, 8, 32, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm_mask_cvtepu64_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 2, 8, 64, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_cv)
}
function x86half_mm_mask_cvtne2ps_pbh(src: [integer], k: integer, a: [float], b: [float]) -> [integer] {
    let _r_b2 = x86half_bf16_cvtne2(a, b, 4)
    return arch.r2_merge_i(src, k, _r_b2)
}
function x86half_mm_mask_cvtneps_pbh(src: [integer], k: integer, a: [float]) -> [integer] {
    let _r_bn = x86half_resize_half(x86half_bf16_from_fvec(a, 4, 0), 8)
    return arch.r2_merge_i(src, k, _r_bn)
}
function x86half_mm_mask_cvtpbh_ps(src: [float], k: integer, a: [integer]) -> [float] {
    let _r_bh = x86half_bf16_to_fvec(a, 8, 4)
    return arch.r2_merge_f(src, k, _r_bh)
}
function x86half_mm_mask_cvtpd_ph(src: [integer], k: integer, a: [float]) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 2, 8, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_fc)
}
function x86half_mm_mask_cvtph_epi16(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 16, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm_mask_cvtph_epi32(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 4, 4, 32, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm_mask_cvtph_epi64(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 2, 2, 64, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm_mask_cvtph_epu16(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 16, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm_mask_cvtph_epu32(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 4, 4, 32, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm_mask_cvtph_epu64(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 2, 2, 64, true, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm_mask_cvtph_pd(src: [float], k: integer, a: [integer]) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 8, 2, 2)
    return arch.r2_merge_f(src, k, _r_hf)
}
function x86half_mm_mask_cvtph_ps(src: [float], k: integer, a: [integer]) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 8, 4, 4)
    return arch.r2_merge_f(src, k, _r_hf)
}
function x86half_mm_mask_cvtps_ph(src: [integer], k: integer, a: [float], imm8: integer) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 4, 8, false, x86half_rc(imm8))
    return arch.r2_merge_i(src, k, _r_fc)
}
function x86half_mm_mask_cvtsd_sh(src: [integer], k: integer, a: [integer], b: [float]) -> [integer] {
    let _v = x86half_hget(x86half_conv_f2h(b, 1, 1, true, x86half_rc(4)), 0, 1)
    return x86half_scalar_bits_merge(src, k, a, _v)
}
function x86half_mm_mask_cvtsh_sd(src: [float], k: integer, a: [float], b: [integer]) -> [float] {
    let _v = x86half_h2f(x86half_hget(b, 0, 8))
    return x86half_scalar_f_merge(src, k, a, _v)
}
function x86half_mm_mask_cvtsh_ss(src: [float], k: integer, a: [float], b: [integer]) -> [float] {
    let _v = x86half_h2f(x86half_hget(b, 0, 8))
    return x86half_scalar_f_merge(src, k, a, _v)
}
function x86half_mm_mask_cvtss_sh(src: [integer], k: integer, a: [integer], b: [float]) -> [integer] {
    let _v = x86half_hget(x86half_conv_f2h(b, 1, 1, false, x86half_rc(4)), 0, 1)
    return x86half_scalar_bits_merge(src, k, a, _v)
}
function x86half_mm_mask_cvttph_epi16(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 16, false, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm_mask_cvttph_epi32(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 4, 4, 32, false, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm_mask_cvttph_epi64(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 2, 2, 64, false, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm_mask_cvttph_epu16(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 16, true, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm_mask_cvttph_epu32(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 4, 4, 32, true, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm_mask_cvttph_epu64(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 2, 2, 64, true, 3)
    return arch.r2_merge_i(src, k, _r_hi)
}
function x86half_mm_mask_cvtxph_ps(src: [float], k: integer, a: [integer]) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 8, 4, 4)
    return arch.r2_merge_f(src, k, _r_hf)
}
function x86half_mm_mask_cvtxps_ph(src: [integer], k: integer, a: [float]) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 4, 8, false, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_fc)
}
function x86half_mm_mask_dbsad_epu8(src: [integer], k: integer, a: [integer], b: [integer], imm8: integer) -> [integer] {
    let _r_db = x86half_dbsad_vec(a, b, 16, imm8)
    return arch.r2_merge_i(src, k, _r_db)
}
function x86half_mm_mask_div_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 8, 3, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm_mask_div_round_sh(src: [integer], k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_merge_bin(src, k, a, b, 3, x86half_rc(rounding))
}
function x86half_mm_mask_div_sh(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_merge_bin(src, k, a, b, 3, x86half_rc(4))
}
function x86half_mm_mask_dpbf16_ps(src: [float], k: integer, a: [integer], b: [integer]) -> [float] {
    let _r_dp = x86half_bf16_dp(src, a, b, 4, 8)
    return arch.r2_merge_f(src, k, _r_dp)
}
function x86half_mm_mask_fcmadd_pch(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 8, true, true, x86half_rc(4))
    return x86half_cmerge(a, k, _r_ca, 8)
}
function x86half_mm_mask_fcmadd_round_sch(a: [integer], k: integer, b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_ca = x86half_cpair_add(a, b, c, true, true, x86half_rc(rounding))
    return x86half_cpair_merge(a, k, a, _r_ca)
}
function x86half_mm_mask_fcmadd_sch(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_ca = x86half_cpair_add(a, b, c, true, true, x86half_rc(4))
    return x86half_cpair_merge(a, k, a, _r_ca)
}
function x86half_mm_mask_fcmul_pch(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 8, true, true, x86half_rc(4))
    return x86half_cmerge(src, k, _r_cm, 8)
}
function x86half_mm_mask_fcmul_round_sch(src: [integer], k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_cm = x86half_cpair_mul(a, b, true, true, x86half_rc(rounding))
    return x86half_cpair_merge(src, k, a, _r_cm)
}
function x86half_mm_mask_fcmul_sch(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cpair_mul(a, b, true, true, x86half_rc(4))
    return x86half_cpair_merge(src, k, a, _r_cm)
}
function x86half_mm_mask_fixupimm_pd(a: [float], k: integer, b: [float], c: [integer], imm8: integer) -> [float] {
    let _r_fx = x86half_fixup_vec_f64(a, b, c, 2, imm8)
    return arch.r2_merge_f(a, k, _r_fx)
}
function x86half_mm_mask_fixupimm_ps(a: [float], k: integer, b: [float], c: [integer], imm8: integer) -> [float] {
    let _r_fx = x86half_fixup_vec_f32(a, b, c, 4, imm8)
    return arch.r2_merge_f(a, k, _r_fx)
}
function x86half_mm_mask_fixupimm_round_sd(a: [float], k: integer, b: [float], c: [integer], imm8: integer, sae: integer) -> [float] {
    return x86half_fixup_sd_merge(a, k, b, c, imm8)
}
function x86half_mm_mask_fixupimm_round_ss(a: [float], k: integer, b: [float], c: [integer], imm8: integer, sae: integer) -> [float] {
    return x86half_fixup_ss_merge(a, k, b, c, imm8)
}
function x86half_mm_mask_fixupimm_sd(a: [float], k: integer, b: [float], c: [integer], imm8: integer) -> [float] {
    return x86half_fixup_sd_merge(a, k, b, c, imm8)
}
function x86half_mm_mask_fixupimm_ss(a: [float], k: integer, b: [float], c: [integer], imm8: integer) -> [float] {
    return x86half_fixup_ss_merge(a, k, b, c, imm8)
}
function x86half_mm_mask_fmadd_pch(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 8, false, true, x86half_rc(4))
    return x86half_cmerge(a, k, _r_ca, 8)
}
function x86half_mm_mask_fmadd_ph(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 8, 0, x86half_rc(4))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm_mask_fmadd_round_sch(a: [integer], k: integer, b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_ca = x86half_cpair_add(a, b, c, false, true, x86half_rc(rounding))
    return x86half_cpair_merge(a, k, a, _r_ca)
}
function x86half_mm_mask_fmadd_round_sh(a: [integer], k: integer, b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_fma_merge(a, k, b, c, 0, x86half_rc(rounding))
}
function x86half_mm_mask_fmadd_sch(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_ca = x86half_cpair_add(a, b, c, false, true, x86half_rc(4))
    return x86half_cpair_merge(a, k, a, _r_ca)
}
function x86half_mm_mask_fmadd_sh(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    return x86half_scalar_fma_merge(a, k, b, c, 0, x86half_rc(4))
}
function x86half_mm_mask_fmaddsub_ph(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 8, 4, x86half_rc(4))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm_mask_fmsub_ph(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 8, 1, x86half_rc(4))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm_mask_fmsub_round_sh(a: [integer], k: integer, b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_fma_merge(a, k, b, c, 1, x86half_rc(rounding))
}
function x86half_mm_mask_fmsub_sh(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    return x86half_scalar_fma_merge(a, k, b, c, 1, x86half_rc(4))
}
function x86half_mm_mask_fmsubadd_ph(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 8, 5, x86half_rc(4))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm_mask_fmul_pch(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 8, false, true, x86half_rc(4))
    return x86half_cmerge(src, k, _r_cm, 8)
}
function x86half_mm_mask_fmul_round_sch(src: [integer], k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_cm = x86half_cpair_mul(a, b, false, true, x86half_rc(rounding))
    return x86half_cpair_merge(src, k, a, _r_cm)
}
function x86half_mm_mask_fmul_sch(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cpair_mul(a, b, false, true, x86half_rc(4))
    return x86half_cpair_merge(src, k, a, _r_cm)
}
function x86half_mm_mask_fnmadd_ph(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 8, 2, x86half_rc(4))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm_mask_fnmadd_round_sh(a: [integer], k: integer, b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_fma_merge(a, k, b, c, 2, x86half_rc(rounding))
}
function x86half_mm_mask_fnmadd_sh(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    return x86half_scalar_fma_merge(a, k, b, c, 2, x86half_rc(4))
}
function x86half_mm_mask_fnmsub_ph(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 8, 3, x86half_rc(4))
    return arch.r2_merge_i(a, k, _r_hf)
}
function x86half_mm_mask_fnmsub_round_sh(a: [integer], k: integer, b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_fma_merge(a, k, b, c, 3, x86half_rc(rounding))
}
function x86half_mm_mask_fnmsub_sh(a: [integer], k: integer, b: [integer], c: [integer]) -> [integer] {
    return x86half_scalar_fma_merge(a, k, b, c, 3, x86half_rc(4))
}
function x86half_mm_mask_fpclass_ph_mask(k1: integer, a: [integer], imm8: integer) -> integer {
    return k1 & x86half_hvec_fpclass(a, 8, imm8)
}
function x86half_mm_mask_fpclass_sh_mask(k1: integer, a: [integer], imm8: integer) -> integer {
    return k1 & x86half_hvec_fpclass(a, 1, imm8) & 1
}
function x86half_mm_mask_getexp_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 8, 7, x86half_rc(4), 0, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm_mask_getexp_round_sh(src: [integer], k: integer, a: [integer], b: [integer], sae: integer) -> [integer] {
    return x86half_scalar_unary_merge(src, k, a, b, 7, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_mask_getexp_sh(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_unary_merge(src, k, a, b, 7, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_mask_getmant_ph(src: [integer], k: integer, a: [integer], norm: integer, sign: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 8, 8, x86half_rc(4), 0, norm, sign)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm_mask_getmant_round_sh(src: [integer], k: integer, a: [integer], b: [integer], norm: integer, sign: integer, sae: integer) -> [integer] {
    return x86half_scalar_unary_merge(src, k, a, b, 8, x86half_rc(4), 0, norm, sign)
}
function x86half_mm_mask_getmant_sh(src: [integer], k: integer, a: [integer], b: [integer], norm: integer, sign: integer) -> [integer] {
    return x86half_scalar_unary_merge(src, k, a, b, 8, x86half_rc(4), 0, norm, sign)
}
function x86half_mm_mask_gf2p8affine_epi64_epi8(src: [integer], k: integer, x: [integer], a: [integer], b: integer) -> [integer] {
    let _r_gf = x86half_gf2p8_affine(x, a, 16, b, false)
    return arch.r2_merge_i(src, k, _r_gf)
}
function x86half_mm_mask_gf2p8affineinv_epi64_epi8(src: [integer], k: integer, x: [integer], a: [integer], b: integer) -> [integer] {
    let _r_gf = x86half_gf2p8_affine(x, a, 16, b, true)
    return arch.r2_merge_i(src, k, _r_gf)
}
function x86half_mm_mask_load_sh(src: [integer], k: integer, mem: [integer], offset: integer) -> [integer] {
    return x86half_scalar_select(src, k, src, x86half_hvload_sh(mem, offset))
}
function x86half_mm_mask_max_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 8, 5, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm_mask_max_round_sh(src: [integer], k: integer, a: [integer], b: [integer], sae: integer) -> [integer] {
    return x86half_scalar_merge_bin(src, k, a, b, 5, x86half_rc(4))
}
function x86half_mm_mask_max_sh(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_merge_bin(src, k, a, b, 5, x86half_rc(4))
}
function x86half_mm_mask_min_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 8, 4, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm_mask_min_round_sh(src: [integer], k: integer, a: [integer], b: [integer], sae: integer) -> [integer] {
    return x86half_scalar_merge_bin(src, k, a, b, 4, x86half_rc(4))
}
function x86half_mm_mask_min_sh(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_merge_bin(src, k, a, b, 4, x86half_rc(4))
}
function x86half_mm_mask_move_sh(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_select(src, k, a, b)
}
function x86half_mm_mask_mul_pch(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 8, false, false, x86half_rc(4))
    return x86half_cmerge(src, k, _r_cm, 8)
}
function x86half_mm_mask_mul_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 8, 2, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm_mask_mul_round_sch(src: [integer], k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_cm = x86half_cpair_mul(a, b, false, false, x86half_rc(rounding))
    return x86half_cpair_merge(src, k, a, _r_cm)
}
function x86half_mm_mask_mul_round_sh(src: [integer], k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_merge_bin(src, k, a, b, 2, x86half_rc(rounding))
}
function x86half_mm_mask_mul_sch(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cpair_mul(a, b, false, false, x86half_rc(4))
    return x86half_cpair_merge(src, k, a, _r_cm)
}
function x86half_mm_mask_mul_sh(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_merge_bin(src, k, a, b, 2, x86half_rc(4))
}
function x86half_mm_mask_rcp_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 8, 1, x86half_rc(4), 0, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm_mask_rcp_sh(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_unary_merge(src, k, a, b, 1, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_mask_reduce_ph(src: [integer], k: integer, a: [integer], imm8: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 8, 6, x86half_rc(imm8), imm8, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm_mask_reduce_round_sh(src: [integer], k: integer, a: [integer], b: [integer], imm8: integer, sae: integer) -> [integer] {
    return x86half_scalar_unary_merge(src, k, a, b, 6, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm_mask_reduce_sh(src: [integer], k: integer, a: [integer], b: [integer], imm8: integer) -> [integer] {
    return x86half_scalar_unary_merge(src, k, a, b, 6, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm_mask_roundscale_ph(src: [integer], k: integer, a: [integer], imm8: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 8, 5, x86half_rc(imm8), imm8, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm_mask_roundscale_round_sh(src: [integer], k: integer, a: [integer], b: [integer], imm8: integer, sae: integer) -> [integer] {
    return x86half_scalar_unary_merge(src, k, a, b, 5, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm_mask_roundscale_sh(src: [integer], k: integer, a: [integer], b: [integer], imm8: integer) -> [integer] {
    return x86half_scalar_unary_merge(src, k, a, b, 5, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm_mask_rsqrt_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 8, 2, x86half_rc(4), 0, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm_mask_rsqrt_sh(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_unary_merge(src, k, a, b, 2, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_mask_scalef_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hs = x86half_hvec_scalef(a, b, 8, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hs)
}
function x86half_mm_mask_scalef_round_sh(src: [integer], k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_scalef_merge(src, k, a, b, x86half_rc(rounding))
}
function x86half_mm_mask_scalef_sh(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_scalef_merge(src, k, a, b, x86half_rc(4))
}
function x86half_mm_mask_sqrt_ph(src: [integer], k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 8, 0, x86half_rc(4), 0, 0, 0)
    return arch.r2_merge_i(src, k, _r_hu)
}
function x86half_mm_mask_sqrt_round_sh(src: [integer], k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_unary_merge(src, k, a, b, 0, x86half_rc(rounding), 0, 0, 0)
}
function x86half_mm_mask_sqrt_sh(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_unary_merge(src, k, a, b, 0, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_mask_store_sh(mutable mem: [integer], offset: integer, k: integer, a: [integer]) -> unit {
    if (k & 1) == 1 then { x86half_hvstore_sh(mem, offset, a) }
}
function x86half_mm_mask_sub_ph(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 8, 1, x86half_rc(4))
    return arch.r2_merge_i(src, k, _r_hb)
}
function x86half_mm_mask_sub_round_sh(src: [integer], k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_merge_bin(src, k, a, b, 1, x86half_rc(rounding))
}
function x86half_mm_mask_sub_sh(src: [integer], k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_merge_bin(src, k, a, b, 1, x86half_rc(4))
}
function x86half_mm_maskz_add_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 8, 0, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm_maskz_add_round_sh(k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_zerom_bin(k, a, b, 0, x86half_rc(rounding))
}
function x86half_mm_maskz_add_sh(k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_zerom_bin(k, a, b, 0, x86half_rc(4))
}
function x86half_mm_maskz_cmul_pch(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 8, true, false, x86half_rc(4))
    return x86half_czero(k, _r_cm, 8)
}
function x86half_mm_maskz_cmul_round_sch(k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_cm = x86half_cpair_mul(a, b, true, false, x86half_rc(rounding))
    return x86half_cpair_zero(k, a, _r_cm)
}
function x86half_mm_maskz_cmul_sch(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cpair_mul(a, b, true, false, x86half_rc(4))
    return x86half_cpair_zero(k, a, _r_cm)
}
function x86half_mm_maskz_conj_pch(k: integer, a: [integer]) -> [integer] {
    let _r_cj = x86half_conj_vec(a, 8)
    return x86half_czero(k, _r_cj, 8)
}
function x86half_mm_maskz_cvt_roundps_ph(k: integer, a: [float], imm8: integer) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 4, 8, false, x86half_rc(imm8))
    return arch.r2_zerom_i(k, _r_fc)
}
function x86half_mm_maskz_cvt_roundsd_sh(k: integer, a: [integer], b: [float], rounding: integer) -> [integer] {
    let _v = x86half_hget(x86half_conv_f2h(b, 1, 1, true, x86half_rc(rounding)), 0, 1)
    return x86half_scalar_bits_zerom(k, a, _v)
}
function x86half_mm_maskz_cvt_roundsh_sd(k: integer, a: [float], b: [integer], sae: integer) -> [float] {
    let _v = x86half_h2f(x86half_hget(b, 0, 8))
    return x86half_scalar_f_zerom(k, a, _v)
}
function x86half_mm_maskz_cvt_roundsh_ss(k: integer, a: [float], b: [integer], sae: integer) -> [float] {
    let _v = x86half_h2f(x86half_hget(b, 0, 8))
    return x86half_scalar_f_zerom(k, a, _v)
}
function x86half_mm_maskz_cvt_roundss_sh(k: integer, a: [integer], b: [float], rounding: integer) -> [integer] {
    let _v = x86half_hget(x86half_conv_f2h(b, 1, 1, false, x86half_rc(rounding)), 0, 1)
    return x86half_scalar_bits_zerom(k, a, _v)
}
function x86half_mm_maskz_cvtepi16_ph(k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 8, 8, 16, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm_maskz_cvtepi32_ph(k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 4, 8, 32, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm_maskz_cvtepi64_ph(k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 2, 8, 64, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm_maskz_cvtepu16_ph(k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 8, 8, 16, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm_maskz_cvtepu32_ph(k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 4, 8, 32, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm_maskz_cvtepu64_ph(k: integer, a: [integer]) -> [integer] {
    let _r_cv = x86half_conv_i2h(a, 2, 8, 64, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_cv)
}
function x86half_mm_maskz_cvtne2ps_pbh(k: integer, a: [float], b: [float]) -> [integer] {
    let _r_b2 = x86half_bf16_cvtne2(a, b, 4)
    return arch.r2_zerom_i(k, _r_b2)
}
function x86half_mm_maskz_cvtneps_pbh(k: integer, a: [float]) -> [integer] {
    let _r_bn = x86half_resize_half(x86half_bf16_from_fvec(a, 4, 0), 8)
    return arch.r2_zerom_i(k, _r_bn)
}
function x86half_mm_maskz_cvtpbh_ps(k: integer, a: [integer]) -> [float] {
    let _r_bh = x86half_bf16_to_fvec(a, 8, 4)
    return arch.r2_zerom_f(k, _r_bh)
}
function x86half_mm_maskz_cvtpd_ph(k: integer, a: [float]) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 2, 8, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_fc)
}
function x86half_mm_maskz_cvtph_epi16(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 16, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm_maskz_cvtph_epi32(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 4, 4, 32, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm_maskz_cvtph_epi64(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 2, 2, 64, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm_maskz_cvtph_epu16(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 16, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm_maskz_cvtph_epu32(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 4, 4, 32, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm_maskz_cvtph_epu64(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 2, 2, 64, true, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm_maskz_cvtph_pd(k: integer, a: [integer]) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 8, 2, 2)
    return arch.r2_zerom_f(k, _r_hf)
}
function x86half_mm_maskz_cvtph_ps(k: integer, a: [integer]) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 8, 4, 4)
    return arch.r2_zerom_f(k, _r_hf)
}
function x86half_mm_maskz_cvtps_ph(k: integer, a: [float], imm8: integer) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 4, 8, false, x86half_rc(imm8))
    return arch.r2_zerom_i(k, _r_fc)
}
function x86half_mm_maskz_cvtsd_sh(k: integer, a: [integer], b: [float]) -> [integer] {
    let _v = x86half_hget(x86half_conv_f2h(b, 1, 1, true, x86half_rc(4)), 0, 1)
    return x86half_scalar_bits_zerom(k, a, _v)
}
function x86half_mm_maskz_cvtsh_sd(k: integer, a: [float], b: [integer]) -> [float] {
    let _v = x86half_h2f(x86half_hget(b, 0, 8))
    return x86half_scalar_f_zerom(k, a, _v)
}
function x86half_mm_maskz_cvtsh_ss(k: integer, a: [float], b: [integer]) -> [float] {
    let _v = x86half_h2f(x86half_hget(b, 0, 8))
    return x86half_scalar_f_zerom(k, a, _v)
}
function x86half_mm_maskz_cvtss_sh(k: integer, a: [integer], b: [float]) -> [integer] {
    let _v = x86half_hget(x86half_conv_f2h(b, 1, 1, false, x86half_rc(4)), 0, 1)
    return x86half_scalar_bits_zerom(k, a, _v)
}
function x86half_mm_maskz_cvttph_epi16(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 16, false, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm_maskz_cvttph_epi32(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 4, 4, 32, false, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm_maskz_cvttph_epi64(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 2, 2, 64, false, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm_maskz_cvttph_epu16(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 8, 8, 16, true, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm_maskz_cvttph_epu32(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 4, 4, 32, true, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm_maskz_cvttph_epu64(k: integer, a: [integer]) -> [integer] {
    let _r_hi = x86half_conv_h2i(a, 8, 2, 2, 64, true, 3)
    return arch.r2_zerom_i(k, _r_hi)
}
function x86half_mm_maskz_cvtxph_ps(k: integer, a: [integer]) -> [float] {
    let _r_hf = x86half_conv_h2f(a, 8, 4, 4)
    return arch.r2_zerom_f(k, _r_hf)
}
function x86half_mm_maskz_cvtxps_ph(k: integer, a: [float]) -> [integer] {
    let _r_fc = x86half_conv_f2h(a, 4, 8, false, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_fc)
}
function x86half_mm_maskz_dbsad_epu8(k: integer, a: [integer], b: [integer], imm8: integer) -> [integer] {
    let _r_db = x86half_dbsad_vec(a, b, 16, imm8)
    return arch.r2_zerom_i(k, _r_db)
}
function x86half_mm_maskz_div_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 8, 3, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm_maskz_div_round_sh(k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_zerom_bin(k, a, b, 3, x86half_rc(rounding))
}
function x86half_mm_maskz_div_sh(k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_zerom_bin(k, a, b, 3, x86half_rc(4))
}
function x86half_mm_maskz_dpbf16_ps(k: integer, src: [float], a: [integer], b: [integer]) -> [float] {
    let _r_dp = x86half_bf16_dp(src, a, b, 4, 8)
    return arch.r2_zerom_f(k, _r_dp)
}
function x86half_mm_maskz_fcmadd_pch(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 8, true, true, x86half_rc(4))
    return x86half_czero(k, _r_ca, 8)
}
function x86half_mm_maskz_fcmadd_round_sch(k: integer, a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_ca = x86half_cpair_add(a, b, c, true, true, x86half_rc(rounding))
    return x86half_cpair_zero(k, a, _r_ca)
}
function x86half_mm_maskz_fcmadd_sch(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_ca = x86half_cpair_add(a, b, c, true, true, x86half_rc(4))
    return x86half_cpair_zero(k, a, _r_ca)
}
function x86half_mm_maskz_fcmul_pch(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 8, true, true, x86half_rc(4))
    return x86half_czero(k, _r_cm, 8)
}
function x86half_mm_maskz_fcmul_round_sch(k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_cm = x86half_cpair_mul(a, b, true, true, x86half_rc(rounding))
    return x86half_cpair_zero(k, a, _r_cm)
}
function x86half_mm_maskz_fcmul_sch(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cpair_mul(a, b, true, true, x86half_rc(4))
    return x86half_cpair_zero(k, a, _r_cm)
}
function x86half_mm_maskz_fixupimm_pd(k: integer, a: [float], b: [float], c: [integer], imm8: integer) -> [float] {
    let _r_fx = x86half_fixup_vec_f64(a, b, c, 2, imm8)
    return arch.r2_zerom_f(k, _r_fx)
}
function x86half_mm_maskz_fixupimm_ps(k: integer, a: [float], b: [float], c: [integer], imm8: integer) -> [float] {
    let _r_fx = x86half_fixup_vec_f32(a, b, c, 4, imm8)
    return arch.r2_zerom_f(k, _r_fx)
}
function x86half_mm_maskz_fixupimm_round_sd(k: integer, a: [float], b: [float], c: [integer], imm8: integer, sae: integer) -> [float] {
    return x86half_fixup_sd_zerom(k, a, b, c, imm8)
}
function x86half_mm_maskz_fixupimm_round_ss(k: integer, a: [float], b: [float], c: [integer], imm8: integer, sae: integer) -> [float] {
    return x86half_fixup_ss_zerom(k, a, b, c, imm8)
}
function x86half_mm_maskz_fixupimm_sd(k: integer, a: [float], b: [float], c: [integer], imm8: integer) -> [float] {
    return x86half_fixup_sd_zerom(k, a, b, c, imm8)
}
function x86half_mm_maskz_fixupimm_ss(k: integer, a: [float], b: [float], c: [integer], imm8: integer) -> [float] {
    return x86half_fixup_ss_zerom(k, a, b, c, imm8)
}
function x86half_mm_maskz_fmadd_pch(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_ca = x86half_cadd_vec(a, b, c, 8, false, true, x86half_rc(4))
    return x86half_czero(k, _r_ca, 8)
}
function x86half_mm_maskz_fmadd_ph(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 8, 0, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm_maskz_fmadd_round_sch(k: integer, a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    let _r_ca = x86half_cpair_add(a, b, c, false, true, x86half_rc(rounding))
    return x86half_cpair_zero(k, a, _r_ca)
}
function x86half_mm_maskz_fmadd_round_sh(k: integer, a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_fma_zerom(k, a, b, c, 0, x86half_rc(rounding))
}
function x86half_mm_maskz_fmadd_sch(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_ca = x86half_cpair_add(a, b, c, false, true, x86half_rc(4))
    return x86half_cpair_zero(k, a, _r_ca)
}
function x86half_mm_maskz_fmadd_sh(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_scalar_fma_zerom(k, a, b, c, 0, x86half_rc(4))
}
function x86half_mm_maskz_fmaddsub_ph(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 8, 4, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm_maskz_fmsub_ph(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 8, 1, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm_maskz_fmsub_round_sh(k: integer, a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_fma_zerom(k, a, b, c, 1, x86half_rc(rounding))
}
function x86half_mm_maskz_fmsub_sh(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_scalar_fma_zerom(k, a, b, c, 1, x86half_rc(4))
}
function x86half_mm_maskz_fmsubadd_ph(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 8, 5, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm_maskz_fmul_pch(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 8, false, true, x86half_rc(4))
    return x86half_czero(k, _r_cm, 8)
}
function x86half_mm_maskz_fmul_round_sch(k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_cm = x86half_cpair_mul(a, b, false, true, x86half_rc(rounding))
    return x86half_cpair_zero(k, a, _r_cm)
}
function x86half_mm_maskz_fmul_sch(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cpair_mul(a, b, false, true, x86half_rc(4))
    return x86half_cpair_zero(k, a, _r_cm)
}
function x86half_mm_maskz_fnmadd_ph(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 8, 2, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm_maskz_fnmadd_round_sh(k: integer, a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_fma_zerom(k, a, b, c, 2, x86half_rc(rounding))
}
function x86half_mm_maskz_fnmadd_sh(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_scalar_fma_zerom(k, a, b, c, 2, x86half_rc(4))
}
function x86half_mm_maskz_fnmsub_ph(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    let _r_hf = x86half_hvec_fma(a, b, c, 8, 3, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hf)
}
function x86half_mm_maskz_fnmsub_round_sh(k: integer, a: [integer], b: [integer], c: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_fma_zerom(k, a, b, c, 3, x86half_rc(rounding))
}
function x86half_mm_maskz_fnmsub_sh(k: integer, a: [integer], b: [integer], c: [integer]) -> [integer] {
    return x86half_scalar_fma_zerom(k, a, b, c, 3, x86half_rc(4))
}
function x86half_mm_maskz_getexp_ph(k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 8, 7, x86half_rc(4), 0, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm_maskz_getexp_round_sh(k: integer, a: [integer], b: [integer], sae: integer) -> [integer] {
    return x86half_scalar_unary_zerom(k, a, b, 7, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_maskz_getexp_sh(k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_unary_zerom(k, a, b, 7, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_maskz_getmant_ph(k: integer, a: [integer], norm: integer, sign: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 8, 8, x86half_rc(4), 0, norm, sign)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm_maskz_getmant_round_sh(k: integer, a: [integer], b: [integer], norm: integer, sign: integer, sae: integer) -> [integer] {
    return x86half_scalar_unary_zerom(k, a, b, 8, x86half_rc(4), 0, norm, sign)
}
function x86half_mm_maskz_getmant_sh(k: integer, a: [integer], b: [integer], norm: integer, sign: integer) -> [integer] {
    return x86half_scalar_unary_zerom(k, a, b, 8, x86half_rc(4), 0, norm, sign)
}
function x86half_mm_maskz_gf2p8affine_epi64_epi8(k: integer, x: [integer], a: [integer], b: integer) -> [integer] {
    let _r_gf = x86half_gf2p8_affine(x, a, 16, b, false)
    return arch.r2_zerom_i(k, _r_gf)
}
function x86half_mm_maskz_gf2p8affineinv_epi64_epi8(k: integer, x: [integer], a: [integer], b: integer) -> [integer] {
    let _r_gf = x86half_gf2p8_affine(x, a, 16, b, true)
    return arch.r2_zerom_i(k, _r_gf)
}
function x86half_mm_maskz_load_sh(k: integer, mem: [integer], offset: integer) -> [integer] {
    return arch.r2_zerom_i(k, x86half_hvload_sh(mem, offset))
}
function x86half_mm_maskz_max_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 8, 5, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm_maskz_max_round_sh(k: integer, a: [integer], b: [integer], sae: integer) -> [integer] {
    return x86half_scalar_zerom_bin(k, a, b, 5, x86half_rc(4))
}
function x86half_mm_maskz_max_sh(k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_zerom_bin(k, a, b, 5, x86half_rc(4))
}
function x86half_mm_maskz_min_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 8, 4, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm_maskz_min_round_sh(k: integer, a: [integer], b: [integer], sae: integer) -> [integer] {
    return x86half_scalar_zerom_bin(k, a, b, 4, x86half_rc(4))
}
function x86half_mm_maskz_min_sh(k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_zerom_bin(k, a, b, 4, x86half_rc(4))
}
function x86half_mm_maskz_move_sh(k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_select_zero_lane(k, a, b)
}
function x86half_mm_maskz_mul_pch(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cmul_vec(a, b, 8, false, false, x86half_rc(4))
    return x86half_czero(k, _r_cm, 8)
}
function x86half_mm_maskz_mul_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 8, 2, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm_maskz_mul_round_sch(k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    let _r_cm = x86half_cpair_mul(a, b, false, false, x86half_rc(rounding))
    return x86half_cpair_zero(k, a, _r_cm)
}
function x86half_mm_maskz_mul_round_sh(k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_zerom_bin(k, a, b, 2, x86half_rc(rounding))
}
function x86half_mm_maskz_mul_sch(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_cm = x86half_cpair_mul(a, b, false, false, x86half_rc(4))
    return x86half_cpair_zero(k, a, _r_cm)
}
function x86half_mm_maskz_mul_sh(k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_zerom_bin(k, a, b, 2, x86half_rc(4))
}
function x86half_mm_maskz_rcp_ph(k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 8, 1, x86half_rc(4), 0, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm_maskz_rcp_sh(k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_unary_zerom(k, a, b, 1, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_maskz_reduce_ph(k: integer, a: [integer], imm8: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 8, 6, x86half_rc(imm8), imm8, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm_maskz_reduce_round_sh(k: integer, a: [integer], b: [integer], imm8: integer, sae: integer) -> [integer] {
    return x86half_scalar_unary_zerom(k, a, b, 6, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm_maskz_reduce_sh(k: integer, a: [integer], b: [integer], imm8: integer) -> [integer] {
    return x86half_scalar_unary_zerom(k, a, b, 6, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm_maskz_roundscale_ph(k: integer, a: [integer], imm8: integer) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 8, 5, x86half_rc(imm8), imm8, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm_maskz_roundscale_round_sh(k: integer, a: [integer], b: [integer], imm8: integer, sae: integer) -> [integer] {
    return x86half_scalar_unary_zerom(k, a, b, 5, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm_maskz_roundscale_sh(k: integer, a: [integer], b: [integer], imm8: integer) -> [integer] {
    return x86half_scalar_unary_zerom(k, a, b, 5, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm_maskz_rsqrt_ph(k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 8, 2, x86half_rc(4), 0, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm_maskz_rsqrt_sh(k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_unary_zerom(k, a, b, 2, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_maskz_scalef_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hs = x86half_hvec_scalef(a, b, 8, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hs)
}
function x86half_mm_maskz_scalef_round_sh(k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_scalef_zerom(k, a, b, x86half_rc(rounding))
}
function x86half_mm_maskz_scalef_sh(k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_scalef_zerom(k, a, b, x86half_rc(4))
}
function x86half_mm_maskz_sqrt_ph(k: integer, a: [integer]) -> [integer] {
    let _r_hu = x86half_hvec_un(a, 8, 0, x86half_rc(4), 0, 0, 0)
    return arch.r2_zerom_i(k, _r_hu)
}
function x86half_mm_maskz_sqrt_round_sh(k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_unary_zerom(k, a, b, 0, x86half_rc(rounding), 0, 0, 0)
}
function x86half_mm_maskz_sqrt_sh(k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_unary_zerom(k, a, b, 0, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_maskz_sub_ph(k: integer, a: [integer], b: [integer]) -> [integer] {
    let _r_hb = x86half_hvec_bin(a, b, 8, 1, x86half_rc(4))
    return arch.r2_zerom_i(k, _r_hb)
}
function x86half_mm_maskz_sub_round_sh(k: integer, a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_zerom_bin(k, a, b, 1, x86half_rc(rounding))
}
function x86half_mm_maskz_sub_sh(k: integer, a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_zerom_bin(k, a, b, 1, x86half_rc(4))
}
function x86half_mm_max_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_bin(a, b, 8, 5, x86half_rc(4))
}
function x86half_mm_max_round_sh(a: [integer], b: [integer], sae: integer) -> [integer] {
    return x86half_scalar_merge_bin(a, 1, a, b, 5, x86half_rc(4))
}
function x86half_mm_max_sh(a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_merge_bin(a, 1, a, b, 5, x86half_rc(4))
}
function x86half_mm_mfence() -> unit {
    x86half_fence()
}
function x86half_mm_min_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_bin(a, b, 8, 4, x86half_rc(4))
}
function x86half_mm_min_round_sh(a: [integer], b: [integer], sae: integer) -> [integer] {
    return x86half_scalar_merge_bin(a, 1, a, b, 4, x86half_rc(4))
}
function x86half_mm_min_sh(a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_merge_bin(a, 1, a, b, 4, x86half_rc(4))
}
function x86half_mm_move_sh(a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_select(a, 1, a, b)
}
function x86half_mm_mul_pch(a: [integer], b: [integer]) -> [integer] {
    return x86half_cmul_vec(a, b, 8, false, false, x86half_rc(4))
}
function x86half_mm_mul_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_bin(a, b, 8, 2, x86half_rc(4))
}
function x86half_mm_mul_round_sch(a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_cpair_mul(a, b, false, false, x86half_rc(rounding))
}
function x86half_mm_mul_round_sh(a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_merge_bin(a, 1, a, b, 2, x86half_rc(rounding))
}
function x86half_mm_mul_sch(a: [integer], b: [integer]) -> [integer] {
    return x86half_cpair_mul(a, b, false, false, x86half_rc(4))
}
function x86half_mm_mul_sh(a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_merge_bin(a, 1, a, b, 2, x86half_rc(4))
}
function x86half_mm_permutex2var_ph(a: [integer], idx: [integer], b: [integer]) -> [integer] {
    return x86half_permutex2var(a, idx, b, 8)
}
function x86half_mm_permutexvar_ph(idx: [integer], a: [integer]) -> [integer] {
    return x86half_permutexvar(idx, a, 8)
}
function x86half_mm_rcp_ph(a: [integer]) -> [integer] {
    return x86half_hvec_un(a, 8, 1, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_rcp_sh(a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_unary_merge(a, 1, a, b, 1, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_reduce_add_ph(a: [integer]) -> F16 {
    return x86half_mkf16(x86half_hreduce(a, 8, 0))
}
function x86half_mm_reduce_max_ph(a: [integer]) -> F16 {
    return x86half_mkf16(x86half_hreduce(a, 8, 5))
}
function x86half_mm_reduce_min_ph(a: [integer]) -> F16 {
    return x86half_mkf16(x86half_hreduce(a, 8, 4))
}
function x86half_mm_reduce_mul_ph(a: [integer]) -> F16 {
    return x86half_mkf16(x86half_hreduce(a, 8, 2))
}
function x86half_mm_reduce_ph(a: [integer], imm8: integer) -> [integer] {
    return x86half_hvec_un(a, 8, 6, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm_reduce_round_sh(a: [integer], b: [integer], imm8: integer, sae: integer) -> [integer] {
    return x86half_scalar_unary_merge(a, 1, a, b, 6, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm_reduce_sh(a: [integer], b: [integer], imm8: integer) -> [integer] {
    return x86half_scalar_unary_merge(a, 1, a, b, 6, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm_roundscale_ph(a: [integer], imm8: integer) -> [integer] {
    return x86half_hvec_un(a, 8, 5, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm_roundscale_round_sh(a: [integer], b: [integer], imm8: integer, sae: integer) -> [integer] {
    return x86half_scalar_unary_merge(a, 1, a, b, 5, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm_roundscale_sh(a: [integer], b: [integer], imm8: integer) -> [integer] {
    return x86half_scalar_unary_merge(a, 1, a, b, 5, x86half_rc(imm8), imm8, 0, 0)
}
function x86half_mm_rsqrt_ph(a: [integer]) -> [integer] {
    return x86half_hvec_un(a, 8, 2, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_rsqrt_sh(a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_unary_merge(a, 1, a, b, 2, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_scalef_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_scalef(a, b, 8, x86half_rc(4))
}
function x86half_mm_scalef_round_sh(a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_scalef_merge(a, 1, a, b, x86half_rc(rounding))
}
function x86half_mm_scalef_sh(a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_scalef_merge(a, 1, a, b, x86half_rc(4))
}
function x86half_mm_set1_ph(a: F16) -> [integer] {
    return x86half_hsplat(x86half_f16_bits(a), 8)
}
function x86half_mm_set_ph(e7: F16, e6: F16, e5: F16, e4: F16, e3: F16, e2: F16, e1: F16, e0: F16) -> [integer] {
    return [x86half_f16_bits(e0), x86half_f16_bits(e1), x86half_f16_bits(e2), x86half_f16_bits(e3), x86half_f16_bits(e4), x86half_f16_bits(e5), x86half_f16_bits(e6), x86half_f16_bits(e7)]
}
function x86half_mm_set_sh(a: F16) -> [integer] {
    return x86half_resize_half([x86half_f16_bits(a)], 8)
}
function x86half_mm_setcsr(val: integer) -> unit {
    x86half_setcsr(val)
}
function x86half_mm_setr_ph(e0: F16, e1: F16, e2: F16, e3: F16, e4: F16, e5: F16, e6: F16, e7: F16) -> [integer] {
    return [x86half_f16_bits(e0), x86half_f16_bits(e1), x86half_f16_bits(e2), x86half_f16_bits(e3), x86half_f16_bits(e4), x86half_f16_bits(e5), x86half_f16_bits(e6), x86half_f16_bits(e7)]
}
function x86half_mm_setzero_ph() -> [integer] {
    return x86half_hsplat(0, 8)
}
function x86half_mm_sfence() -> unit {
    x86half_fence()
}
function x86half_mm_sqrt_ph(a: [integer]) -> [integer] {
    return x86half_hvec_un(a, 8, 0, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_sqrt_round_sh(a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_unary_merge(a, 1, a, b, 0, x86half_rc(rounding), 0, 0, 0)
}
function x86half_mm_sqrt_sh(a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_unary_merge(a, 1, a, b, 0, x86half_rc(4), 0, 0, 0)
}
function x86half_mm_store_ph(mutable mem: [integer], offset: integer, a: [integer]) -> unit {
    x86half_hvstore(mem, offset, a, 8)
}
function x86half_mm_store_sh(mutable mem: [integer], offset: integer, a: [integer]) -> unit {
    x86half_hvstore_sh(mem, offset, a)
}
function x86half_mm_storeu_ph(mutable mem: [integer], offset: integer, a: [integer]) -> unit {
    x86half_hvstore(mem, offset, a, 8)
}
function x86half_mm_sub_ph(a: [integer], b: [integer]) -> [integer] {
    return x86half_hvec_bin(a, b, 8, 1, x86half_rc(4))
}
function x86half_mm_sub_round_sh(a: [integer], b: [integer], rounding: integer) -> [integer] {
    return x86half_scalar_merge_bin(a, 1, a, b, 1, x86half_rc(rounding))
}
function x86half_mm_sub_sh(a: [integer], b: [integer]) -> [integer] {
    return x86half_scalar_merge_bin(a, 1, a, b, 1, x86half_rc(4))
}
function x86half_mm_ucomieq_sh(a: [integer], b: [integer]) -> integer {
    return x86half_hvec_cmp(a, b, 1, 0) & 1
}
function x86half_mm_ucomige_sh(a: [integer], b: [integer]) -> integer {
    return x86half_hvec_cmp(a, b, 1, 29) & 1
}
function x86half_mm_ucomigt_sh(a: [integer], b: [integer]) -> integer {
    return x86half_hvec_cmp(a, b, 1, 30) & 1
}
function x86half_mm_ucomile_sh(a: [integer], b: [integer]) -> integer {
    return x86half_hvec_cmp(a, b, 1, 18) & 1
}
function x86half_mm_ucomilt_sh(a: [integer], b: [integer]) -> integer {
    return x86half_hvec_cmp(a, b, 1, 17) & 1
}
function x86half_mm_ucomineq_sh(a: [integer], b: [integer]) -> integer {
    return x86half_hvec_cmp(a, b, 1, 4) & 1
}
function x86half_mm_undefined_ph() -> [integer] {
    return x86half_hsplat(0, 8)
}
function x86half_rdrand16_step(mutable mem: [integer], offset: integer) -> integer {
    return x86half_rand_step(mem, offset, 2, false)
}
function x86half_rdrand32_step(mutable mem: [integer], offset: integer) -> integer {
    return x86half_rand_step(mem, offset, 4, false)
}
function x86half_rdrand64_step(mutable mem: [integer], offset: integer) -> integer {
    return x86half_rand_step(mem, offset, 8, false)
}
function x86half_rdseed16_step(mutable mem: [integer], offset: integer) -> integer {
    return x86half_rand_step(mem, offset, 2, true)
}
function x86half_rdseed32_step(mutable mem: [integer], offset: integer) -> integer {
    return x86half_rand_step(mem, offset, 4, true)
}
function x86half_rdseed64_step(mutable mem: [integer], offset: integer) -> integer {
    return x86half_rand_step(mem, offset, 8, true)
}
function x86half_w_rdtsc() -> integer {
    return x86half_rdtsc()
}
function x86half_tile_cmmimfp16ps(dst: integer, a: integer, b: integer) -> unit {
    x86half_tile_dp_global(dst, a, b, 11)
}
function x86half_tile_cmmrlfp16ps(dst: integer, a: integer, b: integer) -> unit {
    x86half_tile_dp_global(dst, a, b, 10)
}
function x86half_tile_cvtrowd2ps(row: integer, tile: integer) -> [float] {
    return x86half_tile_cvtrowd2ps_global(tile, row)
}
function x86half_tile_cvtrowd2psi(tile: integer, row: integer) -> [float] {
    return x86half_tile_cvtrowd2ps_global(tile, row)
}
function x86half_tile_cvtrowps2bf16h(row: integer, tile: integer) -> [integer] {
    return x86half_tile_cvtrowps2_global(tile, row, 0)
}
function x86half_tile_cvtrowps2bf16hi(tile: integer, row: integer) -> [integer] {
    return x86half_tile_cvtrowps2_global(tile, row, 0)
}
function x86half_tile_cvtrowps2bf16l(row: integer, tile: integer) -> [integer] {
    return x86half_tile_cvtrowps2_global(tile, row, 1)
}
function x86half_tile_cvtrowps2bf16li(tile: integer, row: integer) -> [integer] {
    return x86half_tile_cvtrowps2_global(tile, row, 1)
}
function x86half_tile_cvtrowps2phh(row: integer, tile: integer) -> [integer] {
    return x86half_tile_cvtrowps2_global(tile, row, 2)
}
function x86half_tile_cvtrowps2phhi(tile: integer, row: integer) -> [integer] {
    return x86half_tile_cvtrowps2_global(tile, row, 2)
}
function x86half_tile_cvtrowps2phl(row: integer, tile: integer) -> [integer] {
    return x86half_tile_cvtrowps2_global(tile, row, 3)
}
function x86half_tile_cvtrowps2phli(tile: integer, row: integer) -> [integer] {
    return x86half_tile_cvtrowps2_global(tile, row, 3)
}
function x86half_tile_dpbf16ps(dst: integer, a: integer, b: integer) -> unit {
    x86half_tile_dp_global(dst, a, b, 0)
}
function x86half_tile_dpbf8ps(dst: integer, a: integer, b: integer) -> unit {
    x86half_tile_dp_global(dst, a, b, 6)
}
function x86half_tile_dpbhf8ps(dst: integer, a: integer, b: integer) -> unit {
    x86half_tile_dp_global(dst, a, b, 8)
}
function x86half_tile_dpbssd(dst: integer, a: integer, b: integer) -> unit {
    x86half_tile_dp_global(dst, a, b, 2)
}
function x86half_tile_dpbsud(dst: integer, a: integer, b: integer) -> unit {
    x86half_tile_dp_global(dst, a, b, 3)
}
function x86half_tile_dpbusd(dst: integer, a: integer, b: integer) -> unit {
    x86half_tile_dp_global(dst, a, b, 4)
}
function x86half_tile_dpbuud(dst: integer, a: integer, b: integer) -> unit {
    x86half_tile_dp_global(dst, a, b, 5)
}
function x86half_tile_dpfp16ps(dst: integer, a: integer, b: integer) -> unit {
    x86half_tile_dp_global(dst, a, b, 1)
}
function x86half_tile_dphbf8ps(dst: integer, a: integer, b: integer) -> unit {
    x86half_tile_dp_global(dst, a, b, 9)
}
function x86half_tile_dphf8ps(dst: integer, a: integer, b: integer) -> unit {
    x86half_tile_dp_global(dst, a, b, 7)
}
function x86half_tile_loadconfig(mem: [integer], offset: integer) -> unit {
    x86half_tile_set_cfg_from_mem(mem, offset)
}
function x86half_tile_loadd(mem: [integer], offset: integer, stride: integer, dst: integer) -> unit {
    x86half_tile_load_global(dst, mem, offset, stride)
}
function x86half_tile_loaddrs(mem: [integer], offset: integer, stride: integer, dst: integer) -> unit {
    x86half_tile_load_global(dst, mem, offset, stride)
}
function x86half_tile_movrow(row: integer, tile: integer) -> [integer] {
    return x86half_tile_movrow_global(tile, row)
}
function x86half_tile_movrowi(tile: integer, row: integer) -> [integer] {
    return x86half_tile_movrow_global(tile, row)
}
function x86half_tile_release() -> unit {
    x86half_tile_release_global()
}
function x86half_tile_storeconfig(mutable mem: [integer], offset: integer) -> unit {
    x86half_tile_get_cfg_to_mem(mem, offset)
}
function x86half_tile_stored(mutable mem: [integer], offset: integer, stride: integer, dst: integer) -> unit {
    x86half_tile_store_global(dst, mem, offset, stride)
}
function x86half_tile_stream_loadd(mem: [integer], offset: integer, stride: integer, dst: integer) -> unit {
    x86half_tile_load_global(dst, mem, offset, stride)
}
function x86half_tile_stream_loaddrs(mem: [integer], offset: integer, stride: integer, dst: integer) -> unit {
    x86half_tile_load_global(dst, mem, offset, stride)
}
function x86half_tile_zero(dst: integer) -> unit {
    x86half_tile_zero_global(dst)
}
function x86half_w_xabort(imm8: integer) -> unit {
    x86half_xabort(imm8)
}
function x86half_w_xabort_code(status: integer) -> integer {
    return x86half_xabort_code(status)
}
function x86half_w_xbegin() -> integer {
    return x86half_xbegin()
}
function x86half_w_xend() -> unit {
    x86half_xend()
}
function x86half_xgetbv(xcr_no: integer) -> integer {
    return x86half_xgetbv_state(xcr_no)
}
function x86half_xrstor(mem: [integer], offset: integer, rs_mask: integer) -> unit {
    x86half_xrstor_state(mem, offset, rs_mask, false, 0)
}
function x86half_xrstor64(mem: [integer], offset: integer, rs_mask: integer) -> unit {
    x86half_xrstor_state(mem, offset, rs_mask, true, 0)
}
function x86half_xrstors(mem: [integer], offset: integer, rs_mask: integer) -> unit {
    x86half_xrstor_state(mem, offset, rs_mask, false, 1)
}
function x86half_xrstors64(mem: [integer], offset: integer, rs_mask: integer) -> unit {
    x86half_xrstor_state(mem, offset, rs_mask, true, 1)
}
function x86half_xsave(mutable mem: [integer], offset: integer, save_mask: integer) -> unit {
    x86half_xsave_state(mem, offset, save_mask, false, 0)
}
function x86half_xsave64(mutable mem: [integer], offset: integer, save_mask: integer) -> unit {
    x86half_xsave_state(mem, offset, save_mask, true, 0)
}
function x86half_xsavec(mutable mem: [integer], offset: integer, save_mask: integer) -> unit {
    x86half_xsave_state(mem, offset, save_mask, false, 2)
}
function x86half_xsavec64(mutable mem: [integer], offset: integer, save_mask: integer) -> unit {
    x86half_xsave_state(mem, offset, save_mask, true, 2)
}
function x86half_xsaveopt(mutable mem: [integer], offset: integer, save_mask: integer) -> unit {
    x86half_xsave_state(mem, offset, save_mask, false, 1)
}
function x86half_xsaveopt64(mutable mem: [integer], offset: integer, save_mask: integer) -> unit {
    x86half_xsave_state(mem, offset, save_mask, true, 1)
}
function x86half_xsaves(mutable mem: [integer], offset: integer, save_mask: integer) -> unit {
    x86half_xsave_state(mem, offset, save_mask, false, 3)
}
function x86half_xsaves64(mutable mem: [integer], offset: integer, save_mask: integer) -> unit {
    x86half_xsave_state(mem, offset, save_mask, true, 3)
}
function x86half_xsetbv(a: integer, val: integer) -> unit {
    x86half_xsetbv_state(a, val)
}
function x86half_w_xtest() -> integer {
    return x86half_xtest()
}
function x86half_w_cmpxchg16b(mutable mem: [integer], offset: integer, old: Int128, new: Int128, success: integer, failure: integer) -> Int128 {
    return x86half_cmpxchg16b(mem, offset, old, new, success, failure)
}
