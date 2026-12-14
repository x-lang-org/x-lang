// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package slices defines various functions useful with slices of any type.

// Translated from go1.27.5 src/slices/slices.go
module slices

import cmp
import math.bits
import unsafe

// equal reports whether two slices are equal: the same length and all
// elements equal. If the lengths are different, Equal returns false.
// Otherwise, the elements are compared in increasing index order, and the
// comparison stops at the first unequal pair.
// Empty and nil slices are considered equal.
// Floating point NaNs are not considered equal.
export function equal<S: [E], E: Comparable>(s1: S, s2: S) -> boolean {
    if s1.length() != s2.length() {
        return false
    }
    for i in 0..<s1.length() {
        if s1[i] != s2[i] {
            return false
        }
    }
    return true
}

// equal_func reports whether two slices are equal using an equality
// function on each pair of elements. If the lengths are different,
// EqualFunc returns false. Otherwise, the elements are compared in
// increasing index order, and the comparison stops at the first index
// for which eq returns false.
export function equal_func<S1: [E1], S2: [E2], E1, E2>(s1: S1, s2: S2, eq: (E1, E2) -> boolean) -> boolean {
    if s1.length() != s2.length() {
        return false
    }
    for (i, v1) in s1 {
        let v2 = s2[i]
        if not eq(v1, v2) {
            return false
        }
    }
    return true
}

// compare compares the elements of s1 and s2, using `cmp::compare` on each pair
// of elements. The elements are compared sequentially, starting at index 0,
// until one element is not equal to the other.
// The result of comparing the first non-matching elements is returned.
// If both slices are equal until one of them ends, the shorter slice is
// considered less than the longer one.
// The result is 0 if s1 == s2, -1 if s1 < s2, and +1 if s1 > s2.
export function compare<S: [E], E: cmp::Ordered>(s1: S, s2: S) -> integer {
    for (i, v1) in s1 {
        if i >= s2.length() {
            return +1
        }
        let v2 = s2[i]
        {
            let c = cmp::compare(v1, v2)
            if c != 0 {
                return c
            }
        }
    }
    if s1.length() < s2.length() {
        return -1
    }
    return 0
}

// compare_func is like `compare` but uses a custom comparison function on each
// pair of elements.
// The result is the first non-zero result of cmp; if cmp always
// returns 0 the result is 0 if s1.length() == s2.length(), -1 if s1.length() < s2.length(),
// and +1 if s1.length() > s2.length().
export function compare_func<S1: [E1], S2: [E2], E1, E2>(s1: S1, s2: S2, cmp: (E1, E2) -> integer) -> integer {
    for (i, v1) in s1 {
        if i >= s2.length() {
            return +1
        }
        let v2 = s2[i]
        {
            let c = cmp(v1, v2)
            if c != 0 {
                return c
            }
        }
    }
    if s1.length() < s2.length() {
        return -1
    }
    return 0
}

// index returns the index of the first occurrence of v in s,
// or -1 if not present.
export function index<S: [E], E: Comparable>(s: S, v: E) -> integer {
    for i in 0..<s.length() {
        if v == s[i] {
            return i
        }
    }
    return -1
}

// index_func returns the first index i satisfying f(s[i]),
// or -1 if none do.
export function index_func<S: [E], E>(s: S, f: (E) -> boolean) -> integer {
    for i in 0..<s.length() {
        if f(s[i]) {
            return i
        }
    }
    return -1
}

// contains reports whether v is present in s.
export function contains<S: [E], E: Comparable>(s: S, v: E) -> boolean {
    return index(s, v) >= 0
}

// contains_func reports whether at least one
// element e of s satisfies f(e).
// It stops as soon as a call to f returns true.
export function contains_func<S: [E], E>(s: S, f: (E) -> boolean) -> boolean {
    return index_func(s, f) >= 0
}

// insert modifies s in place by inserting the values v... at index i,
// and returns the modified slice.
// The elements at s[i:] are shifted up to make room.
// In the returned slice r, r[i] == v[0],
// and, if i < s.length(), r[i+v.length()] == value originally at s[i].
// Insert panics if i > s.length().
// This function is O(s.length() + v.length()).
// If the result is empty, it has the same nilness as s.
export function insert<S: [E], E>(mutable s: S, i: integer, v: [E]...) -> S {
    _ = s[i..]
    let m = v.length()
    if m == 0 {
        return s
    }
    let n = s.length()
    if i == n {
        return s.extend(v)
    }
    if n + m > s.capacity() {
        let s2 = s[..<i].extend(S::with_length(n + m - i))
        s2[i..].copy_from(v)
        s2[i + m..].copy_from(s[i..])
        return s2
    }
    s = s[..<n + m]
    if not overlaps(v, s[i + m..]) {
        s[i + m..].copy_from(s[i..])
        s[i..].copy_from(v)
        return s
    }
    s[n..].copy_from(v)
    rotate_right(s[i..], m)
    return s
}

