// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/mpallocbits_test.x
module runtime_test

import fmt
import math.rand
import runtime as .
import testing
import runtime as runtime_pkg

// Ensures that got and want are the same, and if not, reports
// detailed diff information.
function check_palloc_bits(mutable t: &testing::T, got: &PallocBits, want: &PallocBits) -> boolean {
    let d = diff_palloc_bits(got, want)
    if d.length() != 0 {
        t.errorf("%d range(s) different", d.length())
        for bits in d {
            t.logf("\t@ bit index %d", bits.i)
            t.logf("\t|  got: %s", stringify_palloc_bits(got, bits))
            t.logf("\t| want: %s", stringify_palloc_bits(want, bits))
        }
        return false
    }
    return true
}

// make_palloc_bits produces an initialized PallocBits by setting
// the ranges in s to 1 and the rest to zero.
function make_palloc_bits(s: [BitRange]) -> &PallocBits {
    let mutable b = &PallocBits::zero()
    for v in s {
        b.alloc_range(v.i, v.n)
    }
    return b
}

// Ensures that PallocBits.AllocRange works, which is a fundamental
// method used for testing and initialization since it's used by
// makePallocBits.
export function test_palloc_bits_alloc_range(mutable t: &testing::T) {
    let test = function(t: &testing::T, i: uint, n: uint, want: &PallocBits) {
        check_palloc_bits(t, make_palloc_bits([runtime_pkg::BitRange { i: i, n: n }]), want)
    }
    t.run("OneLow", function(t: &testing::T) {
        let mutable want = &PallocBits::zero()
        want[0] = 0x1
        test(t, 0, 1, want)
    })
    t.run("OneHigh", function(t: &testing::T) {
        let mutable want = &PallocBits::zero()
        want[PALLOC_CHUNK_PAGES / 64 - 1] = 1 << 63
        test(t, PALLOC_CHUNK_PAGES - 1, 1, want)
    })
    if PALLOC_CHUNK_PAGES >= 512 {
        t.run("Inner", function(t: &testing::T) {
            let mutable want = &PallocBits::zero()
            want[..][2] = 0x3e
            test(t, 129, 5, want)
        })
        t.run("Aligned", function(t: &testing::T) {
            let mutable want = &PallocBits::zero()
            want[..][2] = ~(0 as uint64)
            want[..][3] = ~(0 as uint64)
            test(t, 128, 128, want)
        })
        t.run("Begin", function(t: &testing::T) {
            let mutable want = &PallocBits::zero()
            want[..][0] = ~(0 as uint64)
            want[..][1] = ~(0 as uint64)
            want[..][2] = ~(0 as uint64)
            want[..][3] = ~(0 as uint64)
            want[..][4] = ~(0 as uint64)
            want[..][5] = 0x1
            test(t, 0, 321, want)
        })
        t.run("End", function(t: &testing::T) {
            let palloc_chunk_pages: uint = PALLOC_CHUNK_PAGES
            let mutable want = &PallocBits::zero()
            want[palloc_chunk_pages / 64 - 1] = ~(0 as uint64)
            want[palloc_chunk_pages / 64 - 2] = ~(0 as uint64)
            want[palloc_chunk_pages / 64 - 3] = ~(0 as uint64)
            want[palloc_chunk_pages / 64 - 4] = 1 << 63
            test(t, palloc_chunk_pages - (64 * 3 + 1), 64 * 3 + 1, want)
        })
    }
    t.run("All", function(t: &testing::T) {
        let mutable want = &PallocBits::zero()
        for i in 0..<want.length() {
            want[i] = ~(0 as uint64)
        }
        test(t, 0, PALLOC_CHUNK_PAGES, want)
    })
}

// Inverts every bit in the PallocBits.
function invert_palloc_bits(mutable b: &PallocBits) {
    for i in 0..<b.length() {
        b[i] = ~b[i]
    }
}

