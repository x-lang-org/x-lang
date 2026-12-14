// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm
// Package js gives access to the WebAssembly host environment when using the js/wasm architecture.
// Its API is based on JavaScript semantics.
//
// This package is EXPERIMENTAL. Its current scope is only to allow tests to run, but not yet to provide a
// comprehensive API for users. It is exempt from the Go compatibility promise.

// Translated from go1.27.5 src/syscall/js/js.go
module js

import runtime
import unsafe

// Ref is used to identify a JavaScript value, since the value itself can not be passed to WebAssembly.
// The JavaScript value "undefined" is represented by the value 0.
// A JavaScript number (64-bit float, except 0 and NaN) is represented by its IEEE 754 binary representation.
// All other values are represented as an IEEE 754 binary representation of NaN with bits 0-31 used as
// an ID and bits 32-34 used to differentiate between string, symbol, function and object.
type Ref = uint64

// NAN_HEAD are the upper 32 bits of a ref which are set if the value is not encoded as an IEEE 754 number (see above).
const NAN_HEAD = 0x7FF80000

// Value represents a JavaScript value. The zero value is the JavaScript value "undefined".
// Values can be checked for equality with the Equal method.
export struct Value {
    _pad0: [() -> unit; 0],
    ref: Ref,
    gc_ptr: &Ref,
}

// the type flags need to be in sync with wasm_exec.js
const TYPE_FLAG_NONE = 0

const TYPE_FLAG_OBJECT = 1

const TYPE_FLAG_STRING = 2

const TYPE_FLAG_SYMBOL = 3

const TYPE_FLAG_FUNCTION = 4

//go:linkname make_value syscall/js.makeValue
function make_value(r: Ref) -> Value {
    let mutable gc_ptr: &Ref = nil
    let type_flag = (r >> 32) & 7
    if (r >> 32) & NAN_HEAD == NAN_HEAD and type_flag != TYPE_FLAG_NONE {
        gc_ptr = &Ref::zero()
        *gc_ptr = r
        runtime::set_finalizer(gc_ptr, function(p: &Ref) {
            finalize_ref(*p)
        })
    }
    return Value { ref: r, gc_ptr: gc_ptr }
}

//go:linkname finalize_ref syscall/js.finalizeRef
//go:wasmimport gojs syscall/js.finalizeRef
extern function finalize_ref(r: Ref)

//go:linkname predef_value syscall/js.predefValue
function predef_value(id: uint32, type_flag: byte) -> Value {
    return Value { ref: ((NAN_HEAD | (type_flag as Ref)) << 32) | (id as Ref) }
}

//go:linkname float_value syscall/js.floatValue
function float_value(mutable f: float) -> Value {
    if f == 0 {
        return value_zero
    }
    if f != f {
        return value_nan
    }
    return Value { ref: *((&f) as unsafe::Pointer as &Ref) }
}

// ErrorValue wraps a JavaScript error.
export struct ErrorValue {
    export value: Value,
}

export function (self_recv: ErrorValue).bool() -> boolean {
    return self_recv.value.bool()
}

export function (self_recv: ErrorValue).call(m: string, args: any...) -> Value {
    return self_recv.value.call(m, args...)
}

export function (self_recv: ErrorValue).delete(p: string) {
    self_recv.value.delete(p)
}

export function (self_recv: ErrorValue).equal(w: Value) -> boolean {
    return self_recv.value.equal(w)
}

export function (self_recv: ErrorValue).float() -> float {
    return self_recv.value.float()
}

export function (self_recv: ErrorValue).get(p: string) -> Value {
    return self_recv.value.get(p)
}

export function (self_recv: ErrorValue).index(i: integer) -> Value {
    return self_recv.value.index(i)
}

export function (self_recv: ErrorValue).instance_of(t: Value) -> boolean {
    return self_recv.value.instance_of(t)
}

export function (self_recv: ErrorValue).int() -> integer {
    return self_recv.value.int()
}

export function (self_recv: ErrorValue).invoke(args: any...) -> Value {
    return self_recv.value.invoke(args...)
}

