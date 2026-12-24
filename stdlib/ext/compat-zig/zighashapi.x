// X standard library compatibility layer: Zig hash helpers (module zighashapi)
//
// Incremental Adler-32 and MurmurHash2 64-bit implementations, plus integer
// hashing built on X's existing hashx module.

module zighashapi

import bytes
import math
import hashx

function zighashapi_adler_update(state: integer, data: Bytes) -> integer {
    let mutable a = state & 65535
    if a == 0 and state == 0 then { a = 1 }
    let mutable b = (state >> 16) & 65535
    let mutable i = 0
    while i < bytes.length(data) {
        let item = bytes.get(data, i)
        let mutable value = 0
        when item is {
            Option.some(value: v) => { value = v }
            Option.none => { value = 0 }
        }
        a = (a + value) % 65521
        b = (b + a) % 65521
        i = i + 1
    }
    return (b << 16) | a
}

function zighashapi_shr_logical64(value: integer, bits: integer) -> integer {
    if bits <= 0 then { return value }
    if bits >= 64 then { return 0 }
    let mask = (1 << (64 - bits)) - 1
    return (value >> bits) & mask
}

function zighashapi_load_u64_le(data: Bytes, offset: integer) -> integer {
    let mutable value = 0
    let mutable i = 0
    while i < 8 {
        let item = bytes.get(data, offset + i)
        let mutable byte_value = 0
        when item is {
            Option.some(value: v) => { byte_value = v }
            Option.none => { byte_value = 0 }
        }
        value = math_wrapping_add(value, math_wrapping_mul(byte_value, 1 << (8 * i)))
        i = i + 1
    }
    return value
}

function zighashapi_murmur2_64(data: Bytes, seed: integer = 3339675911) -> integer {
    let m: integer = -4132994306676758123
    let r: integer = 47
    let length = bytes.length(data)
    let mutable h = math_wrapping_mul(seed, 1)
    h = h ^ math_wrapping_mul(length, m)
    let blocks = length / 8
    let mutable i = 0
    while i < blocks {
        let mutable k = zighashapi_load_u64_le(data, i * 8)
        k = math_wrapping_mul(k, m)
        k = k ^ zighashapi_shr_logical64(k, r)
        k = math_wrapping_mul(k, m)
        h = h ^ k
        h = math_wrapping_mul(h, m)
        i = i + 1
    }
    let tail_start = blocks * 8
    let mutable tail = 0
    let mutable j = length - 1
    while j >= tail_start {
        let item = bytes.get(data, j)
        let mutable byte_value = 0
        when item is {
            Option.some(value: v) => { byte_value = v }
            Option.none => { byte_value = 0 }
        }
        tail = tail ^ math_wrapping_mul(byte_value, 1 << (8 * (j - tail_start)))
        j = j - 1
    }
    if length > tail_start then {
        h = h ^ tail
        h = math_wrapping_mul(h, m)
    }
    h = h ^ zighashapi_shr_logical64(h, r)
    h = math_wrapping_mul(h, m)
    h = h ^ zighashapi_shr_logical64(h, r)
    return h
}

function zighashapi_murmur2_u32(value: integer, seed: integer = 3339675911) -> integer {
    let m: integer = -4132994306676758123
    let mut_h0 = seed ^ math_wrapping_mul(4, m)
    let mutable h = mut_h0
    let k = value & 4294967295
    h = h ^ k
    h = math_wrapping_mul(h, m)
    h = h ^ zighashapi_shr_logical64(h, 47)
    h = math_wrapping_mul(h, m)
    h = h ^ zighashapi_shr_logical64(h, 47)
    return h
}

function zighashapi_murmur2_u64(value: integer, seed: integer = 3339675911) -> integer {
    let m: integer = -4132994306676758123
    let mutable h = seed ^ math_wrapping_mul(8, m)
    let mutable k = math_wrapping_mul(value, m)
    k = k ^ zighashapi_shr_logical64(k, 47)
    k = math_wrapping_mul(k, m)
    h = h ^ k
    h = math_wrapping_mul(h, m)
    h = h ^ zighashapi_shr_logical64(h, 47)
    h = math_wrapping_mul(h, m)
    h = h ^ zighashapi_shr_logical64(h, 47)
    return h
}

function zighashapi_int_hash(value: integer) -> integer {
    let c: integer = -4710160504952957587
    let mutable x = value
    x = math_wrapping_mul(x ^ zighashapi_shr_logical64(x, 32), c)
    x = math_wrapping_mul(x ^ zighashapi_shr_logical64(x, 29), c)
    x = math_wrapping_mul(x ^ zighashapi_shr_logical64(x, 32), c)
    return x ^ zighashapi_shr_logical64(x, 29)
}