// Ensures two packed summaries are identical, and reports a detailed description
// of the difference if they're not.
function check_palloc_sum(t: testing::TB, got: PallocSum, want: PallocSum) {
    if got.start() != want.start() {
        t.errorf("inconsistent start: got %d, want %d", got.start(), want.start())
    }
    if got.max() != want.max() {
        t.errorf("inconsistent max: got %d, want %d", got.max(), want.max())
    }
    if got.end() != want.end() {
        t.errorf("inconsistent end: got %d, want %d", got.end(), want.end())
    }
}

export function test_malloc_bits_popcnt_range(mutable t: &testing::T) {
    struct Test {
        i: uint,
        n: uint,
        want: uint,
    }
    struct TestCase {
        init: [BitRange],
        tests: [Test],
    }
    let mutable tests: {string: TestCase} = {
        "None": TestCase { tests: [
            Test { i: 0, n: 1, want: 0 }, Test { i: 5, n: 3, want: 0 }, Test { i: 2, n: 11, want: 0 },
            Test { i: PALLOC_CHUNK_PAGES / 4 + 1, n: PALLOC_CHUNK_PAGES / 2, want: 0 },
            Test { i: 0, n: PALLOC_CHUNK_PAGES, want: 0 }
        ] },
        "All": TestCase { init: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], tests: [
            Test { i: 0, n: 1, want: 1 }, Test { i: 5, n: 3, want: 3 }, Test { i: 2, n: 11, want: 11 },
            Test { i: PALLOC_CHUNK_PAGES / 4 + 1, n: PALLOC_CHUNK_PAGES / 2, want: PALLOC_CHUNK_PAGES / 2 },
            Test { i: 0, n: PALLOC_CHUNK_PAGES, want: PALLOC_CHUNK_PAGES }
        ] },
        "Half": TestCase { init: [runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES / 2, n: PALLOC_CHUNK_PAGES / 2 }], tests: [
            Test { i: 0, n: 1, want: 0 }, Test { i: 5, n: 3, want: 0 }, Test { i: 2, n: 11, want: 0 },
            Test { i: PALLOC_CHUNK_PAGES / 2 - 1, n: 1, want: 0 },
            Test { i: PALLOC_CHUNK_PAGES / 2, n: 1, want: 1 },
            Test { i: PALLOC_CHUNK_PAGES / 2 + 10, n: 1, want: 1 },
            Test { i: PALLOC_CHUNK_PAGES / 2 - 1, n: 2, want: 1 },
            Test { i: PALLOC_CHUNK_PAGES / 4, n: PALLOC_CHUNK_PAGES / 4, want: 0 },
            Test { i: PALLOC_CHUNK_PAGES / 4, n: PALLOC_CHUNK_PAGES / 4 + 1, want: 1 },
            Test { i: PALLOC_CHUNK_PAGES / 4 + 1, n: PALLOC_CHUNK_PAGES / 2, want: PALLOC_CHUNK_PAGES / 4 + 1 },
            Test { i: 0, n: PALLOC_CHUNK_PAGES, want: PALLOC_CHUNK_PAGES / 2 }
        ] },
    }
    if PALLOC_CHUNK_PAGES >= 512 {
        tests["OddBound"] = TestCase { init: [runtime_pkg::BitRange { i: 0, n: 111 }], tests: [
            Test { i: 0, n: 1, want: 1 }, Test { i: 5, n: 3, want: 3 }, Test { i: 2, n: 11, want: 11 },
            Test { i: 110, n: 2, want: 1 }, Test { i: 99, n: 50, want: 12 },
            Test { i: 110, n: 1, want: 1 }, Test { i: 111, n: 1, want: 0 },
            Test { i: 99, n: 1, want: 1 }, Test { i: 120, n: 1, want: 0 },
            Test { i: PALLOC_CHUNK_PAGES / 2, n: PALLOC_CHUNK_PAGES / 2, want: 0 },
            Test { i: 0, n: PALLOC_CHUNK_PAGES, want: 111 }
        ] }
        tests["Scattered"] = TestCase { init: [
            runtime_pkg::BitRange { i: 1, n: 3 }, runtime_pkg::BitRange { i: 5, n: 1 },
            runtime_pkg::BitRange { i: 7, n: 1 }, runtime_pkg::BitRange { i: 10, n: 2 },
            runtime_pkg::BitRange { i: 13, n: 1 }, runtime_pkg::BitRange { i: 15, n: 4 },
            runtime_pkg::BitRange { i: 21, n: 1 }, runtime_pkg::BitRange { i: 23, n: 1 },
            runtime_pkg::BitRange { i: 26, n: 2 }, runtime_pkg::BitRange { i: 30, n: 5 },
            runtime_pkg::BitRange { i: 36, n: 2 }, runtime_pkg::BitRange { i: 40, n: 3 },
            runtime_pkg::BitRange { i: 44, n: 6 }, runtime_pkg::BitRange { i: 51, n: 1 },
            runtime_pkg::BitRange { i: 53, n: 2 }, runtime_pkg::BitRange { i: 58, n: 3 },
            runtime_pkg::BitRange { i: 63, n: 1 }, runtime_pkg::BitRange { i: 67, n: 2 },
            runtime_pkg::BitRange { i: 71, n: 10 }, runtime_pkg::BitRange { i: 84, n: 1 },
            runtime_pkg::BitRange { i: 89, n: 7 }, runtime_pkg::BitRange { i: 99, n: 2 },
            runtime_pkg::BitRange { i: 103, n: 1 }, runtime_pkg::BitRange { i: 107, n: 2 },
            runtime_pkg::BitRange { i: 111, n: 1 }, runtime_pkg::BitRange { i: 113, n: 1 },
            runtime_pkg::BitRange { i: 115, n: 1 }, runtime_pkg::BitRange { i: 118, n: 1 },
            runtime_pkg::BitRange { i: 120, n: 2 }, runtime_pkg::BitRange { i: 125, n: 5 }
        ], tests: [
            Test { i: 0, n: 11, want: 6 }, Test { i: 0, n: 64, want: 39 },
            Test { i: 13, n: 64, want: 40 }, Test { i: 64, n: 64, want: 34 },
            Test { i: 0, n: 128, want: 73 }, Test { i: 1, n: 128, want: 74 },
            Test { i: 0, n: PALLOC_CHUNK_PAGES, want: 75 }
        ] }
    }
    for (name, v) in tests {
        t.run(name, function(mutable t: &testing::T) {
            let mutable b = make_palloc_bits(v.init)
            for h in v.tests {
                {
                    let got = b.popcnt_range(h.i, h.n)
                    if got != h.want {
                        t.errorf("bad popcnt (i=%d, n=%d): got %d, want %d", h.i, h.n, got, h.want)
                    }
                }
            }
        })
    }
}

