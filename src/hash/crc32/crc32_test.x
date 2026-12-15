// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/hash/crc32/crc32_test.x
module crc32

import encoding
import fmt
import hash
import internal.testhash
import io
import math.rand
import strings
import testing
import unsafe as _

//x:linkname test_castagnoli_race hash/crc32.TestCastagnoliRace
// First test, so that it can be the one to initialize castagnoliTable.
export function test_castagnoli_race(t: &testing::T) {
    let ieee = new_ieee()
    concurrently { make_table(CASTAGNOLI) }
    ieee.write("hello" as [byte])
}

//x:linkname test_hash_interface hash/crc32.TestHashInterface
export function test_hash_interface(t: &testing::T) {
    testhash::test_hash(t, function() -> hash::Hash {
        return new_ieee()
    })
}

struct Test {
    ieee: uint32,
    castagnoli: uint32,
    in: string,
    half_state_ieee: string,
    half_state_castagnoli: string,
}

let golden: [Test] = [Test {
    ieee: 0x0,
    castagnoli: 0x0,
    in: "",
    half_state_ieee: "crc\x01ʇ\x91M\x00\x00\x00\x00",
    half_state_castagnoli: "crc\x01wB\x84\x81\x00\x00\x00\x00",
}, Test {
    ieee: 0xe8b7be43,
    castagnoli: 0xc1d04330,
    in: "a",
    half_state_ieee: "crc\x01ʇ\x91M\x00\x00\x00\x00",
    half_state_castagnoli: "crc\x01wB\x84\x81\x00\x00\x00\x00",
}, Test {
    ieee: 0x9e83486d,
    castagnoli: 0xe2a22936,
    in: "ab",
    half_state_ieee: "crc\x01ʇ\x91M跾C",
    half_state_castagnoli: "crc\x01wB\x84\x81\xc1\xd0C0",
}, Test {
    ieee: 0x352441c2,
    castagnoli: 0x364b3fb7,
    in: "abc",
    half_state_ieee: "crc\x01ʇ\x91M跾C",
    half_state_castagnoli: "crc\x01wB\x84\x81\xc1\xd0C0",
}, Test {
    ieee: 0xed82cd11,
    castagnoli: 0x92c80a31,
    in: "abcd",
    half_state_ieee: "crc\x01ʇ\x91M\x9e\x83Hm",
    half_state_castagnoli: "crc\x01wB\x84\x81\xe2\xa2)6",
}, Test {
    ieee: 0x8587d865,
    castagnoli: 0xc450d697,
    in: "abcde",
    half_state_ieee: "crc\x01ʇ\x91M\x9e\x83Hm",
    half_state_castagnoli: "crc\x01wB\x84\x81\xe2\xa2)6",
}, Test {
    ieee: 0x4b8e39ef,
    castagnoli: 0x53bceff1,
    in: "abcdef",
    half_state_ieee: "crc\x01ʇ\x91M5$A\xc2",
    half_state_castagnoli: "crc\x01wB\x84\x816K?\xb7",
}, Test {
    ieee: 0x312a6aa6,
    castagnoli: 0xe627f441,
    in: "abcdefg",
    half_state_ieee: "crc\x01ʇ\x91M5$A\xc2",
    half_state_castagnoli: "crc\x01wB\x84\x816K?\xb7",
}, Test {
    ieee: 0xaeef2a50,
    castagnoli: 0xa9421b7,
    in: "abcdefgh",
    half_state_ieee: "crc\x01ʇ\x91M\xed\x82\xcd\x11",
    half_state_castagnoli: "crc\x01wB\x84\x81\x92\xc8\n1",
}, Test {
    ieee: 0x8da988af,
    castagnoli: 0x2ddc99fc,
    in: "abcdefghi",
    half_state_ieee: "crc\x01ʇ\x91M\xed\x82\xcd\x11",
    half_state_castagnoli: "crc\x01wB\x84\x81\x92\xc8\n1",
}, Test {
    ieee: 0x3981703a,
    castagnoli: 0xe6599437,
    in: "abcdefghij",
    half_state_ieee: "crc\x01ʇ\x91M\x85\x87\xd8e",
    half_state_castagnoli: "crc\x01wB\x84\x81\xc4P֗",
}, Test {
    ieee: 0x6b9cdfe7,
    castagnoli: 0xb2cc01fe,
    in: "Discard medicine more than two years old.",
    half_state_ieee: "crc\x01ʇ\x91M\xfd\xe5\xc2J",
    half_state_castagnoli: "crc\x01wB\x84\x81S\"(\xe0",
}, Test {
    ieee: 0xc90ef73f,
    castagnoli: 0xe28207f,
    in: "He who has a shady past knows that nice guys finish last.",
    half_state_ieee: "crc\x01ʇ\x91M\x01ǋ+",
    half_state_castagnoli: "crc\x01wB\x84\x81'\xdaR\x15",
}, Test {
    ieee: 0xb902341f,
    castagnoli: 0xbe93f964,
    in: "I wouldn't marry him with a ten foot pole.",
    half_state_ieee: "crc\x01ʇ\x91M\x9d\x13\xce\x10",
    half_state_castagnoli: "crc\x01wB\x84\x81\xc3\xed\xabG",
}, Test {
    ieee: 0x42080e8,
    castagnoli: 0x9e3be0c3,
    in: "Free! Free!/A trip/to Mars/for 900/empty jars/Burma Shave",
    half_state_ieee: "crc\x01ʇ\x91M-\xed\xf7\x94",
    half_state_castagnoli: "crc\x01wB\x84\x81\xce\xceb\x81",
}, Test {
    ieee: 0x154c6d11,
    castagnoli: 0xf505ef04,
    in: "The days of the digital watch are numbered.  -Tom Stoppard",
    half_state_ieee: "crc\x01ʇ\x91MOa\xa5\r",
    half_state_castagnoli: "crc\x01wB\x84\x81\xd3s\x9dP",
}, Test {
    ieee: 0x4c418325,
    castagnoli: 0x85d3dc82,
    in: "Nepal premier won't resign.",
    half_state_ieee: "crc\x01ʇ\x91M\xa8S9\x85",
    half_state_castagnoli: "crc\x01wB\x84\x81{\x90\x8a\x14",
}, Test {
    ieee: 0x33955150,
    castagnoli: 0xc5142380,
    in: "For every action there is an equal and opposite government program.",
    half_state_ieee: "crc\x01ʇ\x91Ma\xe9>\x86",
    half_state_castagnoli: "crc\x01wB\x84\x81\xaa@\xc4\x1c",
}, Test {
    ieee: 0x26216a4b,
    castagnoli: 0x75eb77dd,
    in: "His money is twice tainted: 'taint yours and 'taint mine.",
    half_state_ieee: "crc\x01ʇ\x91M\\\x1an\x88",
    half_state_castagnoli: "crc\x01wB\x84\x81W\a8Z",
}, Test {
    ieee: 0x1abbe45e,
    castagnoli: 0x91ebe9f7,
    in: "There is no reason for any individual to have a computer in their home. -Ken Olsen, 1977",
    half_state_ieee: "crc\x01ʇ\x91M\xb7\xf5\xf2\xca",
    half_state_castagnoli: "crc\x01wB\x84\x81\xc4o\x9d\x85",
}, Test {
    ieee: 0xc89a94f7,
    castagnoli: 0xf0b1168e,
    in: "It's a tiny change to the code and not completely disgusting. - Bob Manchek",
    half_state_ieee: "crc\x01ʇ\x91M\x84g1\xe8",
    half_state_castagnoli: "crc\x01wB\x84\x81#\x98\f\xab",
}, Test {
    ieee: 0xab3abe14,
    castagnoli: 0x572b74e2,
    in: "size:  a.out:  bad magic",
    half_state_ieee: "crc\x01ʇ\x91M\x8a\x0f\xad\b",
    half_state_castagnoli: "crc\x01wB\x84\x81\x80\xc9n\xd8",
}, Test {
    ieee: 0xbab102b6,
    castagnoli: 0x8a58a6d5,
    in: "The major problem is with sendmail.  -Mark Horton",
    half_state_ieee: "crc\x01ʇ\x91M\a\xf0\xb3\x15",
    half_state_castagnoli: "crc\x01wB\x84\x81liS\xcc",
}, Test {
    ieee: 0x999149d7,
    castagnoli: 0x9c426c50,
    in: "Give me a rock, paper and scissors and I will move the world.  CCFestoon",
    half_state_ieee: "crc\x01ʇ\x91M\x0fa\xbc.",
    half_state_castagnoli: "crc\x01wB\x84\x81\xdb͏C",
}, Test {
    ieee: 0x6d52a33c,
    castagnoli: 0x735400a4,
    in: "If the enemy is within range, then so are you.",
    half_state_ieee: "crc\x01ʇ\x91My\x1b\x99\xf8",
    half_state_castagnoli: "crc\x01wB\x84\x81\xaaB\x037",
}, Test {
    ieee: 0x90631e8d,
    castagnoli: 0xbec49c95,
    in: "It's well we cannot hear the screams/That we create in others' dreams.",
    half_state_ieee: "crc\x01ʇ\x91M\bqfY",
    half_state_castagnoli: "crc\x01wB\x84\x81\x16y\xa1\xd2",
}, Test {
    ieee: 0x78309130,
    castagnoli: 0xa95a2079,
    in: "You remind me of a TV show, but that's all right: I watch it anyway.",
    half_state_ieee: "crc\x01ʇ\x91M\xbdO,\xc2",
    half_state_castagnoli: "crc\x01wB\x84\x81f&\xc5\xe4",
}, Test {
    ieee: 0x7d0a377f,
    castagnoli: 0xde2e65c5,
    in: "C is as portable as Stonehedge!!",
    half_state_ieee: "crc\x01ʇ\x91M\xf7\xd6\x00\xd5",
    half_state_castagnoli: "crc\x01wB\x84\x81de\\\xf8",
}, Test {
    ieee: 0x8c79fd79,
    castagnoli: 0x297a88ed,
    in: "Even if I could be Shakespeare, I think I should still choose to be Faraday. - A. Huxley",
    half_state_ieee: "crc\x01ʇ\x91Ml+\xb8\xa7",
    half_state_castagnoli: "crc\x01wB\x84\x81\xbf\xd6S\xdd",
}, Test {
    ieee: 0xa20b7167,
    castagnoli: 0x66ed1d8b,
    in: "The fugacity of a constituent in a mixture of gases at a given temperature is proportional to its mole fraction.  Lewis-Randall Rule",
    half_state_ieee: "crc\x01ʇ\x91M<lR[",
    half_state_castagnoli: "crc\x01wB\x84\x81{\xaco\xb1",
}, Test {
    ieee: 0x8e0bb443,
    castagnoli: 0xdcded527,
    in: "How can you write a big system without C++?  -Paul Glick",
    half_state_ieee: "crc\x01ʇ\x91M\x0e\x88\x89\xed",
    half_state_castagnoli: "crc\x01wB\x84\x813\xd7C\u007f",
}, Test {
    ieee: 0x1010dab0,
    castagnoli: 0x8a11661f,
    in: strings::repeat("01234567", 1024),
    half_state_ieee: "crc\x01ʇ\x91M\x92\xe5\xba\xf3",
    half_state_castagnoli: "crc\x01wB\x84\x81\x1a\x02\x88Y",
}, Test {
    ieee: 0x772d04d7,
    castagnoli: 0x5a6f5c45,
    in: strings::repeat("a", 1024 + 65),
    half_state_ieee: "crc\x01ʇ\x91M\xe7Љ\xd1",
    half_state_castagnoli: "crc\x01wB\x84\x81\x95B\xa9(",
}]

