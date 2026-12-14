// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/shift_test.go
module ssa

import cmd.compile.internal.types
import testing
import unsafe as _

//go:linkname test_shift_const_amd64 cmd/compile/internal/ssa.TestShiftConstAMD64
export function test_shift_const_amd64(t: &testing::T) {
    let c = test_config(t)
    let mutable fun = make_const_shift_func(c, 18, OP_LSH64X64, c.config.types.u_int64)
    check_opcode_counts(t, fun.f, { OP_AMD64_SHL_QCONST: 1, OP_AMD64_CMP_QCONST: 0, OP_AMD64_AND_QCONST: 0 })
    fun = make_const_shift_func(c, 66, OP_LSH64X64, c.config.types.u_int64)
    check_opcode_counts(t, fun.f, { OP_AMD64_SHL_QCONST: 0, OP_AMD64_CMP_QCONST: 0, OP_AMD64_AND_QCONST: 0 })
    fun = make_const_shift_func(c, 18, OP_RSH64_UX64, c.config.types.u_int64)
    check_opcode_counts(t, fun.f, { OP_AMD64_SHR_QCONST: 1, OP_AMD64_CMP_QCONST: 0, OP_AMD64_AND_QCONST: 0 })
    fun = make_const_shift_func(c, 66, OP_RSH64_UX64, c.config.types.u_int64)
    check_opcode_counts(t, fun.f, { OP_AMD64_SHR_QCONST: 0, OP_AMD64_CMP_QCONST: 0, OP_AMD64_AND_QCONST: 0 })
    fun = make_const_shift_func(c, 18, OP_RSH64X64, c.config.types.int64)
    check_opcode_counts(t, fun.f, { OP_AMD64_SAR_QCONST: 1, OP_AMD64_CMP_QCONST: 0 })
    fun = make_const_shift_func(c, 66, OP_RSH64X64, c.config.types.int64)
    check_opcode_counts(t, fun.f, { OP_AMD64_SAR_QCONST: 1, OP_AMD64_CMP_QCONST: 0 })
}

//go:linkname make_const_shift_func cmd/compile/internal/ssa.makeConstShiftFunc
function make_const_shift_func(mutable c: &Conf, amount: int64, op: Op, typ: &types::Type) -> Fun {
    let ptyp = c.config.types.byte_ptr
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("SP", OP_SP, c.config.types.uintptr, 0, nil), valu("argptr", OP_OFF_PTR, ptyp, 8, nil, "SP"), valu("resptr", OP_OFF_PTR, ptyp, 16, nil, "SP"), valu("load", OP_LOAD, typ, 0, nil, "argptr", "mem"), valu("c", OP_CONST64, c.config.types.u_int64, amount, nil), valu("shift", op, typ, 0, nil, "load", "c"), valu("store", OP_STORE, types::type_mem, 0, c.config.types.u_int64, "resptr", "shift", "mem"), exit("store")))
    compile(fun.f)
    return fun
}

//go:linkname test_shift_to_extension_amd64 cmd/compile/internal/ssa.TestShiftToExtensionAMD64
export function test_shift_to_extension_amd64(t: &testing::T) {
    let c = test_config(t)
    let ops = {
        OP_AMD64_SHL_QCONST: 0,
        OP_AMD64_SHL_LCONST: 0,
        OP_AMD64_SHR_QCONST: 0,
        OP_AMD64_SHR_LCONST: 0,
        OP_AMD64_SAR_QCONST: 0,
        OP_AMD64_SAR_LCONST: 0,
    }
    let tests = ([struct { amount: int64, left: Op, right: Op, typ: &types::Type }; 12]) { struct { amount: int64, left: Op, right: Op, typ: &types::Type } {
        amount: 56,
        left: OP_LSH64X64,
        right: OP_RSH64_UX64,
        typ: c.config.types.u_int64,
    }, struct { amount: int64, left: Op, right: Op, typ: &types::Type } {
        amount: 48,
        left: OP_LSH64X64,
        right: OP_RSH64_UX64,
        typ: c.config.types.u_int64,
    }, struct { amount: int64, left: Op, right: Op, typ: &types::Type } {
        amount: 32,
        left: OP_LSH64X64,
        right: OP_RSH64_UX64,
        typ: c.config.types.u_int64,
    }, struct { amount: int64, left: Op, right: Op, typ: &types::Type } {
        amount: 24,
        left: OP_LSH32X64,
        right: OP_RSH32_UX64,
        typ: c.config.types.u_int32,
    }, struct { amount: int64, left: Op, right: Op, typ: &types::Type } {
        amount: 16,
        left: OP_LSH32X64,
        right: OP_RSH32_UX64,
        typ: c.config.types.u_int32,
    }, struct { amount: int64, left: Op, right: Op, typ: &types::Type } {
        amount: 8,
        left: OP_LSH16X64,
        right: OP_RSH16_UX64,
        typ: c.config.types.u_int16,
    }, struct { amount: int64, left: Op, right: Op, typ: &types::Type } {
        amount: 56,
        left: OP_LSH64X64,
        right: OP_RSH64X64,
        typ: c.config.types.int64,
    }, struct { amount: int64, left: Op, right: Op, typ: &types::Type } {
        amount: 48,
        left: OP_LSH64X64,
        right: OP_RSH64X64,
        typ: c.config.types.int64,
    }, struct { amount: int64, left: Op, right: Op, typ: &types::Type } {
        amount: 32,
        left: OP_LSH64X64,
        right: OP_RSH64X64,
        typ: c.config.types.int64,
    }, struct { amount: int64, left: Op, right: Op, typ: &types::Type } {
        amount: 24,
        left: OP_LSH32X64,
        right: OP_RSH32X64,
        typ: c.config.types.int32,
    }, struct { amount: int64, left: Op, right: Op, typ: &types::Type } {
        amount: 16,
        left: OP_LSH32X64,
        right: OP_RSH32X64,
        typ: c.config.types.int32,
    }, struct { amount: int64, left: Op, right: Op, typ: &types::Type } {
        amount: 8,
        left: OP_LSH16X64,
        right: OP_RSH16X64,
        typ: c.config.types.int16,
    } }
    for tc in tests {
        let fun = make_shift_extension_func(c, tc.amount, tc.left, tc.right, tc.typ)
        check_opcode_counts(t, fun.f, ops)
    }
}

//go:linkname make_shift_extension_func cmd/compile/internal/ssa.makeShiftExtensionFunc
// make_shift_extension_func generates a function containing:
// (rshift (lshift (Const64 [amount])) (Const64 [amount]))
// This may be equivalent to a sign or zero extension.
function make_shift_extension_func(mutable c: &Conf, amount: int64, lshift: Op, rshift: Op, typ: &types::Type) -> Fun {
    let ptyp = c.config.types.byte_ptr
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("SP", OP_SP, c.config.types.uintptr, 0, nil), valu("argptr", OP_OFF_PTR, ptyp, 8, nil, "SP"), valu("resptr", OP_OFF_PTR, ptyp, 16, nil, "SP"), valu("load", OP_LOAD, typ, 0, nil, "argptr", "mem"), valu("c", OP_CONST64, c.config.types.u_int64, amount, nil), valu("lshift", lshift, typ, 0, nil, "load", "c"), valu("rshift", rshift, typ, 0, nil, "lshift", "c"), valu("store", OP_STORE, types::type_mem, 0, c.config.types.u_int64, "resptr", "rshift", "mem"), exit("store")))
    compile(fun.f)
    return fun
}
