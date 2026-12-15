// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/compile/internal/test/abiutils_test.x
module test

import bufio
import cmd.compile.internal.abi
import cmd.compile.internal.base
import cmd.compile.internal.ssagen
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.obj.x86
import cmd.internal.src
import fmt
import os
import testing

// AMD64 registers available:
// - integer: RAX, RBX, RCX, RDI, RSI, R8, R9, r10, R11
// - floating point: X0 - X14
let mutable config_amd64 = abi::new_abi_config(9, 15, 0, 1)

export function test_main(mutable m: &testing::M) {
    ssagen::arch.link_arch = &x86::linkamd64
    ssagen::arch.regsp = x86::REGSP
    ssagen::arch.maxwidth = 1 << 50
    types::max_width = ssagen::arch.maxwidth
    base::ctxt = obj::linknew(ssagen::arch.link_arch)
    base::ctxt.diag_func = base::errorf
    base::ctxt.diag_flush = base::flush_errors
    base::ctxt.bso = bufio::new_writer(os::stdout)
    types::local_pkg = types::new_pkg("p", "local")
    types::local_pkg.prefix = "p"
    types::ptr_size = ssagen::arch.link_arch.arch.ptr_size
    types::reg_size = ssagen::arch.link_arch.arch.reg_size
    typecheck::init_universe()
    os::exit(m.run())
}

export function test_abi_utils_basic1(t: &testing::T) {
    let i32 = types::types[types::TINT32]
    let ft = mk_func_type(nil, [i32], [i32])
    let exp = make_expected_dump("\n        IN 0: R{ I0 } spilloffset: 0 typ: int32\n        OUT 0: R{ I0 } spilloffset: -1 typ: int32\n        offsetToSpillArea: 0 spillAreaSize: 8\n")
    abitest(t, ft, exp)
}

export function test_abi_utils_basic2(t: &testing::T) {
    let i8 = types::types[types::TINT8]
    let i16 = types::types[types::TINT16]
    let i32 = types::types[types::TINT32]
    let i64 = types::types[types::TINT64]
    let f32 = types::types[types::TFLOAT32]
    let f64 = types::types[types::TFLOAT64]
    let c64 = types::types[types::TCOMPLEX64]
    let c128 = types::types[types::TCOMPLEX128]
    let ft = mk_func_type(nil, [
        i8, i16, i32, i64, f32, f32, f64, f64, i8, i16, i32, i64, f32, f32, f64, f64, c128, c128,
        c128, c128, c64, i8, i16, i32, i64, i8, i16, i32, i64
    ], [i32, f64, f64])
    let exp = make_expected_dump("\n        IN 0: R{ I0 } spilloffset: 0 typ: int8\n        IN 1: R{ I1 } spilloffset: 2 typ: int16\n        IN 2: R{ I2 } spilloffset: 4 typ: int32\n        IN 3: R{ I3 } spilloffset: 8 typ: int64\n        IN 4: R{ F0 } spilloffset: 16 typ: float32\n        IN 5: R{ F1 } spilloffset: 20 typ: float32\n        IN 6: R{ F2 } spilloffset: 24 typ: float64\n        IN 7: R{ F3 } spilloffset: 32 typ: float64\n        IN 8: R{ I4 } spilloffset: 40 typ: int8\n        IN 9: R{ I5 } spilloffset: 42 typ: int16\n        IN 10: R{ I6 } spilloffset: 44 typ: int32\n        IN 11: R{ I7 } spilloffset: 48 typ: int64\n        IN 12: R{ F4 } spilloffset: 56 typ: float32\n        IN 13: R{ F5 } spilloffset: 60 typ: float32\n        IN 14: R{ F6 } spilloffset: 64 typ: float64\n        IN 15: R{ F7 } spilloffset: 72 typ: float64\n        IN 16: R{ F8 F9 } spilloffset: 80 typ: complex128\n        IN 17: R{ F10 F11 } spilloffset: 96 typ: complex128\n        IN 18: R{ F12 F13 } spilloffset: 112 typ: complex128\n        IN 19: R{ } offset: 0 typ: complex128\n        IN 20: R{ } offset: 16 typ: complex64\n        IN 21: R{ I8 } spilloffset: 128 typ: int8\n        IN 22: R{ } offset: 24 typ: int16\n        IN 23: R{ } offset: 28 typ: int32\n        IN 24: R{ } offset: 32 typ: int64\n        IN 25: R{ } offset: 40 typ: int8\n        IN 26: R{ } offset: 42 typ: int16\n        IN 27: R{ } offset: 44 typ: int32\n        IN 28: R{ } offset: 48 typ: int64\n        OUT 0: R{ I0 } spilloffset: -1 typ: int32\n        OUT 1: R{ F0 } spilloffset: -1 typ: float64\n        OUT 2: R{ F1 } spilloffset: -1 typ: float64\n        offsetToSpillArea: 56 spillAreaSize: 136\n")
    abitest(t, ft, exp)
}

