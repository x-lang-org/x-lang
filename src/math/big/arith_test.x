// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file defines tests of consistent behavior between assembly and Go versions of basic operators,
// as well as tests of pure Go implementations.

// X 0.0.2 — src/math/big/arith_test.x
module big

import fmt
import internal.testenv
import iter
import math.bits
import math.rand.v2 as rand
import slices
import strings
import testing
import unsafe as _

//x:linkname is_race_builder math/big.isRaceBuilder
let is_race_builder = strings::has_suffix(testenv::builder(), "-race")

let words4: [Word] = [0, 1, M - 1, M]

let words2: [Word] = [0, M]

let muls: [Word] = [0, 1, 2, 3, 4, 5, M / 4, M / 2, M - 3, M - 2, M - 1, M]

let adds: [Word] = [0, 1, M - 1, M]

let shifts: [uint] = [1, 2, 3, W / 4 - 1, W / 4, W / 4 + 1, W / 2 - 1, W / 2, W / 2 + 1, W - 3, W - 2, W - 1]

//x:linkname test_add_vv math/big.TestAddVV
export function test_add_vv(t: &testing::T) {
    test_vv(t, "addVV", add_vv, add_vv_g)
}

//x:linkname test_sub_vv math/big.TestSubVV
export function test_sub_vv(t: &testing::T) {
    test_vv(t, "subVV", sub_vv, sub_vv_g)
}

//x:linkname test_add_vw math/big.TestAddVW
export function test_add_vw(t: &testing::T) {
    test_vw(t, "addVW", add_vw, add_vw_ref, words4)
}

//x:linkname test_sub_vw math/big.TestSubVW
export function test_sub_vw(t: &testing::T) {
    test_vw(t, "subVW", sub_vw, sub_vw_ref, words4)
}

//x:linkname test_lsh_vu math/big.TestLshVU
export function test_lsh_vu(t: &testing::T) {
    test_vu(t, "lshVU", lsh_vu, lsh_vu_g, shifts)
}

//x:linkname test_rsh_vu math/big.TestRshVU
export function test_rsh_vu(t: &testing::T) {
    test_vu(t, "rshVU", rsh_vu, rsh_vu_g, shifts)
}

//x:linkname test_mul_add_vww math/big.TestMulAddVWW
export function test_mul_add_vww(t: &testing::T) {
    test_vww(t, "mulAddVWW", mul_add_vww, mul_add_vww_g, muls)
}

//x:linkname test_add_mul_vvww math/big.TestAddMulVVWW
export function test_add_mul_vvww(t: &testing::T) {
    test_vvww(t, "addMulVVWW", add_mul_vvww, add_mul_vvww_g, muls, adds)
}

//x:linkname test_vv math/big.testVV
function test_vv(mutable t: &testing::T, name: string, fn: ([Word], [Word], [Word]) -> Word, ref: ([Word], [Word], [Word]) -> Word) {
    for size in 0..<100 {
        let xx = ([Word])::with_length(1 + size + 1)
        let yy = ([Word])::with_length(1 + size + 1)
        let zz = ([Word])::with_length(1 + size + 1)
        let mutable words = words4
        if size > 5 {
            words = words2
        }
        if size > 10 {
            words = nil
        }
        for x in nats(words, size) {
            for y in nats(words, size) {
                let want_z = ([Word])::with_length(size)
                let want_c = ref(want_z, x, y)
                for inplace in (([boolean]) { false, true }) {
                    let mutable name = name
                    if inplace {
                        name = "in-place " + name
                    }
                    set_slice(xx, 1, x)
                    set_slice(yy, 2, y)
                    let mutable zz = zz
                    if inplace {
                        zz = xx
                    } else {
                        for i in 0..<zz.length() {
                            zz[i] = 0x9876
                        }
                    }
                    set_slice(zz, 3, nil)
                    let c = fn(zz[1..<1 + size], xx[1..<1 + size], yy[1..<1 + size])
                    if not slices::equal(zz[1..<1 + size], want_z) or c != want_c {
                        t.errorf("%s(%#x, %#x) = %#x, %#x, want %#x, %#x", name, x, y, zz[1..<1 + size], c, want_z, want_c)
                    }
                    if not inplace {
                        check_slice(t, name, "x", xx, 1, x)
                    }
                    check_slice(t, name, "y", yy, 2, y)
                    check_slice(t, name, "z", zz, 3, nil)
                    if t.failed() {
                        t.fail_now()
                    }
                }
            }
        }
    }
}

//x:linkname test_vv2 math/big.testVV2
function test_vv2(mutable t: &testing::T, name: string, fn: ([Word], [Word], [Word], [Word]) -> (Word, Word), ref: ([Word], [Word], [Word], [Word]) -> (Word, Word)) {
    for size in 0..<100 {
        let xx = ([Word])::with_length(1 + size + 1)
        let yy = ([Word])::with_length(1 + size + 1)
        let zz1 = ([Word])::with_length(1 + size + 1)
        let zz2 = ([Word])::with_length(1 + size + 1)
        let mutable words = words4
        if size > 5 {
            words = words2
        }
        if size > 10 {
            words = nil
        }
        for x in nats(words, size) {
            for y in nats(words, size) {
                let want_z1 = ([Word])::with_length(size)
                let want_z2 = ([Word])::with_length(size)
                let (want_c1, want_c2) = ref(want_z1, want_z2, x, y)
                for inplace in (([boolean]) { false, true }) {
                    let mutable name = name
                    if inplace {
                        name = "in-place " + name
                    }
                    set_slice(xx, 1, x)
                    set_slice(yy, 2, y)
                    let mutable zz1 = zz1
                    let mutable zz2 = zz2
                    if inplace {
                        zz1 = xx
                        zz2 = yy
                    } else {
                        for i in 0..<zz1.length() {
                            zz1[i] = 0x9876
                        }
                        for i in 0..<zz2.length() {
                            zz2[i] = 0x8765
                        }
                    }
                    set_slice(zz1, 3, nil)
                    set_slice(zz2, 4, nil)
                    let (c1, c2) = fn(zz1[1..<1 + size], zz2[1..<1 + size], xx[1..<1 + size], yy[1..<1 + size])
                    if not slices::equal(zz1[1..<1 + size], want_z1) or not slices::equal(zz2[1..<1 + size], want_z2) or c1 != want_c1 or c2 != want_c2 {
                        t.errorf("%s(%#x, %#x) = %#x, %#x, %#x, %#x, want %#x, %#x, %#x, %#x", name, x, y, zz1[1..<1 + size], zz2[1..<1 + size], c1, c2, want_z1, want_z2, want_c1, want_c2)
                    }
                    if not inplace {
                        check_slice(t, name, "x", xx, 1, x)
                        check_slice(t, name, "y", yy, 2, y)
                    }
                    check_slice(t, name, "z1", zz1, 3, nil)
                    check_slice(t, name, "z2", zz2, 4, nil)
                    if t.failed() {
                        t.fail_now()
                    }
                }
            }
        }
    }
}

