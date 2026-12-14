// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package maphash provides hash functions on byte sequences and comparable values.
// It also defines [Hasher], the interface between a hash function and a hash table.
//
// These hash functions are intended to be used to implement hash
// tables, Bloom filters, and other data structures that need to map
// arbitrary strings or byte sequences to a uniform distribution on
// unsigned 64-bit integers.
//
// Each different instance of a hash table or data structure should use its own [Seed].
//
// The hash functions are not cryptographically secure.
// (See crypto/sha256 and crypto/sha512 for cryptographic use.)

// Translated from go1.27.5 src/hash/maphash/maphash.go
module maphash

import hash
import internal.abi
import internal.runtime.maps
import unsafe

// A Seed is a random value that selects the specific hash function
// computed by a `Hash`. If two Hashes use the same Seeds, they
// will compute the same hash values for any given input.
// If two Hashes use different Seeds, they are very likely to compute
// distinct hash values for any given input.
// A Seed must be initialized by calling `make_seed`.
// The zero seed is uninitialized and not valid for use with `Hash`'s SetSeed method.
// Each Seed value is local to a single process and cannot be serialized
// or otherwise recreated in a different process.
export struct Seed {
    s: uint64,
}

//go:linkname bytes hash/maphash.Bytes
// bytes returns the hash of b with the given seed.
// Bytes is equivalent to, but more convenient and efficient than:
// var h Hash
// h.SetSeed(seed)
// h.Write(b)
// return h.Sum64()
export function bytes(seed: Seed, mutable b: [byte]) -> uint64 {
    let mutable state = seed.s
    if state == 0 {
        panic("maphash: use of uninitialized Seed")
    }
    if b.length() > BUF_SIZE {
        b = b[..<b.length()].clip()
        while b.length() > BUF_SIZE {
            state = rthash(b[..<BUF_SIZE], state)
            b = b[BUF_SIZE..]
        }
    }
    return rthash(b, state)
}

//go:linkname string_val hash/maphash.String
// string_val returns the hash of s with the given seed.
// String is equivalent to, but more convenient and efficient than:
// var h Hash
// h.SetSeed(seed)
// h.WriteString(s)
// return h.Sum64()
export function string_val(seed: Seed, mutable s: string) -> uint64 {
    let mutable state = seed.s
    if state == 0 {
        panic("maphash: use of uninitialized Seed")
    }
    while s.length() > BUF_SIZE {
        state = rthash_string(s[..<BUF_SIZE], state)
        s = s[BUF_SIZE..]
    }
    return rthash_string(s, state)
}

// A Hash computes a seeded hash of a byte sequence.
// The zero Hash is a valid Hash ready to use.
// A zero Hash chooses a random seed for itself during
// the first call to a Reset, Write, Seed, Clone, or Sum64 method.
// For control over the seed, use SetSeed.
// The computed hash values depend only on the initial seed and
// the sequence of bytes provided to the Hash object, not on the way
// in which the bytes are provided. For example, the three sequences
// h.Write([byte]{'f','o','o'})
// h.WriteByte('f'); h.WriteByte('o'); h.WriteByte('o')
// h.WriteString("foo")
// all have the same effect.
// Hashes are intended to be collision-resistant, even for situations
// where an adversary controls the byte sequences being hashed.
// A Hash is not safe for concurrent use by multiple tasks, but a Seed is.
// If multiple tasks must compute the same seeded hash,
// each can declare its own Hash and call SetSeed with a common Seed.
export struct Hash {
    _pad0: [() -> unit; 0],
    seed_field: Seed,
    state: Seed,
    buf: [byte; BUF_SIZE],
    n: integer,
}

// BUF_SIZE is the size of the Hash write buffer.
// The buffer ensures that writes depend only on the sequence of bytes,
// not the sequence of WriteByte/Write/WriteString calls,
// by always calling rthash with a full buffer (except for the tail).
const BUF_SIZE = 128

