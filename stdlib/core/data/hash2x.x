// X standard library: Hasher/SipHasher/FNV-style hashing helpers (module hash2x)
//
// Implements SipHash-2-4 (matching Rust core::hash::SipHasher streaming
// block compression, tail buffering, finish rounds and write_str 0xff
// sentinel) for the Hasher write_* methods (little-endian byte encoding),
// BuildHasher helpers, SipHasher keyed construction and DefaultHasher /
// RandomState constructors.

module hash2x

import bits
import bytes
import math
import errors
import crypto

record DefaultHasher {
    state: [integer],
}

record SipHasher {
    state: [integer],
    key0: integer,
    key1: integer,
}

record BuildHasherDefault {
    seed: integer,
}

record RandomState {
    seed: integer,
}

// FNV-1a 64-bit basis and prime represented as signed 64-bit patterns.
constant HASH2X_OFFSET_BASIS = -3750763034362895579
constant HASH2X_PRIME = 1099511628211

function hash2x_fold(accumulator: integer, value: integer) -> integer {
    return math.wrapping_mul(accumulator ^ value, HASH2X_PRIME)
}

function hash2x_random_state_new() -> RandomState {
    let mutable payload = bytes.new()
    when crypto.random_bytes(8) is {
        Result.ok(value: data) => { payload = data }
        Result.error(problem: e) => { errors.panic("hash2x.random_state_new: operating system random source failed") }
    }
    let mutable value = 0
    let mutable index = 0
    while index < 8 {
        value = (value << 8) | (bytes.at(payload, index) & 255)
        index += 1
    }
    return RandomState(seed: value)
}

function hash2x_sip_state_init(key0: integer, key1: integer) -> [integer] {
    let mutable state: [integer] = []
    state.push(key0 ^ 0x736f6d6570736575)
    state.push(key1 ^ 0x646f72616e646f6d)
    state.push(key0 ^ 0x6c7967656e657261)
    state.push(key1 ^ 0x7465646279746573)
    state.push(0)
    state.push(0)
    state.push(0)
    return state
}

function hash2x_sip_compress(mutable state: [integer]) {
    state[0] = math.wrapping_add(state[0], state[1])
    state[2] = math.wrapping_add(state[2], state[3])
    state[1] = bits.rotate_left(state[1], 13)
    state[1] = state[1] ^ state[0]
    state[3] = bits.rotate_left(state[3], 16)
    state[3] = state[3] ^ state[2]
    state[0] = bits.rotate_left(state[0], 32)
    state[2] = math.wrapping_add(state[2], state[1])
    state[0] = math.wrapping_add(state[0], state[3])
    state[1] = bits.rotate_left(state[1], 17)
    state[1] = state[1] ^ state[2]
    state[3] = bits.rotate_left(state[3], 21)
    state[3] = state[3] ^ state[0]
    state[2] = bits.rotate_left(state[2], 32)
}

function hash2x_sip_compress_rounds(mutable state: [integer], rounds: integer) {
    let mutable r = 0
    while r < rounds {
        hash2x_sip_compress(state)
        r += 1
    }
}

function hash2x_default_hasher_new() -> DefaultHasher {
    let mutable state = hash2x_sip_state_init(0, 0)
    return DefaultHasher(state: state)
}

function hash2x_siphasher_new() -> SipHasher {
    let mutable state = hash2x_sip_state_init(0, 0)
    return SipHasher(state: state, key0: 0, key1: 0)
}

function hash2x_siphasher_new_with_keys(key0: integer, key1: integer) -> SipHasher {
    let mutable state = hash2x_sip_state_init(key0, key1)
    return SipHasher(state: state, key0: key0, key1: key1)
}

function hash2x_hasher_write_byte(hasher: SipHasher, value: integer) -> integer {
    let mutable state = hasher.state
    let ntail = state[5]
    let b = value & 255
    state[4] = state[4] | (b << (8 * ntail))
    state[5] = ntail + 1
    state[6] = math.wrapping_add(state[6], 1)
    if state[5] == 8 then {
        let block = state[4]
        state[3] = state[3] ^ block
        hash2x_sip_compress_rounds(state, 2)
        state[0] = state[0] ^ block
        state[4] = 0
        state[5] = 0
    }
    return state[0]
}

