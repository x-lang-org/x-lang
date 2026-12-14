// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/hash/maphash/example_bloom_test.go
module maphash_test

import fmt
import hash.maphash
import math
import math.bits

// BloomFilter is a Bloom filter, a probabilistic space-efficient
// representation of a set of values of type V based on hashing.
// It provides two operations: Insert inserts an element and Contains
// queries whether a value is a member of the set.
// However, unlike a typical set, the size is independent of the
// number of elements. The catch: Contains is permitted to report
// true even for some elements that are not present. The trade-off
// between space and accuracy is determined by parameters at
// construction.
export struct BloomFilter<V> {
    hasher: maphash::Hasher<V>,
    seeds: [maphash::Seed],
    bytes: [byte],
}

// NewBloomFilterComparable returns a new BloomFilter for the
// specified elements using their natural comparison.
export function new_comparable_bloom_filter<V: Comparable>(n: integer, fp_prob: float) -> &BloomFilter<V> {
    return new_bloom_filter(maphash::ComparableHasher<V> {}, n, fp_prob)
}

// new_bloom_filter constructs a new BloomFilter capable of holding n
// elements with the specified probability of false positive results,
// assuming a well dispersed hash function.
export function new_bloom_filter<V>(hasher: maphash::Hasher<V>, n: integer, fp_prob: float) -> &BloomFilter<V> {
    let (nbytes, nseeds) = calibrate(n, fp_prob)
    let mutable seeds = ([maphash::Seed])::with_length(nseeds)
    for i in 0..<nseeds {
        seeds[i] = maphash::make_seed()
    }
    return &BloomFilter<V> { hasher: hasher, bytes: ([byte])::with_length(nbytes), seeds: seeds }
}

export function (mutable f: &BloomFilter<V>).contains(v: V) -> boolean {
    for seed in f.seeds {
        let (index, bit) = f.locate(seed, v)
        if f.bytes[index] & bit == 0 {
            return false
        }
    }
    return true
}

export function (mutable f: &BloomFilter<V>).insert(v: V) {
    for seed in f.seeds {
        let (index, bit) = f.locate(seed, v)
        f.bytes[index] |= bit
    }
}

function (f: &BloomFilter<V>).locate(seed: maphash::Seed, v: V) -> (uint64, byte) {
    let mutable h = maphash::Hash {}
    h.set_seed(seed)
    f.hasher.hash(&h, v)
    let hash = h.sum64()
    let index = reduce(hash, f.bytes.length() as uint64)
    let mask = (1 << (hash % 8)) as byte
    return (index, mask)
}

// reduce maps hash to a value in the interval [0, n).
// See https://lemire.me/blog/2016/06/27/a-fast-alternative-to-the-modulo-reduction
function reduce(hash: uint64, n: uint64) -> uint64 {
    if n > (1 << 32) - 1 {
        let (hi, _) = bits::mul64(hash, n)
        return hi
    }
    return ((hash >> 32) * n) >> 32
}

function calibrate(n: integer, fp_prob: float) -> (integer, integer) {
    let mutable bytes: integer = 0
    let mutable seeds: integer = 0
    if n == 0 {
        return (1, 1)
    }
    let log_fp_prob = math::log(fp_prob)
    let m = -((n as float) * log_fp_prob) / (math::LN2 * math::LN2)
    bytes = (m as integer) / 8
    if (bytes * 8) as float < m {
        bytes += 1
    }
    let k = -log_fp_prob / math::LN2
    seeds = max(math::round(k) as integer, 1)
    return (bytes, seeds)
}

export function example_bloom_filter() {
    let mutable f = new_comparable_bloom_filter<string>(2, 1e-9)
    f.insert("apple")
    f.insert("banana")
    for fruit in ["apple", "banana", "cherry"] {
        fmt::printf("Contains(%q) = %v\n", fruit, f.contains(fruit))
    }
}
