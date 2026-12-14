// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that basic operations on named types are valid
// and preserve the type.

// X 0.0.1 — test/named.x
module main

export type Array = [byte; 10]

export type Bool = boolean

export type Chan = Channel<integer>

export type FloatValue = float32

export type Int = integer

export type Map = {integer: byte}

export type Slice = [byte]

export type StringValue = string

// Calling these functions checks at compile time that the argument
// can be converted implicitly to (used as) the given type.
function as_array(_: Array) {
}

function as_bool(_: Bool) {
}

function as_chan(_: Chan) {
}

function as_float(_: FloatValue) {
}

function as_int(_: Int) {
}

function as_map(_: Map) {
}

function as_slice(_: Slice) {
}

function as_string(_: StringValue) {
}

export function (Map).m() {
}

// These functions check at run time that the default type
// (in the absence of any implicit conversion hints)
// is the given type.
function is_array(x: any) {
    _ = assert_as<Array>(x)
}

function is_bool(x: any) {
    _ = assert_as<Bool>(x)
}

function is_chan(x: any) {
    _ = assert_as<Chan>(x)
}

function is_float(x: any) {
    _ = assert_as<FloatValue>(x)
}

function is_int(x: any) {
    _ = assert_as<Int>(x)
}

function is_map(x: any) {
    _ = assert_as<Map>(x)
}

function is_slice(x: any) {
    _ = assert_as<Slice>(x)
}

function is_string(x: any) {
    _ = assert_as<StringValue>(x)
}

function main() {
    let mutable a: Array = Array::zero()
    let mutable b: Bool = true
    let mutable c: Chan = Chan::new()
    let mutable f: FloatValue = 1
    let mutable i: Int = 1
    let mutable m: Map = Map::new()
    let mutable slice: Slice = Slice::with_length(10)
    let mutable str: StringValue = "hello"
    as_array(a)
    is_array(a)
    as_array(*(&a))
    is_array(*(&a))
    as_array(Array::zero())
    is_array(Array::zero())
    as_bool(b)
    is_bool(b)
    as_bool(not b)
    is_bool(not b)
    as_bool(true)
    as_bool(*(&b))
    is_bool(*(&b))
    as_bool(true as Bool)
    is_bool(true as Bool)
    as_chan(c)
    is_chan(c)
    as_chan(Chan::new())
    is_chan(Chan::new())
    as_chan(*(&c))
    is_chan(*(&c))
    as_chan(nil as Chan)
    is_chan(nil as Chan)
    as_float(f)
    is_float(f)
    as_float(-f)
    is_float(-f)
    as_float(+f)
    is_float(+f)
    as_float(f + 1)
    is_float(f + 1)
    as_float(1 + f)
    is_float(1 + f)
    as_float(f + f)
    is_float(f + f)
    f += 1
    f += 2
    as_float(f - 1)
    is_float(f - 1)
    as_float(1 - f)
    is_float(1 - f)
    as_float(f - f)
    is_float(f - f)
    f -= 1
    f -= 2
    as_float(f * 2.5)
    is_float(f * 2.5)
    as_float(2.5 * f)
    is_float(2.5 * f)
    as_float(f * f)
    is_float(f * f)
    f *= 4
    as_float(f / 2.5)
    is_float(f / 2.5)
    as_float(2.5 / f)
    is_float(2.5 / f)
    as_float(f / f)
    is_float(f / f)
    f /= 4
    as_float(f)
    is_float(f)
    f = 5
    as_float(*(&f))
    is_float(*(&f))
    as_float(234)
    as_float(234 as FloatValue)
    is_float(234 as FloatValue)
    as_float(1.2)
    as_float(i as FloatValue)
    is_float(i as FloatValue)
    as_int(i)
    is_int(i)
    as_int(-i)
    is_int(-i)
    as_int(~i)
    is_int(~i)
    as_int(+i)
    is_int(+i)
    as_int(i + 1)
    is_int(i + 1)
    as_int(1 + i)
    is_int(1 + i)
    as_int(i + i)
    is_int(i + i)
    i += 1
    i += 1
    as_int(i - 1)
    is_int(i - 1)
    as_int(1 - i)
    is_int(1 - i)
    as_int(i - i)
    is_int(i - i)
    i -= 1
    i -= 1
    as_int(i * 2)
    is_int(i * 2)
    as_int(2 * i)
    is_int(2 * i)
    as_int(i * i)
    is_int(i * i)
    i *= 2
    as_int(i / 5)
    is_int(i / 5)
    as_int(5 / i)
    is_int(5 / i)
    as_int(i / i)
    is_int(i / i)
    i /= 2
    as_int(i % 5)
    is_int(i % 5)
    as_int(5 % i)
    is_int(5 % i)
    as_int(i % i)
    is_int(i % i)
    i %= 2
    as_int(i & 5)
    is_int(i & 5)
    as_int(5 & i)
    is_int(5 & i)
    as_int(i & i)
    is_int(i & i)
    i &= 2
    as_int(i & ~5)
    is_int(i & ~5)
    as_int(5 & ~i)
    is_int(5 & ~i)
    as_int(i & ~i)
    is_int(i & ~i)
    i &= ~2
    as_int(i | 5)
    is_int(i | 5)
    as_int(5 | i)
    is_int(5 | i)
    as_int(i | i)
    is_int(i | i)
    i |= 2
    as_int(i ^ 5)
    is_int(i ^ 5)
    as_int(5 ^ i)
    is_int(5 ^ i)
    as_int(i ^ i)
    is_int(i ^ i)
    i ^= 2
    as_int(i << 4)
    is_int(i << 4)
    i <<= 2
    as_int(i >> 4)
    is_int(i >> 4)
    i >>= 2
    as_int(i)
    is_int(i)
    as_int(0)
    as_int(0 as Int)
    is_int(0 as Int)
    i = 10
    as_int(*(&i))
    is_int(*(&i))
    as_int(23)
    as_int(f as Int)
    is_int(f as Int)
    as_map(m)
    is_map(m)
    as_map(nil)
    m = nil
    as_map(Map::new())
    is_map(Map::new())
    as_map(*(&m))
    is_map(*(&m))
    as_map(nil as Map)
    is_map(nil as Map)
    as_map(Map::new())
    is_map(Map::new())
    as_slice(slice)
    is_slice(slice)
    as_slice(Slice::with_length(5))
    is_slice(Slice::with_length(5))
    as_slice([1, 2, 3])
    as_slice([1, 2, 3][0..<2])
    as_slice(slice[0..<4])
    is_slice(slice[0..<4])
    as_slice(slice[3..<8])
    is_slice(slice[3..<8])
    as_slice(nil)
    as_slice(nil as Slice)
    is_slice(nil as Slice)
    slice = nil
    as_slice([1, 2, 3])
    is_slice(Slice { 1, 2, 3 })
    as_slice([])
    is_slice(nil as Slice)
    as_slice(*(&slice))
    is_slice(*(&slice))
    as_string(str)
    is_string(str)
    as_string(str + "a")
    is_string(str + "a")
    as_string("a" + str)
    is_string("a" + str)
    as_string(str + str)
    is_string(str + str)
    str += "a"
    str += str
    as_string('a' as StringValue)
    is_string('a' as StringValue)
    as_string(slice as [byte] as StringValue)
    is_string(slice as [byte] as StringValue)
    as_string(nil as [byte] as StringValue)
    is_string(nil as [byte] as StringValue)
    as_string("hello")
    as_string("hello" as StringValue)
    is_string("hello" as StringValue)
    str = "hello"
    is_string(str)
    as_string(*(&str))
    is_string(*(&str))
}
