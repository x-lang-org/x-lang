// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Crashed gccgo.

// X 0.0.1 — test/fixedbugs/issue23868.x
module p

export let mutable f: ([integer; 0]) -> integer

export let mutable g: () -> [integer; 0]

export let v = ([integer])::with_length(f(g()))