//x:linkname test_golden_ieee hash/crc32.testGoldenIEEE
// test_golden_ieee verifies that the given function returns
// correct IEEE checksums.
function test_golden_ieee(mutable t: &testing::T, crc_func: ([byte]) -> uint32) {
    for g in golden {
        {
            let crc = crc_func(g.in as [byte])
            if crc != g.ieee {
                t.errorf("IEEE(%s) = 0x%x want 0x%x", g.in, crc, g.ieee)
            }
        }
    }
}

//x:linkname test_golden_castagnoli hash/crc32.testGoldenCastagnoli
// test_golden_castagnoli verifies that the given function returns
// correct IEEE checksums.
function test_golden_castagnoli(mutable t: &testing::T, crc_func: ([byte]) -> uint32) {
    for g in golden {
        {
            let crc = crc_func(g.in as [byte])
            if crc != g.castagnoli {
                t.errorf("Castagnoli(%s) = 0x%x want 0x%x", g.in, crc, g.castagnoli)
            }
        }
    }
}

//x:linkname test_cross_check hash/crc32.testCrossCheck
// test_cross_check generates random buffers of various lengths and verifies that
// the two "update" functions return the same result.
function test_cross_check(mutable t: &testing::T, crc_func1: (uint32, [byte]) -> uint32, crc_func2: (uint32, [byte]) -> uint32) {
    let lengths = [
        0, 1, 2, 3, 4, 5, 10, 16, 50, 63, 64, 65, 100, 127, 128, 129, 255, 256, 257, 300, 312, 384,
        416, 448, 480, 500, 501, 502, 503, 504, 505, 512, 513, 1000, 1024, 2000, 4030, 4031, 4032,
        4033, 4036, 4040, 4048, 4096, 5000, 10000
    ]
    for length in lengths {
        let p = ([byte])::with_length(length)
        (_, _) = rand::read(p)
        let crc_init = rand::int63() as uint32
        let crc1 = crc_func1(crc_init, p)
        let crc2 = crc_func2(crc_init, p)
        if crc1 != crc2 {
            t.errorf("mismatch: 0x%x vs 0x%x (buffer length %d)", crc1, crc2, length)
        }
    }
}

