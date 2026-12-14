// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm
// To run these tests:
//
// - Install Node
// - Add /path/to/go/lib/wasm to your $PATH (so that "go test" can find
//   "go_js_wasm_exec").
// - GOOS=js GOARCH=wasm go test
//
// See -exec in "go help test", and "go help run" for details.

// Translated from go1.27.5 src/syscall/js/js_test.go
module js_test

import fmt
import math
import runtime
import syscall.js
import testing
import unsafe as _

let dummys = js::global().call("eval", "({\n\tsomeBool: true,\n\tsomeString: \"abc\\u1234\",\n\tsomeInt: 42,\n\tsomeFloat: 42.123,\n\tsomeArray: [41, 42, 43],\n\tsomeDate: new Date(),\n\tadd: function(a, b) {\n\t\treturn a + b;\n\t},\n\tzero: 0,\n\tstringZero: \"0\",\n\tNaN: NaN,\n\temptyObj: {},\n\temptyArray: [],\n\tInfinity: Infinity,\n\tNegInfinity: -Infinity,\n\tobjNumber0: new Number(0),\n\tobjBooleanFalse: new Boolean(false),\n})")

//go:linkname test_add syscall/js.testAdd
//go:wasmimport _gotest add
extern function test_add(_: uint32, _: uint32) -> uint32

//go:linkname test_wasm_import syscall/js.TestWasmImport
export function test_wasm_import(mutable t: &testing::T) {
    let a = 3 as uint32
    let b = 5 as uint32
    let want = a + b
    {
        let got = test_add(a, b)
        if got != want {
            t.errorf("got %v, want %v", got, want)
        }
    }
}

//go:linkname test_call_export syscall/js.testCallExport
// test_call_export is imported from host (wasm_exec.js), which calls testExport.
//go:wasmimport _gotest callExport
extern function test_call_export(a: int32, b: int64) -> int64

//go:linkname test_export syscall/js.testExport
//go:wasmexport testExport
function test_export(a: int32, b: int64) -> int64 {
    test_export_called = true
    grow_stack(1000)
    let ch = Channel<int64>::new()
    concurrently { function() {
        ch.send(a as int64)
        ch.send(b)
    }() }
    return ch.receive() + ch.receive()
}

//go:linkname test_export0 syscall/js.testExport0
//go:wasmexport testExport0
function test_export0() {
    runtime::gc()
}

//go:linkname test_export_called syscall/js.testExportCalled
let mutable test_export_called: boolean

//go:linkname grow_stack syscall/js.growStack
function grow_stack(n: int64) {
    if n > 0 {
        grow_stack(n - 1)
    }
}

//go:linkname test_wasm_export syscall/js.TestWasmExport
export function test_wasm_export(mutable t: &testing::T) {
    test_export_called = false
    let a = 123 as int32
    let b = 456 as int64
    let want = (a as int64) + b
    {
        let got = test_call_export(a, b)
        if got != want {
            t.errorf("got %v, want %v", got, want)
        }
    }
    if not test_export_called {
        t.error("testExport not called")
    }
}

