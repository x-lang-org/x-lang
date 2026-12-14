// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/hash/adler32/adler32_test.go
module adler32

import encoding
import hash
import internal.testhash
import io
import strings
import testing

export function test_hash_interface(t: &testing::T) {
    testhash::test_hash(t, function() -> hash::Hash {
        return new()
    })
}

let golden: [struct { out: uint32, in: string, half_state: string }] = [
    struct { out: uint32, in: string, half_state: string } { out: 0x00000001, in: "", half_state: "adl\x01\x00\x00\x00\x01" },
    struct { out: uint32, in: string, half_state: string } { out: 0x00620062, in: "a", half_state: "adl\x01\x00\x00\x00\x01" },
    struct { out: uint32, in: string, half_state: string } { out: 0x012600c4, in: "ab", half_state: "adl\x01\x00b\x00b" },
    struct { out: uint32, in: string, half_state: string } { out: 0x024d0127, in: "abc", half_state: "adl\x01\x00b\x00b" },
    struct { out: uint32, in: string, half_state: string } { out: 0x03d8018b, in: "abcd", half_state: "adl\x01\x01&\x00\xc4" },
    struct { out: uint32, in: string, half_state: string } { out: 0x05c801f0, in: "abcde", half_state: "adl\x01\x01&\x00\xc4" },
    struct { out: uint32, in: string, half_state: string } { out: 0x081e0256, in: "abcdef", half_state: "adl\x01\x02M\x01'" },
    struct { out: uint32, in: string, half_state: string } { out: 0x0adb02bd, in: "abcdefg", half_state: "adl\x01\x02M\x01'" },
    struct { out: uint32, in: string, half_state: string } { out: 0x0e000325, in: "abcdefgh", half_state: "adl\x01\x03\xd8\x01\x8b" },
    struct { out: uint32, in: string, half_state: string } { out: 0x118e038e, in: "abcdefghi", half_state: "adl\x01\x03\xd8\x01\x8b" },
    struct { out: uint32, in: string, half_state: string } { out: 0x158603f8, in: "abcdefghij", half_state: "adl\x01\x05\xc8\x01\xf0" },
    struct { out: uint32, in: string, half_state: string } { out: 0x3f090f02, in: "Discard medicine more than two years old.", half_state: "adl\x01NU\a\x87" },
    struct { out: uint32, in: string, half_state: string } { out: 0x46d81477, in: "He who has a shady past knows that nice guys finish last.", half_state: "adl\x01\x89\x8e\t\xe9" },
    struct { out: uint32, in: string, half_state: string } { out: 0x40ee0ee1, in: "I wouldn't marry him with a ten foot pole.", half_state: "adl\x01R\t\ag" },
    struct { out: uint32, in: string, half_state: string } { out: 0x16661315, in: "Free! Free!/A trip/to Mars/for 900/empty jars/Burma Shave", half_state: "adl\x01\u007f\xbb\t\x10" },
    struct { out: uint32, in: string, half_state: string } { out: 0x5b2e1480, in: "The days of the digital watch are numbered.  -Tom Stoppard", half_state: "adl\x01\x99:\n~" },
    struct { out: uint32, in: string, half_state: string } { out: 0x8c3c09ea, in: "Nepal premier won't resign.", half_state: "adl\x01\"\x05\x05\x05" },
    struct { out: uint32, in: string, half_state: string } { out: 0x45ac18fd, in: "For every action there is an equal and opposite government program.", half_state: "adl\x01\xcc\xfa\f\x00" },
    struct { out: uint32, in: string, half_state: string } { out: 0x53c61462, in: "His money is twice tainted: 'taint yours and 'taint mine.", half_state: "adl\x01\x93\xa9\n\b" },
    struct { out: uint32, in: string, half_state: string } { out: 0x7e511e63, in: "There is no reason for any individual to have a computer in their home. -Ken Olsen, 1977", half_state: "adl\x01e\xf5\x10\x14" },
    struct { out: uint32, in: string, half_state: string } { out: 0xe4801a6a, in: "It's a tiny change to the code and not completely disgusting. - Bob Manchek", half_state: "adl\x01\xee\x00\f\xb2" },
    struct { out: uint32, in: string, half_state: string } { out: 0x61b507df, in: "size:  a.out:  bad magic", half_state: "adl\x01\x1a\xfc\x04\x1d" },
    struct { out: uint32, in: string, half_state: string } { out: 0xb8631171, in: "The major problem is with sendmail.  -Mark Horton", half_state: "adl\x01mi\b\xdc" },
    struct { out: uint32, in: string, half_state: string } { out: 0x8b5e1904, in: "Give me a rock, paper and scissors and I will move the world.  CCFestoon", half_state: "adl\x01\xe3\n\f\x9f" },
    struct { out: uint32, in: string, half_state: string } { out: 0x7cc6102b, in: "If the enemy is within range, then so are you.", half_state: "adl\x01_\xe0\b\x1e" },
    struct { out: uint32, in: string, half_state: string } { out: 0x700318e7, in: "It's well we cannot hear the screams/That we create in others' dreams.", half_state: "adl\x01ۘ\f\x87" },
    struct { out: uint32, in: string, half_state: string } { out: 0x1e601747, in: "You remind me of a TV show, but that's all right: I watch it anyway.", half_state: "adl\x01\xcc}\v\x83" },
    struct { out: uint32, in: string, half_state: string } { out: 0xb55b0b09, in: "C is as portable as Stonehedge!!", half_state: "adl\x01,^\x05\xad" },
    struct { out: uint32, in: string, half_state: string } { out: 0x39111dd0, in: "Even if I could be Shakespeare, I think I should still choose to be Faraday. - A. Huxley", half_state: "adl\x01M\xd1\x0e\xc8" },
    struct { out: uint32, in: string, half_state: string } { out: 0x91dd304f, in: "The fugacity of a constituent in a mixture of gases at a given temperature is proportional to its mole fraction.  Lewis-Randall Rule", half_state: "adl\x01#\xd8\x17\xd7" },
    struct { out: uint32, in: string, half_state: string } { out: 0x2e5d1316, in: "How can you write a big system without C++?  -Paul Glick", half_state: "adl\x01\x8fU\n\x0f" },
    struct { out: uint32, in: string, half_state: string } { out: 0xd0201df6, in: "'Invariant assertions' is the most elegant programming technique!  -Tom Szymanski", half_state: "adl\x01/\x98\x0e\xc4" },
    struct { out: uint32, in: string, half_state: string } { out: 0x211297c8, in: strings::repeat("\xff", 5548) + "8", half_state: "adl\x01\x9a\xa6\xcb\xc1" },
    struct { out: uint32, in: string, half_state: string } { out: 0xbaa198c8, in: strings::repeat("\xff", 5549) + "9", half_state: "adl\x01gu\xcc\xc0" },
    struct { out: uint32, in: string, half_state: string } { out: 0x553499be, in: strings::repeat("\xff", 5550) + "0", half_state: "adl\x01gu\xcc\xc0" },
    struct { out: uint32, in: string, half_state: string } { out: 0xf0c19abe, in: strings::repeat("\xff", 5551) + "1", half_state: "adl\x015CͿ" },
    struct { out: uint32, in: string, half_state: string } { out: 0x8d5c9bbe, in: strings::repeat("\xff", 5552) + "2", half_state: "adl\x015CͿ" },
    struct { out: uint32, in: string, half_state: string } { out: 0x2af69cbe, in: strings::repeat("\xff", 5553) + "3", half_state: "adl\x01\x04\x10ξ" },
    struct { out: uint32, in: string, half_state: string } { out: 0xc9809dbe, in: strings::repeat("\xff", 5554) + "4", half_state: "adl\x01\x04\x10ξ" },
    struct { out: uint32, in: string, half_state: string } { out: 0x69189ebe, in: strings::repeat("\xff", 5555) + "5", half_state: "adl\x01\xd3\xcdϽ" },
    struct { out: uint32, in: string, half_state: string } { out: 0x86af0001, in: strings::repeat("\x00", 1e5), half_state: "adl\x01\xc3P\x00\x01" },
    struct { out: uint32, in: string, half_state: string } { out: 0x79660b4d, in: strings::repeat("a", 1e5), half_state: "adl\x01\x81k\x05\xa7" },
    struct { out: uint32, in: string, half_state: string } { out: 0x110588ee, in: strings::repeat("ABCDEFGHIJKLMNOPQRSTUVWXYZ", 1e4), half_state: "adl\x01e\xd2\xc4p" }
]

