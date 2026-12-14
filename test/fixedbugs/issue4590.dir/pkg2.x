// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue4590.dir/pkg2.x
module pkg2

import "./pkg1"

export let t = struct { export a: pkg1::A } { a: nil }

export let u = struct { export b: pkg1::B } { b: nil }

export let v: pkg1::A = struct { export c: &pkg1::C } { c: nil }

export let w = nil as interface { function write() -> Error; function hello() }
