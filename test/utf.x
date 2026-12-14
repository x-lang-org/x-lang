// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test UTF-8 in strings and character constants.

// X 0.0.1 — test/utf.x
module main

import unicode.utf8

function main() {
    let mutable chars: [character; 6] = ([int32; 6])::zero()
    chars[0] = 'a'
    chars[1] = 'b'
    chars[2] = 'c'
    chars[3] = '\u65e5'
    chars[4] = '\u672c'
    chars[5] = '\u8a9e'
    let mutable s = ""
    {
        let mutable i = 0
        while i < 6 {
            s += chars[i] as string
            i += 1
        }
    }
    let l = s.length()
    {
        let mutable w = 0
        let mutable i = 0
        let mutable j = 0
        while i < l {
            let mutable r: character = '\0'
            (r, w) = utf8::decode_rune_in_string(s[i..<s.length()])
            if w == 0 {
                panic("zero width in string")
            }
            if r != chars[j] {
                panic("wrong value from string")
            }
            j += 1
            i += w
        }
    }
    // encoded as bytes:  'a' 'b' 'c' e6 97 a5 e6 9c ac e8 aa 9e
    const L = 12
    if L != l {
        panic("wrong length constructing array")
    }
    let mutable a = ([byte])::with_length(L)
    a[0] = 'a'
    a[1] = 'b'
    a[2] = 'c'
    a[3] = 0xe6
    a[4] = 0x97
    a[5] = 0xa5
    a[6] = 0xe6
    a[7] = 0x9c
    a[8] = 0xac
    a[9] = 0xe8
    a[10] = 0xaa
    a[11] = 0x9e
    {
        let mutable w = 0
        let mutable i = 0
        let mutable j = 0
        while i < L {
            let mutable r: character = '\0'
            (r, w) = utf8::decode_rune(a[i..<L])
            if w == 0 {
                panic("zero width in bytes")
            }
            if r != chars[j] {
                panic("wrong value from bytes")
            }
            j += 1
            i += w
        }
    }
}