//x:linkname test_simple hash/crc32.TestSimple
// test_simple tests the simple generic algorithm.
export function test_simple(t: &testing::T) {
    let mutable tab = simple_make_table(IEEE)
    test_golden_ieee(t, function(b: [byte]) -> uint32 {
        return simple_update(0, tab, b)
    })
    tab = simple_make_table(CASTAGNOLI)
    test_golden_castagnoli(t, function(b: [byte]) -> uint32 {
        return simple_update(0, tab, b)
    })
}

//x:linkname test_golden_marshal hash/crc32.TestGoldenMarshal
export function test_golden_marshal(mutable t: &testing::T) {
    t.run("IEEE", function(mutable t: &testing::T) {
        for g in golden {
            let h = new(ieee_table)
            let h2 = new(ieee_table)
            io::write_string(h, g.in[..<g.in.length() / 2])
            let (state, mutable err) = (assert_as<encoding::BinaryMarshaler>(h)).marshal_binary()
            if err != nil {
                t.errorf("could not marshal: %v", err)
                continue
            }
            let (mutable state_append, _re_0_1) = (assert_as<encoding::BinaryAppender>(h)).append_binary(([byte])::with_length_and_capacity(4, 32))
            err = _re_0_1
            if err != nil {
                t.errorf("could not marshal: %v", err)
                continue
            }
            state_append = state_append[4..]
            if state as string != g.half_state_ieee {
                t.errorf("IEEE(%q) state = %q, want %q", g.in, state, g.half_state_ieee)
                continue
            }
            if state_append as string != g.half_state_ieee {
                t.errorf("IEEE(%q) state = %q, want %q", g.in, state_append, g.half_state_ieee)
                continue
            }
            {
                let err = (assert_as<encoding::BinaryUnmarshaler>(h2)).unmarshal_binary(state)
                if err != nil {
                    t.errorf("could not unmarshal: %v", err)
                    continue
                }
            }
            io::write_string(h, g.in[g.in.length() / 2..])
            io::write_string(h2, g.in[g.in.length() / 2..])
            if h.sum32() != h2.sum32() {
                t.errorf("IEEE(%s) = 0x%x != marshaled 0x%x", g.in, h.sum32(), h2.sum32())
            }
        }
    })
    t.run("Castagnoli", function(mutable t: &testing::T) {
        let table = make_table(CASTAGNOLI)
        for g in golden {
            let h = new(table)
            let h2 = new(table)
            io::write_string(h, g.in[..<g.in.length() / 2])
            let (state, mutable err) = (assert_as<encoding::BinaryMarshaler>(h)).marshal_binary()
            if err != nil {
                t.errorf("could not marshal: %v", err)
                continue
            }
            let (mutable state_append, _re_1_1) = (assert_as<encoding::BinaryAppender>(h)).append_binary(([byte])::with_length_and_capacity(4, 32))
            err = _re_1_1
            if err != nil {
                t.errorf("could not marshal: %v", err)
                continue
            }
            state_append = state_append[4..]
            if state as string != g.half_state_castagnoli {
                t.errorf("Castagnoli(%q) state = %q, want %q", g.in, state, g.half_state_castagnoli)
                continue
            }
            if state_append as string != g.half_state_castagnoli {
                t.errorf("Castagnoli(%q) state = %q, want %q", g.in, state_append, g.half_state_castagnoli)
                continue
            }
            {
                let err = (assert_as<encoding::BinaryUnmarshaler>(h2)).unmarshal_binary(state)
                if err != nil {
                    t.errorf("could not unmarshal: %v", err)
                    continue
                }
            }
            io::write_string(h, g.in[g.in.length() / 2..])
            io::write_string(h2, g.in[g.in.length() / 2..])
            if h.sum32() != h2.sum32() {
                t.errorf("Castagnoli(%s) = 0x%x != marshaled 0x%x", g.in, h.sum32(), h2.sum32())
            }
        }
    })
}