// Hash.init_seed seeds the hash if necessary.
// initSeed is called lazily before any operation that actually uses h.seed/h.state.
// Note that this does not include Write/WriteByte/WriteString in the case
// where they only add to h.buf. (If they write too much, they call h.flush,
// which does call h.initSeed.)
function (mutable h: &Hash).init_seed() {
    if h.seed_field.s == 0 {
        let seed = make_seed()
        h.seed_field = seed
        h.state = seed
    }
}

// Hash.write_byte adds b to the sequence of bytes hashed by h.
// It never fails; the error result is for implementing [io.ByteWriter].
export function (mutable h: &Hash).write_byte(b: byte) -> Error {
    if h.n == h.buf.length() {
        h.flush()
    }
    h.buf[h.n] = b
    h.n += 1
    return nil
}

// Hash.write adds b to the sequence of bytes hashed by h.
// It always writes all of b and never fails; the count and error result are for implementing [io.Writer].
export function (mutable h: &Hash).write(mutable b: [byte]) -> (integer, Error) {
    let size = b.length()
    if h.n > 0 and h.n <= BUF_SIZE {
        let k = h.buf[h.n..].copy_from(b)
        h.n += k
        if h.n < BUF_SIZE {
            return (size, nil)
        }
        b = b[k..]
        h.flush()
    }
    if b.length() > BUF_SIZE {
        h.init_seed()
        while b.length() > BUF_SIZE {
            h.state.s = rthash(b[..<BUF_SIZE], h.state.s)
            b = b[BUF_SIZE..]
        }
    }
    h.buf[..].copy_from(b)
    h.n = b.length()
    return (size, nil)
}

// Hash.write_string adds the bytes of s to the sequence of bytes hashed by h.
// It always writes all of s and never fails; the count and error result are for implementing [io.StringWriter].
export function (mutable h: &Hash).write_string(mutable s: string) -> (integer, Error) {
    let size = s.length()
    if h.n > 0 and h.n <= BUF_SIZE {
        let k = h.buf[h.n..].copy_from(s)
        h.n += k
        if h.n < BUF_SIZE {
            return (size, nil)
        }
        s = s[k..]
        h.flush()
    }
    if s.length() > BUF_SIZE {
        h.init_seed()
        while s.length() > BUF_SIZE {
            h.state.s = rthash_string(s[..<BUF_SIZE], h.state.s)
            s = s[BUF_SIZE..]
        }
    }
    h.buf[..].copy_from(s)
    h.n = s.length()
    return (size, nil)
}

// Hash.seed returns h's seed value.
export function (mutable h: &Hash).seed() -> Seed {
    h.init_seed()
    return h.seed_field
}

// Hash.set_seed sets h to use seed, which must have been returned by `make_seed`
// or by another `Hash.seed` method.
// Two `Hash` objects with the same seed behave identically.
// Two `Hash` objects with different seeds will very likely behave differently.
// Any bytes added to h before this call will be discarded.
export function (mutable h: &Hash).set_seed(seed: Seed) {
    if seed.s == 0 {
        panic("maphash: use of uninitialized Seed")
    }
    h.seed_field = seed
    h.state = seed
    h.n = 0
}

// Hash.reset discards all bytes added to h.
// (The seed remains the same.)
export function (mutable h: &Hash).reset() {
    h.init_seed()
    h.state = h.seed_field
    h.n = 0
}

// precondition: buffer is full.
function (mutable h: &Hash).flush() {
    if h.n != h.buf.length() {
        panic("maphash: flush of partially full buffer")
    }
    h.init_seed()
    h.state.s = rthash(h.buf[..<h.n], h.state.s)
    h.n = 0
}

// Hash.sum64 returns h's current 64-bit value, which depends on
// h's seed and the sequence of bytes added to h since the
// last call to `Hash.reset` or `Hash.set_seed`.
// All bits of the Sum64 result are close to uniformly and
// independently distributed, so it can be safely reduced
// by using bit masking, shifting, or modular arithmetic.
export function (mutable h: &Hash).sum64() -> uint64 {
    h.init_seed()
    return rthash(h.buf[..<h.n], h.state.s)
}

