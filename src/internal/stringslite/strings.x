// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package stringslite implements a subset of strings,
// only using packages that may be imported by "os".
//
// Tests for these functions are in the strings package.

// Translated from go1.27.5 src/internal/stringslite/strings.go
module stringslite

import internal.bytealg
import unsafe

export function has_prefix(s: string, prefix: string) -> boolean {
    return s.length() >= prefix.length() and s[..<prefix.length()] == prefix
}

export function has_suffix(s: string, suffix: string) -> boolean {
    return s.length() >= suffix.length() and s[s.length() - suffix.length()..] == suffix
}

export function index_byte(s: string, c: byte) -> integer {
    return bytealg::index_byte_string(s, c)
}

export function index(s: string, substr: string) -> integer {
    let n = substr.length()
    when {
        n == 0 or substr == s => {
            return 0
        }
        n == 1 => {
            return index_byte(s, substr[0])
        }
        n >= s.length() => {
            return -1
        }
        n <= bytealg::max_len and s.length() <= bytealg::MAX_BRUTE_FORCE => {
            return bytealg::index_string(s, substr)
        }
    }
    let c0 = substr[0]
    let c1 = substr[1]
    let mutable i = 0
    let t = s.length() - n + 1
    let mutable fails = 0
    while i < t {
        if s[i] != c0 {
            let o = index_byte(s[i + 1..<t], c0)
            if o < 0 {
                return -1
            }
            i += o + 1
        }
        if s[i + 1] == c1 and s[i..<i + n] == substr {
            return i
        }
        i += 1
        fails += 1
        if n <= bytealg::max_len and fails > bytealg::cutover(i) {
            let r = bytealg::index_string(s[i..], substr)
            if r >= 0 {
                return r + i
            }
            return -1
        } else if n > bytealg::max_len and fails >= 4 + (i >> 4) and i < t {
            let j = bytealg::index_rabin_karp(s[i..], substr)
            if j < 0 {
                return -1
            }
            return i + j
        }
    }
    return -1
}

export function cut(s: string, sep: string) -> (string, string, boolean) {
    {
        let i = index(s, sep)
        if i >= 0 {
            return (s[..<i], s[i + sep.length()..], true)
        }
    }
    return (s, "", false)
}

export function cut_prefix(s: string, prefix: string) -> (string, boolean) {
    if not has_prefix(s, prefix) {
        return (s, false)
    }
    return (s[prefix.length()..], true)
}

export function cut_suffix(s: string, suffix: string) -> (string, boolean) {
    if not has_suffix(s, suffix) {
        return (s, false)
    }
    return (s[..<s.length() - suffix.length()], true)
}

export function trim_prefix(s: string, prefix: string) -> string {
    if has_prefix(s, prefix) {
        return s[prefix.length()..]
    }
    return s
}

export function trim_suffix(s: string, suffix: string) -> string {
    if has_suffix(s, suffix) {
        return s[..<s.length() - suffix.length()]
    }
    return s
}

export function clone(s: string) -> string {
    if s.length() == 0 {
        return ""
    }
    let mutable b = ([byte])::with_length(s.length())
    b.copy_from(s)
    return unsafe::string(&b[0], b.length())
}
