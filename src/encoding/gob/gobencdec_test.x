// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file contains tests of the GobEncoder/GobDecoder support.

// Translated from go1.27.5 src/encoding/gob/gobencdec_test.go
module gob

import bytes
import errors
import fmt
import io
import net
import reflect
import strings
import testing
import time

export struct ByteStruct {
    a: byte,
}

export struct StringStruct {
    s: string,
}

export struct ArrayStruct {
    a: [byte; 8192],
}

export type Gobber = integer

export type ValueGobber = string

export type BinaryGobber = integer

export type BinaryValueGobber = string

export type TextGobber = integer

export type TextValueGobber = string

export function (g: &ByteStruct).gob_encode() -> ([byte], Error) {
    let mutable b = ([byte])::with_length(3)
    b[0] = g.a
    b[1] = g.a + 1
    b[2] = g.a + 2
    return (b, nil)
}

export function (mutable g: &ByteStruct).gob_decode(data: [byte]) -> Error {
    if g == nil {
        return errors::new("NIL RECEIVER")
    }
    if data.length() == 0 {
        return io::eof
    }
    g.a = data[0]
    for (i, c) in data {
        if c != g.a + (i as byte) {
            return errors::new("invalid data sequence")
        }
    }
    return nil
}

export function (g: &StringStruct).gob_encode() -> ([byte], Error) {
    return (g.s as [byte], nil)
}

export function (mutable g: &StringStruct).gob_decode(data: [byte]) -> Error {
    if data.length() == 0 {
        return io::eof
    }
    let a = data[0]
    for (i, c) in data {
        if c != a + (i as byte) {
            return errors::new("invalid data sequence")
        }
    }
    g.s = data as string
    return nil
}

export function (a: &ArrayStruct).gob_encode() -> ([byte], Error) {
    return (a.a[..], nil)
}

export function (a: &ArrayStruct).gob_decode(data: [byte]) -> Error {
    if data.length() != a.a.length() {
        return errors::new("wrong length in array decode")
    }
    a.a[..].copy_from(data)
    return nil
}

export function (g: &Gobber).gob_encode() -> ([byte], Error) {
    return (fmt::sprintf("VALUE=%d", *g) as [byte], nil)
}

export function (g: &Gobber).gob_decode(data: [byte]) -> Error {
    let (_, err) = fmt::sscanf(data as string, "VALUE=%d", g as &integer)
    return err
}

export function (g: &BinaryGobber).marshal_binary() -> ([byte], Error) {
    return (fmt::sprintf("VALUE=%d", *g) as [byte], nil)
}

export function (g: &BinaryGobber).unmarshal_binary(data: [byte]) -> Error {
    let (_, err) = fmt::sscanf(data as string, "VALUE=%d", g as &integer)
    return err
}

export function (g: &TextGobber).marshal_text() -> ([byte], Error) {
    return (fmt::sprintf("VALUE=%d", *g) as [byte], nil)
}

export function (g: &TextGobber).unmarshal_text(data: [byte]) -> Error {
    let (_, err) = fmt::sscanf(data as string, "VALUE=%d", g as &integer)
    return err
}

export function (v: ValueGobber).gob_encode() -> ([byte], Error) {
    return (fmt::sprintf("VALUE=%s", v) as [byte], nil)
}

export function (v: &ValueGobber).gob_decode(data: [byte]) -> Error {
    let (_, err) = fmt::sscanf(data as string, "VALUE=%s", v as &string)
    return err
}

export function (v: BinaryValueGobber).marshal_binary() -> ([byte], Error) {
    return (fmt::sprintf("VALUE=%s", v) as [byte], nil)
}

export function (v: &BinaryValueGobber).unmarshal_binary(data: [byte]) -> Error {
    let (_, err) = fmt::sscanf(data as string, "VALUE=%s", v as &string)
    return err
}

export function (v: TextValueGobber).marshal_text() -> ([byte], Error) {
    return (fmt::sprintf("VALUE=%s", v) as [byte], nil)
}

export function (v: &TextValueGobber).unmarshal_text(data: [byte]) -> Error {
    let (_, err) = fmt::sscanf(data as string, "VALUE=%s", v as &string)
    return err
}

export struct GobTest0 {
    export x: integer,
    export g: &ByteStruct,
}

export struct GobTest1 {
    export x: integer,
    export g: &StringStruct,
}

