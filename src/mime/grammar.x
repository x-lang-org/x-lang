// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/mime/grammar.go
module mime

// is_t_special reports whether c is in 'tspecials' as defined by RFC
// 1521 and RFC 2045.
function is_t_special(c: byte) -> boolean {
    // tspecials :=  "(" / ")" / "<" / ">" / "@" /
    // "," / ";" / ":" / "\" / <">
    // "/" / "[" / "]" / "?" / "="
    // mask is a 128-bit bitmap with 1s for allowed bytes,
    // so that the byte c can be tested with a shift and an and.
    // If c >= 128, then 1<<c and 1<<(c-64) will both be zero,
    // and this function will return false.
    const MASK = 0 | (1 << '(') | (1 << ')') | (1 << '<') | (1 << '>') | (1 << '@') | (1 << ',') | (1 << ';') | (1 << ':') | (1 << '\\') | (1 << '"') | (1 << '/') | (1 << '[') | (1 << ']') | (1 << '?') | (1 << '=')
    return (((1 as uint64) << c) & (MASK & ((1 << 64) - 1))) | (((1 as uint64) << (c - 64)) & (MASK >> 64)) != 0
}

// is_token_char reports whether c is in 'token' as defined by RFC
// 1521 and RFC 2045.
function is_token_char(c: byte) -> boolean {
    // token := 1*<any (US-ASCII) CHAR except SPACE, CTLs,
    // or tspecials>
    // mask is a 128-bit bitmap with 1s for allowed bytes,
    // so that the byte c can be tested with a shift and an and.
    // If c >= 128, then 1<<c and 1<<(c-64) will both be zero,
    // and this function will return false.
    const MASK = 0 | (((1 << 10) - 1) << '0') | (((1 << 26) - 1) << 'a') | (((1 << 26) - 1) << 'A') | (1 << '!') | (1 << '#') | (1 << '$') | (1 << '%') | (1 << '&') | (1 << '\'') | (1 << '*') | (1 << '+') | (1 << '-') | (1 << '.') | (1 << '^') | (1 << '_') | (1 << '`') | (1 << '{') | (1 << '|') | (1 << '}') | (1 << '~')
    return (((1 as uint64) << c) & (MASK & ((1 << 64) - 1))) | (((1 as uint64) << (c - 64)) & (MASK >> 64)) != 0
}

// is_token reports whether s is a 'token' as defined by RFC 1521
// and RFC 2045.
function is_token(s: string) -> boolean {
    if s == "" {
        return false
    }
    for c in s as [byte] {
        if not is_token_char(c) {
            return false
        }
    }
    return true
}
