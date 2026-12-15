// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// MakeFunc implementation.

// X 0.0.1 — src/reflect/makefunc.x
module reflect

import internal.abi
import internal.goarch
import unsafe

// MakeFuncImpl is the closure value implementing the function
// returned by MakeFunc.
// The first three words of this type must be kept in sync with
// methodValue and runtime.reflectMethodValue.
// Any changes should be reflected in all three.
struct MakeFuncImpl {
    make_func_ctxt: MakeFuncCtxt,
    ftyp: &FuncType,
    fn: ([Value]) -> [Value],
}

//x:linkname make_func reflect.MakeFunc
// make_func returns a new function of the given `Type`
// that wraps the function fn. When called, that new function
// does the following:
// - converts its arguments to a slice of Values.
// - runs results := fn(args).
// - returns the results as a slice of Values, one per formal result.
// The implementation fn can assume that the argument `Value` slice
// has the number and type of arguments given by typ.
// If typ describes a variadic function, the final Value is itself
// a slice representing the variadic arguments, as in the
// body of a variadic function. The result Value slice returned by fn
// must have the number and type of results given by typ.
// The `Value.call` method allows the caller to invoke a typed function
// in terms of Values; in contrast, MakeFunc allows the caller to implement
// a typed function in terms of Values.
// The Examples section of the documentation includes an illustration
// of how to use MakeFunc to build a swap function for different types.
export function make_func(mutable typ: Type, fn: ([Value]) -> [Value]) -> Value {
    let t = typ.common()
    typ = to_type(t)
    if typ.kind() != FUNC {
        panic("reflect: call of MakeFunc with non-Func type")
    }
    let ftyp = t as unsafe::Pointer as &FuncType
    let code = abi::func_pcabi0(make_func_stub)
    let (_, _, abid) = func_layout_inner(ftyp, nil)
    let impl = &MakeFuncImpl { make_func_ctxt: MakeFuncCtxt { fn: code, stack: abid.stack_ptrs, arg_len: abid.stack_call_args_size, reg_ptrs: abid.in_reg_ptrs }, ftyp: ftyp, fn: fn }
    return Value { typ_: t, ptr: impl as unsafe::Pointer, flag: FUNC as Flag }
}

//x:linkname make_func_stub reflect.makeFuncStub
// make_func_stub is an assembly function that is the code half of
// the function returned from MakeFunc. It expects a *callReflectFunc
// as its context register, and its job is to invoke callReflect(ctxt, frame)
// where ctxt is the context register and frame is a pointer to the first
// word in the passed-in argument frame.
extern function make_func_stub()

// The first 3 words of this type must be kept in sync with
// makeFuncImpl and runtime.reflectMethodValue.
// Any changes should be reflected in all three.
struct MethodValue {
    make_func_ctxt: MakeFuncCtxt,
    method: integer,
    rcvr: Value,
}

//x:linkname make_method_value reflect.makeMethodValue
// make_method_value converts v from the rcvr+method index representation
// of a method value to an actual method func value, which is
// basically the receiver value with a special bit set, into a true
// func value - a value holding an actual func. The output is
// semantically equivalent to the input as far as the user of package
// reflect can tell, but the true func representation can be handled
// by code like Convert and Interface and Assign.
function make_method_value(op: string, v: Value) -> Value {
    if v.flag & FLAG_METHOD == 0 {
        panic("reflect: internal error: invalid use of makeMethodValue")
    }
    let mutable fl = v.flag & (FLAG_RO | FLAG_ADDR | FLAG_INDIR)
    fl |= v.typ().kind() as Flag
    let rcvr = Value { typ_: v.typ(), ptr: v.ptr, flag: fl }
    let mutable ftyp = assert_as<&Rtype>(v.type()) as unsafe::Pointer as &FuncType
    let code = method_value_call_code_ptr_inner()
    let (_, _, abid) = func_layout_inner(ftyp, nil)
    let fv = &MethodValue { make_func_ctxt: MakeFuncCtxt { fn: code, stack: abid.stack_ptrs, arg_len: abid.stack_call_args_size, reg_ptrs: abid.in_reg_ptrs }, method: (v.flag as integer) >> FLAG_METHOD_SHIFT, rcvr: rcvr }
    method_receiver(op, fv.rcvr, fv.method)
    return Value { typ_: ftyp.type.common(), ptr: fv as unsafe::Pointer, flag: (v.flag & FLAG_RO) | (FUNC as Flag) }
}

//x:linkname method_value_call_code_ptr_inner reflect.methodValueCallCodePtr
function method_value_call_code_ptr_inner() -> uintptr {
    return abi::func_pcabi0(method_value_call)
}

//x:linkname method_value_call reflect.methodValueCall
// method_value_call is an assembly function that is the code half of
// the function returned from makeMethodValue. It expects a *methodValue
// as its context register, and its job is to invoke callMethod(ctxt, frame)
// where ctxt is the context register and frame is a pointer to the first
// word in the passed-in argument frame.
extern function method_value_call()

// This structure must be kept in sync with runtime.reflectMethodValue.
// Any changes should be reflected in all both.
struct MakeFuncCtxt {
    fn: uintptr,
    stack: &BitVector,
    arg_len: uintptr,
    reg_ptrs: abi::IntArgRegBitmap,
}

//x:linkname move_make_func_arg_ptrs reflect.moveMakeFuncArgPtrs
// move_make_func_arg_ptrs uses ctxt.regPtrs to copy integer pointer arguments
// in args.Ints to args.Ptrs where the GC can see them.
// This is similar to what reflectcallmove does in the runtime, except
// that happens on the return path, whereas this happens on the call path.
// nosplit because pointers are being held in uintptr slots in args, so
// having our stack scanned now could lead to accidentally freeing
// memory.
//x:nosplit
function move_make_func_arg_ptrs(mutable ctxt: &MakeFuncCtxt, args: &abi::RegArgs) {
    for (i, arg) in args.ints {
        let mutable ptr = add(unsafe::slice_data(args.ptrs[..]) as unsafe::Pointer, (i as uintptr) * goarch::PTR_SIZE, "always in [0:IntArgRegs]") as &uintptr
        if ctxt.reg_ptrs.get(i) {
            *ptr = arg
        } else {
            *ptr = 0
        }
    }
}
