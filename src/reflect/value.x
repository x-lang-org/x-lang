// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/reflect/value.x
module reflect

import errors
import internal.abi
import internal.goarch
import internal.strconv
import internal.unsafeheader
import iter
import math
import runtime
import unsafe

// Value is the reflection interface to a Go value.
// Not all methods apply to all kinds of values. Restrictions,
// if any, are noted in the documentation for each method.
// Use the Kind method to find out the kind of value before
// calling kind-specific methods. Calling a method
// inappropriate to the kind of type causes a run time panic.
// The zero Value represents no value.
// Its `Value.is_valid` method returns false, its Kind method returns `INVALID`,
// its String method returns "<invalid Value>", and all other methods panic.
// Most functions and methods never return an invalid value.
// If one does, its documentation states the conditions explicitly.
// A Value can be used concurrently by multiple tasks provided that
// the underlying Go value can be used concurrently for the equivalent
// direct operations.
// To compare two Values, compare the results of the Interface method.
// Using == on two Values does not compare the underlying values
// they represent.
export struct Value {
    typ_: &abi::Type,
    ptr: unsafe::Pointer,
    flag: Flag,
}

function (self_recv: Value).must_be(expected: Kind) {
    self_recv.flag.must_be(expected)
}

function (self_recv: Value).must_be_assignable() {
    self_recv.flag.must_be_assignable()
}

function (self_recv: Value).must_be_assignable_slow() {
    self_recv.flag.must_be_assignable_slow()
}

function (self_recv: Value).must_be_exported() {
    self_recv.flag.must_be_exported()
}

function (self_recv: Value).must_be_exported_slow() {
    self_recv.flag.must_be_exported_slow()
}

function (self_recv: Value).panic_not_map() {
    self_recv.flag.panic_not_map()
}

function (self_recv: Value).ro() -> Flag {
    return self_recv.flag.ro()
}

type Flag = uintptr

const FLAG_KIND_WIDTH = 5

const FLAG_KIND_MASK: Flag = (1 << FLAG_KIND_WIDTH) - 1

const FLAG_STICKY_RO: Flag = 1 << 5

const FLAG_EMBED_RO: Flag = 1 << 6

const FLAG_INDIR: Flag = 1 << 7

const FLAG_ADDR: Flag = 1 << 8

const FLAG_METHOD: Flag = 1 << 9

const FLAG_METHOD_SHIFT = 10

const FLAG_RO: Flag = FLAG_STICKY_RO | FLAG_EMBED_RO

function (f: Flag).kind() -> Kind {
    return (f & FLAG_KIND_MASK) as Kind
}

function (f: Flag).ro() -> Flag {
    if f & FLAG_RO != 0 {
        return FLAG_STICKY_RO
    }
    return 0
}

// Value.typ returns the *abi.Type stored in the Value. This method is fast,
// but it doesn't always return the correct type for the Value.
// See abiType and Type, which do return the correct type.
function (v: Value).typ() -> &abi::Type {
    return abi::no_escape(v.typ_ as unsafe::Pointer) as &abi::Type
}

// Value.pointer_inner returns the underlying pointer represented by v.
// v.Kind() must be Pointer, Map, Chan, Func, or UnsafePointer
// if v.Kind() == Pointer, the base type must not be not-in-heap.
function (v: Value).pointer_inner() -> unsafe::Pointer {
    if v.typ().size() != goarch::PTR_SIZE or not v.typ().pointers() {
        panic("can't call pointer on a non-pointer Value")
    }
    if v.flag & FLAG_INDIR != 0 {
        return *(v.ptr as &unsafe::Pointer)
    }
    return v.ptr
}

//x:linkname pack_eface reflect.packEface
// pack_eface converts v to the empty interface.
function pack_eface(v: Value) -> any {
    return *((&abi::EmptyInterface { type: v.typ(), data: pack_eface_data(v) }) as unsafe::Pointer as &any)
}

//x:linkname pack_eface_data reflect.packEfaceData
// pack_eface_data is a helper that packs the Data part of an interface,
// if v were to be stored in an interface.
function pack_eface_data(v: Value) -> unsafe::Pointer {
    let mutable t = v.typ()
    when {
        not t.is_direct_iface() => {
            if v.flag & FLAG_INDIR == 0 {
                panic("bad indir")
            }
            let mutable ptr = v.ptr
            if v.flag & FLAG_ADDR != 0 {
                let c = unsafe_new(t)
                typedmemmove(t, c, ptr)
                ptr = c
            }
            return ptr
        }
        v.flag & FLAG_INDIR != 0 => {
            return *(v.ptr as &unsafe::Pointer)
        }
        _ => {
            return v.ptr
        }
    }
}

//x:linkname unpack_eface reflect.unpackEface
// unpack_eface converts the empty interface i to a Value.
function unpack_eface(mutable i: any) -> Value {
    let e = (&i) as unsafe::Pointer as &abi::EmptyInterface
    let mutable t = e.type
    if t == nil {
        return Value {}
    }
    let mutable f = t.kind() as Flag
    if not t.is_direct_iface() {
        f |= FLAG_INDIR
    }
    return Value { typ_: t, ptr: e.data, flag: f }
}

// A ValueError occurs when a Value method is invoked on
// a `Value` that does not support it. Such cases are documented
// in the description of each method.
export struct ValueError {
    export method: string,
    export kind: Kind,
}

export function (e: &ValueError).error() -> string {
    if e.kind == 0 {
        return "reflect: call of " + e.method + " on zero Value"
    }
    return "reflect: call of " + e.method + " on " + e.kind.string() + " Value"
}

//x:linkname value_method_name reflect.valueMethodName
// value_method_name returns the name of the exported calling method on Value.
function value_method_name() -> string {
    let pc: [uintptr; 5] = ([uintptr; 5])::zero()
    let n = runtime::callers(1, pc[..])
    let mutable frames = runtime::callers_frames(pc[..<n])
    let mutable frame = runtime::Frame {}
    {
        let mutable more = true
        while more {
            const PREFIX = "reflect.Value."
            (frame, more) = frames.next()
            let name = frame.function
            if name.length() > PREFIX.length() and name[..<PREFIX.length()] == PREFIX {
                let method_name = name[PREFIX.length()..]
                if method_name.length() > 0 and 'a' <= method_name[0] and method_name[0] <= 'z' {
                    when method_name is {
                        "must_be" | "must_be_assignable" | "must_be_assignable_slow" | "must_be_exported" | "must_be_exported_slow" | "panic_not_map" | "ro" | "typ" | "pointer_inner" | "panic_not_bool" | "bytes_slow" | "runes" | "call_inner" | "cap_non_slice" | "len_non_slice" | "recv_inner" | "send_inner" | "set_runes" | "string_non_string" | "type_slow" | "abi_type" | "abi_type_slow" | "grow_inner" | "extend_slice" | "assign_to" => {
                        }
                        _ => {
                            return name
                        }
                    }
                }
            }
        }
    }
    return "unknown method"
}

// NonEmptyInterface is the header for an interface value with methods.
struct NonEmptyInterface {
    itab: &abi::ITab,
    word: unsafe::Pointer,
}

// Flag.must_be panics if f's kind is not expected.
// Making this a method on flag instead of on Value
// (and embedding flag in Value) means that we can write
// the very clear v.mustBe(Bool) and have it compile into
// v.flag.mustBe(Bool), which will only bother to copy the
// single important word for the receiver.
function (f: Flag).must_be(expected: Kind) {
    if (f & FLAG_KIND_MASK) as Kind != expected {
        panic(&ValueError { method: value_method_name(), kind: f.kind() })
    }
}

// Flag.must_be_exported panics if f records that the value was obtained using
// an unexported field.
function (f: Flag).must_be_exported() {
    if f == 0 or f & FLAG_RO != 0 {
        f.must_be_exported_slow()
    }
}

function (f: Flag).must_be_exported_slow() {
    if f == 0 {
        panic(&ValueError { method: value_method_name(), kind: INVALID })
    }
    if f & FLAG_RO != 0 {
        panic("reflect: " + value_method_name() + " using value obtained using unexported field")
    }
}

// Flag.must_be_assignable panics if f records that the value is not assignable,
// which is to say that either it was obtained using an unexported field
// or it is not addressable.
function (f: Flag).must_be_assignable() {
    if f & FLAG_RO != 0 or f & FLAG_ADDR == 0 {
        f.must_be_assignable_slow()
    }
}

function (f: Flag).must_be_assignable_slow() {
    if f == 0 {
        panic(&ValueError { method: value_method_name(), kind: INVALID })
    }
    if f & FLAG_RO != 0 {
        panic("reflect: " + value_method_name() + " using value obtained using unexported field")
    }
    if f & FLAG_ADDR == 0 {
        panic("reflect: " + value_method_name() + " using unaddressable value")
    }
}

// Value.addr returns a pointer value representing the address of v.
// It panics if `Value.can_addr` returns false.
// Addr is typically used to obtain a pointer to a struct field
// or slice element in order to call a method that requires a
// pointer receiver.
export function (v: Value).addr() -> Value {
    if v.flag & FLAG_ADDR == 0 {
        panic("reflect.Value.Addr of unaddressable value")
    }
    let fl = v.flag & FLAG_RO
    return Value { typ_: ptr_to_inner(v.typ()), ptr: v.ptr, flag: fl | (POINTER as Flag) }
}

// Value.bool returns v's underlying value.
// It panics if v's kind is not `BOOL`.
export function (v: Value).bool() -> boolean {
    if v.flag.kind() != BOOL {
        v.panic_not_bool()
    }
    return *(v.ptr as &boolean)
}

function (v: Value).panic_not_bool() {
    v.flag.must_be(BOOL)
}

//x:linkname bytes_type reflect.bytesType
let bytes_type = rtype_of(nil as [byte])

// Value.bytes returns v's underlying value.
// It panics if v's underlying value is not a slice of bytes or
// an addressable array of bytes.
export function (v: Value).bytes() -> [byte] {
    if v.typ_ == bytes_type {
        return *(v.ptr as &[byte])
    }
    return v.bytes_slow()
}

function (v: Value).bytes_slow() -> [byte] {
    when v.flag.kind() is {
        SLICE => {
            if v.typ().elem().kind() != abi::UINT8 {
                panic("reflect.Value.Bytes of non-byte slice")
            }
            return *(v.ptr as &[byte])
        }
        ARRAY => {
            if v.typ().elem().kind() != abi::UINT8 {
                panic("reflect.Value.Bytes of non-byte array")
            }
            if not v.can_addr() {
                panic("reflect.Value.Bytes of unaddressable byte array")
            }
            let p = v.ptr as &byte
            let n = (v.typ() as unsafe::Pointer as &ArrayType).len as integer
            return unsafe::slice(p, n)
        }
    }
    panic(&ValueError { method: "reflect.Value.Bytes", kind: v.flag.kind() })
}

// Value.characters returns v's underlying value.
// It panics if v's underlying value is not a slice of characters (int32s).
function (v: Value).runes() -> [character] {
    v.flag.must_be(SLICE)
    if v.typ().elem().kind() != abi::INT32 {
        panic("reflect.Value.Bytes of non-rune slice")
    }
    return *(v.ptr as &[character])
}

// Value.can_addr reports whether the value's address can be obtained with `Value.addr`.
// Such values are called addressable. A value is addressable if it is
// an element of a slice, an element of an addressable array,
// a field of an addressable struct, or the result of dereferencing a pointer.
// If CanAddr returns false, calling `Value.addr` will panic.
export function (v: Value).can_addr() -> boolean {
    return v.flag & FLAG_ADDR != 0
}

// Value.can_set reports whether the value of v can be changed.
// A `Value` can be changed only if it is addressable and was not
// obtained by the use of unexported struct fields.
// If CanSet returns false, calling `Value.set` or any type-specific
// setter (e.g., `Value.set_bool`, `Value.set_int`) will panic.
export function (v: Value).can_set() -> boolean {
    return v.flag & (FLAG_ADDR | FLAG_RO) == FLAG_ADDR
}

// Value.call calls the function v with the input arguments in.
// For example, if in.length() == 3, v.Call(in) represents the Go call v(in[0], in[1], in[2]).
// Call panics if v's Kind is not `FUNC`.
// It returns the output results as Values.
// As in Go, each input argument must be assignable to the
// type of the function's corresponding input parameter.
// If v is a variadic function, Call creates the variadic slice parameter
// itself, copying in the corresponding values.
// It panics if the Value was obtained by accessing unexported struct fields.
export function (v: Value).call(in: [Value]) -> [Value] {
    v.flag.must_be(FUNC)
    v.flag.must_be_exported()
    return v.call_inner("call", in)
}

// Value.call_slice calls the variadic function v with the input arguments in,
// assigning the slice in[in.length()-1] to v's final variadic argument.
// For example, if in.length() == 3, v.CallSlice(in) represents the Go call v(in[0], in[1], in[2]...).
// CallSlice panics if v's Kind is not `FUNC` or if v is not variadic.
// It returns the output results as Values.
// As in Go, each input argument must be assignable to the
// type of the function's corresponding input parameter.
// It panics if the Value was obtained by accessing unexported struct fields.
export function (v: Value).call_slice(in: [Value]) -> [Value] {
    v.flag.must_be(FUNC)
    v.flag.must_be_exported()
    return v.call_inner("CallSlice", in)
}

//x:linkname call_gc_inner reflect.callGC
let mutable call_gc_inner: boolean

const DEBUG_REFLECT_CALL = false

