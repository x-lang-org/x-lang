// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.regabiargs

// Translated from go1.27.5 src/reflect/abi_test.go
module reflect_test

import internal.abi
import math
import math.rand
import reflect
import runtime
import testing
import testing.quick
import unsafe as _

// As of early May 2021 this is no longer necessary for amd64,
// but it remains in case this is needed for the next register abi port.
// TODO (1.18) If enabling register ABI on additional architectures turns out not to need this, remove it.
export struct MagicLastTypeNameForTestingRegisterABI {}

//go:linkname test_method_value_call_abi reflect.TestMethodValueCallABI
export function test_method_value_call_abi(mutable t: &testing::T) {
    defer reflect::set_arg_regs(reflect::set_arg_regs(abi::INT_ARG_REGS, abi::FLOAT_ARG_REGS, abi::EFFECTIVE_FLOAT_REG_SIZE))
    let make_method_value = function(method: string) -> (&StructWithMethods, any) {
        let s = &StructWithMethods {}
        let v = reflect::value_of(s).method_by_name(method)
        return (s, v.interface())
    }
    let a0 = StructFewRegs { a0: 10, a1: 11, a2: 12, a3: 13, f0: 20.0, f1: 21.0, f2: 22.0, f3: 23.0 }
    let a1 = ([uint64; 4]) { 100, 101, 102, 103 }
    let a2 = StructFillRegs {
        a0: 1,
        a1: 2,
        a2: 3,
        a3: 4,
        a4: 5,
        a5: 6,
        a6: 7,
        a7: 8,
        a8: 9,
        f0: 1.0,
        f1: 2.0,
        f2: 3.0,
        f3: 4.0,
        f4: 5.0,
        f5: 6.0,
        f6: 7.0,
        f7: 8.0,
        f8: 9.0,
        f9: 10.0,
        f10: 11.0,
        f11: 12.0,
        f12: 13.0,
        f13: 14.0,
        f14: 15.0,
    }
    let (mutable s, mutable i) = make_method_value("AllRegsCall")
    let f0 = assert_as<(StructFewRegs, MagicLastTypeNameForTestingRegisterABI) -> StructFewRegs>(i)
    let mutable r0 = f0(a0, MagicLastTypeNameForTestingRegisterABI {})
    if r0 != a0 {
        t.errorf("bad method value call: got %#v, want %#v", r0, a0)
    }
    if s.value != 1 {
        t.errorf("bad method value call: failed to set s.Value: got %d, want %d", s.value, 1)
    }
    (s, i) = make_method_value("RegsAndStackCall")
    let f1 = assert_as<(StructFewRegs, [uint64; 4], MagicLastTypeNameForTestingRegisterABI) -> (StructFewRegs, [uint64; 4])>(i)
    let mutable r1: [uint64; 4] = ([uint64; 4])::zero()
    (r0, r1) = f1(a0, a1, MagicLastTypeNameForTestingRegisterABI {})
    if r0 != a0 {
        t.errorf("bad method value call: got %#v, want %#v", r0, a0)
    }
    if r1 != a1 {
        t.errorf("bad method value call: got %#v, want %#v", r1, a1)
    }
    if s.value != 2 {
        t.errorf("bad method value call: failed to set s.Value: got %d, want %d", s.value, 2)
    }
    (s, i) = make_method_value("SpillStructCall")
    let f2 = assert_as<(StructFillRegs, MagicLastTypeNameForTestingRegisterABI) -> StructFillRegs>(i)
    let r2 = f2(a2, MagicLastTypeNameForTestingRegisterABI {})
    if r2 != a2 {
        t.errorf("bad method value call: got %#v, want %#v", r2, a2)
    }
    if s.value != 3 {
        t.errorf("bad method value call: failed to set s.Value: got %d, want %d", s.value, 3)
    }
    (s, i) = make_method_value("ValueRegMethodSpillInt")
    let f3 = assert_as<(StructFillRegs, integer, MagicLastTypeNameForTestingRegisterABI) -> (StructFillRegs, integer)>(i)
    let (r3a, r3b) = f3(a2, 42, MagicLastTypeNameForTestingRegisterABI {})
    if r3a != a2 {
        t.errorf("bad method value call: got %#v, want %#v", r3a, a2)
    }
    if r3b != 42 {
        t.errorf("bad method value call: got %#v, want %#v", r3b, 42)
    }
    if s.value != 4 {
        t.errorf("bad method value call: failed to set s.Value: got %d, want %d", s.value, 4)
    }
    (s, i) = make_method_value("ValueRegMethodSpillPtr")
    let f4 = assert_as<(StructFillRegs, &byte, MagicLastTypeNameForTestingRegisterABI) -> (StructFillRegs, &byte)>(i)
    let mutable vb = 10 as byte
    let (r4a, r4b) = f4(a2, &vb, MagicLastTypeNameForTestingRegisterABI {})
    if r4a != a2 {
        t.errorf("bad method value call: got %#v, want %#v", r4a, a2)
    }
    if r4b != &vb {
        t.errorf("bad method value call: got %#v, want %#v", r4b, &vb)
    }
    if s.value != 5 {
        t.errorf("bad method value call: failed to set s.Value: got %d, want %d", s.value, 5)
    }
}