export function test_abi_utils_arrays(t: &testing::T) {
    let i32 = types::types[types::TINT32]
    let ae = types::new_array(i32, 0)
    let a1 = types::new_array(i32, 1)
    let a2 = types::new_array(i32, 2)
    let aa1 = types::new_array(a1, 1)
    let ft = mk_func_type(nil, [a1, ae, aa1, a2], [a2, a1, ae, aa1])
    let exp = make_expected_dump("\n        IN 0: R{ I0 } spilloffset: 0 typ: [1]int32\n        IN 1: R{ } offset: 0 typ: [0]int32\n        IN 2: R{ I1 } spilloffset: 4 typ: [1][1]int32\n        IN 3: R{ } offset: 0 typ: [2]int32\n        OUT 0: R{ } offset: 8 typ: [2]int32\n        OUT 1: R{ I0 } spilloffset: -1 typ: [1]int32\n        OUT 2: R{ } offset: 16 typ: [0]int32\n        OUT 3: R{ I1 } spilloffset: -1 typ: [1][1]int32\n        offsetToSpillArea: 16 spillAreaSize: 8\n")
    abitest(t, ft, exp)
}

export function test_abi_utils_struct1(t: &testing::T) {
    let i8 = types::types[types::TINT8]
    let i16 = types::types[types::TINT16]
    let i32 = types::types[types::TINT32]
    let i64 = types::types[types::TINT64]
    let s = mkstruct(i8, i8, mkstruct(), i8, i16)
    let ft = mk_func_type(nil, [i8, s, i64], [s, i8, i32])
    let exp = make_expected_dump("\n        IN 0: R{ I0 } spilloffset: 0 typ: int8\n        IN 1: R{ I1 I2 I3 I4 } spilloffset: 2 typ: struct { int8; int8; struct {}; int8; int16 }\n        IN 2: R{ I5 } spilloffset: 8 typ: int64\n        OUT 0: R{ I0 I1 I2 I3 } spilloffset: -1 typ: struct { int8; int8; struct {}; int8; int16 }\n        OUT 1: R{ I4 } spilloffset: -1 typ: int8\n        OUT 2: R{ I5 } spilloffset: -1 typ: int32\n        offsetToSpillArea: 0 spillAreaSize: 16\n")
    abitest(t, ft, exp)
}

export function test_abi_utils_struct2(t: &testing::T) {
    let f64 = types::types[types::TFLOAT64]
    let i64 = types::types[types::TINT64]
    let s = mkstruct(i64, mkstruct())
    let fs = mkstruct(f64, s, mkstruct())
    let ft = mk_func_type(nil, [s, s, fs], [fs, fs])
    let exp = make_expected_dump("\n        IN 0: R{ I0 } spilloffset: 0 typ: struct { int64; struct {} }\n        IN 1: R{ I1 } spilloffset: 16 typ: struct { int64; struct {} }\n        IN 2: R{ F0 I2 } spilloffset: 32 typ: struct { float64; struct { int64; struct {} }; struct {} }\n        OUT 0: R{ F0 I0 } spilloffset: -1 typ: struct { float64; struct { int64; struct {} }; struct {} }\n        OUT 1: R{ F1 I1 } spilloffset: -1 typ: struct { float64; struct { int64; struct {} }; struct {} }\n        offsetToSpillArea: 0 spillAreaSize: 64\n")
    abitest(t, ft, exp)
}

