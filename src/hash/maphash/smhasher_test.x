// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !race

// Translated from go1.27.5 src/hash/maphash/smhasher_test.go
module maphash

import fmt
import internal.runtime.maps
import internal.testenv
import math
import math.rand
import runtime
import slices
import strings
import testing

let fixed_seed = make_seed()

// Sanity checks.
// hash should not depend on values outside key.
// hash should not depend on alignment.
export function test_smhasher_sanity(mutable t: &testing::T) {
    t.parallel()
    let r = rand::new(rand::new_source(1234))
    const REP = 10
    const KEYMAX = 128
    const PAD = 16
    const OFFMAX = 16
    {
        let mutable k = 0
        while k < REP {
            {
                let mutable n = 0
                while n < KEYMAX {
                    {
                        let mutable i = 0
                        while i < OFFMAX {
                            let b: [byte; 176] = ([byte; 176])::zero()
                            let c: [byte; 176] = ([byte; 176])::zero()
                            rand_bytes(r, b[..])
                            rand_bytes(r, c[..])
                            c[PAD + i..<PAD + i + n].copy_from(b[PAD..<PAD + n])
                            if bytes_hash(b[PAD..<PAD + n]) != bytes_hash(c[PAD + i..<PAD + i + n]) {
                                t.common.errorf("hash depends on bytes outside key")
                            }
                            i += 1
                        }
                    }
                    n += 1
                }
            }
            k += 1
        }
    }
}

function bytes_hash(b: [byte]) -> uint64 {
    let mutable h = Hash {}
    h.set_seed(fixed_seed)
    h.write(b)
    return h.sum64()
}

function string_hash(s: string) -> uint64 {
    let mutable h = Hash {}
    h.set_seed(fixed_seed)
    h.write_string(s)
    return h.sum64()
}

const HASH_SIZE = 64

function rand_bytes(mutable r: &rand::Rand, b: [byte]) {
    r.read(b)
}

// A hashSet measures the frequency of hash collisions.
struct HashSet {
    list: [uint64],
}

function new_hash_set() -> &HashSet {
    return &HashSet { list: ([uint64])::with_capacity(1024) }
}

function (mutable s: &HashSet).add(h: uint64) {
    s.list = s.list.appending(h)
}

function (mutable s: &HashSet).add_s(x: string) {
    s.add(string_hash(x))
}

function (mutable s: &HashSet).add_b(x: [byte]) {
    s.add(bytes_hash(x))
}

function (mutable s: &HashSet).add_s_seed(x: string, seed: Seed) {
    let mutable h = Hash {}
    h.set_seed(seed)
    h.write_string(x)
    s.add(h.sum64())
}

function (mutable s: &HashSet).check(mutable t: &testing::T) {
    t.common.helper()
    let list = s.list
    slices::sort(list)
    let mutable collisions = 0
    {
        let mutable i = 1
        while i < list.length() {
            if list[i] == list[i - 1] {
                collisions += 1
            }
            i += 1
        }
    }
    let n = list.length()
    const SLOP = 10.0
    let pairs = (n as int64) * ((n - 1) as int64) / 2
    let expected = (pairs as float) / math::pow(2.0, HASH_SIZE as float)
    let stddev = math::sqrt(expected)
    if collisions as float > expected + SLOP * (3 * stddev + 1) {
        t.common.errorf("unexpected number of collisions: got=%d mean=%f stddev=%f", collisions, expected, stddev)
    }
    s.list = s.list[..<0]
}

// a string plus adding zeros must make distinct hashes
export function test_smhasher_appended_zeros(mutable t: &testing::T) {
    t.parallel()
    let s = "hello" + strings::repeat("\x00", 256)
    let mutable h = new_hash_set()
    {
        let mutable i = 0
        while i <= s.length() {
            h.add_s(s[..<i])
            i += 1
        }
    }
    h.check(t)
}