export struct StructWithMethods {
    export value: integer,
}

export struct StructFewRegs {
    a0: integer,
    a1: integer,
    a2: integer,
    a3: integer,
    f0: float,
    f1: float,
    f2: float,
    f3: float,
}

export struct StructFillRegs {
    a0: integer,
    a1: integer,
    a2: integer,
    a3: integer,
    a4: integer,
    a5: integer,
    a6: integer,
    a7: integer,
    a8: integer,
    f0: float,
    f1: float,
    f2: float,
    f3: float,
    f4: float,
    f5: float,
    f6: float,
    f7: float,
    f8: float,
    f9: float,
    f10: float,
    f11: float,
    f12: float,
    f13: float,
    f14: float,
}

export function (mutable m: &StructWithMethods).all_regs_call(s: StructFewRegs, _: MagicLastTypeNameForTestingRegisterABI) -> StructFewRegs {
    m.value = 1
    return s
}

export function (mutable m: &StructWithMethods).regs_and_stack_call(s: StructFewRegs, a: [uint64; 4], _: MagicLastTypeNameForTestingRegisterABI) -> (StructFewRegs, [uint64; 4]) {
    m.value = 2
    return (s, a)
}

export function (mutable m: &StructWithMethods).spill_struct_call(s: StructFillRegs, _: MagicLastTypeNameForTestingRegisterABI) -> StructFillRegs {
    m.value = 3
    return s
}

// When called as a method value, i is passed on the stack.
// When called as a method, i is passed in a register.
export function (mutable m: &StructWithMethods).value_reg_method_spill_int(s: StructFillRegs, i: integer, _: MagicLastTypeNameForTestingRegisterABI) -> (StructFillRegs, integer) {
    m.value = 4
    return (s, i)
}

// When called as a method value, i is passed on the stack.
// When called as a method, i is passed in a register.
export function (mutable m: &StructWithMethods).value_reg_method_spill_ptr(s: StructFillRegs, i: &byte, _: MagicLastTypeNameForTestingRegisterABI) -> (StructFillRegs, &byte) {
    m.value = 5
    return (s, i)
}

//go:linkname test_reflect_call_abi reflect.TestReflectCallABI
export function test_reflect_call_abi(mutable t: &testing::T) {
    defer reflect::set_arg_regs(reflect::set_arg_regs(abi::INT_ARG_REGS, abi::FLOAT_ARG_REGS, abi::EFFECTIVE_FLOAT_REG_SIZE))
    let r = rand::new(rand::new_source(GEN_VALUE_RAND_SEED))
    for fn in abi_call_test_cases {
        let fn = reflect::value_of(fn)
        t.run(runtime::func_for_pc(fn.pointer()).name(), function(mutable t: &testing::T) {
            let typ = fn.type()
            if typ.kind() != reflect::FUNC {
                t.fatalf("test case is not a function, has type: %s", typ.string())
            }
            if typ.num_in() != typ.num_out() {
                t.fatalf("test case has different number of inputs and outputs: %d in, %d out", typ.num_in(), typ.num_out())
            }
            let mutable args: [reflect::Value] = nil
            for arg in typ.ins() {
                args = args.appending(gen_value(t, arg, r))
            }
            let results = fn.call(args)
            for i in 0..<results.length() {
                let x = args[i].interface()
                let y = results[i].interface()
                if reflect::deep_equal(x, y) {
                    continue
                }
                t.errorf("arg and result %d differ: got %+v, want %+v", i, y, x)
            }
        })
    }
}