//x:linkname test_marshal_table_mismatch hash/crc32.TestMarshalTableMismatch
export function test_marshal_table_mismatch(mutable t: &testing::T) {
    let h1 = new(ieee_table)
    let h2 = new(make_table(CASTAGNOLI))
    let (state1, err) = (assert_as<encoding::BinaryMarshaler>(h1)).marshal_binary()
    if err != nil {
        t.errorf("could not marshal: %v", err)
    }
    {
        let err = (assert_as<encoding::BinaryUnmarshaler>(h2)).unmarshal_binary(state1)
        if err == nil {
            t.errorf("no error when one was expected")
        }
    }
}

//x:linkname test_slicing hash/crc32.TestSlicing
// test_slicing tests the slicing-by-8 algorithm.
export function test_slicing(t: &testing::T) {
    let mutable tab = slicing_make_table(IEEE)
    test_golden_ieee(t, function(b: [byte]) -> uint32 {
        return slicing_update(0, tab, b)
    })
    tab = slicing_make_table(CASTAGNOLI)
    test_golden_castagnoli(t, function(b: [byte]) -> uint32 {
        return slicing_update(0, tab, b)
    })
    for poly in (([uint32]) { IEEE, CASTAGNOLI, KOOPMAN, 0xD5828281 }) {
        let t1 = simple_make_table(poly)
        let f1 = function(crc: uint32, b: [byte]) -> uint32 {
            return simple_update(crc, t1, b)
        }
        let t2 = slicing_make_table(poly)
        let f2 = function(crc: uint32, b: [byte]) -> uint32 {
            return slicing_update(crc, t2, b)
        }
        test_cross_check(t, f1, f2)
    }
}

