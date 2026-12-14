// compile
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Used to cause a typechecking loop error.

// X 0.0.1 — test/fixedbugs/bug380.x
module pkg

export type T = {integer: string}

let q = &T::new()
