// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/sccp_test.go
module ssa

import cmd.compile.internal.types
import strings
import testing
import unsafe as _

//go:linkname test_sccp_basic cmd/compile/internal/ssa.TestSCCPBasic
export function test_sccp_basic(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let fun = c.fun("b1", bloc("b1", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("v1", OP_CONST64, c.config.types.int64, 20, nil), valu("v2", OP_CONST64, c.config.types.int64, 21, nil), valu("v3", OP_CONST64_F, c.config.types.float64, 21.0, nil), valu("v4", OP_CONST_BOOL, c.config.types.bool, 1, nil), valu("t1", OP_ADD64, c.config.types.int64, 0, nil, "v1", "v2"), valu("t2", OP_DIV64, c.config.types.int64, 0, nil, "t1", "v1"), valu("t3", OP_ADD64, c.config.types.int64, 0, nil, "t1", "t2"), valu("t4", OP_SUB64, c.config.types.int64, 0, nil, "t3", "v2"), valu("t5", OP_MUL64, c.config.types.int64, 0, nil, "t4", "v2"), valu("t6", OP_MOD64, c.config.types.int64, 0, nil, "t5", "v2"), valu("t7", OP_AND64, c.config.types.int64, 0, nil, "t6", "v2"), valu("t8", OP_OR64, c.config.types.int64, 0, nil, "t7", "v2"), valu("t9", OP_XOR64, c.config.types.int64, 0, nil, "t8", "v2"), valu("t10", OP_NEG64, c.config.types.int64, 0, nil, "t9"), valu("t11", OP_COM64, c.config.types.int64, 0, nil, "t10"), valu("t12", OP_NEG64, c.config.types.int64, 0, nil, "t11"), valu("t13", OP_FLOOR, c.config.types.float64, 0, nil, "v3"), valu("t14", OP_SQRT, c.config.types.float64, 0, nil, "t13"), valu("t15", OP_CEIL, c.config.types.float64, 0, nil, "t14"), valu("t16", OP_TRUNC, c.config.types.float64, 0, nil, "t15"), valu("t17", OP_ROUND_TO_EVEN, c.config.types.float64, 0, nil, "t16"), valu("t18", OP_TRUNC64TO32, c.config.types.int64, 0, nil, "t12"), valu("t19", OP_CVT64_FTO64, c.config.types.float64, 0, nil, "t17"), valu("t20", OP_CTZ64, c.config.types.int64, 0, nil, "v2"), valu("t21", OP_SLICEMASK, c.config.types.int64, 0, nil, "t20"), valu("t22", OP_IS_NON_NIL, c.config.types.int64, 0, nil, "v2"), valu("t23", OP_NOT, c.config.types.bool, 0, nil, "v4"), valu("t24", OP_EQ64, c.config.types.bool, 0, nil, "v1", "v2"), valu("t25", OP_LESS64, c.config.types.bool, 0, nil, "v1", "v2"), valu("t26", OP_LEQ64, c.config.types.bool, 0, nil, "v1", "v2"), valu("t27", OP_EQ_B, c.config.types.bool, 0, nil, "v4", "v4"), valu("t28", OP_LSH64X64, c.config.types.int64, 0, nil, "v2", "v1"), valu("t29", OP_IS_IN_BOUNDS, c.config.types.int64, 0, nil, "v2", "v1"), valu("t30", OP_IS_SLICE_IN_BOUNDS, c.config.types.int64, 0, nil, "v2", "v1"), goto("b2")), bloc("b2", exit("mem")))
    sccp(fun.f)
    check_func(fun.f)
    for (name, value) in fun.values {
        if strings::has_prefix(name, "t") {
            if not is_const(value) {
                t.errorf("Must be constant: %v", value.long_string())
            }
        }
    }
}

//go:linkname test_sccp_if cmd/compile/internal/ssa.TestSCCPIf
export function test_sccp_if(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let fun = c.fun("b1", bloc("b1", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("v1", OP_CONST64, c.config.types.int64, 0, nil), valu("v2", OP_CONST64, c.config.types.int64, 1, nil), valu("cmp", OP_LESS64, c.config.types.bool, 0, nil, "v1", "v2"), if_cond("cmp", "b2", "b3")), bloc("b2", valu("v3", OP_CONST64, c.config.types.int64, 3, nil), goto("b4")), bloc("b3", valu("v4", OP_CONST64, c.config.types.int64, 4, nil), goto("b4")), bloc("b4", valu("merge", OP_PHI, c.config.types.int64, 0, nil, "v3", "v4"), exit("mem")))
    sccp(fun.f)
    check_func(fun.f)
    for b in fun.blocks.values() {
        for v in b.values {
            if v == fun.values["merge"] {
                if not is_const(v) {
                    t.errorf("Must be constant: %v", v.long_string())
                }
            }
        }
    }
}