function (v: Value).call_inner(op: string, mutable in: [Value]) -> [Value] {
    let mutable t = v.typ() as unsafe::Pointer as &FuncType
    let mutable fn: unsafe::Pointer = nil
    let mutable rcvr = Value {}
    let mutable rcvrtype: &abi::Type = nil
    if v.flag & FLAG_METHOD != 0 {
        rcvr = v
        (rcvrtype, t, fn) = method_receiver(op, v, (v.flag as integer) >> FLAG_METHOD_SHIFT)
    } else if v.flag & FLAG_INDIR != 0 {
        fn = *(v.ptr as &unsafe::Pointer)
    } else {
        fn = v.ptr
    }
    if fn == nil {
        panic("reflect.Value.Call: call of nil function")
    }
    let is_slice = op == "CallSlice"
    let mutable n = t.num_in()
    let is_variadic = t.is_variadic()
    if is_slice {
        if not is_variadic {
            panic("reflect: CallSlice of non-variadic function")
        }
        if in.length() < n {
            panic("reflect: CallSlice with too few input arguments")
        }
        if in.length() > n {
            panic("reflect: CallSlice with too many input arguments")
        }
    } else {
        if is_variadic {
            n -= 1
        }
        if in.length() < n {
            panic("reflect: Call with too few input arguments")
        }
        if not is_variadic and in.length() > n {
            panic("reflect: Call with too many input arguments")
        }
    }
    for x in in {
        if x.kind() == INVALID {
            panic("reflect: " + op + " using zero Value argument")
        }
    }
    {
        let mutable i = 0
        while i < n {
            {
                let xt = in[i].type()
                let targ = t.in(i)
                if not xt.assignable_to(to_r_type(targ)) {
                    panic("reflect: " + op + " using " + xt.string() + " as type " + string_for(targ))
                }
            }
            i += 1
        }
    }
    if not is_slice and is_variadic {
        let m = in.length() - n
        let slice = make_slice(to_r_type(t.in(n)), m, m)
        let elem = to_r_type(t.in(n)).elem()
        {
            let mutable i = 0
            while i < m {
                let x = in[n + i]
                {
                    let xt = x.type()
                    if not xt.assignable_to(elem) {
                        panic("reflect: cannot use " + xt.string() + " as type " + elem.string() + " in " + op)
                    }
                }
                slice.index(i).set(x)
                i += 1
            }
        }
        let orig_in = in
        in = ([Value])::with_length(n + 1)
        in[..<n].copy_from(orig_in)
        in[n] = slice
    }
    let nin = in.length()
    if nin != t.num_in() {
        panic("reflect.Value.Call: wrong argument count")
    }
    let nout = t.num_out()
    let mutable reg_args = abi::RegArgs {}
    let (mutable frametype, mutable frame_pool, mutable abid) = func_layout_inner(t, rcvrtype)
    let mutable stack_args: unsafe::Pointer = nil
    if frametype.size() != 0 {
        if nout == 0 {
            stack_args = assert_as<unsafe::Pointer>(frame_pool.get())
        } else {
            stack_args = unsafe_new(frametype)
        }
    }
    let mutable frame_size = frametype.size()
    if DEBUG_REFLECT_CALL {
        println("reflect.call", string_for(&t.type))
        abid.dump()
    }
    let mutable in_start = 0
    if rcvrtype != nil {
        {
            let st = abid.call.steps[0]
            when st.kind is {
                ABI_STEP_STACK => {
                    store_rcvr(rcvr, stack_args)
                }
                ABI_STEP_POINTER => {
                    store_rcvr(rcvr, (&reg_args.ptrs[st.ireg]) as unsafe::Pointer)
                    {
                        store_rcvr(rcvr, (&reg_args.ints[st.ireg]) as unsafe::Pointer)
                    }
                }
                ABI_STEP_INT_REG => {
                    store_rcvr(rcvr, (&reg_args.ints[st.ireg]) as unsafe::Pointer)
                }
                ABI_STEP_FLOAT_REG => {
                    store_rcvr(rcvr, (&reg_args.floats[st.freg]) as unsafe::Pointer)
                }
                _ => {
                    panic("unknown ABI parameter kind")
                }
            }
        }
        in_start = 1
    }
    for (i, v) in in {
        v.flag.must_be_exported()
        let mutable targ = to_r_type(t.in(i))
        v = v.assign_to("reflect.Value.Call", &targ.t, nil)
        label 'steps_loop:
        for st in abid.call.steps_for_value(i + in_start) {
            when st.kind is {
                ABI_STEP_STACK => {
                    let addr = add(stack_args, st.stk_off, "precomputed stack arg offset")
                    if v.flag & FLAG_INDIR != 0 {
                        typedmemmove(&targ.t, addr, v.ptr)
                    } else {
                        *(addr as &unsafe::Pointer) = v.ptr
                    }
                    break 'steps_loop
                }
                ABI_STEP_INT_REG | ABI_STEP_POINTER => {
                    if v.flag & FLAG_INDIR != 0 {
                        let offset = add(v.ptr, st.offset, "precomputed value offset")
                        if st.kind == ABI_STEP_POINTER {
                            reg_args.ptrs[st.ireg] = *(offset as &unsafe::Pointer)
                        }
                        int_to_reg(&reg_args, st.ireg, st.size, offset)
                    } else {
                        if st.kind == ABI_STEP_POINTER {
                            reg_args.ptrs[st.ireg] = v.ptr
                        }
                        reg_args.ints[st.ireg] = v.ptr as uintptr
                    }
                }
                ABI_STEP_FLOAT_REG => {
                    if v.flag & FLAG_INDIR == 0 {
                        panic("attempted to copy pointer to FP register")
                    }
                    let offset = add(v.ptr, st.offset, "precomputed value offset")
                    float_to_reg(&reg_args, st.freg, st.size, offset)
                }
                _ => {
                    panic("unknown ABI part kind")
                }
            }
        }
    }
    frame_size = align(frame_size, goarch::PTR_SIZE)
    frame_size += abid.spill
    reg_args.return_is_ptr = abid.out_reg_ptrs
    if DEBUG_REFLECT_CALL {
        reg_args.dump()
    }
    if call_gc_inner {
        runtime::gc()
    }
    call(frametype, fn, stack_args, frametype.size() as uint32, abid.ret_offset as uint32, frame_size as uint32, &reg_args)
    if call_gc_inner {
        runtime::gc()
    }
    let mutable ret: [Value] = nil
    if nout == 0 {
        if stack_args != nil {
            typedmemclr(frametype, stack_args)
            frame_pool.put(stack_args)
        }
    } else {
        if stack_args != nil {
            typedmemclrpartial(frametype, stack_args, 0, abid.ret_offset)
        }
        ret = ([Value])::with_length(nout)
        {
            let mutable i = 0
            while i < nout {
                let mutable tv = t.out(i)
                if tv.size() == 0 {
                    ret[i] = zero(to_r_type(tv))
                    i += 1
                    continue
                }
                let steps = abid.ret.steps_for_value(i)
                {
                    let st = steps[0]
                    if st.kind == ABI_STEP_STACK {
                        let fl = FLAG_INDIR | (tv.kind() as Flag)
                        ret[i] = Value { typ_: tv, ptr: add(stack_args, st.stk_off, "tv.Size() != 0"), flag: fl }
                        i += 1
                        continue
                    }
                }
                if tv.is_direct_iface() {
                    if steps[0].kind != ABI_STEP_POINTER {
                        print("kind=", steps[0].kind, ", type=", string_for(tv), "\n")
                        panic("mismatch between ABI description and types")
                    }
                    ret[i] = Value { typ_: tv, ptr: reg_args.ptrs[steps[0].ireg], flag: tv.kind() as Flag }
                    i += 1
                    continue
                }
                let s = unsafe_new(tv)
                for st in steps {
                    when st.kind is {
                        ABI_STEP_INT_REG => {
                            let offset = add(s, st.offset, "precomputed value offset")
                            int_from_reg(&reg_args, st.ireg, st.size, offset)
                        }
                        ABI_STEP_POINTER => {
                            let s = add(s, st.offset, "precomputed value offset")
                            *(s as &unsafe::Pointer) = reg_args.ptrs[st.ireg]
                        }
                        ABI_STEP_FLOAT_REG => {
                            let offset = add(s, st.offset, "precomputed value offset")
                            float_from_reg(&reg_args, st.freg, st.size, offset)
                        }
                        ABI_STEP_STACK => {
                            panic("register-based return value has stack component")
                        }
                        _ => {
                            panic("unknown ABI part kind")
                        }
                    }
                }
                ret[i] = Value { typ_: tv, ptr: s, flag: FLAG_INDIR | (tv.kind() as Flag) }
                i += 1
            }
        }
    }
    return ret
}

//x:linkname call_reflect reflect.callReflect
// call_reflect is the call implementation used by a function
// returned by MakeFunc. In many ways it is the opposite of the
// method Value.call above. The method above converts a call using Values
// into a call of a function with a concrete argument frame, while
// callReflect converts a call of a function with a concrete argument
// frame into a call using Values.
// It is in this file so that it can be next to the call method above.
// The remainder of the MakeFunc implementation is in makefunc.go.
// NOTE: This function must be marked as a "wrapper" in the generated code,
// so that the linker can make it work correctly for panic and recover.
// The gc compilers know to do that for the name "reflect.callReflect".
// ctxt is the "closure" generated by MakeFunc.
// frame is a pointer to the arguments to that closure on the stack.
// retValid points to a boolean which should be set when the results
// section of frame is set.
// regs contains the argument values passed in registers and will contain
// the values returned from ctxt.fn in registers.
function call_reflect(ctxt: &MakeFuncImpl, frame: unsafe::Pointer, mutable ret_valid: &boolean, mutable regs: &abi::RegArgs) {
    if call_gc_inner {
        runtime::gc()
    }
    let mutable ftyp = ctxt.ftyp
    let f = ctxt.fn
    let (_, _, mutable abid) = func_layout_inner(ftyp, nil)
    let ptr = frame
    let mutable in = ([Value])::with_capacity(ftyp.in_count as integer)
    for (i, typ) in ftyp.in_slice() {
        if typ.size() == 0 {
            in = in.appending(zero(to_r_type(typ)))
            continue
        }
        let mutable v = Value { typ_: typ, ptr: nil, flag: typ.kind() as Flag }
        let steps = abid.call.steps_for_value(i)
        {
            let st = steps[0]
            if st.kind == ABI_STEP_STACK {
                if not typ.is_direct_iface() {
                    v.ptr = unsafe_new(typ)
                    if typ.size() > 0 {
                        typedmemmove(typ, v.ptr, add(ptr, st.stk_off, "typ.size > 0"))
                    }
                    v.flag |= FLAG_INDIR
                } else {
                    v.ptr = *(add(ptr, st.stk_off, "1-ptr") as &unsafe::Pointer)
                }
            } else {
                if not typ.is_direct_iface() {
                    v.flag |= FLAG_INDIR
                    v.ptr = unsafe_new(typ)
                    for st in steps {
                        when st.kind is {
                            ABI_STEP_INT_REG => {
                                let offset = add(v.ptr, st.offset, "precomputed value offset")
                                int_from_reg(regs, st.ireg, st.size, offset)
                            }
                            ABI_STEP_POINTER => {
                                let s = add(v.ptr, st.offset, "precomputed value offset")
                                *(s as &unsafe::Pointer) = regs.ptrs[st.ireg]
                            }
                            ABI_STEP_FLOAT_REG => {
                                let offset = add(v.ptr, st.offset, "precomputed value offset")
                                float_from_reg(regs, st.freg, st.size, offset)
                            }
                            ABI_STEP_STACK => {
                                panic("register-based return value has stack component")
                            }
                            _ => {
                                panic("unknown ABI part kind")
                            }
                        }
                    }
                } else {
                    if steps[0].kind != ABI_STEP_POINTER {
                        print("kind=", steps[0].kind, ", type=", string_for(typ), "\n")
                        panic("mismatch between ABI description and types")
                    }
                    v.ptr = regs.ptrs[steps[0].ireg]
                }
            }
        }
        in = in.appending(v)
    }
    let out = f(in)
    let num_out = ftyp.num_out()
    if out.length() != num_out {
        panic("reflect: wrong return count from function created by MakeFunc")
    }
    if num_out > 0 {
        for (i, typ) in ftyp.out_slice() {
            let mutable v = out[i]
            if v.typ() == nil {
                panic("reflect: function created by MakeFunc using " + func_name(f) + " returned zero Value")
            }
            if v.flag & FLAG_RO != 0 {
                panic("reflect: function created by MakeFunc using " + func_name(f) + " returned value obtained from unexported field")
            }
            if typ.size() == 0 {
                continue
            }
            v = v.assign_to("reflect.MakeFunc", typ, nil)
            label 'steps_loop:
            for st in abid.ret.steps_for_value(i) {
                when st.kind is {
                    ABI_STEP_STACK => {
                        let addr = add(ptr, st.stk_off, "precomputed stack arg offset")
                        if v.flag & FLAG_INDIR != 0 {
                            memmove(addr, v.ptr, st.size)
                        } else {
                            *(addr as &uintptr) = v.ptr as uintptr
                        }
                        break 'steps_loop
                    }
                    ABI_STEP_INT_REG | ABI_STEP_POINTER => {
                        if v.flag & FLAG_INDIR != 0 {
                            let offset = add(v.ptr, st.offset, "precomputed value offset")
                            int_to_reg(regs, st.ireg, st.size, offset)
                        } else {
                            regs.ints[st.ireg] = v.ptr as uintptr
                        }
                    }
                    ABI_STEP_FLOAT_REG => {
                        if v.flag & FLAG_INDIR == 0 {
                            panic("attempted to copy pointer to FP register")
                        }
                        let offset = add(v.ptr, st.offset, "precomputed value offset")
                        float_to_reg(regs, st.freg, st.size, offset)
                    }
                    _ => {
                        panic("unknown ABI part kind")
                    }
                }
            }
        }
    }
    *ret_valid = true
    runtime::keep_alive(out)
    runtime::keep_alive(ctxt)
}

//x:linkname method_receiver reflect.methodReceiver
// method_receiver returns information about the receiver
// described by v. The Value v may or may not have the
// flagMethod bit set, so the kind cached in v.flag should
// not be used.
// The return value rcvrtype gives the method's actual receiver type.
// The return value t gives the method type signature (without the receiver).
// The return value fn is a pointer to the method code.
function method_receiver(op: string, v: Value, method_index: integer) -> (&abi::Type, &FuncType, unsafe::Pointer) {
    let mutable rcvrtype: &abi::Type = nil
    let mutable t: &FuncType = nil
    let mutable fn: unsafe::Pointer = nil
    let i = method_index
    if v.typ().kind() == abi::INTERFACE {
        let mutable tt = v.typ() as unsafe::Pointer as &InterfaceType
        if i as uint >= tt.interface_type.methods.length() as uint {
            panic("reflect: internal error: invalid method index")
        }
        let m = &tt.interface_type.methods[i]
        if not tt.name_off(m.name).is_exported() {
            panic("reflect: " + op + " of unexported method")
        }
        let mutable iface = v.ptr as &NonEmptyInterface
        if iface.itab == nil {
            panic("reflect: " + op + " of method on nil interface value")
        }
        rcvrtype = iface.itab.type
        fn = (&unsafe::slice(&iface.itab.fun[0], i + 1)[i]) as unsafe::Pointer
        t = tt.type_off(m.typ) as unsafe::Pointer as &FuncType
    } else {
        rcvrtype = v.typ()
        let ms = v.typ().exported_methods()
        if i as uint >= ms.length() as uint {
            panic("reflect: internal error: invalid method index")
        }
        let m = ms[i]
        if not name_off_for(v.typ(), m.name).is_exported() {
            panic("reflect: " + op + " of unexported method")
        }
        let mutable ifn = text_off_for(v.typ(), m.ifn)
        fn = (&ifn) as unsafe::Pointer
        t = type_off_for(v.typ(), m.mtyp) as unsafe::Pointer as &FuncType
    }
    return (rcvrtype, t, fn)
}

//x:linkname store_rcvr reflect.storeRcvr
// v is a method receiver. Store at p the word which is used to
// encode that receiver at the start of the argument list.
// Reflect uses the "interface" calling convention for
// methods, which always uses one word to record the receiver.
function store_rcvr(v: Value, p: unsafe::Pointer) {
    let mutable t = v.typ()
    if t.kind() == abi::INTERFACE {
        let iface = v.ptr as &NonEmptyInterface
        *(p as &unsafe::Pointer) = iface.word
    } else if v.flag & FLAG_INDIR != 0 and t.is_direct_iface() {
        *(p as &unsafe::Pointer) = *(v.ptr as &unsafe::Pointer)
    } else {
        *(p as &unsafe::Pointer) = v.ptr
    }
}

// align returns the result of rounding x up to a multiple of n.
// n must be a power of two.
function align(x: uintptr, n: uintptr) -> uintptr {
    return (x + n - 1) & ~(n - 1)
}

