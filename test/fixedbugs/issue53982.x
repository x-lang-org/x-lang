// build
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue53982.x
module main

export struct S<K, V> {
    export e: E<V>,
}

export function (self_recv: S<K, V>).m() -> E<V> {
    return self_recv.e.m()
}

export struct E<K> {}

export function (e: E<K>).m() -> E<K> {
    return e
}

export function g<K, V>(_: V) {
    _ = (&S<K, V>)::m
}

function main() {
    g<&integer>(&integer::zero())
}