export function (self_recv: ErrorValue).is_nan() -> boolean {
    return self_recv.value.is_nan()
}

export function (self_recv: ErrorValue).is_null() -> boolean {
    return self_recv.value.is_null()
}

export function (self_recv: ErrorValue).is_undefined() -> boolean {
    return self_recv.value.is_undefined()
}

export function (self_recv: ErrorValue).length() -> integer {
    return self_recv.value.length()
}

export function (self_recv: ErrorValue).new(args: any...) -> Value {
    return self_recv.value.new(args...)
}

export function (self_recv: ErrorValue).set(p: string, x: any) {
    self_recv.value.set(p, x)
}

export function (self_recv: ErrorValue).set_index(i: integer, x: any) {
    self_recv.value.set_index(i, x)
}

export function (self_recv: ErrorValue).string() -> string {
    return self_recv.value.string()
}

export function (self_recv: ErrorValue).truthy() -> boolean {
    return self_recv.value.truthy()
}

export function (self_recv: ErrorValue).type() -> Type {
    return self_recv.value.type()
}

function (self_recv: ErrorValue).float_inner(method: string) -> float {
    return self_recv.value.float_inner(method)
}

function (self_recv: ErrorValue).is_number() -> boolean {
    return self_recv.value.is_number()
}

// ErrorValue.error implements the error interface.
export function (e: ErrorValue).error() -> string {
    return "JavaScript error: " + e.value.get("message").string()
}

//go:linkname value_undefined syscall/js.valueUndefined
let value_undefined = Value { ref: 0 }

//go:linkname value_nan syscall/js.valueNaN
let value_nan = predef_value(0, TYPE_FLAG_NONE)

//go:linkname value_zero syscall/js.valueZero
let value_zero = predef_value(1, TYPE_FLAG_NONE)

//go:linkname value_null syscall/js.valueNull
let value_null = predef_value(2, TYPE_FLAG_NONE)

//go:linkname value_true syscall/js.valueTrue
let value_true = predef_value(3, TYPE_FLAG_NONE)

//go:linkname value_false syscall/js.valueFalse
let value_false = predef_value(4, TYPE_FLAG_NONE)

//go:linkname value_global syscall/js.valueGlobal
let value_global = predef_value(5, TYPE_FLAG_OBJECT)

//go:linkname js_go syscall/js.jsGo
let js_go = predef_value(6, TYPE_FLAG_OBJECT)

//go:linkname object_constructor syscall/js.objectConstructor
let object_constructor = value_global.get("Object")

//go:linkname array_constructor syscall/js.arrayConstructor
let array_constructor = value_global.get("Array")

// Value.equal reports whether v and w are equal according to JavaScript's === operator.
export function (v: Value).equal(w: Value) -> boolean {
    return v.ref == w.ref and v.ref != value_nan.ref
}

//go:linkname undefined syscall/js.Undefined
// undefined returns the JavaScript value "undefined".
export function undefined() -> Value {
    return value_undefined
}

// Value.is_undefined reports whether v is the JavaScript value "undefined".
export function (v: Value).is_undefined() -> boolean {
    return v.ref == value_undefined.ref
}

//go:linkname null syscall/js.Null
// null returns the JavaScript value "null".
export function null() -> Value {
    return value_null
}

// Value.is_null reports whether v is the JavaScript value "null".
export function (v: Value).is_null() -> boolean {
    return v.ref == value_null.ref
}

// Value.is_nan reports whether v is the JavaScript value "NaN".
export function (v: Value).is_nan() -> boolean {
    return v.ref == value_nan.ref
}

//go:linkname global syscall/js.Global
// global returns the JavaScript global object, usually "window" or "global".
export function global() -> Value {
    return value_global
}

