// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/dwarfgen/marker.go
module dwarfgen

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.internal.src

// A ScopeMarker tracks scope nesting and boundaries for later use
// during DWARF generation.
export struct ScopeMarker {
    parents: [ir::ScopeID],
    marks: [ir::Mark],
}

// ScopeMarker.check_pos validates the given position and returns the current scope.
function (mutable m: &ScopeMarker).check_pos(pos: src::XPos) -> ir::ScopeID {
    if not pos.is_known() {
        base::fatalf("unknown scope position, pos=%v", pos)
    }
    if m.marks.length() == 0 {
        return 0
    }
    let last = &m.marks[m.marks.length() - 1]
    if xpos_before(pos, last.pos) {
        base::fatalf_at(pos, "non-monotonic scope positions\n\t%v: previous scope position", base::fmt_pos(last.pos))
    }
    return last.scope
}

// ScopeMarker.push records a transition to a new child scope of the current scope.
export function (mutable m: &ScopeMarker).push(pos: src::XPos) {
    let current = m.check_pos(pos)
    m.parents = m.parents.appending(current)
    let child = m.parents.length() as ir::ScopeID
    m.marks = m.marks.appending(ir::Mark { pos: pos, scope: child })
}

// ScopeMarker.pop records a transition back to the current scope's parent.
export function (mutable m: &ScopeMarker).pop(pos: src::XPos) {
    let current = m.check_pos(pos)
    let parent = m.parents[current - 1]
    m.marks = m.marks.appending(ir::Mark { pos: pos, scope: parent })
}

// ScopeMarker.unpush removes the current scope, which must be empty.
export function (mutable m: &ScopeMarker).unpush() {
    let i = m.marks.length() - 1
    let current = m.marks[i].scope
    if current != m.parents.length() as ir::ScopeID {
        base::fatalf_at(m.marks[i].pos, "current scope is not empty")
    }
    m.parents = m.parents[..<current - 1]
    m.marks = m.marks[..<i]
}

// ScopeMarker.write_to writes the recorded scope marks to the given function,
// and resets the marker for reuse.
export function (mutable m: &ScopeMarker).write_to(mutable fn: &ir::Func) {
    m.compact_marks()
    fn.parents = ([ir::ScopeID])::with_length(m.parents.length())
    fn.parents.copy_from(m.parents)
    m.parents = m.parents[..<0]
    fn.marks = ([ir::Mark])::with_length(m.marks.length())
    fn.marks.copy_from(m.marks)
    m.marks = m.marks[..<0]
}

function (mutable m: &ScopeMarker).compact_marks() {
    let mutable n = 0
    for next in m.marks {
        if n > 0 and next.pos == m.marks[n - 1].pos {
            m.marks[n - 1].scope = next.scope
            continue
        }
        m.marks[n] = next
        n += 1
    }
    m.marks = m.marks[..<n]
}