//x:linkname test_arch_ieee hash/crc32.TestArchIEEE
export function test_arch_ieee(mutable t: &testing::T) {
    if not arch_available_ieee() {
        t.skip("Arch-specific IEEE not available.")
    }
    arch_init_ieee()
    let slicing_table = slicing_make_table(IEEE)
    test_cross_check(t, arch_update_ieee, function(crc: uint32, b: [byte]) -> uint32 {
        return slicing_update(crc, slicing_table, b)
    })
}

//x:linkname test_arch_castagnoli hash/crc32.TestArchCastagnoli
export function test_arch_castagnoli(mutable t: &testing::T) {
    if not arch_available_castagnoli() {
        t.skip("Arch-specific Castagnoli not available.")
    }
    arch_init_castagnoli()
    let slicing_table = slicing_make_table(CASTAGNOLI)
    test_cross_check(t, arch_update_castagnoli, function(crc: uint32, b: [byte]) -> uint32 {
        return slicing_update(crc, slicing_table, b)
    })
}

//x:linkname test_golden hash/crc32.TestGolden
export function test_golden(mutable t: &testing::T) {
    test_golden_ieee(t, checksum_ieee)
    {
        let mutable delta_iter_2 = 1
        while delta_iter_2 <= 7 {
            let mutable delta = delta_iter_2
            test_golden_ieee(t, function(b: [byte]) -> uint32 {
                let ieee = new_ieee()
                let mutable d = delta
                if d >= b.length() {
                    d = b.length()
                }
                ieee.write(b[..<d])
                ieee.write(b[d..])
                return ieee.sum32()
            })
            delta_iter_2 += 1
        }
    }
    let castagnoli_tab = make_table(CASTAGNOLI)
    if castagnoli_tab == nil {
        t.errorf("nil Castagnoli Table")
    }
    test_golden_castagnoli(t, function(b: [byte]) -> uint32 {
        let castagnoli = new(castagnoli_tab)
        castagnoli.write(b)
        return castagnoli.sum32()
    })
    {
        let mutable delta_iter_3 = 1
        while delta_iter_3 <= 7 {
            let mutable delta = delta_iter_3
            test_golden_castagnoli(t, function(b: [byte]) -> uint32 {
                let castagnoli = new(castagnoli_tab)
                let mutable d = delta
                if d >= b.length() {
                    d = b.length()
                }
                castagnoli.write(b[..<d])
                castagnoli.write(b[d..])
                return castagnoli.sum32()
            })
            delta_iter_3 += 1
        }
    }
}