export struct GobTest2 {
    export x: integer,
    export g: string,
}

export struct GobTest3 {
    export x: integer,
    export g: &Gobber,
    export b: &BinaryGobber,
    export t: &TextGobber,
}

export struct GobTest4 {
    export x: integer,
    export v: ValueGobber,
    export bv: BinaryValueGobber,
    export tv: TextValueGobber,
}

export struct GobTest5 {
    export x: integer,
    export v: &ValueGobber,
    export bv: &BinaryValueGobber,
    export tv: &TextValueGobber,
}

export struct GobTest6 {
    export x: integer,
    export v: ValueGobber,
    export w: &ValueGobber,
    export bv: BinaryValueGobber,
    export bw: &BinaryValueGobber,
    export tv: TextValueGobber,
    export tw: &TextValueGobber,
}

export struct GobTest7 {
    export x: integer,
    export v: &ValueGobber,
    export w: ValueGobber,
    export bv: &BinaryValueGobber,
    export bw: BinaryValueGobber,
    export tv: &TextValueGobber,
    export tw: TextValueGobber,
}

export struct GobTestIgnoreEncoder {
    export x: integer,
}

export struct GobTestValueEncDec {
    export x: integer,
    export g: StringStruct,
}

export struct GobTestIndirectEncDec {
    export x: integer,
    export g: &&&StringStruct,
}

export struct GobTestArrayEncDec {
    export x: integer,
    export a: ArrayStruct,
}

export struct GobTestIndirectArrayEncDec {
    export x: integer,
    export a: &&&ArrayStruct,
}

export function test_gob_encoder_field(mutable t: &testing::T) {
    let mutable b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable err = enc.encode(GobTest0 { x: 17, g: &ByteStruct { a: 'A' } })
    if err != nil {
        t.common.fatal("encode error:", err)
    }
    let mutable dec = new_decoder(b)
    let x = &GobTest0 {}
    err = dec.decode(x)
    if err != nil {
        t.common.fatal("decode error:", err)
    }
    if x.g.a != 'A' {
        t.common.errorf("expected 'A' got %c", x.g.a)
    }
    b.reset()
    let mutable gobber = 23 as Gobber
    let mutable bgobber = 24 as BinaryGobber
    let mutable tgobber = 25 as TextGobber
    err = enc.encode(GobTest3 { x: 17, g: &gobber, b: &bgobber, t: &tgobber })
    if err != nil {
        t.common.fatal("encode error:", err)
    }
    let y = &GobTest3 {}
    err = dec.decode(y)
    if err != nil {
        t.common.fatal("decode error:", err)
    }
    if *y.g != 23 or *y.b != 24 or *y.t != 25 {
        t.common.errorf("expected '23 got %d", *y.g)
    }
}

// Even though the field is a value, we can still take its address
// and should be able to call the methods.
export function test_gob_encoder_value_field(mutable t: &testing::T) {
    let b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable err = enc.encode(&GobTestValueEncDec { x: 17, g: StringStruct { s: "HIJKL" } })
    if err != nil {
        t.common.fatal("encode error:", err)
    }
    let mutable dec = new_decoder(b)
    let x = &GobTestValueEncDec {}
    err = dec.decode(x)
    if err != nil {
        t.common.fatal("decode error:", err)
    }
    if x.g.s != "HIJKL" {
        t.common.errorf("expected `HIJKL` got %s", x.g.s)
    }
}

// GobEncode/Decode should work even if the value is
// more indirect than the receiver.
export function test_gob_encoder_indirect_field(mutable t: &testing::T) {
    let b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable s = &StringStruct { s: "HIJKL" }
    let mutable sp = &s
    let mutable err = enc.encode(GobTestIndirectEncDec { x: 17, g: &sp })
    if err != nil {
        t.common.fatal("encode error:", err)
    }
    let mutable dec = new_decoder(b)
    let x = &GobTestIndirectEncDec {}
    err = dec.decode(x)
    if err != nil {
        t.common.fatal("decode error:", err)
    }
    if (***x.g).s != "HIJKL" {
        t.common.errorf("expected `HIJKL` got %s", (***x.g).s)
    }
}

