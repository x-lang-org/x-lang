// X standard library: remaining std.hash algorithms and helpers (module zhashalg)
// 64-bit hash values are returned as signed 64-bit bit patterns.

module zhashalg

import bytes
import hash
import math

record ZigHashCrcGeneric {
    crc: integer,
    poly: integer,
    initial: integer,
    xor_out: integer,
    reflect_input: boolean,
    reflect_output: boolean,
}

record ZigHashWeakPair {
    first: integer,
    second: integer,
}

function zhashalg_u64(value: integer) -> integer { return value }

function zhashalg_adler32_permute(state: integer, input: Bytes) -> integer {
    let mutable s1 = state & 65535
    let mutable s2 = (state >> 16) & 65535
    let count = bytes.length(input)
    let mutable i = 0
    while i < count {
        when bytes.get(input, i) is {
            Option.some(value: b) => {
                s1 = (s1 + b) % 65521
                s2 = (s2 + s1) % 65521
            }
            Option.none => { let ignored = 0 }
        }
        i = i + 1
    }
    return (s2 << 16) | s1
}
function zhashalg_adler32_update(state: integer, input: Bytes) -> integer {
    return zhashalg_adler32_permute(state, input)
}

function zhashalg_crc_generic_init(poly: integer, initial: integer, reflect_input: boolean, reflect_output: boolean, xor_out: integer) -> ZigHashCrcGeneric {
    return ZigHashCrcGeneric(crc: initial, poly: poly, initial: initial, xor_out: xor_out, reflect_input: reflect_input, reflect_output: reflect_output)
}
function zhashalg_reverse32(value: integer) -> integer {
    let mutable v = value & 4294967295
    let mutable out = 0
    let mutable i = 0
    while i < 32 {
        out = ((out << 1) | (v & 1)) & 4294967295
        v = hash.shift_right_logical(v, 1)
        i = i + 1
    }
    return out & 4294967295
}
function zhashalg_crc_generic_update(state: ZigHashCrcGeneric, input: Bytes) -> ZigHashCrcGeneric {
    let mutable crc = state.crc
    let reflect_in = state.reflect_input
    let mutable poly = state.poly
    if not reflect_in then { poly = zhashalg_reverse32(poly) }
    let count = bytes.length(input)
    let mutable i = 0
    while i < count {
        when bytes.get(input, i) is {
            Option.some(value: b) => {
                if reflect_in then {
                    crc = crc ^ b
                    let mutable bit = 0
                    while bit < 8 {
                        if (crc & 1) != 0 then { crc = hash.shift_right_logical(crc, 1) ^ poly }
                        else { crc = hash.shift_right_logical(crc, 1) }
                        bit = bit + 1
                    }
                } else {
                    crc = (crc & 4294967295) ^ ((b & 255) << 24)
                    let mutable bit = 0
                    while bit < 8 {
                        if (crc & 2147483648) != 0 then { crc = ((crc << 1) & 4294967295) ^ poly }
                        else { crc = (crc << 1) & 4294967295 }
                        bit = bit + 1
                    }
                }
            }
            Option.none => { let ignored = 0 }
        }
        i = i + 1
    }
    return ZigHashCrcGeneric(crc: crc, poly: state.poly, initial: state.initial, xor_out: state.xor_out, reflect_input: state.reflect_input, reflect_output: state.reflect_output)
}
function zhashalg_crc_generic_final(state: ZigHashCrcGeneric) -> integer {
    let mutable crc = state.crc
    if state.reflect_input != state.reflect_output then {
        crc = zhashalg_reverse32(crc)
    }
    return crc ^ state.xor_out
}

function zhashalg_hash_int(value: integer) -> integer {
    let c: integer = -4710160504952957587
    let mutable x = value
    x = math.wrapping_mul(x ^ hash.shift_right_logical(x, 32), c)
    x = math.wrapping_mul(x ^ hash.shift_right_logical(x, 29), c)
    x = math.wrapping_mul(x ^ hash.shift_right_logical(x, 32), c)
    return x ^ hash.shift_right_logical(x, 29)
}

function zhashalg_fetch32(data: Bytes, offset: integer) -> integer {
    let mutable v = 0
    let mutable i = 0
    while i < 4 {
        when bytes.get(data, offset + i) is {
            Option.some(value: b) => { v = v | math.wrapping_shl(b, 8 * i) }
            Option.none => { let ignored = 0 }
        }
        i = i + 1
    }
    return v
}
function zhashalg_fetch64(data: Bytes, offset: integer) -> integer {
    let mutable mut_lo = zhashalg_fetch32(data, offset)
    let mutable mut_hi = zhashalg_fetch32(data, offset + 4)
    return math.wrapping_add(mut_lo, math.wrapping_shl(mut_hi, 32))
}
function zhashalg_rotr64(x: integer, r: integer) -> integer {
    if r <= 0 then { return x }
    return hash.shift_right_logical(x, r) | math.wrapping_shl(x, 64 - r)
}
function zhashalg_bswap64(x: integer) -> integer {
    let mutable r = 0
    let mutable i = 0
    while i < 8 {
        let b = hash.shift_right_logical(x, 8 * i) & 255
        r = r | math.wrapping_shl(b, 8 * (7 - i))
        i = i + 1
    }
    return r
}

