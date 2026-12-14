// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This is a fork of internal/gover for use by x/tools until
// go1.21 and earlier are no longer supported by x/tools.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/versions/gover.go
module versions

import strings

// A gover is a parsed Go gover: major[.Minor[.Patch]][kind[pre]]
// The numbers are the original decimal strings to avoid integer overflows
// and since there is very little actual math. (Probably overflow doesn't matter in practice,
// but at the time this code was written, there was an existing test that used
// go1.99999999999, which does not fit in an int on 32-bit platforms.
// The "big decimal" representation avoids the problem entirely.)
struct Gover {
    major: string,
    minor: string,
    patch: string,
    kind: string,
    pre: string,
}

// compare_inner returns -1, 0, or +1 depending on whether
// x < y, x == y, or x > y, interpreted as toolchain versions.
// The versions x and y must not begin with a "go" prefix: just "1.21" not "go1.21".
// Malformed versions compare less than well-formed versions and equal to each other.
// The language version "1.21" compares less than the release candidate and eventual releases "1.21rc1" and "1.21.0".
function compare_inner(x: string, y: string) -> integer {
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
        let c = strings::compare(vx.kind, vy.kind)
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

// lang_inner returns the Go language version. For example, lang("1.2.3") == "1.2".
function lang_inner(x: string) -> string {
    let v = parse(x)
    if v.minor == "" or (v.major == "1" and v.minor == "0") {
        return v.major
    }
    return v.major + "." + v.minor
}

// is_valid_inner reports whether the version x is valid.
function is_valid_inner(x: string) -> boolean {
    return parse(x) != Gover {}
}

// parse parses the Go version string x into a version.
// It returns the zero version if x is malformed.
function parse(mutable x: string) -> Gover {
    let mutable v = Gover {}
    let mutable ok: boolean = false
    (v.major, x, ok) = cut_int(x)
    if not ok {
        return Gover {}
    }
    if x == "" {
        v.minor = "0"
        v.patch = "0"
        return v
    }
    if x[0] != '.' {
        return Gover {}
    }
    (v.minor, x, ok) = cut_int(x[1..])
    if not ok {
        return Gover {}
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
            return Gover {}
        }
        return v
    }
    let mutable i = 0
    while i < x.length() and (x[i] < '0' or '9' < x[i]) {
        if x[i] < 'a' or 'z' < x[i] {
            return Gover {}
        }
        i += 1
    }
    if i == 0 {
        return Gover {}
    }
    (v.kind, x) = (x[..<i], x[i..])
    if x == "" {
        return v
    }
    (v.pre, x, ok) = cut_int(x)
    if not ok or x != "" {
        return Gover {}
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
function cmp_int(x: string, y: string) -> integer {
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
