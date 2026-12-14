// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/wtf8_windows_test.go
module syscall_test

import fmt
import slices
import syscall
import testing
import unicode.utf16
import unicode.utf8
import unsafe

let wtf8tests: [struct { str: string, wstr: [uint16] }] = [
    struct { str: string, wstr: [uint16] } { str: "\x00", wstr: [0x00] },
    struct { str: string, wstr: [uint16] } { str: "\x5C", wstr: [0x5C] },
    struct { str: string, wstr: [uint16] } { str: "\x7F", wstr: [0x7F] },
    struct { str: string, wstr: [uint16] } { str: "\xC2\x80", wstr: [0x80] },
    struct { str: string, wstr: [uint16] } { str: "\xD7\x8A", wstr: [0x05CA] },
    struct { str: string, wstr: [uint16] } { str: "\xDF\xBF", wstr: [0x07FF] },
    struct { str: string, wstr: [uint16] } { str: "\xE0\xA0\x80", wstr: [0x0800] },
    struct { str: string, wstr: [uint16] } { str: "\xE2\xB0\xBC", wstr: [0x2C3C] },
    struct { str: string, wstr: [uint16] } { str: "\xEF\xBF\xBF", wstr: [0xFFFF] },
    struct { str: string, wstr: [uint16] } { str: "\xED\xA0\x80", wstr: [0xD800] },
    struct { str: string, wstr: [uint16] } { str: "\xED\xA0\x80\xED\xA0\x80", wstr: [0xD800, 0xD800] },
    struct { str: string, wstr: [uint16] } { str: [0xED, 0xA0, 0x80, 0xA] as string, wstr: [0xD800, 0xA] },
    struct { str: string, wstr: [uint16] } { str: [0xED, 0xA0, 0x80, 0xF0, 0x9D, 0x8C, 0x86, 0xED, 0xA0, 0x80] as string, wstr: [0xD800, 0xD834, 0xDF06, 0xD800] },
    struct { str: string, wstr: [uint16] } { str: "\xED\xA6\xAF", wstr: [0xD9AF] },
    struct { str: string, wstr: [uint16] } { str: "\xED\xAF\xBF", wstr: [0xDBFF] },
    struct { str: string, wstr: [uint16] } { str: "\xED\xB0\x80", wstr: [0xDC00] },
    struct { str: string, wstr: [uint16] } { str: "\xED\xB0\x80\xED\xB0\x80", wstr: [0xDC00, 0xDC00] },
    struct { str: string, wstr: [uint16] } { str: [0xED, 0xB0, 0x80, 0xA] as string, wstr: [0xDC00, 0xA] },
    struct { str: string, wstr: [uint16] } { str: [0xED, 0xB0, 0x80, 0xF0, 0x9D, 0x8C, 0x86, 0xED, 0xB0, 0x80] as string, wstr: [0xDC00, 0xD834, 0xDF06, 0xDC00] },
    struct { str: string, wstr: [uint16] } { str: "\xED\xBB\xAE", wstr: [0xDEEE] },
    struct { str: string, wstr: [uint16] } { str: "\xED\xBF\xBF", wstr: [0xDFFF] },
    struct { str: string, wstr: [uint16] } { str: "\xF0\x90\x80\x80", wstr: [0xD800, 0xDC00] },
    struct { str: string, wstr: [uint16] } { str: "\xF0\x9D\x8C\x86", wstr: [0xD834, 0xDF06] },
    struct { str: string, wstr: [uint16] } { str: "\xF4\x8F\xBF\xBF", wstr: [0xDBFF, 0xDFFF] }
]

//go:linkname test_wtf16_rountrip syscall.TestWTF16Rountrip
export function test_wtf16_rountrip(mutable t: &testing::T) {
    for tt in wtf8tests {
        t.run(fmt::sprintf("%X", tt.str), function(mutable t: &testing::T) {
            let got = syscall::encode_wtf16(tt.str, nil)
            let got2 = syscall::decode_wtf16(got, nil) as string
            if got2 != tt.str {
                t.errorf("got:\n%s\nwant:\n%s", got2, tt.str)
            }
        })
    }
}

//go:linkname test_wtf16_golden syscall.TestWTF16Golden
export function test_wtf16_golden(mutable t: &testing::T) {
    for tt in wtf8tests {
        t.run(fmt::sprintf("%X", tt.str), function(mutable t: &testing::T) {
            let got = syscall::encode_wtf16(tt.str, nil)
            if not slices::equal(got, tt.wstr) {
                t.errorf("got:\n%v\nwant:\n%v", got, tt.wstr)
            }
        })
    }
}

//go:linkname fuzz_encode_wtf16 syscall.FuzzEncodeWTF16
export function fuzz_encode_wtf16(mutable f: &testing::F) {
    for tt in wtf8tests {
        f.add(tt.str)
    }
    f.fuzz(function(mutable t: &testing::T, b: string) {
        let got = syscall::encode_wtf16(b, nil)
        syscall::decode_wtf16(got, nil)
        if utf8::valid_string(b) {
            let want = utf16::encode(b as [character])
            if not slices::equal(got, want) {
                t.errorf("got:\n%v\nwant:\n%v", got, want)
            }
        }
    })
}

//go:linkname fuzz_decode_wtf16 syscall.FuzzDecodeWTF16
export function fuzz_decode_wtf16(mutable f: &testing::F) {
    for tt in wtf8tests {
        let b = unsafe::slice(unsafe::slice_data(tt.wstr) as unsafe::Pointer as &uint8, tt.wstr.length() * 2)
        f.add(b)
    }
    f.fuzz(function(mutable t: &testing::T, b: [byte]) {
        let u16 = unsafe::slice(unsafe::slice_data(b) as unsafe::Pointer as &uint16, b.length() / 2)
        let got = syscall::decode_wtf16(u16, nil)
        if utf8::valid(got) {
            let want = utf16::decode(u16)
            if got as string != want as string {
                t.errorf("got:\n%s\nwant:\n%s", got as string, want as string)
            }
        }
        let got2 = syscall::encode_wtf16(got as string, nil)
        if not slices::equal(got2, u16) {
            t.errorf("got:\n%v\nwant:\n%v", got2, u16)
        }
    })
}
