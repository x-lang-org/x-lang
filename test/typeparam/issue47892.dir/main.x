// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47892.dir/main.x
module main

import "./a"

export struct Model<T> {
    index: a::Index<T>,
}

export function new_model<T>(index: a::Index<T>) -> Model<T> {
    return Model<T> { index: index }
}

function main() {
    _ = new_model<integer>((*a::i1<integer>)(nil))
}
