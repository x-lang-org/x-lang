// X standard library: Murmur non-cryptographic hashes (module hashx)
//
// Bit-exact 32-bit MurmurHash2 and MurmurHash3 (x86_32) over byte data and
// 32/64-bit integer inputs, using the Zig std.hash.murmur default seed
// 0xc70f6907.  Results are returned as unsigned 32-bit values.

module hashx

import bytes
import math

constant HASHX_DEFAULT_SEED = 0xc70f6907
constant HASHX_MASK32 = 0xffffffff

function hashx_byte(data: Bytes, offset: integer) -> integer {
    return _runtime_bytes_get(data, offset)
}

function hashx_load_le32(data: Bytes, offset: integer) -> integer {
    let b0 = hashx_byte(data, offset)
    let b1 = hashx_byte(data, offset + 1)
    let b2 = hashx_byte(data, offset + 2)
    let b3 = hashx_byte(data, offset + 3)
    return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

function hashx_mul32(a: integer, b: integer) -> integer {
    return math.wrapping_mul(a & HASHX_MASK32, b & HASHX_MASK32) & HASHX_MASK32
}

function hashx_add32(a: integer, b: integer) -> integer {
    return (a + b) & HASHX_MASK32
}

function hashx_rotr32(value: integer, count: integer) -> integer {
    let v = value & HASHX_MASK32
    return ((v >> count) | (v << (32 - count))) & HASHX_MASK32
}

function hashx_rotl32(value: integer, count: integer) -> integer {
    let v = value & HASHX_MASK32
    return ((v << count) | (v >> (32 - count))) & HASHX_MASK32
}

// ---------------------------------------------------------------------------
// MurmurHash2 (32-bit).

function hashx_murmur2_32_seed(data: Bytes, seed: integer) -> integer {
    let m = 0x5bd1e995
    let length = bytes.length(data)
    let blocks = length / 4
    let mutable h1 = (seed ^ (length & HASHX_MASK32)) & HASHX_MASK32
    let mutable index = 0
    while index < blocks {
        let mutable k1 = hashx_load_le32(data, index * 4)
        k1 = hashx_mul32(k1, m)
        k1 = (k1 ^ (k1 >> 24)) & HASHX_MASK32
        k1 = hashx_mul32(k1, m)
        h1 = hashx_mul32(h1, m)
        h1 = (h1 ^ k1) & HASHX_MASK32
        index += 1
    }
    let offset = blocks * 4
    let rest = length & 3
    if rest >= 3 then {
        h1 = (h1 ^ (hashx_byte(data, offset + 2) << 16)) & HASHX_MASK32
    }
    if rest >= 2 then {
        h1 = (h1 ^ (hashx_byte(data, offset + 1) << 8)) & HASHX_MASK32
    }
    if rest >= 1 then {
        h1 = (h1 ^ hashx_byte(data, offset)) & HASHX_MASK32
        h1 = hashx_mul32(h1, m)
    }
    h1 = (h1 ^ (h1 >> 13)) & HASHX_MASK32
    h1 = hashx_mul32(h1, m)
    h1 = (h1 ^ (h1 >> 15)) & HASHX_MASK32
    return h1
}

function hashx_murmur2_32(data: Bytes) -> integer {
    return hashx_murmur2_32_seed(data, HASHX_DEFAULT_SEED)
}

function hashx_murmur2_uint32_seed(value: integer, seed: integer) -> integer {
    let m = 0x5bd1e995
    let mutable h1 = (seed ^ 4) & HASHX_MASK32
    let mutable k1 = hashx_mul32(value, m)
    k1 = (k1 ^ (k1 >> 24)) & HASHX_MASK32
    k1 = hashx_mul32(k1, m)
    h1 = hashx_mul32(h1, m)
    h1 = (h1 ^ k1) & HASHX_MASK32
    h1 = (h1 ^ (h1 >> 13)) & HASHX_MASK32
    h1 = hashx_mul32(h1, m)
    h1 = (h1 ^ (h1 >> 15)) & HASHX_MASK32
    return h1
}

function hashx_murmur2_uint32(value: integer) -> integer {
    return hashx_murmur2_uint32_seed(value, HASHX_DEFAULT_SEED)
}

function hashx_murmur2_uint64_seed(value: integer, seed: integer) -> integer {
    let m = 0x5bd1e995
    let mutable h1 = (seed ^ 8) & HASHX_MASK32
    let mutable k1 = hashx_mul32(value & HASHX_MASK32, m)
    k1 = (k1 ^ (k1 >> 24)) & HASHX_MASK32
    k1 = hashx_mul32(k1, m)
    h1 = hashx_mul32(h1, m)
    h1 = (h1 ^ k1) & HASHX_MASK32
    let upper = (value >> 32) & HASHX_MASK32
    k1 = hashx_mul32(upper, m)
    k1 = (k1 ^ (k1 >> 24)) & HASHX_MASK32
    k1 = hashx_mul32(k1, m)
    h1 = hashx_mul32(h1, m)
    h1 = (h1 ^ k1) & HASHX_MASK32
    h1 = (h1 ^ (h1 >> 13)) & HASHX_MASK32
    h1 = hashx_mul32(h1, m)
    h1 = (h1 ^ (h1 >> 15)) & HASHX_MASK32
    return h1
}

function hashx_murmur2_uint64(value: integer) -> integer {
    return hashx_murmur2_uint64_seed(value, HASHX_DEFAULT_SEED)
}

// ---------------------------------------------------------------------------
// MurmurHash3 (x86_32).

function hashx_murmur3_fmix(h: integer) -> integer {
    let mutable h1 = h & HASHX_MASK32
    h1 = (h1 ^ (h1 >> 16)) & HASHX_MASK32
    h1 = hashx_mul32(h1, 0x85ebca6b)
    h1 = (h1 ^ (h1 >> 13)) & HASHX_MASK32
    h1 = hashx_mul32(h1, 0xc2b2ae35)
    h1 = (h1 ^ (h1 >> 16)) & HASHX_MASK32
    return h1
}

function hashx_murmur3_32_seed(data: Bytes, seed: integer) -> integer {
    let c1 = 0xcc9e2d51
    let c2 = 0x1b873593
    let length = bytes.length(data)
    let blocks = length / 4
    let mutable h1 = seed & HASHX_MASK32
    let mutable index = 0
    while index < blocks {
        let mutable k1 = hashx_load_le32(data, index * 4)
        k1 = hashx_mul32(k1, c1)
        k1 = hashx_rotl32(k1, 15)
        k1 = hashx_mul32(k1, c2)
        h1 = (h1 ^ k1) & HASHX_MASK32
        h1 = hashx_rotl32(h1, 13)
        h1 = hashx_mul32(h1, 5)
        h1 = hashx_add32(h1, 0xe6546b64)
        index += 1
    }
    let offset = blocks * 4
    let rest = length & 3
    let mutable tail = 0
    if rest >= 3 then {
        tail = (tail ^ (hashx_byte(data, offset + 2) << 16)) & HASHX_MASK32
    }
    if rest >= 2 then {
        tail = (tail ^ (hashx_byte(data, offset + 1) << 8)) & HASHX_MASK32
    }
    if rest >= 1 then {
        tail = (tail ^ hashx_byte(data, offset)) & HASHX_MASK32
        tail = hashx_mul32(tail, c1)
        tail = hashx_rotl32(tail, 15)
        tail = hashx_mul32(tail, c2)
        h1 = (h1 ^ tail) & HASHX_MASK32
    }
    h1 = (h1 ^ (length & HASHX_MASK32)) & HASHX_MASK32
    return hashx_murmur3_fmix(h1)
}

function hashx_murmur3_32(data: Bytes) -> integer {
    return hashx_murmur3_32_seed(data, HASHX_DEFAULT_SEED)
}

function hashx_murmur3_mix_k(value: integer) -> integer {
    let c1 = 0xcc9e2d51
    let c2 = 0x1b873593
    let mutable k1 = hashx_mul32(value, c1)
    k1 = hashx_rotl32(k1, 15)
    return hashx_mul32(k1, c2)
}

function hashx_murmur3_mix_h(h1: integer, k1: integer) -> integer {
    let mutable h = (h1 ^ k1) & HASHX_MASK32
    h = hashx_rotl32(h, 13)
    h = hashx_mul32(h, 5)
    return hashx_add32(h, 0xe6546b64)
}

function hashx_murmur3_uint32_seed(value: integer, seed: integer) -> integer {
    let k1 = hashx_murmur3_mix_k(value & HASHX_MASK32)
    let h1 = hashx_murmur3_mix_h(seed & HASHX_MASK32, k1)
    return hashx_murmur3_fmix(h1 ^ 4)
}

function hashx_murmur3_uint32(value: integer) -> integer {
    return hashx_murmur3_uint32_seed(value, HASHX_DEFAULT_SEED)
}

function hashx_murmur3_uint64_seed(value: integer, seed: integer) -> integer {
    let lower = value & HASHX_MASK32
    let upper = (value >> 32) & HASHX_MASK32
    let k1 = hashx_murmur3_mix_k(lower)
    let mutable h1 = hashx_murmur3_mix_h(seed & HASHX_MASK32, k1)
    let k2 = hashx_murmur3_mix_k(upper)
    h1 = hashx_murmur3_mix_h(h1, k2)
    return hashx_murmur3_fmix(h1 ^ 8)
}

function hashx_murmur3_uint64(value: integer) -> integer {
    return hashx_murmur3_uint64_seed(value, HASHX_DEFAULT_SEED)
}
