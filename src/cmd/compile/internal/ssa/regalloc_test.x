// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/regalloc_test.go
module ssa

import cmd.compile.internal.types
import cmd.internal.obj.x86
import fmt
import testing
import unsafe as _

//go:linkname test_live_control_ops cmd/compile/internal/ssa.TestLiveControlOps
export function test_live_control_ops(t: &testing::T) {
    let mutable c = test_config(t)
    let f = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("x", OP_AMD64_MOV_LCONST, c.config.types.int8, 1, nil), valu("y", OP_AMD64_MOV_LCONST, c.config.types.int8, 2, nil), valu("a", OP_AMD64_TESTB, types::type_flags, 0, nil, "x", "y"), valu("b", OP_AMD64_TESTB, types::type_flags, 0, nil, "y", "x"), eq("a", "if", "exit")), bloc("if", eq("b", "plain", "exit")), bloc("plain", goto("exit")), bloc("exit", exit("mem")))
    flagalloc(f.f)
    regalloc(f.f)
    check_func_inner(f.f)
}

//go:linkname test_no_getg_load_reg cmd/compile/internal/ssa.TestNoGetgLoadReg
// Test to make sure G register is never reloaded from spill (spill of G is okay)
// See #25504
export function test_no_getg_load_reg(mutable t: &testing::T) {
    let mutable c = test_config_arm64(t)
    let f = c.fun("b1", bloc("b1", valu("v1", OP_INIT_MEM, types::type_mem, 0, nil), valu("v6", OP_ARG, c.config.types.int64, 0, c.temp(c.config.types.int64)), valu("v8", OP_GET_G, c.config.types.int64.ptr_to(), 0, nil, "v1"), valu("v11", OP_ARM64_CM_PCONST, types::type_flags, 0, nil, "v6"), eq("v11", "b2", "b4")), bloc("b4", goto("b3")), bloc("b3", valu("v14", OP_PHI, types::type_mem, 0, nil, "v1", "v12"), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), valu("v16", OP_ARM64_MOV_DSTORE, types::type_mem, 0, nil, "v8", "sb", "v14"), exit("v16")), bloc("b2", valu("v12", OP_ARM64_CAL_LSTATIC, types::type_mem, 0, aux_call_l_sym("_"), "v1"), goto("b3")))
    regalloc(f.f)
    check_func_inner(f.f)
    let r = f.f.reg_alloc
    for b in f.blocks.values() {
        for v in b.values {
            if v.op == OP_LOAD_REG and r[v.id].string() == "g" {
                t.errorf("Saw OpLoadReg targeting g register: %s", v.long_string())
            }
        }
    }
}

//go:linkname test_spill_with_loop cmd/compile/internal/ssa.TestSpillWithLoop
// Test to make sure we don't push spills into loops.
// See issue #19595.
export function test_spill_with_loop(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let f = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("ptr", OP_ARG, c.config.types.int64.ptr_to(), 0, c.temp(c.config.types.int64)), valu("cond", OP_ARG, c.config.types.bool, 0, c.temp(c.config.types.bool)), valu("ld", OP_AMD64_MOV_QLOAD, c.config.types.int64, 0, nil, "ptr", "mem"), goto("loop")), bloc("loop", valu("memphi", OP_PHI, types::type_mem, 0, nil, "mem", "call"), valu("call", OP_AMD64_CAL_LSTATIC, types::type_mem, 0, aux_call_l_sym("_"), "memphi"), valu("test", OP_AMD64_CMP_BCONST, types::type_flags, 0, nil, "cond"), eq("test", "next", "exit")), bloc("next", goto("loop")), bloc("exit", valu("store", OP_AMD64_MOV_QSTORE, types::type_mem, 0, nil, "ptr", "ld", "call"), exit("store")))
    regalloc(f.f)
    check_func_inner(f.f)
    for v in f.blocks["loop"].values {
        if v.op == OP_STORE_REG {
            t.errorf("spill inside loop %s", v.long_string())
        }
    }
}

