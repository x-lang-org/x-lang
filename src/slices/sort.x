// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:generate go run $GOROOT/src/sort/gen_sort_variants.go -generic

// Translated from go1.27.5 src/slices/sort.go
module slices

import cmp
import math.bits

// sort sorts a slice of any ordered type in ascending order.
// When sorting floating-point numbers, NaNs are ordered before other values.
export function sort<S: [E], E: cmp::Ordered>(x: S) {
    let n = x.length()
    pdqsort_ordered(x, 0, n, bits::len(n as uint))
}

// sort_func sorts the slice x in ascending order as determined by the cmp
// function. This sort is not guaranteed to be stable.
// cmp(a, b) should return a negative number when a < b, a positive number when
// a > b and zero when a == b or a and b are incomparable in the sense of
// a strict weak ordering.
// SortFunc requires that cmp is a strict weak ordering.
// See https://en.wikipedia.org/wiki/Weak_ordering#Strict_weak_orderings.
// The function should return 0 for incomparable items.
export function sort_func<S: [E], E>(x: S, cmp: (E, E) -> integer) {
    let n = x.length()
    pdqsort_cmp_func(x, 0, n, bits::len(n as uint), cmp)
}

// sort_stable_func sorts the slice x while keeping the original order of equal
// elements, using cmp to compare elements in the same way as `sort_func`.
export function sort_stable_func<S: [E], E>(x: S, cmp: (E, E) -> integer) {
    stable_cmp_func(x, x.length(), cmp)
}

// is_sorted reports whether x is sorted in ascending order.
export function is_sorted<S: [E], E: cmp::Ordered>(x: S) -> boolean {
    {
        let mutable i = x.length() - 1
        while i > 0 {
            if cmp::less(x[i], x[i - 1]) {
                return false
            }
            i -= 1
        }
    }
    return true
}

// is_sorted_func reports whether x is sorted in ascending order, with cmp as the
// comparison function as defined by `sort_func`.
export function is_sorted_func<S: [E], E>(x: S, cmp: (E, E) -> integer) -> boolean {
    {
        let mutable i = x.length() - 1
        while i > 0 {
            if cmp(x[i], x[i - 1]) < 0 {
                return false
            }
            i -= 1
        }
    }
    return true
}

// min returns the minimal value in x. It panics if x is empty.
// For floating-point numbers, Min propagates NaNs (any NaN value in x
// forces the output to be NaN).
export function min<S: [E], E: cmp::Ordered>(x: S) -> E {
    if x.length() < 1 {
        panic("slices.Min: empty list")
    }
    let mutable m = x[0]
    {
        let mutable i = 1
        while i < x.length() {
            m = __x_min__(m, x[i])
            i += 1
        }
    }
    return m
}

// min_func returns the minimal value in x, using cmp to compare elements.
// It panics if x is empty. If there is more than one minimal element
// according to the cmp function, MinFunc returns the first one.
export function min_func<S: [E], E>(x: S, cmp: (E, E) -> integer) -> E {
    if x.length() < 1 {
        panic("slices.MinFunc: empty list")
    }
    let mutable m = x[0]
    {
        let mutable i = 1
        while i < x.length() {
            if cmp(x[i], m) < 0 {
                m = x[i]
            }
            i += 1
        }
    }
    return m
}

// max returns the maximal value in x. It panics if x is empty.
// For floating-point E, Max propagates NaNs (any NaN value in x
// forces the output to be NaN).
export function max<S: [E], E: cmp::Ordered>(x: S) -> E {
    if x.length() < 1 {
        panic("slices.Max: empty list")
    }
    let mutable m = x[0]
    {
        let mutable i = 1
        while i < x.length() {
            m = __x_max__(m, x[i])
            i += 1
        }
    }
    return m
}

// max_func returns the maximal value in x, using cmp to compare elements.
// It panics if x is empty. If there is more than one maximal element
// according to the cmp function, MaxFunc returns the first one.
export function max_func<S: [E], E>(x: S, cmp: (E, E) -> integer) -> E {
    if x.length() < 1 {
        panic("slices.MaxFunc: empty list")
    }
    let mutable m = x[0]
    {
        let mutable i = 1
        while i < x.length() {
            if cmp(x[i], m) > 0 {
                m = x[i]
            }
            i += 1
        }
    }
    return m
}

// binary_search searches for target in a sorted slice and returns the earliest
// position where target is found, or the position where target would appear
// in the sort order; it also returns a bool saying whether the target is
// really found in the slice. The slice must be sorted in increasing order.
export function binary_search<S: [E], E: cmp::Ordered>(x: S, target: E) -> (integer, boolean) {
    let n = x.length()
    let mutable i = 0
    let mutable j = n
    while i < j {
        let h = (((i + j) as uint) >> 1) as integer
        if cmp::less(x[h], target) {
            i = h + 1
        } else {
            j = h
        }
    }
    return (i, i < n and (x[i] == target or (is_nan(x[i]) and is_nan(target))))
}

// binary_search_func works like `binary_search`, but uses a custom comparison
// function. The slice must be sorted in increasing order, where "increasing"
// is defined by cmp. cmp should return 0 if the slice element matches
// the target, a negative number if the slice element precedes the target,
// or a positive number if the slice element follows the target.
// cmp must implement the same ordering as the slice, such that if
// cmp(a, t) < 0 and cmp(b, t) >= 0, then a must precede b in the slice.
export function binary_search_func<S: [E], E, T>(x: S, target: T, cmp: (E, T) -> integer) -> (integer, boolean) {
    let n = x.length()
    let mutable i = 0
    let mutable j = n
    while i < j {
        let h = (((i + j) as uint) >> 1) as integer
        if cmp(x[h], target) < 0 {
            i = h + 1
        } else {
            j = h
        }
    }
    return (i, i < n and cmp(x[i], target) == 0)
}

type SortedHint = integer

const UNKNOWN_HINT: SortedHint = 0

const INCREASING_HINT: SortedHint = 1

const DECREASING_HINT: SortedHint = 2

// Xorshift paper: https://www.jstatsoft.org/article/view/v008i14/xorshift.pdf
type Xorshift = uint64

export function (mutable r: &Xorshift).next() -> uint64 {
    *r ^= *r << 13
    *r ^= *r >> 7
    *r ^= *r << 17
    return (*r) as uint64
}

function next_power_of_two(length: integer) -> uint {
    return 1 << bits::len(length as uint)
}

// is_nan reports whether x is a NaN without requiring the math package.
// This will always return false if T is not floating-point.
function is_nan<T: cmp::Ordered>(x: T) -> boolean {
    return x != x
}
