// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/cse_test.go
module ssa

import cmd.compile.internal.types
import testing
import unsafe as _

struct TstAux {
    s: string,
}

export function (&TstAux).can_be_an_ssa_aux() {
}

//go:linkname test_cse_aux_partition_bug cmd/compile/internal/ssa.TestCSEAuxPartitionBug
// This tests for a bug found when partitioning, but not sorting by the Aux value.
export function test_cse_aux_partition_bug(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let arg1_aux = &TstAux { s: "arg1-aux" }
    let arg2_aux = &TstAux { s: "arg2-aux" }
    let arg3_aux = &TstAux { s: "arg3-aux" }
    let a = c.temp(c.config.types.int8.ptr_to())
    let fun = c.fun("entry", bloc("entry", valu("start", OP_INIT_MEM, types::type_mem, 0, nil), valu("sp", OP_SP, c.config.types.uintptr, 0, nil), valu("r7", OP_ADD64, c.config.types.int64, 0, nil, "arg3", "arg1"), valu("r1", OP_ADD64, c.config.types.int64, 0, nil, "arg1", "arg2"), valu("arg1", OP_ARG, c.config.types.int64, 0, arg1_aux), valu("arg2", OP_ARG, c.config.types.int64, 0, arg2_aux), valu("arg3", OP_ARG, c.config.types.int64, 0, arg3_aux), valu("r9", OP_ADD64, c.config.types.int64, 0, nil, "r7", "r8"), valu("r4", OP_ADD64, c.config.types.int64, 0, nil, "r1", "r2"), valu("r8", OP_ADD64, c.config.types.int64, 0, nil, "arg3", "arg2"), valu("r2", OP_ADD64, c.config.types.int64, 0, nil, "arg1", "arg2"), valu("raddr", OP_LOCAL_ADDR, c.config.types.int64.ptr_to(), 0, nil, "sp", "start"), valu("raddrdef", OP_VAR_DEF, types::type_mem, 0, a, "start"), valu("r6", OP_ADD64, c.config.types.int64, 0, nil, "r4", "r5"), valu("r3", OP_ADD64, c.config.types.int64, 0, nil, "arg1", "arg2"), valu("r5", OP_ADD64, c.config.types.int64, 0, nil, "r2", "r3"), valu("r10", OP_ADD64, c.config.types.int64, 0, nil, "r6", "r9"), valu("rstore", OP_STORE, types::type_mem, 0, c.config.types.int64, "raddr", "r10", "raddrdef"), goto("exit")), bloc("exit", exit("rstore")))
    check_func(fun.f)
    cse(fun.f)
    deadcode_inner(fun.f)
    check_func(fun.f)
    let mutable s1_cnt = 2
    let mutable s2_cnt = 1
    for (k, v) in fun.values {
        if v.op == OP_INVALID {
            when k is {
                "r1" => {
                    if s1_cnt == 0 {
                        t.errorf("cse removed all of r1,r2,r3")
                    }
                    s1_cnt -= 1
                }
                "r2" => {
                    if s1_cnt == 0 {
                        t.errorf("cse removed all of r1,r2,r3")
                    }
                    s1_cnt -= 1
                }
                "r3" => {
                    if s1_cnt == 0 {
                        t.errorf("cse removed all of r1,r2,r3")
                    }
                    s1_cnt -= 1
                }
                "r4" => {
                    if s2_cnt == 0 {
                        t.errorf("cse removed all of r4,r5")
                    }
                    s2_cnt -= 1
                }
                "r5" => {
                    if s2_cnt == 0 {
                        t.errorf("cse removed all of r4,r5")
                    }
                    s2_cnt -= 1
                }
                _ => {
                    t.errorf("cse removed %s, but shouldn't have", k)
                }
            }
        }
    }
    if s1_cnt != 0 or s2_cnt != 0 {
        t.errorf("%d values missed during cse", s1_cnt + s2_cnt)
    }
}

//go:linkname test_zcse cmd/compile/internal/ssa.TestZCSE
// test_zcse tests the zero arg cse.
export function test_zcse(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let a = c.temp(c.config.types.int8.ptr_to())
    let fun = c.fun("entry", bloc("entry", valu("start", OP_INIT_MEM, types::type_mem, 0, nil), valu("sp", OP_SP, c.config.types.uintptr, 0, nil), valu("sb1", OP_SB, c.config.types.uintptr, 0, nil), valu("sb2", OP_SB, c.config.types.uintptr, 0, nil), valu("addr1", OP_ADDR, c.config.types.int64.ptr_to(), 0, nil, "sb1"), valu("addr2", OP_ADDR, c.config.types.int64.ptr_to(), 0, nil, "sb2"), valu("a1ld", OP_LOAD, c.config.types.int64, 0, nil, "addr1", "start"), valu("a2ld", OP_LOAD, c.config.types.int64, 0, nil, "addr2", "start"), valu("c1", OP_CONST64, c.config.types.int64, 1, nil), valu("r1", OP_ADD64, c.config.types.int64, 0, nil, "a1ld", "c1"), valu("c2", OP_CONST64, c.config.types.int64, 1, nil), valu("r2", OP_ADD64, c.config.types.int64, 0, nil, "a2ld", "c2"), valu("r3", OP_ADD64, c.config.types.int64, 0, nil, "r1", "r2"), valu("raddr", OP_LOCAL_ADDR, c.config.types.int64.ptr_to(), 0, nil, "sp", "start"), valu("raddrdef", OP_VAR_DEF, types::type_mem, 0, a, "start"), valu("rstore", OP_STORE, types::type_mem, 0, c.config.types.int64, "raddr", "r3", "raddrdef"), goto("exit")), bloc("exit", exit("rstore")))
    check_func(fun.f)
    zcse(fun.f)
    deadcode_inner(fun.f)
    check_func(fun.f)
    if fun.values["c1"].op != OP_INVALID and fun.values["c2"].op != OP_INVALID {
        t.errorf("zsce should have removed c1 or c2")
    }
    if fun.values["sb1"].op != OP_INVALID and fun.values["sb2"].op != OP_INVALID {
        t.errorf("zsce should have removed sb1 or sb2")
    }
}
