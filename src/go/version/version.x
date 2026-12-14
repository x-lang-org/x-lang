// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package version provides operations on [Go versions]
// in [Go toolchain name syntax]: strings like
// "go1.20", "go1.21.0", "go1.22rc2", and "go1.23.4-custom".
//
// [Go versions]: https://go.dev/doc/toolchain#version
// [Go toolchain name syntax]: https://go.dev/doc/toolchain#name

// Translated from go1.27.5 src/go/version/version.go
module version

import internal.gover
import strings

// strip_go converts from a "go1.21-custom" version to a "1.21" version.
// If v does not start with "go", stripGo returns the empty string (a known invalid version).
function strip_go(mutable v: string) -> string {
    (v, _, _) = strings::cut(v, "-")
    if v.length() < 2 or v[..<2] != "go" {
        return ""
    }
    return v[2..]
}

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
    let v = gover::lang(strip_go(x))
    if v == "" {
        return ""
    }
    if strings::has_prefix(x[2..], v) {
        return x[..<2 + v.length()]
    } else {
        return "go" + v
    }
}

// compare returns -1, 0, or +1 depending on whether
// x < y, x == y, or x > y, interpreted as Go versions.
// The versions x and y must begin with a "go" prefix: "go1.21" not "1.21".
// Invalid versions, including the empty string, compare less than
// valid versions and equal to each other.
// The language version "go1.21" compares less than the
// release candidate and eventual releases "go1.21rc1" and "go1.21.0".
export function compare(x: string, y: string) -> integer {
    return gover::compare(strip_go(x), strip_go(y))
}

// is_valid reports whether the version x is valid.
export function is_valid(x: string) -> boolean {
    return gover::is_valid(strip_go(x))
}