//go:linkname test_reflect_make_func_call_abi reflect.TestReflectMakeFuncCallABI
export function test_reflect_make_func_call_abi(mutable t: &testing::T) {
    defer reflect::set_arg_regs(reflect::set_arg_regs(abi::INT_ARG_REGS, abi::FLOAT_ARG_REGS, abi::EFFECTIVE_FLOAT_REG_SIZE))
    let r = rand::new(rand::new_source(GEN_VALUE_RAND_SEED))
    let make_func_handler = function(args: [reflect::Value]) -> [reflect::Value] {
        if args.length() == 0 {
            return []
        }
        return args[..<args.length() - 1]
    }
    for call_fn in abi_make_func_test_cases {
        let fn_typ = reflect::type_of(call_fn).in(0)
        let fn = reflect::make_func(fn_typ, make_func_handler)
        let call_fn = reflect::value_of(call_fn)
        t.run(runtime::func_for_pc(call_fn.pointer()).name(), function(mutable t: &testing::T) {
            let mutable args: [reflect::Value] = [fn]
            {
                let mutable i = 0
                while i < fn_typ.num_in() - 1 {
                    args = args.appending(gen_value(t, fn_typ.in(i), r))
                    i += 1
                }
            }
            let results = call_fn.call(args)
            for i in 0..<results.length() {
                let x = args[i + 1].interface()
                let y = results[i].interface()
                if reflect::deep_equal(x, y) {
                    continue
                }
                t.errorf("arg and result %d differ: got %+v, want %+v", i, y, x)
            }
        })
    }
    t.run("OnlyPointerInRegisterGC", function(mutable t: &testing::T) {
        let f: (&uint64, MagicLastTypeNameForTestingRegisterABI) -> &uint64 = nil
        let mkfn = reflect::make_func(reflect::type_of(f), function(args: [reflect::Value]) -> [reflect::Value] {
            *assert_as<&uint64>(args[0].interface()) = 5
            return args[..<1]
        })
        let fn = assert_as<(&uint64, MagicLastTypeNameForTestingRegisterABI) -> &uint64>(mkfn.interface())
        *reflect::call_gc = true
        let x = fn(&uint64::zero(), MagicLastTypeNameForTestingRegisterABI {})
        *reflect::call_gc = false
        runtime::gc()
        if *x != 5 {
            t.fatalf("failed to set value in object")
        }
    })
}

//go:linkname abi_call_test_cases reflect.abiCallTestCases
let abi_call_test_cases: [any] = [
    pass_none, pass_int, pass_int8, pass_int16, pass_int32, pass_int64, pass_uint, pass_uint8,
    pass_uint16, pass_uint32, pass_uint64, pass_float32, pass_float64, pass_complex64,
    pass_complex128, pass_many_int, pass_many_float64, pass_array1, pass_array,
    pass_array1_mix, pass_string, pass_slice, pass_pointer, pass_struct1, pass_struct2,
    pass_struct3, pass_struct4, pass_struct5, pass_struct6, pass_struct7, pass_struct8,
    pass_struct9, pass_struct10, pass_struct11, pass_struct12, pass_struct13, pass_struct14,
    pass_struct15, pass2_struct1, pass_empty_struct, pass_struct10_and_small
]

//go:linkname pass_none reflect.passNone
//go:registerparams
//go:noinline
function pass_none() {
}

//go:linkname pass_int reflect.passInt
//go:registerparams
//go:noinline
function pass_int(a: integer) -> integer {
    return a
}

//go:linkname pass_int8 reflect.passInt8
//go:registerparams
//go:noinline
function pass_int8(a: int8) -> int8 {
    return a
}

//go:linkname pass_int16 reflect.passInt16
//go:registerparams
//go:noinline
function pass_int16(a: int16) -> int16 {
    return a
}

//go:linkname pass_int32 reflect.passInt32
//go:registerparams
//go:noinline
function pass_int32(a: int32) -> int32 {
    return a
}

//go:linkname pass_int64 reflect.passInt64
//go:registerparams
//go:noinline
function pass_int64(a: int64) -> int64 {
    return a
}

//go:linkname pass_uint reflect.passUint
//go:registerparams
//go:noinline
function pass_uint(a: uint) -> uint {
    return a
}

//go:linkname pass_uint8 reflect.passUint8
//go:registerparams
//go:noinline
function pass_uint8(a: uint8) -> uint8 {
    return a
}

