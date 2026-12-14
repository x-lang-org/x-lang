// errorcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue29855.x
module main

export struct T {
    export global_name: string,
}

let t = T { name: "foo" }

export function (t: T).name() -> string {
    return t.global_name
}
