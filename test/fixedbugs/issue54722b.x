// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue54722b.x
module p

struct Value<V: Comparable> {
    node: &Node<Value<V>>,
    value: V,
}

struct Node<V: Comparable> {
    index: &Index<V>,
    children: {string: &Node<V>},
}

struct Index<V: Comparable> {
    arrays: [Array<V>],
}

struct Array<V: Comparable> {
    value_map: {integer: V},
}

let mutable x: Value<integer>

let mutable y: Value<&Column>

export struct Column {
    column: integer,
}