//x:linkname test_vw math/big.testVW
function test_vw(mutable t: &testing::T, name: string, fn: ([Word], [Word], Word) -> Word, ref: ([Word], [Word], Word) -> Word, ws: [Word]) {
    const MAGIC0 = 0x123450
    const MAGIC1 = 0x543210
    for size in 0..<100 {
        let xx = ([Word])::with_length(1 + size + 1)
        let zz = ([Word])::with_length(1 + size + 1)
        let mutable words = words4
        if size > 5 {
            words = words2
        }
        if size > 10 {
            words = nil
        }
        for x in nats(words, size) {
            for w in ws {
                let want_z = ([Word])::with_length(size)
                let want_c = ref(want_z, x, w)
                xx[1..].copy_from(x)
                for inplace in (([boolean]) { false, true }) {
                    let mutable name = name
                    if inplace {
                        name = "in-place " + name
                    }
                    set_slice(xx, 1, x)
                    let mutable zz = zz
                    if inplace {
                        zz = xx
                    } else {
                        for i in 0..<zz.length() {
                            zz[i] = 0x9876
                        }
                    }
                    set_slice(zz, 2, nil)
                    let c = fn(zz[1..<1 + size], xx[1..<1 + size], w)
                    if not slices::equal(zz[1..<1 + size], want_z) or c != want_c {
                        t.errorf("%s(%#x, %#x) = %#x, %#x, want %#x, %#x", name, x, w, zz[1..<1 + size], c, want_z, want_c)
                    }
                    if not inplace {
                        check_slice(t, name, "x", xx, 1, x)
                    }
                    check_slice(t, name, "z", zz, 2, nil)
                    if t.failed() {
                        t.fail_now()
                    }
                }
            }
        }
    }
}

//x:linkname test_vu math/big.testVU
function test_vu(t: &testing::T, name: string, fn: ([Word], [Word], uint) -> Word, ref: ([Word], [Word], uint) -> Word, ys: [uint]) {
    let mutable wys = ([Word])::with_length(ys.length())
    for (i, y) in ys {
        wys[i] = y as Word
    }
    test_vw(t, name, function(z: [Word], x: [Word], y: Word) -> Word {
        return fn(z, x, y as uint)
    }, function(z: [Word], x: [Word], y: Word) -> Word {
        return ref(z, x, y as uint)
    }, wys)
}

//x:linkname test_vww math/big.testVWW
function test_vww(mutable t: &testing::T, name: string, fn: ([Word], [Word], Word, Word) -> Word, ref: ([Word], [Word], Word, Word) -> Word, ys: [Word]) {
    const MAGIC0 = 0x123450
    const MAGIC1 = 0x543210
    for size in 0..<100 {
        let xx = ([Word])::with_length(1 + size + 1)
        let zz = ([Word])::with_length(1 + size + 1)
        let mutable words = words4
        if size > 5 {
            words = words2
        }
        if size > 10 {
            words = nil
        }
        for x in nats(words, size) {
            for y in ys {
                for r in ys {
                    let want_z = ([Word])::with_length(size)
                    let want_c = ref(want_z, x, y, r)
                    xx[1..].copy_from(x)
                    for inplace in (([boolean]) { false, true }) {
                        let mutable name = name
                        if inplace {
                            name = "in-place " + name
                        }
                        set_slice(xx, 1, x)
                        let mutable zz = zz
                        if inplace {
                            zz = xx
                        } else {
                            for i in 0..<zz.length() {
                                zz[i] = 0x9876
                            }
                        }
                        set_slice(zz, 2, nil)
                        let c = fn(zz[1..<1 + size], xx[1..<1 + size], y, r)
                        if not slices::equal(zz[1..<1 + size], want_z) or c != want_c {
                            t.errorf("%s(%#x, %#x, %#x) = %#x, %#x, want %#x, %#x", name, x, y, r, zz[1..<1 + size], c, want_z, want_c)
                        }
                        if not inplace {
                            check_slice(t, name, "x", xx, 1, x)
                        }
                        check_slice(t, name, "z", zz, 2, nil)
                        if t.failed() {
                            t.fail_now()
                        }
                    }
                }
            }
        }
    }
}

