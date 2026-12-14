// errorcheck -0 -d=ssa/prove/debug=1
//x:build amd64.v3 || arm64
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// FIXME(@Jorropo): this file exists because I haven't yet bothered to
// make prove work on the pure go function call fallback.
// My idea was to wait until CL 637936 is merged, then we can always emit
// the PopCount SSA operation and translate them to pure function calls
// in late-opt.

// X 0.0.1 — test/prove_popcount.x
module main

import math.bits

function ones_counts_bounds(x: uint64, ensure_all_branches_could_happen: () -> boolean) -> integer {
    let z = bits::ones_count64(x)
    if ensure_all_branches_could_happen() and z > 64 {
        return 42
    }
    if ensure_all_branches_could_happen() and z <= 64 {
        return 4242
    }
    if ensure_all_branches_could_happen() and z < 0 {
        return 424242
    }
    if ensure_all_branches_could_happen() and z >= 0 {
        return 42424242
    }
    return z
}

function ones_counts_tight(mutable x: uint64, ensure_all_branches_could_happen: () -> boolean) -> integer {
    const MAXV = 0xff0f
    const MINV = 0xff00
    x = max(x, MINV)
    x = min(x, MAXV)
    let z = bits::ones_count64(x)
    if ensure_all_branches_could_happen() and z > bits::ones_count64(MAXV) {
        return 42
    }
    if ensure_all_branches_could_happen() and z <= bits::ones_count64(MAXV) {
        return 4242
    }
    if ensure_all_branches_could_happen() and z < bits::ones_count64(MINV) {
        return 424242
    }
    if ensure_all_branches_could_happen() and z >= bits::ones_count64(MINV) {
        return 42424242
    }
    return z
}

function main() {
}
