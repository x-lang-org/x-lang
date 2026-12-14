// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sort/example_multi_test.go
module sort_test

import fmt
import sort

// A Change is a record of source code changes, recording user, language, and delta size.
export struct Change {
    user: string,
    language: string,
    lines: integer,
}

type LessFunc = (&Change, &Change) -> boolean

// MultiSorter implements the Sort interface, sorting the changes within.
struct MultiSorter {
    changes: [Change],
    less_field: [LessFunc],
}

// MultiSorter.sort sorts the argument slice according to the less functions passed to OrderedBy.
export function (mutable ms: &MultiSorter).sort(changes: [Change]) {
    ms.changes = changes
    sort::sort(ms)
}

// ordered_by returns a Sorter that sorts using the less functions, in order.
// Call its Sort method to sort the data.
export function ordered_by(less: [LessFunc]...) -> &MultiSorter {
    return &MultiSorter { less_field: less }
}

// MultiSorter.len is part of sort.Interface.
export function (ms: &MultiSorter).len() -> integer {
    return ms.changes.length()
}

// MultiSorter.swap is part of sort.Interface.
export function (mutable ms: &MultiSorter).swap(i: integer, j: integer) {
    (ms.changes[i], ms.changes[j]) = (ms.changes[j], ms.changes[i])
}

// MultiSorter.less is part of sort.Interface. It is implemented by looping along the
// less functions until it finds a comparison that discriminates between
// the two items (one is less than the other). Note that it can call the
// less functions twice per call. We could change the functions to return
// -1, 0, 1 and reduce the number of calls for greater efficiency: an
// exercise for the reader.
export function (mutable ms: &MultiSorter).less(i: integer, j: integer) -> boolean {
    let p = &ms.changes[i]
    let q = &ms.changes[j]
    let mutable k: integer = 0
    {
        k = 0
        while k < ms.less_field.length() - 1 {
            let less = ms.less_field[k]
            when {
                less(p, q) => {
                    return true
                }
                less(q, p) => {
                    return false
                }
            }
            k += 1
        }
    }
    return ms.less_field[k](p, q)
}

let changes: [Change] = [
    Change { user: "gri", language: "Go", lines: 100 },
    Change { user: "ken", language: "C", lines: 150 },
    Change { user: "glenda", language: "Go", lines: 200 },
    Change { user: "rsc", language: "Go", lines: 200 },
    Change { user: "r", language: "Go", lines: 100 },
    Change { user: "ken", language: "Go", lines: 200 },
    Change { user: "dmr", language: "C", lines: 100 },
    Change { user: "r", language: "C", lines: 150 },
    Change { user: "gri", language: "Smalltalk", lines: 80 }
]

// example_sort_multi_keys demonstrates a technique for sorting a struct type using different
// sets of multiple fields in the comparison. We chain together "Less" functions, each of
// which compares a single field.
export function example_sort_multi_keys() {
    let user = function(c1: &Change, c2: &Change) -> boolean {
        return c1.user < c2.user
    }
    let language = function(c1: &Change, c2: &Change) -> boolean {
        return c1.language < c2.language
    }
    let increasing_lines = function(c1: &Change, c2: &Change) -> boolean {
        return c1.lines < c2.lines
    }
    let decreasing_lines = function(c1: &Change, c2: &Change) -> boolean {
        return c1.lines > c2.lines
    }
    ordered_by(user).sort(changes)
    fmt::println("By user:", changes)
    ordered_by(user, increasing_lines).sort(changes)
    fmt::println("By user,<lines:", changes)
    ordered_by(user, decreasing_lines).sort(changes)
    fmt::println("By user,>lines:", changes)
    ordered_by(language, increasing_lines).sort(changes)
    fmt::println("By language,<lines:", changes)
    ordered_by(language, increasing_lines, user).sort(changes)
    fmt::println("By language,<lines,user:", changes)
}
