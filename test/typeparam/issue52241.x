// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue52241.x
module main

export struct Collector<T> {}

export function (c: &Collector<T>).collect() {
}

export function test_in_order_int_tree() {
    let collector = Collector<integer> {}
    _ = collector.collect
}

function main() {
    test_in_order_int_tree()
}
