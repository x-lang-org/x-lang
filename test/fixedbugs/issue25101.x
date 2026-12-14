// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Indexed export format must not crash when writing
// the anonymous parameter for m.

// X 0.0.1 — test/fixedbugs/issue25101.x
module p

let mutable x: interface { private function m(_: integer) }

export let m = x.m
