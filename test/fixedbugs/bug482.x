// compile
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Using the same name for a field in a composite literal and for a
// global variable that depends on the variable being initialized
// caused gccgo to erroneously report "variable initializer refers to
// itself".

// X 0.0.1 — test/fixedbugs/bug482.x
module p

export struct S {
    export f: integer,
}

export let v = S { f: 1 }

export let f = v.f