//x:linkname call_method reflect.callMethod
// call_method is the call implementation used by a function returned
// by makeMethodValue (used by v.Method(i).Interface()).
// It is a streamlined version of the usual reflect call: the caller has
// already laid out the argument frame for us, so we don't have
// to deal with individual Values for each argument.
// It is in this file so that it can be next to the two similar functions above.
// The remainder of the makeMethodValue implementation is in makefunc.go.
// NOTE: This function must be marked as a "wrapper" in the generated code,
// so that the linker can make it work correctly for panic and recover.
// The gc compilers know to do that for the name "reflect.callMethod".
// ctxt is the "closure" generated by makeMethodValue.
// frame is a pointer to the arguments to that closure on the stack.
// retValid points to a boolean which should be set when the results
// section of frame is set.
// regs contains the argument values passed in registers and will contain
// the values returned from ctxt.fn in registers.
function call_method(ctxt: &MethodValue, frame: unsafe::Pointer, mutable ret_valid: &boolean, regs: &abi::RegArgs) {
    let rcvr = ctxt.rcvr
    let (rcvr_type, mutable value_func_type, method_fn) = method_receiver("call", rcvr, ctxt.method)
    let (_, _, mutable value_abi) = func_layout_inner(value_func_type, nil)
    let value_frame = frame
    let mutable value_regs = regs
    let (mutable method_frame_type, mutable method_frame_pool, mutable method_abi) = func_layout_inner(value_func_type, rcvr_type)
    let method_frame = assert_as<unsafe::Pointer>(method_frame_pool.get())
    let mutable method_regs = abi::RegArgs {}
    {
        let st = method_abi.call.steps[0]
        when st.kind is {
            ABI_STEP_STACK => {
                store_rcvr(rcvr, method_frame)
            }
            ABI_STEP_POINTER => {
                store_rcvr(rcvr, (&method_regs.ptrs[st.ireg]) as unsafe::Pointer)
                {
                    store_rcvr(rcvr, (&method_regs.ints[st.ireg]) as unsafe::Pointer)
                }
            }
            ABI_STEP_INT_REG => {
                store_rcvr(rcvr, (&method_regs.ints[st.ireg]) as unsafe::Pointer)
            }
            ABI_STEP_FLOAT_REG => {
                store_rcvr(rcvr, (&method_regs.floats[st.freg]) as unsafe::Pointer)
            }
            _ => {
                panic("unknown ABI parameter kind")
            }
        }
    }
    for (i, t) in value_func_type.in_slice() {
        let value_steps = value_abi.call.steps_for_value(i)
        let method_steps = method_abi.call.steps_for_value(i + 1)
        if value_steps.length() == 0 {
            if method_steps.length() != 0 {
                panic("method ABI and value ABI do not align")
            }
            continue
        }
        {
            let v_step = value_steps[0]
            if v_step.kind == ABI_STEP_STACK {
                let m_step = method_steps[0]
                if m_step.kind == ABI_STEP_STACK {
                    if v_step.size != m_step.size {
                        panic("method ABI and value ABI do not align")
                    }
                    typedmemmove(t, add(method_frame, m_step.stk_off, "precomputed stack offset"), add(value_frame, v_step.stk_off, "precomputed stack offset"))
                    continue
                }
                for m_step in method_steps {
                    let from = add(value_frame, v_step.stk_off + m_step.offset, "precomputed stack offset")
                    when m_step.kind is {
                        ABI_STEP_POINTER => {
                            method_regs.ptrs[m_step.ireg] = *(from as &unsafe::Pointer)
                            {
                                int_to_reg(&method_regs, m_step.ireg, m_step.size, from)
                            }
                        }
                        ABI_STEP_INT_REG => {
                            int_to_reg(&method_regs, m_step.ireg, m_step.size, from)
                        }
                        ABI_STEP_FLOAT_REG => {
                            float_to_reg(&method_regs, m_step.freg, m_step.size, from)
                        }
                        _ => {
                            panic("unexpected method step")
                        }
                    }
                }
                continue
            }
        }
        {
            let m_step = method_steps[0]
            if m_step.kind == ABI_STEP_STACK {
                for v_step in value_steps {
                    let to = add(method_frame, m_step.stk_off + v_step.offset, "precomputed stack offset")
                    when v_step.kind is {
                        ABI_STEP_POINTER => {
                            *(to as &unsafe::Pointer) = value_regs.ptrs[v_step.ireg]
                        }
                        ABI_STEP_INT_REG => {
                            int_from_reg(value_regs, v_step.ireg, v_step.size, to)
                        }
                        ABI_STEP_FLOAT_REG => {
                            float_from_reg(value_regs, v_step.freg, v_step.size, to)
                        }
                        _ => {
                            panic("unexpected value step")
                        }
                    }
                }
                continue
            }
        }
        if value_steps.length() != method_steps.length() {
            panic("method ABI and value ABI don't align")
        }
        for (i, v_step) in value_steps {
            let m_step = method_steps[i]
            if m_step.kind != v_step.kind {
                panic("method ABI and value ABI don't align")
            }
            when v_step.kind is {
                ABI_STEP_POINTER => {
                    method_regs.ptrs[m_step.ireg] = value_regs.ptrs[v_step.ireg]
                    {
                        method_regs.ints[m_step.ireg] = value_regs.ints[v_step.ireg]
                    }
                }
                ABI_STEP_INT_REG => {
                    method_regs.ints[m_step.ireg] = value_regs.ints[v_step.ireg]
                }
                ABI_STEP_FLOAT_REG => {
                    method_regs.floats[m_step.freg] = value_regs.floats[v_step.freg]
                }
                _ => {
                    panic("unexpected value step")
                }
            }
        }
    }
    let mutable method_frame_size = method_frame_type.size()
    method_frame_size = align(method_frame_size, goarch::PTR_SIZE)
    method_frame_size += method_abi.spill
    method_regs.return_is_ptr = method_abi.out_reg_ptrs
    call(method_frame_type, method_fn, method_frame, method_frame_type.size() as uint32, method_abi.ret_offset as uint32, method_frame_size as uint32, &method_regs)
    if value_regs != nil {
        *value_regs = method_regs
    }
    {
        let ret_size = method_frame_type.size() - method_abi.ret_offset
        if ret_size > 0 {
            let value_ret = add(value_frame, value_abi.ret_offset, "valueFrame's size > retOffset")
            let method_ret = add(method_frame, method_abi.ret_offset, "methodFrame's size > retOffset")
            memmove(value_ret, method_ret, ret_size)
        }
    }
    *ret_valid = true
    typedmemclr(method_frame_type, method_frame)
    method_frame_pool.put(method_frame)
    runtime::keep_alive(ctxt)
    runtime::keep_alive(value_regs)
}

//x:linkname func_name reflect.funcName
// func_name returns the name of f, for use in error messages.
function func_name(mutable f: ([Value]) -> [Value]) -> string {
    let pc = *((&f) as unsafe::Pointer as &uintptr)
    let mutable rf = runtime::func_for_pc(pc)
    if rf != nil {
        return rf.name()
    }
    return "closure"
}

// Value.cap returns v's capacity.
// It panics if v's Kind is not `ARRAY`, `CHAN`, `SLICE` or pointer to `ARRAY`.
export function (v: Value).cap() -> integer {
    if v.flag.kind() == SLICE {
        return (v.ptr as &unsafeheader::Slice).cap
    }
    return v.cap_non_slice()
}

function (v: Value).cap_non_slice() -> integer {
    let k = v.flag.kind()
    when k is {
        ARRAY => {
            return v.typ().len()
        }
        CHAN => {
            return chancap(v.pointer_inner())
        }
        PTR => {
            if v.typ().elem().kind() == abi::ARRAY {
                return v.typ().elem().len()
            }
            panic("reflect: call of reflect.Value.Cap on ptr to non-array Value")
        }
    }
    panic(&ValueError { method: "reflect.Value.Cap", kind: v.flag.kind() })
}

// Value.close closes the channel v.
// It panics if v's Kind is not `CHAN` or
// v is a receive-only channel.
export function (v: Value).close() {
    v.flag.must_be(CHAN)
    v.flag.must_be_exported()
    let tt = v.typ() as unsafe::Pointer as &ChanType
    if (tt.dir as ChanDir) & SEND_DIR == 0 {
        panic("reflect: close of receive-only channel")
    }
    chanclose(v.pointer_inner())
}

// Value.can_complex reports whether `Value.complex` can be used without panicking.
export function (v: Value).can_complex() -> boolean {
    when v.flag.kind() is {
        COMPLEX64 | COMPLEX128 => {
            return true
        }
        _ => {
            return false
        }
    }
}

// Value.complex returns v's underlying value, as a complex128.
// It panics if v's Kind is not `COMPLEX64` or `COMPLEX128`
export function (v: Value).complex() -> complex64 {
    let k = v.flag.kind()
    when k is {
        COMPLEX64 => {
            return (*(v.ptr as &complex32)) as complex64
        }
        COMPLEX128 => {
            return *(v.ptr as &complex64)
        }
    }
    panic(&ValueError { method: "reflect.Value.Complex", kind: v.flag.kind() })
}

// Value.elem returns the value that the interface v contains
// or that the pointer v points to.
// It panics if v's Kind is not `INTERFACE` or `POINTER`.
// It returns the zero Value if v is nil.
export function (v: Value).elem() -> Value {
    let k = v.flag.kind()
    when k is {
        INTERFACE => {
            let mutable x = unpack_eface(pack_iface_value_into_empty_iface(v))
            if x.flag != 0 {
                x.flag |= v.flag.ro()
            }
            return x
        }
        POINTER => {
            let mutable ptr = v.ptr
            if v.flag & FLAG_INDIR != 0 {
                if not v.typ().is_direct_iface() {
                    if not verify_not_in_heap_ptr(*(ptr as &uintptr)) {
                        panic("reflect: reflect.Value.Elem on an invalid notinheap pointer")
                    }
                }
                ptr = *(ptr as &unsafe::Pointer)
            }
            if ptr == nil {
                return Value {}
            }
            let tt = v.typ() as unsafe::Pointer as &PtrType
            let mutable typ = tt.ptr_type.elem
            let mutable fl = (v.flag & FLAG_RO) | FLAG_INDIR | FLAG_ADDR
            fl |= typ.kind() as Flag
            return Value { typ_: typ, ptr: ptr, flag: fl }
        }
    }
    panic(&ValueError { method: "reflect.Value.Elem", kind: v.flag.kind() })
}

// Value.field returns the i'th field of the struct v.
// It panics if v's Kind is not `STRUCT` or i is out of range.
export function (v: Value).field(i: integer) -> Value {
    if v.flag.kind() != STRUCT {
        panic(&ValueError { method: "reflect.Value.Field", kind: v.flag.kind() })
    }
    let mutable tt = v.typ() as unsafe::Pointer as &StructType
    if i as uint >= tt.struct_type.fields.length() as uint {
        panic("reflect: Field index out of range")
    }
    let mutable field = &tt.struct_type.fields[i]
    let mutable typ = field.typ
    let mutable fl = (v.flag & (FLAG_STICKY_RO | FLAG_INDIR | FLAG_ADDR)) | (typ.kind() as Flag)
    if not field.name.is_exported() {
        if field.embedded() {
            fl |= FLAG_EMBED_RO
        } else {
            fl |= FLAG_STICKY_RO
        }
    }
    if fl & FLAG_INDIR == 0 and typ.size() == 0 {
        return Value { typ_: typ, ptr: (&zero_val[0]) as unsafe::Pointer, flag: fl | FLAG_INDIR }
    }
    let ptr = add(v.ptr, field.offset, "same as non-reflect &v.field")
    return Value { typ_: typ, ptr: ptr, flag: fl }
}

// Value.field_by_index returns the nested field corresponding to index.
// It panics if evaluation requires stepping through a nil
// pointer or a field that is not a struct.
export function (mutable v: Value).field_by_index(index: [integer]) -> Value {
    if index.length() == 1 {
        return v.field(index[0])
    }
    v.flag.must_be(STRUCT)
    for (i, x) in index {
        if i > 0 {
            if v.kind() == POINTER and v.typ().elem().kind() == abi::STRUCT {
                if v.is_nil() {
                    panic("reflect: indirection through nil pointer to embedded struct")
                }
                v = v.elem()
            }
        }
        v = v.field(x)
    }
    return v
}

// Value.field_by_index_err returns the nested field corresponding to index.
// It returns an error if evaluation requires stepping through a nil
// pointer, but panics if it must step through a field that
// is not a struct.
export function (mutable v: Value).field_by_index_err(index: [integer]) -> (Value, Error) {
    if index.length() == 1 {
        return (v.field(index[0]), nil)
    }
    v.flag.must_be(STRUCT)
    for (i, x) in index {
        if i > 0 {
            if v.kind() == PTR and v.typ().elem().kind() == abi::STRUCT {
                if v.is_nil() {
                    return (Value {}, errors::new("reflect: indirection through nil pointer to embedded struct field " + name_for(v.typ().elem())))
                }
                v = v.elem()
            }
        }
        v = v.field(x)
    }
    return (v, nil)
}

// Value.field_by_name returns the struct field with the given name.
// It returns the zero Value if no field was found.
// It panics if v's Kind is not `STRUCT`.
export function (v: Value).field_by_name(name: string) -> Value {
    v.flag.must_be(STRUCT)
    {
        let (f, ok) = to_r_type(v.typ()).field_by_name(name)
        if ok {
            return v.field_by_index(f.index)
        }
    }
    return Value {}
}

// Value.field_by_name_func returns the struct field with a name
// that satisfies the match function.
// It panics if v's Kind is not `STRUCT`.
// It returns the zero Value if no field was found.
export function (v: Value).field_by_name_func(match: (string) -> boolean) -> Value {
    {
        let (f, ok) = to_r_type(v.typ()).field_by_name_func(match)
        if ok {
            return v.field_by_index(f.index)
        }
    }
    return Value {}
}

// Value.can_float reports whether `Value.float` can be used without panicking.
export function (v: Value).can_float() -> boolean {
    when v.flag.kind() is {
        FLOAT32 | FLOAT64 => {
            return true
        }
        _ => {
            return false
        }
    }
}

// Value.float returns v's underlying value, as a float64.
// It panics if v's Kind is not `FLOAT32` or `FLOAT64`
export function (v: Value).float() -> float {
    let k = v.flag.kind()
    when k is {
        FLOAT32 => {
            return (*(v.ptr as &float32)) as float
        }
        FLOAT64 => {
            return *(v.ptr as &float)
        }
    }
    panic(&ValueError { method: "reflect.Value.Float", kind: v.flag.kind() })
}

//x:linkname uint8_type reflect.uint8Type
let uint8_type = rtype_of(0 as uint8)

// Value.index returns v's i'th element.
// It panics if v's Kind is not `ARRAY`, `SLICE`, or `STRING` or i is out of range.
export function (v: Value).index(i: integer) -> Value {
    when v.flag.kind() is {
        ARRAY => {
            let tt = v.typ() as unsafe::Pointer as &ArrayType
            if i as uint >= tt.len as uint {
                panic("reflect: array index out of range")
            }
            let mutable typ = tt.elem
            let offset = (i as uintptr) * typ.size()
            let val = add(v.ptr, offset, "same as &v[i], i < tt.len")
            let fl = (v.flag & (FLAG_INDIR | FLAG_ADDR)) | v.flag.ro() | (typ.kind() as Flag)
            return Value { typ_: typ, ptr: val, flag: fl }
        }
        SLICE => {
            let s = v.ptr as &unsafeheader::Slice
            if i as uint >= s.len as uint {
                panic("reflect: slice index out of range")
            }
            let tt = v.typ() as unsafe::Pointer as &SliceType
            let mutable typ = tt.slice_type.elem
            let val = array_at(s.data, i, typ.size(), "i < s.Len")
            let fl = FLAG_ADDR | FLAG_INDIR | v.flag.ro() | (typ.kind() as Flag)
            return Value { typ_: typ, ptr: val, flag: fl }
        }
        STRING => {
            let s = v.ptr as &unsafeheader::StringValue
            if i as uint >= s.len as uint {
                panic("reflect: string index out of range")
            }
            let p = array_at(s.data, i, 1, "i < s.Len")
            let fl = v.flag.ro() | (UINT8 as Flag) | FLAG_INDIR
            return Value { typ_: uint8_type, ptr: p, flag: fl }
        }
    }
    panic(&ValueError { method: "reflect.Value.Index", kind: v.flag.kind() })
}

// Value.can_int reports whether Int can be used without panicking.
export function (v: Value).can_int() -> boolean {
    when v.flag.kind() is {
        INT | INT8 | INT16 | INT32 | INT64 => {
            return true
        }
        _ => {
            return false
        }
    }
}

// Value.int returns v's underlying value, as an int64.
// It panics if v's Kind is not `INT`, `INT8`, `INT16`, `INT32`, or `INT64`.
export function (v: Value).int() -> int64 {
    let k = v.flag.kind()
    let p = v.ptr
    when k is {
        INT => {
            return (*(p as &integer)) as int64
        }
        INT8 => {
            return (*(p as &int8)) as int64
        }
        INT16 => {
            return (*(p as &int16)) as int64
        }
        INT32 => {
            return (*(p as &int32)) as int64
        }
        INT64 => {
            return *(p as &int64)
        }
    }
    panic(&ValueError { method: "reflect.Value.Int", kind: v.flag.kind() })
}

// Value.can_interface reports whether `Value.interface` can be used without panicking.
export function (v: Value).can_interface() -> boolean {
    if v.flag == 0 {
        panic(&ValueError { method: "reflect.Value.CanInterface", kind: INVALID })
    }
    return v.flag & FLAG_RO == 0
}

// Value.interface returns v's current value as an interface{}.
// It is equivalent to:
// var i interface{} = (v's underlying value)
// It panics if the Value was obtained by accessing
// unexported struct fields.
export function (v: Value).interface() -> any {
    return value_interface(v, true)
}

function value_interface(mutable v: Value, safe: boolean) -> any {
    if v.flag == 0 {
        panic(&ValueError { method: "reflect.Value.Interface", kind: INVALID })
    }
    if safe and v.flag & FLAG_RO != 0 {
        panic("reflect.Value.Interface: cannot return value obtained from unexported field or method")
    }
    if v.flag & FLAG_METHOD != 0 {
        v = make_method_value("Interface", v)
    }
    if v.flag.kind() == INTERFACE {
        return pack_iface_value_into_empty_iface(v)
    }
    return pack_eface(v)
}

// type_assert is semantically equivalent to:
// v2, ok := v.Interface().(T)
// Note that this function, just as the type assertion above, might return:
// - ok == false when v.Type() == reflect.TypeFor[T]()
// For example, when both T and v are interface types and v.IsNil() == true.
// In that case v.Interface() returns a nil interface value, and the
// assertion .(T) fails with ok == false.
// - ok == true when v.Type() != reflect.TypeFor[T]().
// For example, when T is an interface type and v holds a value whose
// concrete type implements T.
export function type_assert<T>(mutable v: Value) -> (T, boolean) {
    if v.flag == 0 {
        panic(&ValueError { method: "reflect.TypeAssert", kind: INVALID })
    }
    if v.flag & FLAG_RO != 0 {
        panic("reflect.TypeAssert: cannot return value obtained from unexported field or method")
    }
    if v.flag & FLAG_METHOD != 0 {
        v = make_method_value("TypeAssert", v)
    }
    let mutable typ = abi::type_for<T>()
    if v.flag.kind() == INTERFACE {
        let (v, ok) = try_as<T>(pack_iface_value_into_empty_iface(v))
        return (v, ok)
    }
    if typ.kind() == abi::INTERFACE {
        let iface = *((&abi::EmptyInterface { type: v.typ(), data: nil }) as unsafe::Pointer as &any)
        {
            let (mutable out, ok) = try_as<T>(iface)
            if ok {
                ((&out) as unsafe::Pointer as &abi::CommonInterface).data = pack_eface_data(v)
                return (out, true)
            }
        }
        let zero: T = T::zero()
        return (zero, false)
    }
    if typ != v.typ() {
        let zero: T = T::zero()
        return (zero, false)
    }
    if v.flag & FLAG_INDIR == 0 {
        return (*((&v.ptr) as unsafe::Pointer as &T), true)
    }
    return (*(v.ptr as &T), true)
}

