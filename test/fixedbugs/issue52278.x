// compile -d=ssa/check/on
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue52278.x
module main

function main() {
    label '_:
    label '_:
}
