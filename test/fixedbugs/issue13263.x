// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue13263.x
module b

let mutable x: uint

let y = x

let z = y as uintptr

let a = y as uint32

let b = y as uint64