//x:linkname benchmark_crc32 hash/crc32.BenchmarkCRC32
export function benchmark_crc32(mutable b: &testing::B) {
    b.run("poly=IEEE", benchmark_all(new_ieee()))
    b.run("poly=Castagnoli", benchmark_all(new(make_table(CASTAGNOLI))))
    b.run("poly=Koopman", benchmark_all(new(make_table(KOOPMAN))))
}

//x:linkname benchmark_all hash/crc32.benchmarkAll
function benchmark_all(h: hash::Hash32) -> (&testing::B) -> unit {
    return function(mutable b: &testing::B) {
        for size in (([integer]) { 15, 40, 512, 1 << 10, 4 << 10, 32 << 10 }) {
            let mutable name = fmt::sprint(size)
            if size >= 1024 {
                name = fmt::sprintf("%dkB", size / 1024)
            }
            b.run("size=" + name, function(mutable b: &testing::B) {
                {
                    let mutable align_iter_4 = 0
                    while align_iter_4 <= 1 {
                        let mutable align = align_iter_4
                        b.run(fmt::sprintf("align=%d", align), function(b: &testing::B) {
                            benchmark(b, h, size as int64, align as int64)
                        })
                        align_iter_4 += 1
                    }
                }
            })
        }
    }
}

function benchmark(mutable b: &testing::B, h: hash::Hash32, n: int64, alignment: int64) {
    b.set_bytes(n)
    let mutable data = ([byte])::with_length(n + alignment)
    data = data[alignment..]
    for i in 0..<data.length() {
        data[i] = i as byte
    }
    let mutable in = ([byte])::with_capacity(h.size())
    h.reset()
    h.write(data)
    h.sum(in)
    in = in[..<0]
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            h.reset()
            h.write(data)
            h.sum(in)
            in = in[..<0]
            i += 1
        }
    }
}
