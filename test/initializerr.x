// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that erroneous initialization expressions are caught by the compiler
// Does not compile.

// X 0.0.1 — test/initializerr.x
module main

export struct S {
    export a: integer,
    export b: integer,
    export c: integer,
    export x: integer,
    export y: integer,
    export z: integer,
}

export struct T {
    export s: S,
}

let x = 1

let a1 = S { a: 0, x: 1 }

let a2 = S { y: 3, z: 2, y: 3 }

let a3 = T { s: S {} }

let a4 = ([byte; 5]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }

let a5: [byte] = [2]

let a6: [byte] = [0, 3, 2]

let ok1 = S {}

let ok2 = T { s: ok1 }

export struct Key {
    export x: integer,
    export y: integer,
}
