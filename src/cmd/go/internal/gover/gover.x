// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package gover implements support for Go toolchain versions like 1.21.0 and 1.21rc1.
// (For historical reasons, Go does not use semver for its toolchains.)
// This package provides the same basic analysis that golang.org/x/mod/semver does for semver.
// It also provides some helpers for extracting versions from go.mod files
// and for dealing with module.Versions that may use Go versions or semver
// depending on the module path.

// Translated from go1.27.5 src/cmd/go/internal/gover/gover.go
module gover

import internal.gover

// compare returns -1, 0, or +1 depending on whether
// x < y, x == y, or x > y, interpreted as toolchain versions.
// The versions x and y must not begin with a "go" prefix: just "1.21" not "go1.21".
// Malformed versions compare less than well-formed versions and equal to each other.
// The language version "1.21" compares less than the release candidate and eventual releases "1.21rc1" and "1.21.0".
export function compare(x: string, y: string) -> integer {
    return gover::compare(x, y)
}

// max returns the maximum of x and y interpreted as toolchain versions,
// compared using Compare.
// If x and y compare equal, Max returns x.
export function max(x: string, y: string) -> string {
    return gover::max(x, y)
}

// is_lang reports whether v denotes the overall Go language version
// and not a specific release. Starting with the Go 1.21 release, "1.x" denotes
// the overall language version; the first release is "1.x.0".
// The distinction is important because the relative ordering is
// 1.21 < 1.21rc1 < 1.21.0
// meaning that Go 1.21rc1 and Go 1.21.0 will both handle go.mod files that
// say "go 1.21", but Go 1.21rc1 will not handle files that say "go 1.21.0".
export function is_lang(x: string) -> boolean {
    return gover::is_lang(x)
}

// lang returns the Go language version. For example, Lang("1.2.3") == "1.2".
export function lang(x: string) -> string {
    return gover::lang(x)
}

// is_prerelease reports whether v denotes a Go prerelease version.
export function is_prerelease(x: string) -> boolean {
    return gover::parse(x).kind != ""
}

// prev returns the Go major release immediately preceding v,
// or v itself if v is the first Go major release (1.0) or not a supported
// Go version.
// Examples:
// Prev("1.2") = "1.1"
// Prev("1.3rc4") = "1.2"
export function prev(x: string) -> string {
    let v = gover::parse(x)
    if gover::cmp_int(v.minor, "1") <= 0 {
        return v.major
    }
    return v.major + "." + gover::dec_int(v.minor)
}

// is_valid reports whether the version x is valid.
export function is_valid(x: string) -> boolean {
    return gover::is_valid(x)
}
