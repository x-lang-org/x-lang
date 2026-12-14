// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/moreiters/iters.go
module moreiters

import iter

// first returns the first value of seq and true.
// If seq is empty, it returns the zero value of T and false.
export function first<T>(seq: iter::Seq<T>) -> (T, boolean) {
    let z: T = T::zero()
    for t in seq {
        return (t, true)
    }
    return (z, false)
}

// contains reports whether x is an element of the sequence seq.
export function contains<T: Comparable>(seq: iter::Seq<T>, x: T) -> boolean {
    for cand in seq {
        if cand == x {
            return true
        }
    }
    return false
}

// every reports whether every pred(t) for t in seq returns true,
// stopping at the first false element.
export function every<T>(seq: iter::Seq<T>, pred: (T) -> boolean) -> boolean {
    for t in seq {
        if not pred(t) {
            return false
        }
    }
    return true
}

// any_val reports whether any pred(t) for t in seq returns true.
export function any_val<T>(seq: iter::Seq<T>, pred: (T) -> boolean) -> boolean {
    for t in seq {
        if pred(t) {
            return true
        }
    }
    return false
}

// len returns the number of elements in the sequence (by iterating).
export function len<T>(seq: iter::Seq<T>) -> integer {
    let mutable n: integer = 0
    for _ in seq {
        n += 1
    }
    return n
}

// empty reports whether the sequence contains no elements.
export function empty<T>(seq: iter::Seq<T>) -> boolean {
    for _ in seq {
        return false
    }
    return true
}
