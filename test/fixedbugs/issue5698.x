// errorcheck
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 5698: can define a key type with slices.

// X 0.0.1 — test/fixedbugs/issue5698.x
module main

export struct Key {
    a: int16,
    b: [integer],
}

export struct Val {}

export type Map = {Key: Val}
