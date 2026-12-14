// errorcheck
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4909: compiler incorrectly accepts unsafe.Offsetof(t.x)
// where x is a field of an embedded pointer field.

// X 0.0.1 — test/fixedbugs/issue4909a.x
module p

import unsafe

export struct T {
    export a: integer,
    export b: &B,
}

export function (t: T).method() {
}

export struct B {
    export x: integer,
    export y: integer,
}

let mutable t: T

let mutable p: &T

export const N1 = unsafe::offsetof(t.x)

export const N2 = unsafe::offsetof(p.x)

export const N3 = unsafe::offsetof(t.b.x)

export const N4 = unsafe::offsetof(p.b.x)

export const N5 = unsafe::offsetof(t.method)

export const N6 = unsafe::offsetof(p.method)
