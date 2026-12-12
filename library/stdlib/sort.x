module std.sort

import std.math

// Package sort provides primitives for sorting slices.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/sort/sort.go, src/sort/search.go, src/sort/slice.go
// API map:
//   Ints                  -> sort.ints
//   Float64s              -> sort.float64s
//   Strings               -> sort.strings
//   IntsAreSorted         -> sort.ints_are_sorted
//   Float64sAreSorted     -> sort.float64s_are_sorted
//   StringsAreSorted      -> sort.strings_are_sorted
//   Search                -> sort.search
//   SearchInts            -> sort.search_ints
//   SearchFloat64s        -> sort.search_float64s
//   SearchStrings         -> sort.search_strings
//   Find                  -> sort.find   (returns sort_FindResult)
//   Interface Sort Stable Reverse IsSorted
//   Slice SliceStable SliceIsSorted
//   IntSlice Float64Slice StringSlice
//                         -> deferred: they need traits, generics or `any`,
//                            none of which xllvm has (DEFERRED.md).
//
// Deviations:
//   - Go's Float64Slice.Less places NaN before every other value; float64s
//     here uses the same predicate: x < y || (isNaN(x) && !isNaN(y)).
//   - Go 1.22 defines Ints/Float64s/Strings as slices.Sort (pdqsort).  This
//     file implements the same contract with an in-place heapsort.  Both are
//     unstable, and the contract fixes only the resulting order, never which
//     of two equal elements comes first, so the observable output matches;
//     the running time and the number of swaps differ.
//   - Go returns (int, bool) from Find; X has no tuples, so Find returns the
//     result class sort_FindResult.
//   - xllvm compiles `a < b` on strings to x_str_eq (all four ordering
//     operators collapse to "not equal"), so this package orders strings with
//     an explicit byte comparator, sort.string_less, instead of the operator.

// ---- Ints -----------------------------------------------------------------

/// Sifts a[first+root] down through the heap held in a[first:first+hi].
function sort_ints_sift(a: [integer], root_in: integer, hi: integer, first: integer) -> unit {
    let root = root_in
    loop {
        let child = 2 * root + 1
        if child >= hi {
            return
        }
        if child + 1 < hi && a[first + child] < a[first + child + 1] {
            child = child + 1
        }
        if !(a[first + root] < a[first + child]) {
            return
        }
        let tmp = a[first + root]
        a[first + root] = a[first + child]
        a[first + child] = tmp
        root = child
    }
}

/// Heap-sorts a[start:end] in increasing order (unstable, in place).
function sort_ints_range(a: [integer], start: integer, end: integer) -> unit {
    let hi = end - start
    let i = (hi - 1) / 2
    while i >= 0 {
        sort_ints_sift(a, i, hi, start)
        i = i - 1
    }
    i = hi - 1
    while i > 0 {
        let tmp = a[start]
        a[start] = a[start + i]
        a[start + i] = tmp
        sort_ints_sift(a, 0, i, start)
        i = i - 1
    }
}

/// Sorts a slice of integers in increasing order.
export function sort_ints(x: [integer]) -> unit {
    sort_ints_range(x, 0, x.length())
}

/// Reports whether the integer slice is sorted in increasing order.
export function sort_ints_are_sorted(x: [integer]) -> boolean {
    let i = x.length() - 1
    while i > 0 {
        if x[i] < x[i - 1] {
            return false
        }
        i = i - 1
    }
    return true
}

// ---- Float64s -------------------------------------------------------------

function sort_float64s_less(x_i: float, x_j: float) -> boolean {
    return x_i < x_j || (math.is_nan(x_i) && !math.is_nan(x_j))
}

/// Sifts a[first+root] down through the heap held in a[first:first+hi].
function sort_float64s_sift(a: [float], root_in: integer, hi: integer, first: integer) -> unit {
    let root = root_in
    loop {
        let child = 2 * root + 1
        if child >= hi {
            return
        }
        if child + 1 < hi && sort_float64s_less(a[first + child], a[first + child + 1]) {
            child = child + 1
        }
        if !sort_float64s_less(a[first + root], a[first + child]) {
            return
        }
        let tmp = a[first + root]
        a[first + root] = a[first + child]
        a[first + child] = tmp
        root = child
    }
}

/// Heap-sorts a[start:end]; NaN values sort before every other value.
function sort_float64s_range(a: [float], start: integer, end: integer) -> unit {
    let hi = end - start
    let i = (hi - 1) / 2
    while i >= 0 {
        sort_float64s_sift(a, i, hi, start)
        i = i - 1
    }
    i = hi - 1
    while i > 0 {
        let tmp = a[start]
        a[start] = a[start + i]
        a[start + i] = tmp
        sort_float64s_sift(a, 0, i, start)
        i = i - 1
    }
}

/// Sorts a slice of floats in increasing order, with NaN values first.
export function sort_float64s(x: [float]) -> unit {
    sort_float64s_range(x, 0, x.length())
}

/// Reports whether the float slice is sorted, with NaN values first.
export function sort_float64s_are_sorted(x: [float]) -> boolean {
    let i = x.length() - 1
    while i > 0 {
        if sort_float64s_less(x[i], x[i - 1]) {
            return false
        }
        i = i - 1
    }
    return true
}

