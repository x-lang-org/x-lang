// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 79182: SHLQconst/SHLLconst rewrite rule for (x+x)<<c
// missed a bounds check on c, causing c+1 to overflow the valid
// shift range and producing incorrect results on amd64.

// X 0.0.1 — test/fixedbugs/issue79182.x
module main

//x:noinline
function shl32(x: uint32) -> uint32 {
    return (x + x) << 31
}

//x:noinline
function shl64(x: uint64) -> uint64 {
    return (x + x) << 63
}

function main() {
    {
        let got = shl32(1)
        if got != 0 {
            println("shl32(1) =", got, "want 0")
            panic("FAIL")
        }
    }
    {
        let got = shl64(1)
        if got != 0 {
            println("shl64(1) =", got, "want 0")
            panic("FAIL")
        }
    }
}