//go:linkname value_of syscall/js.ValueOf
// value_of returns x as a JavaScript value:
// | Go                     | JavaScript             |
// | ---------------------- | ---------------------- |
// | js.Value               | [its value]            |
// | js.Func                | function               |
// | nil                    | null                   |
// | bool                   | boolean                |
// | integers and floats    | number                 |
// | string                 | string                 |
// | []interface{}          | new array              |
// | map[string]interface{} | new object             |
// Panics if x is not one of the expected types.
export function value_of(x: any) -> Value {
    when x is {
        Value as x => {
            return x
        }
        Func as x => {
            return x.value
        }
        nil => {
            return value_null
        }
        boolean as x => {
            if x {
                return value_true
            } else {
                return value_false
            }
        }
        integer as x => {
            return float_value(x as float)
        }
        int8 as x => {
            return float_value(x as float)
        }
        int16 as x => {
            return float_value(x as float)
        }
        int32 as x => {
            return float_value(x as float)
        }
        int64 as x => {
            return float_value(x as float)
        }
        uint as x => {
            return float_value(x as float)
        }
        uint8 as x => {
            return float_value(x as float)
        }
        uint16 as x => {
            return float_value(x as float)
        }
        uint32 as x => {
            return float_value(x as float)
        }
        uint64 as x => {
            return float_value(x as float)
        }
        uintptr as x => {
            return float_value(x as float)
        }
        unsafe::Pointer as x => {
            return float_value(x as uintptr as float)
        }
        float32 as x => {
            return float_value(x as float)
        }
        float as x => {
            return float_value(x)
        }
        string as x => {
            return make_value(string_val(x))
        }
        [any] as x => {
            let a = array_constructor.new(x.length())
            for (i, s) in x {
                a.set_index(i, s)
            }
            return a
        }
        {string: any} as x => {
            let o = object_constructor.new()
            for (k, v) in x {
                o.set(k, v)
            }
            return o
        }
        _ => {
            panic("ValueOf: invalid value")
        }
    }
}

//go:linkname string_val syscall/js.stringVal
// string_val copies string x to Javascript and returns a ref.
// Using go:noescape is safe because no references are maintained to the
// Go string x after the syscall returns.
//go:wasmimport gojs syscall/js.stringVal
//go:noescape
extern function string_val(x: string) -> Ref

// Type represents the JavaScript type of a Value.
export type Type = integer

export const TYPE_UNDEFINED: Type = 0

export const TYPE_NULL: Type = 1

export const TYPE_BOOLEAN: Type = 2

export const TYPE_NUMBER: Type = 3

export const TYPE_STRING: Type = 4

export const TYPE_SYMBOL: Type = 5

export const TYPE_OBJECT: Type = 6

export const TYPE_FUNCTION: Type = 7

export function (t: Type).string() -> string {
    when t is {
        TYPE_UNDEFINED => {
            return "undefined"
        }
        TYPE_NULL => {
            return "null"
        }
        TYPE_BOOLEAN => {
            return "boolean"
        }
        TYPE_NUMBER => {
            return "number"
        }
        TYPE_STRING => {
            return "string"
        }
        TYPE_SYMBOL => {
            return "symbol"
        }
        TYPE_OBJECT => {
            return "object"
        }
        TYPE_FUNCTION => {
            return "function"
        }
        _ => {
            panic("bad type")
        }
    }
}

function (t: Type).is_object() -> boolean {
    return t == TYPE_OBJECT or t == TYPE_FUNCTION
}

// Value.type returns the JavaScript type of the value v. It is similar to JavaScript's typeof operator,
// except that it returns TypeNull instead of TypeObject for null.
export function (v: Value).type() -> Type {
    when v.ref is {
        value_undefined.ref => {
            return TYPE_UNDEFINED
        }
        value_null.ref => {
            return TYPE_NULL
        }
        value_true.ref | value_false.ref => {
            return TYPE_BOOLEAN
        }
    }
    if v.is_number() {
        return TYPE_NUMBER
    }
    let type_flag = (v.ref >> 32) & 7
    when type_flag is {
        TYPE_FLAG_OBJECT => {
            return TYPE_OBJECT
        }
        TYPE_FLAG_STRING => {
            return TYPE_STRING
        }
        TYPE_FLAG_SYMBOL => {
            return TYPE_SYMBOL
        }
        TYPE_FLAG_FUNCTION => {
            return TYPE_FUNCTION
        }
        _ => {
            panic("bad type flag")
        }
    }
}

