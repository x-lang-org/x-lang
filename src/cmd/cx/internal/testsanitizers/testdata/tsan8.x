// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c

function main() {
    C::register_segv_fowarder()
    defer function() {
        recover()
    }()
    let mutable nilp: &integer = nil
    *nilp = 42
}
