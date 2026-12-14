// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/reflectlite/value.go
module reflectlite

import internal.abi
import internal.goarch
import internal.unsafeheader
import runtime
import unsafe

// Value is the reflection interface to a Go value.
// Not all methods apply to all kinds of values. Restrictions,
// if any, are noted in the documentation for each method.
// Use the Kind method to find out the kind of value before
// calling kind-specific methods. Calling a method
// inappropriate to the kind of type causes a run time panic.
// The zero Value represents no value.
// Its IsValid method returns false, its Kind method returns Invalid,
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

function (self_recv: Value).must_be_assignable() {
    self_recv.flag.must_be_assignable()
}

function (self_recv: Value).must_be_exported() {
    self_recv.flag.must_be_exported()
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

function (v: Value).typ() -> &abi::Type {
    return abi::no_escape(v.typ_ as unsafe::Pointer) as &abi::Type
}

// Value.pointer returns the underlying pointer represented by v.
// v.Kind() must be Pointer, Map, Chan, Func, or UnsafePointer
function (v: Value).pointer() -> unsafe::Pointer {
    if v.typ().size() != goarch::PTR_SIZE or not v.typ().pointers() {
        panic("can't call pointer on a non-pointer Value")
    }
    if v.flag & FLAG_INDIR != 0 {
        return *(v.ptr as &unsafe::Pointer)
    }
    return v.ptr
}

//go:linkname pack_eface internal/reflectlite.packEface
// pack_eface converts v to the empty interface.
function pack_eface(v: Value) -> any {
    let mutable t = v.typ()
    let mutable i: any = nil
    let mutable e = (&i) as unsafe::Pointer as &abi::EmptyInterface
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
            e.data = ptr
        }
        v.flag & FLAG_INDIR != 0 => {
            e.data = *(v.ptr as &unsafe::Pointer)
        }
        _ => {
            e.data = v.ptr
        }
    }
    e.type = t
    return i
}

//go:linkname unpack_eface internal/reflectlite.unpackEface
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
// a Value that does not support it. Such cases are documented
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

//go:linkname method_name internal/reflectlite.methodName
// method_name returns the name of the calling method,
// assumed to be two stack frames above.
function method_name() -> string {
    let (pc, _, _, _) = runtime::caller(2)
    let mutable f = runtime::func_for_pc(pc)
    if f == nil {
        return "unknown method"
    }
    return f.name()
}

// Flag.must_be_exported panics if f records that the value was obtained using
// an unexported field.
function (f: Flag).must_be_exported() {
    if f == 0 {
        panic(&ValueError { method: method_name(), kind: 0 })
    }
    if f & FLAG_RO != 0 {
        panic("reflect: " + method_name() + " using value obtained using unexported field")
    }
}

// Flag.must_be_assignable panics if f records that the value is not assignable,
// which is to say that either it was obtained using an unexported field
// or it is not addressable.
function (f: Flag).must_be_assignable() {
    if f == 0 {
        panic(&ValueError { method: method_name(), kind: abi::INVALID })
    }
    if f & FLAG_RO != 0 {
        panic("reflect: " + method_name() + " using value obtained using unexported field")
    }
    if f & FLAG_ADDR == 0 {
        panic("reflect: " + method_name() + " using unaddressable value")
    }
}

// Value.can_set reports whether the value of v can be changed.
// A Value can be changed only if it is addressable and was not
// obtained by the use of unexported struct fields.
// If CanSet returns false, calling Set or any type-specific
// setter (e.g., SetBool, SetInt) will panic.
export function (v: Value).can_set() -> boolean {
    return v.flag & (FLAG_ADDR | FLAG_RO) == FLAG_ADDR
}

// Value.elem returns the value that the interface v contains
// or that the pointer v points to.
// It panics if v's Kind is not Interface or Pointer.
// It returns the zero Value if v is nil.
export function (v: Value).elem() -> Value {
    let k = v.flag.kind()
    when k is {
        abi::INTERFACE => {
            let mutable eface: any = nil
            if v.typ().num_method() == 0 {
                eface = *(v.ptr as &any)
            } else {
                eface = (*(v.ptr as &interface { function m() })) as any
            }
            let mutable x = unpack_eface(eface)
            if x.flag != 0 {
                x.flag |= v.flag.ro()
            }
            return x
        }
        abi::POINTER => {
            let mutable ptr = v.ptr
            if v.flag & FLAG_INDIR != 0 {
                ptr = *(ptr as &unsafe::Pointer)
            }
            if ptr == nil {
                return Value {}
            }
            let tt = v.typ() as unsafe::Pointer as &PtrType
            let mutable typ = tt.elem
            let mutable fl = (v.flag & FLAG_RO) | FLAG_INDIR | FLAG_ADDR
            fl |= typ.kind() as Flag
            return Value { typ_: typ, ptr: ptr, flag: fl }
        }
    }
    panic(&ValueError { method: "reflectlite.Value.Elem", kind: v.flag.kind() })
}

//go:linkname value_interface internal/reflectlite.valueInterface
function value_interface(v: Value) -> any {
    if v.flag == 0 {
        panic(&ValueError { method: "reflectlite.Value.Interface", kind: 0 })
    }
    if v.flag.kind() == abi::INTERFACE {
        if v.num_method() == 0 {
            return *(v.ptr as &any)
        }
        return *(v.ptr as &interface { function m() })
    }
    return pack_eface(v)
}