//go:linkname make_seed hash/maphash.MakeSeed
// make_seed returns a new random seed.
export function make_seed() -> Seed {
    let mutable s: uint64 = 0
    loop {
        s = rand_uint64()
        if s != 0 {
            break
        }
    }
    return Seed { s: s }
}

// Hash.sum appends the hash's current 64-bit value to b.
// It exists for implementing `hash::Hash`.
// For direct calls, it is more efficient to use `Hash.sum64`.
export function (mutable h: &Hash).sum(b: [byte]) -> [byte] {
    let x = h.sum64()
    return b.appending_all([
        (x >> 0) as byte, (x >> 8) as byte, (x >> 16) as byte, (x >> 24) as byte,
        (x >> 32) as byte, (x >> 40) as byte, (x >> 48) as byte, (x >> 56) as byte
    ])
}

// Hash.size returns h's hash value size, 8 bytes.
export function (h: &Hash).size() -> integer {
    return 8
}

// Hash.block_size returns h's block size.
export function (h: &Hash).block_size() -> integer {
    return h.buf.length()
}

// Hash.clone implements `hash::Cloner`.
export function (mutable h: &Hash).clone() -> (hash::Cloner, Error) {
    h.init_seed()
    let mutable r = *h
    return (&r, nil)
}

// comparable_val returns the hash of comparable value v with the given seed
// such that Comparable(s, v1) == Comparable(s, v2) if v1 == v2.
// If v != v, then the resulting hash is randomly distributed.
export function comparable_val<T: Comparable>(seed: Seed, v: T) -> uint64 {
    abi::escape_non_string(v)
    return comparable_hash(v, seed)
}

// write_comparable adds x to the data hashed by h.
export function write_comparable<T: Comparable>(h: &Hash, x: T) {
    abi::escape_non_string(x)
    if h.n != 0 {
        write_comparable_inner(h, h.n)
    }
    write_comparable_inner(h, x)
}

//go:linkname runtime_rand runtime.rand
extern function runtime_rand() -> uint64

//go:linkname runtime_memhash runtime.memhash
//go:noescape
extern function runtime_memhash(p: unsafe::Pointer, seed: uintptr, s: uintptr) -> uintptr

function rthash(mutable buf: [byte], seed: uint64) -> uint64 {
    if buf.length() == 0 {
        return seed
    }
    let len = buf.length()
    if maps::USE64_BIT_HASH {
        return runtime_memhash((&buf[0]) as unsafe::Pointer, seed as uintptr, len as uintptr) as uint64
    }
    let lo = runtime_memhash((&buf[0]) as unsafe::Pointer, seed as uint32 as uintptr, len as uintptr)
    let hi = runtime_memhash((&buf[0]) as unsafe::Pointer, (seed >> 32) as uintptr, len as uintptr)
    return ((hi as uint64) << 32) | (lo as uint64)
}

//go:linkname rthash_string hash/maphash.rthashString
function rthash_string(s: string, state: uint64) -> uint64 {
    let buf = unsafe::slice(unsafe::string_data(s), s.length())
    return rthash(buf, state)
}

//go:linkname rand_uint64 hash/maphash.randUint64
function rand_uint64() -> uint64 {
    return runtime_rand()
}

function comparable_hash<T: Comparable>(mutable v: T, seed: Seed) -> uint64 {
    let s = seed.s
    let m: {T: struct {}} = nil
    let m_typ = abi::type_of(m)
    let hasher = (m_typ as unsafe::Pointer as &abi::MapType).hasher
    if maps::USE64_BIT_HASH {
        return hasher(abi::no_escape((&v) as unsafe::Pointer), s as uintptr) as uint64
    }
    let lo = hasher(abi::no_escape((&v) as unsafe::Pointer), s as uint32 as uintptr)
    let hi = hasher(abi::no_escape((&v) as unsafe::Pointer), (s >> 32) as uintptr)
    return ((hi as uint64) << 32) | (lo as uint64)
}

function write_comparable_inner<T: Comparable>(mutable h: &Hash, v: T) {
    h.state.s = comparable_hash(v, h.state)
}
