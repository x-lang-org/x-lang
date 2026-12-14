// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that relocation target go.builtin.error.Error
// is defined and the code links and runs correctly.

// X 0.0.1 — test/fixedbugs/issue29304.x
module main

import errors

function main() {
    let err = errors::new("foo")
    if Error::error(err) != "foo" {
        panic("FAILED")
    }
}