// Value.get returns the JavaScript property p of value v.
// It panics if v is not a JavaScript object.
export function (v: Value).get(p: string) -> Value {
    {
        let v_type = v.type()
        if not v_type.is_object() {
            panic(&ValueError { method: "Value.Get", type: v_type })
        }
    }
    let r = make_value(value_get(v.ref, p))
    runtime::keep_alive(v)
    return r
}

//go:linkname value_get syscall/js.valueGet
// value_get returns a ref to JavaScript property p of ref v.
// Using go:noescape is safe because no references are maintained to the
// Go string p after the syscall returns.
//go:wasmimport gojs syscall/js.valueGet
//go:noescape
extern function value_get(v: Ref, p: string) -> Ref

// Value.set sets the JavaScript property p of value v to ValueOf(x).
// It panics if v is not a JavaScript object.
export function (v: Value).set(p: string, x: any) {
    {
        let v_type = v.type()
        if not v_type.is_object() {
            panic(&ValueError { method: "Value.Set", type: v_type })
        }
    }
    let xv = value_of(x)
    value_set(v.ref, p, xv.ref)
    runtime::keep_alive(v)
    runtime::keep_alive(xv)
}

//go:linkname value_set syscall/js.valueSet
// value_set sets property p of ref v to ref x.
// Using go:noescape is safe because no references are maintained to the
// Go string p after the syscall returns.
//go:wasmimport gojs syscall/js.valueSet
//go:noescape
extern function value_set(v: Ref, p: string, x: Ref)

// Value.delete deletes the JavaScript property p of value v.
// It panics if v is not a JavaScript object.
export function (v: Value).delete(p: string) {
    {
        let v_type = v.type()
        if not v_type.is_object() {
            panic(&ValueError { method: "Value.Delete", type: v_type })
        }
    }
    value_delete(v.ref, p)
    runtime::keep_alive(v)
}

//go:linkname value_delete syscall/js.valueDelete
// value_delete deletes the JavaScript property p of ref v.
// Using go:noescape is safe because no references are maintained to the
// Go string p after the syscall returns.
//go:wasmimport gojs syscall/js.valueDelete
//go:noescape
extern function value_delete(v: Ref, p: string)

// Value.index returns JavaScript index i of value v.
// It panics if v is not a JavaScript object.
export function (v: Value).index(i: integer) -> Value {
    {
        let v_type = v.type()
        if not v_type.is_object() {
            panic(&ValueError { method: "Value.Index", type: v_type })
        }
    }
    let r = make_value(value_index(v.ref, i))
    runtime::keep_alive(v)
    return r
}

//go:linkname value_index syscall/js.valueIndex
//go:wasmimport gojs syscall/js.valueIndex
extern function value_index(v: Ref, i: integer) -> Ref

// Value.set_index sets the JavaScript index i of value v to ValueOf(x).
// It panics if v is not a JavaScript object.
export function (v: Value).set_index(i: integer, x: any) {
    {
        let v_type = v.type()
        if not v_type.is_object() {
            panic(&ValueError { method: "Value.SetIndex", type: v_type })
        }
    }
    let xv = value_of(x)
    value_set_index(v.ref, i, xv.ref)
    runtime::keep_alive(v)
    runtime::keep_alive(xv)
}

//go:linkname value_set_index syscall/js.valueSetIndex
//go:wasmimport gojs syscall/js.valueSetIndex
extern function value_set_index(v: Ref, i: integer, x: Ref)

//go:linkname make_arg_slices syscall/js.makeArgSlices
// make_arg_slices makes two slices to hold JavaScript arg data.
// It can be paired with storeArgs to make-and-store JavaScript arg slices.
// However, the two functions are separated to ensure makeArgSlices is inlined
// which will prevent the slices from being heap allocated for small (<=16)
// numbers of args.
function make_arg_slices(size: integer) -> ([Value], [Ref]) {
    let mutable arg_vals: [Value] = nil
    let mutable arg_refs: [Ref] = nil
    // value chosen for being power of two, and enough to handle all web APIs
    // in particular, note that WebGL2's texImage2D takes up to 10 arguments
    const MAX_STACK_ARGS = 16
    if size <= MAX_STACK_ARGS {
        arg_vals = ([Value])::with_length_and_capacity(size, MAX_STACK_ARGS)
        arg_refs = ([Ref])::with_length_and_capacity(size, MAX_STACK_ARGS)
    } else {
        arg_vals = ([Value])::with_length(size)
        arg_refs = ([Ref])::with_length(size)
    }
    return (arg_vals, arg_refs)
}

