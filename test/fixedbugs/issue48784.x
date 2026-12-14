// errorcheck -e
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue48784.x
module p

export struct T {}

let mutable s: string

let mutable b: boolean

let mutable i: integer

let mutable t: T

let mutable a: [integer; 1]
