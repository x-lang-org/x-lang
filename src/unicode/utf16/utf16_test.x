// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/unicode/utf16/utf16_test.go
module utf16_test

import internal.testenv
import slices
import testing
import unicode
import unicode.utf16 as .

// Validate the constants redefined from unicode.
export function test_constants(mutable t: &testing::T) {
    if max_rune != unicode::MAX_RUNE {
        t.common.errorf("utf16.maxRune is wrong: %x should be %x", max_rune, unicode::MAX_RUNE)
    }
    if replacement_char != unicode::REPLACEMENT_CHAR {
        t.common.errorf("utf16.replacementChar is wrong: %x should be %x", replacement_char, unicode::REPLACEMENT_CHAR)
    }
}

export function test_rune_len(mutable t: &testing::T) {
    for tt in [
        struct { r: int32, length: integer } { r: 0, length: 1 },
        struct { r: int32, length: integer } { r: surr1 - 1, length: 1 },
        struct { r: int32, length: integer } { r: surr3, length: 1 },
        struct { r: int32, length: integer } { r: surr_self - 1, length: 1 },
        struct { r: int32, length: integer } { r: surr_self, length: 2 },
        struct { r: int32, length: integer } { r: max_rune, length: 2 },
        struct { r: int32, length: integer } { r: max_rune + 1, length: -1 },
        struct { r: int32, length: integer } { r: -1, length: -1 }
    ] {
        {
            let length = rune_len(tt.r)
            if length != tt.length {
                t.common.errorf("RuneLen(%#U) = %d, want %d", tt.r, length, tt.length)
            }
        }
    }
}

struct EncodeTest {
    in: [character],
    out: [uint16],
}

let encode_tests: [EncodeTest] = [EncodeTest { in: [1, 2, 3, 4], out: [1, 2, 3, 4] }, EncodeTest { in: [0xffff, 0x10000, 0x10001, 0x12345, 0x10ffff], out: [0xffff, 0xd800, 0xdc00, 0xd800, 0xdc01, 0xd808, 0xdf45, 0xdbff, 0xdfff] }, EncodeTest { in: ['a', 'b', 0xd7ff, 0xd800, 0xdfff, 0xe000, 0x110000, -1], out: ['a', 'b', 0xd7ff, 0xfffd, 0xfffd, 0xe000, 0xfffd, 0xfffd] }]

export function test_encode(mutable t: &testing::T) {
    for tt in encode_tests {
        let out = encode(tt.in)
        if not slices::equal(out, tt.out) {
            t.common.errorf("Encode(%x) = %x; want %x", tt.in, out, tt.out)
        }
    }
}

export function test_append_rune(mutable t: &testing::T) {
    for tt in encode_tests {
        let mutable out: [uint16] = nil
        for u in tt.in {
            out = append_rune(out, u)
        }
        if not slices::equal(out, tt.out) {
            t.common.errorf("AppendRune(%x) = %x; want %x", tt.in, out, tt.out)
        }
    }
}

export function test_encode_rune(mutable t: &testing::T) {
    for (i, tt) in encode_tests {
        let mutable j = 0
        for r in tt.in {
            let (r1, r2) = encode_rune(r)
            if r < 0x10000 or r > unicode::MAX_RUNE {
                if j >= tt.out.length() {
                    t.common.errorf("#%d: ran out of tt.out", i)
                    break
                }
                if r1 != unicode::REPLACEMENT_CHAR or r2 != unicode::REPLACEMENT_CHAR {
                    t.common.errorf("EncodeRune(%#x) = %#x, %#x; want 0xfffd, 0xfffd", r, r1, r2)
                }
                j += 1
            } else {
                if j + 1 >= tt.out.length() {
                    t.common.errorf("#%d: ran out of tt.out", i)
                    break
                }
                if r1 != tt.out[j] as character or r2 != tt.out[j + 1] as character {
                    t.common.errorf("EncodeRune(%#x) = %#x, %#x; want %#x, %#x", r, r1, r2, tt.out[j], tt.out[j + 1])
                }
                j += 2
                let dec = decode_rune(r1, r2)
                if dec != r {
                    t.common.errorf("DecodeRune(%#x, %#x) = %#x; want %#x", r1, r2, dec, r)
                }
            }
        }
        if j != tt.out.length() {
            t.common.errorf("#%d: EncodeRune didn't generate enough output", i)
        }
    }
}

struct DecodeTest {
    in: [uint16],
    out: [character],
}

let decode_tests: [DecodeTest] = [DecodeTest { in: [1, 2, 3, 4], out: [1, 2, 3, 4] }, DecodeTest { in: [0xffff, 0xd800, 0xdc00, 0xd800, 0xdc01, 0xd808, 0xdf45, 0xdbff, 0xdfff], out: [0xffff, 0x10000, 0x10001, 0x12345, 0x10ffff] }, DecodeTest { in: [0xd800, 'a'], out: [0xfffd, 'a'] }, DecodeTest { in: [0xdfff], out: [0xfffd] }]

export function test_allocations_decode(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    for tt in decode_tests {
        let allocs = testing::allocs_per_run(10, function() {
            let out = decode(tt.in)
            if out == nil {
                t.common.errorf("Decode(%x) = nil", tt.in)
            }
        })
        if allocs > 0 {
            t.common.errorf("Decode allocated %v times", allocs)
        }
    }
}

