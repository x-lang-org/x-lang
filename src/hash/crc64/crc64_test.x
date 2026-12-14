// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/hash/crc64/crc64_test.go
module crc64

import encoding
import hash
import internal.testhash
import io
import testing

export function test_crc64_hash(t: &testing::T) {
    testhash::test_hash(t, function() -> hash::Hash {
        return new(make_table(ISO))
    })
}

struct Test {
    out_iso: uint64,
    out_ecma: uint64,
    in: string,
    half_state_iso: string,
    half_state_ecma: string,
}

let golden: [Test] = [Test {
    out_iso: 0x0,
    out_ecma: 0x0,
    in: "",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef\x00\x00\x00\x00\x00\x00\x00\x00",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee\x00\x00\x00\x00\x00\x00\x00\x00",
}, Test {
    out_iso: 0x3420000000000000,
    out_ecma: 0x330284772e652b05,
    in: "a",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef\x00\x00\x00\x00\x00\x00\x00\x00",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee\x00\x00\x00\x00\x00\x00\x00\x00",
}, Test {
    out_iso: 0x36c4200000000000,
    out_ecma: 0xbc6573200e84b046,
    in: "ab",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef4 \x00\x00\x00\x00\x00\x00",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee3\x02\x84w.e+\x05",
}, Test {
    out_iso: 0x3776c42000000000,
    out_ecma: 0x2cd8094a1a277627,
    in: "abc",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef4 \x00\x00\x00\x00\x00\x00",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee3\x02\x84w.e+\x05",
}, Test {
    out_iso: 0x336776c420000000,
    out_ecma: 0x3c9d28596e5960ba,
    in: "abcd",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef6\xc4 \x00\x00\x00\x00\x00",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee\xbces \x0e\x84\xb0F",
}, Test {
    out_iso: 0x32d36776c4200000,
    out_ecma: 0x40bdf58fb0895f2,
    in: "abcde",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef6\xc4 \x00\x00\x00\x00\x00",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee\xbces \x0e\x84\xb0F",
}, Test {
    out_iso: 0x3002d36776c42000,
    out_ecma: 0xd08e9f8545a700f4,
    in: "abcdef",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef7v\xc4 \x00\x00\x00\x00",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee,\xd8\tJ\x1a'v'",
}, Test {
    out_iso: 0x31b002d36776c420,
    out_ecma: 0xec20a3a8cc710e66,
    in: "abcdefg",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef7v\xc4 \x00\x00\x00\x00",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee,\xd8\tJ\x1a'v'",
}, Test {
    out_iso: 0xe21b002d36776c4,
    out_ecma: 0x67b4f30a647a0c59,
    in: "abcdefgh",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef3gv\xc4 \x00\x00\x00",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee<\x9d(YnY`\xba",
}, Test {
    out_iso: 0x8b6e21b002d36776,
    out_ecma: 0x9966f6c89d56ef8e,
    in: "abcdefghi",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef3gv\xc4 \x00\x00\x00",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee<\x9d(YnY`\xba",
}, Test {
    out_iso: 0x7f5b6e21b002d367,
    out_ecma: 0x32093a2ecd5773f4,
    in: "abcdefghij",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef2\xd3gv\xc4 \x00\x00",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee\x04\v\xdfX\xfb\b\x95\xf2",
}, Test {
    out_iso: 0x8ec0e7c835bf9cdf,
    out_ecma: 0x8a0825223ea6d221,
    in: "Discard medicine more than two years old.",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef\xc6\xc0\f\xac'\x11\x12\xd5",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee\xfd%\xc0&\xa0R\xef\x95",
}, Test {
    out_iso: 0xc7db1759e2be5ab4,
    out_ecma: 0x8562c0ac2ab9a00d,
    in: "He who has a shady past knows that nice guys finish last.",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef\t\xcb\xd15X[r\t",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee\a\x02\xe8|+\xc1\x06\xe3",
}, Test {
    out_iso: 0xfbf9d9603a6fa020,
    out_ecma: 0x3ee2a39c083f38b4,
    in: "I wouldn't marry him with a ten foot pole.",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef\x19\xc8d\xbe\x84\x14\x87_",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee˷\xd3\xeeG\xdcE\x8c",
}, Test {
    out_iso: 0xeafc4211a6daa0ef,
    out_ecma: 0x1f603830353e518a,
    in: "Free! Free!/A trip/to Mars/for 900/empty jars/Burma Shave",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef\xad\x1b*\xc0\xb1\xf3i(",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee\xa7\x8a\xdb\xf6\xd2R\t\x96",
}, Test {
    out_iso: 0x3e05b21c7a4dc4da,
    out_ecma: 0x2fd681d7b2421fd,
    in: "The days of the digital watch are numbered.  -Tom Stoppard",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xefv78\x1ak\x02\x8f\xff",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfeeT\xcbl\x10\xfb\x87K*",
}, Test {
    out_iso: 0x5255866ad6ef28a6,
    out_ecma: 0x790ef2b16a745a41,
    in: "Nepal premier won't resign.",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef\xcbf\x11R\xbfh\xde\xc9",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee6\x13ُ\x06_\xbd\x9a",
}, Test {
    out_iso: 0x8a79895be1e9c361,
    out_ecma: 0x3ef8f06daccdcddf,
    in: "For every action there is an equal and opposite government program.",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef\xf3pV\x01c_Wu",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee\xe7\xc6\n\b\x12FL\xa0",
}, Test {
    out_iso: 0x8878963a649d4916,
    out_ecma: 0x49e41b2660b106d,
    in: "His money is twice tainted: 'taint yours and 'taint mine.",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xefñ\xff\xf1\xe0/Δ",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfeeOL/\xb1\xec\xa2\x14\x87",
}, Test {
    out_iso: 0xa7b9d53ea87eb82f,
    out_ecma: 0x561cc0cfa235ac68,
    in: "There is no reason for any individual to have a computer in their home. -Ken Olsen, 1977",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xefݸa\xe1\xb5\xf8\xb9W",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee\x87)GQ\x03\xf4K\t",
}, Test {
    out_iso: 0xdb6805c0966a2f9c,
    out_ecma: 0xd4fe9ef082e69f59,
    in: "It's a tiny change to the code and not completely disgusting. - Bob Manchek",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xefV\xba\x12\x91\x81\x1fNU",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee\n\xb8\x81v?\xdeL\xcb",
}, Test {
    out_iso: 0xf3553c65dacdadd2,
    out_ecma: 0xe3b5e46cd8d63a4d,
    in: "size:  a.out:  bad magic",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xefG\xad\xbc\xb2\xa8y\xc9\xdc",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee\xcc\xce\xe5\xe6\x89p\x01\xb8",
}, Test {
    out_iso: 0x9d5e034087a676b9,
    out_ecma: 0x865aaf6b94f2a051,
    in: "The major problem is with sendmail.  -Mark Horton",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\uf8acn\x8aT;&\xd5",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfeeFf\x9c\x1f\xc9x\xbfa",
}, Test {
    out_iso: 0xa6db2d7f8da96417,
    out_ecma: 0x7eca10d2f8136eb4,
    in: "Give me a rock, paper and scissors and I will move the world.  CCFestoon",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef\xeb\x18\xbf\xf9}\x91\xe5|",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfeea\x9e\x05:\xce[\xe7\x19",
}, Test {
    out_iso: 0x325e00cd2fe819f9,
    out_ecma: 0xd7dd118c98e98727,
    in: "If the enemy is within range, then so are you.",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef^5k\xd0Aj_{",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee\v#\x99\xa8r\x83YR",
}, Test {
    out_iso: 0x88c6600ce58ae4c6,
    out_ecma: 0x70fb33c119c29318,
    in: "It's well we cannot hear the screams/That we create in others' dreams.",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef|\xb5\x02\xdcw\x18/\x86",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee]\x9d-\xed\x8c\xf9r9",
}, Test {
    out_iso: 0x28c4a3f3b769e078,
    out_ecma: 0x57c891e39a97d9b7,
    in: "You remind me of a TV show, but that's all right: I watch it anyway.",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef\x03\x8bd\x1c\xb0_\x16\x98",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee\xafW\x98\xaa\"\xe7\xd7|",
}, Test {
    out_iso: 0xa698a34c9d9f1dca,
    out_ecma: 0xa1f46ba20ad06eb7,
    in: "C is as portable as Stonehedge!!",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef.P\xe1I\xc6pi\xdc",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee֚\x06\x01(\xc0\x1e\x8b",
}, Test {
    out_iso: 0xf6c1e2a8c26c5cfc,
    out_ecma: 0x7ad25fafa1710407,
    in: "Even if I could be Shakespeare, I think I should still choose to be Faraday. - A. Huxley",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef\xf7\xa04\x8a\xf2o\xe0;",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee<[\xd2%\x9em\x94\x04",
}, Test {
    out_iso: 0xd402559dfe9b70c,
    out_ecma: 0x73cef1666185c13f,
    in: "The fugacity of a constituent in a mixture of gases at a given temperature is proportional to its mole fraction.  Lewis-Randall Rule",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef\u007f\xae\xb9\xbaX=\x19v",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee\xb2˦Y\xc5\xd0G\x03",
}, Test {
    out_iso: 0xdb6efff26aa94946,
    out_ecma: 0xb41858f73c389602,
    in: "How can you write a big system without C++?  -Paul Glick",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xefa\xed$js\xb9\xa5A",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfeeZm\x96\x8a\xe2\xaf\x13p",
}, Test {
    out_iso: 0xe7fcf1006b503b61,
    out_ecma: 0x27db187fc15bbc72,
    in: "This is a test of the emergency broadcast system.",
    half_state_iso: "crc\x02s\xba\x84\x84\xbb\xcd]\xef}\xee[q\x16\xcb\xe4\x8d",
    half_state_ecma: "crc\x02`&\x9aR\xe1\xb7\xfee\xb1\x93] \xeb\xa9am",
}]

export function test_golden(mutable t: &testing::T) {
    let tab_iso = make_table(ISO)
    let tab_ecma = make_table(ECMA)
    {
        let mutable i = 0
        while i < golden.length() {
            let g = golden[i]
            let mutable c = new(tab_iso)
            io::write_string(c, g.in)
            let mutable s = c.sum64()
            if s != g.out_iso {
                t.common.fatalf("ISO crc64(%s) = 0x%x want 0x%x", g.in, s, g.out_iso)
            }
            c = new(tab_ecma)
            io::write_string(c, g.in)
            s = c.sum64()
            if s != g.out_ecma {
                t.common.fatalf("ECMA crc64(%s) = 0x%x want 0x%x", g.in, s, g.out_ecma)
            }
            i += 1
        }
    }
}

export function test_golden_marshal(mutable t: &testing::T) {
    t.run("ISO", function(mutable t: &testing::T) {
        let table = make_table(ISO)
        for g in golden {
            let h = new(table)
            let h2 = new(table)
            io::write_string(h, g.in[..<g.in.length() / 2])
            let (state, mutable err) = (assert_as<encoding::BinaryMarshaler>(h)).marshal_binary()
            if err != nil {
                t.common.errorf("could not marshal: %v", err)
                continue
            }
            let mutable state_append: [byte] = nil
            (state_append, err) = (assert_as<encoding::BinaryAppender>(h)).append_binary(([byte])::with_length_and_capacity(4, 32))
            if err != nil {
                t.common.errorf("could not marshal: %v", err)
                continue
            }
            state_append = state_append[4..]
            if state as string != g.half_state_iso {
                t.common.errorf("ISO crc64(%q) state = %q, want %q", g.in, state, g.half_state_iso)
                continue
            }
            if state_append as string != g.half_state_iso {
                t.common.errorf("ISO crc64(%q) state = %q, want %q", g.in, state_append, g.half_state_iso)
                continue
            }
            {
                let err = (assert_as<encoding::BinaryUnmarshaler>(h2)).unmarshal_binary(state)
                if err != nil {
                    t.common.errorf("could not unmarshal: %v", err)
                    continue
                }
            }
            io::write_string(h, g.in[g.in.length() / 2..])
            io::write_string(h2, g.in[g.in.length() / 2..])
            if h.sum64() != h2.sum64() {
                t.common.errorf("ISO crc64(%s) = 0x%x != marshaled (0x%x)", g.in, h.sum64(), h2.sum64())
            }
        }
    })
    t.run("ECMA", function(mutable t: &testing::T) {
        let table = make_table(ECMA)
        for g in golden {
            let h = new(table)
            let h2 = new(table)
            io::write_string(h, g.in[..<g.in.length() / 2])
            let (state, mutable err) = (assert_as<encoding::BinaryMarshaler>(h)).marshal_binary()
            if err != nil {
                t.common.errorf("could not marshal: %v", err)
                continue
            }
            let mutable state_append: [byte] = nil
            (state_append, err) = (assert_as<encoding::BinaryAppender>(h)).append_binary(([byte])::with_length_and_capacity(4, 32))
            if err != nil {
                t.common.errorf("could not marshal: %v", err)
                continue
            }
            state_append = state_append[4..]
            if state as string != g.half_state_ecma {
                t.common.errorf("ECMA crc64(%q) state = %q, want %q", g.in, state, g.half_state_ecma)
                continue
            }
            if state_append as string != g.half_state_ecma {
                t.common.errorf("ECMA crc64(%q) state = %q, want %q", g.in, state_append, g.half_state_ecma)
                continue
            }
            {
                let err = (assert_as<encoding::BinaryUnmarshaler>(h2)).unmarshal_binary(state)
                if err != nil {
                    t.common.errorf("could not unmarshal: %v", err)
                    continue
                }
            }
            io::write_string(h, g.in[g.in.length() / 2..])
            io::write_string(h2, g.in[g.in.length() / 2..])
            if h.sum64() != h2.sum64() {
                t.common.errorf("ECMA crc64(%s) = 0x%x != marshaled (0x%x)", g.in, h.sum64(), h2.sum64())
            }
        }
    })
}

export function test_marshal_table_mismatch(mutable t: &testing::T) {
    let h1 = new(make_table(ISO))
    let h2 = new(make_table(ECMA))
    let (state1, err) = (assert_as<encoding::BinaryMarshaler>(h1)).marshal_binary()
    if err != nil {
        t.common.errorf("could not marshal: %v", err)
    }
    {
        let err = (assert_as<encoding::BinaryUnmarshaler>(h2)).unmarshal_binary(state1)
        if err == nil {
            t.common.errorf("no error when one was expected")
        }
    }
}

function bench(mutable b: &testing::B, poly: uint64, size: int64) {
    b.set_bytes(size)
    let mutable data = ([byte])::with_length(size)
    for i in 0..<data.length() {
        data[i] = i as byte
    }
    let h = new(make_table(poly))
    let in = ([byte])::with_capacity(h.size())
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            h.reset()
            h.write(data)
            h.sum(in)
            i += 1
        }
    }
}

export function benchmark_crc64(mutable b: &testing::B) {
    b.run("ISO64KB", function(b: &testing::B) {
        bench(b, ISO, 64 << 10)
    })
    b.run("ISO4KB", function(b: &testing::B) {
        bench(b, ISO, 4 << 10)
    })
    b.run("ISO1KB", function(b: &testing::B) {
        bench(b, ISO, 1 << 10)
    })
    b.run("ECMA64KB", function(b: &testing::B) {
        bench(b, ECMA, 64 << 10)
    })
    b.run("Random64KB", function(b: &testing::B) {
        bench(b, 0x777, 64 << 10)
    })
    b.run("Random16KB", function(b: &testing::B) {
        bench(b, 0x777, 16 << 10)
    })
}
