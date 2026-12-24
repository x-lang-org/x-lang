// FNV-1 and FNV-1a hash helpers (Go hash/fnv) for 32, 64 and 128 bit variants.
// 64-bit results are returned as signed two's-complement bit patterns; 128-bit
// variants return the FNV-1/FNV-1a low and high 64-bit halves as an integer
// record.

module fnv

import bytes
import math

constant FNV_OFFSET_32 = 2166136261
// FNV-1 64-bit offset basis 0xcbf29ce484222325 as a signed 64-bit pattern.
constant FNV_OFFSET_64 = -3750763034362895579
constant FNV_PRIME_32 = 16777619
constant FNV_PRIME_64 = 1099511628211

record Fnv128 {
    hi: integer,
    lo: integer,
}

function fnv_new_32() -> integer { return FNV_OFFSET_32 }
function fnv_new_32a() -> integer { return FNV_OFFSET_32 }
function fnv_new_64() -> integer { return FNV_OFFSET_64 }
function fnv_new_64a() -> integer { return FNV_OFFSET_64 }
function fnv_new_128() -> Fnv128 { return Fnv128(hi: 7809847782465536322, lo: 7113472399480571277) }
function fnv_new_128a() -> Fnv128 { return Fnv128(hi: 7809847782465536322, lo: 7113472399480571277) }

function fnv_write(mutable state: integer, data: Bytes, bits: integer, variant_a: boolean) -> integer {
    let mutable value = state
    let mutable prime = FNV_PRIME_64
    if bits == 32 then { prime = FNV_PRIME_32 }
    let count = bytes.length(data)
    let mutable i = 0
    while i < count {
        let b = _runtime_bytes_get(data, i) & 255
        if bits == 32 then {
            if variant_a then {
                value = ((value ^ b) * prime) & 4294967295
            } else {
                value = ((value * prime) & 4294967295) ^ b
            }
        } else {
            if variant_a then {
                value = math.wrapping_mul(value ^ b, prime)
            } else {
                value = math.wrapping_mul(value, prime) ^ b
            }
        }
        i += 1
    }
    state = value
    return value
}

// Multiply the 128-bit value (hi:lo) by 2^88 + 315 modulo 2^128.
// All arithmetic is done on 16-bit limbs to keep products exact in 64-bit
// signed integers.
function fnv_mul_128(state_hi: integer, state_lo: integer) -> Fnv128 {
    let hi = state_hi
    let lo = state_lo
    // lo * 315 as 112-bit (limbs 0..6) plus lo << 88 and hi * 315 << 64.
    let mutable result: [integer] = []
    let mutable k = 0
    while k < 8 {
        result.push(0)
        k += 1
    }
    let p_lo = 315
    let lo_l0 = lo & 65535
    let lo_l1 = (lo >> 16) & 65535
    let lo_l2 = (lo >> 32) & 65535
    let lo_l3 = (lo >> 48) & 65535
    // lo * 315 into limbs 0..4
    let t0 = lo_l0 * p_lo
    let t1 = lo_l1 * p_lo + (t0 >> 16)
    let t2 = lo_l2 * p_lo + (t1 >> 16)
    let t3 = lo_l3 * p_lo + (t2 >> 16)
    result[0] = t0 & 65535
    result[1] = t1 & 65535
    result[2] = t2 & 65535
    result[3] = t3 & 65535
    result[4] = t3 >> 16
    // lo << 88: bits 88..127 = lo bits 0..39 shifted to position 5.5 limbs
    // (88 = 5*16 + 8): add (lo & 0xffffffffff) << 8 to limbs 5..9
    let shift = (lo & 1099511627775) << 8
    let s0 = shift & 65535
    let s1 = (shift >> 16) & 65535
    let s2 = (shift >> 32) & 65535
    let s3 = (shift >> 48) & 65535
    let n0 = result[5] + s0
    result[5] = n0 & 65535
    let c0 = n0 >> 16
    let n1 = result[6] + s1 + c0
    result[6] = n1 & 65535
    let c1 = n1 >> 16
    let n2 = result[7] + s2 + c1
    result[7] = n2 & 65535
    // hi * 315 << 64: hi has 4 limbs, *315 => 5 limbs at positions 4..8,
    // only positions 4..7 matter (mod 2^128).
    let hi_l0 = hi & 65535
    let hi_l1 = (hi >> 16) & 65535
    let hi_l2 = (hi >> 32) & 65535
    let hi_l3 = (hi >> 48) & 65535
    let h0 = hi_l0 * p_lo
    let h1 = hi_l1 * p_lo + (h0 >> 16)
    let h2 = hi_l2 * p_lo + (h1 >> 16)
    let h3 = hi_l3 * p_lo + (h2 >> 16)
    let q0 = result[4] + (h0 & 65535)
    result[4] = q0 & 65535
    let d0 = q0 >> 16
    let q1 = result[5] + (h1 & 65535) + d0
    result[5] = q1 & 65535
    let d1 = q1 >> 16
    let q2 = result[6] + (h2 & 65535) + d1
    result[6] = q2 & 65535
    let d2 = q2 >> 16
    let q3 = result[7] + (h3 & 65535) + d2
    result[7] = q3 & 65535
    let new_lo = result[0] | (result[1] << 16) | (result[2] << 32) | (result[3] << 48)
    let new_hi = result[4] | (result[5] << 16) | (result[6] << 32) | (result[7] << 48)
    return Fnv128(hi: new_hi, lo: new_lo)
}

function fnv_write_128(mutable state: Fnv128, data: Bytes, variant_a: boolean) -> Fnv128 {
    let mutable hi = state.hi
    let mutable lo = state.lo
    let count = bytes.length(data)
    let mutable i = 0
    while i < count {
        let b = _runtime_bytes_get(data, i) & 255
        if variant_a then {
            lo = lo ^ b
        }
        let product = fnv_mul_128(hi, lo)
        hi = product.hi
        lo = product.lo
        if not variant_a then {
            lo = lo ^ b
        }
        i += 1
    }
    state.hi = hi
    state.lo = lo
    return state
}

function fnv_hash32(data: Bytes) -> integer {
    return fnv_write(FNV_OFFSET_32, data, 32, false) & 4294967295
}

function fnv_hash32a(data: Bytes) -> integer {
    return fnv_write(FNV_OFFSET_32, data, 32, true) & 4294967295
}

function fnv_hash64(data: Bytes) -> integer {
    return fnv_write(FNV_OFFSET_64, data, 64, false)
}

function fnv_hash64a(data: Bytes) -> integer {
    return fnv_write(FNV_OFFSET_64, data, 64, true)
}

function fnv_hash128(data: Bytes) -> Fnv128 {
    let mutable state = fnv_new_128()
    return fnv_write_128(state, data, false)
}

function fnv_hash128a(data: Bytes) -> Fnv128 {
    let mutable state = fnv_new_128a()
    return fnv_write_128(state, data, true)
}
