// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/xposmap.go
module ssa

import cmd.internal.src
import fmt
import unsafe as _

struct LineRange {
    first: uint32,
    last: uint32,
}

// An xposmap is a map from fileindex and line of src.XPos to int32,
// implemented sparsely to save space (column and statement status are ignored).
// The sparse skeleton is constructed once, and then reused by ssa phases
// that (re)move values with statements attached.
struct Xposmap {
    maps: {int32: &BiasedSparseMap},
    last_index: int32,
    last_map: &BiasedSparseMap,
}

//go:linkname new_xposmap cmd/compile/internal/ssa.newXposmap
// new_xposmap constructs an xposmap valid for inputs which have a file index in the keys of x,
// and line numbers in the range x[file index].
// The resulting xposmap will panic if a caller attempts to set or add an XPos not in that range.
function new_xposmap(x: {integer: LineRange}) -> &Xposmap {
    let mutable maps = ({int32: &BiasedSparseMap})::new()
    for (i, p) in x {
        maps[i as int32] = new_biased_sparse_map(p.first as integer, p.last as integer)
    }
    return &Xposmap { maps: maps, last_index: -1 }
}

// Xposmap.clear removes data from the map but leaves the sparse skeleton.
function (mutable m: &Xposmap).clear() {
    for l in m.maps.values() {
        if l != nil {
            l.clear()
        }
    }
    m.last_index = -1
    m.last_map = nil
}

// Xposmap.map_for returns the line range map for a given file index.
function (mutable m: &Xposmap).map_for(index: int32) -> &BiasedSparseMap {
    if index == m.last_index {
        return m.last_map
    }
    let mf = m.maps[index]
    m.last_index = index
    m.last_map = mf
    return mf
}

// Xposmap.set inserts p->v into the map.
// If p does not fall within the set of fileindex->lineRange used to construct m, this will panic.
function (mutable m: &Xposmap).set(p: src::XPos, v: int32) {
    let mutable s = m.map_for(p.file_index())
    if s == nil {
        panic(fmt::sprintf("xposmap.set(%d), file index not found in map\n", p.file_index()))
    }
    s.set(p.line(), v)
}

// Xposmap.get returns the int32 associated with the file index and line of p.
function (mutable m: &Xposmap).get(p: src::XPos) -> (int32, boolean) {
    let mutable s = m.map_for(p.file_index())
    if s == nil {
        return (0, false)
    }
    return s.get(p.line())
}

// Xposmap.add adds p to m, treating m as a set instead of as a map.
// If p does not fall within the set of fileindex->lineRange used to construct m, this will panic.
// Use clear() in between set/map interpretations of m.
function (mutable m: &Xposmap).add(p: src::XPos) {
    m.set(p, 0)
}

// Xposmap.contains returns whether the file index and line of p are in m,
// treating m as a set instead of as a map.
function (mutable m: &Xposmap).contains(p: src::XPos) -> boolean {
    let mutable s = m.map_for(p.file_index())
    if s == nil {
        return false
    }
    return s.contains(p.line())
}

// Xposmap.remove removes the file index and line for p from m,
// whether m is currently treated as a map or set.
function (mutable m: &Xposmap).remove(p: src::XPos) {
    let mutable s = m.map_for(p.file_index())
    if s == nil {
        return
    }
    s.remove(p.line())
}

// Xposmap.foreach_entry applies f to each (fileindex, line, value) triple in m.
function (m: &Xposmap).foreach_entry(f: (int32, uint, int32) -> unit) {
    for (j, mm) in m.maps {
        let s = mm.size()
        {
            let mutable i = 0
            while i < s {
                let (l, v) = mm.get_entry(i)
                f(j, l, v)
                i += 1
            }
        }
    }
}
