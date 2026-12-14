// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Was failing to compile with 'invalid receiver' due to
// incomplete type definition evaluation.  Issue 3709.

// X 0.0.1 — test/fixedbugs/bug443.x
module p

export struct T1 {
    export f: &T2,
}

export type T2 = T1

export type T3 = T2

export extern function (&T3).m()