//x:linkname pack_iface_value_into_empty_iface reflect.packIfaceValueIntoEmptyIface
// pack_iface_value_into_empty_iface converts an interface Value into an empty interface.
// Precondition: v.kind() == Interface
function pack_iface_value_into_empty_iface(v: Value) -> any {
    if v.num_method() == 0 {
        return *(v.ptr as &any)
    }
    return *(v.ptr as &interface { function m() })
}

// Value.interface_data returns a pair of unspecified uintptr values.
// It panics if v's Kind is not Interface.
// In earlier versions of Go, this function returned the interface's
// value as a uintptr pair. As of Go 1.4, the implementation of
// interface values precludes any defined use of InterfaceData.
// Deprecated: The memory representation of interface values is not
// compatible with InterfaceData.
export function (v: Value).interface_data() -> [uintptr; 2] {
    v.flag.must_be(INTERFACE)
    escapes(v.ptr)
    return *(v.ptr as &[uintptr; 2])
}

// Value.is_nil reports whether its argument v is nil. The argument must be
// a chan, func, interface, map, pointer, or slice value; if it is
// not, IsNil panics. Note that IsNil is not always equivalent to a
// regular comparison with nil in Go. For example, if v was created
// by calling `value_of` with an uninitialized interface variable i,
// i==nil will be true but v.IsNil will panic as v will be the zero
// Value.
export function (v: Value).is_nil() -> boolean {
    let k = v.flag.kind()
    when k is {
        CHAN | FUNC | MAP | POINTER | UNSAFE_POINTER => {
            if v.flag & FLAG_METHOD != 0 {
                return false
            }
            let mutable ptr = v.ptr
            if v.flag & FLAG_INDIR != 0 {
                ptr = *(ptr as &unsafe::Pointer)
            }
            return ptr == nil
        }
        INTERFACE | SLICE => {
            return *(v.ptr as &unsafe::Pointer) == nil
        }
    }
    panic(&ValueError { method: "reflect.Value.IsNil", kind: v.flag.kind() })
}

// Value.is_valid reports whether v represents a value.
// It returns false if v is the zero Value.
// If `Value.is_valid` returns false, all other methods except String panic.
// Most functions and methods never return an invalid Value.
// If one does, its documentation states the conditions explicitly.
export function (v: Value).is_valid() -> boolean {
    return v.flag != 0
}

// Value.is_zero reports whether v is the zero value for its type.
// It panics if the argument is invalid.
export function (v: Value).is_zero() -> boolean {
    when v.flag.kind() is {
        BOOL => {
            return not v.bool()
        }
        INT | INT8 | INT16 | INT32 | INT64 => {
            return v.int() == 0
        }
        UINT | UINT8 | UINT16 | UINT32 | UINT64 | UINTPTR => {
            return v.uint() == 0
        }
        FLOAT32 | FLOAT64 => {
            return v.float() == 0
        }
        COMPLEX64 | COMPLEX128 => {
            return v.complex() == 0
        }
        ARRAY => {
            if v.flag & FLAG_INDIR == 0 {
                return v.ptr == nil
            }
            if v.ptr == (&zero_val[0]) as unsafe::Pointer {
                return true
            }
            let mutable typ = v.typ() as unsafe::Pointer as &abi::ArrayType
            if typ.type.equal != nil and typ.type.size() <= abi::ZERO_VAL_SIZE {
                return typ.type.equal(abi::no_escape(v.ptr), (&zero_val[0]) as unsafe::Pointer)
            }
            if typ.type.t_flag & abi::T_FLAG_REGULAR_MEMORY != 0 {
                return is_zero(unsafe::slice(v.ptr as &byte, typ.type.size()))
            }
            let n = typ.len as integer
            {
                let mutable i = 0
                while i < n {
                    if not v.index(i).is_zero() {
                        return false
                    }
                    i += 1
                }
            }
            return true
        }
        CHAN | FUNC | INTERFACE | MAP | POINTER | SLICE | UNSAFE_POINTER => {
            return v.is_nil()
        }
        STRING => {
            return v.len() == 0
        }
        STRUCT => {
            if v.flag & FLAG_INDIR == 0 {
                return v.ptr == nil
            }
            if v.ptr == (&zero_val[0]) as unsafe::Pointer {
                return true
            }
            let mutable typ = v.typ() as unsafe::Pointer as &abi::StructType
            if typ.type.equal != nil and typ.type.size() <= abi::ZERO_VAL_SIZE {
                return typ.type.equal(abi::no_escape(v.ptr), (&zero_val[0]) as unsafe::Pointer)
            }
            if typ.type.t_flag & abi::T_FLAG_REGULAR_MEMORY != 0 {
                return is_zero(unsafe::slice(v.ptr as &byte, typ.type.size()))
            }
            let n = v.num_field()
            {
                let mutable i = 0
                while i < n {
                    if not v.field(i).is_zero() and v.type().field(i).name != "_" {
                        return false
                    }
                    i += 1
                }
            }
            return true
        }
        _ => {
            panic(&ValueError { method: "reflect.Value.IsZero", kind: v.kind() })
        }
    }
}

//x:linkname is_zero reflect.isZero
// is_zero For all zeros, performance is not as good as
// return bytealg.Count(b, byte(0)) == b.length()
function is_zero(mutable b: [byte]) -> boolean {
    if b.length() == 0 {
        return true
    }
    const N = 32
    while ((&b[0]) as unsafe::Pointer as uintptr) % 8 != 0 {
        if b[0] != 0 {
            return false
        }
        b = b[1..]
        if b.length() == 0 {
            return true
        }
    }
    while b.length() % 8 != 0 {
        if b[b.length() - 1] != 0 {
            return false
        }
        b = b[..<b.length() - 1]
    }
    if b.length() == 0 {
        return true
    }
    let mutable w = unsafe::slice((&b[0]) as unsafe::Pointer as &uint64, b.length() / 8)
    while w.length() % N != 0 {
        if w[0] != 0 {
            return false
        }
        w = w[1..]
    }
    while w.length() >= N {
        if w[0] != 0 or w[1] != 0 or w[2] != 0 or w[3] != 0 or w[4] != 0 or w[5] != 0 or w[6] != 0 or w[7] != 0 or w[8] != 0 or w[9] != 0 or w[10] != 0 or w[11] != 0 or w[12] != 0 or w[13] != 0 or w[14] != 0 or w[15] != 0 or w[16] != 0 or w[17] != 0 or w[18] != 0 or w[19] != 0 or w[20] != 0 or w[21] != 0 or w[22] != 0 or w[23] != 0 or w[24] != 0 or w[25] != 0 or w[26] != 0 or w[27] != 0 or w[28] != 0 or w[29] != 0 or w[30] != 0 or w[31] != 0 {
            return false
        }
        w = w[N..]
    }
    return true
}

// Value.set_zero sets v to be the zero value of v's type.
// It panics if `Value.can_set` returns false.
export function (v: Value).set_zero() {
    v.flag.must_be_assignable()
    when v.flag.kind() is {
        BOOL => {
            *(v.ptr as &boolean) = false
        }
        INT => {
            *(v.ptr as &integer) = 0
        }
        INT8 => {
            *(v.ptr as &int8) = 0
        }
        INT16 => {
            *(v.ptr as &int16) = 0
        }
        INT32 => {
            *(v.ptr as &int32) = 0
        }
        INT64 => {
            *(v.ptr as &int64) = 0
        }
        UINT => {
            *(v.ptr as &uint) = 0
        }
        UINT8 => {
            *(v.ptr as &uint8) = 0
        }
        UINT16 => {
            *(v.ptr as &uint16) = 0
        }
        UINT32 => {
            *(v.ptr as &uint32) = 0
        }
        UINT64 => {
            *(v.ptr as &uint64) = 0
        }
        UINTPTR => {
            *(v.ptr as &uintptr) = 0
        }
        FLOAT32 => {
            *(v.ptr as &float32) = 0
        }
        FLOAT64 => {
            *(v.ptr as &float) = 0
        }
        COMPLEX64 => {
            *(v.ptr as &complex32) = 0
        }
        COMPLEX128 => {
            *(v.ptr as &complex64) = 0
        }
        STRING => {
            *(v.ptr as &string) = ""
        }
        SLICE => {
            *(v.ptr as &unsafeheader::Slice) = unsafeheader::Slice {}
        }
        INTERFACE => {
            *(v.ptr as &abi::EmptyInterface) = abi::EmptyInterface {}
        }
        CHAN | FUNC | MAP | POINTER | UNSAFE_POINTER => {
            *(v.ptr as &unsafe::Pointer) = nil
        }
        ARRAY | STRUCT => {
            typedmemclr(v.typ(), v.ptr)
        }
        _ => {
            panic(&ValueError { method: "reflect.Value.SetZero", kind: v.kind() })
        }
    }
}

// Value.kind returns v's Kind.
// If v is the zero Value (`Value.is_valid` returns false), Kind returns Invalid.
export function (v: Value).kind() -> Kind {
    return v.flag.kind()
}

// Value.len returns v's length.
// It panics if v's Kind is not `ARRAY`, `CHAN`, `MAP`, `SLICE`, `STRING`, or pointer to `ARRAY`.
export function (v: Value).len() -> integer {
    if v.flag.kind() == SLICE {
        return (v.ptr as &unsafeheader::Slice).len
    }
    return v.len_non_slice()
}

function (v: Value).len_non_slice() -> integer {
    {
        let k = v.flag.kind()
        when k is {
            ARRAY => {
                let tt = v.typ() as unsafe::Pointer as &ArrayType
                return tt.len as integer
            }
            CHAN => {
                return chanlen(v.pointer_inner())
            }
            MAP => {
                return maplen(v.pointer_inner())
            }
            STRING => {
                return (v.ptr as &unsafeheader::StringValue).len
            }
            PTR => {
                if v.typ().elem().kind() == abi::ARRAY {
                    return v.typ().elem().len()
                }
                panic("reflect: call of reflect.Value.Len on ptr to non-array Value")
            }
        }
    }
    panic(&ValueError { method: "reflect.Value.Len", kind: v.flag.kind() })
}

//x:linkname copy_val reflect.copyVal
// copy_val returns a Value containing the map key or value at ptr,
// allocating a new variable as needed.
function copy_val(mutable typ: &abi::Type, fl: Flag, ptr: unsafe::Pointer) -> Value {
    if not typ.is_direct_iface() {
        let c = unsafe_new(typ)
        typedmemmove(typ, c, ptr)
        return Value { typ_: typ, ptr: c, flag: fl | FLAG_INDIR }
    }
    return Value { typ_: typ, ptr: *(ptr as &unsafe::Pointer), flag: fl }
}

// Value.method returns a function value corresponding to v's i'th method.
// The arguments to a Call on the returned function should not include
// a receiver; the returned function will always use v as the receiver.
// Method panics if i is out of range or if v is a nil interface value.
// Calling this method will force the linker to retain all exported methods in all packages.
// This may make the executable binary larger but will not affect execution time.
export function (v: Value).method(i: integer) -> Value {
    if v.typ() == nil {
        panic(&ValueError { method: "reflect.Value.Method", kind: INVALID })
    }
    if v.flag & FLAG_METHOD != 0 or i as uint >= to_r_type(v.typ()).num_method() as uint {
        panic("reflect: Method index out of range")
    }
    if v.typ().kind() == abi::INTERFACE and v.is_nil() {
        panic("reflect: Method on nil interface value")
    }
    let mutable fl = v.flag.ro() | (v.flag & FLAG_INDIR)
    fl |= FUNC as Flag
    fl |= ((i as Flag) << FLAG_METHOD_SHIFT) | FLAG_METHOD
    return Value { typ_: v.typ(), ptr: v.ptr, flag: fl }
}

// Value.num_method returns the number of methods in the value's method set.
// For a non-interface type, it returns the number of exported methods.
// For an interface type, it returns the number of exported and unexported methods.
export function (v: Value).num_method() -> integer {
    if v.typ() == nil {
        panic(&ValueError { method: "reflect.Value.NumMethod", kind: INVALID })
    }
    if v.flag & FLAG_METHOD != 0 {
        return 0
    }
    return to_r_type(v.typ()).num_method()
}

// Value.method_by_name returns a function value corresponding to the method
// of v with the given name.
// The arguments to a Call on the returned function should not include
// a receiver; the returned function will always use v as the receiver.
// It returns the zero Value if no method was found.
// Calling this method will cause the linker to retain all methods with this name in all packages.
// If the linker can't determine the name, it will retain all exported methods.
// This may make the executable binary larger but will not affect execution time.
export function (v: Value).method_by_name(name: string) -> Value {
    if v.typ() == nil {
        panic(&ValueError { method: "reflect.Value.MethodByName", kind: INVALID })
    }
    if v.flag & FLAG_METHOD != 0 {
        return Value {}
    }
    let (m, ok) = to_r_type(v.typ()).method_by_name(name)
    if not ok {
        return Value {}
    }
    return v.method(m.index)
}

// Value.num_field returns the number of fields in the struct v.
// It panics if v's Kind is not `STRUCT`.
export function (v: Value).num_field() -> integer {
    v.flag.must_be(STRUCT)
    let tt = v.typ() as unsafe::Pointer as &StructType
    return tt.struct_type.fields.length()
}

// Value.overflow_complex reports whether the complex128 x cannot be represented by v's type.
// It panics if v's Kind is not `COMPLEX64` or `COMPLEX128`.
export function (v: Value).overflow_complex(x: complex64) -> boolean {
    let k = v.flag.kind()
    when k is {
        COMPLEX64 => {
            return overflow_float32(x.real()) or overflow_float32(x.imag())
        }
        COMPLEX128 => {
            return false
        }
    }
    panic(&ValueError { method: "reflect.Value.OverflowComplex", kind: v.flag.kind() })
}

// Value.overflow_float reports whether the float64 x cannot be represented by v's type.
// It panics if v's Kind is not `FLOAT32` or `FLOAT64`.
export function (v: Value).overflow_float(x: float) -> boolean {
    let k = v.flag.kind()
    when k is {
        FLOAT32 => {
            return overflow_float32(x)
        }
        FLOAT64 => {
            return false
        }
    }
    panic(&ValueError { method: "reflect.Value.OverflowFloat", kind: v.flag.kind() })
}

//x:linkname overflow_float32 reflect.overflowFloat32
function overflow_float32(mutable x: float) -> boolean {
    if x < 0 {
        x = -x
    }
    return math::MAX_FLOAT32 < x and x <= math::MAX_FLOAT64
}

// Value.overflow_int reports whether the int64 x cannot be represented by v's type.
// It panics if v's Kind is not `INT`, `INT8`, `INT16`, `INT32`, or `INT64`.
export function (v: Value).overflow_int(x: int64) -> boolean {
    let k = v.flag.kind()
    when k is {
        INT | INT8 | INT16 | INT32 | INT64 => {
            let bit_size = v.typ().size() * 8
            let trunc = (x << (64 - bit_size)) >> (64 - bit_size)
            return x != trunc
        }
    }
    panic(&ValueError { method: "reflect.Value.OverflowInt", kind: v.flag.kind() })
}

// Value.overflow_uint reports whether the uint64 x cannot be represented by v's type.
// It panics if v's Kind is not `UINT`, `UINTPTR`, `UINT8`, `UINT16`, `UINT32`, or `UINT64`.
export function (mutable v: Value).overflow_uint(x: uint64) -> boolean {
    let k = v.flag.kind()
    when k is {
        UINT | UINTPTR | UINT8 | UINT16 | UINT32 | UINT64 => {
            let bit_size = v.typ_.size() * 8
            let trunc = (x << (64 - bit_size)) >> (64 - bit_size)
            return x != trunc
        }
    }
    panic(&ValueError { method: "reflect.Value.OverflowUint", kind: v.flag.kind() })
}