//go:linkname test_spill_move1 cmd/compile/internal/ssa.TestSpillMove1
export function test_spill_move1(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let f = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("x", OP_ARG, c.config.types.int64, 0, c.temp(c.config.types.int64)), valu("p", OP_ARG, c.config.types.int64.ptr_to(), 0, c.temp(c.config.types.int64.ptr_to())), valu("a", OP_AMD64_TESTQ, types::type_flags, 0, nil, "x", "x"), goto("loop1")), bloc("loop1", valu("y", OP_AMD64_MULQ, c.config.types.int64, 0, nil, "x", "x"), eq("a", "loop2", "exit1")), bloc("loop2", eq("a", "loop1", "exit2")), bloc("exit1", valu("mem2", OP_AMD64_MOV_QSTORE, types::type_mem, 0, nil, "p", "y", "mem"), valu("mem3", OP_AMD64_CAL_LSTATIC, types::type_mem, 0, aux_call_l_sym("_"), "mem2"), exit("mem3")), bloc("exit2", valu("mem4", OP_AMD64_CAL_LSTATIC, types::type_mem, 0, aux_call_l_sym("_"), "mem"), valu("mem5", OP_AMD64_MOV_QSTORE, types::type_mem, 0, nil, "p", "y", "mem4"), exit("mem5")))
    flagalloc(f.f)
    regalloc(f.f)
    check_func_inner(f.f)
    if num_spills(f.blocks["loop1"]) != 0 {
        t.errorf("spill present from loop1")
    }
    if num_spills(f.blocks["loop2"]) != 0 {
        t.errorf("spill present in loop2")
    }
    if num_spills(f.blocks["exit1"]) != 0 {
        t.errorf("spill present in exit1")
    }
    if num_spills(f.blocks["exit2"]) != 1 {
        t.errorf("spill missing in exit2")
    }
}

//go:linkname test_spill_move2 cmd/compile/internal/ssa.TestSpillMove2
export function test_spill_move2(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let f = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("x", OP_ARG, c.config.types.int64, 0, c.temp(c.config.types.int64)), valu("p", OP_ARG, c.config.types.int64.ptr_to(), 0, c.temp(c.config.types.int64.ptr_to())), valu("a", OP_AMD64_TESTQ, types::type_flags, 0, nil, "x", "x"), goto("loop1")), bloc("loop1", valu("y", OP_AMD64_MULQ, c.config.types.int64, 0, nil, "x", "x"), eq("a", "loop2", "exit1")), bloc("loop2", eq("a", "loop1", "exit2")), bloc("exit1", valu("mem2", OP_AMD64_CAL_LSTATIC, types::type_mem, 0, aux_call_l_sym("_"), "mem"), valu("mem3", OP_AMD64_MOV_QSTORE, types::type_mem, 0, nil, "p", "y", "mem2"), exit("mem3")), bloc("exit2", valu("mem4", OP_AMD64_CAL_LSTATIC, types::type_mem, 0, aux_call_l_sym("_"), "mem"), valu("mem5", OP_AMD64_MOV_QSTORE, types::type_mem, 0, nil, "p", "y", "mem4"), exit("mem5")))
    flagalloc(f.f)
    regalloc(f.f)
    check_func_inner(f.f)
    if num_spills(f.blocks["loop1"]) != 1 {
        t.errorf("spill missing from loop1")
    }
    if num_spills(f.blocks["loop2"]) != 0 {
        t.errorf("spill present in loop2")
    }
    if num_spills(f.blocks["exit1"]) != 0 {
        t.errorf("spill present in exit1")
    }
    if num_spills(f.blocks["exit2"]) != 0 {
        t.errorf("spill present in exit2")
    }
}

