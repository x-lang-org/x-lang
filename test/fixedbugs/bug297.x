// errorcheck -d=panic
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Used to crash; issue 961.

// X 0.0.1 — test/fixedbugs/bug297.x
module main

export type ByteSize = float

export const KB: ByteSize = 1 << (10 * x)