// Value.pointer returns v's value as a uintptr.
// It panics if v's Kind is not `CHAN`, `FUNC`, `MAP`, `POINTER`, `SLICE`, `STRING`, or `UNSAFE_POINTER`.
// If v's Kind is `FUNC`, the returned pointer is an underlying
// code pointer, but not necessarily enough to identify a
// single function uniquely. In particular, functions with equal
// code pointers may not have identical behaviors when called.
// The only guarantee is that the result is zero if and only if
// v is a nil func Value.
// If v's Kind is `SLICE`, the returned pointer is to the first
// element of the slice. If the slice is nil the returned value
// is 0.  If the slice is empty but non-nil the return value is non-zero.
// If v's Kind is `STRING`, the returned pointer is to the first
// element of the underlying bytes of string.
// It's preferred to use uintptr(Value.UnsafePointer()) to get the equivalent result.
export function (v: Value).pointer() -> uintptr {
    escapes(v.ptr)
    let k = v.flag.kind()
    when k is {
        POINTER => {
            if not v.typ().pointers() {
                let val = *(v.ptr as &uintptr)
                if not verify_not_in_heap_ptr(val) {
                    panic("reflect: reflect.Value.Pointer on an invalid notinheap pointer")
                }
                return val
            }
            {
                return v.pointer_inner() as uintptr
            }
        }
        CHAN | MAP | UNSAFE_POINTER => {
            return v.pointer_inner() as uintptr
        }
        FUNC => {
            if v.flag & FLAG_METHOD != 0 {
                return method_value_call_code_ptr_inner()
            }
            let mutable p = v.pointer_inner()
            if p != nil {
                p = *(p as &unsafe::Pointer)
            }
            return p as uintptr
        }
        SLICE => {
            return (v.ptr as &unsafeheader::Slice).data as uintptr
        }
        STRING => {
            return (v.ptr as &unsafeheader::StringValue).data as uintptr
        }
    }
    panic(&ValueError { method: "reflect.Value.Pointer", kind: v.flag.kind() })
}

// Value.recv receives and returns a value from the channel v.
// It panics if v's Kind is not `CHAN`.
// The receive blocks until a value is ready.
// The boolean value ok is true if the value x corresponds to a send
// on the channel, false if it is a zero value received because the channel is closed.
export function (v: Value).recv() -> (Value, boolean) {
    v.flag.must_be(CHAN)
    v.flag.must_be_exported()
    return v.recv_inner(false)
}

// internal recv, possibly non-blocking (nb).
// v is known to be a channel.
function (v: Value).recv_inner(nb: boolean) -> (Value, boolean) {
    let mutable val = Value {}
    let mutable ok: boolean = false
    let tt = v.typ() as unsafe::Pointer as &ChanType
    if (tt.dir as ChanDir) & RECV_DIR == 0 {
        panic("reflect: recv on send-only channel")
    }
    let mutable t = tt.elem
    val = Value { typ_: t, ptr: nil, flag: t.kind() as Flag }
    let mutable p: unsafe::Pointer = nil
    if not t.is_direct_iface() {
        p = unsafe_new(t)
        val.ptr = p
        val.flag |= FLAG_INDIR
    } else {
        p = (&val.ptr) as unsafe::Pointer
    }
    let (selected, _re_0_1) = chanrecv(v.pointer_inner(), nb, p)
    ok = _re_0_1
    if not selected {
        val = Value {}
    }
    return (val, ok)
}

// Value.send sends x on the channel v.
// It panics if v's kind is not `CHAN` or if x's type is not the same type as v's element type.
// As in Go, x's value must be assignable to the channel's element type.
export function (v: Value).send(x: Value) {
    v.flag.must_be(CHAN)
    v.flag.must_be_exported()
    v.send_inner(x, false)
}

// internal send, possibly non-blocking.
// v is known to be a channel.
function (v: Value).send_inner(mutable x: Value, nb: boolean) -> boolean {
    let tt = v.typ() as unsafe::Pointer as &ChanType
    if (tt.dir as ChanDir) & SEND_DIR == 0 {
        panic("reflect: send on recv-only channel")
    }
    x.flag.must_be_exported()
    x = x.assign_to("reflect.Value.Send", tt.elem, nil)
    let mutable p: unsafe::Pointer = nil
    if x.flag & FLAG_INDIR != 0 {
        p = x.ptr
    } else {
        p = (&x.ptr) as unsafe::Pointer
    }
    return chansend(v.pointer_inner(), p, nb)
}

// Value.set assigns x to the value v.
// It panics if `Value.can_set` returns false.
// As in Go, x's value must be assignable to v's type and
// must not be derived from an unexported field.
export function (v: Value).set(mutable x: Value) {
    v.flag.must_be_assignable()
    x.flag.must_be_exported()
    let mutable target: unsafe::Pointer = nil
    if v.flag.kind() == INTERFACE {
        target = v.ptr
    }
    x = x.assign_to("reflect.Set", v.typ(), target)
    if x.flag & FLAG_INDIR != 0 {
        if x.ptr == (&zero_val[0]) as unsafe::Pointer {
            typedmemclr(v.typ(), v.ptr)
        } else {
            typedmemmove(v.typ(), v.ptr, x.ptr)
        }
    } else {
        *(v.ptr as &unsafe::Pointer) = x.ptr
    }
}

// Value.set_bool sets v's underlying value.
// It panics if v's Kind is not `BOOL` or if `Value.can_set` returns false.
export function (v: Value).set_bool(x: boolean) {
    v.flag.must_be_assignable()
    v.flag.must_be(BOOL)
    *(v.ptr as &boolean) = x
}

// Value.set_bytes sets v's underlying value.
// It panics if v's underlying value is not a slice of bytes
// or if `Value.can_set` returns false.
export function (v: Value).set_bytes(x: [byte]) {
    v.flag.must_be_assignable()
    v.flag.must_be(SLICE)
    if to_r_type(v.typ()).elem().kind() != UINT8 {
        panic("reflect.Value.SetBytes of non-byte slice")
    }
    *(v.ptr as &[byte]) = x
}

// Value.set_runes sets v's underlying value.
// It panics if v's underlying value is not a slice of characters (int32s)
// or if `Value.can_set` returns false.
function (v: Value).set_runes(x: [character]) {
    v.flag.must_be_assignable()
    v.flag.must_be(SLICE)
    if v.typ().elem().kind() != abi::INT32 {
        panic("reflect.Value.setRunes of non-rune slice")
    }
    *(v.ptr as &[character]) = x
}

// Value.set_complex sets v's underlying value to x.
// It panics if v's Kind is not `COMPLEX64` or `COMPLEX128`,
// or if `Value.can_set` returns false.
export function (v: Value).set_complex(x: complex64) {
    v.flag.must_be_assignable()
    {
        let k = v.flag.kind()
        when k is {
            COMPLEX64 => {
                *(v.ptr as &complex32) = x as complex32
            }
            COMPLEX128 => {
                *(v.ptr as &complex64) = x
            }
            _ => {
                panic(&ValueError { method: "reflect.Value.SetComplex", kind: v.flag.kind() })
            }
        }
    }
}

// Value.set_float sets v's underlying value to x.
// It panics if v's Kind is not `FLOAT32` or `FLOAT64`,
// or if `Value.can_set` returns false.
export function (v: Value).set_float(x: float) {
    v.flag.must_be_assignable()
    {
        let k = v.flag.kind()
        when k is {
            FLOAT32 => {
                *(v.ptr as &float32) = x as float32
            }
            FLOAT64 => {
                *(v.ptr as &float) = x
            }
            _ => {
                panic(&ValueError { method: "reflect.Value.SetFloat", kind: v.flag.kind() })
            }
        }
    }
}

// Value.set_int sets v's underlying value to x.
// It panics if v's Kind is not `INT`, `INT8`, `INT16`, `INT32`, or `INT64`,
// or if `Value.can_set` returns false.
export function (v: Value).set_int(x: int64) {
    v.flag.must_be_assignable()
    {
        let k = v.flag.kind()
        when k is {
            INT => {
                *(v.ptr as &integer) = x as integer
            }
            INT8 => {
                *(v.ptr as &int8) = x as int8
            }
            INT16 => {
                *(v.ptr as &int16) = x as int16
            }
            INT32 => {
                *(v.ptr as &int32) = x as int32
            }
            INT64 => {
                *(v.ptr as &int64) = x
            }
            _ => {
                panic(&ValueError { method: "reflect.Value.SetInt", kind: v.flag.kind() })
            }
        }
    }
}

// Value.set_len sets v's length to n.
// It panics if v's Kind is not `SLICE`, or if n is negative or
// greater than the capacity of the slice,
// or if `Value.can_set` returns false.
export function (v: Value).set_len(n: integer) {
    v.flag.must_be_assignable()
    v.flag.must_be(SLICE)
    let mutable s = v.ptr as &unsafeheader::Slice
    if n as uint > s.cap as uint {
        panic("reflect: slice length out of range in SetLen")
    }
    s.len = n
}

// Value.set_cap sets v's capacity to n.
// It panics if v's Kind is not `SLICE`, or if n is smaller than the length or
// greater than the capacity of the slice,
// or if `Value.can_set` returns false.
export function (v: Value).set_cap(n: integer) {
    v.flag.must_be_assignable()
    v.flag.must_be(SLICE)
    let mutable s = v.ptr as &unsafeheader::Slice
    if n < s.len or n > s.cap {
        panic("reflect: slice capacity out of range in SetCap")
    }
    s.cap = n
}

// Value.set_uint sets v's underlying value to x.
// It panics if v's Kind is not `UINT`, `UINTPTR`, `UINT8`, `UINT16`, `UINT32`, or `UINT64`,
// or if `Value.can_set` returns false.
export function (v: Value).set_uint(x: uint64) {
    v.flag.must_be_assignable()
    {
        let k = v.flag.kind()
        when k is {
            UINT => {
                *(v.ptr as &uint) = x as uint
            }
            UINT8 => {
                *(v.ptr as &uint8) = x as uint8
            }
            UINT16 => {
                *(v.ptr as &uint16) = x as uint16
            }
            UINT32 => {
                *(v.ptr as &uint32) = x as uint32
            }
            UINT64 => {
                *(v.ptr as &uint64) = x
            }
            UINTPTR => {
                *(v.ptr as &uintptr) = x as uintptr
            }
            _ => {
                panic(&ValueError { method: "reflect.Value.SetUint", kind: v.flag.kind() })
            }
        }
    }
}

// Value.set_pointer sets the `unsafe::Pointer` value v to x.
// It panics if v's Kind is not `UNSAFE_POINTER`
// or if `Value.can_set` returns false.
export function (v: Value).set_pointer(x: unsafe::Pointer) {
    v.flag.must_be_assignable()
    v.flag.must_be(UNSAFE_POINTER)
    *(v.ptr as &unsafe::Pointer) = x
}

// Value.set_string sets v's underlying value to x.
// It panics if v's Kind is not `STRING` or if `Value.can_set` returns false.
export function (v: Value).set_string(x: string) {
    v.flag.must_be_assignable()
    v.flag.must_be(STRING)
    *(v.ptr as &string) = x
}

// Value.slice returns v[i:j].
// It panics if v's Kind is not `ARRAY`, `SLICE` or `STRING`, or if v is an unaddressable array,
// or if the indexes are out of bounds.
export function (v: Value).slice(i: integer, j: integer) -> Value {
    let mutable cap: integer = 0
    let mutable typ: &SliceType = nil
    let mutable base: unsafe::Pointer = nil
    {
        let kind = v.flag.kind()
        when kind is {
            ARRAY => {
                if v.flag & FLAG_ADDR == 0 {
                    panic("reflect.Value.Slice: slice of unaddressable array")
                }
                let tt = v.typ() as unsafe::Pointer as &ArrayType
                cap = tt.len as integer
                typ = tt.slice as unsafe::Pointer as &SliceType
                base = v.ptr
            }
            SLICE => {
                typ = v.typ() as unsafe::Pointer as &SliceType
                let s = v.ptr as &unsafeheader::Slice
                base = s.data
                cap = s.cap
            }
            STRING => {
                let s = v.ptr as &unsafeheader::StringValue
                if i < 0 or j < i or j > s.len {
                    panic("reflect.Value.Slice: string slice index out of bounds")
                }
                let mutable t = unsafeheader::StringValue {}
                if i < s.len {
                    t = unsafeheader::StringValue { data: array_at(s.data, i, 1, "i < s.Len"), len: j - i }
                }
                return Value { typ_: v.typ(), ptr: (&t) as unsafe::Pointer, flag: v.flag }
            }
            _ => {
                panic(&ValueError { method: "reflect.Value.Slice", kind: v.flag.kind() })
            }
        }
    }
    if i < 0 or j < i or j > cap {
        panic("reflect.Value.Slice: slice index out of bounds")
    }
    let mutable x: [unsafe::Pointer] = nil
    let mutable s = (&x) as unsafe::Pointer as &unsafeheader::Slice
    s.len = j - i
    s.cap = cap - i
    if cap - i > 0 {
        s.data = array_at(base, i, typ.slice_type.elem.size(), "i < cap")
    } else {
        s.data = base
    }
    let fl = v.flag.ro() | FLAG_INDIR | (SLICE as Flag)
    return Value { typ_: typ.slice_type.type.common(), ptr: (&x) as unsafe::Pointer, flag: fl }
}

// Value.slice3 is the 3-index form of the slice operation: it returns v[i:j:k].
// It panics if v's Kind is not `ARRAY` or `SLICE`, or if v is an unaddressable array,
// or if the indexes are out of bounds.
export function (v: Value).slice3(i: integer, j: integer, k: integer) -> Value {
    let mutable cap: integer = 0
    let mutable typ: &SliceType = nil
    let mutable base: unsafe::Pointer = nil
    {
        let kind = v.flag.kind()
        when kind is {
            ARRAY => {
                if v.flag & FLAG_ADDR == 0 {
                    panic("reflect.Value.Slice3: slice of unaddressable array")
                }
                let tt = v.typ() as unsafe::Pointer as &ArrayType
                cap = tt.len as integer
                typ = tt.slice as unsafe::Pointer as &SliceType
                base = v.ptr
            }
            SLICE => {
                typ = v.typ() as unsafe::Pointer as &SliceType
                let s = v.ptr as &unsafeheader::Slice
                base = s.data
                cap = s.cap
            }
            _ => {
                panic(&ValueError { method: "reflect.Value.Slice3", kind: v.flag.kind() })
            }
        }
    }
    if i < 0 or j < i or k < j or k > cap {
        panic("reflect.Value.Slice3: slice index out of bounds")
    }
    let mutable x: [unsafe::Pointer] = nil
    let mutable s = (&x) as unsafe::Pointer as &unsafeheader::Slice
    s.len = j - i
    s.cap = k - i
    if k - i > 0 {
        s.data = array_at(base, i, typ.slice_type.elem.size(), "i < k <= cap")
    } else {
        s.data = base
    }
    let fl = v.flag.ro() | FLAG_INDIR | (SLICE as Flag)
    return Value { typ_: typ.slice_type.type.common(), ptr: (&x) as unsafe::Pointer, flag: fl }
}

// Value.string returns the string v's underlying value, as a string.
// String is a special case because of Go's String method convention.
// Unlike the other getters, it does not panic if v's Kind is not `STRING`.
// Instead, it returns a string of the form "<T value>" where T is v's type.
// The fmt package treats Values specially. It does not call their String
// method implicitly but instead prints the concrete values they hold.
export function (v: Value).string() -> string {
    if v.flag.kind() == STRING {
        return *(v.ptr as &string)
    }
    return v.string_non_string()
}

function (v: Value).string_non_string() -> string {
    if v.flag.kind() == INVALID {
        return "<invalid Value>"
    }
    return "<" + v.type().string() + " Value>"
}

// Value.try_recv attempts to receive a value from the channel v but will not block.
// It panics if v's Kind is not `CHAN`.
// If the receive delivers a value, x is the transferred value and ok is true.
// If the receive cannot finish without blocking, x is the zero Value and ok is false.
// If the channel is closed, x is the zero value for the channel's element type and ok is false.
export function (v: Value).try_recv() -> (Value, boolean) {
    v.flag.must_be(CHAN)
    v.flag.must_be_exported()
    return v.recv_inner(true)
}

// Value.try_send attempts to send x on the channel v but will not block.
// It panics if v's Kind is not `CHAN`.
// It reports whether the value was sent.
// As in Go, x's value must be assignable to the channel's element type.
export function (v: Value).try_send(x: Value) -> boolean {
    v.flag.must_be(CHAN)
    v.flag.must_be_exported()
    return v.send_inner(x, true)
}

