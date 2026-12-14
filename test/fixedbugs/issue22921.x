// errorcheck -d=panic
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue22921.x
module main

import bytes

struct _ {
    nonexist: bytes::Nonexist,
}

interface _ = bytes::Nonexist

function main() {
}
