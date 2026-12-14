// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/hash_test.go
module runtime_test

import encoding.binary
import fmt
import internal.byteorder
import internal.race
import internal.testenv
import math
import math.rand
import os
import runtime as .
import slices
import strings
import testing
import unsafe

//go:linkname test_mem_hash32_align_access runtime.TestMemHash32AlignAccess
// Test that unalgined access to memhash32 doesn't cause a problem.
export function test_mem_hash32_align_access(t: &testing::T) {
    struct Key {
        _pad0: [byte; 1],
        k: [byte; 4],
        _pad1: [byte; 3],
    }
    let mutable key = Key {}
    sink = mem_hash32((&key.k) as unsafe::Pointer, 0) as uint64
}

//go:linkname test_mem_hash32_equality runtime.TestMemHash32Equality
export function test_mem_hash32_equality(mutable t: &testing::T) {
    if *use_aeshash {
        t.skip("skipping since AES hash implementation is used")
    }
    let mutable b: [byte; 4] = ([byte; 4])::zero()
    let mutable r = rand::new(rand::new_source(1234))
    let seed = r.uint64() as uintptr
    {
        let mutable i = 0
        while i < 100 {
            rand_bytes(r, b[..])
            let got = mem_hash32((&b) as unsafe::Pointer, seed)
            let want = mem_hash((&b) as unsafe::Pointer, seed, 4)
            if got != want {
                t.errorf("MemHash32(%x, %v) = %v; want %v", b, seed, got, want)
            }
            i += 1
        }
    }
}

//go:linkname test_mem_hash64_align_access runtime.TestMemHash64AlignAccess
// Test that unalgined access to memhash64 doesn't cause a problem.
export function test_mem_hash64_align_access(t: &testing::T) {
    struct Key {
        _pad0: [byte; 1],
        k: [byte; 8],
        _pad1: [byte; 7],
    }
    let mutable key = Key {}
    sink = mem_hash64((&key.k) as unsafe::Pointer, 0) as uint64
}

//go:linkname test_mem_hash64_equality runtime.TestMemHash64Equality
export function test_mem_hash64_equality(mutable t: &testing::T) {
    if *use_aeshash {
        t.skip("skipping since AES hash implementation is used")
    }
    let mutable b: [byte; 8] = ([byte; 8])::zero()
    let mutable r = rand::new(rand::new_source(1234))
    let seed = r.uint64() as uintptr
    {
        let mutable i = 0
        while i < 100 {
            rand_bytes(r, b[..])
            let got = mem_hash64((&b) as unsafe::Pointer, seed)
            let want = mem_hash((&b) as unsafe::Pointer, seed, 8)
            if got != want {
                t.errorf("MemHash64(%x, %v) = %v; want %v", b, seed, got, want)
            }
            i += 1
        }
    }
}