//x:linkname test_vvu math/big.testVVU
function test_vvu(mutable t: &testing::T, name: string, fn: ([Word], [Word], [Word], uint) -> Word, ref: ([Word], [Word], [Word], uint) -> Word, shifts: [uint]) {
    for size in 0..<100 {
        let xx = ([Word])::with_length(1 + size + 1)
        let yy = ([Word])::with_length(1 + size + 1)
        let zz = ([Word])::with_length(1 + size + 1)
        let mutable words = words4
        if size > 5 {
            words = words2
        }
        if size > 10 {
            words = nil
        }
        for x in nats(words, size) {
            for y in nats(words, size) {
                for s in shifts {
                    let want_z = ([Word])::with_length(size)
                    let want_c = ref(want_z, x, y, s)
                    for inplace in (([boolean]) { false, true }) {
                        let mutable name = name
                        if inplace {
                            name = "in-place " + name
                        }
                        set_slice(xx, 1, x)
                        set_slice(yy, 2, y)
                        let mutable zz = zz
                        if inplace {
                            zz = xx
                        } else {
                            for i in 0..<zz.length() {
                                zz[i] = 0x9876
                            }
                        }
                        set_slice(zz, 3, nil)
                        let c = fn(zz[1..<1 + size], xx[1..<1 + size], yy[1..<1 + size], s)
                        if not slices::equal(zz[1..<1 + size], want_z) or c != want_c {
                            t.errorf("%s(%#x, %#x, %#x) = %#x, %#x, want %#x, %#x", name, x, y, s, zz[1..<1 + size], c, want_z, want_c)
                        }
                        if not inplace {
                            check_slice(t, name, "x", xx, 1, x)
                        }
                        check_slice(t, name, "y", yy, 2, y)
                        check_slice(t, name, "z", zz, 3, nil)
                        if t.failed() {
                            t.fail_now()
                        }
                    }
                }
            }
        }
    }
}

//x:linkname test_vvww math/big.testVVWW
function test_vvww(mutable t: &testing::T, name: string, fn: ([Word], [Word], [Word], Word, Word) -> Word, ref: ([Word], [Word], [Word], Word, Word) -> Word, ms: [Word], as: [Word]) {
    for size in 0..<100 {
        let zz = ([Word])::with_length(1 + size + 1)
        let xx = ([Word])::with_length(1 + size + 1)
        let yy = ([Word])::with_length(1 + size + 1)
        let mutable words = words4
        if size > 3 {
            words = words2
        }
        if size > 7 {
            words = nil
        }
        for x in nats(words, size) {
            for y in nats(words, size) {
                for m in ms {
                    for a in as {
                        let want_z = ([Word])::with_length(size)
                        let want_c = ref(want_z, x, y, m, a)
                        for inplace in (([boolean]) { false, true }) {
                            let mutable name = name
                            if inplace {
                                name = "in-place " + name
                            }
                            set_slice(xx, 1, x)
                            set_slice(yy, 2, y)
                            let mutable zz = zz
                            if inplace {
                                zz = xx
                            } else {
                                for i in 0..<zz.length() {
                                    zz[i] = 0x9876
                                }
                            }
                            set_slice(zz, 3, nil)
                            let c = fn(zz[1..<1 + size], xx[1..<1 + size], yy[1..<1 + size], m, a)
                            if not slices::equal(zz[1..<1 + size], want_z) or c != want_c {
                                t.errorf("%s(%#x, %#x, %#x, %#x) = %#x, %#x, want %#x, %#x", name, x, y, m, a, zz[1..<1 + size], c, want_z, want_c)
                            }
                            if not inplace {
                                check_slice(t, name, "x", xx, 1, x)
                            }
                            check_slice(t, name, "y", yy, 2, y)
                            check_slice(t, name, "z", zz, 3, nil)
                            if t.failed() {
                                t.fail_now()
                            }
                        }
                    }
                }
            }
        }
    }
}

const MAGIC0 = 0x123450

const MAGIC1 = 0x543210

//x:linkname set_slice math/big.setSlice
// set_slice sets x[1:x.length()-1] to orig, leaving magic values in x[0] and x[x.length()-1]
// so that we can tell if routines accidentally write before or after the data.
function set_slice(mutable x: [Word], id: Word, orig: [Word]) {
    x[0] = MAGIC0 + id
    x[1..<x.length() - 1].copy_from(orig)
    x[x.length() - 1] = MAGIC1 + id
}

//x:linkname check_slice math/big.checkSlice
// check_slice checks that the magic values left by setSlices are still there.
// If orig != nil, it also checks that the actual data in x is unmodified since setSlice.
function check_slice(mutable t: &testing::T, name: string, val: string, x: [Word], id: Word, orig: [Word]) {
    if x[0] != MAGIC0 + id {
        t.errorf("%s smashed %s[-1]", name, val)
    }
    if x[x.length() - 1] != MAGIC1 + id {
        t.errorf("%s smashed %s[len(%s)]", name, val, val)
    }
    if orig != nil and not slices::equal(x[1..<x.length() - 1], orig) {
        t.errorf("%s smashed %s: have %d, want %d", name, val, x[1..<x.length() - 1], orig)
    }
}

// nats returns a sequence of interesting nats of the given size:
// - all 0
// - all ^0
// - all possible combinations of words
// - ten random values
function nats(words: [Word], size: integer) -> iter::Seq<[Word]> {
    return function(yield: ([Word]) -> boolean) {
        if size == 0 {
            yield(nil)
            return
        }
        let mutable w = ([Word])::with_length(size)
        for i in 0..<w.length() {
            w[i] = 0
        }
        if not yield(w) {
            return
        }
        for i in 0..<w.length() {
            w[i] = M
        }
        if not yield(w) {
            return
        }
        let mutable generate: (integer) -> boolean = nil
        generate = function(i: integer) -> boolean {
            if i >= w.length() {
                return yield(w)
            }
            for _range_v in words {
                w[i] = _range_v
                if not generate(i + 1) {
                    return false
                }
            }
            return true
        }
        if not generate(0) {
            return
        }
        for _ in 0..<10 {
            for i in 0..<w.length() {
                w[i] = rnd.uint() as Word
            }
            if not yield(w) {
                return
            }
        }
    }
}

// Always the same seed for reproducible results.
let mutable rnd = rand::new(rand::new_pcg(1, 2))

//x:linkname rnd_w math/big.rndW
function rnd_w() -> Word {
    return rnd.uint() as Word
}

