// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/shortcircuit_test.go
module ssa

import cmd.compile.internal.types
import testing
import unsafe as _

//go:linkname test_short_circuit cmd/compile/internal/ssa.TestShortCircuit
export function test_short_circuit(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("arg1", OP_ARG, c.config.types.int64, 0, nil), valu("arg2", OP_ARG, c.config.types.int64, 0, nil), valu("arg3", OP_ARG, c.config.types.int64, 0, nil), goto("b1")), bloc("b1", valu("cmp1", OP_LESS64, c.config.types.bool, 0, nil, "arg1", "arg2"), if_cond("cmp1", "b2", "b3")), bloc("b2", valu("cmp2", OP_LESS64, c.config.types.bool, 0, nil, "arg2", "arg3"), goto("b3")), bloc("b3", valu("phi2", OP_PHI, c.config.types.bool, 0, nil, "cmp1", "cmp2"), if_cond("phi2", "b4", "b5")), bloc("b4", valu("cmp3", OP_LESS64, c.config.types.bool, 0, nil, "arg3", "arg1"), goto("b5")), bloc("b5", valu("phi3", OP_PHI, c.config.types.bool, 0, nil, "phi2", "cmp3"), if_cond("phi3", "b6", "b7")), bloc("b6", exit("mem")), bloc("b7", exit("mem")))
    check_func(fun.f)
    shortcircuit(fun.f)
    check_func(fun.f)
    for b in fun.f.blocks {
        for v in b.values {
            if v.op == OP_PHI {
                t.errorf("phi %s remains", v)
            }
        }
    }
}
