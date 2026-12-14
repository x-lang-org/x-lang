// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/sparseset.go
module ssa

import unsafe as _

struct SparseSet {
    dense: [ID],
    sparse: [int32],
}

//go:linkname new_sparse_set cmd/compile/internal/ssa.newSparseSet
// new_sparse_set returns a sparseSet that can represent
// integers between 0 and n-1.
function new_sparse_set(n: integer) -> &SparseSet {
    return &SparseSet { dense: nil, sparse: ([int32])::with_length(n) }
}

function (s: &SparseSet).cap() -> integer {
    return s.sparse.length()
}

function (s: &SparseSet).size() -> integer {
    return s.dense.length()
}

function (s: &SparseSet).contains(x: ID) -> boolean {
    let i = s.sparse[x]
    return i < s.dense.length() as int32 and s.dense[i] == x
}

function (mutable s: &SparseSet).add(x: ID) {
    let i = s.sparse[x]
    if i < s.dense.length() as int32 and s.dense[i] == x {
        return
    }
    s.dense = s.dense.appending(x)
    s.sparse[x] = (s.dense.length() as int32) - 1
}

function (mutable s: &SparseSet).add_all(a: [ID]) {
    for x in a {
        s.add(x)
    }
}

function (mutable s: &SparseSet).add_all_values(a: [&Value]) {
    for v in a {
        s.add(v.id)
    }
}

function (mutable s: &SparseSet).remove(x: ID) {
    let i = s.sparse[x]
    if i < s.dense.length() as int32 and s.dense[i] == x {
        let y = s.dense[s.dense.length() - 1]
        s.dense[i] = y
        s.sparse[y] = i
        s.dense = s.dense[..<s.dense.length() - 1]
    }
}

// SparseSet.pop removes an arbitrary element from the set.
// The set must be nonempty.
function (mutable s: &SparseSet).pop() -> ID {
    let x = s.dense[s.dense.length() - 1]
    s.dense = s.dense[..<s.dense.length() - 1]
    return x
}

function (mutable s: &SparseSet).clear() {
    s.dense = s.dense[..<0]
}

function (s: &SparseSet).contents() -> [ID] {
    return s.dense
}