//x:linkname rnd_v math/big.rndV
function rnd_v(n: integer) -> [Word] {
    let mutable v = ([Word])::with_length(n)
    for i in 0..<v.length() {
        v[i] = rnd_w()
    }
    return v
}

//x:linkname make_word_vec math/big.makeWordVec
// Construct a vector comprising the same word, usually '0' or 'maximum uint'
function make_word_vec(e: Word, n: integer) -> [Word] {
    let mutable v = ([Word])::with_length(n)
    for i in 0..<v.length() {
        v[i] = e
    }
    return v
}

struct ArgVU {
    d: [Word],
    l: uint,
    xp: uint,
    zp: uint,
    s: uint,
    r: [Word],
    c: Word,
    m: string,
}

//x:linkname arglsh_vu_in math/big.arglshVUIn
let arglsh_vu_in: [Word] = [1, 2, 4, 8, 16, 32, 64, 0, 0, 0]

//x:linkname arglsh_v_ur0 math/big.arglshVUr0
let arglsh_v_ur0: [Word] = [1, 2, 4, 8, 16, 32, 64]

//x:linkname arglsh_v_ur1 math/big.arglshVUr1
let arglsh_v_ur1: [Word] = [2, 4, 8, 16, 32, 64, 128]

//x:linkname arglsh_v_ur_wm1 math/big.arglshVUrWm1
let arglsh_v_ur_wm1: [Word] = [1 << (W - 1), 0, 1, 2, 4, 8, 16]

//x:linkname arglsh_vu math/big.arglshVU
let arglsh_vu: [ArgVU] = [ArgVU {
    d: [1, M, M, M, M, M, 3 << (W - 2), 0],
    l: 7,
    xp: 0,
    zp: 0,
    s: 1,
    r: [2, M - 1, M, M, M, M, (1 << (W - 1)) + 1],
    c: 1,
    m: "complete overlap of lshVU",
}, ArgVU {
    d: [1, M, M, M, M, M, 3 << (W - 2), 0, 0, 0, 0],
    l: 7,
    xp: 0,
    zp: 3,
    s: 1,
    r: [2, M - 1, M, M, M, M, (1 << (W - 1)) + 1],
    c: 1,
    m: "partial overlap by half of lshVU",
}, ArgVU {
    d: [1, M, M, M, M, M, 3 << (W - 2), 0, 0, 0, 0, 0, 0, 0],
    l: 7,
    xp: 0,
    zp: 6,
    s: 1,
    r: [2, M - 1, M, M, M, M, (1 << (W - 1)) + 1],
    c: 1,
    m: "partial overlap by 1 Word of lshVU",
}, ArgVU {
    d: [1, M, M, M, M, M, 3 << (W - 2), 0, 0, 0, 0, 0, 0, 0, 0],
    l: 7,
    xp: 0,
    zp: 7,
    s: 1,
    r: [2, M - 1, M, M, M, M, (1 << (W - 1)) + 1],
    c: 1,
    m: "no overlap of lshVU",
}, ArgVU {
    d: arglsh_vu_in,
    l: 7,
    xp: 0,
    zp: 0,
    s: 1,
    r: arglsh_v_ur1,
    c: 0,
    m: "complete overlap of lshVU and shift of 1",
}, ArgVU {
    d: arglsh_vu_in,
    l: 7,
    xp: 0,
    zp: 0,
    s: W - 1,
    r: arglsh_v_ur_wm1,
    c: 32,
    m: "complete overlap of lshVU and shift of _W - 1",
}, ArgVU {
    d: arglsh_vu_in,
    l: 7,
    xp: 0,
    zp: 1,
    s: 1,
    r: arglsh_v_ur1,
    c: 0,
    m: "partial overlap by 6 Words of lshVU and shift of 1",
}, ArgVU {
    d: arglsh_vu_in,
    l: 7,
    xp: 0,
    zp: 1,
    s: W - 1,
    r: arglsh_v_ur_wm1,
    c: 32,
    m: "partial overlap by 6 Words of lshVU and shift of _W - 1",
}, ArgVU {
    d: arglsh_vu_in,
    l: 7,
    xp: 0,
    zp: 2,
    s: 1,
    r: arglsh_v_ur1,
    c: 0,
    m: "partial overlap by 5 Words of lshVU and shift of 1",
}, ArgVU {
    d: arglsh_vu_in,
    l: 7,
    xp: 0,
    zp: 2,
    s: W - 1,
    r: arglsh_v_ur_wm1,
    c: 32,
    m: "partial overlap by 5 Words of lshVU abd shift of _W - 1",
}, ArgVU {
    d: arglsh_vu_in,
    l: 7,
    xp: 0,
    zp: 3,
    s: 1,
    r: arglsh_v_ur1,
    c: 0,
    m: "partial overlap by 4 Words of lshVU and shift of 1",
}, ArgVU {
    d: arglsh_vu_in,
    l: 7,
    xp: 0,
    zp: 3,
    s: W - 1,
    r: arglsh_v_ur_wm1,
    c: 32,
    m: "partial overlap by 4 Words of lshVU and shift of _W - 1",
}]

//x:linkname argrsh_vu_in math/big.argrshVUIn
let argrsh_vu_in: [Word] = [0, 0, 0, 1, 2, 4, 8, 16, 32, 64]

//x:linkname argrsh_v_ur0 math/big.argrshVUr0
let argrsh_v_ur0: [Word] = [1, 2, 4, 8, 16, 32, 64]

//x:linkname argrsh_v_ur1 math/big.argrshVUr1
let argrsh_v_ur1: [Word] = [0, 1, 2, 4, 8, 16, 32]

//x:linkname argrsh_v_ur_wm1 math/big.argrshVUrWm1
let argrsh_v_ur_wm1: [Word] = [4, 8, 16, 32, 64, 128, 0]

