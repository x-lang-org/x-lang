// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/sys/cpu/parse.go
module cpu

import strconv
import unsafe as _

//go:linkname parse_release golang.org/x/sys/cpu.parseRelease
// parse_release parses a dot-separated version number. It follows the semver
// syntax, but allows the minor and patch versions to be elided.
// This is a copy of the Go runtime's parseRelease from
// https://golang.org/cl/209597.
function parse_release(mutable rel: string) -> (integer, integer, integer, boolean) {
    let mutable major: integer = 0
    let mutable minor: integer = 0
    let mutable patch: integer = 0
    let mutable ok: boolean = false
    for i in 0..<rel.length() {
        if rel[i] == '-' or rel[i] == '+' {
            rel = rel[..<i]
            break
        }
    }
    let next = function() -> (integer, boolean) {
        for i in 0..<rel.length() {
            if rel[i] == '.' {
                let (ver, err) = strconv::atoi(rel[..<i])
                rel = rel[i + 1..]
                return (ver, err == nil)
            }
        }
        let (ver, err) = strconv::atoi(rel)
        rel = ""
        return (ver, err == nil)
    }
    {
        (major, ok) = next()
        if not ok or rel == "" {
            return (major, minor, patch, ok)
        }
    }
    {
        (minor, ok) = next()
        if not ok or rel == "" {
            return (major, minor, patch, ok)
        }
    }
    (patch, ok) = next()
    return (major, minor, patch, ok)
}
