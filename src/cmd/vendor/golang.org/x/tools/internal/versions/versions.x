// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/versions/versions.go
module versions

import strings

// lang returns the Go language version for version x.
// If x is not a valid version, Lang returns the empty string.
// For example:
// Lang("go1.21rc2") = "go1.21"
// Lang("go1.21.2") = "go1.21"
// Lang("go1.21") = "go1.21"
// Lang("go1") = "go1"
// Lang("bad") = ""
// Lang("1.21") = ""
export function lang(x: string) -> string {
    let v = lang_inner(strip_go(x))
    if v == "" {
        return ""
    }
    return x[..<2 + v.length()]
}

// compare returns -1, 0, or +1 depending on whether
// x < y, x == y, or x > y, interpreted as Go versions.
// The versions x and y must begin with a "go" prefix: "go1.21" not "1.21".
// Invalid versions, including the empty string, compare less than
// valid versions and equal to each other.
// The language version "go1.21" compares less than the
// release candidate and eventual releases "go1.21rc1" and "go1.21.0".
// Custom toolchain suffixes are ignored during comparison:
// "go1.21.0" and "go1.21.0-bigcorp" are equal.
export function compare(x: string, y: string) -> integer {
    return compare_inner(strip_go(x), strip_go(y))
}

// is_valid reports whether the version x is valid.
export function is_valid(x: string) -> boolean {
    return is_valid_inner(strip_go(x))
}

// strip_go converts from a "go1.21" version to a "1.21" version.
// If v does not start with "go", stripGo returns the empty string (a known invalid version).
function strip_go(mutable v: string) -> string {
    (v, _, _) = strings::cut(v, "-")
    if v.length() < 2 or v[..<2] != "go" {
        return ""
    }
    return v[2..]
}