//go:linkname pass_uint16 reflect.passUint16
//go:registerparams
//go:noinline
function pass_uint16(a: uint16) -> uint16 {
    return a
}

//go:linkname pass_uint32 reflect.passUint32
//go:registerparams
//go:noinline
function pass_uint32(a: uint32) -> uint32 {
    return a
}

//go:linkname pass_uint64 reflect.passUint64
//go:registerparams
//go:noinline
function pass_uint64(a: uint64) -> uint64 {
    return a
}

//go:linkname pass_float32 reflect.passFloat32
//go:registerparams
//go:noinline
function pass_float32(a: float32) -> float32 {
    return a
}

//go:linkname pass_float64 reflect.passFloat64
//go:registerparams
//go:noinline
function pass_float64(a: float) -> float {
    return a
}

//go:linkname pass_complex64 reflect.passComplex64
//go:registerparams
//go:noinline
function pass_complex64(a: complex32) -> complex32 {
    return a
}

//go:linkname pass_complex128 reflect.passComplex128
//go:registerparams
//go:noinline
function pass_complex128(a: complex64) -> complex64 {
    return a
}

//go:linkname pass_array1 reflect.passArray1
//go:registerparams
//go:noinline
function pass_array1(a: [uint32; 1]) -> [uint32; 1] {
    return a
}

//go:linkname pass_array reflect.passArray
//go:registerparams
//go:noinline
function pass_array(a: [uintptr; 2]) -> [uintptr; 2] {
    return a
}

//go:linkname pass_array1_mix reflect.passArray1Mix
//go:registerparams
//go:noinline
function pass_array1_mix(a: integer, b: [uint32; 1], c: float) -> (integer, [uint32; 1], float) {
    return (a, b, c)
}

//go:linkname pass_string reflect.passString
//go:registerparams
//go:noinline
function pass_string(a: string) -> string {
    return a
}

//go:linkname pass_slice reflect.passSlice
//go:registerparams
//go:noinline
function pass_slice(a: [byte]) -> [byte] {
    return a
}

//go:linkname pass_pointer reflect.passPointer
//go:registerparams
//go:noinline
function pass_pointer(a: &byte) -> &byte {
    return a
}

//go:linkname pass_many_int reflect.passManyInt
//go:registerparams
//go:noinline
function pass_many_int(a: integer, b: integer, c: integer, d: integer, e: integer, f: integer, g: integer, h: integer, i: integer, j: integer) -> (integer, integer, integer, integer, integer, integer, integer, integer, integer, integer) {
    return (a, b, c, d, e, f, g, h, i, j)
}

//go:linkname pass_many_float64 reflect.passManyFloat64
//go:registerparams
//go:noinline
function pass_many_float64(a: float, b: float, c: float, d: float, e: float, f: float, g: float, h: float, i: float, j: float, l: float, m: float, n: float, o: float, p: float, q: float, r: float, s: float, t: float) -> (float, float, float, float, float, float, float, float, float, float, float, float, float, float, float, float, float, float, float) {
    return (a, b, c, d, e, f, g, h, i, j, l, m, n, o, p, q, r, s, t)
}

//go:linkname pass_struct1 reflect.passStruct1
//go:registerparams
//go:noinline
function pass_struct1(a: Struct1) -> Struct1 {
    return a
}

//go:linkname pass_struct2 reflect.passStruct2
//go:registerparams
//go:noinline
function pass_struct2(a: Struct2) -> Struct2 {
    return a
}

//go:linkname pass_struct3 reflect.passStruct3
//go:registerparams
//go:noinline
function pass_struct3(a: Struct3) -> Struct3 {
    return a
}

//go:linkname pass_struct4 reflect.passStruct4
//go:registerparams
//go:noinline
function pass_struct4(a: Struct4) -> Struct4 {
    return a
}

//go:linkname pass_struct5 reflect.passStruct5
//go:registerparams
//go:noinline
function pass_struct5(a: Struct5) -> Struct5 {
    return a
}

//go:linkname pass_struct6 reflect.passStruct6
//go:registerparams
//go:noinline
function pass_struct6(a: Struct6) -> Struct6 {
    return a
}

//go:linkname pass_struct7 reflect.passStruct7
//go:registerparams
//go:noinline
function pass_struct7(a: Struct7) -> Struct7 {
    return a
}

//go:linkname pass_struct8 reflect.passStruct8
//go:registerparams
//go:noinline
function pass_struct8(a: Struct8) -> Struct8 {
    return a
}