//go:linkname test_smhasher_sanity runtime.TestSmhasherSanity
// Sanity checks.
// hash should not depend on values outside key.
// hash should not depend on alignment.
export function test_smhasher_sanity(mutable t: &testing::T) {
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
                            let b: [byte; KEYMAX + OFFMAX + 2 * PAD] = ([byte; 176])::zero()
                            let c: [byte; KEYMAX + OFFMAX + 2 * PAD] = ([byte; 176])::zero()
                            rand_bytes(r, b[..])
                            rand_bytes(r, c[..])
                            c[PAD + i..<PAD + i + n].copy_from(b[PAD..<PAD + n])
                            if bytes_hash(b[PAD..<PAD + n], 0) != bytes_hash(c[PAD + i..<PAD + i + n], 0) {
                                t.errorf("hash depends on bytes outside key")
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

export struct HashSet {
    list: [uintptr],
}

//go:linkname new_hash_set runtime.newHashSet
function new_hash_set() -> &HashSet {
    return &HashSet { list: ([uintptr])::with_capacity(1024) }
}

function (mutable s: &HashSet).add(h: uintptr) {
    s.list = s.list.appending(h)
}

function (mutable s: &HashSet).add_s(x: string) {
    s.add(string_hash(x, 0))
}

function (mutable s: &HashSet).add_b(x: [byte]) {
    s.add(bytes_hash(x, 0))
}

function (mutable s: &HashSet).add_s_seed(x: string, seed: uintptr) {
    s.add(string_hash(x, seed))
}

function (mutable s: &HashSet).check(mutable t: &testing::T) {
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
    const SLOP = 50.0
    let pairs = (n as int64) * ((n - 1) as int64) / 2
    let expected = (pairs as float) / math::pow(2.0, HASH_SIZE as float)
    let stddev = math::sqrt(expected)
    if collisions as float > expected + SLOP * (3 * stddev + 1) {
        t.errorf("unexpected number of collisions: got=%d mean=%f stddev=%f threshold=%f", collisions, expected, stddev, expected + SLOP * (3 * stddev + 1))
    }
    s.list = s.list[..<0]
}

//go:linkname test_smhasher_appended_zeros runtime.TestSmhasherAppendedZeros
// a string plus adding zeros must make distinct hashes
export function test_smhasher_appended_zeros(t: &testing::T) {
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

//go:linkname test_smhasher_small_keys runtime.TestSmhasherSmallKeys
// All 0-3 byte strings have distinct hashes.
export function test_smhasher_small_keys(mutable t: &testing::T) {
    if race::ENABLED {
        t.skip("Too long for race mode")
    }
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

//go:linkname test_smhasher_zeros runtime.TestSmhasherZeros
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

//go:linkname test_smhasher_two_nonzero runtime.TestSmhasherTwoNonzero
// Strings with up to two nonzero bytes all have distinct hashes.
export function test_smhasher_two_nonzero(mutable t: &testing::T) {
    if GOARCH == "wasm" {
        t.skip("Too slow on wasm")
    }
    if testing::short() {
        t.skip("Skipping in short mode")
    }
    if race::ENABLED {
        t.skip("Too long for race mode")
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

//go:linkname two_non_zero runtime.twoNonZero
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

//go:linkname test_smhasher_cyclic runtime.TestSmhasherCyclic
// Test strings with repeats, like "abcdabcdabcdabcd..."
export function test_smhasher_cyclic(mutable t: &testing::T) {
    if testing::short() {
        t.skip("Skipping in short mode")
    }
    if race::ENABLED {
        t.skip("Too long for race mode")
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

//go:linkname test_smhasher_sparse runtime.TestSmhasherSparse
// Test strings with only a few bits set
export function test_smhasher_sparse(mutable t: &testing::T) {
    if GOARCH == "wasm" {
        t.skip("Too slow on wasm")
    }
    if testing::short() {
        t.skip("Skipping in short mode")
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

function sparse(t: &testing::T, mutable h: &HashSet, n: integer, k: integer) {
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

//go:linkname test_smhasher_permutation runtime.TestSmhasherPermutation
// Test all possible combinations of n blocks from the set s.
// "permutation" is a bad name here, but it is what Smhasher uses.
export function test_smhasher_permutation(mutable t: &testing::T) {
    if GOARCH == "wasm" {
        t.skip("Too slow on wasm")
    }
    if testing::short() {
        t.skip("Skipping in short mode")
    }
    if race::ENABLED {
        t.skip("Too long for race mode")
    }
    testenv::parallel_on64_bit(t)
    let h = new_hash_set()
    permutation(t, h, [0, 1, 2, 3, 4, 5, 6, 7], 8)
    permutation(t, h, [0, 1 << 29, 2 << 29, 3 << 29, 4 << 29, 5 << 29, 6 << 29, 7 << 29], 8)
    permutation(t, h, [0, 1], 20)
    permutation(t, h, [0, 1 << 31], 20)
    permutation(t, h, [0, 1, 2, 3, 4, 5, 6, 7, 1 << 29, 2 << 29, 3 << 29, 4 << 29, 5 << 29, 6 << 29, 7 << 29], 6)
}

function permutation(t: &testing::T, mutable h: &HashSet, s: [uint32], n: integer) {
    let b = ([byte])::with_length(n * 4)
    gen_perm(h, b, s, 0)
    h.check(t)
}

//go:linkname gen_perm runtime.genPerm
function gen_perm(mutable h: &HashSet, b: [byte], s: [uint32], n: integer) {
    h.add_b(b[..<n])
    if n == b.length() {
        return
    }
    for v in s {
        byteorder::le_put_uint32(b[n..], v)
        gen_perm(h, b, s, n + 4)
    }
}

export interface Key {
    private function clear()
    private function random(r: &rand::Rand)
    private function bits() -> integer
    private function flip_bit(i: integer)
    private function hash() -> uintptr
    private function name() -> string
}

export struct BytesKey {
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

function (k: &BytesKey).hash() -> uintptr {
    return bytes_hash(k.b, 0)
}

function (k: &BytesKey).name() -> string {
    return fmt::sprintf("bytes%d", k.b.length())
}

export struct Int32Key {
    i: uint32,
}

function (mutable k: &Int32Key).clear() {
    k.i = 0
}

function (mutable k: &Int32Key).random(mutable r: &rand::Rand) {
    k.i = r.uint32()
}

function (k: &Int32Key).bits() -> integer {
    return 32
}

function (mutable k: &Int32Key).flip_bit(i: integer) {
    k.i ^= 1 << (i as uint)
}

function (k: &Int32Key).hash() -> uintptr {
    return int32_hash(k.i, 0)
}

function (k: &Int32Key).name() -> string {
    return "int32"
}

export struct Int64Key {
    i: uint64,
}

function (mutable k: &Int64Key).clear() {
    k.i = 0
}

function (mutable k: &Int64Key).random(mutable r: &rand::Rand) {
    k.i = (r.uint32() as uint64) + ((r.uint32() as uint64) << 32)
}

function (k: &Int64Key).bits() -> integer {
    return 64
}

function (mutable k: &Int64Key).flip_bit(i: integer) {
    k.i ^= 1 << (i as uint)
}

function (k: &Int64Key).hash() -> uintptr {
    return int64_hash(k.i, 0)
}

function (k: &Int64Key).name() -> string {
    return "int64"
}

export struct EfaceKey {
    i: any,
}

function (mutable k: &EfaceKey).clear() {
    k.i = nil
}

function (mutable k: &EfaceKey).random(mutable r: &rand::Rand) {
    k.i = r.int63() as uint64
}

function (k: &EfaceKey).bits() -> integer {
    return 64
}

function (mutable k: &EfaceKey).flip_bit(i: integer) {
    k.i = assert_as<uint64>(k.i) ^ ((1 as uint64) << (i as uint))
}

function (k: &EfaceKey).hash() -> uintptr {
    return eface_hash(k.i, 0)
}

function (k: &EfaceKey).name() -> string {
    return "Eface"
}

export struct IfaceKey {
    i: interface { function f() },
}

type FInter = uint64

export function (x: FInter).f() {
}

function (mutable k: &IfaceKey).clear() {
    k.i = nil
}

function (mutable k: &IfaceKey).random(mutable r: &rand::Rand) {
    k.i = r.int63() as FInter
}

function (k: &IfaceKey).bits() -> integer {
    return 64
}

function (mutable k: &IfaceKey).flip_bit(i: integer) {
    k.i = assert_as<FInter>(k.i) ^ ((1 as FInter) << (i as uint))
}

function (k: &IfaceKey).hash() -> uintptr {
    return iface_hash(k.i, 0)
}

function (k: &IfaceKey).name() -> string {
    return "Iface"
}

//go:linkname test_smhasher_avalanche runtime.TestSmhasherAvalanche
// Flipping a single bit of a key should flip each output bit with 50% probability.
export function test_smhasher_avalanche(mutable t: &testing::T) {
    if GOARCH == "wasm" {
        t.skip("Too slow on wasm")
    }
    if testing::short() {
        t.skip("Skipping in short mode")
    }
    if race::ENABLED {
        t.skip("Too long for race mode")
    }
    t.parallel()
    avalanche_test1(t, &BytesKey { b: ([byte])::with_length(2) })
    avalanche_test1(t, &BytesKey { b: ([byte])::with_length(4) })
    avalanche_test1(t, &BytesKey { b: ([byte])::with_length(8) })
    avalanche_test1(t, &BytesKey { b: ([byte])::with_length(16) })
    avalanche_test1(t, &BytesKey { b: ([byte])::with_length(32) })
    avalanche_test1(t, &BytesKey { b: ([byte])::with_length(200) })
    avalanche_test1(t, &Int32Key {})
    avalanche_test1(t, &Int64Key {})
    avalanche_test1(t, &EfaceKey {})
    avalanche_test1(t, &IfaceKey {})
}

//go:linkname avalanche_test1 runtime.avalancheTest1
function avalanche_test1(mutable t: &testing::T, k: Key) {
    const REP = 100000
    let r = rand::new(rand::new_source(1234))
    let n = k.bits()
    let mutable grid = ([[integer; HASH_SIZE]])::with_length(n)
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
                        t.errorf("bad bias for %s bit %d -> bit %d: %d/%d\n", k.name(), i, j, x, REP)
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
}

//go:linkname test_smhasher_windowed runtime.TestSmhasherWindowed
// All bit rotations of a set of distinct keys
export function test_smhasher_windowed(mutable t: &testing::T) {
    if race::ENABLED {
        t.skip("Too long for race mode")
    }
    t.parallel()
    let h = new_hash_set()
    t.logf("32 bit keys")
    windowed(t, h, &Int32Key {})
    t.logf("64 bit keys")
    windowed(t, h, &Int64Key {})
    t.logf("string keys")
    windowed(t, h, &BytesKey { b: ([byte])::with_length(128) })
}

function windowed(mutable t: &testing::T, mutable h: &HashSet, k: Key) {
    if GOARCH == "wasm" {
        t.skip("Too slow on wasm")
    }
    if ptr_size == 4 {
        t.skip("Flaky on 32-bit systems")
    }
    if testing::short() {
        t.skip("Skipping in short mode")
    }
    const BITS = 16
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

//go:linkname test_smhasher_text runtime.TestSmhasherText
// All keys of the form prefix + [A-Za-z0-9]*N + suffix.
export function test_smhasher_text(mutable t: &testing::T) {
    if testing::short() {
        t.skip("Skipping in short mode")
    }
    t.parallel()
    let h = new_hash_set()
    text(t, h, "Foo", "Bar")
    text(t, h, "FooBar", "")
    text(t, h, "", "FooBar")
}

function text(t: &testing::T, mutable h: &HashSet, prefix: string, suffix: string) {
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

//go:linkname test_smhasher_seed runtime.TestSmhasherSeed
// Make sure different seed values generate different hashes.
export function test_smhasher_seed(t: &testing::T) {
    let mutable h = new_hash_set()
    const N = 100000
    let s = "hello"
    {
        let mutable i = 0
        while i < N {
            h.add_s_seed(s, i as uintptr)
            i += 1
        }
    }
    h.check(t)
}

//go:linkname test_issue66841 runtime.TestIssue66841
export function test_issue66841(mutable t: &testing::T) {
    if *use_aeshash and os::getenv("TEST_ISSUE_66841") == "" {
        let mutable cmd = testenv::clean_cmd_env(testenv::command(t, testenv::executable(t), "-test.run=^TestIssue66841$"))
        cmd.env = cmd.env.appending_all(["GODEBUG=cpu.aes=off", "TEST_ISSUE_66841=1"])
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.errorf("%s", out as string)
        }
    }
    let mutable h = new_hash_set()
    let b: [byte; 16] = ([byte; 16])::zero()
    binary::little_endian.put_uint64(b[..<8], 0xe7037ed1a0b428db)
    {
        let mutable i = 0
        while i < 1000 {
            binary::little_endian.put_uint64(b[8..], i as uint64)
            h.add_b(b[..])
            i += 1
        }
    }
    h.check(t)
}

// size of the hash output (32 or 64 bits)
const HASH_SIZE = 32 + (((~(0 as uintptr) >> 63) << 5) as integer)

//go:linkname rand_bytes runtime.randBytes
function rand_bytes(mutable r: &rand::Rand, mutable b: [byte]) {
    for i in 0..<b.length() {
        b[i] = r.uint32() as byte
    }
}

//go:linkname benchmark_hash runtime.benchmarkHash
function benchmark_hash(mutable b: &testing::B, n: integer) {
    let s = strings::repeat("A", n)
    {
        let mutable i = 0
        while i < b.n {
            string_hash(s, 0)
            i += 1
        }
    }
    b.set_bytes(n as int64)
}

//go:linkname benchmark_hash5 runtime.BenchmarkHash5
export function benchmark_hash5(b: &testing::B) {
    benchmark_hash(b, 5)
}

//go:linkname benchmark_hash16 runtime.BenchmarkHash16
export function benchmark_hash16(b: &testing::B) {
    benchmark_hash(b, 16)
}

//go:linkname benchmark_hash64 runtime.BenchmarkHash64
export function benchmark_hash64(b: &testing::B) {
    benchmark_hash(b, 64)
}

//go:linkname benchmark_hash1024 runtime.BenchmarkHash1024
export function benchmark_hash1024(b: &testing::B) {
    benchmark_hash(b, 1024)
}

//go:linkname benchmark_hash65536 runtime.BenchmarkHash65536
export function benchmark_hash65536(b: &testing::B) {
    benchmark_hash(b, 65536)
}

//go:linkname test_array_hash runtime.TestArrayHash
export function test_array_hash(mutable t: &testing::T) {
    let f = function() {
        // Make the key type at most 128 bytes. Otherwise,
        // we get an allocation per key.
        type Key = [string; 8]
        let mutable m = ({Key: boolean})::with_capacity(70)
        {
            let mutable i = 0
            while i < 256 {
                let mutable k: Key = Key::zero()
                let mutable cnt = 0
                {
                    let mutable j = 0 as uint
                    while j < 8 {
                        if (i >> j) & 1 != 0 {
                            k[j] = "foo"
                            cnt += 1
                        }
                        j += 1
                    }
                }
                if cnt == 4 {
                    m[k] = true
                }
                i += 1
            }
        }
        if m.length() != 70 {
            t.errorf("bad test: (8 choose 4) should be 70, not %d", m.length())
        }
    }
    {
        let n = testing::allocs_per_run(10, f)
        if n > 6 {
            t.errorf("too many allocs %f - hash not balanced", n)
        }
    }
}

//go:linkname test_struct_hash runtime.TestStructHash
export function test_struct_hash(mutable t: &testing::T) {
    let f = function() {
        struct Key {
            a: string,
            b: string,
            c: string,
            d: string,
            e: string,
            f: string,
            g: string,
            h: string,
        }
        let mutable m = ({Key: boolean})::with_capacity(70)
        {
            let mutable i = 0
            while i < 256 {
                let mutable k = Key {}
                let mutable cnt = 0
                if i & 1 != 0 {
                    k.a = "foo"
                    cnt += 1
                }
                if i & 2 != 0 {
                    k.b = "foo"
                    cnt += 1
                }
                if i & 4 != 0 {
                    k.c = "foo"
                    cnt += 1
                }
                if i & 8 != 0 {
                    k.d = "foo"
                    cnt += 1
                }
                if i & 16 != 0 {
                    k.e = "foo"
                    cnt += 1
                }
                if i & 32 != 0 {
                    k.f = "foo"
                    cnt += 1
                }
                if i & 64 != 0 {
                    k.g = "foo"
                    cnt += 1
                }
                if i & 128 != 0 {
                    k.h = "foo"
                    cnt += 1
                }
                if cnt == 4 {
                    m[k] = true
                }
                i += 1
            }
        }
        if m.length() != 70 {
            t.errorf("bad test: (8 choose 4) should be 70, not %d", m.length())
        }
    }
    {
        let n = testing::allocs_per_run(10, f)
        if n > 6 {
            t.errorf("too many allocs %f - hash not balanced", n)
        }
    }
}

let mutable sink: uint64

//go:linkname benchmark_aligned_load runtime.BenchmarkAlignedLoad
export function benchmark_aligned_load(b: &testing::B) {
    let mutable buf: [byte; 16] = ([byte; 16])::zero()
    let p = (&buf[0]) as unsafe::Pointer
    let mutable s: uint64 = 0
    {
        let mutable i = 0
        while i < b.n {
            s += read_unaligned64(p)
            i += 1
        }
    }
    sink = s
}

//go:linkname benchmark_unaligned_load runtime.BenchmarkUnalignedLoad
export function benchmark_unaligned_load(b: &testing::B) {
    let mutable buf: [byte; 16] = ([byte; 16])::zero()
    let p = (&buf[1]) as unsafe::Pointer
    let mutable s: uint64 = 0
    {
        let mutable i = 0
        while i < b.n {
            s += read_unaligned64(p)
            i += 1
        }
    }
    sink = s
}

//go:linkname test_collisions runtime.TestCollisions
export function test_collisions(mutable t: &testing::T) {
    if testing::short() {
        t.skip("Skipping in short mode")
    }
    t.parallel()
    {
        let mutable i = 0
        while i < 16 {
            {
                let mutable j = 0
                while j < 16 {
                    if j == i {
                        j += 1
                        continue
                    }
                    let mutable a: [byte; 16] = ([byte; 16])::zero()
                    let mutable m = ({uint16: struct {}})::with_capacity(1 << 16)
                    {
                        let mutable n = 0
                        while n < 1 << 16 {
                            a[i] = n as byte
                            a[j] = (n >> 8) as byte
                            m[bytes_hash(a[..], 0) as uint16] = struct {}
                            n += 1
                        }
                    }
                    let avg = 41427
                    let std_dev = 123
                    if m.length() < avg - 40 * std_dev or m.length() > avg + 40 * std_dev {
                        t.errorf("bad number of collisions i=%d j=%d outputs=%d out of 65536\n", i, j, m.length())
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
}
