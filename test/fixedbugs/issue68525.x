// run -gcflags='all=-N -l'
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue68525.x
module main

import os

function main() {
    os::open_file(os::DEV_NULL, os::O_WRONLY, 0)
}