//go:linkname store_args syscall/js.storeArgs
// store_args maps input args onto respective Value and ref slices.
// It can be paired with makeArgSlices to make-and-store JavaScript arg slices.
function store_args(args: [any], mutable arg_vals_dst: [Value], mutable arg_refs_dst: [Ref]) {
    for (i, arg) in args {
        let v = value_of(arg)
        arg_vals_dst[i] = v
        arg_refs_dst[i] = v.ref
    }
}

// Value.length returns the JavaScript property "length" of v.
// It panics if v is not a JavaScript object.
export function (v: Value).length() -> integer {
    {
        let v_type = v.type()
        if not v_type.is_object() {
            panic(&ValueError { method: "Value.Length", type: v_type })
        }
    }
    let r = value_length(v.ref)
    runtime::keep_alive(v)
    return r
}

//go:linkname value_length syscall/js.valueLength
//go:wasmimport gojs syscall/js.valueLength
extern function value_length(v: Ref) -> integer

// Value.call does a JavaScript call to the method m of value v with the given arguments.
// It panics if v has no method m.
// The arguments get mapped to JavaScript values according to the ValueOf function.
export function (v: Value).call(m: string, args: [any]...) -> Value {
    let (arg_vals, arg_refs) = make_arg_slices(args.length())
    store_args(args, arg_vals, arg_refs)
    let (res, ok) = value_call(v.ref, m, arg_refs)
    runtime::keep_alive(v)
    runtime::keep_alive(arg_vals)
    if not ok {
        {
            let v_type = v.type()
            if not v_type.is_object() {
                panic(&ValueError { method: "Value.Call", type: v_type })
            }
        }
        {
            let prop_type = v.get(m).type()
            if prop_type != TYPE_FUNCTION {
                panic("syscall/js: Value.Call: property " + m + " is not a function, got " + prop_type.string())
            }
        }
        panic(ErrorValue { value: make_value(res) })
    }
    return make_value(res)
}

//go:linkname value_call syscall/js.valueCall
// value_call does a JavaScript call to the method name m of ref v with the given arguments.
// Using go:noescape is safe because no references are maintained to the
// Go string m after the syscall returns. Additionally, the args slice
// is only used temporarily to collect the JavaScript objects for
// the JavaScript method invocation.
//go:wasmimport gojs syscall/js.valueCall
//go:nosplit
//go:noescape
extern function value_call(v: Ref, m: string, args: [Ref]) -> (Ref, boolean)

// Value.invoke does a JavaScript call of the value v with the given arguments.
// It panics if v is not a JavaScript function.
// The arguments get mapped to JavaScript values according to the ValueOf function.
export function (v: Value).invoke(args: [any]...) -> Value {
    let (arg_vals, arg_refs) = make_arg_slices(args.length())
    store_args(args, arg_vals, arg_refs)
    let (res, ok) = value_invoke(v.ref, arg_refs)
    runtime::keep_alive(v)
    runtime::keep_alive(arg_vals)
    if not ok {
        {
            let v_type = v.type()
            if v_type != TYPE_FUNCTION {
                panic(&ValueError { method: "Value.Invoke", type: v_type })
            }
        }
        panic(ErrorValue { value: make_value(res) })
    }
    return make_value(res)
}

//go:linkname value_invoke syscall/js.valueInvoke
// value_invoke does a JavaScript call to value v with the given arguments.
// Using go:noescape is safe because the args slice is only used temporarily
// to collect the JavaScript objects for the JavaScript method
// invocation.
//go:wasmimport gojs syscall/js.valueInvoke
//go:noescape
extern function value_invoke(v: Ref, args: [Ref]) -> (Ref, boolean)

