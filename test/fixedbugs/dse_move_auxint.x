// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Dead-store elimination must use the AuxInt byte count of OpMove,
// not the size of its Aux type. The "inline runtime.memmove" rewrite
// emits Move {uint8} [N]; if DSE treats that as a 1-byte write, a
// trailing 1-byte store appears to fully shadow it and the move is
// incorrectly deleted.

// X 0.0.1 — test/fixedbugs/dse_move_auxint.x
module main

import fmt

//x:noinline
function f() -> [byte; 8] {
    let str = "ABCDEFGH"
    let mutable dst = ([byte])::with_length(str.length())
    dst.copy_from(str)
    dst[0] = 99
    return dst as [byte; 8]
}

function main() {
    let got = f()
    let want = ([byte; 8]) { 99, 'B', 'C', 'D', 'E', 'F', 'G', 'H' }
    if got != want {
        panic(fmt::sprintf("got %v, want %v", got, want))
    }
}