//go:linkname test_clobbers_arg0 cmd/compile/internal/ssa.TestClobbersArg0
export function test_clobbers_arg0(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let mutable f = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("ptr", OP_ARG, c.config.types.int64.ptr_to(), 0, c.temp(c.config.types.int64.ptr_to())), valu("dst", OP_ARG, c.config.types.int64.ptr_to().ptr_to(), 0, c.temp(c.config.types.int64.ptr_to().ptr_to())), valu("zero", OP_AMD64_LOWERED_ZERO_LOOP, types::type_mem, 256, nil, "ptr", "mem"), valu("store", OP_AMD64_MOV_QSTORE, types::type_mem, 0, nil, "dst", "ptr", "zero"), exit("store")))
    flagalloc(f.f)
    regalloc(f.f)
    check_func_inner(f.f)
    {
        let n = num_copies(f.blocks["entry"])
        if n != 1 {
            fmt::printf("%s\n", f.f.string())
            t.errorf("got %d copies, want 1", n)
        }
    }
}

//go:linkname test_clobbers_arg1 cmd/compile/internal/ssa.TestClobbersArg1
export function test_clobbers_arg1(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let mutable f = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("src", OP_ARG, c.config.types.int64.ptr_to(), 0, c.temp(c.config.types.int64.ptr_to())), valu("dst", OP_ARG, c.config.types.int64.ptr_to(), 0, c.temp(c.config.types.int64.ptr_to())), valu("use1", OP_ARG, c.config.types.int64.ptr_to().ptr_to(), 0, c.temp(c.config.types.int64.ptr_to().ptr_to())), valu("use2", OP_ARG, c.config.types.int64.ptr_to().ptr_to(), 0, c.temp(c.config.types.int64.ptr_to().ptr_to())), valu("move", OP_AMD64_LOWERED_MOVE_LOOP, types::type_mem, 256, nil, "dst", "src", "mem"), valu("store1", OP_AMD64_MOV_QSTORE, types::type_mem, 0, nil, "use1", "src", "move"), valu("store2", OP_AMD64_MOV_QSTORE, types::type_mem, 0, nil, "use2", "dst", "store1"), exit("store2")))
    flagalloc(f.f)
    regalloc(f.f)
    check_func_inner(f.f)
    {
        let n = num_copies(f.blocks["entry"])
        if n != 2 {
            fmt::printf("%s\n", f.f.string())
            t.errorf("got %d copies, want 2", n)
        }
    }
}

//go:linkname test_no_rematerialize_dead_constant cmd/compile/internal/ssa.TestNoRematerializeDeadConstant
export function test_no_rematerialize_dead_constant(mutable t: &testing::T) {
    let mutable c = test_config_arm64(t)
    let f = c.fun("b1", bloc("b1", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("addr", OP_ARG, c.config.types.int32.ptr_to(), 0, c.temp(c.config.types.int32.ptr_to())), valu("const", OP_ARM64_MOV_DCONST, c.config.types.int32, -1, nil), valu("cmp", OP_ARM64_CM_PCONST, types::type_flags, 0, nil, "const"), goto("b2")), bloc("b2", valu("phi_mem", OP_PHI, types::type_mem, 0, nil, "mem", "callmem"), eq("cmp", "b6", "b3")), bloc("b3", valu("call", OP_ARM64_CAL_LSTATIC, types::type_mem, 0, aux_call_l_sym("_"), "phi_mem"), valu("callmem", OP_SELECT_N, types::type_mem, 0, nil, "call"), eq("cmp", "b5", "b4")), bloc("b4", goto("b2")), bloc("b5", valu("user", OP_AMD64_MOV_QSTORE, types::type_mem, 0, nil, "addr", "const", "callmem"), exit("user")), bloc("b6", exit("phi_mem")))
    regalloc(f.f)
    check_func_inner(f.f)
    for v in f.blocks["b4"].values {
        if v.op == OP_ARM64_MOV_DCONST and v.aux_int == -1 {
            t.errorf("constant -1 rematerialized in loop block b4: %s", v.long_string())
        }
    }
}

//go:linkname num_spills cmd/compile/internal/ssa.numSpills
function num_spills(b: &Block) -> integer {
    return num_ops(b, OP_STORE_REG)
}

//go:linkname num_copies cmd/compile/internal/ssa.numCopies
function num_copies(b: &Block) -> integer {
    return num_ops(b, OP_COPY)
}

