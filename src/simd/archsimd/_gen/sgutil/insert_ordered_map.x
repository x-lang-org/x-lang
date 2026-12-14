// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/sgutil/insert_ordered_map.go
module sgutil

import iter

export struct InsertMap<K: Comparable, V> {
    m: {K: uint32},
    v: [V],
    k: [K],
}

// InsertMap.put inserts or updates a key-value pair in the map.
// If the key already exists, its value is updated while its insertion order
// remains unchanged. Returns the old value if there is one,
// and a boolean indicating whether an update occurred.
export function (mutable im: &InsertMap<K, V>).put(key: K, val: V) -> (V, boolean) {
    let mutable old: V = V::zero()
    let mutable updated: boolean = false
    if im.m == nil {
        im.m = ({K: uint32})::new()
    }
    let mutable index: uint32 = 0
    (index, updated) = im.m[key]
    if updated {
        old = im.v[index]
        im.v[index] = val
        return (old, updated)
    }
    if im.v.length() > 0 and im.k.length() == im.v.length() {
        im.k = im.k.appending(key)
    }
    im.m[key] = im.v.length() as uint32
    im.v = im.v.appending(val)
    return (old, updated)
}

// InsertMap.update_keys synchronizes the lazy keys slice (im.k) with the values slice (im.v).
// It populates im.k with keys at their respective insertion indices using
// the mapping stored in im.m.
function (mutable im: &InsertMap<K, V>).update_keys() {
    if im.k.length() == im.v.length() {
        return
    }
    im.k = ([K])::with_length(im.v.length())
    for (k, i) in im.m {
        im.k[i] = k
    }
}

// InsertMap.contains reports whether the map contains the specified key.
export function (im: &InsertMap<K, V>).contains(key: K) -> boolean {
    if im.m == nil {
        return false
    }
    let (_, ok) = im.m[key]
    return ok
}

// InsertMap.get returns the value associated with the specified key.
// If the key does not exist, the zero value of type V is returned.
export function (im: &InsertMap<K, V>).get(key: K) -> V {
    if im.m != nil {
        let (index, ok) = im.m[key]
        if ok {
            return im.v[index]
        }
    }
    let v: V = V::zero()
    return v
}

// InsertMap.get_ok returns the value associated with the specified key and
// a boolean indicating whether the key exists in the map.
// If the key is not in the map, the zero value is returned along with false.
export function (im: &InsertMap<K, V>).get_ok(key: K) -> (V, boolean) {
    if im.m != nil {
        let (index, ok) = im.m[key]
        if ok {
            return (im.v[index], true)
        }
    }
    let v: V = V::zero()
    return (v, false)
}

// InsertMap.compare compares two keys based on their insertion order.
// It returns:
// - -1 if 'a' was inserted before 'b'
// - 1 if 'a' was inserted after 'b'
// - 0 if 'a' and 'b' are equal, or if neither key exists in the map.
// If only one of the keys exists in the map, the existing key is considered
// to be "before" (less than) the non-existing key, returning -1 if 'a' exists,
// and 1 if 'b' exists.
export function (im: &InsertMap<K, V>).compare(a: K, b: K) -> integer {
    if im.m == nil {
        return 0
    }
    let (ai, aok) = im.m[a]
    let (bi, bok) = im.m[b]
    if aok != bok {
        if aok {
            return -1
        }
        return 1
    }
    if not aok {
        return 0
    }
    if ai < bi {
        return -1
    }
    if ai > bi {
        return 1
    }
    return 0
}

// InsertMap.all returns an iterator over the key-value pairs of the map in insertion order.
export function (mutable im: &InsertMap<K, V>).all() -> iter::Seq2<K, V> {
    return function(yield: (K, V) -> boolean) {
        im.update_keys()
        for (i, k) in im.k {
            if not yield(k, im.v[i]) {
                return
            }
        }
    }
}

// InsertMap.keys returns an iterator over the keys of the map in insertion order.
export function (mutable im: &InsertMap<K, V>).keys() -> iter::Seq<K> {
    return function(yield: (K) -> boolean) {
        im.update_keys()
        for k in im.k {
            if not yield(k) {
                return
            }
        }
    }
}

// InsertMap.values returns an iterator over the values of the map in insertion order.
export function (im: &InsertMap<K, V>).values() -> iter::Seq<V> {
    return function(yield: (V) -> boolean) {
        for v in im.v {
            if not yield(v) {
                return
            }
        }
    }
}
