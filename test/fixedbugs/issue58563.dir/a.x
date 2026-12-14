// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue58563.dir/a.x
module a

export function start() -> interface { function stop() } {
    return &Stopper {}
}

export struct Stopper {}

export function (s: &Stopper).stop() {
}
