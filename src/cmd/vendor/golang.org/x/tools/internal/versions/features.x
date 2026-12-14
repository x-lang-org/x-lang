// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/versions/features.go
module versions

export const GO1_17 = "go1.17"

export const GO1_18 = "go1.18"

export const GO1_19 = "go1.19"

export const GO1_20 = "go1.20"

export const GO1_21 = "go1.21"

export const GO1_22 = "go1.22"

export const GO1_23 = "go1.23"

export const GO1_24 = "go1.24"

export const GO1_25 = "go1.25"

export const GO1_26 = "go1.26"

export const GO1_27 = "go1.27"

// FUTURE is an invalid unknown Go version sometime in the future.
// Do not use directly with Compare.
export const FUTURE = ""

// at_least reports whether the file version v comes after a Go release.
// Use this predicate to enable a behavior once a certain Go release
// has happened (and stays enabled in the future).
export function at_least(v: string, release: string) -> boolean {
    if v == FUTURE {
        return true
    }
    return compare(lang(v), lang(release)) >= 0
}

// before reports whether the file version v is strictly before a Go release.
// Use this predicate to disable a behavior once a certain Go release
// has happened (and stays enabled in the future).
export function before(v: string, release: string) -> boolean {
    if v == FUTURE {
        return false
    }
    return compare(lang(v), lang(release)) < 0
}