// Ensures computing bit summaries works as expected by generating random
// bitmaps and checking against a reference implementation.
export function test_palloc_bits_summarize_random(t: &testing::T) {
    let mutable b = &PallocBits::zero()
    {
        let mutable i = 0
        while i < 1000 {
            for i in 0..<b.length() {
                b[i] = rand::uint64_val()
            }
            check_palloc_sum(t, b.summarize(), summarize_slow(b))
            i += 1
        }
    }
}

// Ensures computing bit summaries works as expected.
export function test_palloc_bits_summarize(mutable t: &testing::T) {
    let empty_sum = pack_palloc_sum(PALLOC_CHUNK_PAGES, PALLOC_CHUNK_PAGES, PALLOC_CHUNK_PAGES)
    struct Test {
        free: [BitRange],
        hits: [PallocSum],
    }
    let mutable tests = ({string: Test})::new()
    tests["NoneFree"] = Test { free: ([BitRange])::with_length(0), hits: [pack_palloc_sum(0, 0, 0)] }
    tests["OnlyStart"] = Test { free: [runtime_pkg::BitRange { i: 0, n: 10 }], hits: [pack_palloc_sum(10, 10, 0)] }
    tests["OnlyEnd"] = Test { free: [runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES - 40, n: 40 }], hits: [pack_palloc_sum(0, 40, 40)] }
    tests["StartAndEnd"] = Test { free: [runtime_pkg::BitRange { i: 0, n: 11 }, runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES - 23, n: 23 }], hits: [pack_palloc_sum(11, 23, 23)] }
    if PALLOC_CHUNK_PAGES >= 512 {
        tests["StartMaxEnd"] = Test { free: [runtime_pkg::BitRange { i: 0, n: 4 }, runtime_pkg::BitRange { i: 50, n: 100 }, runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES - 4, n: 4 }], hits: [pack_palloc_sum(4, 100, 4)] }
        tests["OnlyMax"] = Test { free: [runtime_pkg::BitRange { i: 1, n: 20 }, runtime_pkg::BitRange { i: 35, n: 241 }, runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES - 50, n: 30 }], hits: [pack_palloc_sum(0, 241, 0)] }
        tests["MultiMax"] = Test { free: [runtime_pkg::BitRange { i: 35, n: 2 }, runtime_pkg::BitRange { i: 40, n: 5 }, runtime_pkg::BitRange { i: 100, n: 5 }], hits: [pack_palloc_sum(0, 5, 0)] }
    }
    tests["One"] = Test { free: [runtime_pkg::BitRange { i: 2, n: 1 }], hits: [pack_palloc_sum(0, 1, 0)] }
    tests["AllFree"] = Test { free: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], hits: [empty_sum] }
    for (name, v) in tests {
        t.run(name, function(t: &testing::T) {
            let mutable b = make_palloc_bits(v.free)
            invert_palloc_bits(b)
            for h in v.hits {
                check_palloc_sum(t, b.summarize(), h)
            }
        })
    }
}

