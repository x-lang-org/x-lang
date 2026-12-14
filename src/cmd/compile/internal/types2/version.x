// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/version.go
module types2

import fmt
import go.version
import internal.goversion

// A goVersion is a Go language version string of the form "go1.%d"
// where d is the minor version number. goVersion strings don't
// contain release numbers ("go1.20.1" is not a valid goVersion).
type GoVersion = string

// as_go_version returns v as a goVersion (e.g., "go1.20.1" becomes "go1.20").
// If v is not a valid Go version, the result is the empty string.
function as_go_version(v: string) -> GoVersion {
    return version::lang(v) as GoVersion
}

// GoVersion.is_valid reports whether v is a valid Go version.
function (v: GoVersion).is_valid() -> boolean {
    return v != ""
}

// GoVersion.cmp returns -1, 0, or +1 depending on whether x < y, x == y, or x > y,
// interpreted as Go versions.
function (x: GoVersion).cmp(y: GoVersion) -> integer {
    return version::compare(x as string, y as string)
}

// Go versions that introduced language changes
let go1_9 = as_go_version("go1.9")

let go1_13 = as_go_version("go1.13")

let go1_14 = as_go_version("go1.14")

let go1_17 = as_go_version("go1.17")

let go1_18 = as_go_version("go1.18")

let go1_20 = as_go_version("go1.20")

let go1_21 = as_go_version("go1.21")

let go1_22 = as_go_version("go1.22")

let go1_23 = as_go_version("go1.23")

let go1_26 = as_go_version("go1.26")

let go1_27 = as_go_version("go1.27")

// current (deployed) Go version
let go_current = as_go_version(fmt::sprintf("go1.%d", goversion::VERSION))

// Checker.allow_version reports whether the current effective Go version
// (which may vary from one file to another) is allowed to use the
// feature version (want).
function (check: &Checker).allow_version(want: GoVersion) -> boolean {
    return not check.environment.version.is_valid() or check.environment.version.cmp(want) >= 0
}

// Checker.verify_versionf is like allowVersion but also accepts a format string and arguments
// which are used to report a version error if allowVersion returns false.
function (mutable check: &Checker).verify_versionf(at: Poser, v: GoVersion, format: string, args: [any]...) -> boolean {
    if not check.allow_version(v) {
        check.version_errorf(at, v, format, args...)
        return false
    }
    return true
}