// Test with a large field with methods.
export function test_gob_encoder_array_field(mutable t: &testing::T) {
    let b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable a = GobTestArrayEncDec {}
    a.x = 17
    for i in 0..<a.a.a.length() {
        a.a.a[i] = i as byte
    }
    let mutable err = enc.encode(&a)
    if err != nil {
        t.common.fatal("encode error:", err)
    }
    let mutable dec = new_decoder(b)
    let x = &GobTestArrayEncDec {}
    err = dec.decode(x)
    if err != nil {
        t.common.fatal("decode error:", err)
    }
    for (i, v) in x.a.a {
        if v != i as byte {
            t.common.errorf("expected %x got %x", i as byte, v)
            break
        }
    }
}

// Test an indirection to a large field with methods.
export function test_gob_encoder_indirect_array_field(mutable t: &testing::T) {
    let b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable a = GobTestIndirectArrayEncDec {}
    a.x = 17
    let mutable array = ArrayStruct {}
    let mutable ap = &array
    let mutable app = &ap
    a.a = &app
    for i in 0..<array.a.length() {
        array.a[i] = i as byte
    }
    let mutable err = enc.encode(a)
    if err != nil {
        t.common.fatal("encode error:", err)
    }
    let mutable dec = new_decoder(b)
    let x = &GobTestIndirectArrayEncDec {}
    err = dec.decode(x)
    if err != nil {
        t.common.fatal("decode error:", err)
    }
    for (i, v) in (***x.a).a {
        if v != i as byte {
            t.common.errorf("expected %x got %x", i as byte, v)
            break
        }
    }
}

// As long as the fields have the same name and implement the
// interface, we can cross-connect them. Not sure it's useful
// and may even be bad but it works and it's hard to prevent
// without exposing the contents of the object, which would
// defeat the purpose.
export function test_gob_encoder_fields_of_different_type(mutable t: &testing::T) {
    let mutable b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable err = enc.encode(GobTest1 { x: 17, g: &StringStruct { s: "ABC" } })
    if err != nil {
        t.common.fatal("encode error:", err)
    }
    let mutable dec = new_decoder(b)
    let x = &GobTest0 {}
    err = dec.decode(x)
    if err != nil {
        t.common.fatal("decode error:", err)
    }
    if x.g.a != 'A' {
        t.common.errorf("expected 'A' got %c", x.g.a)
    }
    b.reset()
    err = enc.encode(GobTest0 { x: 17, g: &ByteStruct { a: 'X' } })
    if err != nil {
        t.common.fatal("encode error:", err)
    }
    let y = &GobTest1 {}
    err = dec.decode(y)
    if err != nil {
        t.common.fatal("decode error:", err)
    }
    if y.g.s != "XYZ" {
        t.common.fatalf("expected `XYZ` got %q", y.g.s)
    }
}

// Test that we can encode a value and decode into a pointer.
export function test_gob_encoder_value_encoder(mutable t: &testing::T) {
    let b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable err = enc.encode(GobTest4 {
        x: 17,
        v: "hello" as ValueGobber,
        bv: "Καλημέρα" as BinaryValueGobber,
        tv: "こんにちは" as TextValueGobber,
    })
    if err != nil {
        t.common.fatal("encode error:", err)
    }
    let mutable dec = new_decoder(b)
    let x = &GobTest5 {}
    err = dec.decode(x)
    if err != nil {
        t.common.fatal("decode error:", err)
    }
    if *x.v != "hello" or *x.bv != "Καλημέρα" or *x.tv != "こんにちは" {
        t.common.errorf("expected `hello` got %s", *x.v)
    }
}

