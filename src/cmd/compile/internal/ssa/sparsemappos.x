// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/sparsemappos.go
module ssa

import cmd.internal.src
import unsafe as _

struct SparseEntryPos {
    key: ID,
    val: int32,
    pos: src::XPos,
}

struct SparseMapPos {
    dense: [SparseEntryPos],
    sparse: [int32],
}

//go:linkname new_sparse_map_pos cmd/compile/internal/ssa.newSparseMapPos
// new_sparse_map_pos returns a sparseMapPos that can map
// integers between 0 and n-1 to the pair <int32,src.XPos>.
function new_sparse_map_pos(n: integer) -> &SparseMapPos {
    return &SparseMapPos { dense: nil, sparse: ([int32])::with_length(n) }
}

function (s: &SparseMapPos).cap() -> integer {
    return s.sparse.length()
}

function (s: &SparseMapPos).size() -> integer {
    return s.dense.length()
}

function (s: &SparseMapPos).contains(k: ID) -> boolean {
    let i = s.sparse[k]
    return i < s.dense.length() as int32 and s.dense[i].key == k
}

// SparseMapPos.get returns the value for key k, or -1 if k does
// not appear in the map.
function (s: &SparseMapPos).get(k: ID) -> int32 {
    let i = s.sparse[k]
    if i < s.dense.length() as int32 and s.dense[i].key == k {
        return s.dense[i].val
    }
    return -1
}

function (mutable s: &SparseMapPos).set(k: ID, v: int32, a: src::XPos) {
    let i = s.sparse[k]
    if i < s.dense.length() as int32 and s.dense[i].key == k {
        s.dense[i].val = v
        s.dense[i].pos = a
        return
    }
    s.dense = s.dense.appending(SparseEntryPos { key: k, val: v, pos: a })
    s.sparse[k] = (s.dense.length() as int32) - 1
}

function (mutable s: &SparseMapPos).remove(k: ID) {
    let i = s.sparse[k]
    if i < s.dense.length() as int32 and s.dense[i].key == k {
        let y = s.dense[s.dense.length() - 1]
        s.dense[i] = y
        s.sparse[y.key] = i
        s.dense = s.dense[..<s.dense.length() - 1]
    }
}

function (mutable s: &SparseMapPos).clear() {
    s.dense = s.dense[..<0]
}

function (s: &SparseMapPos).contents() -> [SparseEntryPos] {
    return s.dense
}