// Value.type returns v's type.
export function (v: Value).type() -> Type {
    if v.flag != 0 and v.flag & FLAG_METHOD == 0 {
        return abi::no_escape(v.typ_ as unsafe::Pointer) as &Rtype
    }
    return v.type_slow()
}

//x:noinline
function (v: Value).type_slow() -> Type {
    return to_r_type(v.abi_type_slow())
}

function (v: Value).abi_type() -> &abi::Type {
    if v.flag != 0 and v.flag & FLAG_METHOD == 0 {
        return v.typ()
    }
    return v.abi_type_slow()
}

function (v: Value).abi_type_slow() -> &abi::Type {
    if v.flag == 0 {
        panic(&ValueError { method: "reflect.Value.Type", kind: INVALID })
    }
    let mutable typ = v.typ()
    if v.flag & FLAG_METHOD == 0 {
        return v.typ()
    }
    let i = (v.flag as integer) >> FLAG_METHOD_SHIFT
    if v.typ().kind() == abi::INTERFACE {
        let mutable tt = typ as unsafe::Pointer as &InterfaceType
        if i as uint >= tt.interface_type.methods.length() as uint {
            panic("reflect: internal error: invalid method index")
        }
        let m = &tt.interface_type.methods[i]
        return type_off_for(typ, m.typ)
    }
    let ms = typ.exported_methods()
    if i as uint >= ms.length() as uint {
        panic("reflect: internal error: invalid method index")
    }
    let m = ms[i]
    return type_off_for(typ, m.mtyp)
}

// Value.can_uint reports whether `Value.uint` can be used without panicking.
export function (v: Value).can_uint() -> boolean {
    when v.flag.kind() is {
        UINT | UINT8 | UINT16 | UINT32 | UINT64 | UINTPTR => {
            return true
        }
        _ => {
            return false
        }
    }
}

// Value.uint returns v's underlying value, as a uint64.
// It panics if v's Kind is not `UINT`, `UINTPTR`, `UINT8`, `UINT16`, `UINT32`, or `UINT64`.
export function (v: Value).uint() -> uint64 {
    let k = v.flag.kind()
    let p = v.ptr
    when k is {
        UINT => {
            return (*(p as &uint)) as uint64
        }
        UINT8 => {
            return (*(p as &uint8)) as uint64
        }
        UINT16 => {
            return (*(p as &uint16)) as uint64
        }
        UINT32 => {
            return (*(p as &uint32)) as uint64
        }
        UINT64 => {
            return *(p as &uint64)
        }
        UINTPTR => {
            return (*(p as &uintptr)) as uint64
        }
    }
    panic(&ValueError { method: "reflect.Value.Uint", kind: v.flag.kind() })
}

// Value.unsafe_addr returns a pointer to v's data, as a uintptr.
// It panics if v is not addressable.
// It's preferred to use uintptr(Value.Addr().UnsafePointer()) to get the equivalent result.
export function (v: Value).unsafe_addr() -> uintptr {
    if v.typ() == nil {
        panic(&ValueError { method: "reflect.Value.UnsafeAddr", kind: INVALID })
    }
    if v.flag & FLAG_ADDR == 0 {
        panic("reflect.Value.UnsafeAddr of unaddressable value")
    }
    escapes(v.ptr)
    return v.ptr as uintptr
}

// Value.unsafe_pointer returns v's value as a `unsafe::Pointer`.
// It panics if v's Kind is not `CHAN`, `FUNC`, `MAP`, `POINTER`, `SLICE`, `STRING` or `UNSAFE_POINTER`.
// If v's Kind is `FUNC`, the returned pointer is an underlying
// code pointer, but not necessarily enough to identify a
// single function uniquely. The only guarantee is that the
// result is zero if and only if v is a nil func Value.
// If v's Kind is `SLICE`, the returned pointer is to the first
// element of the slice. If the slice is nil the returned value
// is nil.  If the slice is empty but non-nil the return value is non-nil.
// If v's Kind is `STRING`, the returned pointer is to the first
// element of the underlying bytes of string.
export function (v: Value).unsafe_pointer() -> unsafe::Pointer {
    let k = v.flag.kind()
    when k is {
        POINTER => {
            if not v.typ().pointers() {
                if not verify_not_in_heap_ptr(*(v.ptr as &uintptr)) {
                    panic("reflect: reflect.Value.UnsafePointer on an invalid notinheap pointer")
                }
                return *(v.ptr as &unsafe::Pointer)
            }
            {
                return v.pointer_inner()
            }
        }
        CHAN | MAP | UNSAFE_POINTER => {
            return v.pointer_inner()
        }
        FUNC => {
            if v.flag & FLAG_METHOD != 0 {
                let mutable code = method_value_call_code_ptr_inner()
                return *((&code) as unsafe::Pointer as &unsafe::Pointer)
            }
            let mutable p = v.pointer_inner()
            if p != nil {
                p = *(p as &unsafe::Pointer)
            }
            return p
        }
        SLICE => {
            return (v.ptr as &unsafeheader::Slice).data
        }
        STRING => {
            return (v.ptr as &unsafeheader::StringValue).data
        }
    }
    panic(&ValueError { method: "reflect.Value.UnsafePointer", kind: v.flag.kind() })
}

// Value.fields returns an iterator over each `StructField` of v along with its `Value`.
// The sequence is equivalent to calling `Value.field` successively
// for each index i in the range [0, NumField()).
// It panics if v's Kind is not Struct.
export function (v: Value).fields() -> iter::Seq2<StructField, Value> {
    let t = v.type()
    if t.kind() != STRUCT {
        panic("reflect: Fields of non-struct type " + t.string())
    }
    return function(yield: (StructField, Value) -> boolean) {
        for i in 0..<v.num_field() {
            if not yield(t.field(i), v.field(i)) {
                return
            }
        }
    }
}

// Value.methods returns an iterator over each `Method` of v along with the corresponding
// method `Value`; this is a function with v bound as the receiver. As such, the
// receiver shouldn't be included in the arguments to `Value.call`.
// The sequence is equivalent to calling `Value.method` successively
// for each index i in the range [0, NumMethod()).
// Methods panics if v is a nil interface value.
// Calling this method will force the linker to retain all exported methods in all packages.
// This may make the executable binary larger but will not affect execution time.
export function (v: Value).methods() -> iter::Seq2<Method, Value> {
    let rtype = v.type()
    let n = v.num_method()
    return function(yield: (Method, Value) -> boolean) {
        for i in 0..<n {
            if not yield(rtype.method(i), v.method(i)) {
                return
            }
        }
    }
}

// StringHeader is the runtime representation of a string.
// It cannot be used safely or portably and its representation may
// change in a later release.
// Moreover, the Data field is not sufficient to guarantee the data
// it references will not be garbage collected, so programs must keep
// a separate, correctly typed pointer to the underlying data.
// Deprecated: Use unsafe.String or unsafe.StringData instead.
export struct StringHeader {
    export data: uintptr,
    export len: integer,
}

// SliceHeader is the runtime representation of a slice.
// It cannot be used safely or portably and its representation may
// change in a later release.
// Moreover, the Data field is not sufficient to guarantee the data
// it references will not be garbage collected, so programs must keep
// a separate, correctly typed pointer to the underlying data.
// Deprecated: Use unsafe.Slice or unsafe.SliceData instead.
export struct SliceHeader {
    export data: uintptr,
    export len: integer,
    export cap: integer,
}

//x:linkname types_must_match reflect.typesMustMatch
function types_must_match(what: string, t1: Type, t2: Type) {
    if t1 != t2 {
        panic(what + ": " + t1.string() + " != " + t2.string())
    }
}

//x:linkname array_at reflect.arrayAt
// array_at returns the i-th element of p,
// an array whose elements are eltSize bytes wide.
// The array pointed at by p must have at least i+1 elements:
// it is invalid (but impossible to check here) to pass i >= len,
// because then the result will point outside the array.
// whySafe must explain why i < len. (Passing "i < len" is fine;
// the benefit is to surface this assumption at the call site.)
function array_at(p: unsafe::Pointer, i: integer, elt_size: uintptr, why_safe: string) -> unsafe::Pointer {
    return add(p, (i as uintptr) * elt_size, "i < len")
}

// Value.grow increases the slice's capacity, if necessary, to guarantee space for
// another n elements. After Grow(n), at least n elements can be appended
// to the slice without another allocation.
// It panics if v's Kind is not a `SLICE`, or if n is negative or too large to
// allocate the memory, or if `Value.can_set` returns false.
export function (v: Value).grow(n: integer) {
    v.flag.must_be_assignable()
    v.flag.must_be(SLICE)
    v.grow_inner(n)
}

// Value.grow_inner is identical to Grow but does not check for assignability.
function (v: Value).grow_inner(n: integer) {
    let mutable p = v.ptr as &unsafeheader::Slice
    when {
        n < 0 => {
            panic("reflect.Value.Grow: negative len")
        }
        p.len + n < 0 => {
            panic("reflect.Value.Grow: slice overflow")
        }
        p.len + n > p.cap => {
            let t = v.typ().elem()
            *p = growslice(t, *p, n)
        }
    }
}

// Value.extend_slice extends a slice by n elements.
// Unlike Value.grow, which modifies the slice in place and
// does not change the length of the slice in place,
// extendSlice returns a new slice value with the length
// incremented by the number of specified elements.
function (mutable v: Value).extend_slice(n: integer) -> Value {
    v.flag.must_be_exported()
    v.flag.must_be(SLICE)
    let mutable sh = *(v.ptr as &unsafeheader::Slice)
    let mutable s = &sh
    v.ptr = s as unsafe::Pointer
    v.flag = FLAG_INDIR | (SLICE as Flag)
    v.grow_inner(n)
    s.len += n
    return v
}

// Value.clear clears the contents of a map or zeros the contents of a slice.
// It panics if v's Kind is not `MAP` or `SLICE`.
export function (v: Value).clear() {
    when v.kind() is {
        SLICE => {
            let sh = *(v.ptr as &unsafeheader::Slice)
            let st = v.typ() as unsafe::Pointer as &SliceType
            typedarrayclear(st.slice_type.elem, sh.data, sh.len)
        }
        MAP => {
            mapclear(v.typ(), v.pointer_inner())
        }
        _ => {
            panic(&ValueError { method: "reflect.Value.Clear", kind: v.kind() })
        }
    }
}

//x:linkname append reflect.Append
// append appends the values x to a slice s and returns the resulting slice.
// As in Go, each x's value must be assignable to the slice's element type.
export function append(mutable s: Value, x: [Value]...) -> Value {
    s.flag.must_be(SLICE)
    let n = s.len()
    s = s.extend_slice(x.length())
    for (i, v) in x {
        s.index(n + i).set(v)
    }
    return s
}

//x:linkname append_slice reflect.AppendSlice
// append_slice appends a slice t to a slice s and returns the resulting slice.
// The slices s and t must have the same element type.
export function append_slice(mutable s: Value, t: Value) -> Value {
    s.flag.must_be(SLICE)
    t.flag.must_be(SLICE)
    types_must_match("reflect.AppendSlice", s.type().elem(), t.type().elem())
    let ns = s.len()
    let nt = t.len()
    s = s.extend_slice(nt)
    copy(s.slice(ns, ns + nt), t)
    return s
}

//x:linkname copy reflect.Copy
// copy copies the contents of src into dst until either
// dst has been filled or src has been exhausted.
// It returns the number of elements copied.
// Dst and src each must have kind `SLICE` or `ARRAY`, and
// dst and src must have the same element type.
// It dst is an `ARRAY`, it panics if `Value.can_set` returns false.
// As a special case, src can have kind `STRING` if the element type of dst is kind `UINT8`.
export function copy(dst: Value, src: Value) -> integer {
    let dk = dst.flag.kind()
    if dk != ARRAY and dk != SLICE {
        panic(&ValueError { method: "reflect.Copy", kind: dk })
    }
    if dk == ARRAY {
        dst.flag.must_be_assignable()
    }
    dst.flag.must_be_exported()
    let sk = src.flag.kind()
    let mutable string_copy: boolean = false
    if sk != ARRAY and sk != SLICE {
        string_copy = sk == STRING and dst.typ().elem().kind() == abi::UINT8
        if not string_copy {
            panic(&ValueError { method: "reflect.Copy", kind: sk })
        }
    }
    src.flag.must_be_exported()
    let mutable de = dst.typ().elem()
    if not string_copy {
        let se = src.typ().elem()
        types_must_match("reflect.Copy", to_type(de), to_type(se))
    }
    let mutable ds = unsafeheader::Slice {}
    let mutable ss = unsafeheader::Slice {}
    if dk == ARRAY {
        ds.data = dst.ptr
        ds.len = dst.len()
        ds.cap = ds.len
    } else {
        ds = *(dst.ptr as &unsafeheader::Slice)
    }
    if sk == ARRAY {
        ss.data = src.ptr
        ss.len = src.len()
        ss.cap = ss.len
    } else if sk == SLICE {
        ss = *(src.ptr as &unsafeheader::Slice)
    } else {
        let sh = *(src.ptr as &unsafeheader::StringValue)
        ss.data = sh.data
        ss.len = sh.len
        ss.cap = sh.len
    }
    return typedslicecopy(de.common(), ds, ss)
}

// A runtimeSelect is a single case passed to rselect.
// This must match ../runtime/select.go:/runtimeSelect
struct RuntimeSelect {
    dir: SelectDir,
    typ: &Rtype,
    ch: unsafe::Pointer,
    val: unsafe::Pointer,
}

// rselect runs a select. It returns the index of the chosen case.
// If the case was a receive, val is filled in with the received value.
// The conventional OK bool indicates whether the receive corresponds
// to a sent value.
// rselect generally doesn't escape the runtimeSelect slice, except
// that for the send case the value to send needs to escape. We don't
// have a way to represent that in the function signature. So we handle
// that with a forced escape in function Select.
//x:noescape
extern function rselect(_: [RuntimeSelect]) -> (integer, boolean)

// A SelectDir describes the communication direction of a select case.
export type SelectDir = integer

export const SELECT_SEND: SelectDir = 1

export const SELECT_RECV: SelectDir = 2

export const SELECT_DEFAULT: SelectDir = 3

// A SelectCase describes a single case in a select operation.
// The kind of case depends on Dir, the communication direction.
// If Dir is SelectDefault, the case represents a default case.
// Chan and Send must be zero Values.
// If Dir is SelectSend, the case represents a send operation.
// Normally Chan's underlying value must be a channel, and Send's underlying value must be
// assignable to the channel's element type. As a special case, if Chan is a zero Value,
// then the case is ignored, and the field Send will also be ignored and may be either zero
// or non-zero.
// If Dir is `SELECT_RECV`, the case represents a receive operation.
// Normally Chan's underlying value must be a channel and Send must be a zero Value.
// If Chan is a zero Value, then the case is ignored, but Send must still be a zero Value.
// When a receive operation is selected, the received Value is returned by Select.
export struct SelectCase {
    export dir: SelectDir,
    export chan: Value,
    export send: Value,
}

// STACK_ALLOC_SELECT_CASES represents the length of a slice that we
// pre-allocate in `select` to avoid heap allocations.
const STACK_ALLOC_SELECT_CASES = 4

//x:linkname select reflect.Select
// select executes a select operation described by the list of cases.
// Like the Go select statement, it blocks until at least one of the cases
// can proceed, makes a uniform pseudo-random choice,
// and then executes that case. It returns the index of the chosen case
// and, if that case was a receive operation, the value received and a
// boolean indicating whether the value corresponds to a send on the channel
// (as opposed to a zero value received because the channel is closed).
// Select supports a maximum of 65536 cases.
export function select(cases: [SelectCase]) -> (integer, Value, boolean) {
    let mutable chosen: integer = 0
    let mutable recv = Value {}
    let mutable recv_ok: boolean = false
    let mutable runcases: [RuntimeSelect] = nil
    if cases.length() > STACK_ALLOC_SELECT_CASES {
        runcases = ([RuntimeSelect])::with_length(cases.length())
    }
    (chosen, recv, recv_ok) = select0(cases, runcases)
    return (chosen, recv, recv_ok)
}

