// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue53762.x
module main

export interface Value<T> {}

function use<T>(v: Value<T>) {
    (_, _) = try_as<integer>(v)
}

function main() {
    use<integer>(1 as Value<integer>)
}
