// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/objabi/path.go
module objabi

import fmt
import strconv
import strings

// path_to_prefix converts raw string to the prefix that will be used in the
// symbol table. All control characters, space, '%' and '"', as well as
// non-7-bit clean bytes turn into %xx. The period needs escaping only in the
// last segment of the path, and it makes for happier users if we escape that as
// little as possible.
export function path_to_prefix(s: string) -> string {
    let slash = strings::last_index(s, "/")
    let mutable n = 0
    {
        let mutable r = 0
        while r < s.length() {
            {
                let c = s[r]
                if c <= ' ' or (c == '.' and r > slash) or c == '%' or c == '"' or c >= 0x7F {
                    n += 1
                }
            }
            r += 1
        }
    }
    if n == 0 {
        return s
    }
    // escape
    const HEX = "0123456789abcdef"
    let mutable p = ([byte])::with_capacity(s.length() + 2 * n)
    {
        let mutable r = 0
        while r < s.length() {
            {
                let c = s[r]
                if c <= ' ' or (c == '.' and r > slash) or c == '%' or c == '"' or c >= 0x7F {
                    p = p.appending_all(['%', HEX[c >> 4], HEX[c & 0xF]])
                } else {
                    p = p.appending(c)
                }
            }
            r += 1
        }
    }
    return p as string
}

// prefix_to_path is the inverse of PathToPrefix, replacing escape sequences with
// the original character.
export function prefix_to_path(s: string) -> (string, Error) {
    let percent = strings::index_byte(s, '%')
    if percent == -1 {
        return (s, nil)
    }
    let mutable p = ([byte])::with_capacity(s.length())
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] != '%' {
                p = p.appending(s[i])
                i += 1
                continue
            }
            if i + 2 >= s.length() {
                return ("", fmt::errorf("malformed prefix %q: escape sequence must contain two hex digits", s))
            }
            let (b, err) = strconv::parse_uint(s[i + 1..<i + 3], 16, 8)
            if err != nil {
                return ("", fmt::errorf("malformed prefix %q: escape sequence %q must contain two hex digits", s, s[i..<i + 3]))
            }
            p = p.appending(b as byte)
            i += 3
        }
    }
    return (p as string, nil)
}
