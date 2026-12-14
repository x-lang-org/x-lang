// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/abi/zombie_struct_select.x
module main

struct Patchlist {
    head: uint32,
    tail: uint32,
}

struct Frag {
    i: uint32,
    out: Patchlist,
}

//x:noinline
//x:registerparams
function patch(l: Patchlist, i: uint32) {
}

//x:noinline
//x:registerparams
function badbad(f1: Frag, f2: Frag) -> Frag {
    if f1.i == 0 or f2.i == 0 {
        return Frag {}
    }
    patch(f1.out, f2.i)
    return Frag { i: f1.i, out: f2.out }
}

function main() {
    badbad(Frag { i: 2 }, Frag { i: 3 })
}
