// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue45665.x
module main

function main() {
    get(["a", "b"])
}

export function get(ss: [string]) -> &[string; 2] {
    return ss as &[string; 2]
}