// delete modifies s in place by removing the elements s[i:j],
// and returns the modified slice.
// Delete panics if j > s.length() or s[i:j] is not a valid slice of s.
// Delete is O(s.length()-i), so if many items must be deleted, it is better to
// make a single call deleting them all together than to delete one at a time.
// Delete zeroes the elements s[s.length()-(j-i):s.length()].
// If the result is empty, it has the same nilness as s.
export function delete<S: [E], E>(mutable s: S, i: integer, j: integer) -> S {
    _ = s[i..<j].with_max_capacity(s.length())
    if i == j {
        return s
    }
    let oldlen = s.length()
    s = s[..<i].extend(s[j..])
    s[s.length()..<oldlen].clear()
    return s
}

// delete_func modifies s in place by removing any elements for which del returns true,
// and returns the modified slice.
// DeleteFunc zeroes the elements between the new length and the original length.
// If the result is empty, it has the same nilness as s.
export function delete_func<S: [E], E>(mutable s: S, del: (E) -> boolean) -> S {
    let mutable i = index_func(s, del)
    if i == -1 {
        return s
    }
    {
        let mutable j = i + 1
        while j < s.length() {
            {
                let v = s[j]
                if not del(v) {
                    s[i] = v
                    i += 1
                }
            }
            j += 1
        }
    }
    s[i..].clear()
    return s[..<i]
}

// replace modifies s in place by replacing the elements s[i:j] with the given v,
// and returns the modified slice.
// Replace panics if j > s.length() or s[i:j] is not a valid slice of s.
// When v.length() < (j-i), Replace zeroes the elements between the new length and the original length.
// If the result is empty, it has the same nilness as s.
export function replace<S: [E], E>(s: S, i: integer, j: integer, v: [E]...) -> S {
    _ = s[i..<j]
    if i == j {
        return insert(s, i, v...)
    }
    if j == s.length() {
        let s2 = s[..<i].extend(v)
        if s2.length() < s.length() {
            s[s2.length()..].clear()
        }
        return s2
    }
    let tot = s[..<i].length() + v.length() + s[j..].length()
    if tot > s.capacity() {
        let s2 = s[..<i].extend(S::with_length(tot - i))
        s2[i..].copy_from(v)
        s2[i + v.length()..].copy_from(s[j..])
        return s2
    }
    let r = s[..<tot]
    if i + v.length() <= j {
        r[i..].copy_from(v)
        r[i + v.length()..].copy_from(s[j..])
        s[tot..].clear()
        return r
    }
    if not overlaps(r[i + v.length()..], v) {
        r[i + v.length()..].copy_from(s[j..])
        r[i..].copy_from(v)
        return r
    }
    let y = v.length() - (j - i)
    if not overlaps(r[i..<j], v) {
        r[i..<j].copy_from(v[y..])
        r[s.length()..].copy_from(v[..<y])
        rotate_right(r[i..], y)
        return r
    }
    if not overlaps(r[s.length()..], v) {
        r[s.length()..].copy_from(v[..<y])
        r[i..<j].copy_from(v[y..])
        rotate_right(r[i..], y)
        return r
    }
    let k = start_idx(v, s[j..])
    r[i..].copy_from(v)
    r[i + v.length()..].copy_from(r[i + k..])
    return r
}

// clone returns a copy of the slice.
// The elements are copied using assignment, so this is a shallow clone.
// The result may have additional unused capacity.
// The result preserves the nilness of s.
export function clone<S: [E], E>(s: S) -> S {
    if s == nil {
        return nil
    }
    return S {}.extend(s)
}

// compact replaces consecutive runs of equal elements with a single copy.
// This is like the uniq command found on Unix.
// Compact modifies the contents of the slice s and returns the modified slice,
// which may have a smaller length.
// Compact zeroes the elements between the new length and the original length.
// The result preserves the nilness of s.
export function compact<S: [E], E: Comparable>(mutable s: S) -> S {
    if s.length() < 2 {
        return s
    }
    {
        let mutable k = 1
        while k < s.length() {
            if s[k] == s[k - 1] {
                let s2 = s[k..]
                {
                    let mutable k2 = 1
                    while k2 < s2.length() {
                        if s2[k2] != s2[k2 - 1] {
                            s[k] = s2[k2]
                            k += 1
                        }
                        k2 += 1
                    }
                }
                s[k..].clear()
                return s[..<k]
            }
            k += 1
        }
    }
    return s
}