// ---- Strings --------------------------------------------------------------

// SortStringLess reports whether a < b in byte order, the ordering Go uses
// for strings.  xllvm lowers `a < b` on strings to x_str_eq, so every pair of
// unequal strings would compare "less"; this comparator implements the
// intended semantics without relying on that operator.
export function sort_string_less(a: string, b: string) -> boolean {
    let n = string_length(a)
    let m = string_length(b)
    let limit = n
    if m < n {
        limit = m
    }
    let i = 0
    while i < limit {
        let ca = (a[i] as integer) & 0xFF
        let cb = (b[i] as integer) & 0xFF
        if ca < cb {
            return true
        }
        if ca > cb {
            return false
        }
        i = i + 1
    }
    return n < m
}

/// Sifts a[first+root] down through the heap held in a[first:first+hi].
function sort_strings_sift(a: [string], root_in: integer, hi: integer, first: integer) -> unit {
    let root = root_in
    loop {
        let child = 2 * root + 1
        if child >= hi {
            return
        }
        if child + 1 < hi && sort_string_less(a[first + child], a[first + child + 1]) {
            child = child + 1
        }
        if !sort_string_less(a[first + root], a[first + child]) {
            return
        }
        let tmp = a[first + root]
        a[first + root] = a[first + child]
        a[first + child] = tmp
        root = child
    }
}

/// Heap-sorts a[start:end] in increasing order.
function sort_strings_range(a: [string], start: integer, end: integer) -> unit {
    let hi = end - start
    let i = (hi - 1) / 2
    while i >= 0 {
        sort_strings_sift(a, i, hi, start)
        i = i - 1
    }
    i = hi - 1
    while i > 0 {
        let tmp = a[start]
        a[start] = a[start + i]
        a[start + i] = tmp
        sort_strings_sift(a, 0, i, start)
        i = i - 1
    }
}

/// Sorts a slice of strings in increasing order.
export function sort_strings(x: [string]) -> unit {
    sort_strings_range(x, 0, x.length())
}

/// Reports whether the string slice is sorted in increasing order.
export function sort_strings_are_sorted(x: [string]) -> boolean {
    let i = x.length() - 1
    while i > 0 {
        if sort_string_less(x[i], x[i - 1]) {
            return false
        }
        i = i - 1
    }
    return true
}

// ---- Search ---------------------------------------------------------------

/// Search uses binary search to find and return the smallest index i in
/// [0, n) at which f(i) is true, assuming f is false on a (possibly empty)
/// prefix of [0, n) and true on the rest.  If no such index exists, Search
/// returns n.  f is called only with arguments in [0, n).
export function sort_search(n: integer, f: (integer) -> boolean) -> integer {
    // Invariant: f(i-1) == false, f(j) == true.
    let i = 0
    let j = n
    while i < j {
        let h = (i + j) / 2
        if !f(h) {
            i = h + 1
        } else {
            j = h
        }
    }
    return i
}

/// SearchInts searches for x in a sorted slice of integers and returns the
/// index as specified by Search.  The return value is the index to insert x
/// if x is not present (it could be len(a)).
export function sort_search_ints(a: [integer], x: integer) -> integer {
    let i = 0
    let j = a.length()
    while i < j {
        let h = (i + j) / 2
        if !(a[h] >= x) {
            i = h + 1
        } else {
            j = h
        }
    }
    return i
}

/// SearchFloat64s searches for x in a sorted slice of floats.
export function sort_search_float64s(a: [float], x: float) -> integer {
    let i = 0
    let j = a.length()
    while i < j {
        let h = (i + j) / 2
        if !(a[h] >= x) {
            i = h + 1
        } else {
            j = h
        }
    }
    return i
}

/// SearchStrings searches for x in a sorted slice of strings.
export function sort_search_strings(a: [string], x: string) -> integer {
    let i = 0
    let j = a.length()
    while i < j {
        let h = (i + j) / 2
        if sort_string_less(a[h], x) {
            i = h + 1
        } else {
            j = h
        }
    }
    return i
}

/// The (int, bool) result Go's Find returns, split into a class.
export class sort_FindResult {
    /// Index of the first entry whose cmp result is <= 0 (or n).
    public let mutable index: integer
    /// True when that entry's cmp result is exactly 0.
    public let mutable found: boolean
    public new(index: integer, found: boolean) {
        this.index = index
        this.found = found
    }
}

/// Find uses binary search to find and return the smallest index i in
/// [0, n) at which cmp(i) <= 0.  If there is no such index, Find returns
/// i == n and found == false.  cmp must be > 0 for a leading prefix, == 0
/// in the middle, and < 0 for the final suffix.
export function sort_find(n: integer, cmp: (integer) -> integer) -> sort_FindResult {
    let i = 0
    let j = n
    let found = false
    while i < j {
        let h = (i + j) / 2
        let c = cmp(h)
        if c > 0 {
            i = h + 1
        } else {
            j = h
            found = c == 0
        }
    }
    let result = sort_FindResult(i, found)
    return result
}