function select0(cases: [SelectCase], mutable runcases: [RuntimeSelect]) -> (integer, Value, boolean) {
    let mutable chosen: integer = 0
    let mutable recv = Value {}
    let mutable recv_ok: boolean = false
    if cases.length() > 65536 {
        panic("reflect.Select: too many cases (max 65536)")
    }
    if runcases == nil {
        runcases = ([RuntimeSelect])::with_length_and_capacity(cases.length(), STACK_ALLOC_SELECT_CASES)
    }
    let mutable have_default = false
    for (i, c) in cases {
        let mutable rc = &runcases[i]
        rc.dir = c.dir
        when c.dir is {
            SELECT_DEFAULT => {
                if have_default {
                    panic("reflect.Select: multiple default cases")
                }
                have_default = true
                if c.chan.is_valid() {
                    panic("reflect.Select: default case has Chan value")
                }
                if c.send.is_valid() {
                    panic("reflect.Select: default case has Send value")
                }
            }
            SELECT_SEND => {
                let ch = c.chan
                if not ch.is_valid() {
                    break
                }
                ch.flag.must_be(CHAN)
                ch.flag.must_be_exported()
                let mutable tt = ch.typ() as unsafe::Pointer as &ChanType
                if (tt.dir as ChanDir) & SEND_DIR == 0 {
                    panic("reflect.Select: SendDir case using recv-only channel")
                }
                rc.ch = ch.pointer_inner()
                rc.typ = to_r_type(&tt.type)
                let mutable v = c.send
                if not v.is_valid() {
                    panic("reflect.Select: SendDir case missing Send value")
                }
                v.flag.must_be_exported()
                v = v.assign_to("reflect.Select", tt.elem, nil)
                if v.flag & FLAG_INDIR != 0 {
                    rc.val = v.ptr
                } else {
                    rc.val = (&v.ptr) as unsafe::Pointer
                }
                escapes(rc.val)
            }
            SELECT_RECV => {
                if c.send.is_valid() {
                    panic("reflect.Select: RecvDir case has Send value")
                }
                let ch = c.chan
                if not ch.is_valid() {
                    break
                }
                ch.flag.must_be(CHAN)
                ch.flag.must_be_exported()
                let mutable tt = ch.typ() as unsafe::Pointer as &ChanType
                if (tt.dir as ChanDir) & RECV_DIR == 0 {
                    panic("reflect.Select: RecvDir case using send-only channel")
                }
                rc.ch = ch.pointer_inner()
                rc.typ = to_r_type(&tt.type)
                rc.val = unsafe_new(tt.elem)
            }
            _ => {
                panic("reflect.Select: invalid Dir")
            }
        }
    }
    (chosen, recv_ok) = rselect(runcases)
    if runcases[chosen].dir == SELECT_RECV {
        let tt = runcases[chosen].typ as unsafe::Pointer as &ChanType
        let mutable t = tt.elem
        let p = runcases[chosen].val
        let fl = t.kind() as Flag
        if not t.is_direct_iface() {
            recv = Value { typ_: t, ptr: p, flag: fl | FLAG_INDIR }
        } else {
            recv = Value { typ_: t, ptr: *(p as &unsafe::Pointer), flag: fl }
        }
    }
    return (chosen, recv, recv_ok)
}

//x:linkname unsafe_new reflect.unsafe_New
//x:noescape
extern function unsafe_new(_: &abi::Type) -> unsafe::Pointer

//x:linkname unsafe_new_array reflect.unsafe_NewArray
//x:noescape
extern function unsafe_new_array(_: &abi::Type, _: integer) -> unsafe::Pointer

//x:linkname make_slice reflect.MakeSlice
// make_slice creates a new zero-initialized slice value
// for the specified slice type, length, and capacity.
export function make_slice(mutable typ: Type, len: integer, cap: integer) -> Value {
    typ = to_type(typ.common())
    if typ.kind() != SLICE {
        panic("reflect.MakeSlice of non-slice type")
    }
    if len < 0 {
        panic("reflect.MakeSlice: negative len")
    }
    if cap < 0 {
        panic("reflect.MakeSlice: negative cap")
    }
    if len > cap {
        panic("reflect.MakeSlice: len > cap")
    }
    let mutable s = unsafeheader::Slice { data: unsafe_new_array(&(assert_as<&Rtype>(typ.elem())).t, cap), len: len, cap: cap }
    return Value { typ_: &(assert_as<&Rtype>(typ)).t, ptr: (&s) as unsafe::Pointer, flag: FLAG_INDIR | (SLICE as Flag) }
}

//x:linkname slice_at reflect.SliceAt
// slice_at returns a `Value` representing a slice whose underlying
// data starts at p, with length and capacity equal to n.
// This is like `unsafe::slice`.
export function slice_at(typ: Type, p: unsafe::Pointer, n: integer) -> Value {
    unsafeslice(typ.common(), p, n)
    let mutable s = unsafeheader::Slice { data: p, len: n, cap: n }
    return Value { typ_: slice_of(typ).common(), ptr: (&s) as unsafe::Pointer, flag: FLAG_INDIR | (SLICE as Flag) }
}

//x:linkname make_chan reflect.MakeChan
// make_chan creates a new channel with the specified type and buffer size.
export function make_chan(mutable typ: Type, buffer: integer) -> Value {
    typ = to_type(typ.common())
    if typ.kind() != CHAN {
        panic("reflect.MakeChan of non-chan type")
    }
    if buffer < 0 {
        panic("reflect.MakeChan: negative buffer size")
    }
    if typ.chan_dir() != BOTH_DIR {
        panic("reflect.MakeChan: unidirectional channel type")
    }
    let t = typ.common()
    let ch = makechan(t, buffer)
    return Value { typ_: t, ptr: ch, flag: CHAN as Flag }
}

//x:linkname make_map reflect.MakeMap
// make_map creates a new map with the specified type.
export function make_map(typ: Type) -> Value {
    return make_map_with_size(typ, 0)
}

//x:linkname make_map_with_size reflect.MakeMapWithSize
// make_map_with_size creates a new map with the specified type
// and initial space for approximately n elements.
export function make_map_with_size(mutable typ: Type, n: integer) -> Value {
    typ = to_type(typ.common())
    if typ.kind() != MAP {
        panic("reflect.MakeMapWithSize of non-map type")
    }
    let t = typ.common()
    let m = makemap(t, n)
    return Value { typ_: t, ptr: m, flag: MAP as Flag }
}

//x:linkname indirect reflect.Indirect
// indirect returns the value that v points to.
// If v is a nil pointer, Indirect returns a zero Value.
// If v is not a pointer, Indirect returns v.
export function indirect(v: Value) -> Value {
    if v.kind() != POINTER {
        return v
    }
    return v.elem()
}

//x:linkname value_of reflect.ValueOf
// value_of returns a new Value initialized to the concrete value
// stored in the interface i. ValueOf(nil) returns the zero Value.
export function value_of(i: any) -> Value {
    if i == nil {
        return Value {}
    }
    return unpack_eface(i)
}

//x:linkname zero reflect.Zero
// zero returns a Value representing the zero value for the specified type.
// The result is different from the zero value of the Value struct,
// which represents no value at all.
// For example, Zero(TypeOf(42)) returns a Value with Kind `INT` and value 0.
// The returned value is neither addressable nor settable.
export function zero(typ: Type) -> Value {
    if typ == nil {
        panic("reflect: Zero(nil)")
    }
    let mutable t = &(assert_as<&Rtype>(typ)).t
    let fl = t.kind() as Flag
    if not t.is_direct_iface() {
        let mutable p: unsafe::Pointer = nil
        if t.size() <= abi::ZERO_VAL_SIZE {
            p = (&zero_val[0]) as unsafe::Pointer
        } else {
            p = unsafe_new(t)
        }
        return Value { typ_: t, ptr: p, flag: fl | FLAG_INDIR }
    }
    return Value { typ_: t, ptr: nil, flag: fl }
}

//x:linkname zero_val runtime.zeroVal
let mutable zero_val: [byte; abi::ZERO_VAL_SIZE]

//x:linkname new reflect.New
// new returns a Value representing a pointer to a new zero value
// for the specified type. That is, the returned Value's Type is [PointerTo](typ).
export function new(typ: Type) -> Value {
    if typ == nil {
        panic("reflect: New(nil)")
    }
    let t = &(assert_as<&Rtype>(typ)).t
    let mutable pt = ptr_to_inner(t)
    if not pt.is_direct_iface() {
        panic("reflect: New of type that may not be allocated in heap (possibly undefined cgo C type)")
    }
    let ptr = unsafe_new(t)
    let fl = POINTER as Flag
    return Value { typ_: pt, ptr: ptr, flag: fl }
}

//x:linkname new_at reflect.NewAt
// new_at returns a Value representing a pointer to a value of the
// specified type, using p as that pointer.
export function new_at(typ: Type, p: unsafe::Pointer) -> Value {
    let fl = POINTER as Flag
    let mutable t = assert_as<&Rtype>(typ)
    return Value { typ_: t.ptr_to(), ptr: p, flag: fl }
}

// Value.assign_to returns a value v that can be assigned directly to dst.
// It panics if v is not assignable to dst.
// For a conversion to an interface type, target, if not nil,
// is a suggested scratch space to use.
// target must be initialized memory (or nil).
function (mutable v: Value).assign_to(context: string, mutable dst: &abi::Type, mutable target: unsafe::Pointer) -> Value {
    if v.flag & FLAG_METHOD != 0 {
        v = make_method_value(context, v)
    }
    when {
        directly_assignable(dst, v.typ()) => {
            let mutable fl = (v.flag & (FLAG_ADDR | FLAG_INDIR)) | v.flag.ro()
            fl |= dst.kind() as Flag
            return Value { typ_: dst, ptr: v.ptr, flag: fl }
        }
        implements(dst, v.typ()) => {
            if v.kind() == INTERFACE and v.is_nil() {
                return Value { typ_: dst, ptr: nil, flag: INTERFACE as Flag }
            }
            let x = value_interface(v, false)
            if target == nil {
                target = unsafe_new(dst)
            }
            if dst.num_method() == 0 {
                *(target as &any) = x
            } else {
                iface_e2_i(dst, x, target)
            }
            return Value { typ_: dst, ptr: target, flag: FLAG_INDIR | (INTERFACE as Flag) }
        }
    }
    panic(context + ": value of type " + string_for(v.typ()) + " is not assignable to type " + string_for(dst))
}

// Value.convert returns the value v converted to type t.
// If the usual Go conversion rules do not allow conversion
// of the value v to type t, or if converting v to type t panics, Convert panics.
export function (mutable v: Value).convert(mutable t: Type) -> Value {
    if v.flag & FLAG_METHOD != 0 {
        v = make_method_value("Convert", v)
    }
    t = to_type(t.common())
    let op = convert_op(t.common(), v.typ())
    if op == nil {
        panic("reflect.Value.Convert: value of type " + string_for(v.typ()) + " cannot be converted to type " + t.string())
    }
    return op(v, t)
}

// Value.can_convert reports whether the value v can be converted to type t.
// If v.CanConvert(t) returns true then v.Convert(t) will not panic.
export function (v: Value).can_convert(mutable t: Type) -> boolean {
    let vt = v.type()
    t = to_type(t.common())
    if not vt.convertible_to(t) {
        return false
    }
    when {
        vt.kind() == SLICE and t.kind() == ARRAY => {
            if t.len() > v.len() {
                return false
            }
        }
        vt.kind() == SLICE and t.kind() == POINTER and t.elem().kind() == ARRAY => {
            let n = t.elem().len()
            if n > v.len() {
                return false
            }
        }
    }
    return true
}

// Value.comparable reports whether the value v is comparable.
// If the type of v is an interface, this checks the dynamic type.
// If this reports true then v.Interface() == x will not panic for any x,
// nor will v.Equal(u) for any Value u.
export function (v: Value).comparable() -> boolean {
    let k = v.kind()
    when k is {
        INVALID => {
            return false
        }
        ARRAY => {
            when v.type().elem().kind() is {
                INTERFACE | ARRAY | STRUCT => {
                    {
                        let mutable i = 0
                        while i < v.type().len() {
                            if not v.index(i).comparable() {
                                return false
                            }
                            i += 1
                        }
                    }
                    return true
                }
            }
            return v.type().comparable()
        }
        INTERFACE => {
            return v.is_nil() or v.elem().comparable()
        }
        STRUCT => {
            for (_, value) in v.fields() {
                if not value.comparable() {
                    return false
                }
            }
            return true
        }
        _ => {
            return v.type().comparable()
        }
    }
}

// Value.equal reports true if v is equal to u.
// For two invalid values, Equal will report true.
// For an interface value, Equal will compare the value within the interface.
// Otherwise, If the values have different types, Equal will report false.
// Otherwise, for arrays and structs Equal will compare each element in order,
// and report false if it finds non-equal elements.
// During all comparisons, if values of the same type are compared,
// and the type is not comparable, Equal will panic.
export function (mutable v: Value).equal(mutable u: Value) -> boolean {
    if v.kind() == INTERFACE {
        v = v.elem()
    }
    if u.kind() == INTERFACE {
        u = u.elem()
    }
    if not v.is_valid() or not u.is_valid() {
        return v.is_valid() == u.is_valid()
    }
    if v.kind() != u.kind() or v.type() != u.type() {
        return false
    }
    when v.kind() is {
        BOOL => {
            return v.bool() == u.bool()
        }
        INT | INT8 | INT16 | INT32 | INT64 => {
            return v.int() == u.int()
        }
        UINT | UINT8 | UINT16 | UINT32 | UINT64 | UINTPTR => {
            return v.uint() == u.uint()
        }
        FLOAT32 | FLOAT64 => {
            return v.float() == u.float()
        }
        COMPLEX64 | COMPLEX128 => {
            return v.complex() == u.complex()
        }
        STRING => {
            return v.string() == u.string()
        }
        CHAN | POINTER | UNSAFE_POINTER => {
            return v.pointer() == u.pointer()
        }
        ARRAY => {
            let vl = v.len()
            if vl == 0 {
                if not v.type().elem().comparable() {
                    break
                }
                return true
            }
            {
                let mutable i = 0
                while i < vl {
                    if not v.index(i).equal(u.index(i)) {
                        return false
                    }
                    i += 1
                }
            }
            return true
        }
        STRUCT => {
            let nf = v.num_field()
            {
                let mutable i = 0
                while i < nf {
                    if not v.field(i).equal(u.field(i)) {
                        return false
                    }
                    i += 1
                }
            }
            return true
        }
        FUNC | MAP | SLICE => {
            break
        }
        _ => {
            panic("reflect.Value.Equal: invalid Kind")
        }
    }
    panic("reflect.Value.Equal: values of type " + v.type().string() + " are not comparable")
}

//x:linkname convert_op reflect.convertOp
// convert_op returns the function to convert a value of type src
// to a value of type dst. If the conversion is illegal, convertOp returns nil.
function convert_op(mutable dst: &abi::Type, mutable src: &abi::Type) -> (Value, Type) -> Value {
    when src.kind() as Kind is {
        INT | INT8 | INT16 | INT32 | INT64 => {
            when dst.kind() as Kind is {
                INT | INT8 | INT16 | INT32 | INT64 | UINT | UINT8 | UINT16 | UINT32 | UINT64 | UINTPTR => {
                    return cvt_int
                }
                FLOAT32 | FLOAT64 => {
                    return cvt_int_float
                }
                STRING => {
                    return cvt_int_string
                }
            }
        }
        UINT | UINT8 | UINT16 | UINT32 | UINT64 | UINTPTR => {
            when dst.kind() as Kind is {
                INT | INT8 | INT16 | INT32 | INT64 | UINT | UINT8 | UINT16 | UINT32 | UINT64 | UINTPTR => {
                    return cvt_uint
                }
                FLOAT32 | FLOAT64 => {
                    return cvt_uint_float
                }
                STRING => {
                    return cvt_uint_string
                }
            }
        }
        FLOAT32 | FLOAT64 => {
            when dst.kind() as Kind is {
                INT | INT8 | INT16 | INT32 | INT64 => {
                    return cvt_float_int
                }
                UINT | UINT8 | UINT16 | UINT32 | UINT64 | UINTPTR => {
                    return cvt_float_uint
                }
                FLOAT32 | FLOAT64 => {
                    return cvt_float
                }
            }
        }
        COMPLEX64 | COMPLEX128 => {
            when dst.kind() as Kind is {
                COMPLEX64 | COMPLEX128 => {
                    return cvt_complex
                }
            }
        }
        STRING => {
            if dst.kind() == abi::SLICE {
                when dst.elem().kind() as Kind is {
                    UINT8 => {
                        return cvt_string_bytes
                    }
                    INT32 => {
                        return cvt_string_runes
                    }
                }
            }
        }
        SLICE => {
            if dst.kind() == abi::STRING {
                when src.elem().kind() as Kind is {
                    UINT8 => {
                        return cvt_bytes_string
                    }
                    INT32 => {
                        return cvt_runes_string
                    }
                }
            }
            if dst.kind() == abi::POINTER and dst.elem().kind() == abi::ARRAY and src.elem() == dst.elem().elem() {
                return cvt_slice_array_ptr
            }
            if dst.kind() == abi::ARRAY and src.elem() == dst.elem() {
                return cvt_slice_array
            }
        }
        CHAN => {
            if dst.kind() == abi::CHAN and special_channel_assignability(dst, src) {
                return cvt_direct
            }
        }
    }
    if have_identical_underlying_type(dst, src, false) {
        return cvt_direct
    }
    if dst.kind() == abi::POINTER and name_for(dst) == "" and src.kind() == abi::POINTER and name_for(src) == "" and have_identical_underlying_type(elem(dst), elem(src), false) {
        return cvt_direct
    }
    if implements(dst, src) {
        if src.kind() == abi::INTERFACE {
            return cvt_i2_i
        }
        return cvt_t2_i
    }
    return nil
}

