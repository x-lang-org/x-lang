// errorcheck
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Tests that errors are reported for misuse of linkname.

// X 0.0.1 — test/linkname3.x
module p

import unsafe as _

type T = integer

let mutable x: integer

let mutable y: integer

export function f<T>(_: T) {
}

//x:linkname x ok
//x:linkname nonexist nonexist
//x:linkname t notvarfunc
//x:linkname x duplicate
//x:linkname i F[go.shape.int]
