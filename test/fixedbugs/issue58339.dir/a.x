// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue58339.dir/a.x
module a

export function assert(msg_and_args: [any]...) {
}

export function run() -> integer {
    assert("%v")
    return 0
}

export function run2() -> integer {
    return run()
}
