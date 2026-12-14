// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/sparsemap.go
module ssa

import unsafe as _

// SparseKey needs to be something we can index a slice with.
interface SparseKey = integer | int32

struct SparseEntry<K: SparseKey, V> {
    key: K,
    val: V,
}

struct GenericSparseMap<K: SparseKey, V> {
    dense: [SparseEntry<K, V>],
    sparse: [int32],
}

// new_generic_sparse_map returns a sparseMap that can map
// integers between 0 and n-1 to a value type.
function new_generic_sparse_map<K: SparseKey, V>(n: integer) -> &GenericSparseMap<K, V> {
    return &GenericSparseMap<K, V> { dense: nil, sparse: ([int32])::with_length(n) }
}

function (s: &GenericSparseMap<K, V>).cap() -> integer {
    return s.sparse.length()
}

function (s: &GenericSparseMap<K, V>).size() -> integer {
    return s.dense.length()
}

function (s: &GenericSparseMap<K, V>).contains(k: K) -> boolean {
    let i = s.sparse[k]
    return i < s.dense.length() as int32 and s.dense[i].key == k
}

// GenericSparseMap.get returns the value for key k, or the zero V
// if k does not appear in the map.
function (s: &GenericSparseMap<K, V>).get(k: K) -> (V, boolean) {
    let i = s.sparse[k]
    if i < s.dense.length() as int32 and s.dense[i].key == k {
        return (s.dense[i].val, true)
    }
    let v: V = V::zero()
    return (v, false)
}

function (mutable s: &GenericSparseMap<K, V>).set(k: K, v: V) {
    let i = s.sparse[k]
    if i < s.dense.length() as int32 and s.dense[i].key == k {
        s.dense[i].val = v
        return
    }
    s.dense = s.dense.appending(SparseEntry<K, V> { key: k, val: v })
    s.sparse[k] = (s.dense.length() as int32) - 1
}

function (mutable s: &GenericSparseMap<K, V>).remove(k: K) {
    let i = s.sparse[k]
    if i < s.dense.length() as int32 and s.dense[i].key == k {
        let y = s.dense[s.dense.length() - 1]
        s.dense[i] = y
        s.sparse[y.key] = i
        s.dense = s.dense[..<s.dense.length() - 1]
    }
}

function (mutable s: &GenericSparseMap<K, V>).clear() {
    s.dense = s.dense[..<0]
}

function (s: &GenericSparseMap<K, V>).contents() -> [SparseEntry<K, V>] {
    return s.dense
}

alias SparseMap = GenericSparseMap<ID, int32>

//go:linkname new_sparse_map cmd/compile/internal/ssa.newSparseMap
// new_sparse_map returns a sparseMap that can map
// integers between 0 and n-1 to int32s.
function new_sparse_map(n: integer) -> &SparseMap {
    return new_generic_sparse_map<ID, int32>(n)
}
