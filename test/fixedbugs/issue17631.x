// errorcheck
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue17631.x
module main

import time

function main() {
    _ = struct { about: string, before: {string: uint}, update: {string: integer}, update_time: time::Time, expect: {string: integer} } { about: "this one", updates: { "gopher": 10 } }
}
