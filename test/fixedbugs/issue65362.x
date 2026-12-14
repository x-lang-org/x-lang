// compile
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue65362.x
module main

export interface Vector<V> extends ReadVector<V> {}

export interface ReadVector<V> extends Comparisons<ReadVector<V>, Vector<V>> {}

export interface Comparisons<RV, V> {
    function diff(_: RV) -> V
}

export struct VectorImpl<V> {}

export function (&VectorImpl<V>).diff(_: ReadVector<V>) -> Vector<V> {
    return nil
}

function main() {
    let mutable v1 = VectorImpl<integer> {}
    let v2: Vector<integer> = nil
    _ = v1.diff(v2)
}
