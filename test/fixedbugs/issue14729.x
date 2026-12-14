// errorcheck
// Copyright 2016 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 14729: structs cannot embed unsafe.Pointer per the spec.

// X 0.0.1 — test/fixedbugs/issue14729.x
module main

import unsafe

struct S {
    export pointer: unsafe::Pointer,
}

struct S1 {
    p: unsafe::Pointer,
}