//go:linkname num_ops cmd/compile/internal/ssa.numOps
function num_ops(b: &Block, op: Op) -> integer {
    let mutable n = 0
    for v in b.values {
        if v.op == op {
            n += 1
        }
    }
    return n
}

//go:linkname test_rematerializeable_reg_compatible cmd/compile/internal/ssa.TestRematerializeableRegCompatible
export function test_rematerializeable_reg_compatible(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let f = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("x", OP_AMD64_MOV_LCONST, c.config.types.int32, 1, nil), valu("a", OP_AMD64_POR, c.config.types.float32, 0, nil, "x", "x"), valu("res", OP_MAKE_RESULT, types::new_results([c.config.types.float32, types::type_mem]), 0, nil, "a", "mem"), ret("res")))
    regalloc(f.f)
    check_func_inner(f.f)
    let mutable move_found = false
    for v in f.f.blocks[0].values {
        if v.op == OP_COPY and x86::REG_X0 <= v.reg() and v.reg() <= x86::REG_X31 {
            move_found = true
        }
    }
    if not move_found {
        t.errorf("Expects an Copy to be issued, but got: %+v", f.f)
    }
}

//go:linkname test_preload cmd/compile/internal/ssa.TestPreload
export function test_preload(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let mutable f = c.fun("entry", bloc("entry", valu("ptr", OP_ARG_INT_REG, c.config.types.int8.ptr_to(), 0, &AuxNameOffset { name: c.temp(c.config.types.int8.ptr_to()), offset: 0 }), valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("x0", OP_AMD64_MOV_BLOAD, c.config.types.int8, 0, nil, "ptr", "mem"), valu("x1", OP_AMD64_MOV_BLOAD, c.config.types.int8, 1, nil, "ptr", "mem"), valu("x2", OP_AMD64_MOV_BLOAD, c.config.types.int8, 2, nil, "ptr", "mem"), valu("x3", OP_AMD64_MOV_BLOAD, c.config.types.int8, 3, nil, "ptr", "mem"), valu("x4", OP_AMD64_MOV_BLOAD, c.config.types.int8, 4, nil, "ptr", "mem"), valu("x5", OP_AMD64_MOV_BLOAD, c.config.types.int8, 5, nil, "ptr", "mem"), valu("x6", OP_AMD64_MOV_BLOAD, c.config.types.int8, 6, nil, "ptr", "mem"), valu("x7", OP_AMD64_MOV_BLOAD, c.config.types.int8, 7, nil, "ptr", "mem"), valu("x8", OP_AMD64_MOV_BLOAD, c.config.types.int8, 8, nil, "ptr", "mem"), valu("x9", OP_AMD64_MOV_BLOAD, c.config.types.int8, 9, nil, "ptr", "mem"), valu("x10", OP_AMD64_MOV_BLOAD, c.config.types.int8, 10, nil, "ptr", "mem"), valu("x11", OP_AMD64_MOV_BLOAD, c.config.types.int8, 11, nil, "ptr", "mem"), valu("init", OP_AMD64_MOV_QCONST, c.config.types.int64, 0, nil), goto("loopHead")), bloc("loopHead", valu("phi", OP_PHI, c.config.types.int64, 0, nil, "init", "next"), valu("test", OP_AMD64_CMP_QCONST, types::type_flags, 10, nil, "phi"), lt("test", "loopBody", "exit")), bloc("loopBody", valu("next", OP_AMD64_ADD_QCONST, c.config.types.int64, 1, nil, "phi"), goto("loopHead")), bloc("exit", valu("m0", OP_AMD64_MOV_BSTORE, types::type_mem, 0, nil, "ptr", "x0", "mem"), valu("m1", OP_AMD64_MOV_BSTORE, types::type_mem, 1, nil, "ptr", "x1", "m0"), valu("m2", OP_AMD64_MOV_BSTORE, types::type_mem, 2, nil, "ptr", "x2", "m1"), valu("m3", OP_AMD64_MOV_BSTORE, types::type_mem, 3, nil, "ptr", "x3", "m2"), valu("m4", OP_AMD64_MOV_BSTORE, types::type_mem, 4, nil, "ptr", "x4", "m3"), valu("m5", OP_AMD64_MOV_BSTORE, types::type_mem, 5, nil, "ptr", "x5", "m4"), valu("m6", OP_AMD64_MOV_BSTORE, types::type_mem, 6, nil, "ptr", "x6", "m5"), valu("m7", OP_AMD64_MOV_BSTORE, types::type_mem, 7, nil, "ptr", "x7", "m6"), valu("m8", OP_AMD64_MOV_BSTORE, types::type_mem, 8, nil, "ptr", "x8", "m7"), valu("m9", OP_AMD64_MOV_BSTORE, types::type_mem, 9, nil, "ptr", "x9", "m8"), valu("m10", OP_AMD64_MOV_BSTORE, types::type_mem, 10, nil, "ptr", "x10", "m9"), valu("m11", OP_AMD64_MOV_BSTORE, types::type_mem, 11, nil, "ptr", "x11", "m10"), ret("m11")))
    f.f.blocks[1].likely = BRANCH_LIKELY
    regalloc(f.f)
    check_func_inner(f.f)
    let v = f.values["phi"]
    let loc = f.f.reg_alloc[v.id]
    {
        let (_, ok) = try_as<&Register>(loc)
        if not ok {
            t.errorf("Expects to use a register for phi, but got: %s\n%v", loc, f.f)
        }
    }
}

