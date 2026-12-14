// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package tag contains functionality handling tags and related data.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/internal/tag/tag.go
module tag

import sort

// An Index converts tags to a compact numeric value.
// All elements are of size 4. Tags may be up to 4 bytes long. Excess bytes can
// be used to store additional information about the tag.
export type Index = string

// Index.elem returns the element data at the given index.
export function (s: Index).elem(x: integer) -> string {
    return s[x * 4..<x * 4 + 4] as string
}

// Index.index reports the index of the given key or -1 if it could not be found.
// Only the first key.length() bytes from the start of the 4-byte entries will be
// considered for the search and the first match in Index will be returned.
export function (s: Index).index(key: [byte]) -> integer {
    let n = key.length()
    let index = sort::search(s.length() / 4, function(i: integer) -> boolean {
        return cmp(s[i * 4..<i * 4 + n], key) != -1
    })
    let i = index * 4
    if cmp(s[i..<i + key.length()], key) != 0 {
        return -1
    }
    return index
}

// Index.next finds the next occurrence of key after index x, which must have been
// obtained from a call to Index using the same key. It returns x+1 or -1.
export function (s: Index).next(key: [byte], mutable x: integer) -> integer {
    {
        x += 1
        if x * 4 < s.length() and cmp(s[x * 4..<x * 4 + key.length()], key) == 0 {
            return x
        }
    }
    return -1
}

// cmp returns an integer comparing a and b lexicographically.
function cmp(a: Index, b: [byte]) -> integer {
    let mutable n = a.length()
    if b.length() < n {
        n = b.length()
    }
    for (i, c) in b[..<n] {
        when {
            a[i] > c => {
                return 1
            }
            a[i] < c => {
                return -1
            }
        }
    }
    when {
        a.length() < b.length() => {
            return -1
        }
        a.length() > b.length() => {
            return 1
        }
    }
    return 0
}

// compare returns an integer comparing a and b lexicographically.
export function compare(a: string, b: [byte]) -> integer {
    return cmp(a as Index, b)
}

// fix_case reformats b to the same pattern of cases as form.
// If returns false if string b is malformed.
export function fix_case(form: string, mutable b: [byte]) -> boolean {
    if form.length() != b.length() {
        return false
    }
    for (i, c) in b {
        if form[i] <= 'Z' {
            if c >= 'a' {
                c -= 'z' - 'Z'
            }
            if c < 'A' or 'Z' < c {
                return false
            }
        } else {
            if c <= 'Z' {
                c += 'z' - 'Z'
            }
            if c < 'a' or 'z' < c {
                return false
            }
        }
        b[i] = c
    }
    return true
}