//x:linkname argrsh_vu math/big.argrshVU
let argrsh_vu: [ArgVU] = [ArgVU {
    d: [0, 3, M, M, M, M, M, 1 << (W - 1)],
    l: 7,
    xp: 1,
    zp: 1,
    s: 1,
    r: [(1 << (W - 1)) + 1, M, M, M, M, M >> 1, 1 << (W - 2)],
    c: 1 << (W - 1),
    m: "complete overlap of rshVU",
}, ArgVU {
    d: [0, 0, 0, 0, 3, M, M, M, M, M, 1 << (W - 1)],
    l: 7,
    xp: 4,
    zp: 1,
    s: 1,
    r: [(1 << (W - 1)) + 1, M, M, M, M, M >> 1, 1 << (W - 2)],
    c: 1 << (W - 1),
    m: "partial overlap by half of rshVU",
}, ArgVU {
    d: [0, 0, 0, 0, 0, 0, 0, 3, M, M, M, M, M, 1 << (W - 1)],
    l: 7,
    xp: 7,
    zp: 1,
    s: 1,
    r: [(1 << (W - 1)) + 1, M, M, M, M, M >> 1, 1 << (W - 2)],
    c: 1 << (W - 1),
    m: "partial overlap by 1 Word of rshVU",
}, ArgVU {
    d: [0, 0, 0, 0, 0, 0, 0, 0, 3, M, M, M, M, M, 1 << (W - 1)],
    l: 7,
    xp: 8,
    zp: 1,
    s: 1,
    r: [(1 << (W - 1)) + 1, M, M, M, M, M >> 1, 1 << (W - 2)],
    c: 1 << (W - 1),
    m: "no overlap of rshVU",
}, ArgVU {
    d: argrsh_vu_in,
    l: 7,
    xp: 3,
    zp: 3,
    s: 1,
    r: argrsh_v_ur1,
    c: 1 << (W - 1),
    m: "complete overlap of rshVU and shift of 1",
}, ArgVU {
    d: argrsh_vu_in,
    l: 7,
    xp: 3,
    zp: 3,
    s: W - 1,
    r: argrsh_v_ur_wm1,
    c: 2,
    m: "complete overlap of rshVU and shift of _W - 1",
}, ArgVU {
    d: argrsh_vu_in,
    l: 7,
    xp: 3,
    zp: 2,
    s: 1,
    r: argrsh_v_ur1,
    c: 1 << (W - 1),
    m: "partial overlap by 6 Words of rshVU and shift of 1",
}, ArgVU {
    d: argrsh_vu_in,
    l: 7,
    xp: 3,
    zp: 2,
    s: W - 1,
    r: argrsh_v_ur_wm1,
    c: 2,
    m: "partial overlap by 6 Words of rshVU and shift of _W - 1",
}, ArgVU {
    d: argrsh_vu_in,
    l: 7,
    xp: 3,
    zp: 1,
    s: 1,
    r: argrsh_v_ur1,
    c: 1 << (W - 1),
    m: "partial overlap by 5 Words of rshVU and shift of 1",
}, ArgVU {
    d: argrsh_vu_in,
    l: 7,
    xp: 3,
    zp: 1,
    s: W - 1,
    r: argrsh_v_ur_wm1,
    c: 2,
    m: "partial overlap by 5 Words of rshVU and shift of _W - 1",
}, ArgVU {
    d: argrsh_vu_in,
    l: 7,
    xp: 3,
    zp: 0,
    s: 1,
    r: argrsh_v_ur1,
    c: 1 << (W - 1),
    m: "partial overlap by 4 Words of rshVU and shift of 1",
}, ArgVU {
    d: argrsh_vu_in,
    l: 7,
    xp: 3,
    zp: 0,
    s: W - 1,
    r: argrsh_v_ur_wm1,
    c: 2,
    m: "partial overlap by 4 Words of rshVU and shift of _W - 1",
}]

//x:linkname test_shift_func math/big.testShiftFunc
function test_shift_func(mutable t: &testing::T, f: ([Word], [Word], uint) -> Word, a: ArgVU) {
    let b = ([Word])::with_length(a.d.length())
    b.copy_from(a.d)
    let z = b[a.zp..<a.zp + a.l]
    let x = b[a.xp..<a.xp + a.l]
    let c = f(z, x, a.s)
    for (i, zi) in z {
        if zi != a.r[i] {
            t.errorf("d := %v, %s (d[%d:%d], d[%d:%d], %d)\n\tgot z[%d] = %#x; want %#x", a.d, a.m, a.zp, a.zp + a.l, a.xp, a.xp + a.l, a.s, i, zi, a.r[i])
            break
        }
    }
    if c != a.c {
        t.errorf("d := %v, %s (d[%d:%d], d[%d:%d], %d)\n\tgot c = %#x; want %#x", a.d, a.m, a.zp, a.zp + a.l, a.xp, a.xp + a.l, a.s, c, a.c)
    }
}

//x:linkname test_shift_overlap math/big.TestShiftOverlap
export function test_shift_overlap(t: &testing::T) {
    for a in arglsh_vu {
        let arg = a
        test_shift_func(t, lsh_vu, arg)
    }
    for a in argrsh_vu {
        let arg = a
        test_shift_func(t, rsh_vu, arg)
    }
}

//x:linkname test_issue31084 math/big.TestIssue31084
export function test_issue31084(mutable t: &testing::T) {
    let mutable stk = get_stack()
    defer stk.free()
    // compute 10^n via 5^n << n.
    const N = 165
    let mutable p = (nil as Nat).exp_nn(stk, Nat { 5 }, Nat { N }, nil, false)
    p = p.lsh(p, N)
    let got = p.utoa(10) as string
    let want = "1" + strings::repeat("0", N)
    if got != want {
        t.errorf("lsh(%v, %v)\n\tgot  %s\n\twant %s", p, N, got, want)
    }
}