// Test that we can use a value then a pointer type of a GobEncoder
// in the same encoded value. Bug 4647.
export function test_gob_encoder_value_then_pointer(mutable t: &testing::T) {
    let v = "forty-two" as ValueGobber
    let mutable w = "six-by-nine" as ValueGobber
    let bv = "1nanocentury" as BinaryValueGobber
    let mutable bw = "πseconds" as BinaryValueGobber
    let tv = "gravitationalacceleration" as TextValueGobber
    let mutable tw = "π²ft/s²" as TextValueGobber
    let b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    {
        let err = enc.encode(GobTest6 { x: 42, v: v, w: &w, bv: bv, bw: &bw, tv: tv, tw: &tw })
        if err != nil {
            t.common.fatal("encode error:", err)
        }
    }
    let mutable dec = new_decoder(b)
    let x = &GobTest6 {}
    {
        let err = dec.decode(x)
        if err != nil {
            t.common.fatal("decode error:", err)
        }
    }
    {
        let got = x.v
        let want = v
        if got != want {
            t.common.errorf("v = %q, want %q", got, want)
        }
    }
    {
        let got = x.w
        let want = w
        if got == nil {
            t.common.errorf("w = nil, want %q", want)
        } else if *got != want {
            t.common.errorf("w = %q, want %q", *got, want)
        }
    }
    {
        let got = x.bv
        let want = bv
        if got != want {
            t.common.errorf("bv = %q, want %q", got, want)
        }
    }
    {
        let got = x.bw
        let want = bw
        if got == nil {
            t.common.errorf("bw = nil, want %q", want)
        } else if *got != want {
            t.common.errorf("bw = %q, want %q", *got, want)
        }
    }
    {
        let got = x.tv
        let want = tv
        if got != want {
            t.common.errorf("tv = %q, want %q", got, want)
        }
    }
    {
        let got = x.tw
        let want = tw
        if got == nil {
            t.common.errorf("tw = nil, want %q", want)
        } else if *got != want {
            t.common.errorf("tw = %q, want %q", *got, want)
        }
    }
}

// Test that we can use a pointer then a value type of a GobEncoder
// in the same encoded value.
export function test_gob_encoder_pointer_then_value(mutable t: &testing::T) {
    let mutable v = "forty-two" as ValueGobber
    let w = "six-by-nine" as ValueGobber
    let mutable bv = "1nanocentury" as BinaryValueGobber
    let bw = "πseconds" as BinaryValueGobber
    let mutable tv = "gravitationalacceleration" as TextValueGobber
    let tw = "π²ft/s²" as TextValueGobber
    let b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    {
        let err = enc.encode(GobTest7 { x: 42, v: &v, w: w, bv: &bv, bw: bw, tv: &tv, tw: tw })
        if err != nil {
            t.common.fatal("encode error:", err)
        }
    }
    let mutable dec = new_decoder(b)
    let x = &GobTest7 {}
    {
        let err = dec.decode(x)
        if err != nil {
            t.common.fatal("decode error:", err)
        }
    }
    {
        let got = x.v
        let want = v
        if got == nil {
            t.common.errorf("v = nil, want %q", want)
        } else if *got != want {
            t.common.errorf("v = %q, want %q", *got, want)
        }
    }
    {
        let got = x.w
        let want = w
        if got != want {
            t.common.errorf("w = %q, want %q", got, want)
        }
    }
    {
        let got = x.bv
        let want = bv
        if got == nil {
            t.common.errorf("bv = nil, want %q", want)
        } else if *got != want {
            t.common.errorf("bv = %q, want %q", *got, want)
        }
    }
    {
        let got = x.bw
        let want = bw
        if got != want {
            t.common.errorf("bw = %q, want %q", got, want)
        }
    }
    {
        let got = x.tv
        let want = tv
        if got == nil {
            t.common.errorf("tv = nil, want %q", want)
        } else if *got != want {
            t.common.errorf("tv = %q, want %q", *got, want)
        }
    }
    {
        let got = x.tw
        let want = tw
        if got != want {
            t.common.errorf("tw = %q, want %q", got, want)
        }
    }
}

export function test_gob_encoder_field_type_error(mutable t: &testing::T) {
    let mutable b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable err = enc.encode(GobTest1 { x: 17, g: &StringStruct { s: "ABC" } })
    if err != nil {
        t.common.fatal("encode error:", err)
    }
    let mutable dec = new_decoder(b)
    let x = &GobTest2 {}
    err = dec.decode(x)
    if err == nil {
        t.common.fatal("expected decode error for mismatched fields (encoder to non-decoder)")
    }
    if not strings::contains(err.error(), "type") {
        t.common.fatal("expected type error; got", err)
    }
    b.reset()
    err = enc.encode(GobTest2 { x: 17, g: "ABC" })
    if err != nil {
        t.common.fatal("encode error:", err)
    }
    let y = &GobTest1 {}
    err = dec.decode(y)
    if err == nil {
        t.common.fatal("expected decode error for mismatched fields (non-encoder to decoder)")
    }
    if not strings::contains(err.error(), "type") {
        t.common.fatal("expected type error; got", err)
    }
}