// Value.is_nil reports whether its argument v is nil. The argument must be
// a chan, func, interface, map, pointer, or slice value; if it is
// not, IsNil panics. Note that IsNil is not always equivalent to a
// regular comparison with nil in Go. For example, if v was created
// by calling ValueOf with an uninitialized interface variable i,
// i==nil will be true but v.IsNil will panic as v will be the zero
// Value.
export function (v: Value).is_nil() -> boolean {
    let k = v.flag.kind()
    when k is {
        abi::CHAN | abi::FUNC | abi::MAP | abi::POINTER | abi::UNSAFE_POINTER => {
            let mutable ptr = v.ptr
            if v.flag & FLAG_INDIR != 0 {
                ptr = *(ptr as &unsafe::Pointer)
            }
            return ptr == nil
        }
        abi::INTERFACE | abi::SLICE => {
            return *(v.ptr as &unsafe::Pointer) == nil
        }
    }
    panic(&ValueError { method: "reflectlite.Value.IsNil", kind: v.flag.kind() })
}

// Value.is_valid reports whether v represents a value.
// It returns false if v is the zero Value.
// If IsValid returns false, all other methods except String panic.
// Most functions and methods never return an invalid Value.
// If one does, its documentation states the conditions explicitly.
export function (v: Value).is_valid() -> boolean {
    return v.flag != 0
}

// Value.kind returns v's Kind.
// If v is the zero Value (IsValid returns false), Kind returns Invalid.
export function (v: Value).kind() -> Kind {
    return v.flag.kind()
}

//go:noescape
extern function chanlen(_: unsafe::Pointer) -> integer

//go:noescape
extern function maplen(_: unsafe::Pointer) -> integer

// Value.len returns v's length.
// It panics if v's Kind is not Array, Chan, Map, Slice, or String.
export function (v: Value).len() -> integer {
    let k = v.flag.kind()
    when k is {
        abi::ARRAY => {
            let tt = v.typ() as unsafe::Pointer as &ArrayType
            return tt.len as integer
        }
        abi::CHAN => {
            return chanlen(v.pointer())
        }
        abi::MAP => {
            return maplen(v.pointer())
        }
        abi::SLICE => {
            return (v.ptr as &unsafeheader::Slice).len
        }
        abi::STRING => {
            return (v.ptr as &unsafeheader::StringValue).len
        }
    }
    panic(&ValueError { method: "reflectlite.Value.Len", kind: v.flag.kind() })
}

// NumMethod returns the number of exported methods in the value's method set.
function (v: Value).num_method() -> integer {
    if v.typ() == nil {
        panic(&ValueError { method: "reflectlite.Value.NumMethod", kind: abi::INVALID })
    }
    return v.typ().num_method()
}

// Value.set assigns x to the value v.
// It panics if CanSet returns false.
// As in Go, x's value must be assignable to v's type.
export function (v: Value).set(mutable x: Value) {
    v.flag.must_be_assignable()
    x.flag.must_be_exported()
    let mutable target: unsafe::Pointer = nil
    if v.flag.kind() == abi::INTERFACE {
        target = v.ptr
    }
    x = x.assign_to("reflectlite.Set", v.typ(), target)
    if x.flag & FLAG_INDIR != 0 {
        typedmemmove(v.typ(), v.ptr, x.ptr)
    } else {
        *(v.ptr as &unsafe::Pointer) = x.ptr
    }
}

// Value.type returns v's type.
export function (v: Value).type() -> Type {
    let f = v.flag
    if f == 0 {
        panic(&ValueError { method: "reflectlite.Value.Type", kind: abi::INVALID })
    }
    return to_r_type(v.typ())
}

//go:linkname unsafe_new internal/reflectlite.unsafe_New
//go:noescape
extern function unsafe_new(_: &abi::Type) -> unsafe::Pointer

//go:linkname value_of internal/reflectlite.ValueOf
// value_of returns a new Value initialized to the concrete value
// stored in the interface i. ValueOf(nil) returns the zero Value.
export function value_of(i: any) -> Value {
    if i == nil {
        return Value {}
    }
    return unpack_eface(i)
}

// Value.assign_to returns a value v that can be assigned directly to typ.
// It panics if v is not assignable to typ.
// For a conversion to an interface type, target is a suggested scratch space to use.
function (v: Value).assign_to(context: string, mutable dst: &abi::Type, mutable target: unsafe::Pointer) -> Value {
    when {
        directly_assignable(dst, v.typ()) => {
            let mutable fl = (v.flag & (FLAG_ADDR | FLAG_INDIR)) | v.flag.ro()
            fl |= dst.kind() as Flag
            return Value { typ_: dst, ptr: v.ptr, flag: fl }
        }
        implements(dst, v.typ()) => {
            if target == nil {
                target = unsafe_new(dst)
            }
            if v.kind() == abi::INTERFACE and v.is_nil() {
                return Value { typ_: dst, ptr: nil, flag: abi::INTERFACE as Flag }
            }
            let x = value_interface(v)
            if dst.num_method() == 0 {
                *(target as &any) = x
            } else {
                iface_e2_i(dst, x, target)
            }
            return Value { typ_: dst, ptr: target, flag: FLAG_INDIR | (abi::INTERFACE as Flag) }
        }
    }
    panic(context + ": value of type " + to_r_type(v.typ()).string() + " is not assignable to type " + to_r_type(dst).string())
}

//go:linkname array_at internal/reflectlite.arrayAt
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

//go:linkname iface_e2_i internal/reflectlite.ifaceE2I
extern function iface_e2_i(t: &abi::Type, src: any, dst: unsafe::Pointer)

// typedmemmove copies a value of type t to dst from src.
//go:noescape
extern function typedmemmove(t: &abi::Type, dst: unsafe::Pointer, src: unsafe::Pointer)
