// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/compile/internal/ssa/branchelim_test.x
module ssa

import cmd.compile.internal.types
import testing
import unsafe as _

//x:linkname test_branch_elim_if cmd/compile/internal/ssa.TestBranchElimIf
// Test that a trivial 'if' is eliminated
export function test_branch_elim_if(mutable t: &testing::T) {
    let test_data: [struct { arch: string, int_type: string, ok: boolean }] = [struct { arch: string, int_type: string, ok: boolean } { arch: "arm64", int_type: "int32", ok: true }, struct { arch: string, int_type: string, ok: boolean } { arch: "amd64", int_type: "int32", ok: true }, struct { arch: string, int_type: string, ok: boolean } { arch: "amd64", int_type: "int8", ok: false }]
    for data in test_data {
        t.run(data.arch + "/" + data.int_type, function(mutable t: &testing::T) {
            let mutable c = test_config_arch(t, data.arch)
            let mutable bool_type = c.config.types.bool
            let mutable int_type: &types::Type = nil
            when data.int_type is {
                "int32" => {
                    int_type = c.config.types.int32
                }
                "int8" => {
                    int_type = c.config.types.int8
                }
                _ => {
                    t.fatal("invalid integer type:", data.int_type)
                }
            }
            let fun = c.fun("entry", bloc("entry", valu("start", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), valu("const1", OP_CONST32, int_type, 1, nil), valu("const2", OP_CONST32, int_type, 2, nil), valu("addr", OP_ADDR, bool_type.ptr_to(), 0, nil, "sb"), valu("cond", OP_LOAD, bool_type, 0, nil, "addr", "start"), if_cond("cond", "b2", "b3")), bloc("b2", goto("b3")), bloc("b3", valu("phi", OP_PHI, int_type, 0, nil, "const1", "const2"), valu("retstore", OP_STORE, types::type_mem, 0, nil, "phi", "sb", "start"), exit("retstore")))
            check_func(fun.f)
            branchelim(fun.f)
            check_func(fun.f)
            deadcode(fun.f)
            check_func(fun.f)
            if data.ok {
                if fun.f.blocks.length() != 1 {
                    t.fatalf("expected 1 block after branchelim and deadcode; found %d", fun.f.blocks.length())
                }
                if fun.values["phi"].op != OP_COND_SELECT {
                    t.fatalf("expected phi op to be CondSelect; found op %s", fun.values["phi"].op)
                }
                if fun.values["phi"].args[2] != fun.values["cond"] {
                    t.errorf("expected CondSelect condition to be %s; found %s", fun.values["cond"], fun.values["phi"].args[2])
                }
                if fun.blocks["entry"].kind != BLOCK_EXIT {
                    t.errorf("expected entry to be BlockExit; found kind %s", fun.blocks["entry"].kind.string())
                }
            } else {
                if fun.f.blocks.length() != 3 {
                    t.fatalf("expected 3 block after branchelim and deadcode; found %d", fun.f.blocks.length())
                }
            }
        })
    }
}

//x:linkname test_branch_elim_if_else cmd/compile/internal/ssa.TestBranchElimIfElse
// Test that a trivial if/else is eliminated
export function test_branch_elim_if_else(mutable t: &testing::T) {
    for arch in (([string]) { "arm64", "amd64" }) {
        t.run(arch, function(mutable t: &testing::T) {
            let mutable c = test_config_arch(t, arch)
            let mutable bool_type = c.config.types.bool
            let int_type = c.config.types.int32
            let fun = c.fun("entry", bloc("entry", valu("start", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), valu("const1", OP_CONST32, int_type, 1, nil), valu("const2", OP_CONST32, int_type, 2, nil), valu("addr", OP_ADDR, bool_type.ptr_to(), 0, nil, "sb"), valu("cond", OP_LOAD, bool_type, 0, nil, "addr", "start"), if_cond("cond", "b2", "b3")), bloc("b2", goto("b4")), bloc("b3", goto("b4")), bloc("b4", valu("phi", OP_PHI, int_type, 0, nil, "const1", "const2"), valu("retstore", OP_STORE, types::type_mem, 0, nil, "phi", "sb", "start"), exit("retstore")))
            check_func(fun.f)
            branchelim(fun.f)
            check_func(fun.f)
            deadcode(fun.f)
            check_func(fun.f)
            if fun.f.blocks.length() != 1 {
                t.fatalf("expected 1 block after branchelim; found %d", fun.f.blocks.length())
            }
            if fun.values["phi"].op != OP_COND_SELECT {
                t.fatalf("expected phi op to be CondSelect; found op %s", fun.values["phi"].op)
            }
            if fun.values["phi"].args[2] != fun.values["cond"] {
                t.errorf("expected CondSelect condition to be %s; found %s", fun.values["cond"], fun.values["phi"].args[2])
            }
            if fun.blocks["entry"].kind != BLOCK_EXIT {
                t.errorf("expected entry to be BlockExit; found kind %s", fun.blocks["entry"].kind.string())
            }
        })
    }
}

//x:linkname test_no_branch_elim_loop cmd/compile/internal/ssa.TestNoBranchElimLoop
// Test that an if/else CFG that loops back
// into itself does *not* get eliminated.
export function test_no_branch_elim_loop(mutable t: &testing::T) {
    for arch in (([string]) { "arm64", "amd64" }) {
        t.run(arch, function(mutable t: &testing::T) {
            let mutable c = test_config_arch(t, arch)
            let mutable bool_type = c.config.types.bool
            let int_type = c.config.types.int32
            let fun = c.fun("entry", bloc("entry", valu("start", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), valu("const2", OP_CONST32, int_type, 2, nil), valu("const3", OP_CONST32, int_type, 3, nil), goto("b5")), bloc("b2", valu("addr", OP_ADDR, bool_type.ptr_to(), 0, nil, "sb"), valu("cond", OP_LOAD, bool_type, 0, nil, "addr", "start"), valu("phi", OP_PHI, int_type, 0, nil, "const2", "const3"), if_cond("cond", "b3", "b4")), bloc("b3", goto("b2")), bloc("b4", goto("b2")), bloc("b5", exit("start")))
            check_func(fun.f)
            branchelim(fun.f)
            check_func(fun.f)
            if fun.f.blocks.length() != 5 {
                t.errorf("expected 5 block after branchelim; found %d", fun.f.blocks.length())
            }
            if fun.values["phi"].op != OP_PHI {
                t.errorf("expected phi op to be CondSelect; found op %s", fun.values["phi"].op)
            }
        })
    }
}