// Benchmarks how quickly we can summarize a PallocBits.
export function benchmark_palloc_bits_summarize(mutable b: &testing::B) {
    let patterns: [uint64] = [
        0, ~(0 as uint64), 0xaa, 0xaaaaaaaaaaaaaaaa, 0x80000000aaaaaaaa, 0xaaaaaaaa00000001,
        0xbbbbbbbbbbbbbbbb, 0x80000000bbbbbbbb, 0xbbbbbbbb00000001, 0xcccccccccccccccc,
        0x4444444444444444, 0x4040404040404040, 0x4000400040004000, 0x1000404044ccaaff
    ]
    for p in patterns {
        let mutable buf = &PallocBits::zero()
        {
            let mutable i = 0
            while i < buf.length() {
                buf[i] = p
                i += 1
            }
        }
        b.run(fmt::sprintf("Unpacked%02X", p), function(b: &testing::B) {
            check_palloc_sum(b, buf.summarize(), summarize_slow(buf))
            {
                let mutable i = 0
                while i < b.n {
                    buf.summarize()
                    i += 1
                }
            }
        })
    }
}

// Ensures page allocation works.
export function test_palloc_bits_alloc(mutable t: &testing::T) {
    struct Test {
        before: [BitRange],
        after: [BitRange],
        npages: uintptr,
        hits: [uint],
    }
    let mutable tests: {string: Test} = {
        "AllFree1": Test { npages: 1, hits: [0, 1, 2, 3, 4, 5], after: [runtime_pkg::BitRange { i: 0, n: 6 }] },
        "AllFree2": Test { npages: 2, hits: [0, 2, 4, 6, 8, 10], after: [runtime_pkg::BitRange { i: 0, n: 12 }] },
        "AllFree5": Test { npages: 5, hits: [0, 5, 10, 15, 20], after: [runtime_pkg::BitRange { i: 0, n: 25 }] },
        "NoneFree1": Test {
            before: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
            npages: 1,
            hits: [~(0 as uint), ~(0 as uint)],
            after: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
        },
        "NoneFree2": Test {
            before: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
            npages: 2,
            hits: [~(0 as uint), ~(0 as uint)],
            after: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
        },
        "NoneFree5": Test {
            before: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
            npages: 5,
            hits: [~(0 as uint), ~(0 as uint)],
            after: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
        },
        "NoneFree65": Test {
            before: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
            npages: 65,
            hits: [~(0 as uint), ~(0 as uint)],
            after: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
        },
        "ExactFit1": Test {
            before: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES / 2 - 3 }, runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES / 2 - 2, n: PALLOC_CHUNK_PAGES / 2 + 2 }],
            npages: 1,
            hits: [PALLOC_CHUNK_PAGES / 2 - 3, ~(0 as uint)],
            after: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
        },
        "ExactFit2": Test {
            before: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES / 2 - 3 }, runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES / 2 - 1, n: PALLOC_CHUNK_PAGES / 2 + 1 }],
            npages: 2,
            hits: [PALLOC_CHUNK_PAGES / 2 - 3, ~(0 as uint)],
            after: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
        },
        "ExactFit5": Test {
            before: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES / 2 - 3 }, runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES / 2 + 2, n: PALLOC_CHUNK_PAGES / 2 - 2 }],
            npages: 5,
            hits: [PALLOC_CHUNK_PAGES / 2 - 3, ~(0 as uint)],
            after: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
        },
    }
    if PALLOC_CHUNK_PAGES >= 512 {
        let palloc_chunk_pages: uint = PALLOC_CHUNK_PAGES
        tests["AllFree64"] = Test { npages: 64, hits: [0, 64, 128], after: [runtime_pkg::BitRange { i: 0, n: 192 }] }
        tests["AllFree65"] = Test { npages: 65, hits: [0, 65, 130], after: [runtime_pkg::BitRange { i: 0, n: 195 }] }
        tests["SomeFree64"] = Test {
            before: [runtime_pkg::BitRange { i: 0, n: 32 }, runtime_pkg::BitRange { i: 64, n: 32 }, runtime_pkg::BitRange { i: 100, n: palloc_chunk_pages - 100 }],
            npages: 64,
            hits: [~(0 as uint)],
            after: [runtime_pkg::BitRange { i: 0, n: 32 }, runtime_pkg::BitRange { i: 64, n: 32 }, runtime_pkg::BitRange { i: 100, n: palloc_chunk_pages - 100 }],
        }
        tests["ExactFit65"] = Test {
            before: [runtime_pkg::BitRange { i: 0, n: palloc_chunk_pages / 2 - 31 }, runtime_pkg::BitRange { i: palloc_chunk_pages / 2 + 34, n: palloc_chunk_pages / 2 - 34 }],
            npages: 65,
            hits: [palloc_chunk_pages / 2 - 31, ~(0 as uint)],
            after: [runtime_pkg::BitRange { i: 0, n: palloc_chunk_pages }],
        }
        tests["SomeFree161"] = Test {
            before: [runtime_pkg::BitRange { i: 0, n: 185 }, runtime_pkg::BitRange { i: 331, n: 1 }],
            npages: 161,
            hits: [332],
            after: [runtime_pkg::BitRange { i: 0, n: 185 }, runtime_pkg::BitRange { i: 331, n: 162 }],
        }
    }
    for (name, v) in tests {
        t.run(name, function(mutable t: &testing::T) {
            let mutable b = make_palloc_bits(v.before)
            for (iter, i) in v.hits {
                let (a, _) = b.find(v.npages, 0)
                if i != a {
                    t.fatalf("find #%d picked wrong index: want %d, got %d", iter + 1, i, a)
                }
                if i != ~(0 as uint) {
                    b.alloc_range(a, v.npages as uint)
                }
            }
            let want = make_palloc_bits(v.after)
            check_palloc_bits(t, b, want)
        })
    }
}

