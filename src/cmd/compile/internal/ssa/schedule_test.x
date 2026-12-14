// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/schedule_test.go
module ssa

import cmd.compile.internal.types
import testing
import unsafe as _

//go:linkname test_schedule cmd/compile/internal/ssa.TestSchedule
export function test_schedule(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let cases: [Fun] = [c.fun("entry", bloc("entry", valu("mem0", OP_INIT_MEM, types::type_mem, 0, nil), valu("ptr", OP_CONST64, c.config.types.int64, 0xABCD, nil), valu("v", OP_CONST64, c.config.types.int64, 12, nil), valu("mem1", OP_STORE, types::type_mem, 0, c.config.types.int64, "ptr", "v", "mem0"), valu("mem2", OP_STORE, types::type_mem, 0, c.config.types.int64, "ptr", "v", "mem1"), valu("mem3", OP_STORE, types::type_mem, 0, c.config.types.int64, "ptr", "sum", "mem2"), valu("l1", OP_LOAD, c.config.types.int64, 0, nil, "ptr", "mem1"), valu("l2", OP_LOAD, c.config.types.int64, 0, nil, "ptr", "mem2"), valu("sum", OP_ADD64, c.config.types.int64, 0, nil, "l1", "l2"), goto("exit")), bloc("exit", exit("mem3")))]
    for c in cases {
        schedule(c.f)
        if not is_single_live_mem(c.f) {
            t.error("single-live-mem restriction not enforced by schedule for func:")
            print_func(c.f)
        }
    }
}

//go:linkname is_single_live_mem cmd/compile/internal/ssa.isSingleLiveMem
function is_single_live_mem(f: &Func) -> boolean {
    for b in f.blocks {
        let mutable live_mem: &Value = nil
        for v in b.values {
            for w in v.args {
                if w.type.is_memory() {
                    if live_mem == nil {
                        live_mem = w
                        continue
                    }
                    if w != live_mem {
                        return false
                    }
                }
            }
            if v.type.is_memory() {
                live_mem = v
            }
        }
    }
    return true
}

//go:linkname test_store_order cmd/compile/internal/ssa.TestStoreOrder
export function test_store_order(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let mutable fun = c.fun("entry", bloc("entry", valu("mem0", OP_INIT_MEM, types::type_mem, 0, nil), valu("a", OP_ADD64, c.config.types.int64, 0, nil, "b", "c"), valu("b", OP_LOAD, c.config.types.int64, 0, nil, "ptr", "mem1"), valu("c", OP_NEG64, c.config.types.int64, 0, nil, "b"), valu("mem1", OP_STORE, types::type_mem, 0, c.config.types.int64, "ptr", "v", "mem0"), valu("mem2", OP_STORE, types::type_mem, 0, c.config.types.int64, "ptr", "a", "mem1"), valu("ptr", OP_CONST64, c.config.types.int64, 0xABCD, nil), valu("v", OP_CONST64, c.config.types.int64, 12, nil), goto("exit")), bloc("exit", exit("mem2")))
    check_func(fun.f)
    let order = store_order(fun.f.blocks[0].values, fun.f.new_sparse_set(fun.f.num_values()), ([int32])::with_length(fun.f.num_values()))
    let mutable ai: integer = 0
    let mutable bi: integer = 0
    let mutable ci: integer = 0
    let mutable si: integer = 0
    for (i, v) in order {
        when v.id is {
            2 => {
                ai = i
            }
            3 => {
                bi = i
            }
            4 => {
                ci = i
            }
            5 => {
                si = i
            }
        }
    }
    if ai < si or bi < si or ci < si {
        t.logf("Func: %s", fun.f)
        t.errorf("store order is wrong: got %v, want v2 v3 v4 after v5", order)
    }
}

//go:linkname test_carry_chain_order cmd/compile/internal/ssa.TestCarryChainOrder
export function test_carry_chain_order(mutable t: &testing::T) {
    let mutable c = test_config_arm64(t)
    let fun = c.fun("entry", bloc("entry", valu("mem0", OP_INIT_MEM, types::type_mem, 0, nil), valu("x", OP_ARM64_MOV_DCONST, c.config.types.u_int64, 5, nil), valu("y", OP_ARM64_MOV_DCONST, c.config.types.u_int64, 6, nil), valu("z", OP_ARM64_MOV_DCONST, c.config.types.u_int64, 7, nil), valu("A1", OP_ARM64_ADD_SFLAGS, types::new_tuple(c.config.types.u_int64, types::type_flags), 0, nil, "x", "z"), valu("A1carry", OP_SELECT1, types::type_flags, 0, nil, "A1"), valu("A2", OP_ARM64_ADD_SFLAGS, types::new_tuple(c.config.types.u_int64, types::type_flags), 0, nil, "y", "z"), valu("A2carry", OP_SELECT1, types::type_flags, 0, nil, "A2"), valu("A1value", OP_SELECT0, c.config.types.u_int64, 0, nil, "A1"), valu("A1Carryvalue", OP_ARM64_AD_CZEROCARRY, c.config.types.u_int64, 0, nil, "A1carry"), valu("A2value", OP_SELECT0, c.config.types.u_int64, 0, nil, "A2"), valu("A2Carryvalue", OP_ARM64_AD_CZEROCARRY, c.config.types.u_int64, 0, nil, "A2carry"), valu("ValueSum", OP_ARM64_ADD, c.config.types.u_int64, 0, nil, "A1value", "A2value"), valu("CarrySum", OP_ARM64_ADD, c.config.types.u_int64, 0, nil, "A1Carryvalue", "A2Carryvalue"), valu("Sum", OP_ARM64_AND, c.config.types.u_int64, 0, nil, "ValueSum", "CarrySum"), goto("exit")), bloc("exit", exit("mem0")))
    check_func(fun.f)
    schedule(fun.f)
    let mutable ai: integer = 0
    let mutable bi: integer = 0
    let mutable ci: integer = 0
    let mutable di: integer = 0
    let mutable ei: integer = 0
    let mutable fi: integer = 0
    for (i, v) in fun.f.blocks[0].values {
        when {
            fun.values["A1"] == v => {
                ai = i
            }
            fun.values["A1carry"] == v => {
                bi = i
            }
            fun.values["A1Carryvalue"] == v => {
                ci = i
            }
            fun.values["A2"] == v => {
                di = i
            }
            fun.values["A2carry"] == v => {
                ei = i
            }
            fun.values["A2Carryvalue"] == v => {
                fi = i
            }
        }
    }
    if not (ai < bi and bi < ci and ci < di and di < ei and ei < fi) {
        t.logf("Func: %s", fun.f)
        t.errorf("carry chain order is wrong: got %v, want V%d after V%d after V%d after V%d after V%d after V%d,", fun.f.blocks[0], fun.values["A1"].id, fun.values["A1carry"].id, fun.values["A1Carryvalue"].id, fun.values["A2"].id, fun.values["A2carry"].id, fun.values["A2Carryvalue"].id)
    }
}
