// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug170.x
module main

let v1 = nil as [integer; 10]

let v2: [integer; 10] = nil

let mutable v3: [integer; 10]

let v4 = nil

function main() {
    v3 = nil
}