function zhashalg_murmur2_64_hash_with_seed(data: Bytes, seed: integer) -> integer {
    let m = -4132994306676758123
    let count = bytes.length(data)
    let mutable h1 = seed ^ math.wrapping_mul(count, m)
    let blocks = count / 8
    let mutable bi = 0
    while bi < blocks {
        let mutable k1 = zhashalg_fetch64(data, bi * 8)
        k1 = math.wrapping_mul(k1, m)
        k1 = k1 ^ hash.shift_right_logical(k1, 47)
        k1 = math.wrapping_mul(k1, m)
        h1 = h1 ^ k1
        h1 = math.wrapping_mul(h1, m)
        bi = bi + 1
    }
    let offset = blocks * 8
    let rest = count - offset
    if rest > 0 then {
        let mutable k1 = 0
        let mutable j = 0
        while j < rest {
            when bytes.get(data, offset + j) is {
                Option.some(value: b) => { k1 = k1 | math.wrapping_shl(b, 8 * j) }
                Option.none => { let ignored = 0 }
            }
            j = j + 1
        }
        h1 = h1 ^ k1
        h1 = math.wrapping_mul(h1, m)
    }
    h1 = h1 ^ hash.shift_right_logical(h1, 47)
    h1 = math.wrapping_mul(h1, m)
    h1 = h1 ^ hash.shift_right_logical(h1, 47)
    return h1
}
function zhashalg_murmur2_64_hash(data: Bytes) -> integer {
    return zhashalg_murmur2_64_hash_with_seed(data, 3339675911)
}
function zhashalg_murmur2_64_hash_uint32_with_seed(v: integer, seed: integer) -> integer {
    let m = -4132994306676758123
    let mutable mut_h1 = seed ^ math.wrapping_mul(4, m)
    let mutable mut_k1 = v
    let mutable h1 = mut_h1
    let mutable k1 = mut_k1
    h1 = h1 ^ k1
    h1 = math.wrapping_mul(h1, m)
    h1 = h1 ^ hash.shift_right_logical(h1, 47)
    h1 = math.wrapping_mul(h1, m)
    h1 = h1 ^ hash.shift_right_logical(h1, 47)
    return h1
}
function zhashalg_murmur2_64_hash_uint32(v: integer) -> integer {
    return zhashalg_murmur2_64_hash_uint32_with_seed(v, 3339675911)
}
function zhashalg_murmur2_64_hash_uint64_with_seed(v: integer, seed: integer) -> integer {
    let m = -4132994306676758123
    let mutable h1 = seed ^ math.wrapping_mul(8, m)
    let mutable k1 = math.wrapping_mul(v, m)
    k1 = k1 ^ hash.shift_right_logical(k1, 47)
    k1 = math.wrapping_mul(k1, m)
    h1 = h1 ^ k1
    h1 = math.wrapping_mul(h1, m)
    h1 = h1 ^ hash.shift_right_logical(h1, 47)
    h1 = math.wrapping_mul(h1, m)
    h1 = h1 ^ hash.shift_right_logical(h1, 47)
    return h1
}
function zhashalg_murmur2_64_hash_uint64(v: integer) -> integer {
    return zhashalg_murmur2_64_hash_uint64_with_seed(v, 3339675911)
}

