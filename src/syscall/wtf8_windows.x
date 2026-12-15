// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Windows UTF-16 strings can contain unpaired surrogates, which can't be
// decoded into a valid UTF-8 string. This file defines a set of functions
// that can be used to encode and decode potentially ill-formed UTF-16 strings
// by using the [the WTF-8 encoding](https://simonsapin.github.io/wtf-8/).
//
// WTF-8 is a strict superset of UTF-8, i.e. any string that is
// well-formed in UTF-8 is also well-formed in WTF-8 and the content
// is unchanged. Also, the conversion never fails and is lossless.
//
// The benefit of using WTF-8 instead of UTF-8 when decoding a UTF-16 string
// is that the conversion is lossless even for ill-formed UTF-16 strings.
// This property allows to read an ill-formed UTF-16 string, convert it
// to a Go string, and convert it back to the same original UTF-16 string.
//
// See go.dev/issues/59971 for more info.

// X 0.0.3 — src/syscall/wtf8_windows.x
module syscall

import unicode.utf16
import unicode.utf8
import unsafe as _

const SURR1 = 0xd800

const SURR2 = 0xdc00

const SURR3 = 0xe000

const TX = 0b10000000

const T3 = 0b11100000

const MASKX = 0b00111111

const MASK3 = 0b00001111

const RUNE1_MAX = (1 << 7) - 1

const RUNE2_MAX = (1 << 11) - 1

//x:linkname encode_wtf16_inner syscall.encodeWTF16
// encode_wtf16_inner returns the potentially ill-formed
// UTF-16 encoding of s.
function encode_wtf16_inner(s: string, mutable buf: [uint16]) -> [uint16] {
    {
        let mutable i = 0
        while i < s.length() {
            let (mutable r, size) = utf8::decode_rune_in_string(s[i..])
            if r == utf8::RUNE_ERROR {
                {
                    let sc = s[i..]
                    if sc.length() >= 3 and sc[0] == 0xED and 0xA0 <= sc[1] and sc[1] <= 0xBF and 0x80 <= sc[2] and sc[2] <= 0xBF {
                        r = (((sc[0] & MASK3) as character) << 12) + (((sc[1] & MASKX) as character) << 6) + ((sc[2] & MASKX) as character)
                        buf = buf.appending(r as uint16)
                        i += 3
                        continue
                    }
                }
            }
            i += size
            buf = utf16::append_rune(buf, r)
        }
    }
    return buf
}

//x:linkname decode_wtf16_inner syscall.decodeWTF16
// decode_wtf16_inner returns the WTF-8 encoding of
// the potentially ill-formed UTF-16 s.
function decode_wtf16_inner(s: [uint16], mutable buf: [byte]) -> [byte] {
    {
        let mutable i = 0
        while i < s.length() {
            let mutable ar: character = '\0'
            {
                let r = s[i]
                when {
                    r < SURR1 | SURR3 <= r => {
                        ar = r as character
                    }
                    SURR1 <= r and r < SURR2 and i + 1 < s.length() and SURR2 <= s[i + 1] and s[i + 1] < SURR3 => {
                        ar = utf16::decode_rune(r as character, s[i + 1] as character)
                        i += 1
                    }
                    _ => {
                        ar = r as character
                        if ar > utf8::MAX_RUNE {
                            ar = utf8::RUNE_ERROR
                        }
                        buf = buf.appending_all([T3 | ((ar >> 12) as byte), TX | (((ar >> 6) as byte) & MASKX), TX | ((ar as byte) & MASKX)])
                        i += 1
                        continue
                    }
                }
            }
            buf = utf8::append_rune(buf, ar)
            i += 1
        }
    }
    return buf
}
