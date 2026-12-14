// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue54225.x
module main

function main() {
    one<TextValue>()
}

export function one<V: Value>() {
    two<Node<V>>()
}

export function two<V: interface { private function content_len() -> integer }>() {
    let v: V = V::zero()
    v.content_len()
}

export interface Value {
    function len() -> integer
}

export struct Node<V: Value> {}

function (Node<V>).content_len() -> integer {
    let value: V = V::zero()
    return value.len()
}

export struct TextValue {}

export function (TextValue).len() -> integer {
    return 0
}