const ISSUE42838_VALUE = "159309191113245227702888039776771180559110455519261878607388585338616290151305816094308987472018268594098344692611135542392730712890625"

//x:linkname test_issue42838 math/big.TestIssue42838
export function test_issue42838(mutable t: &testing::T) {
    const S = 192
    let (mutable z, _, _, _) = (nil as Nat).scan_inner(strings::new_reader(ISSUE42838_VALUE), 0, false)
    z = z.lsh(z, S)
    let got = z.utoa(10) as string
    let want = "1" + strings::repeat("0", S)
    if got != want {
        t.errorf("lsh(%v, %v)\n\tgot  %s\n\twant %s", z, S, got, want)
    }
}

type FunVWW = ([Word], [Word], Word, Word) -> Word

struct ArgVWW {
    z: Nat,
    x: Nat,
    y: Word,
    r: Word,
    c: Word,
}

//x:linkname prod_vww math/big.prodVWW
let prod_vww: [ArgVWW] = [
    ArgVWW {}, ArgVWW { z: Nat { 0 }, x: Nat { 0 }, y: 0, r: 0, c: 0 },
    ArgVWW { z: Nat { 991 }, x: Nat { 0 }, y: 0, r: 991, c: 0 },
    ArgVWW { z: Nat { 0 }, x: Nat { M }, y: 0, r: 0, c: 0 },
    ArgVWW { z: Nat { 991 }, x: Nat { M }, y: 0, r: 991, c: 0 },
    ArgVWW { z: Nat { 0 }, x: Nat { 0 }, y: M, r: 0, c: 0 },
    ArgVWW { z: Nat { 991 }, x: Nat { 0 }, y: M, r: 991, c: 0 },
    ArgVWW { z: Nat { 1 }, x: Nat { 1 }, y: 1, r: 0, c: 0 },
    ArgVWW { z: Nat { 992 }, x: Nat { 1 }, y: 1, r: 991, c: 0 },
    ArgVWW { z: Nat { 22793 }, x: Nat { 991 }, y: 23, r: 0, c: 0 },
    ArgVWW { z: Nat { 22800 }, x: Nat { 991 }, y: 23, r: 7, c: 0 },
    ArgVWW { z: Nat { 0, 0, 0, 22793 }, x: Nat { 0, 0, 0, 991 }, y: 23, r: 0, c: 0 },
    ArgVWW { z: Nat { 7, 0, 0, 22793 }, x: Nat { 0, 0, 0, 991 }, y: 23, r: 7, c: 0 },
    ArgVWW { z: Nat { 0, 0, 0, 0 }, x: Nat { 7893475, 7395495, 798547395, 68943 }, y: 0, r: 0, c: 0 },
    ArgVWW { z: Nat { 991, 0, 0, 0 }, x: Nat { 7893475, 7395495, 798547395, 68943 }, y: 0, r: 991, c: 0 },
    ArgVWW { z: Nat { 0, 0, 0, 0 }, x: Nat { 0, 0, 0, 0 }, y: 894375984, r: 0, c: 0 },
    ArgVWW { z: Nat { 991, 0, 0, 0 }, x: Nat { 0, 0, 0, 0 }, y: 894375984, r: 991, c: 0 },
    ArgVWW { z: Nat { (M << 1) & M }, x: Nat { M }, y: 1 << 1, r: 0, c: M >> (W - 1) },
    ArgVWW { z: Nat { ((M << 1) & M) + 1 }, x: Nat { M }, y: 1 << 1, r: 1, c: M >> (W - 1) },
    ArgVWW { z: Nat { (M << 7) & M }, x: Nat { M }, y: 1 << 7, r: 0, c: M >> (W - 7) },
    ArgVWW { z: Nat { ((M << 7) & M) + (1 << 6) }, x: Nat { M }, y: 1 << 7, r: 1 << 6, c: M >> (W - 7) },
    ArgVWW { z: Nat { (M << 7) & M, M, M, M }, x: Nat { M, M, M, M }, y: 1 << 7, r: 0, c: M >> (W - 7) },
    ArgVWW { z: Nat { ((M << 7) & M) + (1 << 6), M, M, M }, x: Nat { M, M, M, M }, y: 1 << 7, r: 1 << 6, c: M >> (W - 7) }
]

//x:linkname test_fun_vww_inner math/big.testFunVWW
function test_fun_vww_inner(mutable t: &testing::T, msg: string, f: FunVWW, a: ArgVWW) {
    let z = Nat::with_length(a.z.length())
    let c = f(z, a.x, a.y, a.r)
    for (i, zi) in z {
        if zi != a.z[i] {
            t.errorf("%s%+v\n\tgot z[%d] = %#x; want %#x", msg, a, i, zi, a.z[i])
            break
        }
    }
    if c != a.c {
        t.errorf("%s%+v\n\tgot c = %#x; want %#x", msg, a, c, a.c)
    }
}

type FunWVW = ([Word], Word, [Word], Word) -> Word

struct ArgWVW {
    z: Nat,
    xn: Word,
    x: Nat,
    y: Word,
    r: Word,
}

//x:linkname test_fun_wvw math/big.testFunWVW
function test_fun_wvw(mutable t: &testing::T, msg: string, f: FunWVW, a: ArgWVW) {
    let z = Nat::with_length(a.z.length())
    let r = f(z, a.xn, a.x, a.y)
    if not slices::equal(z, a.z) or r != a.r {
        t.errorf("%s%+v\nhave %v, %v\nwant %v, %v", msg, a, z, r, a.z, a.r)
    } else {
        t.logf("%s%+v\ngood %v, %v", msg, a, z, r)
    }
}

