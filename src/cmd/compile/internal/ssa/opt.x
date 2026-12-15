// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/compile/internal/ssa/opt.x
module ssa

import unsafe as _

//x:linkname opt_inner cmd/compile/internal/ssa.opt
// machine-independent optimization.
function opt_inner(f: &Func) {
    apply_rewrite(f, rewrite_blockgeneric, rewrite_valuegeneric, REMOVE_DEAD_VALUES)
}

function divisible(f: &Func) {
    apply_rewrite(f, rewrite_blockdivisible, rewrite_valuedivisible, REMOVE_DEAD_VALUES)
}

function divmod(f: &Func) {
    apply_rewrite(f, rewrite_blockdivmod, rewrite_valuedivmod, REMOVE_DEAD_VALUES)
}