// Value.new uses JavaScript's "new" operator with value v as constructor and the given arguments.
// It panics if v is not a JavaScript function.
// The arguments get mapped to JavaScript values according to the ValueOf function.
export function (v: Value).new(args: [any]...) -> Value {
    let (arg_vals, arg_refs) = make_arg_slices(args.length())
    store_args(args, arg_vals, arg_refs)
    let (res, ok) = value_new(v.ref, arg_refs)
    runtime::keep_alive(v)
    runtime::keep_alive(arg_vals)
    if not ok {
        {
            let v_type = v.type()
            if v_type != TYPE_FUNCTION {
                panic(&ValueError { method: "Value.New", type: v_type })
            }
        }
        panic(ErrorValue { value: make_value(res) })
    }
    return make_value(res)
}

//go:linkname value_new syscall/js.valueNew
// value_new uses JavaScript's "new" operator with value v as a constructor and the given arguments.
// Using go:noescape is safe because the args slice is only used temporarily
// to collect the JavaScript objects for the constructor execution.
//go:wasmimport gojs syscall/js.valueNew
//go:noescape
extern function value_new(v: Ref, args: [Ref]) -> (Ref, boolean)

function (v: Value).is_number() -> boolean {
    return v.ref == value_zero.ref or v.ref == value_nan.ref or (v.ref != value_undefined.ref and (v.ref >> 32) & NAN_HEAD != NAN_HEAD)
}

function (mutable v: Value).float_inner(method: string) -> float {
    if not v.is_number() {
        panic(&ValueError { method: method, type: v.type() })
    }
    if v.ref == value_zero.ref {
        return 0
    }
    return *((&v.ref) as unsafe::Pointer as &float)
}

// Value.float returns the value v as a float64.
// It panics if v is not a JavaScript number.
export function (v: Value).float() -> float {
    return v.float_inner("Value.Float")
}

// Value.int returns the value v truncated to an int.
// It panics if v is not a JavaScript number.
export function (v: Value).int() -> integer {
    return v.float_inner("Value.Int") as integer
}

// Value.bool returns the value v as a bool.
// It panics if v is not a JavaScript boolean.
export function (v: Value).bool() -> boolean {
    when v.ref is {
        value_true.ref => {
            return true
        }
        value_false.ref => {
            return false
        }
        _ => {
            panic(&ValueError { method: "Value.Bool", type: v.type() })
        }
    }
}

// Value.truthy returns the JavaScript "truthiness" of the value v. In JavaScript,
// false, 0, "", null, undefined, and NaN are "falsy", and everything else is
// "truthy". See https://developer.mozilla.org/en-US/docs/Glossary/Truthy.
export function (v: Value).truthy() -> boolean {
    when v.type() is {
        TYPE_UNDEFINED | TYPE_NULL => {
            return false
        }
        TYPE_BOOLEAN => {
            return v.bool()
        }
        TYPE_NUMBER => {
            return v.ref != value_nan.ref and v.ref != value_zero.ref
        }
        TYPE_STRING => {
            return v.string() != ""
        }
        TYPE_SYMBOL | TYPE_FUNCTION | TYPE_OBJECT => {
            return true
        }
        _ => {
            panic("bad type")
        }
    }
}

// Value.string returns the value v as a string.
// String is a special case because of Go's String method convention. Unlike the other getters,
// it does not panic if v's Type is not TypeString. Instead, it returns a string of the form "<T>"
// or "<T: V>" where T is v's type and V is a string representation of v's value.
export function (v: Value).string() -> string {
    when v.type() is {
        TYPE_STRING => {
            return js_string(v)
        }
        TYPE_UNDEFINED => {
            return "<undefined>"
        }
        TYPE_NULL => {
            return "<null>"
        }
        TYPE_BOOLEAN => {
            return "<boolean: " + js_string(v) + ">"
        }
        TYPE_NUMBER => {
            return "<number: " + js_string(v) + ">"
        }
        TYPE_SYMBOL => {
            return "<symbol>"
        }
        TYPE_OBJECT => {
            return "<object>"
        }
        TYPE_FUNCTION => {
            return "<function>"
        }
        _ => {
            panic("bad type")
        }
    }
}