//x:linkname test_fun_vww math/big.TestFunVWW
export function test_fun_vww(t: &testing::T) {
    for a in prod_vww {
        let arg = a
        test_fun_vww_inner(t, "mulAddVWW_g", mul_add_vww_g, arg)
        test_fun_vww_inner(t, "mulAddVWW", mul_add_vww, arg)
        if a.y != 0 and a.r < a.y {
            let arg = ArgWVW { z: a.x, xn: a.c, x: a.z, y: a.y, r: a.r }
            test_fun_wvw(t, "divWVW", div_wvw, arg)
        }
    }
}

//x:linkname mul_ww_tests math/big.mulWWTests
let mul_ww_tests: [struct { x: Word, y: Word, q: Word, r: Word }] = [struct { x: Word, y: Word, q: Word, r: Word } { x: M, y: M, q: M - 1, r: 1 }]

//x:linkname test_mul_ww math/big.TestMulWW
export function test_mul_ww(mutable t: &testing::T) {
    for (i, test) in mul_ww_tests {
        let (q, r) = mul_ww(test.x, test.y)
        if q != test.q or r != test.r {
            t.errorf("#%d got (%x, %x) want (%x, %x)", i, q, r, test.q, test.r)
        }
    }
}

//x:linkname mul_add_www_tests math/big.mulAddWWWTests
let mul_add_www_tests: [struct { x: Word, y: Word, c: Word, q: Word, r: Word }] = [struct { x: Word, y: Word, c: Word, q: Word, r: Word } { x: M, y: M, c: 0, q: M - 1, r: 1 }, struct { x: Word, y: Word, c: Word, q: Word, r: Word } { x: M, y: M, c: M, q: M, r: 0 }]

//x:linkname test_mul_add_www math/big.TestMulAddWWW
export function test_mul_add_www(mutable t: &testing::T) {
    for (i, test) in mul_add_www_tests {
        let (q, r) = mul_add_www_g(test.x, test.y, test.c)
        if q != test.q or r != test.r {
            t.errorf("#%d got (%x, %x) want (%x, %x)", i, q, r, test.q, test.r)
        }
    }
}

//x:linkname div_ww_tests math/big.divWWTests
let div_ww_tests: [struct { x1: Word, x0: Word, y: Word, q: Word, r: Word }] = [struct { x1: Word, x0: Word, y: Word, q: Word, r: Word } { x1: M >> 1, x0: 0, y: M, q: M >> 1, r: M >> 1 }, struct { x1: Word, x0: Word, y: Word, q: Word, r: Word } {
    x1: M - (1 << (W - 2)),
    x0: M,
    y: 3 << (W - 2),
    q: M,
    r: M - (1 << (W - 2)),
}]

const TESTS_NUMBER = 1 << 16

//x:linkname test_div_ww math/big.TestDivWW
export function test_div_ww(mutable t: &testing::T) {
    let mutable i = 0
    for (i, test) in div_ww_tests {
        let rec = reciprocal_word(test.y)
        let (q, r) = div_ww(test.x1, test.x0, test.y, rec)
        if q != test.q or r != test.r {
            t.errorf("#%d got (%x, %x) want (%x, %x)", i, q, r, test.q, test.r)
        }
    }
    while i < TESTS_NUMBER {
        let x1 = rnd_w()
        let x0 = rnd_w()
        let y = rnd_w()
        if x1 >= y {
            i += 1
            continue
        }
        let rec = reciprocal_word(y)
        let (q_got, r_got) = div_ww(x1, x0, y, rec)
        let (q_want, r_want) = bits::div(x1 as uint, x0 as uint, y as uint)
        if q_got as uint != q_want or r_got as uint != r_want {
            t.errorf("#%d got (%x, %x) want (%x, %x)", i, q_got, r_got, q_want, r_want)
        }
        i += 1
    }
}

//x:linkname bench_sizes math/big.benchSizes
// bench_sizes are the benchmark word sizes.
let bench_sizes = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 16, 32, 64, 100, 1000, 10_000, 100_000]

// A benchFunc is a function to be benchmarked.
// It takes one output buffer and two input buffers,
// but it does not have to use any of them.
type BenchFunc = ([Word], [Word], [Word]) -> unit

// bench runs benchmarks of fn for a variety of word sizes.
// It adds the given suffix (for example "/impl=go") to the benchmark names it creates,
// after a "/words=N" parameter. Putting words first makes it easier to run
// all benchmarks with a specific word size
// (go test -run=NONE '-bench=V/words=100$')
// even if different benchmarks have different numbers of other parameters.
function bench(mutable b: &testing::B, suffix: string, fn: BenchFunc) {
    for n in bench_sizes {
        if is_race_builder and n > 1e3 {
            continue
        }
        let mutable z: [Word] = nil
        let mutable x: [Word] = nil
        let mutable y: [Word] = nil
        b.run(fmt::sprintf("words=%d%s", n, suffix), function(mutable b: &testing::B) {
            if z == nil {
                z = ([Word])::with_length(n)
                x = rnd_v(n)
                y = rnd_v(n)
            }
            b.set_bytes((n * S) as int64)
            while b.loop() {
                fn(z, x, y)
            }
        })
    }
}

//x:linkname benchmark_copy_vv math/big.BenchmarkCopyVV
export function benchmark_copy_vv(b: &testing::B) {
    bench(b, "", bench_vv(copy_vv))
}

//x:linkname copy_vv math/big.copyVV
function copy_vv(z: [Word], x: [Word], y: [Word]) -> Word {
    z.copy_from(x)
    return 0
}

//x:linkname benchmark_arith_vv math/big.BenchmarkArithVV
export function benchmark_arith_vv(b: &testing::B) {
    bench(b, "", bench_vv(arith_vv))
}

