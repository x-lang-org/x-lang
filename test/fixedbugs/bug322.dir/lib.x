// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug322.dir/lib.x
module lib

export struct T {
    x: integer,
}

export function (t: T).m() {
}

export function (t: &T).pm() {
}