// CityHash64 implementation matching Zig std.hash.cityhash.CityHash64.
function zhashalg_city_shiftmix(v: integer) -> integer {
    return v ^ hash.shift_right_logical(v, 47)
}
function zhashalg_city_hash_len_16_mul(low: integer, high: integer, mul: integer) -> integer {
    let mutable a = math.wrapping_mul(low ^ high, mul)
    a = a ^ hash.shift_right_logical(a, 47)
    let mutable b = math.wrapping_mul(high ^ a, mul)
    b = b ^ hash.shift_right_logical(b, 47)
    b = math.wrapping_mul(b, mul)
    return b
}
function zhashalg_city_hash_len_16(u: integer, v: integer) -> integer {
    return zhashalg_city_hash_len_16_mul(u, v, -7070675565921424023)
}
function zhashalg_city_hash_len_0_to_16(data: Bytes, offset: integer, length: integer) -> integer {
    let k0 = -4348849565147123417
    let k1 = -5435081209227447693
    let k2 = -7286425919675154353
    if length >= 8 then {
        let mul = math.wrapping_add(k2, math.wrapping_mul(length, 2))
        let a = math.wrapping_add(zhashalg_fetch64(data, offset), k2)
        let b = zhashalg_fetch64(data, offset + length - 8)
        let c = math.wrapping_add(math.wrapping_mul(zhashalg_rotr64(b, 37), mul), a)
        let d = math.wrapping_mul(math.wrapping_add(zhashalg_rotr64(a, 25), b), mul)
        return zhashalg_city_hash_len_16_mul(c, d, mul)
    }
    if length >= 4 then {
        let mul = math.wrapping_add(k2, math.wrapping_mul(length, 2))
        let a = zhashalg_fetch32(data, offset)
        return zhashalg_city_hash_len_16_mul(math.wrapping_add(length, math.wrapping_shl(a, 3)), zhashalg_fetch32(data, offset + length - 4), mul)
    }
    if length > 0 then {
        let mutable mut_a = 0
        let mutable mut_b = 0
        let mutable mut_c = 0
        when bytes.get(data, offset) is {
            Option.some(value: b0) => { mut_a = b0 }
            Option.none => { let ignored = 0 }
        }
        when bytes.get(data, offset + (length >> 1)) is {
            Option.some(value: b1) => { mut_b = b1 }
            Option.none => { let ignored = 0 }
        }
        when bytes.get(data, offset + length - 1) is {
            Option.some(value: b2) => { mut_c = b2 }
            Option.none => { let ignored = 0 }
        }
        let y = math.wrapping_add(mut_a, math.wrapping_shl(mut_b, 8))
        let z = math.wrapping_add(length, math.wrapping_shl(mut_c, 2))
        let part = math.wrapping_mul(y, k2) ^ math.wrapping_mul(z, k0)
        return math.wrapping_mul(zhashalg_city_shiftmix(part), k2)
    }
    return k2
}
function zhashalg_city_hash_len_17_to_32(data: Bytes, offset: integer, length: integer) -> integer {
    let k0 = -4348849565147123417
    let k1 = -5435081209227447693
    let k2 = -7286425919675154353
    let mul = math.wrapping_add(k2, math.wrapping_mul(length, 2))
    let a = math.wrapping_mul(zhashalg_fetch64(data, offset), k1)
    let b = zhashalg_fetch64(data, offset + 8)
    let c = math.wrapping_mul(zhashalg_fetch64(data, offset + length - 8), mul)
    let d = math.wrapping_mul(zhashalg_fetch64(data, offset + length - 16), k2)
    let low = math.wrapping_add(math.wrapping_add(zhashalg_rotr64(math.wrapping_add(a, b), 43), zhashalg_rotr64(c, 30)), d)
    let high = math.wrapping_add(math.wrapping_add(a, zhashalg_rotr64(math.wrapping_add(b, k2), 18)), c)
    return zhashalg_city_hash_len_16_mul(low, high, mul)
}
function zhashalg_city_hash_len_33_to_64(data: Bytes, offset: integer, length: integer) -> integer {
    let k0 = -4348849565147123417
    let k1 = -5435081209227447693
    let k2 = -7286425919675154353
    let mul = math.wrapping_add(k2, math.wrapping_mul(length, 2))
    let a = math.wrapping_mul(zhashalg_fetch64(data, offset), k2)
    let b = zhashalg_fetch64(data, offset + 8)
    let c = zhashalg_fetch64(data, offset + length - 24)
    let d = zhashalg_fetch64(data, offset + length - 32)
    let e = math.wrapping_mul(zhashalg_fetch64(data, offset + 16), k2)
    let f = math.wrapping_mul(zhashalg_fetch64(data, offset + 24), 9)
    let g = zhashalg_fetch64(data, offset + length - 8)
    let h = math.wrapping_mul(zhashalg_fetch64(data, offset + length - 16), mul)
    let u = math.wrapping_add(zhashalg_rotr64(math.wrapping_add(a, g), 43), math.wrapping_mul(math.wrapping_add(zhashalg_rotr64(b, 30), c), 9))
    let v = math.wrapping_add(math.wrapping_add(math.wrapping_add(a, g) ^ d, f), 1)
    let w = math.wrapping_add(zhashalg_bswap64(math.wrapping_mul(math.wrapping_add(u, v), mul)), h)
    let x = math.wrapping_add(zhashalg_rotr64(math.wrapping_add(e, f), 42), c)
    let y = math.wrapping_mul(math.wrapping_add(zhashalg_bswap64(math.wrapping_mul(math.wrapping_add(v, w), mul)), g), mul)
    let z = math.wrapping_add(math.wrapping_add(e, f), c)
    let a1 = math.wrapping_add(zhashalg_bswap64(math.wrapping_add(math.wrapping_add(math.wrapping_mul(math.wrapping_add(x, z), mul), y), 0)), b)
    let b1 = math.wrapping_mul(zhashalg_city_shiftmix(math.wrapping_add(math.wrapping_add(math.wrapping_mul(math.wrapping_add(z, a1), mul), d), h)), mul)
    return math.wrapping_add(b1, x)
}
function zhashalg_city_weak_hash(w: integer, x: integer, y: integer, z: integer, a: integer, b: integer) -> ZigHashWeakPair {
    let mutable a1 = a
    let mutable b1 = b
    a1 = math.wrapping_add(a1, w)
    b1 = zhashalg_rotr64(math.wrapping_add(math.wrapping_add(b1, a1), z), 21)
    let c = a1
    a1 = math.wrapping_add(math.wrapping_add(a1, x), y)
    b1 = math.wrapping_add(b1, zhashalg_rotr64(a1, 44))
    return ZigHashWeakPair(first: math.wrapping_add(a1, z), second: math.wrapping_add(b1, c))
}
function zhashalg_city_weak_hash_at(data: Bytes, offset: integer, a: integer, b: integer) -> ZigHashWeakPair {
    return zhashalg_city_weak_hash(zhashalg_fetch64(data, offset), zhashalg_fetch64(data, offset + 8), zhashalg_fetch64(data, offset + 16), zhashalg_fetch64(data, offset + 24), a, b)
}
function zhashalg_cityhash64_hash(data: Bytes) -> integer {
    let k0 = -4348849565147123417
    let k1 = -5435081209227447693
    let k2 = -7286425919675154353
    let count = bytes.length(data)
    if count <= 32 then {
        if count <= 16 then { return zhashalg_city_hash_len_0_to_16(data, 0, count) }
        return zhashalg_city_hash_len_17_to_32(data, 0, count)
    }
    if count <= 64 then { return zhashalg_city_hash_len_33_to_64(data, 0, count) }
    let mutable len = count
    let mutable mut_x = zhashalg_fetch64(data, count - 40)
    let mutable mut_y = math.wrapping_add(zhashalg_fetch64(data, count - 16), zhashalg_fetch64(data, count - 56))
    let mutable mut_z = zhashalg_city_hash_len_16(math.wrapping_add(zhashalg_fetch64(data, count - 48), len), zhashalg_fetch64(data, count - 24))
    let mutable mut_v = zhashalg_city_weak_hash_at(data, count - 64, len, mut_z)
    let mutable mut_w = zhashalg_city_weak_hash_at(data, count - 32, math.wrapping_add(mut_y, k1), mut_x)
    let mutable mut_x2 = math.wrapping_add(math.wrapping_mul(mut_x, k1), zhashalg_fetch64(data, 0))
    len = (len - 1) & (-64)
    let mutable ptr = 0
    let mutable x = mut_x2
    let mutable y = mut_y
    let mutable z = mut_z
    let mutable v = mut_v
    let mutable w = mut_w
    let mutable mut_loop = true
    while mut_loop {
        x = math.wrapping_mul(zhashalg_rotr64(math.wrapping_add(math.wrapping_add(x, y), math.wrapping_add(v.first, zhashalg_fetch64(data, ptr + 8))), 37), k1)
        y = math.wrapping_mul(zhashalg_rotr64(math.wrapping_add(math.wrapping_add(y, v.second), zhashalg_fetch64(data, ptr + 48)), 42), k1)
        x = x ^ w.second
        y = math.wrapping_add(y, math.wrapping_add(v.first, zhashalg_fetch64(data, ptr + 40)))
        z = math.wrapping_mul(zhashalg_rotr64(math.wrapping_add(z, w.first), 33), k1)
        v = zhashalg_city_weak_hash_at(data, ptr, math.wrapping_mul(v.second, k1), math.wrapping_add(x, w.first))
        w = zhashalg_city_weak_hash_at(data, ptr + 32, math.wrapping_add(z, w.second), math.wrapping_add(y, zhashalg_fetch64(data, ptr + 16)))
        let t = z
        z = x
        x = t
        ptr = ptr + 64
        len = len - 64
        if len == 0 then { mut_loop = false }
    }
    let left = math.wrapping_add(math.wrapping_add(zhashalg_city_hash_len_16(v.first, w.first), math.wrapping_mul(zhashalg_city_shiftmix(y), k1)), z)
    let right = math.wrapping_add(zhashalg_city_hash_len_16(v.second, w.second), x)
    return zhashalg_city_hash_len_16(left, right)
}
function zhashalg_cityhash64_hash_with_seeds(data: Bytes, seed0: integer, seed1: integer) -> integer {
    return zhashalg_city_hash_len_16(math.wrapping_sub(zhashalg_cityhash64_hash(data), seed0), seed1)
}
function zhashalg_cityhash64_hash_with_seed(data: Bytes, seed: integer) -> integer {
    return zhashalg_cityhash64_hash_with_seeds(data, -7286425919675154353, seed)
}
