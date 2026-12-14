// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package diff computes differences between text files or strings.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/diff/diff.go
module diff

import fmt
import slices
import sort
import strings as strings_pkg

// An Edit describes the replacement of a portion of a text file.
export struct Edit {
    export start: integer,
    export end: integer,
    export new: string,
}

export function (e: Edit).string() -> string {
    return fmt::sprintf("{Start:%d,End:%d,New:%q}", e.start, e.end, e.new)
}

// apply applies a sequence of edits to the src buffer and returns the
// result. Edits are applied in order of start offset; edits with the
// same start offset are applied in they order they were provided.
// Apply returns an error if any edit is out of bounds,
// or if any pair of edits is overlapping.
export function apply(src: string, mutable edits: [Edit]) -> (string, Error) {
    let mutable size: integer = 0
    let mutable err: Error = nil
    (edits, size, err) = validate(src, edits)
    if err != nil {
        return ("", err)
    }
    let mutable out = ([byte])::with_capacity(size)
    let mutable last_end = 0
    for edit in edits {
        if last_end < edit.start {
            out = out.extend(src[last_end..<edit.start])
        }
        out = out.extend(edit.new)
        last_end = edit.end
    }
    out = out.extend(src[last_end..])
    if out.length() != size {
        panic("wrong size")
    }
    return (out as string, nil)
}

// apply_bytes is like Apply, but it accepts a byte slice.
// The result is always a new array.
export function apply_bytes(src: [byte], edits: [Edit]) -> ([byte], Error) {
    let (res, err) = apply(src as string, edits)
    return (res as [byte], err)
}

// validate checks that edits are consistent with src,
// and returns the size of the patched output.
// It may return a different slice.
function validate(src: string, mutable edits: [Edit]) -> ([Edit], integer, Error) {
    if not sort::is_sorted(edits as EditsSort) {
        edits = slices::clone(edits)
        sort_edits(edits)
    }
    let mutable size = src.length()
    let mutable last_end = 0
    for edit in edits {
        if not (0 <= edit.start and edit.start <= edit.end and edit.end <= src.length()) {
            return (nil, 0, fmt::errorf("diff has out-of-bounds edits"))
        }
        if edit.start < last_end {
            return (nil, 0, fmt::errorf("diff has overlapping edits"))
        }
        size += edit.new.length() + edit.start - edit.end
        last_end = edit.end
    }
    return (edits, size, nil)
}

// sort_edits orders a slice of Edits by (start, end) offset.
// This ordering puts insertions (end = start) before deletions
// (end > start) at the same point, but uses a stable sort to preserve
// the order of multiple insertions at the same point.
// (Apply detects multiple deletions at the same point as an error.)
export function sort_edits(edits: [Edit]) {
    sort::stable(edits as EditsSort)
}

type EditsSort = [Edit]

export function (a: EditsSort).len() -> integer {
    return a.length()
}

export function (a: EditsSort).less(i: integer, j: integer) -> boolean {
    {
        let cmp = a[i].start - a[j].start
        if cmp != 0 {
            return cmp < 0
        }
    }
    return a[i].end < a[j].end
}

export function (mutable a: EditsSort).swap(i: integer, j: integer) {
    (a[i], a[j]) = (a[j], a[i])
}

// line_edits expands and merges a sequence of edits so that each
// resulting edit replaces one or more complete lines.
// See ApplyEdits for preconditions.
function line_edits(src: string, mutable edits: [Edit]) -> ([Edit], Error) {
    let mutable err: Error = nil
    (edits, _, err) = validate(src, edits)
    if err != nil {
        return (nil, err)
    }
    for edit in edits {
        if edit.start >= src.length() or (edit.start > 0 and src[edit.start - 1] != '\n') or (edit.end > 0 and src[edit.end - 1] != '\n') or (edit.new != "" and edit.new[edit.new.length() - 1] != '\n') {
            jump 'expand
        }
    }
    return (edits, nil)
    label 'expand:
    if edits.length() == 0 {
        return (edits, nil)
    }
    let mutable expanded = ([Edit])::with_capacity(edits.length())
    let mutable prev = edits[0]
    for edit in edits[1..] {
        let between = src[prev.end..<edit.start]
        if not strings_pkg::contains(between, "\n") {
            prev.new += between + edit.new
            prev.end = edit.end
        } else {
            expanded = expanded.appending(expand_edit(prev, src))
            prev = edit
        }
    }
    return (expanded.appending(expand_edit(prev, src)), nil)
}

// expand_edit returns edit expanded to complete whole lines.
function expand_edit(mutable edit: Edit, src: string) -> Edit {
    let start = edit.start
    {
        let delta = start - 1 - strings_pkg::last_index(src[..<start], "\n")
        if delta > 0 {
            edit.start -= delta
            edit.new = src[start - delta..<start] + edit.new
        }
    }
    let end = edit.end
    if (end > 0 and src[end - 1] != '\n') or (edit.new != "" and edit.new[edit.new.length() - 1] != '\n') {
        {
            let nl = strings_pkg::index_byte(src[end..], '\n')
            if nl < 0 {
                edit.end = src.length()
            } else {
                edit.end = end + nl + 1
            }
        }
    }
    edit.new += src[end..<edit.end]
    return edit
}