// test_abi_utils_empty_field_at_end_of_struct is testing to make sure
// the abi code is doing the right thing for struct types that have
// a trailing zero-sized field (where the we need to add padding).
export function test_abi_utils_empty_field_at_end_of_struct(mutable t: &testing::T) {
    let f64 = types::types[types::TFLOAT64]
    let i64 = types::types[types::TINT64]
    let i16 = types::types[types::TINT16]
    let tb = types::types[types::TBOOL]
    let ab2 = types::new_array(tb, 2)
    let a2 = types::new_array(i64, 2)
    let a3 = types::new_array(i16, 3)
    let empty = mkstruct()
    let s = mkstruct(a2, empty)
    let s2 = mkstruct(a3, empty)
    let fs = mkstruct(f64, s, empty)
    let ft = mk_func_type(nil, [s, ab2, s2, fs, fs], [fs, ab2, fs])
    let exp = make_expected_dump("\n        IN 0: R{ } offset: 0 typ: struct { [2]int64; struct {} }\n        IN 1: R{ } offset: 24 typ: [2]bool\n        IN 2: R{ } offset: 26 typ: struct { [3]int16; struct {} }\n        IN 3: R{ } offset: 40 typ: struct { float64; struct { [2]int64; struct {} }; struct {} }\n        IN 4: R{ } offset: 80 typ: struct { float64; struct { [2]int64; struct {} }; struct {} }\n        OUT 0: R{ } offset: 120 typ: struct { float64; struct { [2]int64; struct {} }; struct {} }\n        OUT 1: R{ } offset: 160 typ: [2]bool\n        OUT 2: R{ } offset: 168 typ: struct { float64; struct { [2]int64; struct {} }; struct {} }\n        offsetToSpillArea: 208 spillAreaSize: 0\n")
    abitest(t, ft, exp)
    let typ = mkstruct(i64, i64, mkstruct())
    let have = config_amd64.num_param_regs(typ)
    if have != 2 {
        t.errorf("NumParams(%v): have %v, want %v", typ, have, 2)
    }
}

export function test_abi_utils_slice_string(t: &testing::T) {
    let i32 = types::types[types::TINT32]
    let sli32 = types::new_slice(i32)
    let str = types::types[types::TSTRING]
    let i8 = types::types[types::TINT8]
    let i64 = types::types[types::TINT64]
    let ft = mk_func_type(nil, [sli32, i8, sli32, i8, str, i8, i64, sli32], [str, i64, str, sli32])
    let exp = make_expected_dump("\n        IN 0: R{ I0 I1 I2 } spilloffset: 0 typ: []int32\n        IN 1: R{ I3 } spilloffset: 24 typ: int8\n        IN 2: R{ I4 I5 I6 } spilloffset: 32 typ: []int32\n        IN 3: R{ I7 } spilloffset: 56 typ: int8\n        IN 4: R{ } offset: 0 typ: string\n        IN 5: R{ I8 } spilloffset: 57 typ: int8\n        IN 6: R{ } offset: 16 typ: int64\n        IN 7: R{ } offset: 24 typ: []int32\n        OUT 0: R{ I0 I1 } spilloffset: -1 typ: string\n        OUT 1: R{ I2 } spilloffset: -1 typ: int64\n        OUT 2: R{ I3 I4 } spilloffset: -1 typ: string\n        OUT 3: R{ I5 I6 I7 } spilloffset: -1 typ: []int32\n        offsetToSpillArea: 48 spillAreaSize: 64\n")
    abitest(t, ft, exp)
}

export function test_abi_utils_method(t: &testing::T) {
    let i16 = types::types[types::TINT16]
    let i64 = types::types[types::TINT64]
    let f64 = types::types[types::TFLOAT64]
    let s1 = mkstruct(i16, i16, i16)
    let ps1 = types::new_ptr(s1)
    let a7 = types::new_array(ps1, 7)
    let ft = mk_func_type(s1, [ps1, a7, f64, i16, i16, i16], [a7, f64, i64])
    let exp = make_expected_dump("\n        IN 0: R{ I0 I1 I2 } spilloffset: 0 typ: struct { int16; int16; int16 }\n        IN 1: R{ I3 } spilloffset: 8 typ: *struct { int16; int16; int16 }\n        IN 2: R{ } offset: 0 typ: [7]*struct { int16; int16; int16 }\n        IN 3: R{ F0 } spilloffset: 16 typ: float64\n        IN 4: R{ I4 } spilloffset: 24 typ: int16\n        IN 5: R{ I5 } spilloffset: 26 typ: int16\n        IN 6: R{ I6 } spilloffset: 28 typ: int16\n        OUT 0: R{ } offset: 56 typ: [7]*struct { int16; int16; int16 }\n        OUT 1: R{ F0 } spilloffset: -1 typ: float64\n        OUT 2: R{ I0 } spilloffset: -1 typ: int64\n        offsetToSpillArea: 112 spillAreaSize: 32\n")
    abitest(t, ft, exp)
}

