// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug071.x
module bug071

struct Rat {
    den: integer,
}

function (u: &Rat).pr() {
}

struct Dch {
    dat: Channel<&Rat>,
}

function dosplit(in: &Dch) {
    let dat = in.dat.receive()
    _ = dat
}
