// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that when import gives multiple names
// to a single type, they still all refer to the same type.

// X 0.0.1 — test/import.x
module main

import os as os
import os as os_pkg
import os as .

extern function f(e: &os::File)

function main() {
    let e: &os::File = nil
    let dot: &File = nil
    f(e)
    f(dot)
}
