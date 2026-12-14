// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package gover implements support for Go toolchain versions like 1.21.0 and 1.21rc1.
// (For historical reasons, Go does not use semver for its toolchains.)
// This package provides the same basic analysis that golang.org/x/mod/semver does for semver.
//
// The go/version package should be imported instead of this one when possible.
// Note that this package works on "1.21" while go/version works on "go1.21".

// Translated from go1.27.5 src/internal/gover/gover.go
module gover

import cmp

// A Version is a parsed Go version: major[.Minor[.Patch]][kind[pre]]
// The numbers are the original decimal strings to avoid integer overflows
// and since there is very little actual math. (Probably overflow doesn't matter in practice,
// but at the time this code was written, there was an existing test that used
// go1.99999999999, which does not fit in an int on 32-bit platforms.
// The "big decimal" representation avoids the problem entirely.)
export struct Version {
    export major: string,
    export minor: string,
    export patch: string,
    export kind: string,
    export pre: string,
}

// compare returns -1, 0, or +1 depending on whether
// x < y, x == y, or x > y, interpreted as toolchain versions.
// The versions x and y must not begin with a "go" prefix: just "1.21" not "go1.21".
// Malformed versions compare less than well-formed versions and equal to each other.
// The language version "1.21" compares less than the release candidate and eventual releases "1.21rc1" and "1.21.0".
export function compare(x: string, y: string) -> integer {
    let vx = parse(x)
    let vy = parse(y)
    {
        let c = cmp_int(vx.major, vy.major)
        if c != 0 {
            return c
        }
    }
    {
        let c = cmp_int(vx.minor, vy.minor)
        if c != 0 {
            return c
        }
    }
    {
        let c = cmp_int(vx.patch, vy.patch)
        if c != 0 {
            return c
        }
    }
    {
        let c = cmp::compare(vx.kind, vy.kind)
        if c != 0 {
            return c
        }
    }
    {
        let c = cmp_int(vx.pre, vy.pre)
        if c != 0 {
            return c
        }
    }
    return 0
}

// max returns the maximum of x and y interpreted as toolchain versions,
// compared using Compare.
// If x and y compare equal, Max returns x.
export function max(x: string, y: string) -> string {
    if compare(x, y) < 0 {
        return y
    }
    return x
}

// is_lang reports whether v denotes the overall Go language version
// and not a specific release. Starting with the Go 1.21 release, "1.x" denotes
// the overall language version; the first release is "1.x.0".
// The distinction is important because the relative ordering is
// 1.21 < 1.21rc1 < 1.21.0
// meaning that Go 1.21rc1 and Go 1.21.0 will both handle go.mod files that
// say "go 1.21", but Go 1.21rc1 will not handle files that say "go 1.21.0".
export function is_lang(x: string) -> boolean {
    let v = parse(x)
    return v != Version {} and v.patch == "" and v.kind == "" and v.pre == ""
}

// lang returns the Go language version. For example, Lang("1.2.3") == "1.2".
export function lang(x: string) -> string {
    let v = parse(x)
    if v.minor == "" or (v.major == "1" and v.minor == "0") {
        return v.major
    }
    return v.major + "." + v.minor
}

// is_valid reports whether the version x is valid.
export function is_valid(x: string) -> boolean {
    return parse(x) != Version {}
}

// parse parses the Go version string x into a version.
// It returns the zero version if x is malformed.
export function parse(mutable x: string) -> Version {
    let mutable v = Version {}
    let mutable ok: boolean = false
    (v.major, x, ok) = cut_int(x)
    if not ok {
        return Version {}
    }
    if x == "" {
        v.minor = "0"
        v.patch = "0"
        return v
    }
    if x[0] != '.' {
        return Version {}
    }
    (v.minor, x, ok) = cut_int(x[1..])
    if not ok {
        return Version {}
    }
    if x == "" {
        if cmp_int(v.minor, "21") < 0 {
            v.patch = "0"
        }
        return v
    }
    if x[0] == '.' {
        (v.patch, x, ok) = cut_int(x[1..])
        if not ok or x != "" {
            return Version {}
        }
        return v
    }
    let mutable i = 0
    while i < x.length() and (x[i] < '0' or '9' < x[i]) {
        if x[i] < 'a' or 'z' < x[i] {
            return Version {}
        }
        i += 1
    }
    if i == 0 {
        return Version {}
    }
    (v.kind, x) = (x[..<i], x[i..])
    if x == "" {
        return v
    }
    (v.pre, x, ok) = cut_int(x)
    if not ok or x != "" {
        return Version {}
    }
    return v
}

// cut_int scans the leading decimal number at the start of x to an integer
// and returns that value and the rest of the string.
function cut_int(x: string) -> (string, string, boolean) {
    let mutable i = 0
    while i < x.length() and '0' <= x[i] and x[i] <= '9' {
        i += 1
    }
    if i == 0 or (x[0] == '0' and i != 1) {
        return ("", "", false)
    }
    return (x[..<i], x[i..], true)
}

// cmp_int returns cmp.Compare(x, y) interpreting x and y as decimal numbers.
// (Copied from golang.org/x/mod/semver's compareInt.)
export function cmp_int(x: string, y: string) -> integer {
    if x == y {
        return 0
    }
    if x.length() < y.length() {
        return -1
    }
    if x.length() > y.length() {
        return +1
    }
    if x < y {
        return -1
    } else {
        return +1
    }
}

// dec_int returns the decimal string decremented by 1, or the empty string
// if the decimal is all zeroes.
// (Copied from golang.org/x/mod/module's decDecimal.)
export function dec_int(decimal: string) -> string {
    let mutable digits = decimal as [byte]
    let mutable i = digits.length() - 1
    while i >= 0 and digits[i] == '0' {
        digits[i] = '9'
        i -= 1
    }
    if i < 0 {
        return ""
    }
    if i == 0 and digits[i] == '1' and digits.length() > 1 {
        digits = digits[1..]
    } else {
        digits[i] -= 1
    }
    return digits as string
}