//x:linkname make_int reflect.makeInt
// make_int returns a Value of type t equal to bits (possibly truncated),
// where t is a signed or unsigned int type.
function make_int(f: Flag, bits: uint64, t: Type) -> Value {
    let mutable typ = t.common()
    let ptr = unsafe_new(typ)
    when typ.size() is {
        1 => {
            *(ptr as &uint8) = bits as uint8
        }
        2 => {
            *(ptr as &uint16) = bits as uint16
        }
        4 => {
            *(ptr as &uint32) = bits as uint32
        }
        8 => {
            *(ptr as &uint64) = bits
        }
    }
    return Value { typ_: typ, ptr: ptr, flag: f | FLAG_INDIR | (typ.kind() as Flag) }
}

//x:linkname make_float reflect.makeFloat
// make_float returns a Value of type t equal to v (possibly truncated to float32),
// where t is a float32 or float64 type.
function make_float(f: Flag, v: float, t: Type) -> Value {
    let mutable typ = t.common()
    let ptr = unsafe_new(typ)
    when typ.size() is {
        4 => {
            *(ptr as &float32) = v as float32
        }
        8 => {
            *(ptr as &float) = v
        }
    }
    return Value { typ_: typ, ptr: ptr, flag: f | FLAG_INDIR | (typ.kind() as Flag) }
}

//x:linkname make_float32 reflect.makeFloat32
// make_float32 returns a Value of type t equal to v, where t is a float32 type.
function make_float32(f: Flag, v: float32, t: Type) -> Value {
    let mutable typ = t.common()
    let ptr = unsafe_new(typ)
    *(ptr as &float32) = v
    return Value { typ_: typ, ptr: ptr, flag: f | FLAG_INDIR | (typ.kind() as Flag) }
}

//x:linkname make_complex reflect.makeComplex
// make_complex returns a Value of type t equal to v (possibly truncated to complex64),
// where t is a complex64 or complex128 type.
function make_complex(f: Flag, v: complex64, t: Type) -> Value {
    let mutable typ = t.common()
    let ptr = unsafe_new(typ)
    when typ.size() is {
        8 => {
            *(ptr as &complex32) = v as complex32
        }
        16 => {
            *(ptr as &complex64) = v
        }
    }
    return Value { typ_: typ, ptr: ptr, flag: f | FLAG_INDIR | (typ.kind() as Flag) }
}

//x:linkname make_string reflect.makeString
function make_string(f: Flag, v: string, t: Type) -> Value {
    let mutable ret = new(t).elem()
    ret.set_string(v)
    ret.flag = (ret.flag & ~(FLAG_ADDR as Flag)) | f
    return ret
}

//x:linkname make_bytes reflect.makeBytes
function make_bytes(f: Flag, v: [byte], t: Type) -> Value {
    let mutable ret = new(t).elem()
    ret.set_bytes(v)
    ret.flag = (ret.flag & ~(FLAG_ADDR as Flag)) | f
    return ret
}

//x:linkname make_runes reflect.makeRunes
function make_runes(f: Flag, v: [character], t: Type) -> Value {
    let mutable ret = new(t).elem()
    ret.set_runes(v)
    ret.flag = (ret.flag & ~(FLAG_ADDR as Flag)) | f
    return ret
}

//x:linkname cvt_int reflect.cvtInt
// convertOp: intXX -> [u]intXX
function cvt_int(v: Value, t: Type) -> Value {
    return make_int(v.flag.ro(), v.int() as uint64, t)
}

//x:linkname cvt_uint reflect.cvtUint
// convertOp: uintXX -> [u]intXX
function cvt_uint(v: Value, t: Type) -> Value {
    return make_int(v.flag.ro(), v.uint(), t)
}

//x:linkname cvt_float_int reflect.cvtFloatInt
// convertOp: floatXX -> intXX
function cvt_float_int(v: Value, t: Type) -> Value {
    return make_int(v.flag.ro(), v.float() as int64 as uint64, t)
}

//x:linkname cvt_float_uint reflect.cvtFloatUint
// convertOp: floatXX -> uintXX
function cvt_float_uint(v: Value, t: Type) -> Value {
    return make_int(v.flag.ro(), v.float() as uint64, t)
}

//x:linkname cvt_int_float reflect.cvtIntFloat
// convertOp: intXX -> floatXX
function cvt_int_float(v: Value, t: Type) -> Value {
    return make_float(v.flag.ro(), v.int() as float, t)
}

//x:linkname cvt_uint_float reflect.cvtUintFloat
// convertOp: uintXX -> floatXX
function cvt_uint_float(v: Value, t: Type) -> Value {
    return make_float(v.flag.ro(), v.uint() as float, t)
}

//x:linkname cvt_float reflect.cvtFloat
// convertOp: floatXX -> floatXX
function cvt_float(v: Value, t: Type) -> Value {
    if v.type().kind() == FLOAT32 and t.kind() == FLOAT32 {
        return make_float32(v.flag.ro(), *(v.ptr as &float32), t)
    }
    return make_float(v.flag.ro(), v.float(), t)
}

//x:linkname cvt_complex reflect.cvtComplex
// convertOp: complexXX -> complexXX
function cvt_complex(v: Value, t: Type) -> Value {
    return make_complex(v.flag.ro(), v.complex(), t)
}

//x:linkname cvt_int_string reflect.cvtIntString
// convertOp: intXX -> string
function cvt_int_string(v: Value, t: Type) -> Value {
    let mutable s = "\uFFFD"
    {
        let x = v.int()
        if x as character as int64 == x {
            s = x as character as string
        }
    }
    return make_string(v.flag.ro(), s, t)
}

//x:linkname cvt_uint_string reflect.cvtUintString
// convertOp: uintXX -> string
function cvt_uint_string(v: Value, t: Type) -> Value {
    let mutable s = "\uFFFD"
    {
        let x = v.uint()
        if x as character as uint64 == x {
            s = x as character as string
        }
    }
    return make_string(v.flag.ro(), s, t)
}

//x:linkname cvt_bytes_string reflect.cvtBytesString
// convertOp: [byte] -> string
function cvt_bytes_string(v: Value, t: Type) -> Value {
    return make_string(v.flag.ro(), v.bytes() as string, t)
}

//x:linkname cvt_string_bytes reflect.cvtStringBytes
// convertOp: string -> [byte]
function cvt_string_bytes(v: Value, t: Type) -> Value {
    return make_bytes(v.flag.ro(), v.string() as [byte], t)
}

//x:linkname cvt_runes_string reflect.cvtRunesString
// convertOp: []character -> string
function cvt_runes_string(v: Value, t: Type) -> Value {
    return make_string(v.flag.ro(), v.runes() as string, t)
}

//x:linkname cvt_string_runes reflect.cvtStringRunes
// convertOp: string -> []character
function cvt_string_runes(v: Value, t: Type) -> Value {
    return make_runes(v.flag.ro(), v.string() as [character], t)
}

//x:linkname cvt_slice_array_ptr reflect.cvtSliceArrayPtr
// convertOp: []T -> *[N]T
function cvt_slice_array_ptr(v: Value, t: Type) -> Value {
    let n = t.elem().len()
    if n > v.len() {
        panic("reflect: cannot convert slice with length " + strconv::itoa(v.len()) + " to pointer to array with length " + strconv::itoa(n))
    }
    let h = v.ptr as &unsafeheader::Slice
    return Value { typ_: t.common(), ptr: h.data, flag: (v.flag & ~((FLAG_INDIR | FLAG_ADDR | FLAG_KIND_MASK) as Flag)) | (POINTER as Flag) }
}

//x:linkname cvt_slice_array reflect.cvtSliceArray
// convertOp: []T -> [N]T
function cvt_slice_array(v: Value, t: Type) -> Value {
    let n = t.len()
    if n > v.len() {
        panic("reflect: cannot convert slice with length " + strconv::itoa(v.len()) + " to array with length " + strconv::itoa(n))
    }
    let h = v.ptr as &unsafeheader::Slice
    let typ = t.common()
    let mutable ptr = h.data
    let c = unsafe_new(typ)
    typedmemmove(typ, c, ptr)
    ptr = c
    return Value { typ_: typ, ptr: ptr, flag: (v.flag & ~((FLAG_ADDR | FLAG_KIND_MASK) as Flag)) | (ARRAY as Flag) }
}

//x:linkname cvt_direct reflect.cvtDirect
// convertOp: direct copy
function cvt_direct(v: Value, typ: Type) -> Value {
    let mutable f = v.flag
    let t = typ.common()
    let mutable ptr = v.ptr
    if f & FLAG_ADDR != 0 {
        let c = unsafe_new(t)
        typedmemmove(t, c, ptr)
        ptr = c
        f &= ~(FLAG_ADDR as Flag)
    }
    return Value { typ_: t, ptr: ptr, flag: v.flag.ro() | f }
}

//x:linkname cvt_t2_i reflect.cvtT2I
// convertOp: concrete -> interface
function cvt_t2_i(v: Value, typ: Type) -> Value {
    let target = unsafe_new(typ.common())
    let x = value_interface(v, false)
    if typ.num_method() == 0 {
        *(target as &any) = x
    } else {
        iface_e2_i(typ.common(), x, target)
    }
    return Value { typ_: typ.common(), ptr: target, flag: v.flag.ro() | FLAG_INDIR | (INTERFACE as Flag) }
}

//x:linkname cvt_i2_i reflect.cvtI2I
// convertOp: interface -> interface
function cvt_i2_i(v: Value, typ: Type) -> Value {
    if v.is_nil() {
        let mutable ret = zero(typ)
        ret.flag |= v.flag.ro()
        return ret
    }
    return cvt_t2_i(v.elem(), typ)
}

// implemented in ../runtime
//x:noescape
extern function chancap(ch: unsafe::Pointer) -> integer

//x:noescape
extern function chanclose(ch: unsafe::Pointer)

//x:noescape
extern function chanlen(ch: unsafe::Pointer) -> integer

//x:noescape
extern function chanrecv(ch: unsafe::Pointer, nb: boolean, val: unsafe::Pointer) -> (boolean, boolean)

//x:noescape
extern function chansend0(ch: unsafe::Pointer, val: unsafe::Pointer, nb: boolean) -> boolean

function chansend(ch: unsafe::Pointer, val: unsafe::Pointer, nb: boolean) -> boolean {
    content_escapes(val)
    return chansend0(ch, val, nb)
}

extern function makechan(typ: &abi::Type, size: integer) -> unsafe::Pointer

extern function makemap(t: &abi::Type, cap: integer) -> unsafe::Pointer

//x:noescape
extern function mapaccess(t: &abi::Type, m: unsafe::Pointer, key: unsafe::Pointer) -> unsafe::Pointer

//x:noescape
extern function mapaccess_faststr(t: &abi::Type, m: unsafe::Pointer, key: string) -> unsafe::Pointer

//x:noescape
extern function mapassign0(t: &abi::Type, m: unsafe::Pointer, key: unsafe::Pointer, val: unsafe::Pointer)

// mapassign should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/modern-go/reflect2
// - github.com/goccy/go-json
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname mapassign reflect.mapassign
function mapassign(t: &abi::Type, m: unsafe::Pointer, key: unsafe::Pointer, val: unsafe::Pointer) {
    content_escapes(key)
    content_escapes(val)
    mapassign0(t, m, key, val)
}

//x:noescape
extern function mapassign_faststr0(t: &abi::Type, m: unsafe::Pointer, key: string, val: unsafe::Pointer)

function mapassign_faststr(t: &abi::Type, m: unsafe::Pointer, mutable key: string, val: unsafe::Pointer) {
    content_escapes(((&key) as unsafe::Pointer as &unsafeheader::StringValue).data)
    content_escapes(val)
    mapassign_faststr0(t, m, key, val)
}

//x:noescape
extern function mapdelete(t: &abi::Type, m: unsafe::Pointer, key: unsafe::Pointer)

//x:noescape
extern function mapdelete_faststr(t: &abi::Type, m: unsafe::Pointer, key: string)

//x:noescape
extern function maplen(m: unsafe::Pointer) -> integer

extern function mapclear(t: &abi::Type, m: unsafe::Pointer)

// call calls fn with "stackArgsSize" bytes of stack arguments laid out
// at stackArgs and register arguments laid out in regArgs. frameSize is
// the total amount of stack space that will be reserved by call, so this
// should include enough space to spill register arguments to the stack in
// case of preemption.
// After fn returns, call copies stackArgsSize-stackRetOffset result bytes
// back into stackArgs+stackRetOffset before returning, for any return
// values passed on the stack. Register-based return values will be found
// in the same regArgs structure.
// regArgs must also be prepared with an appropriate ReturnIsPtr bitmap
// indicating which registers will contain pointer-valued return values. The
// purpose of this bitmap is to keep pointers visible to the GC between
// returning from reflectcall and actually using them.
// If copying result bytes back from the stack, the caller must pass the
// argument frame type as stackArgsType, so that call can execute appropriate
// write barriers during the copy.
// Arguments passed through to call do not escape. The type is used only in a
// very limited callee of call, the stackArgs are copied, and regArgs is only
// used in the call frame.
//x:noescape
//x:linkname call runtime.reflectcall
extern function call(stack_args_type: &abi::Type, f: unsafe::Pointer, stack_args: unsafe::Pointer, stack_args_size: uint32, stack_ret_offset: uint32, frame_size: uint32, reg_args: &abi::RegArgs)

//x:linkname iface_e2_i reflect.ifaceE2I
extern function iface_e2_i(t: &abi::Type, src: any, dst: unsafe::Pointer)

// memmove copies size bytes to dst from src. No write barriers are used.
//x:noescape
extern function memmove(dst: unsafe::Pointer, src: unsafe::Pointer, size: uintptr)

// typedmemmove copies a value of type t to dst from src.
//x:noescape
extern function typedmemmove(t: &abi::Type, dst: unsafe::Pointer, src: unsafe::Pointer)

// typedmemclr zeros the value at ptr of type t.
//x:noescape
extern function typedmemclr(t: &abi::Type, ptr: unsafe::Pointer)

// typedmemclrpartial is like typedmemclr but assumes that
// dst points off bytes into the value and only clears size bytes.
//x:noescape
extern function typedmemclrpartial(t: &abi::Type, ptr: unsafe::Pointer, off: uintptr, size: uintptr)

// typedslicecopy copies a slice of elemType values from src to dst,
// returning the number of elements copied.
//x:noescape
extern function typedslicecopy(t: &abi::Type, dst: unsafeheader::Slice, src: unsafeheader::Slice) -> integer

// typedarrayclear zeroes the value at ptr of an array of elemType,
// only clears len elem.
//x:noescape
extern function typedarrayclear(elem_type: &abi::Type, ptr: unsafe::Pointer, len: integer)

//x:noescape
extern function typehash(t: &abi::Type, p: unsafe::Pointer, h: uintptr) -> uintptr

//x:linkname verify_not_in_heap_ptr reflect.verifyNotInHeapPtr
extern function verify_not_in_heap_ptr(p: uintptr) -> boolean

//x:noescape
extern function growslice(t: &abi::Type, old: unsafeheader::Slice, num: integer) -> unsafeheader::Slice

//x:noescape
extern function unsafeslice(t: &abi::Type, ptr: unsafe::Pointer, len: integer)

// Dummy annotation marking that the value x escapes,
// for use in cases where the reflect code is so clever that
// the compiler cannot follow.
function escapes(x: any) {
    if dummy.b {
        dummy.x = x
    }
}

let mutable dummy: struct { b: boolean, x: any }

//x:linkname content_escapes reflect.contentEscapes
// Dummy annotation marking that the content of value x
// escapes (i.e. modeling roughly heap=*x),
// for use in cases where the reflect code is so clever that
// the compiler cannot follow.
function content_escapes(x: unsafe::Pointer) {
    if dummy.b {
        escapes(*(x as &any))
    }
}