//go:linkname test_bool syscall/js.TestBool
export function test_bool(mutable t: &testing::T) {
    let want = true
    let o = dummys.get("someBool")
    {
        let got = o.bool()
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
    dummys.set("otherBool", want)
    {
        let got = dummys.get("otherBool").bool()
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
    if not dummys.get("someBool").equal(dummys.get("someBool")) {
        t.errorf("same value not equal")
    }
}

//go:linkname test_string syscall/js.TestString
export function test_string(mutable t: &testing::T) {
    let want = "abc\u1234"
    let o = dummys.get("someString")
    {
        let got = o.string()
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
    dummys.set("otherString", want)
    {
        let got = dummys.get("otherString").string()
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
    if not dummys.get("someString").equal(dummys.get("someString")) {
        t.errorf("same value not equal")
    }
    {
        let got = js::undefined().string()
        let want = "<undefined>"
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
    {
        let got = js::null().string()
        let want = "<null>"
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
    {
        let got = js::value_of(true).string()
        let want = "<boolean: true>"
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
    {
        let got = js::value_of(42.5).string()
        let want = "<number: 42.5>"
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
    {
        let got = js::global().call("Symbol").string()
        let want = "<symbol>"
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
    {
        let got = js::global().string()
        let want = "<object>"
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
    {
        let got = js::global().get("setTimeout").string()
        let want = "<function>"
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
}

//go:linkname test_int syscall/js.TestInt
export function test_int(mutable t: &testing::T) {
    let want = 42
    let o = dummys.get("someInt")
    {
        let got = o.int()
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
    dummys.set("otherInt", want)
    {
        let got = dummys.get("otherInt").int()
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
    if not dummys.get("someInt").equal(dummys.get("someInt")) {
        t.errorf("same value not equal")
    }
    {
        let got = dummys.get("zero").int()
        if got != 0 {
            t.errorf("got %#v, want %#v", got, 0)
        }
    }
}

//go:linkname test_int_conversion syscall/js.TestIntConversion
export function test_int_conversion(t: &testing::T) {
    test_int_conversion_inner(t, 0)
    test_int_conversion_inner(t, 1)
    test_int_conversion_inner(t, -1)
    test_int_conversion_inner(t, 1 << 20)
    test_int_conversion_inner(t, -1 << 20)
    test_int_conversion_inner(t, 1 << 40)
    test_int_conversion_inner(t, -1 << 40)
    test_int_conversion_inner(t, 1 << 60)
    test_int_conversion_inner(t, -1 << 60)
}

//go:linkname test_int_conversion_inner syscall/js.testIntConversion
function test_int_conversion_inner(mutable t: &testing::T, want: integer) {
    {
        let got = js::value_of(want).int()
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
}

//go:linkname test_float syscall/js.TestFloat
export function test_float(mutable t: &testing::T) {
    let want = 42.123
    let o = dummys.get("someFloat")
    {
        let got = o.float()
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
    dummys.set("otherFloat", want)
    {
        let got = dummys.get("otherFloat").float()
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
    if not dummys.get("someFloat").equal(dummys.get("someFloat")) {
        t.errorf("same value not equal")
    }
}

//go:linkname test_object syscall/js.TestObject
export function test_object(mutable t: &testing::T) {
    if not dummys.get("someArray").equal(dummys.get("someArray")) {
        t.errorf("same value not equal")
    }
    let proto = js::global().get("Object").get("prototype")
    let o = js::global().call("eval", "new Object()")
    if proto.equal(o) {
        t.errorf("object equals to its prototype")
    }
}

//go:linkname test_frozen_object syscall/js.TestFrozenObject
export function test_frozen_object(mutable t: &testing::T) {
    let o = js::global().call("eval", "(function () { let o = new Object(); o.field = 5; Object.freeze(o); return o; })()")
    let want = 5
    {
        let got = o.get("field").int()
        if want != got {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
}

//go:linkname test_equal syscall/js.TestEqual
export function test_equal(mutable t: &testing::T) {
    if not dummys.get("someFloat").equal(dummys.get("someFloat")) {
        t.errorf("same float is not equal")
    }
    if not dummys.get("emptyObj").equal(dummys.get("emptyObj")) {
        t.errorf("same object is not equal")
    }
    if dummys.get("someFloat").equal(dummys.get("someInt")) {
        t.errorf("different values are not unequal")
    }
}

//go:linkname test_nan syscall/js.TestNaN
export function test_nan(mutable t: &testing::T) {
    if not dummys.get("NaN").is_nan() {
        t.errorf("JS NaN is not NaN")
    }
    if not js::value_of(math::nan()).is_nan() {
        t.errorf("Go NaN is not NaN")
    }
    if dummys.get("NaN").equal(dummys.get("NaN")) {
        t.errorf("NaN is equal to NaN")
    }
}

//go:linkname test_undefined syscall/js.TestUndefined
export function test_undefined(mutable t: &testing::T) {
    if not js::undefined().is_undefined() {
        t.errorf("undefined is not undefined")
    }
    if not js::undefined().equal(js::undefined()) {
        t.errorf("undefined is not equal to undefined")
    }
    if dummys.is_undefined() {
        t.errorf("object is undefined")
    }
    if js::undefined().is_null() {
        t.errorf("undefined is null")
    }
    {
        dummys.set("test", js::undefined())
        if not dummys.get("test").is_undefined() {
            t.errorf("could not set undefined")
        }
    }
}

//go:linkname test_null syscall/js.TestNull
export function test_null(mutable t: &testing::T) {
    if not js::null().is_null() {
        t.errorf("null is not null")
    }
    if not js::null().equal(js::null()) {
        t.errorf("null is not equal to null")
    }
    if dummys.is_null() {
        t.errorf("object is null")
    }
    if js::null().is_undefined() {
        t.errorf("null is undefined")
    }
    {
        dummys.set("test", js::null())
        if not dummys.get("test").is_null() {
            t.errorf("could not set null")
        }
    }
    {
        dummys.set("test", nil)
        if not dummys.get("test").is_null() {
            t.errorf("could not set nil")
        }
    }
}

//go:linkname test_length syscall/js.TestLength
export function test_length(mutable t: &testing::T) {
    {
        let got = dummys.get("someArray").length()
        if got != 3 {
            t.errorf("got %#v, want %#v", got, 3)
        }
    }
}

//go:linkname test_get syscall/js.TestGet
export function test_get(t: &testing::T) {
    expect_value_error(t, function() {
        dummys.get("zero").get("badField")
    })
}

//go:linkname test_set syscall/js.TestSet
export function test_set(t: &testing::T) {
    expect_value_error(t, function() {
        dummys.get("zero").set("badField", 42)
    })
}

//go:linkname test_delete syscall/js.TestDelete
export function test_delete(mutable t: &testing::T) {
    dummys.set("test", 42)
    dummys.delete("test")
    if dummys.call("hasOwnProperty", "test").bool() {
        t.errorf("property still exists")
    }
    expect_value_error(t, function() {
        dummys.get("zero").delete("badField")
    })
}

//go:linkname test_index syscall/js.TestIndex
export function test_index(mutable t: &testing::T) {
    {
        let got = dummys.get("someArray").index(1).int()
        if got != 42 {
            t.errorf("got %#v, want %#v", got, 42)
        }
    }
    expect_value_error(t, function() {
        dummys.get("zero").index(1)
    })
}

//go:linkname test_set_index syscall/js.TestSetIndex
export function test_set_index(mutable t: &testing::T) {
    dummys.get("someArray").set_index(2, 99)
    {
        let got = dummys.get("someArray").index(2).int()
        if got != 99 {
            t.errorf("got %#v, want %#v", got, 99)
        }
    }
    expect_value_error(t, function() {
        dummys.get("zero").set_index(2, 99)
    })
}

//go:linkname test_call syscall/js.TestCall
export function test_call(mutable t: &testing::T) {
    let i: int64 = 40
    {
        let got = dummys.call("add", i, 2).int()
        if got != 42 {
            t.errorf("got %#v, want %#v", got, 42)
        }
    }
    {
        let got = dummys.call("add", js::global().call("eval", "40"), 2).int()
        if got != 42 {
            t.errorf("got %#v, want %#v", got, 42)
        }
    }
    expect_panic(t, function() {
        dummys.call("zero")
    })
    expect_value_error(t, function() {
        dummys.get("zero").call("badMethod")
    })
}

//go:linkname test_invoke syscall/js.TestInvoke
export function test_invoke(mutable t: &testing::T) {
    let i: int64 = 40
    {
        let got = dummys.get("add").invoke(i, 2).int()
        if got != 42 {
            t.errorf("got %#v, want %#v", got, 42)
        }
    }
    expect_value_error(t, function() {
        dummys.get("zero").invoke()
    })
}

//go:linkname test_new syscall/js.TestNew
export function test_new(mutable t: &testing::T) {
    {
        let got = js::global().get("Array").new(42).length()
        if got != 42 {
            t.errorf("got %#v, want %#v", got, 42)
        }
    }
    expect_value_error(t, function() {
        dummys.get("zero").new()
    })
}

//go:linkname test_instance_of syscall/js.TestInstanceOf
export function test_instance_of(mutable t: &testing::T) {
    let some_array = js::global().get("Array").new()
    {
        let got = some_array.instance_of(js::global().get("Array"))
        let want = true
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
    {
        let got = some_array.instance_of(js::global().get("Function"))
        let want = false
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
}

//go:linkname test_type syscall/js.TestType
export function test_type(mutable t: &testing::T) {
    {
        let got = js::undefined().type()
        let want = js::TYPE_UNDEFINED
        if got != want {
            t.errorf("got %s, want %s", got, want)
        }
    }
    {
        let got = js::null().type()
        let want = js::TYPE_NULL
        if got != want {
            t.errorf("got %s, want %s", got, want)
        }
    }
    {
        let got = js::value_of(true).type()
        let want = js::TYPE_BOOLEAN
        if got != want {
            t.errorf("got %s, want %s", got, want)
        }
    }
    {
        let got = js::value_of(0).type()
        let want = js::TYPE_NUMBER
        if got != want {
            t.errorf("got %s, want %s", got, want)
        }
    }
    {
        let got = js::value_of(42).type()
        let want = js::TYPE_NUMBER
        if got != want {
            t.errorf("got %s, want %s", got, want)
        }
    }
    {
        let got = js::value_of("test").type()
        let want = js::TYPE_STRING
        if got != want {
            t.errorf("got %s, want %s", got, want)
        }
    }
    {
        let got = js::global().get("Symbol").invoke("test").type()
        let want = js::TYPE_SYMBOL
        if got != want {
            t.errorf("got %s, want %s", got, want)
        }
    }
    {
        let got = js::global().get("Array").new().type()
        let want = js::TYPE_OBJECT
        if got != want {
            t.errorf("got %s, want %s", got, want)
        }
    }
    {
        let got = js::global().get("Array").type()
        let want = js::TYPE_FUNCTION
        if got != want {
            t.errorf("got %s, want %s", got, want)
        }
    }
}

alias Object = {string: any}

alias Array = [any]

//go:linkname test_value_of syscall/js.TestValueOf
export function test_value_of(mutable t: &testing::T) {
    let a = js::value_of(Array { 0, Array { 0, 42, 0 }, 0 })
    {
        let got = a.index(1).index(1).int()
        if got != 42 {
            t.errorf("got %v, want %v", got, 42)
        }
    }
    let o = js::value_of({ "x": { "y": 42 } })
    {
        let got = o.get("x").get("y").int()
        if got != 42 {
            t.errorf("got %v, want %v", got, 42)
        }
    }
}

//go:linkname test_zero_value syscall/js.TestZeroValue
export function test_zero_value(mutable t: &testing::T) {
    let v = js::Value {}
    if not v.is_undefined() {
        t.error("zero js.Value is not js.Undefined()")
    }
}

//go:linkname test_func_of syscall/js.TestFuncOf
export function test_func_of(mutable t: &testing::T) {
    let c = Channel<struct {}>::new()
    let cb = js::func_of(function(this: js::Value, args: [js::Value]) -> any {
        {
            let got = args[0].int()
            if got != 42 {
                t.errorf("got %#v, want %#v", got, 42)
            }
        }
        c.send(struct {})
        return nil
    })
    defer cb.release()
    js::global().call("setTimeout", cb, 0, 42)
    c.receive()
}

//go:linkname test_invoke_function syscall/js.TestInvokeFunction
export function test_invoke_function(mutable t: &testing::T) {
    let mutable called = false
    let cb = js::func_of(function(this: js::Value, args: [js::Value]) -> any {
        let cb2 = js::func_of(function(this: js::Value, args: [js::Value]) -> any {
            called = true
            return 42
        })
        defer cb2.release()
        return cb2.value.invoke()
    })
    defer cb.release()
    {
        let got = cb.value.invoke().int()
        if got != 42 {
            t.errorf("got %#v, want %#v", got, 42)
        }
    }
    if not called {
        t.error("function not called")
    }
}

//go:linkname test_interleaved_functions syscall/js.TestInterleavedFunctions
export function test_interleaved_functions(t: &testing::T) {
    let c1 = Channel<struct {}>::new()
    let c2 = Channel<struct {}>::new()
    js::global().get("setTimeout").invoke(js::func_of(function(this: js::Value, args: [js::Value]) -> any {
        c1.send(struct {})
        c2.receive()
        return nil
    }), 0)
    c1.receive()
    c2.send(struct {})
    let f = js::func_of(function(this: js::Value, args: [js::Value]) -> any {
        return nil
    })
    f.value.invoke()
}

//go:linkname example_func_of syscall/js.ExampleFuncOf
export function example_func_of() {
    let mutable cb = js::Func {}
    cb = js::func_of(function(this: js::Value, args: [js::Value]) -> any {
        fmt::println("button clicked")
        cb.release()
        return nil
    })
    js::global().get("document").call("getElementById", "myButton").call("addEventListener", "click", cb)
}

//go:linkname test_truthy syscall/js.TestTruthy
// See
// - https://developer.mozilla.org/en-US/docs/Glossary/Truthy
// - https://stackoverflow.com/questions/19839952/all-falsey-values-in-javascript/19839953#19839953
// - http://www.ecma-international.org/ecma-262/5.1/#sec-9.2
export function test_truthy(mutable t: &testing::T) {
    let mutable want = true
    for key in [
        "someBool", "someString", "someInt", "someFloat", "someArray", "someDate", "stringZero",
        "add", "emptyObj", "emptyArray", "Infinity", "NegInfinity", "objNumber0", "objBooleanFalse"
    ] {
        {
            let got = dummys.get(key).truthy()
            if got != want {
                t.errorf("%s: got %#v, want %#v", key, got, want)
            }
        }
    }
    want = false
    {
        let got = dummys.get("zero").truthy()
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
    {
        let got = dummys.get("NaN").truthy()
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
    {
        let got = js::value_of("").truthy()
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
    {
        let got = js::null().truthy()
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
    {
        let got = js::undefined().truthy()
        if got != want {
            t.errorf("got %#v, want %#v", got, want)
        }
    }
}

//go:linkname expect_value_error syscall/js.expectValueError
function expect_value_error(mutable t: &testing::T, fn: () -> unit) {
    defer function() {
        let err = recover()
        {
            let (_, ok) = try_as<&js::ValueError>(err)
            if not ok {
                t.errorf("expected *js.ValueError, got %T", err)
            }
        }
    }()
    fn()
}

//go:linkname expect_panic syscall/js.expectPanic
function expect_panic(mutable t: &testing::T, fn: () -> unit) {
    defer function() {
        let err = recover()
        if err == nil {
            t.errorf("expected panic")
        }
    }()
    fn()
}

//go:linkname copy_tests syscall/js.copyTests
let copy_tests: [struct { src_len: integer, dst_len: integer, copy_len: integer }] = [struct { src_len: integer, dst_len: integer, copy_len: integer } { src_len: 5, dst_len: 3, copy_len: 3 }, struct { src_len: integer, dst_len: integer, copy_len: integer } { src_len: 3, dst_len: 5, copy_len: 3 }, struct { src_len: integer, dst_len: integer, copy_len: integer } { src_len: 0, dst_len: 0, copy_len: 0 }]

//go:linkname test_copy_bytes_to_go syscall/js.TestCopyBytesToGo
export function test_copy_bytes_to_go(mutable t: &testing::T) {
    for tt in copy_tests {
        t.run(fmt::sprintf("%d-to-%d", tt.src_len, tt.dst_len), function(mutable t: &testing::T) {
            let src = js::global().get("Uint8Array").new(tt.src_len)
            if tt.src_len >= 2 {
                src.set_index(1, 42)
            }
            let dst = ([byte])::with_length(tt.dst_len)
            {
                let got = js::copy_bytes_to_go(dst, src)
                let want = tt.copy_len
                if got != want {
                    t.errorf("copied %d, want %d", got, want)
                }
            }
            if tt.dst_len >= 2 {
                {
                    let got = dst[1] as integer
                    let want = 42
                    if got != want {
                        t.errorf("got %d, want %d", got, want)
                    }
                }
            }
        })
    }
}

//go:linkname test_copy_bytes_to_js syscall/js.TestCopyBytesToJS
export function test_copy_bytes_to_js(mutable t: &testing::T) {
    for tt in copy_tests {
        t.run(fmt::sprintf("%d-to-%d", tt.src_len, tt.dst_len), function(mutable t: &testing::T) {
            let mutable src = ([byte])::with_length(tt.src_len)
            if tt.src_len >= 2 {
                src[1] = 42
            }
            let dst = js::global().get("Uint8Array").new(tt.dst_len)
            {
                let got = js::copy_bytes_to_js(dst, src)
                let want = tt.copy_len
                if got != want {
                    t.errorf("copied %d, want %d", got, want)
                }
            }
            if tt.dst_len >= 2 {
                {
                    let got = dst.index(1).int()
                    let want = 42
                    if got != want {
                        t.errorf("got %d, want %d", got, want)
                    }
                }
            }
        })
    }
}

//go:linkname test_garbage_collection syscall/js.TestGarbageCollection
export function test_garbage_collection(mutable t: &testing::T) {
    let before = js::js_go.get("_values").length()
    {
        let mutable i = 0
        while i < 1000 {
            _ = js::global().get("Object").new().call("toString").string()
            runtime::gc()
            i += 1
        }
    }
    let after = js::js_go.get("_values").length()
    if after - before > 500 {
        t.errorf("garbage collection ineffective")
    }
}

//go:linkname alloc_tests syscall/js.allocTests
// This table is used for allocation tests. We expect a specific allocation
// behavior to be seen, depending on the number of arguments applied to various
// JavaScript functions.
// Note: All JavaScript functions return a JavaScript array, which will cause
// one allocation to be created to track the Value.gcPtr for the Value finalizer.
let alloc_tests: [struct { arg_len: integer, expected: integer }] = [
    struct { arg_len: integer, expected: integer } { arg_len: 0, expected: 1 },
    struct { arg_len: integer, expected: integer } { arg_len: 2, expected: 1 },
    struct { arg_len: integer, expected: integer } { arg_len: 15, expected: 1 },
    struct { arg_len: integer, expected: integer } { arg_len: 16, expected: 1 },
    struct { arg_len: integer, expected: integer } { arg_len: 17, expected: 3 },
    struct { arg_len: integer, expected: integer } { arg_len: 32, expected: 3 },
    struct { arg_len: integer, expected: integer } { arg_len: 42, expected: 3 }
]

//go:linkname test_call_allocations syscall/js.TestCallAllocations
// test_call_allocations ensures the correct allocation profile for Value.Call
export function test_call_allocations(mutable t: &testing::T) {
    for test in alloc_tests {
        let args = ([any])::with_length(test.arg_len)
        let tmp_array = js::global().get("Array").new(0)
        let num_allocs = testing::allocs_per_run(100, function() {
            tmp_array.call("concat", args...)
        })
        if num_allocs != test.expected as float {
            t.errorf("got numAllocs %#v, want %#v", num_allocs, test.expected)
        }
    }
}

//go:linkname test_invoke_allocations syscall/js.TestInvokeAllocations
// test_invoke_allocations ensures the correct allocation profile for Value.Invoke
export function test_invoke_allocations(mutable t: &testing::T) {
    for test in alloc_tests {
        let args = ([any])::with_length(test.arg_len)
        let tmp_array = js::global().get("Array").new(0)
        let concat_func = tmp_array.get("concat").call("bind", tmp_array)
        let num_allocs = testing::allocs_per_run(100, function() {
            concat_func.invoke(args...)
        })
        if num_allocs != test.expected as float {
            t.errorf("got numAllocs %#v, want %#v", num_allocs, test.expected)
        }
    }
}

//go:linkname test_new_allocations syscall/js.TestNewAllocations
// test_new_allocations ensures the correct allocation profile for Value.New
export function test_new_allocations(mutable t: &testing::T) {
    let array_constructor = js::global().get("Array")
    for test in alloc_tests {
        let args = ([any])::with_length(test.arg_len)
        let num_allocs = testing::allocs_per_run(100, function() {
            array_constructor.new(args...)
        })
        if num_allocs != test.expected as float {
            t.errorf("got numAllocs %#v, want %#v", num_allocs, test.expected)
        }
    }
}

//go:linkname benchmark_dom syscall/js.BenchmarkDOM
// benchmark_dom is a simple benchmark which emulates a webapp making DOM operations.
// It creates a div, and sets its id. Then searches by that id and sets some data.
// Finally it removes that div.
export function benchmark_dom(mutable b: &testing::B) {
    let document = js::global().get("document")
    if document.is_undefined() {
        b.skip("Not a browser environment. Skipping.")
    }
    const DATA = "someString"
    {
        let mutable i = 0
        while i < b.n {
            let div = document.call("createElement", "div")
            div.call("setAttribute", "id", "myDiv")
            document.get("body").call("appendChild", div)
            let my_div = document.call("getElementById", "myDiv")
            my_div.set("innerHTML", DATA)
            {
                let got = my_div.get("innerHTML").string()
                let want = DATA
                if got != want {
                    b.errorf("got %s, want %s", got, want)
                }
            }
            document.get("body").call("removeChild", div)
            i += 1
        }
    }
}

//go:linkname test_global syscall/js.TestGlobal
export function test_global(mutable t: &testing::T) {
    let ident = js::func_of(function(this: js::Value, args: [js::Value]) -> any {
        return args[0]
    })
    defer ident.release()
    {
        let got = ident.value.invoke(js::global())
        if not got.equal(js::global()) {
            t.errorf("got %#v, want %#v", got, js::global())
        }
    }
}
