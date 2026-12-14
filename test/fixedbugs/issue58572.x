// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue58572.x
module p

export function new() -> Resource {
    return &Client {}
}

interface Resource {
    private function table()
}

export struct Client {
    m: {Key1: integer},
}

function (c: &Client).table() {
}

export struct Key1 {
    export k: Key2,
}

export struct Key2 {
    f: [any; 2],
}