// Even though ByteStruct is a struct, it's treated as a singleton at the top level.
export function test_gob_encoder_struct_singleton(mutable t: &testing::T) {
    let b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable err = enc.encode(&ByteStruct { a: 'A' })
    if err != nil {
        t.common.fatal("encode error:", err)
    }
    let mutable dec = new_decoder(b)
    let x = &ByteStruct {}
    err = dec.decode(x)
    if err != nil {
        t.common.fatal("decode error:", err)
    }
    if x.a != 'A' {
        t.common.errorf("expected 'A' got %c", x.a)
    }
}

export function test_gob_encoder_non_struct_singleton(mutable t: &testing::T) {
    let b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable g: Gobber = 1234
    let mutable err = enc.encode(&g)
    if err != nil {
        t.common.fatal("encode error:", err)
    }
    let mutable dec = new_decoder(b)
    let mutable x: Gobber = 0
    err = dec.decode(&x)
    if err != nil {
        t.common.fatal("decode error:", err)
    }
    if x != 1234 {
        t.common.errorf("expected 1234 got %d", x)
    }
}

export function test_gob_encoder_ignore_struct_field(mutable t: &testing::T) {
    let b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable err = enc.encode(GobTest0 { x: 17, g: &ByteStruct { a: 'A' } })
    if err != nil {
        t.common.fatal("encode error:", err)
    }
    let mutable dec = new_decoder(b)
    let x = &GobTestIgnoreEncoder {}
    err = dec.decode(x)
    if err != nil {
        t.common.fatal("decode error:", err)
    }
    if x.x != 17 {
        t.common.errorf("expected 17 got %c", x.x)
    }
}

export function test_gob_encoder_ignore_non_struct_field(mutable t: &testing::T) {
    let b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable gobber = 23 as Gobber
    let mutable bgobber = 24 as BinaryGobber
    let mutable tgobber = 25 as TextGobber
    let mutable err = enc.encode(GobTest3 { x: 17, g: &gobber, b: &bgobber, t: &tgobber })
    if err != nil {
        t.common.fatal("encode error:", err)
    }
    let mutable dec = new_decoder(b)
    let x = &GobTestIgnoreEncoder {}
    err = dec.decode(x)
    if err != nil {
        t.common.fatal("decode error:", err)
    }
    if x.x != 17 {
        t.common.errorf("expected 17 got %c", x.x)
    }
}

export function test_gob_encoder_ignore_nil_encoder(mutable t: &testing::T) {
    let b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable err = enc.encode(GobTest0 { x: 18 })
    if err != nil {
        t.common.fatal("encode error:", err)
    }
    let mutable dec = new_decoder(b)
    let x = &GobTest0 {}
    err = dec.decode(x)
    if err != nil {
        t.common.fatal("decode error:", err)
    }
    if x.x != 18 {
        t.common.errorf("expected x.X = 18, got %v", x.x)
    }
    if x.g != nil {
        t.common.errorf("expected x.G = nil, got %v", x.g)
    }
}

struct GobDecoderBug0 {
    foo: string,
    bar: string,
}

export function (br: &GobDecoderBug0).string() -> string {
    return br.foo + "-" + br.bar
}

export function (mutable br: &GobDecoderBug0).gob_encode() -> ([byte], Error) {
    return (br.string() as [byte], nil)
}

export function (mutable br: &GobDecoderBug0).gob_decode(b: [byte]) -> Error {
    br.foo = "foo"
    br.bar = "bar"
    return nil
}

// This was a bug: the receiver has a different indirection level
// than the variable.
export function test_gob_encoder_extra_indirect(mutable t: &testing::T) {
    let gdb = &GobDecoderBug0 { foo: "foo", bar: "bar" }
    let buf = &bytes::Buffer {}
    let mutable e = new_encoder(buf)
    {
        let err = e.encode(gdb)
        if err != nil {
            t.common.fatalf("encode: %v", err)
        }
    }
    let mutable d = new_decoder(buf)
    let mutable got: &GobDecoderBug0 = nil
    {
        let err = d.decode(&got)
        if err != nil {
            t.common.fatalf("decode: %v", err)
        }
    }
    if got.foo != gdb.foo or got.bar != gdb.bar {
        t.common.errorf("got = %q, want %q", got, gdb)
    }
}