//go:linkname pass_struct9 reflect.passStruct9
//go:registerparams
//go:noinline
function pass_struct9(a: Struct9) -> Struct9 {
    return a
}

//go:linkname pass_struct10 reflect.passStruct10
//go:registerparams
//go:noinline
function pass_struct10(a: Struct10) -> Struct10 {
    return a
}

//go:linkname pass_struct11 reflect.passStruct11
//go:registerparams
//go:noinline
function pass_struct11(a: Struct11) -> Struct11 {
    return a
}

//go:linkname pass_struct12 reflect.passStruct12
//go:registerparams
//go:noinline
function pass_struct12(a: Struct12) -> Struct12 {
    return a
}

//go:linkname pass_struct13 reflect.passStruct13
//go:registerparams
//go:noinline
function pass_struct13(a: Struct13) -> Struct13 {
    return a
}

//go:linkname pass_struct14 reflect.passStruct14
//go:registerparams
//go:noinline
function pass_struct14(a: Struct14) -> Struct14 {
    return a
}

//go:linkname pass_struct15 reflect.passStruct15
//go:registerparams
//go:noinline
function pass_struct15(a: Struct15) -> Struct15 {
    return a
}

//go:linkname pass2_struct1 reflect.pass2Struct1
//go:registerparams
//go:noinline
function pass2_struct1(a: Struct1, b: Struct1) -> (Struct1, Struct1) {
    return (a, b)
}

//go:linkname pass_empty_struct reflect.passEmptyStruct
//go:registerparams
//go:noinline
function pass_empty_struct(a: integer, b: struct {}, c: float) -> (integer, struct {}, float) {
    return (a, b, c)
}

//go:linkname pass_struct10_and_small reflect.passStruct10AndSmall
// This test case forces a large argument to the stack followed by more
// in-register arguments.
//go:registerparams
//go:noinline
function pass_struct10_and_small(a: Struct10, b: byte, c: uint) -> (Struct10, byte, uint) {
    return (a, b, c)
}

//go:linkname abi_make_func_test_cases reflect.abiMakeFuncTestCases
let abi_make_func_test_cases: [any] = [
    call_args_none, call_args_int, call_args_int8, call_args_int16, call_args_int32,
    call_args_int64, call_args_uint, call_args_uint8, call_args_uint16, call_args_uint32,
    call_args_uint64, call_args_float32, call_args_float64, call_args_complex64,
    call_args_complex128, call_args_many_int, call_args_many_float64, call_args_array1,
    call_args_array, call_args_array1_mix, call_args_string, call_args_slice,
    call_args_pointer, call_args_struct1, call_args_struct2, call_args_struct3,
    call_args_struct4, call_args_struct5, call_args_struct6, call_args_struct7,
    call_args_struct8, call_args_struct9, call_args_struct10, call_args_struct11,
    call_args_struct12, call_args_struct13, call_args_struct14, call_args_struct15,
    call_args2_struct1, call_args_empty_struct
]

