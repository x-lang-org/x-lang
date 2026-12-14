// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/ascii/print.go
module ascii

import strings
import unicode

// equal_fold is `strings::equal_fold`, ASCII only. It reports whether s and t
// are equal, ASCII-case-insensitively.
export function equal_fold(s: string, t: string) -> boolean {
    if s.length() != t.length() {
        return false
    }
    {
        let mutable i = 0
        while i < s.length() {
            if lower(s[i]) != lower(t[i]) {
                return false
            }
            i += 1
        }
    }
    return true
}

// lower returns the ASCII lowercase version of b.
function lower(b: byte) -> byte {
    if 'A' <= b and b <= 'Z' {
        return b + 'a' - 'A'
    }
    return b
}

// is_print returns whether s is ASCII and printable according to
// https://tools.ietf.org/html/rfc20#section-4.2.
export function is_print(s: string) -> boolean {
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] < ' ' or s[i] > '~' {
                return false
            }
            i += 1
        }
    }
    return true
}

// is returns whether s is ASCII.
export function is(s: string) -> boolean {
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] > unicode::MAX_ASCII {
                return false
            }
            i += 1
        }
    }
    return true
}

// to_lower returns the lowercase version of s if s is ASCII and printable.
export function to_lower(s: string) -> (string, boolean) {
    if not is_print(s) {
        return ("", false)
    }
    return (strings::to_lower(s), true)
}
