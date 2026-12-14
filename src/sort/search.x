// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements binary search.

// Translated from go1.27.5 src/sort/search.go
module sort

// search uses binary search to find and return the smallest index i
// in [0, n) at which f(i) is true, assuming that on the range [0, n),
// f(i) == true implies f(i+1) == true. That is, Search requires that
// f is false for some (possibly empty) prefix of the input range [0, n)
// and then true for the (possibly empty) remainder; Search returns
// the first true index. If there is no such index, Search returns n.
// (Note that the "not found" return value is not -1 as in, for instance,
// strings.Index.)
// Search calls f(i) only for i in the range [0, n).
// A common use of Search is to find the index i for a value x in
// a sorted, indexable data structure such as an array or slice.
// In this case, the argument f, typically a closure, captures the value
// to be searched for, and how the data structure is indexed and
// ordered.
// For instance, given a slice data sorted in ascending order,
// the call Search(data.length(), func(i int) bool { return data[i] >= 23 })
// returns the smallest index i such that data[i] >= 23. If the caller
// wants to find whether 23 is in the slice, it must test data[i] == 23
// separately.
// Searching data sorted in descending order would use the <=
// operator instead of the >= operator.
// To complete the example above, the following code tries to find the value
// x in an integer slice data sorted in ascending order:
// x := 23
// i := sort.Search(data.length(), func(i int) bool { return data[i] >= x })
// if i < data.length() && data[i] == x {
// // x is present at data[i]
// } else {
// // x is not present in data,
// // but i is the index where it would be inserted.
// }
// As a more whimsical example, this program guesses your number:
// func GuessingGame() {
// var s string
// fmt.Printf("Pick an integer from 0 to 100.\n")
// answer := sort.Search(100, func(i int) bool {
// fmt.Printf("Is your number <= %d? ", i)
// fmt.Scanf("%s", &s)
// return s != "" && s[0] == 'y'
// })
// fmt.Printf("Your number is %d.\n", answer)
// }
export function search(n: integer, f: (integer) -> boolean) -> integer {
    let mutable i = 0
    let mutable j = n
    while i < j {
        let h = (((i + j) as uint) >> 1) as integer
        if not f(h) {
            i = h + 1
        } else {
            j = h
        }
    }
    return i
}

// find uses binary search to find and return the smallest index i in [0, n)
// at which cmp(i) <= 0. If there is no such index i, Find returns i = n.
// The found result is true if i < n and cmp(i) == 0.
// Find calls cmp(i) only for i in the range [0, n).
// To permit binary search, Find requires that cmp(i) > 0 for a leading
// prefix of the range, cmp(i) == 0 in the middle, and cmp(i) < 0 for
// the final suffix of the range. (Each subrange could be empty.)
// The usual way to establish this condition is to interpret cmp(i)
// as a comparison of a desired target value t against entry i in an
// underlying indexed data structure x, returning <0, 0, and >0
// when t < x[i], t == x[i], and t > x[i], respectively.
// For example, to look for a particular string in a sorted, random-access
// list of strings:
// i, found := sort.Find(x.Len(), func(i int) int {
// return strings.Compare(target, x.At(i))
// })
// if found {
// fmt.Printf("found %s at entry %d\n", target, i)
// } else {
// fmt.Printf("%s not found, would insert at %d", target, i)
// }
export function find(n: integer, cmp: (integer) -> integer) -> (integer, boolean) {
    let mutable i: integer = 0
    let mutable j: integer = 0
    (i, j) = (0, n)
    while i < j {
        let h = (((i + j) as uint) >> 1) as integer
        if cmp(h) > 0 {
            i = h + 1
        } else {
            j = h
        }
    }
    return (i, i < n and cmp(i) == 0)
}

// search_ints searches for x in a sorted slice of ints and returns the index
// as specified by `search`. The return value is the index to insert x if x is
// not present (it could be a.length()).
// The slice must be sorted in ascending order.
export function search_ints(a: [integer], x: integer) -> integer {
    return search(a.length(), function(i: integer) -> boolean {
        return a[i] >= x
    })
}

// search_float64s searches for x in a sorted slice of float64s and returns the index
// as specified by `search`. The return value is the index to insert x if x is not
// present (it could be a.length()).
// The slice must be sorted in ascending order.
export function search_float64s(a: [float], x: float) -> integer {
    return search(a.length(), function(i: integer) -> boolean {
        return a[i] >= x
    })
}

// search_strings searches for x in a sorted slice of strings and returns the index
// as specified by Search. The return value is the index to insert x if x is not
// present (it could be a.length()).
// The slice must be sorted in ascending order.
export function search_strings(a: [string], x: string) -> integer {
    return search(a.length(), function(i: integer) -> boolean {
        return a[i] >= x
    })
}

// IntSlice.search returns the result of applying `search_ints` to the receiver and x.
export function (p: IntSlice).search(x: integer) -> integer {
    return search_ints(p, x)
}

// Float64Slice.search returns the result of applying `search_float64s` to the receiver and x.
export function (p: Float64Slice).search(x: float) -> integer {
    return search_float64s(p, x)
}

// StringSlice.search returns the result of applying `search_strings` to the receiver and x.
export function (p: StringSlice).search(x: string) -> integer {
    return search_strings(p, x)
}