// Another bug: this caused a crash with the new Go1 Time type.
// We throw in a gob-encoding array, to test another case of isZero,
// and a struct containing a nil interface, to test a third.
struct IsZeroBug {
    export t: time::Time,
    export s: string,
    export i: integer,
    export a: IsZeroBugArray,
    export f: IsZeroBugInterface,
}

type IsZeroBugArray = [uint8; 2]

// Receiver is value, not pointer, to test isZero of array.
export function (a: IsZeroBugArray).gob_encode() -> ([byte], Error) {
    let mutable b: [byte] = nil
    b = b.extend(a[..])
    return (b, nil)
}

export function (mutable a: &IsZeroBugArray).gob_decode(data: [byte]) -> Error {
    if data.length() != a.length() {
        return io::eof
    }
    a[0] = data[0]
    a[1] = data[1]
    return nil
}

struct IsZeroBugInterface {
    export i: any,
}

export function (i: IsZeroBugInterface).gob_encode() -> ([byte], Error) {
    return ([], nil)
}

export function (i: &IsZeroBugInterface).gob_decode(data: [byte]) -> Error {
    return nil
}

export function test_gob_encode_is_zero(mutable t: &testing::T) {
    let x = IsZeroBug { t: time::unix(1e9, 0), s: "hello", i: -55, a: [1, 2], f: IsZeroBugInterface {} }
    let b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable err = enc.encode(x)
    if err != nil {
        t.common.fatal("encode:", err)
    }
    let mutable y = IsZeroBug {}
    let mutable dec = new_decoder(b)
    err = dec.decode(&y)
    if err != nil {
        t.common.fatal("decode:", err)
    }
    if x != y {
        t.common.fatalf("%v != %v", x, y)
    }
}

export function test_gob_encode_ptr_error(mutable t: &testing::T) {
    let mutable err: Error = nil
    let b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    err = enc.encode(&err)
    if err != nil {
        t.common.fatal("encode:", err)
    }
    let mutable dec = new_decoder(b)
    let mutable err2 = fmt::errorf("foo")
    err = dec.decode(&err2)
    if err != nil {
        t.common.fatal("decode:", err)
    }
    if err2 != nil {
        t.common.fatalf("expected nil, got %v", err2)
    }
}

export function test_net_ip(mutable t: &testing::T) {
    let enc: [byte] = [0x07, 0x0a, 0x00, 0x04, 0x01, 0x02, 0x03, 0x04]
    let mutable ip: net::IP = nil
    let err = new_decoder(bytes::new_reader(enc)).decode(&ip)
    if err != nil {
        t.common.fatalf("decode: %v", err)
    }
    if ip.string() != "1.2.3.4" {
        t.common.errorf("decoded to %v, want 1.2.3.4", ip.string())
    }
}

export function test_ignore_depth_limit(mutable t: &testing::T) {
    let old_nesting_depth = max_ignore_nesting_depth
    max_ignore_nesting_depth = 100
    defer function() {
        max_ignore_nesting_depth = old_nesting_depth
    }()
    let b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let typ = reflect::type_for<integer>()
    let mutable nested = reflect::array_of(1, typ)
    {
        let mutable i = 0
        while i < 100 {
            nested = reflect::array_of(1, nested)
            i += 1
        }
    }
    let mutable bad_struct = reflect::new(reflect::struct_of([reflect::StructField { name: "F", type: nested }]))
    enc.encode(bad_struct.interface())
    let mutable dec = new_decoder(b)
    let mutable output = struct { export hello: integer } {}
    let expected_err = "invalid nesting depth"
    {
        let err = dec.decode(&output)
        if err == nil or err.error() != expected_err {
            t.common.errorf("Decode didn't fail with depth limit of 100: want %q, got %q", expected_err, err)
        }
    }
    nested = reflect::struct_of([reflect::StructField { name: "F", type: typ }])
    {
        let mutable i = 0
        while i < 100 {
            nested = reflect::struct_of([reflect::StructField { name: "F", type: nested }])
            i += 1
        }
    }
    bad_struct = reflect::new(reflect::struct_of([reflect::StructField { name: "F", type: nested }]))
    enc.encode(bad_struct.interface())
    dec = new_decoder(b)
    {
        let err = dec.decode(&output)
        if err == nil or err.error() != expected_err {
            t.common.errorf("Decode didn't fail with depth limit of 100: want %q, got %q", expected_err, err)
        }
    }
}
