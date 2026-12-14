// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package edit implements buffered position-based editing of byte slices.

// Translated from go1.27.5 src/cmd/internal/edit/edit.go
module edit

import fmt
import sort

// A Buffer is a queue of edits to apply to a given byte slice.
export struct Buffer {
    old: [byte],
    q: Edits,
}

// An edit records a single text modification: change the bytes in [start,end) to new.
struct Edit {
    start: integer,
    end: integer,
    new: string,
}

// An edits is a list of edits that is sortable by start offset, breaking ties by end offset.
type Edits = [Edit]

export function (x: Edits).len() -> integer {
    return x.length()
}

export function (mutable x: Edits).swap(i: integer, j: integer) {
    (x[i], x[j]) = (x[j], x[i])
}

export function (x: Edits).less(i: integer, j: integer) -> boolean {
    if x[i].start != x[j].start {
        return x[i].start < x[j].start
    }
    return x[i].end < x[j].end
}

// new_buffer returns a new buffer to accumulate changes to an initial data slice.
// The returned buffer maintains a reference to the data, so the caller must ensure
// the data is not modified until after the Buffer is done being used.
export function new_buffer(data: [byte]) -> &Buffer {
    return &Buffer { old: data }
}

export function (mutable b: &Buffer).insert(pos: integer, new: string) {
    if pos < 0 or pos > b.old.length() {
        panic("invalid edit position")
    }
    b.q = b.q.appending(Edit { start: pos, end: pos, new: new })
}

export function (mutable b: &Buffer).delete(start: integer, end: integer) {
    if end < start or start < 0 or end > b.old.length() {
        panic("invalid edit position")
    }
    b.q = b.q.appending(Edit { start: start, end: end, new: "" })
}

export function (mutable b: &Buffer).replace(start: integer, end: integer, new: string) {
    if end < start or start < 0 or end > b.old.length() {
        panic("invalid edit position")
    }
    b.q = b.q.appending(Edit { start: start, end: end, new: new })
}

// Buffer.bytes returns a new byte slice containing the original data
// with the queued edits applied.
export function (b: &Buffer).bytes() -> [byte] {
    sort::stable(b.q)
    let mutable new: [byte] = nil
    let mutable offset = 0
    for (i, e) in b.q {
        if e.start < offset {
            let e0 = b.q[i - 1]
            panic(fmt::sprintf("overlapping edits: [%d,%d)->%q, [%d,%d)->%q", e0.start, e0.end, e0.new, e.start, e.end, e.new))
        }
        new = new.extend(b.old[offset..<e.start])
        offset = e.end
        new = new.extend(e.new)
    }
    new = new.extend(b.old[offset..])
    return new
}

// Buffer.string returns a string containing the original data
// with the queued edits applied.
export function (mutable b: &Buffer).string() -> string {
    return b.bytes() as string
}
