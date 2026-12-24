// Seeded hash helpers in the spirit of Go hash/maphash: deterministic mixing
// of byte slices, strings and integer values with a per-hasher seed.

module maphash

import bytes
import hash

record MapHashSeed {
    seed: integer,
}

record MapHash {
    seed: MapHashSeed,
    state: integer,
    count: integer,
}

function maphash_make_seed() -> MapHashSeed {
    return MapHashSeed(seed: 0x5bd1e995)
}

function maphash_make_seed_with(seed: integer) -> MapHashSeed {
    return MapHashSeed(seed: seed)
}

function maphash_bytes(seed: MapHashSeed, data: Bytes) -> integer {
    return seed.seed ^ hash.fnv1a_64(data)
}

function maphash_string(seed: MapHashSeed, text: string) -> integer {
    return maphash_bytes(seed, bytes.from_string(text))
}

function maphash_comparable(seed: MapHashSeed, value: integer) -> integer {
    return seed.seed ^ (value * 1099511628211)
}

function maphash_new(seed: MapHashSeed) -> MapHash {
    return MapHash(seed: seed, state: seed.seed, count: 0)
}

function maphash_write(mutable h: MapHash, data: Bytes) -> integer {
    h.state = (h.state ^ hash.fnv1a_64(data)) & 0x7fffffffffffffff
    h.count += bytes.length(data)
    return h.count
}

function maphash_write_string(mutable h: MapHash, text: string) -> integer {
    return maphash_write(h, bytes.from_string(text))
}

function maphash_write_byte(mutable h: MapHash, value: integer) -> integer {
    let one = bytes.new()
    bytes.append(one, value & 255)
    return maphash_write(h, one)
}

function maphash_sum64(h: MapHash) -> integer {
    return h.state
}

function maphash_sum(h: MapHash) -> Bytes {
    let out = bytes.new()
    let mutable value = h.state
    let mutable i = 0
    while i < 8 {
        bytes.append(out, value & 255)
        value = value >> 8
        i += 1
    }
    return out
}

function maphash_reset(mutable h: MapHash) -> unit {
    h.state = h.seed.seed
    h.count = 0
}

function maphash_size() -> integer { return 8 }
function maphash_block_size() -> integer { return 64 }
function maphash_seed_of(h: MapHash) -> MapHashSeed { return h.seed }
function maphash_set_seed(mutable h: MapHash, seed: MapHashSeed) -> unit {
    h.seed = seed
    h.state = seed.seed
    h.count = 0
}

record MapHashComparable {
    seed: MapHashSeed,
    value: integer,
}

record MapHashHasher {
    seed: MapHashSeed,
    state: integer,
}

function maphash_comparable_hasher(seed: MapHashSeed, value: integer) -> MapHashComparable {
    return MapHashComparable(seed: seed, value: value)
}

function maphash_comparable_hash(h: MapHashComparable) -> integer {
    return maphash_comparable(h.seed, h.value)
}

function maphash_comparable_equal(h: MapHashComparable, other: MapHashComparable) -> boolean {
    return h.value == other.value
}

function maphash_hasher_new(seed: MapHashSeed) -> MapHashHasher {
    return MapHashHasher(seed: seed, state: seed.seed)
}

function maphash_hasher_hash(mutable h: MapHashHasher, value: integer) -> integer {
    h.state = h.state ^ (value * 1099511628211)
    return h.state
}

function maphash_hasher_equal(h: MapHashHasher, other: MapHashHasher) -> boolean {
    return h.state == other.state
}

function maphash_clone(h: MapHash) -> MapHash {
    return MapHash(seed: h.seed, state: h.state, count: h.count)
}

function maphash_comparable_bytes(seed: MapHashSeed, data: Bytes) -> integer {
    return maphash_bytes(seed, data)
}

function maphash_bytes_hash(seed: MapHashSeed, data: Bytes) -> integer {
    return maphash_bytes(seed, data)
}

function maphash_string_hash(seed: MapHashSeed, text: string) -> integer {
    return maphash_string(seed, text)
}

function maphash_write_comparable(h: MapHashComparable) -> integer {
    return maphash_comparable_hash(h)
}

function maphash_comparable_hasher_equal(a: MapHashComparable, b: MapHashComparable) -> boolean {
    return a.value == b.value
}