// All 0-3 byte strings have distinct hashes.
export function test_smhasher_small_keys(t: &testing::T) {
    testenv::parallel_on64_bit(t)
    let mutable h = new_hash_set()
    let mutable b: [byte; 3] = ([byte; 3])::zero()
    {
        let mutable i = 0
        while i < 256 {
            b[0] = i as byte
            h.add_b(b[..<1])
            {
                let mutable j = 0
                while j < 256 {
                    b[1] = j as byte
                    h.add_b(b[..<2])
                    if not testing::short() {
                        {
                            let mutable k = 0
                            while k < 256 {
                                b[2] = k as byte
                                h.add_b(b[..<3])
                                k += 1
                            }
                        }
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
    h.check(t)
}

// Different length strings of all zeros have distinct hashes.
export function test_smhasher_zeros(mutable t: &testing::T) {
    t.parallel()
    let mutable n = 256 * 1024
    if testing::short() {
        n = 1024
    }
    let mutable h = new_hash_set()
    let b = ([byte])::with_length(n)
    {
        let mutable i = 0
        while i <= n {
            h.add_b(b[..<i])
            i += 1
        }
    }
    h.check(t)
}

// Strings with up to two nonzero bytes all have distinct hashes.
export function test_smhasher_two_nonzero(mutable t: &testing::T) {
    if runtime::GOARCH == "wasm" {
        t.common.skip("Too slow on wasm")
    }
    if testing::short() {
        t.common.skip("Skipping in short mode")
    }
    testenv::parallel_on64_bit(t)
    let mutable h = new_hash_set()
    {
        let mutable n = 2
        while n <= 16 {
            two_non_zero(h, n)
            n += 1
        }
    }
    h.check(t)
}

function two_non_zero(mutable h: &HashSet, n: integer) {
    let mutable b = ([byte])::with_length(n)
    h.add_b(b)
    {
        let mutable i = 0
        while i < n {
            {
                let mutable x = 1
                while x < 256 {
                    b[i] = x as byte
                    h.add_b(b)
                    b[i] = 0
                    x += 1
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < n {
            {
                let mutable x = 1
                while x < 256 {
                    b[i] = x as byte
                    {
                        let mutable j = i + 1
                        while j < n {
                            {
                                let mutable y = 1
                                while y < 256 {
                                    b[j] = y as byte
                                    h.add_b(b)
                                    b[j] = 0
                                    y += 1
                                }
                            }
                            j += 1
                        }
                    }
                    b[i] = 0
                    x += 1
                }
            }
            i += 1
        }
    }
}

// Test strings with repeats, like "abcdabcdabcdabcd..."
export function test_smhasher_cyclic(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("Skipping in short mode")
    }
    t.parallel()
    let r = rand::new(rand::new_source(1234))
    const REPEAT = 8
    const N = 1000000
    let mutable h = new_hash_set()
    {
        let mutable n = 4
        while n <= 12 {
            let mutable b = ([byte])::with_length(REPEAT * n)
            {
                let mutable i = 0
                while i < N {
                    b[0] = (i * 79 % 97) as byte
                    b[1] = (i * 43 % 137) as byte
                    b[2] = (i * 151 % 197) as byte
                    b[3] = (i * 199 % 251) as byte
                    rand_bytes(r, b[4..<n])
                    {
                        let mutable j = n
                        while j < n * REPEAT {
                            b[j] = b[j - n]
                            j += 1
                        }
                    }
                    h.add_b(b)
                    i += 1
                }
            }
            h.check(t)
            n += 1
        }
    }
}

// Test strings with only a few bits set
export function test_smhasher_sparse(mutable t: &testing::T) {
    if runtime::GOARCH == "wasm" {
        t.common.skip("Too slow on wasm")
    }
    if testing::short() {
        t.common.skip("Skipping in short mode")
    }
    t.parallel()
    let h = new_hash_set()
    sparse(t, h, 32, 6)
    sparse(t, h, 40, 6)
    sparse(t, h, 48, 5)
    sparse(t, h, 56, 5)
    sparse(t, h, 64, 5)
    sparse(t, h, 96, 4)
    sparse(t, h, 256, 3)
    sparse(t, h, 2048, 2)
}

function sparse(mutable t: &testing::T, mutable h: &HashSet, n: integer, k: integer) {
    t.common.helper()
    let b = ([byte])::with_length(n / 8)
    setbits(h, b, 0, k)
    h.check(t)
}

// set up to k bits at index i and greater
function setbits(mutable h: &HashSet, mutable b: [byte], i: integer, k: integer) {
    h.add_b(b)
    if k == 0 {
        return
    }
    {
        let mutable j = i
        while j < b.length() * 8 {
            b[j / 8] |= (1 << ((j & 7) as uint)) as byte
            setbits(h, b, j + 1, k - 1)
            b[j / 8] &= (~(1 << ((j & 7) as uint))) as byte
            j += 1
        }
    }
}

// Test all possible combinations of n blocks from the set s.
// "permutation" is a bad name here, but it is what Smhasher uses.
export function test_smhasher_permutation(mutable t: &testing::T) {
    if runtime::GOARCH == "wasm" {
        t.common.skip("Too slow on wasm")
    }
    if testing::short() {
        t.common.skip("Skipping in short mode")
    }
    testenv::parallel_on64_bit(t)
    let h = new_hash_set()
    permutation(t, h, [0, 1, 2, 3, 4, 5, 6, 7], 8)
    permutation(t, h, [0, 1 << 29, 2 << 29, 3 << 29, 4 << 29, 5 << 29, 6 << 29, 7 << 29], 8)
    permutation(t, h, [0, 1], 20)
    permutation(t, h, [0, 1 << 31], 20)
    permutation(t, h, [0, 1, 2, 3, 4, 5, 6, 7, 1 << 29, 2 << 29, 3 << 29, 4 << 29, 5 << 29, 6 << 29, 7 << 29], 6)
}

function permutation(mutable t: &testing::T, mutable h: &HashSet, s: [uint32], n: integer) {
    t.common.helper()
    let b = ([byte])::with_length(n * 4)
    gen_perm(h, b, s, 0)
    h.check(t)
}

function gen_perm(mutable h: &HashSet, mutable b: [byte], s: [uint32], n: integer) {
    h.add_b(b[..<n])
    if n == b.length() {
        return
    }
    for v in s {
        b[n] = v as byte
        b[n + 1] = (v >> 8) as byte
        b[n + 2] = (v >> 16) as byte
        b[n + 3] = (v >> 24) as byte
        gen_perm(h, b, s, n + 4)
    }
}

interface Key {
    function clear()
    function random(r: &rand::Rand)
    function bits() -> integer
    function flip_bit(i: integer)
    function hash() -> uint64
    function name() -> string
}

struct BytesKey {
    b: [byte],
}

function (k: &BytesKey).clear() {
    k.b.clear()
}

function (k: &BytesKey).random(r: &rand::Rand) {
    rand_bytes(r, k.b)
}

function (k: &BytesKey).bits() -> integer {
    return k.b.length() * 8
}

function (mutable k: &BytesKey).flip_bit(i: integer) {
    k.b[i >> 3] ^= (1 << ((i & 7) as uint)) as byte
}

function (k: &BytesKey).hash() -> uint64 {
    return bytes_hash(k.b)
}

function (k: &BytesKey).name() -> string {
    return fmt::sprintf("bytes%d", k.b.length())
}

// Flipping a single bit of a key should flip each output bit with 50% probability.
export function test_smhasher_avalanche(mutable t: &testing::T) {
    if runtime::GOARCH == "wasm" {
        t.common.skip("Too slow on wasm")
    }
    if testing::short() {
        t.common.skip("Skipping in short mode")
    }
    t.parallel()
    avalanche_test1(t, &BytesKey { b: ([byte])::with_length(2) })
    avalanche_test1(t, &BytesKey { b: ([byte])::with_length(4) })
    avalanche_test1(t, &BytesKey { b: ([byte])::with_length(8) })
    avalanche_test1(t, &BytesKey { b: ([byte])::with_length(16) })
    avalanche_test1(t, &BytesKey { b: ([byte])::with_length(32) })
    avalanche_test1(t, &BytesKey { b: ([byte])::with_length(200) })
}

function avalanche_test1(mutable t: &testing::T, k: Key) {
    t.common.helper()
    const REP = 100000
    let r = rand::new(rand::new_source(1234))
    let n = k.bits()
    let mutable grid = ([[integer; 64]])::with_length(n)
    {
        let mutable z = 0
        while z < REP {
            k.random(r)
            let h = k.hash()
            {
                let mutable i = 0
                while i < n {
                    k.flip_bit(i)
                    let mutable d = h ^ k.hash()
                    k.flip_bit(i)
                    let mutable g = &grid[i]
                    {
                        let mutable j = 0
                        while j < HASH_SIZE {
                            g[j] += (d & 1) as integer
                            d >>= 1
                            j += 1
                        }
                    }
                    i += 1
                }
            }
            z += 1
        }
    }
    let n_1 = n * HASH_SIZE
    let mutable c: float = 0.0
    {
        c = 0.0
        while math::pow(math::erf(c / math::sqrt(2)), n_1 as float) < .9999 {
            c += .1
        }
    }
    c *= 11.0
    let mean = .5 * REP
    let stddev = .5 * math::sqrt(REP)
    let low = (mean - c * stddev) as integer
    let high = (mean + c * stddev) as integer
    {
        let mutable i = 0
        while i < n {
            {
                let mutable j = 0
                while j < HASH_SIZE {
                    let x = grid[i][j]
                    if x < low or x > high {
                        t.common.errorf("bad bias for %s bit %d -> bit %d: %d/%d\n", k.name(), i, j, x, REP)
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
}

// All bit rotations of a set of distinct keys
export function test_smhasher_windowed(mutable t: &testing::T) {
    t.parallel()
    windowed(t, &BytesKey { b: ([byte])::with_length(128) })
}

function windowed(mutable t: &testing::T, k: Key) {
    if runtime::GOARCH == "wasm" {
        t.common.skip("Too slow on wasm")
    }
    if testing::short() {
        t.common.skip("Skipping in short mode")
    }
    const BITS = 16
    let mutable h = new_hash_set()
    {
        let mutable r = 0
        while r < k.bits() {
            {
                let mutable i = 0
                while i < 1 << BITS {
                    k.clear()
                    {
                        let mutable j = 0
                        while j < BITS {
                            if (i >> (j as uint)) & 1 != 0 {
                                k.flip_bit((j + r) % k.bits())
                            }
                            j += 1
                        }
                    }
                    h.add(k.hash())
                    i += 1
                }
            }
            h.check(t)
            r += 1
        }
    }
}

// All keys of the form prefix + [A-Za-z0-9]*N + suffix.
export function test_smhasher_text(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("Skipping in short mode")
    }
    t.parallel()
    let h = new_hash_set()
    text(t, h, "Foo", "Bar")
    text(t, h, "FooBar", "")
    text(t, h, "", "FooBar")
}

function text(mutable t: &testing::T, mutable h: &HashSet, prefix: string, suffix: string) {
    t.common.helper()
    const N = 4
    const S = "ABCDEFGHIJKLMNOPQRSTabcdefghijklmnopqrst0123456789"
    const L = S.length()
    let b = ([byte])::with_length(prefix.length() + N + suffix.length())
    b.copy_from(prefix)
    b[prefix.length() + N..].copy_from(suffix)
    let mutable c = b[prefix.length()..]
    {
        let mutable i = 0
        while i < L {
            c[0] = S[i]
            {
                let mutable j = 0
                while j < L {
                    c[1] = S[j]
                    {
                        let mutable k = 0
                        while k < L {
                            c[2] = S[k]
                            {
                                let mutable x = 0
                                while x < L {
                                    c[3] = S[x]
                                    h.add_b(b)
                                    x += 1
                                }
                            }
                            k += 1
                        }
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
    h.check(t)
}

// Make sure different seed values generate different hashes.
export function test_smhasher_seed(mutable t: &testing::T) {
    if not maps::USE64_BIT_HASH {
        t.common.skip("32-bit platforms don't have ideal seed-input distributions (see issue 33988)")
    }
    t.parallel()
    let mutable h = new_hash_set()
    const N = 100000
    let s = "hello"
    {
        let mutable i = 0
        while i < N {
            h.add_s_seed(s, Seed { s: (i + 1) as uint64 })
            h.add_s_seed(s, Seed { s: ((i + 1) as uint64) << 32 })
            i += 1
        }
    }
    h.check(t)
}