// Ensures page freeing works.
export function test_palloc_bits_free(mutable t: &testing::T) {
    struct Test {
        before_inv: [BitRange],
        after_inv: [BitRange],
        frees: [uint],
        npages: uintptr,
    }
    let mutable tests: {string: Test} = {
        "NoneFree1": Test { npages: 1, frees: [0, 1, 2, 3, 4, 5], after_inv: [runtime_pkg::BitRange { i: 0, n: 6 }] },
        "NoneFree2": Test { npages: 2, frees: [0, 2, 4, 6, 8, 10], after_inv: [runtime_pkg::BitRange { i: 0, n: 12 }] },
        "NoneFree5": Test { npages: 5, frees: [0, 5, 10, 15, 20], after_inv: [runtime_pkg::BitRange { i: 0, n: 25 }] },
    }
    if PALLOC_CHUNK_PAGES >= 512 {
        tests["SomeFree"] = Test {
            npages: 1,
            before_inv: [runtime_pkg::BitRange { i: 0, n: 32 }, runtime_pkg::BitRange { i: 64, n: 32 }, runtime_pkg::BitRange { i: 100, n: 1 }],
            frees: [32],
            after_inv: [runtime_pkg::BitRange { i: 0, n: 33 }, runtime_pkg::BitRange { i: 64, n: 32 }, runtime_pkg::BitRange { i: 100, n: 1 }],
        }
        tests["NoneFree64"] = Test { npages: 64, frees: [0, 64, 128], after_inv: [runtime_pkg::BitRange { i: 0, n: 192 }] }
        tests["NoneFree65"] = Test { npages: 65, frees: [0, 65, 130], after_inv: [runtime_pkg::BitRange { i: 0, n: 195 }] }
    }
    for (name, v) in tests {
        t.run(name, function(t: &testing::T) {
            let mutable b = make_palloc_bits(v.before_inv)
            invert_palloc_bits(b)
            for i in v.frees {
                b.free(i, v.npages as uint)
            }
            let want = make_palloc_bits(v.after_inv)
            invert_palloc_bits(want)
            check_palloc_bits(t, b, want)
        })
    }
}

