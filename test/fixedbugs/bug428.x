// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that when the compiler expands append inline it does not
// overwrite a value before it needs it (issue 3369).

// X 0.0.1 — test/fixedbugs/bug428.x
module main

function main() {
    let mutable s = ([byte])::with_length_and_capacity(5, 6)
    s.copy_from("12346")
    s = s[..<s.length() - 1].appending_all(['5', s[s.length() - 1]])
    if s as string != "123456" {
        panic(s)
    }
}