//x:linkname arith_vv math/big.arithVV
function arith_vv(z: [Word], x: [Word], y: [Word]) -> Word {
    let mutable a: Word = 0
    let mutable b: Word = 0
    let mutable c: Word = 0
    let mutable d: Word = 0
    let mutable e: Word = 0
    let mutable f: Word = 0
    let mutable g: Word = 0
    let mutable h: Word = 0
    let mutable i: Word = 0
    let mutable j: Word = 0
    if z.length() >= 8 {
        (a, b, c, d, e, f, g, h, i, j) = (1, 2, 3, 4, 5, 6, 7, 8, 9, 10)
    }
    if z.length() < 10 {
        let mutable s = 0 as Word
        for zi in z {
            s += zi
        }
        return s
    }
    let mutable s = 0 as Word
    for _ in 0..<z.length() / 10 {
        s += a
        s += b
        s += c
        s += d
        s += e
        s += f
        s += g
        s += h
        s += i
        s += j
    }
    return s
}

//x:linkname benchmark_add_vv math/big.BenchmarkAddVV
export function benchmark_add_vv(b: &testing::B) {
    bench(b, "/impl=asm", bench_vv(add_vv))
    bench(b, "/impl=go", bench_vv(add_vv_g))
}

//x:linkname benchmark_sub_vv math/big.BenchmarkSubVV
export function benchmark_sub_vv(b: &testing::B) {
    bench(b, "/impl=asm", bench_vv(sub_vv))
    bench(b, "/impl=go", bench_vv(sub_vv_g))
}

//x:linkname bench_vv math/big.benchVV
function bench_vv(fn: ([Word], [Word], [Word]) -> Word) -> BenchFunc {
    return function(z: [Word], x: [Word], y: [Word]) {
        fn(z, x, y)
    }
}

//x:linkname benchmark_add_vw math/big.BenchmarkAddVW
export function benchmark_add_vw(b: &testing::B) {
    bench(b, "/data=random", bench_vw(add_vw, 123))
    bench(b, "/data=carry", bench_carry_vw(add_vw, ~(0 as Word), 1))
    bench(b, "/data=shortcut", bench_short_vw(add_vw, 123))
}

//x:linkname benchmark_sub_vw math/big.BenchmarkSubVW
export function benchmark_sub_vw(b: &testing::B) {
    bench(b, "/data=random", bench_vw(sub_vw, 123))
    bench(b, "/data=carry", bench_carry_vw(sub_vw, 0, 1))
    bench(b, "/data=shortcut", bench_short_vw(sub_vw, 123))
}

//x:linkname bench_vw math/big.benchVW
function bench_vw(fn: ([Word], [Word], Word) -> Word, w: Word) -> BenchFunc {
    return function(z: [Word], x: [Word], y: [Word]) {
        fn(z, x, w)
    }
}

//x:linkname bench_carry_vw math/big.benchCarryVW
function bench_carry_vw(fn: ([Word], [Word], Word) -> Word, xi: Word, w: Word) -> BenchFunc {
    return function(z: [Word], mutable x: [Word], y: [Word]) {
        if x[0] != w or (x.length() >= 2 and x[1] != w) {
            for i in 0..<x.length() {
                x[i] = xi
            }
        }
        fn(z, x, w)
    }
}

//x:linkname bench_short_vw math/big.benchShortVW
function bench_short_vw(fn: ([Word], [Word], Word) -> Word, w: Word) -> BenchFunc {
    return function(z: [Word], x: [Word], y: [Word]) {
        fn(x, x, w)
    }
}

//x:linkname benchmark_lsh_vu math/big.BenchmarkLshVU
export function benchmark_lsh_vu(b: &testing::B) {
    bench(b, "/impl=asm", bench_vu(lsh_vu, 3))
    bench(b, "/impl=go", bench_vu(lsh_vu_g, 3))
}

//x:linkname benchmark_rsh_vu math/big.BenchmarkRshVU
export function benchmark_rsh_vu(b: &testing::B) {
    bench(b, "/impl=asm", bench_vu(rsh_vu, 3))
    bench(b, "/impl=go", bench_vu(rsh_vu_g, 3))
}

//x:linkname bench_vu math/big.benchVU
function bench_vu(fn: ([Word], [Word], uint) -> Word, s: uint) -> BenchFunc {
    return function(z: [Word], x: [Word], y: [Word]) {
        fn(z, x, s)
    }
}

//x:linkname benchmark_mul_add_vww math/big.BenchmarkMulAddVWW
export function benchmark_mul_add_vww(b: &testing::B) {
    bench(b, "/impl=asm", bench_vww(mul_add_vww, 42, 100))
    bench(b, "/impl=go", bench_vww(mul_add_vww_g, 42, 100))
}

//x:linkname bench_vww math/big.benchVWW
function bench_vww(fn: ([Word], [Word], Word, Word) -> Word, w1: Word, w2: Word) -> BenchFunc {
    return function(z: [Word], x: [Word], y: [Word]) {
        fn(z, x, w1, w2)
    }
}

//x:linkname benchmark_add_mul_vvww math/big.BenchmarkAddMulVVWW
export function benchmark_add_mul_vvww(b: &testing::B) {
    bench(b, "/impl=asm", bench_vvww(add_mul_vvww, 42, 100))
    bench(b, "/impl=go", bench_vvww(add_mul_vvww_g, 42, 100))
}

//x:linkname bench_vvww math/big.benchVVWW
function bench_vvww(fn: ([Word], [Word], [Word], Word, Word) -> Word, w1: Word, w2: Word) -> BenchFunc {
    return function(z: [Word], x: [Word], y: [Word]) {
        fn(z, x, y, w1, w2)
    }
}

//x:linkname benchmark_div_wvw math/big.BenchmarkDivWVW
export function benchmark_div_wvw(b: &testing::B) {
    bench(b, "", bench_wvw(div_wvw, 100, 200))
}

//x:linkname bench_wvw math/big.benchWVW
function bench_wvw(fn: ([Word], Word, [Word], Word) -> Word, w1: Word, w2: Word) -> BenchFunc {
    return function(z: [Word], x: [Word], y: [Word]) {
        fn(z, w1, x, w2)
    }
}
