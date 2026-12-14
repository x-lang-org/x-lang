// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package maps defines various functions useful with maps of any type.
//
// This package does not have any special handling for non-reflexive keys
// (keys k where k != k), such as floating-point NaNs.

// Translated from go1.27.5 src/maps/maps.go
module maps

import unsafe as _

// equal reports whether two maps contain the same key/value pairs.
// Values are compared using ==.
export function equal<M1: {K: V}, M2: {K: V}, K: Comparable, V: Comparable>(m1: M1, m2: M2) -> boolean {
    if m1.length() != m2.length() {
        return false
    }
    for (k, v1) in m1 {
        {
            let (v2, ok) = m2[k]
            if not ok or v1 != v2 {
                return false
            }
        }
    }
    return true
}

// equal_func is like Equal, but compares values using eq.
// Keys are still compared with ==.
export function equal_func<M1: {K: V1}, M2: {K: V2}, K: Comparable, V1, V2>(m1: M1, m2: M2, eq: (V1, V2) -> boolean) -> boolean {
    if m1.length() != m2.length() {
        return false
    }
    for (k, v1) in m1 {
        {
            let (v2, ok) = m2[k]
            if not ok or not eq(v1, v2) {
                return false
            }
        }
    }
    return true
}

// clone_inner is implemented in the runtime package.
//go:linkname clone_inner maps.clone
extern function clone_inner(m: any) -> any

// clone returns a copy of m.  This is a shallow clone:
// the new keys and values are set using ordinary assignment.
export function clone<M: {K: V}, K: Comparable, V>(m: M) -> M {
    if m == nil {
        return nil
    }
    return assert_as<M>(clone_inner(m))
}

// copy copies all key/value pairs in src adding them to dst.
// When a key in src is already present in dst,
// the value in dst will be overwritten by the value associated
// with the key in src.
export function copy<M1: {K: V}, M2: {K: V}, K: Comparable, V>(mutable dst: M1, src: M2) {
    for (k, v) in src {
        dst[k] = v
    }
}

// delete_func deletes any key/value pairs from m for which del returns true.
export function delete_func<M: {K: V}, K: Comparable, V>(m: M, del: (K, V) -> boolean) {
    for (k, v) in m {
        if del(k, v) {
            m.remove(k)
        }
    }
}