// checksum_inner is a slow but simple implementation of the Adler-32 checksum.
// It is a straight port of the sample code in RFC 1950 section 9.
function checksum_inner(p: [byte]) -> uint32 {
    let mutable s1 = 1 as uint32
    let mutable s2 = 0 as uint32
    for x in p {
        s1 = (s1 + (x as uint32)) % MOD
        s2 = (s2 + s1) % MOD
    }
    return (s2 << 16) | s1
}

export function test_golden(mutable t: &testing::T) {
    for g in golden {
        let mutable in = g.in
        if in.length() > 220 {
            in = in[..<100] + "..." + in[in.length() - 100..]
        }
        let p = g.in as [byte]
        {
            let got = checksum_inner(p)
            if got != g.out {
                t.common.errorf("simple implementation: checksum(%q) = 0x%x want 0x%x", in, got, g.out)
                continue
            }
        }
        {
            let got = checksum(p)
            if got != g.out {
                t.common.errorf("optimized implementation: Checksum(%q) = 0x%x want 0x%x", in, got, g.out)
                continue
            }
        }
    }
}

export function test_golden_marshal(mutable t: &testing::T) {
    for g in golden {
        let h = new()
        let h2 = new()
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
        if state as string != g.half_state {
            t.common.errorf("checksum(%q) state = %q, want %q", g.in, state, g.half_state)
            continue
        }
        if state_append as string != g.half_state {
            t.common.errorf("checksum(%q) state = %q, want %q", g.in, state_append, g.half_state)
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
        if h.sum32() != h2.sum32() {
            t.common.errorf("checksum(%q) = 0x%x != marshaled (0x%x)", g.in, h.sum32(), h2.sum32())
        }
    }
}

export function benchmark_adler32_kb(mutable b: &testing::B) {
    b.set_bytes(1024)
    let mutable data = ([byte])::with_length(1024)
    for i in 0..<data.length() {
        data[i] = i as byte
    }
    let h = new()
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
