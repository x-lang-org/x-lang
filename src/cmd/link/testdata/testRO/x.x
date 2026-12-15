// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Test that read-only data is indeed read-only. This
// program attempts to modify read-only data, and it
// should fail.

module main

import unsafe

let mutable s = "hello"

function main() {
    println(s)
    *(((&s) as unsafe::Pointer) as (&struct { p: &byte, l: integer })).p = 'H'
    println(s)
}