//go:linkname call_args_none reflect.callArgsNone
//go:registerparams
//go:noinline
function call_args_none(f: (MagicLastTypeNameForTestingRegisterABI) -> unit) {
    f(MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_int reflect.callArgsInt
//go:registerparams
//go:noinline
function call_args_int(f: (integer, MagicLastTypeNameForTestingRegisterABI) -> integer, a0: integer) -> integer {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_int8 reflect.callArgsInt8
//go:registerparams
//go:noinline
function call_args_int8(f: (int8, MagicLastTypeNameForTestingRegisterABI) -> int8, a0: int8) -> int8 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_int16 reflect.callArgsInt16
//go:registerparams
//go:noinline
function call_args_int16(f: (int16, MagicLastTypeNameForTestingRegisterABI) -> int16, a0: int16) -> int16 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_int32 reflect.callArgsInt32
//go:registerparams
//go:noinline
function call_args_int32(f: (int32, MagicLastTypeNameForTestingRegisterABI) -> int32, a0: int32) -> int32 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_int64 reflect.callArgsInt64
//go:registerparams
//go:noinline
function call_args_int64(f: (int64, MagicLastTypeNameForTestingRegisterABI) -> int64, a0: int64) -> int64 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_uint reflect.callArgsUint
//go:registerparams
//go:noinline
function call_args_uint(f: (uint, MagicLastTypeNameForTestingRegisterABI) -> uint, a0: uint) -> uint {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_uint8 reflect.callArgsUint8
//go:registerparams
//go:noinline
function call_args_uint8(f: (uint8, MagicLastTypeNameForTestingRegisterABI) -> uint8, a0: uint8) -> uint8 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_uint16 reflect.callArgsUint16
//go:registerparams
//go:noinline
function call_args_uint16(f: (uint16, MagicLastTypeNameForTestingRegisterABI) -> uint16, a0: uint16) -> uint16 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_uint32 reflect.callArgsUint32
//go:registerparams
//go:noinline
function call_args_uint32(f: (uint32, MagicLastTypeNameForTestingRegisterABI) -> uint32, a0: uint32) -> uint32 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_uint64 reflect.callArgsUint64
//go:registerparams
//go:noinline
function call_args_uint64(f: (uint64, MagicLastTypeNameForTestingRegisterABI) -> uint64, a0: uint64) -> uint64 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_float32 reflect.callArgsFloat32
//go:registerparams
//go:noinline
function call_args_float32(f: (float32, MagicLastTypeNameForTestingRegisterABI) -> float32, a0: float32) -> float32 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_float64 reflect.callArgsFloat64
//go:registerparams
//go:noinline
function call_args_float64(f: (float, MagicLastTypeNameForTestingRegisterABI) -> float, a0: float) -> float {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_complex64 reflect.callArgsComplex64
//go:registerparams
//go:noinline
function call_args_complex64(f: (complex32, MagicLastTypeNameForTestingRegisterABI) -> complex32, a0: complex32) -> complex32 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_complex128 reflect.callArgsComplex128
//go:registerparams
//go:noinline
function call_args_complex128(f: (complex64, MagicLastTypeNameForTestingRegisterABI) -> complex64, a0: complex64) -> complex64 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_array1 reflect.callArgsArray1
//go:registerparams
//go:noinline
function call_args_array1(f: ([uint32; 1], MagicLastTypeNameForTestingRegisterABI) -> [uint32; 1], a0: [uint32; 1]) -> [uint32; 1] {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_array reflect.callArgsArray
//go:registerparams
//go:noinline
function call_args_array(f: ([uintptr; 2], MagicLastTypeNameForTestingRegisterABI) -> [uintptr; 2], a0: [uintptr; 2]) -> [uintptr; 2] {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_array1_mix reflect.callArgsArray1Mix
//go:registerparams
//go:noinline
function call_args_array1_mix(f: (integer, [uint32; 1], float, MagicLastTypeNameForTestingRegisterABI) -> (integer, [uint32; 1], float), a0: integer, a1: [uint32; 1], a2: float) -> (integer, [uint32; 1], float) {
    return f(a0, a1, a2, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_string reflect.callArgsString
//go:registerparams
//go:noinline
function call_args_string(f: (string, MagicLastTypeNameForTestingRegisterABI) -> string, a0: string) -> string {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_slice reflect.callArgsSlice
//go:registerparams
//go:noinline
function call_args_slice(f: ([byte], MagicLastTypeNameForTestingRegisterABI) -> [byte], a0: [byte]) -> [byte] {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_pointer reflect.callArgsPointer
//go:registerparams
//go:noinline
function call_args_pointer(f: (&byte, MagicLastTypeNameForTestingRegisterABI) -> &byte, a0: &byte) -> &byte {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_many_int reflect.callArgsManyInt
//go:registerparams
//go:noinline
function call_args_many_int(f: (integer, integer, integer, integer, integer, integer, integer, integer, integer, integer, MagicLastTypeNameForTestingRegisterABI) -> (integer, integer, integer, integer, integer, integer, integer, integer, integer, integer), a0: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer, a7: integer, a8: integer, a9: integer) -> (integer, integer, integer, integer, integer, integer, integer, integer, integer, integer) {
    return f(a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_many_float64 reflect.callArgsManyFloat64
//go:registerparams
//go:noinline
function call_args_many_float64(f: (float, float, float, float, float, float, float, float, float, float, float, float, float, float, float, float, float, float, float, MagicLastTypeNameForTestingRegisterABI) -> (float, float, float, float, float, float, float, float, float, float, float, float, float, float, float, float, float, float, float), a0: float, a1: float, a2: float, a3: float, a4: float, a5: float, a6: float, a7: float, a8: float, a9: float, a10: float, a11: float, a12: float, a13: float, a14: float, a15: float, a16: float, a17: float, a18: float) -> (float, float, float, float, float, float, float, float, float, float, float, float, float, float, float, float, float, float, float) {
    return f(a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_struct1 reflect.callArgsStruct1
//go:registerparams
//go:noinline
function call_args_struct1(f: (Struct1, MagicLastTypeNameForTestingRegisterABI) -> Struct1, a0: Struct1) -> Struct1 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_struct2 reflect.callArgsStruct2
//go:registerparams
//go:noinline
function call_args_struct2(f: (Struct2, MagicLastTypeNameForTestingRegisterABI) -> Struct2, a0: Struct2) -> Struct2 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_struct3 reflect.callArgsStruct3
//go:registerparams
//go:noinline
function call_args_struct3(f: (Struct3, MagicLastTypeNameForTestingRegisterABI) -> Struct3, a0: Struct3) -> Struct3 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_struct4 reflect.callArgsStruct4
//go:registerparams
//go:noinline
function call_args_struct4(f: (Struct4, MagicLastTypeNameForTestingRegisterABI) -> Struct4, a0: Struct4) -> Struct4 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_struct5 reflect.callArgsStruct5
//go:registerparams
//go:noinline
function call_args_struct5(f: (Struct5, MagicLastTypeNameForTestingRegisterABI) -> Struct5, a0: Struct5) -> Struct5 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_struct6 reflect.callArgsStruct6
//go:registerparams
//go:noinline
function call_args_struct6(f: (Struct6, MagicLastTypeNameForTestingRegisterABI) -> Struct6, a0: Struct6) -> Struct6 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_struct7 reflect.callArgsStruct7
//go:registerparams
//go:noinline
function call_args_struct7(f: (Struct7, MagicLastTypeNameForTestingRegisterABI) -> Struct7, a0: Struct7) -> Struct7 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_struct8 reflect.callArgsStruct8
//go:registerparams
//go:noinline
function call_args_struct8(f: (Struct8, MagicLastTypeNameForTestingRegisterABI) -> Struct8, a0: Struct8) -> Struct8 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_struct9 reflect.callArgsStruct9
//go:registerparams
//go:noinline
function call_args_struct9(f: (Struct9, MagicLastTypeNameForTestingRegisterABI) -> Struct9, a0: Struct9) -> Struct9 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_struct10 reflect.callArgsStruct10
//go:registerparams
//go:noinline
function call_args_struct10(f: (Struct10, MagicLastTypeNameForTestingRegisterABI) -> Struct10, a0: Struct10) -> Struct10 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_struct11 reflect.callArgsStruct11
//go:registerparams
//go:noinline
function call_args_struct11(f: (Struct11, MagicLastTypeNameForTestingRegisterABI) -> Struct11, a0: Struct11) -> Struct11 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_struct12 reflect.callArgsStruct12
//go:registerparams
//go:noinline
function call_args_struct12(f: (Struct12, MagicLastTypeNameForTestingRegisterABI) -> Struct12, a0: Struct12) -> Struct12 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_struct13 reflect.callArgsStruct13
//go:registerparams
//go:noinline
function call_args_struct13(f: (Struct13, MagicLastTypeNameForTestingRegisterABI) -> Struct13, a0: Struct13) -> Struct13 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_struct14 reflect.callArgsStruct14
//go:registerparams
//go:noinline
function call_args_struct14(f: (Struct14, MagicLastTypeNameForTestingRegisterABI) -> Struct14, a0: Struct14) -> Struct14 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_struct15 reflect.callArgsStruct15
//go:registerparams
//go:noinline
function call_args_struct15(f: (Struct15, MagicLastTypeNameForTestingRegisterABI) -> Struct15, a0: Struct15) -> Struct15 {
    return f(a0, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args2_struct1 reflect.callArgs2Struct1
//go:registerparams
//go:noinline
function call_args2_struct1(f: (Struct1, Struct1, MagicLastTypeNameForTestingRegisterABI) -> (Struct1, Struct1), a0: Struct1, a1: Struct1) -> (Struct1, Struct1) {
    return f(a0, a1, MagicLastTypeNameForTestingRegisterABI {})
}

//go:linkname call_args_empty_struct reflect.callArgsEmptyStruct
//go:registerparams
//go:noinline
function call_args_empty_struct(f: (integer, struct {}, float, MagicLastTypeNameForTestingRegisterABI) -> (integer, struct {}, float), a0: integer, a1: struct {}, a2: float) -> (integer, struct {}, float) {
    return f(a0, a1, a2, MagicLastTypeNameForTestingRegisterABI {})
}

// Struct1 is a simple integer-only aggregate struct.
export struct Struct1 {
    export a: uint,
    export b: uint,
    export c: uint,
}

// Struct2 is Struct1 but with an array-typed field that will
// force it to get passed on the stack.
export struct Struct2 {
    export a: uint,
    export b: uint,
    export c: uint,
    export d: [uint32; 2],
}

// Struct3 is Struct2 but with an anonymous array-typed field.
// This should act identically to Struct2.
export struct Struct3 {
    export a: uint,
    export b: uint,
    export c: uint,
    export d: [uint32; 2],
}

// Struct4 has byte-length fields that should
// each use up a whole registers.
export struct Struct4 {
    export a: int8,
    export b: int8,
    export c: uint8,
    export d: uint8,
    export e: boolean,
}

// Struct5 is a relatively large struct
// with both integer and floating point values.
export struct Struct5 {
    export a: uint16,
    export b: int16,
    export c: uint32,
    export d: uint32,
    export e: int32,
    export f: float32,
    export g: float32,
    export h: float32,
    export i: float32,
    export j: float32,
}

// Struct6 has a nested struct.
export struct Struct6 {
    export struct1: Struct1,
}

// Struct7 is a struct with a nested array-typed field
// that cannot be passed in registers as a result.
export struct Struct7 {
    export struct1: Struct1,
    export struct2: Struct2,
}

// Struct8 is large aggregate struct type that may be
// passed in registers.
export struct Struct8 {
    export struct5: Struct5,
    export struct1: Struct1,
}

// Struct9 is a type that has an array type nested
// 2 layers deep, and as a result needs to be passed
// on the stack.
export struct Struct9 {
    export struct1: Struct1,
    export struct7: Struct7,
}

// Struct10 is a struct type that is too large to be
// passed in registers.
export struct Struct10 {
    export struct5: Struct5,
    export struct8: Struct8,
}

// Struct11 is a struct type that has several reference
// types in it.
export struct Struct11 {
    export x: {string: integer},
}

// Struct12 has Struct11 embedded into it to test more
// paths.
export struct Struct12 {
    export a: integer,
    export struct11: Struct11,
}

// Struct13 tests an empty field.
export struct Struct13 {
    export a: integer,
    export x: struct {},
    export b: integer,
}

// Struct14 tests a non-zero-sized (and otherwise register-assignable)
// struct with a field that is a non-zero length array with zero-sized members.
export struct Struct14 {
    export a: uintptr,
    export x: [struct {}; 3],
    export b: float,
}

// Struct15 tests a non-zero-sized (and otherwise register-assignable)
// struct with a struct field that is zero-sized but contains a
// non-zero length array with zero-sized members.
export struct Struct15 {
    export a: uintptr,
    export x: struct { export y: [struct {}; 3] },
    export b: float,
}

const GEN_VALUE_RAND_SEED = 0

//go:linkname gen_value reflect.genValue
// gen_value generates a pseudorandom reflect.Value with type t.
// The reflect.Value produced by this function is always the same
// for the same type.
function gen_value(mutable t: &testing::T, typ: reflect::Type, mutable r: &rand::Rand) -> reflect::Value {
    r.seed(GEN_VALUE_RAND_SEED)
    let (v, ok) = quick::value(typ, r)
    if not ok {
        t.fatal("failed to generate value")
    }
    return v
}

//go:linkname test_signaling_nan_argument reflect.TestSignalingNaNArgument
export function test_signaling_nan_argument(mutable t: &testing::T) {
    let v = reflect::value_of(function(x: float32) {
        let u = math::float32bits(x)
        if u != SNAN {
            t.fatalf("signaling NaN not correct: %x\n", u)
        }
    })
    v.call([reflect::value_of(math::float32frombits(SNAN))])
}

//go:linkname test_signaling_nan_return reflect.TestSignalingNaNReturn
export function test_signaling_nan_return(mutable t: &testing::T) {
    let v = reflect::value_of(function() -> float32 {
        return math::float32frombits(SNAN)
    })
    let mutable x: float32 = 0.0
    reflect::value_of(&x).elem().set(v.call(nil)[0])
    let u = math::float32bits(x)
    if u != SNAN {
        t.fatalf("signaling NaN not correct: %x\n", u)
    }
}