export function test_abi_utils_interfaces(t: &testing::T) {
    let ei = types::types[types::TINTER]
    let pei = types::new_ptr(ei)
    let fldt = mk_func_type(types::fake_recv_type(), ([&types::Type])::with_length(0), [types::types[types::TSTRING]])
    let field = types::new_field(src::no_x_pos, typecheck::lookup("F"), fldt)
    let nei = types::new_interface([field])
    let i16 = types::types[types::TINT16]
    let tb = types::types[types::TBOOL]
    let s1 = mkstruct(i16, i16, tb)
    let ft = mk_func_type(nil, [s1, ei, ei, nei, pei, nei, i16], [ei, nei, pei])
    let exp = make_expected_dump("\n        IN 0: R{ I0 I1 I2 } spilloffset: 0 typ: struct { int16; int16; bool }\n        IN 1: R{ I3 I4 } spilloffset: 8 typ: interface {}\n        IN 2: R{ I5 I6 } spilloffset: 24 typ: interface {}\n        IN 3: R{ I7 I8 } spilloffset: 40 typ: interface { F() string }\n        IN 4: R{ } offset: 0 typ: *interface {}\n        IN 5: R{ } offset: 8 typ: interface { F() string }\n        IN 6: R{ } offset: 24 typ: int16\n        OUT 0: R{ I0 I1 } spilloffset: -1 typ: interface {}\n        OUT 1: R{ I2 I3 } spilloffset: -1 typ: interface { F() string }\n        OUT 2: R{ I4 } spilloffset: -1 typ: *interface {}\n        offsetToSpillArea: 32 spillAreaSize: 56\n")
    abitest(t, ft, exp)
}

export function test_abi_num_param_regs(t: &testing::T) {
    let i8 = types::types[types::TINT8]
    let i16 = types::types[types::TINT16]
    let i32 = types::types[types::TINT32]
    let i64 = types::types[types::TINT64]
    let f32 = types::types[types::TFLOAT32]
    let f64 = types::types[types::TFLOAT64]
    let c64 = types::types[types::TCOMPLEX64]
    let c128 = types::types[types::TCOMPLEX128]
    let s = mkstruct(i8, i8, mkstruct(), i8, i16)
    let a = mkstruct(s, s, s)
    nrtest(t, i8, 1)
    nrtest(t, i16, 1)
    nrtest(t, i32, 1)
    nrtest(t, i64, 1)
    nrtest(t, f32, 1)
    nrtest(t, f64, 1)
    nrtest(t, c64, 2)
    nrtest(t, c128, 2)
    nrtest(t, s, 4)
    nrtest(t, a, 12)
}

export function test_abi_utils_compute_padding(mutable t: &testing::T) {
    let i8 = types::types[types::TINT8]
    let i16 = types::types[types::TINT16]
    let i32 = types::types[types::TINT32]
    let i64 = types::types[types::TINT64]
    let emptys = mkstruct()
    let s1 = mkstruct(i8, i16, emptys, i32, i64)
    let a1 = types::new_array(i32, 1)
    let ft = mk_func_type(nil, [i32, s1, emptys, a1], nil)
    let exp = make_expected_dump("\n        IN 0: R{ I0 } spilloffset: 0 typ: int32\n        IN 1: R{ I1 I2 I3 I4 } spilloffset: 8 typ: struct { int8; int16; struct {}; int32; int64 }\n        IN 2: R{ } offset: 0 typ: struct {}\n        IN 3: R{ I5 } spilloffset: 24 typ: [1]int32\n        offsetToSpillArea: 0 spillAreaSize: 32\n")
    abitest(t, ft, exp)
    let mutable reg_res = config_amd64.abi_analyze(ft, false)
    let mutable padding = ([uint64])::with_length(32)
    let mutable parm = reg_res.in_params()[1]
    padding = parm.compute_padding(padding)
    let want = "[1 0 0 0]"
    let got = fmt::sprintf("%+v", padding)
    if got != want {
        t.errorf("padding mismatch: wanted %q got %q\n", want, got)
    }
}
