// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48716.dir/main.x
module main

import "./a"

// Creates copy of set
export function copy<T: Comparable>(src: MapSet<T>) -> MapSet<T> {
    let mutable dst = MapSet<T> {}
    dst = hash_set<T>(src.len())
    fill(src, dst)
    return dst
}

// fill src from dst
export function fill<T>(src: MapSet<T>, dst: MapSet<T>) {
    src.iterate(function(t: T) -> boolean {
        dst.add(t)
        return true
    })
    return
}

export struct MapSet<T> {
    m: a::Map<T, struct {}>,
}

export function hash_set<T: Comparable>(capacity: integer) -> MapSet<T> {
    return from_map<T>(a::new_hash_map<T, struct {}>(capacity))
}

export function from_map<T>(m: a::Map<T, struct {}>) -> MapSet<T> {
    return MapSet<T> { m: m }
}

export function (s: MapSet<T>).add(t: T) {
    s.m.put(t, struct {})
}

export function (s: MapSet<T>).len() -> integer {
    return s.m.len()
}

export function (s: MapSet<T>).iterate(cb: (T) -> boolean) {
    s.m.iterate(function(p: a::Pair<T, struct {}>) -> boolean {
        return cb(p.l)
    })
}

function main() {
    let x = from_map<integer>(a::new_hash_map<integer, struct {}>(1))
    copy<integer>(x)
}
