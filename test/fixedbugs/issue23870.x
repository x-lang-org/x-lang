// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Crashed gccgo.

// X 0.0.1 — test/fixedbugs/issue23870.x
module p

export let mutable f: () -> [struct { export a: integer }; 0]

let mutable i: integer

export let v = f()[i].a