export function test_decode(mutable t: &testing::T) {
    for tt in decode_tests {
        let out = decode(tt.in)
        if not slices::equal(out, tt.out) {
            t.common.errorf("Decode(%x) = %x; want %x", tt.in, out, tt.out)
        }
    }
}

let decode_rune_tests: [struct { r1: character, r2: character, want: character }] = [
    struct { r1: int32, r2: int32, want: int32 } { r1: 0xd800, r2: 0xdc00, want: 0x10000 },
    struct { r1: int32, r2: int32, want: int32 } { r1: 0xd800, r2: 0xdc01, want: 0x10001 },
    struct { r1: int32, r2: int32, want: int32 } { r1: 0xd808, r2: 0xdf45, want: 0x12345 },
    struct { r1: int32, r2: int32, want: int32 } { r1: 0xdbff, r2: 0xdfff, want: 0x10ffff },
    struct { r1: int32, r2: int32, want: int32 } { r1: 0xd800, r2: 'a', want: 0xfffd }
]

export function test_decode_rune(mutable t: &testing::T) {
    for (i, tt) in decode_rune_tests {
        let got = decode_rune(tt.r1, tt.r2)
        if got != tt.want {
            t.common.errorf("%d: DecodeRune(%q, %q) = %v; want %v", i, tt.r1, tt.r2, got, tt.want)
        }
    }
}

let surrogate_tests: [struct { r: character, want: boolean }] = [
    struct { r: int32, want: boolean } { r: '\u007A', want: false },
    struct { r: int32, want: boolean } { r: '\u6C34', want: false },
    struct { r: int32, want: boolean } { r: '\uFEFF', want: false },
    struct { r: int32, want: boolean } { r: '\U00010000', want: false },
    struct { r: int32, want: boolean } { r: '\U0001D11E', want: false },
    struct { r: int32, want: boolean } { r: '\U0010FFFD', want: false },
    struct { r: int32, want: boolean } { r: 0xd7ff as character, want: false },
    struct { r: int32, want: boolean } { r: 0xd800 as character, want: true },
    struct { r: int32, want: boolean } { r: 0xdc00 as character, want: true },
    struct { r: int32, want: boolean } { r: 0xe000 as character, want: false },
    struct { r: int32, want: boolean } { r: 0xdfff as character, want: true }
]

export function test_is_surrogate(mutable t: &testing::T) {
    for (i, tt) in surrogate_tests {
        let got = is_surrogate(tt.r)
        if got != tt.want {
            t.common.errorf("%d: IsSurrogate(%q) = %v; want %v", i, tt.r, got, tt.want)
        }
    }
}

export function benchmark_decode_valid_ascii(b: &testing::B) {
    let data: [uint16] = [104, 101, 108, 108, 111, 32, 119, 111, 114, 108, 100]
    {
        let mutable i = 0
        while i < b.n {
            decode(data)
            i += 1
        }
    }
}

export function benchmark_decode_valid_japanese_chars(b: &testing::B) {
    let data: [uint16] = [26085, 26412, 35486, 26085, 26412, 35486, 26085, 26412, 35486]
    {
        let mutable i = 0
        while i < b.n {
            decode(data)
            i += 1
        }
    }
}

export function benchmark_decode_rune(mutable b: &testing::B) {
    let mutable rs = ([character])::with_length(10)
    for (i, u) in ['𝓐', '𝓑', '𝓒', '𝓓', '𝓔'] {
        (rs[2 * i], rs[2 * i + 1]) = encode_rune(u)
    }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            {
                let mutable j = 0
                while j < 5 {
                    decode_rune(rs[2 * j], rs[2 * j + 1])
                    j += 1
                }
            }
            i += 1
        }
    }
}

export function benchmark_encode_valid_ascii(b: &testing::B) {
    let data: [character] = ['h', 'e', 'l', 'l', 'o']
    {
        let mutable i = 0
        while i < b.n {
            encode(data)
            i += 1
        }
    }
}

export function benchmark_encode_valid_japanese_chars(b: &testing::B) {
    let data: [character] = ['日', '本', '語']
    {
        let mutable i = 0
        while i < b.n {
            encode(data)
            i += 1
        }
    }
}

export function benchmark_append_rune_valid_ascii(b: &testing::B) {
    let data: [character] = ['h', 'e', 'l', 'l', 'o']
    let mutable a = ([uint16])::with_capacity(data.length() * 2)
    {
        let mutable i = 0
        while i < b.n {
            for u in data {
                a = append_rune(a, u)
            }
            a = a[..<0]
            i += 1
        }
    }
}

export function benchmark_append_rune_valid_japanese_chars(b: &testing::B) {
    let data: [character] = ['日', '本', '語']
    let mutable a = ([uint16])::with_capacity(data.length() * 2)
    {
        let mutable i = 0
        while i < b.n {
            for u in data {
                a = append_rune(a, u)
            }
            a = a[..<0]
            i += 1
        }
    }
}

export function benchmark_encode_rune(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            for u in ['𝓐', '𝓑', '𝓒', '𝓓', '𝓔'] {
                encode_rune(u)
            }
            i += 1
        }
    }
}
