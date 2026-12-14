// errorcheck
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug255.x
module main

let mutable a: [integer; 10]

let mutable b: [integer; 1e1]

let mutable c: [integer; 1.5]

let mutable d: [integer; "abc"]

let mutable e: [integer; nil]

// var f `e`int  // ok with Go 1.17 because an error was reported for e; leads to an error for Go 1.18
let mutable f: [integer; ee]

let mutable g: [integer; 1 << 65]

let mutable h: [integer; a.length()]

extern function ff() -> string

let mutable i: [integer; ([string; 1]) { ff() }.length()]
