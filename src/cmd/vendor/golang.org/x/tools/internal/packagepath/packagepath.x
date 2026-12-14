// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package packagepath provides metadata operations on package path
// strings.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/packagepath/packagepath.go
module packagepath

import strings

// can_import reports whether one package is allowed to import another.
// TODO(adonovan): allow customization of the accessibility relation
// (e.g. for Bazel).
export function can_import(from: string, to: string) -> boolean {
    if to == "internal" or strings::has_prefix(to, "internal/") {
        let (first, _, _) = strings::cut(from, "/")
        if strings::contains(first, ".") {
            return false
        }
        if first == "testdata" {
            return false
        }
    }
    if strings::has_suffix(to, "/internal") {
        return strings::has_prefix(from, to[..<to.length() - "/internal".length()])
    }
    {
        let i = strings::last_index(to, "/internal/")
        if i >= 0 {
            return strings::has_prefix(from, to[..<i])
        }
    }
    return true
}

// is_std_package reports whether the specified package path belongs to a
// package in the standard library (including internal dependencies).
export function is_std_package(path: string) -> boolean {
    let mutable slash = strings::index_byte(path, '/')
    if slash < 0 {
        slash = path.length()
    }
    return not strings::contains(path[..<slash], ".") and path != "testdata"
}
