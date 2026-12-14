// compile
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 1908
// unreasonable width used to be internal fatal error

// X 0.0.1 — test/fixedbugs/bug361.x
module test

function main() {
    let buf = ([byte; 1 << 30])::zero()
    _ = buf[..]
}