// compact_func is like `compact` but uses an equality function to compare elements.
// For runs of elements that compare equal, CompactFunc keeps the first one.
// CompactFunc zeroes the elements between the new length and the original length.
// The result preserves the nilness of s.
export function compact_func<S: [E], E>(mutable s: S, eq: (E, E) -> boolean) -> S {
    if s.length() < 2 {
        return s
    }
    {
        let mutable k = 1
        while k < s.length() {
            if eq(s[k], s[k - 1]) {
                let s2 = s[k..]
                {
                    let mutable k2 = 1
                    while k2 < s2.length() {
                        if not eq(s2[k2], s2[k2 - 1]) {
                            s[k] = s2[k2]
                            k += 1
                        }
                        k2 += 1
                    }
                }
                s[k..].clear()
                return s[..<k]
            }
            k += 1
        }
    }
    return s
}

// grow increases the slice's capacity, if necessary, to guarantee space for
// another n elements. After Grow(n), at least n elements can be appended
// to the slice without another allocation. If n is negative or too large to
// allocate the memory, Grow panics.
// The result preserves the nilness of s.
export function grow<S: [E], E>(mutable s: S, mutable n: integer) -> S {
    if n < 0 {
        panic("cannot be negative")
    }
    {
        n -= s.capacity() - s.length()
        if n > 0 {
            s = s[..<s.capacity()].extend(([E])::with_length(n))[..<s.length()]
        }
    }
    return s
}

// clip removes unused capacity from the slice, returning s[:s.length():s.length()].
// The result preserves the nilness of s.
export function clip<S: [E], E>(s: S) -> S {
    return s[..<s.length()].clip()
}

// rotate_left rotates s left by r spaces.
// s_final[i] = s_orig[i+r], wrapping around.
function rotate_left<E>(s: [E], r: integer) {
    reverse(s[..<r])
    reverse(s[r..])
    reverse(s)
}

function rotate_right<E>(s: [E], r: integer) {
    rotate_left(s, s.length() - r)
}

// overlaps reports whether the memory ranges a[:a.length()] and b[:b.length()] overlap.
function overlaps<E>(mutable a: [E], mutable b: [E]) -> boolean {
    if a.length() == 0 or b.length() == 0 {
        return false
    }
    let elem_size = unsafe::sizeof(a[0])
    if elem_size == 0 {
        return false
    }
    return (&a[0]) as unsafe::Pointer as uintptr <= ((&b[b.length() - 1]) as unsafe::Pointer as uintptr) + elem_size - 1 and (&b[0]) as unsafe::Pointer as uintptr <= ((&a[a.length() - 1]) as unsafe::Pointer as uintptr) + elem_size - 1
}

// start_idx returns the index in haystack where the needle starts.
// prerequisite: the needle must be aliased entirely inside the haystack.
function start_idx<E>(mutable haystack: [E], mutable needle: [E]) -> integer {
    let p = &needle[0]
    for i in 0..<haystack.length() {
        if p == &haystack[i] {
            return i
        }
    }
    panic("needle not found")
}

// reverse reverses the elements of the slice in place.
export function reverse<S: [E], E>(mutable s: S) {
    {
        let mutable i = 0
        let mutable j = s.length() - 1
        while i < j {
            (s[i], s[j]) = (s[j], s[i])
            (i, j) = (i + 1, j - 1)
        }
    }
}

// concat returns a new slice concatenating the passed in slices.
// If the concatenation is empty, the result is nil.
export function concat<S: [E], E>(slices: [S]...) -> S {
    let mutable size = 0
    for s in slices {
        size += s.length()
        if size < 0 {
            panic("len out of range")
        }
    }
    let mutable newslice = grow<S>(nil, size)
    for s in slices {
        newslice = newslice.extend(s)
    }
    return newslice
}

// repeat returns a new slice that repeats the provided slice the given number of times.
// The result has length and capacity (x.length() * count).
// The result is never nil.
// Repeat panics if count is negative or if the result of (x.length() * count)
// overflows.
export function repeat<S: [E], E>(x: S, count: integer) -> S {
    if count < 0 {
        panic("cannot be negative")
    }
    const MAX_INT = ~(0 as uint) >> 1
    let (hi, lo) = bits::mul(x.length() as uint, count as uint)
    if hi > 0 or lo > MAX_INT {
        panic("the result of (len(x) * count) overflows")
    }
    let newslice = S::with_length(lo as integer)
    let mutable n = newslice.copy_from(x)
    while n < newslice.length() {
        n += newslice[n..].copy_from(newslice[..<n])
    }
    return newslice
}