export function test_find_bit_range64(mutable t: &testing::T) {
    let check = function(x: uint64, n: uint, result: uint) {
        let i = find_bit_range64(x, n)
        if result == ~(0 as uint) and i < 64 {
            t.errorf("case (%016x, %d): got %d, want failure", x, n, i)
        } else if result != ~(0 as uint) and i != result {
            t.errorf("case (%016x, %d): got %d, want %d", x, n, i, result)
        }
    }
    {
        let mutable i = 1 as uint
        while i <= 64 {
            check(~(0 as uint64), i, 0)
            i += 1
        }
    }
    {
        let mutable i = 1 as uint
        while i <= 64 {
            check(0, i, ~(0 as uint))
            i += 1
        }
    }
    check(0x8000000000000000, 1, 63)
    check(0xc000010001010000, 2, 62)
    check(0xc000010001030000, 2, 16)
    check(0xe000030001030000, 3, 61)
    check(0xe000030001070000, 3, 16)
    check(0xffff03ff01070000, 16, 48)
    check(0xffff03ff0107ffff, 16, 0)
    check(0x0fff03ff01079fff, 16, ~(0 as uint))
}

export function benchmark_find_bit_range64(mutable b: &testing::B) {
    let patterns: [uint64] = [
        0, ~(0 as uint64), 0xaa, 0xaaaaaaaaaaaaaaaa, 0x80000000aaaaaaaa, 0xaaaaaaaa00000001,
        0xbbbbbbbbbbbbbbbb, 0x80000000bbbbbbbb, 0xbbbbbbbb00000001, 0xcccccccccccccccc,
        0x4444444444444444, 0x4040404040404040, 0x4000400040004000
    ]
    let sizes: [uint] = [2, 8, 32]
    for pattern in patterns {
        for size in sizes {
            b.run(fmt::sprintf("Pattern%02XSize%d", pattern, size), function(b: &testing::B) {
                {
                    let mutable i = 0
                    while i < b.n {
                        find_bit_range64(pattern, size)
                        i += 1
                    }
                }
            })
        }
    }
}
