// errorcheck
// Copyright 2016 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The compiler was failing to correctly report an error when a dot
// expression was used a struct literal key.

// X 0.0.1 — test/fixedbugs/issue15311.x
module p

export struct T {
    to_int: {string: integer},
    to_string: {integer: string},
}

let t = T { : ({string: integer})::new(), : ({integer: string})::new() }