//go:linkname js_string syscall/js.jsString
function js_string(v: Value) -> string {
    let (str, length) = value_prepare_string(v.ref)
    runtime::keep_alive(v)
    let b = ([byte])::with_length(length)
    value_load_string(str, b)
    finalize_ref(str)
    return b as string
}

//go:linkname value_prepare_string syscall/js.valuePrepareString
//go:wasmimport gojs syscall/js.valuePrepareString
extern function value_prepare_string(v: Ref) -> (Ref, integer)

//go:linkname value_load_string syscall/js.valueLoadString
// value_load_string loads string data located at ref v into byte slice b.
// Using go:noescape is safe because the byte slice is only used as a destination
// for storing the string data and references to it are not maintained.
//go:wasmimport gojs syscall/js.valueLoadString
//go:noescape
extern function value_load_string(v: Ref, b: [byte])

// Value.instance_of reports whether v is an instance of type t according to JavaScript's instanceof operator.
export function (v: Value).instance_of(t: Value) -> boolean {
    let r = value_instance_of(v.ref, t.ref)
    runtime::keep_alive(v)
    runtime::keep_alive(t)
    return r
}

//go:linkname value_instance_of syscall/js.valueInstanceOf
//go:wasmimport gojs syscall/js.valueInstanceOf
extern function value_instance_of(v: Ref, t: Ref) -> boolean

// A ValueError occurs when a Value method is invoked on
// a Value that does not support it. Such cases are documented
// in the description of each method.
export struct ValueError {
    export method: string,
    export type: Type,
}

export function (e: &ValueError).error() -> string {
    return "syscall/js: call of " + e.method + " on " + e.type.string()
}

//go:linkname copy_bytes_to_go syscall/js.CopyBytesToGo
// copy_bytes_to_go copies bytes from src to dst.
// It panics if src is not a Uint8Array or Uint8ClampedArray.
// It returns the number of bytes copied, which will be the minimum of the lengths of src and dst.
export function copy_bytes_to_go(dst: [byte], src: Value) -> integer {
    let (n, ok) = copy_bytes_to_go_inner(dst, src.ref)
    runtime::keep_alive(src)
    if not ok {
        panic("syscall/js: CopyBytesToGo: expected src to be a Uint8Array or Uint8ClampedArray")
    }
    return n
}

//go:linkname copy_bytes_to_go_inner syscall/js.copyBytesToGo
// copy_bytes_to_go_inner copies bytes from src to dst.
// Using go:noescape is safe because the dst byte slice is only used as a dst
// copy buffer and no references to it are maintained.
//go:wasmimport gojs syscall/js.copyBytesToGo
//go:noescape
extern function copy_bytes_to_go_inner(dst: [byte], src: Ref) -> (integer, boolean)

//go:linkname copy_bytes_to_js syscall/js.CopyBytesToJS
// copy_bytes_to_js copies bytes from src to dst.
// It panics if dst is not a Uint8Array or Uint8ClampedArray.
// It returns the number of bytes copied, which will be the minimum of the lengths of src and dst.
export function copy_bytes_to_js(dst: Value, src: [byte]) -> integer {
    let (n, ok) = copy_bytes_to_js_inner(dst.ref, src)
    runtime::keep_alive(dst)
    if not ok {
        panic("syscall/js: CopyBytesToJS: expected dst to be a Uint8Array or Uint8ClampedArray")
    }
    return n
}

//go:linkname copy_bytes_to_js_inner syscall/js.copyBytesToJS
// copy_bytes_to_js_inner copies bytes from src to dst.
// Using go:noescape is safe because the src byte slice is only used as a src
// copy buffer and no references to it are maintained.
//go:wasmimport gojs syscall/js.copyBytesToJS
//go:noescape
extern function copy_bytes_to_js_inner(dst: Ref, src: [byte]) -> (integer, boolean)