//go:linkname test_start_regs_drop cmd/compile/internal/ssa.TestStartRegsDrop
// test_start_regs_drop tests dropping physical register bits from startRegs preventing
// unnecessary OpLoadReg on edges, such as edge right->merge in this example.
// entry -> left (no pressure)  -> merge (startRegs updated) -> exit
// -> right (pressure)   ->
export function test_start_regs_drop(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let f = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("ptr", OP_ARG, c.config.types.int64.ptr_to(), 0, c.temp(c.config.types.int64)), valu("u0", OP_AMD64_MOV_QLOAD, c.config.types.int64, 100, nil, "ptr", "mem"), valu("u1", OP_AMD64_MOV_QLOAD, c.config.types.int64, 108, nil, "ptr", "mem"), valu("u2", OP_AMD64_MOV_QLOAD, c.config.types.int64, 116, nil, "ptr", "mem"), valu("u3", OP_AMD64_MOV_QLOAD, c.config.types.int64, 124, nil, "ptr", "mem"), valu("u4", OP_AMD64_MOV_QLOAD, c.config.types.int64, 132, nil, "ptr", "mem"), valu("u5", OP_AMD64_MOV_QLOAD, c.config.types.int64, 140, nil, "ptr", "mem"), valu("u6", OP_AMD64_MOV_QLOAD, c.config.types.int64, 148, nil, "ptr", "mem"), valu("u7", OP_AMD64_MOV_QLOAD, c.config.types.int64, 156, nil, "ptr", "mem"), valu("v0", OP_AMD64_MOV_QLOAD, c.config.types.int64, 0, nil, "ptr", "mem"), valu("cond", OP_AMD64_MOV_LCONST, c.config.types.int32, 1, nil), valu("test", OP_AMD64_TESTL, types::type_flags, 0, nil, "cond", "cond"), eq("test", "left", "right")), bloc("left", goto("merge")), bloc("right", valu("r0", OP_AMD64_MOV_QLOAD, c.config.types.int64, 200, nil, "ptr", "mem"), valu("r1", OP_AMD64_MOV_QLOAD, c.config.types.int64, 208, nil, "ptr", "mem"), valu("r2", OP_AMD64_MOV_QLOAD, c.config.types.int64, 216, nil, "ptr", "mem"), valu("r3", OP_AMD64_MOV_QLOAD, c.config.types.int64, 224, nil, "ptr", "mem"), valu("r4", OP_AMD64_MOV_QLOAD, c.config.types.int64, 232, nil, "ptr", "mem"), valu("r5", OP_AMD64_MOV_QLOAD, c.config.types.int64, 240, nil, "ptr", "mem"), valu("r6", OP_AMD64_MOV_QLOAD, c.config.types.int64, 248, nil, "ptr", "mem"), valu("r7", OP_AMD64_MOV_QLOAD, c.config.types.int64, 256, nil, "ptr", "mem"), valu("r8", OP_AMD64_MOV_QLOAD, c.config.types.int64, 264, nil, "ptr", "mem"), valu("r9", OP_AMD64_MOV_QLOAD, c.config.types.int64, 272, nil, "ptr", "mem"), valu("r10", OP_AMD64_MOV_QLOAD, c.config.types.int64, 280, nil, "ptr", "mem"), valu("r11", OP_AMD64_MOV_QLOAD, c.config.types.int64, 288, nil, "ptr", "mem"), valu("r12", OP_AMD64_MOV_QLOAD, c.config.types.int64, 296, nil, "ptr", "mem"), valu("r13", OP_AMD64_MOV_QLOAD, c.config.types.int64, 304, nil, "ptr", "mem"), valu("r14", OP_AMD64_MOV_QLOAD, c.config.types.int64, 312, nil, "ptr", "mem"), valu("r15", OP_AMD64_MOV_QLOAD, c.config.types.int64, 320, nil, "ptr", "mem"), valu("sum0", OP_AMD64_ADDQ, c.config.types.int64, 0, nil, "r0", "r1"), valu("sum1", OP_AMD64_ADDQ, c.config.types.int64, 0, nil, "r2", "r3"), valu("sum2", OP_AMD64_ADDQ, c.config.types.int64, 0, nil, "r4", "r5"), valu("sum3", OP_AMD64_ADDQ, c.config.types.int64, 0, nil, "r6", "r7"), valu("sum4", OP_AMD64_ADDQ, c.config.types.int64, 0, nil, "r8", "r9"), valu("sum5", OP_AMD64_ADDQ, c.config.types.int64, 0, nil, "r10", "r11"), valu("sum6", OP_AMD64_ADDQ, c.config.types.int64, 0, nil, "r12", "r13"), valu("sum7", OP_AMD64_ADDQ, c.config.types.int64, 0, nil, "r14", "r15"), valu("store0", OP_AMD64_MOV_QSTORE, types::type_mem, 400, nil, "ptr", "sum0", "mem"), valu("store1", OP_AMD64_MOV_QSTORE, types::type_mem, 408, nil, "ptr", "sum1", "store0"), valu("store2", OP_AMD64_MOV_QSTORE, types::type_mem, 416, nil, "ptr", "sum2", "store1"), valu("store3", OP_AMD64_MOV_QSTORE, types::type_mem, 424, nil, "ptr", "sum3", "store2"), valu("store4", OP_AMD64_MOV_QSTORE, types::type_mem, 432, nil, "ptr", "sum4", "store3"), valu("store5", OP_AMD64_MOV_QSTORE, types::type_mem, 440, nil, "ptr", "sum5", "store4"), valu("store6", OP_AMD64_MOV_QSTORE, types::type_mem, 448, nil, "ptr", "sum6", "store5"), valu("store7", OP_AMD64_MOV_QSTORE, types::type_mem, 456, nil, "ptr", "sum7", "store6"), goto("merge")), bloc("merge", valu("p0", OP_PHI, c.config.types.int64, 0, nil, "v0", "v0"), valu("n0", OP_AMD64_MOV_QLOAD, c.config.types.int64, 500, nil, "ptr", "mem"), valu("n1", OP_AMD64_MOV_QLOAD, c.config.types.int64, 508, nil, "ptr", "mem"), valu("n2", OP_AMD64_MOV_QLOAD, c.config.types.int64, 516, nil, "ptr", "mem"), valu("n3", OP_AMD64_MOV_QLOAD, c.config.types.int64, 524, nil, "ptr", "mem"), valu("n4", OP_AMD64_MOV_QLOAD, c.config.types.int64, 532, nil, "ptr", "mem"), valu("n5", OP_AMD64_MOV_QLOAD, c.config.types.int64, 540, nil, "ptr", "mem"), valu("n6", OP_AMD64_MOV_QLOAD, c.config.types.int64, 548, nil, "ptr", "mem"), valu("n7", OP_AMD64_MOV_QLOAD, c.config.types.int64, 556, nil, "ptr", "mem"), valu("n8", OP_AMD64_MOV_QLOAD, c.config.types.int64, 564, nil, "ptr", "mem"), valu("n9", OP_AMD64_MOV_QLOAD, c.config.types.int64, 572, nil, "ptr", "mem"), valu("n10", OP_AMD64_MOV_QLOAD, c.config.types.int64, 580, nil, "ptr", "mem"), valu("n11", OP_AMD64_MOV_QLOAD, c.config.types.int64, 588, nil, "ptr", "mem"), valu("n12", OP_AMD64_MOV_QLOAD, c.config.types.int64, 596, nil, "ptr", "mem"), valu("n13", OP_AMD64_MOV_QLOAD, c.config.types.int64, 604, nil, "ptr", "mem"), valu("a0", OP_AMD64_ADDQ, c.config.types.int64, 0, nil, "n0", "n1"), valu("a1", OP_AMD64_ADDQ, c.config.types.int64, 0, nil, "n2", "n3"), valu("a2", OP_AMD64_ADDQ, c.config.types.int64, 0, nil, "n4", "n5"), valu("a3", OP_AMD64_ADDQ, c.config.types.int64, 0, nil, "n6", "n7"), valu("a4", OP_AMD64_ADDQ, c.config.types.int64, 0, nil, "n8", "n9"), valu("a5", OP_AMD64_ADDQ, c.config.types.int64, 0, nil, "n10", "n11"), valu("a6", OP_AMD64_ADDQ, c.config.types.int64, 0, nil, "n12", "n13"), valu("s0", OP_AMD64_MOV_QSTORE, types::type_mem, 0, nil, "ptr", "a0", "mem"), valu("s1", OP_AMD64_MOV_QSTORE, types::type_mem, 8, nil, "ptr", "a1", "s0"), valu("s2", OP_AMD64_MOV_QSTORE, types::type_mem, 16, nil, "ptr", "a2", "s1"), valu("s3", OP_AMD64_MOV_QSTORE, types::type_mem, 24, nil, "ptr", "a3", "s2"), valu("s4", OP_AMD64_MOV_QSTORE, types::type_mem, 32, nil, "ptr", "a4", "s3"), valu("s5", OP_AMD64_MOV_QSTORE, types::type_mem, 40, nil, "ptr", "a5", "s4"), valu("s6", OP_AMD64_MOV_QSTORE, types::type_mem, 48, nil, "ptr", "a6", "s5"), valu("t0", OP_AMD64_MOV_QSTORE, types::type_mem, 100, nil, "ptr", "u0", "s6"), valu("t1", OP_AMD64_MOV_QSTORE, types::type_mem, 108, nil, "ptr", "u1", "t0"), valu("t2", OP_AMD64_MOV_QSTORE, types::type_mem, 116, nil, "ptr", "u2", "t1"), valu("t3", OP_AMD64_MOV_QSTORE, types::type_mem, 124, nil, "ptr", "u3", "t2"), valu("t4", OP_AMD64_MOV_QSTORE, types::type_mem, 132, nil, "ptr", "u4", "t3"), valu("t5", OP_AMD64_MOV_QSTORE, types::type_mem, 140, nil, "ptr", "u5", "t4"), valu("t6", OP_AMD64_MOV_QSTORE, types::type_mem, 148, nil, "ptr", "u6", "t5"), valu("t7", OP_AMD64_MOV_QSTORE, types::type_mem, 156, nil, "ptr", "u7", "t6"), exit("t7")))
    regalloc(f.f)
    check_func_inner(f.f)
    let left_load_count = num_ops(f.blocks["left"], OP_LOAD_REG)
    let right_load_count = num_ops(f.blocks["right"], OP_LOAD_REG)
    t.logf("OpLoadReg count in left: %d, right: %d", left_load_count, right_load_count)
    if right_load_count > 8 {
        t.errorf("expected <= 8 OpLoadReg in right block (got %d)", right_load_count)
    }
}
