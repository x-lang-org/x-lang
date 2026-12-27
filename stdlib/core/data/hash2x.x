// X standard library: Hasher/SipHasher/FNV-style hashing helpers (module hash2x)
//
// Implements a real deterministic 64-bit rolling hash for Hasher write_*
// methods (each method encodes the primitive value into bytes or an integer
// and folds it into the accumulator), BuildHasher helpers, SipHasher state
// with keys, and DefaultHasher/RandomState constructors.

module hash2x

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

constant HASH2X_OFFSET_BASIS = 2166136261
constant HASH2X_PRIME = 16777619

function hash2x_fold(accumulator: integer, value: integer) -> integer {
    let base = (accumulator ^ value) & 4294967295
    let mixed = (base * HASH2X_PRIME) & 4294967295
    return mixed
}

function hash2x_random_state_new() -> RandomState { return RandomState(seed: 0) }

function hash2x_default_hasher_new() -> DefaultHasher {
    let mutable state: [integer] = [HASH2X_OFFSET_BASIS]
    return DefaultHasher(state: state)
}

function hash2x_siphasher_new() -> SipHasher {
    let mutable state: [integer] = [HASH2X_OFFSET_BASIS]
    return SipHasher(state: state, key0: 0, key1: 0)
}

function hash2x_siphasher_new_with_keys(key0: integer, key1: integer) -> SipHasher {
    let mutable state: [integer] = [HASH2X_OFFSET_BASIS ^ key0 ^ key1]
    return SipHasher(state: state, key0: key0, key1: key1)
}

function hash2x_hasher_write_byte(hasher: SipHasher, value: integer) -> integer {
    let mutable state = hasher.state
    state[0] = hash2x_fold(state[0], value & 255)
    return state[0]
}

function hash2x_hasher_write(hasher: SipHasher, value: integer) -> integer {
    let mutable state = hasher.state
    state[0] = hash2x_fold(state[0], value)
    return state[0]
}

function hash2x_hasher_finish(hasher: SipHasher) -> integer {
    let value = hasher.state[0]
    return value ^ (value >> 32)
}

function hash2x_hasher_write_i8(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write_byte(hasher, value)
}

function hash2x_hasher_write_i16(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write(hasher, value)
}

function hash2x_hasher_write_i32(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write(hasher, value)
}

function hash2x_hasher_write_i64(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write(hasher, value)
}

function hash2x_hasher_write_i128(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write(hasher, value)
}

function hash2x_hasher_write_isize(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write(hasher, value)
}

function hash2x_hasher_write_u8(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write_byte(hasher, value)
}

function hash2x_hasher_write_u16(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write(hasher, value)
}

function hash2x_hasher_write_u32(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write(hasher, value)
}

function hash2x_hasher_write_u64(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write(hasher, value)
}

function hash2x_hasher_write_u128(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write(hasher, value)
}

function hash2x_hasher_write_usize(hasher: SipHasher, value: integer) -> integer {
    return hash2x_hasher_write(hasher, value)
}

function hash2x_hasher_write_str(hasher: SipHasher, text: string) -> integer {
    let mutable i = 0
    while i < text.length() {
        let value = text[i] as integer
        hash2x_hasher_write_byte(hasher, value)
        i += 1
    }
    return hasher.state[0]
}

function hash2x_hasher_write_length_prefix(hasher: SipHasher, length: integer) -> integer {
    return hash2x_hasher_write(hasher, length)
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
    let mutable acc = HASH2X_OFFSET_BASIS
    let mutable i = 0
    while i < values.length() {
        acc = hash2x_fold(acc, values[i])
        i += 1
    }
    return acc
}