function hash2x_hasher_write_width(hasher: SipHasher, value: integer, width: integer) -> integer {
    let mutable state = hasher.state
    let mutable v = value
    let mutable index = 0
    while index < width {
        let b = v & 255
        let ntail = state[5]
        state[4] = state[4] | (b << (8 * ntail))
        state[5] = ntail + 1
        state[6] = math.wrapping_add(state[6], 1)
        if state[5] == 8 then {
            let block = state[4]
            state[3] = state[3] ^ block
            hash2x_sip_compress_rounds(state, 2)
            state[0] = state[0] ^ block
            state[4] = 0
            state[5] = 0
        }
        v = v >> 8
        index += 1
    }
    return state[0]
}

function hash2x_hasher_write(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write_width(hasher, value, 8)
}

function hash2x_hasher_finish(hasher: SipHasher) -> integer {
    let mutable state = hasher.state
    let b = ((state[6] & 255) << 56) | state[4]
    state[3] = state[3] ^ b
    hash2x_sip_compress_rounds(state, 2)
    state[0] = state[0] ^ b
    state[2] = state[2] ^ 255
    hash2x_sip_compress_rounds(state, 4)
    return state[0] ^ state[1] ^ state[2] ^ state[3]
}

function hash2x_hasher_write_i8(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write_byte(hasher, value)
}

function hash2x_hasher_write_i16(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write_width(hasher, value, 2)
}

function hash2x_hasher_write_i32(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write_width(hasher, value, 4)
}

function hash2x_hasher_write_i64(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write_width(hasher, value, 8)
}

function hash2x_hasher_write_i128(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write_width(hasher, value, 16)
}

function hash2x_hasher_write_isize(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write_width(hasher, value, 8)
}

function hash2x_hasher_write_u8(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write_byte(hasher, value)
}

function hash2x_hasher_write_u16(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write_width(hasher, value, 2)
}

function hash2x_hasher_write_u32(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write_width(hasher, value, 4)
}

function hash2x_hasher_write_u64(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write_width(hasher, value, 8)
}

function hash2x_hasher_write_u128(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write_width(hasher, value, 16)
}

function hash2x_hasher_write_usize(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write_width(hasher, value, 8)
}

function hash2x_hasher_write_bytes(hasher: SipHasher, data: Bytes) -> integer {
    let count = bytes.length(data)
    let mutable i = 0
    while i < count {
        let b = bytes.at(data, i) & 255
        hash2x_hasher_write_byte(hasher, b)
        i += 1
    }
    return hasher.state[0]
}

function hash2x_hasher_write_str(hasher: SipHasher, text: string) -> integer {
    let data = bytes.from_string(text)
    let _ = hash2x_hasher_write_bytes(hasher, data)
    // Rust's Hasher::write_str terminates with a 0xff sentinel byte.
    return hash2x_hasher_write_byte(hasher, 255)
}

function hash2x_hasher_write_length_prefix(hasher: SipHasher, length: integer) -> integer {
    return hash2x_hasher_write_usize(hasher, length)
}

function hash2x_build_hasher_default_new(seed: integer) -> BuildHasherDefault {
    return BuildHasherDefault(seed: seed)
}

function hash2x_build_hasher_default_build_hasher(builder: BuildHasherDefault) -> SipHasher {
    return hash2x_siphasher_new_with_keys(builder.seed, 0)
}

function hash2x_build_hasher_default_hash_one(builder: BuildHasherDefault, value: integer) -> integer {
    let hasher = hash2x_build_hasher_default_build_hasher(builder)
    hash2x_hasher_write(hasher, value)
    return hash2x_hasher_finish(hasher)
}

function hash2x_hash_slice(values: [integer]) -> integer {
    let hasher = hash2x_siphasher_new()
    hash2x_hasher_write_length_prefix(hasher, values.length())
    let mutable i = 0
    while i < values.length() {
        hash2x_hasher_write_i64(hasher, values[i])
        i += 1
    }
    return hash2x_hasher_finish(hasher)
}
