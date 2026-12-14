// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:generate go run gen_sort_variants.go
// Package sort provides primitives for sorting slices and user-defined collections.

// Translated from go1.27.5 src/sort/sort.go
module sort

import math.bits
import slices

// An implementation of Interface can be sorted by the routines in this package.
// The methods refer to elements of the underlying collection by integer index.
export interface Interface {
    function len() -> integer
    function less(i: integer, j: integer) -> boolean
    function swap(i: integer, j: integer)
}

// sort sorts data in ascending order as determined by the Less method.
// It makes one call to data.Len to determine n and O(n*log(n)) calls to
// data.Less and data.Swap. The sort is not guaranteed to be stable.
// Note: in many situations, the newer `slices::sort_func` function is more
// ergonomic and runs faster.
export function sort(data: Interface) {
    let n = data.len()
    if n <= 1 {
        return
    }
    let limit = bits::len(n as uint)
    pdqsort(data, 0, n, limit)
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
    let shift = bits::len(length as uint) as uint
    return (1 << shift) as uint
}

// LessSwap is a pair of Less and Swap function for use with the
// auto-generated func-optimized variant of sort.go in
// zfuncversion.go.
struct LessSwap {
    export less: (integer, integer) -> boolean,
    export swap: (integer, integer) -> unit,
}

struct Reverse {
    export interface: Interface,
}

export function (self_recv: Reverse).len() -> integer {
    return self_recv.interface.len()
}

export function (self_recv: Reverse).swap(i: integer, j: integer) {
    self_recv.interface.swap(i, j)
}

// Reverse.less returns the opposite of the embedded implementation's Less method.
export function (r: Reverse).less(i: integer, j: integer) -> boolean {
    return r.interface.less(j, i)
}

// reverse returns the reverse order for data.
export function reverse(data: Interface) -> Interface {
    return &Reverse { interface: data }
}

// is_sorted reports whether data is sorted.
// Note: in many situations, the newer `slices::is_sorted_func` function is more
// ergonomic and runs faster.
export function is_sorted(data: Interface) -> boolean {
    let n = data.len()
    {
        let mutable i = n - 1
        while i > 0 {
            if data.less(i, i - 1) {
                return false
            }
            i -= 1
        }
    }
    return true
}

// IntSlice attaches the methods of Interface to []int, sorting in increasing order.
export type IntSlice = [integer]

export function (x: IntSlice).len() -> integer {
    return x.length()
}

export function (x: IntSlice).less(i: integer, j: integer) -> boolean {
    return x[i] < x[j]
}

export function (mutable x: IntSlice).swap(i: integer, j: integer) {
    (x[i], x[j]) = (x[j], x[i])
}

// IntSlice.sort is a convenience method: x.Sort() calls Sort(x).
export function (x: IntSlice).sort() {
    sort(x)
}

// Float64Slice implements Interface for a []float64, sorting in increasing order,
// with not-a-number (NaN) values ordered before other values.
export type Float64Slice = [float]

export function (x: Float64Slice).len() -> integer {
    return x.length()
}

// Float64Slice.less reports whether x[i] should be ordered before x[j], as required by the sort Interface.
// Note that floating-point comparison by itself is not a transitive relation: it does not
// report a consistent ordering for not-a-number (NaN) values.
// This implementation of Less places NaN values before any others, by using:
// x[i] < x[j] || (math.IsNaN(x[i]) && !math.IsNaN(x[j]))
export function (x: Float64Slice).less(i: integer, j: integer) -> boolean {
    return x[i] < x[j] or (is_nan(x[i]) and not is_nan(x[j]))
}

export function (mutable x: Float64Slice).swap(i: integer, j: integer) {
    (x[i], x[j]) = (x[j], x[i])
}

// is_nan is a copy of math.IsNaN to avoid a dependency on the math package.
function is_nan(f: float) -> boolean {
    return f != f
}

// Float64Slice.sort is a convenience method: x.Sort() calls Sort(x).
export function (x: Float64Slice).sort() {
    sort(x)
}

// StringSlice attaches the methods of Interface to []string, sorting in increasing order.
export type StringSlice = [string]

export function (x: StringSlice).len() -> integer {
    return x.length()
}

export function (x: StringSlice).less(i: integer, j: integer) -> boolean {
    return x[i] < x[j]
}

export function (mutable x: StringSlice).swap(i: integer, j: integer) {
    (x[i], x[j]) = (x[j], x[i])
}

// StringSlice.sort is a convenience method: x.Sort() calls Sort(x).
export function (x: StringSlice).sort() {
    sort(x)
}

// ints sorts a slice of ints in increasing order.
// Note: as of Go 1.22, this function simply calls `slices::sort`.
export function ints(x: [integer]) {
    slices::sort(x)
}

// float64s sorts a slice of float64s in increasing order.
// Not-a-number (NaN) values are ordered before other values.
// Note: as of Go 1.22, this function simply calls `slices::sort`.
export function float64s(x: [float]) {
    slices::sort(x)
}

// strings sorts a slice of strings in increasing order.
// Note: as of Go 1.22, this function simply calls `slices::sort`.
export function strings(x: [string]) {
    slices::sort(x)
}

// ints_are_sorted reports whether the slice x is sorted in increasing order.
// Note: as of Go 1.22, this function simply calls `slices::is_sorted`.
export function ints_are_sorted(x: [integer]) -> boolean {
    return slices::is_sorted(x)
}

// float64s_are_sorted reports whether the slice x is sorted in increasing order,
// with not-a-number (NaN) values before any other values.
// Note: as of Go 1.22, this function simply calls `slices::is_sorted`.
export function float64s_are_sorted(x: [float]) -> boolean {
    return slices::is_sorted(x)
}

// strings_are_sorted reports whether the slice x is sorted in increasing order.
// Note: as of Go 1.22, this function simply calls `slices::is_sorted`.
export function strings_are_sorted(x: [string]) -> boolean {
    return slices::is_sorted(x)
}

// stable sorts data in ascending order as determined by the Less method,
// while keeping the original order of equal elements.
// It makes one call to data.Len to determine n, O(n*log(n)) calls to
// data.Less and O(n*log(n)*log(n)) calls to data.Swap.
// Note: in many situations, the newer slices.SortStableFunc function is more
// ergonomic and runs faster.
export function stable(data: Interface) {
    stable_inner(data, data.len())
}
