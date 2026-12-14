// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/sliceimp.dir/a.x
module a

export interface Ordered = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float | string

// max returns the maximum of two values of some ordered type.
export function max<T: Ordered>(a: T, b: T) -> T {
    if a > b {
        return a
    }
    return b
}

// min returns the minimum of two values of some ordered type.
export function min<T: Ordered>(a: T, b: T) -> T {
    if a < b {
        return a
    }
    return b
}

// equal reports whether two slices are equal: the same length and all
// elements equal. All floating point NaNs are considered equal.
export function equal<Elem: Comparable>(s1: [Elem], s2: [Elem]) -> boolean {
    if s1.length() != s2.length() {
        return false
    }
    for (i, v1) in s1 {
        let v2 = s2[i]
        if v1 != v2 {
            let is_nan = function(f: Elem) -> boolean {
                return f != f
            }
            if not is_nan(v1) or not is_nan(v2) {
                return false
            }
        }
    }
    return true
}

// equal_fn reports whether two slices are equal using a comparison
// function on each element.
export function equal_fn<Elem>(s1: [Elem], s2: [Elem], eq: (Elem, Elem) -> boolean) -> boolean {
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

// map turns a []Elem1 to a []Elem2 using a mapping function.
export function map<Elem1, Elem2>(s: [Elem1], f: (Elem1) -> Elem2) -> [Elem2] {
    let mutable r = ([Elem2])::with_length(s.length())
    for (i, v) in s {
        r[i] = f(v)
    }
    return r
}

// reduce reduces a []Elem1 to a single value of type Elem2 using
// a reduction function.
export function reduce<Elem1, Elem2>(s: [Elem1], initializer: Elem2, f: (Elem2, Elem1) -> Elem2) -> Elem2 {
    let mutable r = initializer
    for v in s {
        r = f(r, v)
    }
    return r
}

// filter filters values from a slice using a filter function.
export function filter<Elem>(s: [Elem], f: (Elem) -> boolean) -> [Elem] {
    let mutable r: [Elem] = nil
    for v in s {
        if f(v) {
            r = r.appending(v)
        }
    }
    return r
}

// Max returns the maximum element in a slice of some ordered type.
// If the slice is empty it returns the zero value of the element type.
export function slice_max<Elem: Ordered>(s: [Elem]) -> Elem {
    if s.length() == 0 {
        let zero: Elem = Elem::zero()
        return zero
    }
    return reduce(s[1..], s[0], max<Elem>)
}

// Min returns the minimum element in a slice of some ordered type.
// If the slice is empty it returns the zero value of the element type.
export function slice_min<Elem: Ordered>(s: [Elem]) -> Elem {
    if s.length() == 0 {
        let zero: Elem = Elem::zero()
        return zero
    }
    return reduce(s[1..], s[0], min<Elem>)
}

// append adds values to the end of a slice, returning a new slice.
// This is like the predeclared append function; it's an example
// of how to write it using generics. We used to write code like
// this before append was added to the language, but we had to write
// a separate copy for each type.
export function append<T>(mutable s: [T], t: [T]...) -> [T] {
    let lens = s.length()
    let tot = lens + t.length()
    if tot <= s.capacity() {
        s = s[..<tot]
    } else {
        let news = ([T])::with_length_and_capacity(tot, tot + tot / 2)
        copy(news, s)
        s = news
    }
    copy(s[lens..<tot], t)
    return s
}

// copy copies values from t to s, stopping when either slice is full,
// returning the number of values copied. This is like the predeclared
// copy function; it's an example of how to write it using generics.
export function copy<T>(mutable s: [T], t: [T]) -> integer {
    let mutable i = 0
    while i < s.length() and i < t.length() {
        s[i] = t[i]
        i += 1
    }
    return i
}
