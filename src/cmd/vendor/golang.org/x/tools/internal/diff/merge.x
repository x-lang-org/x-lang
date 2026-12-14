// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/diff/merge.go
module diff

import slices

// merge merges two valid, ordered lists of edits.
// It returns zero if there was a conflict.
// If corresponding edits in x and y are identical,
// they are coalesced in the result.
// If x and y both provide different insertions at the same point,
// the insertions from x will be first in the result.
// TODO(adonovan): this algorithm could be improved, for example by
// working harder to coalesce non-identical edits that share a common
// deletion or common prefix of insertion (see the tests).
// Survey the academic literature for insights.
export function merge(mutable x: [Edit], mutable y: [Edit]) -> ([Edit], boolean) {
    x = slices::clone(x)
    y = slices::clone(y)
    let mutable merged: [Edit] = nil
    let add = function(edit: Edit) {
        merged = merged.appending(edit)
    }
    let mutable xi: integer = 0
    let mutable yi: integer = 0
    while xi < x.length() and yi < y.length() {
        let mutable px = &x[xi]
        let mutable py = &y[yi]
        if *px == *py {
            add(*px)
            xi += 1
            yi += 1
        } else if px.end <= py.start {
            add(*px)
            xi += 1
        } else if py.end <= px.start {
            add(*py)
            yi += 1
        } else if px.start < py.start {
            add(Edit { start: px.start, end: py.start, new: "" })
            px.start = py.start
        } else if py.start < px.start {
            add(Edit { start: py.start, end: px.start, new: "" })
            py.start = px.start
        } else {
            return (nil, false)
        }
    }
    while xi < x.length() {
        add(x[xi])
        xi += 1
    }
    while yi < y.length() {
        add(y[yi])
        yi += 1
    }
    return (merged, true)
}
