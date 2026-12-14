// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/opt.go
module ssa

// machine-independent optimization.
function opt(f: &Func) {
    apply_rewrite(f, rewrite_blockgeneric, rewrite_valuegeneric, REMOVE_DEAD_VALUES)
}

function divisible(f: &Func) {
    apply_rewrite(f, rewrite_blockdivisible, rewrite_valuedivisible, REMOVE_DEAD_VALUES)
}

function divmod(f: &Func) {
    apply_rewrite(f, rewrite_blockdivmod, rewrite_valuedivmod, REMOVE_DEAD_VALUES)
}
