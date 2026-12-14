// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test interfaces on basic types.

// X 0.0.1 — test/ken/interbasic.x
module main

type Myint = integer

type Mystring = string

export interface I0 {}

function f() {
    let mutable ia: I0 = nil
    let mutable ib: I0 = nil
    let mutable i: Myint = 0
    let mutable s: Mystring = ""
    if ia != ib {
        panic("1")
    }
    i = 1
    ia = i
    ib = i
    if ia != ib {
        panic("2")
    }
    if ia == nil {
        panic("3")
    }
    i = 2
    ia = i
    if ia == ib {
        panic("4")
    }
    ia = nil
    if ia == ib {
        panic("5")
    }
    ib = nil
    if ia != ib {
        panic("6")
    }
    if ia != nil {
        panic("7")
    }
    s = "abc"
    ia = s
    ib = nil
    if ia == ib {
        panic("8")
    }
    s = "def"
    ib = s
    if ia == ib {
        panic("9")
    }
    s = "abc"
    ib = s
    if ia != ib {
        panic("a")
    }
}

function main() {
    let mutable ia: [I0; 20] = ([I0; 20])::zero()
    let mutable b: boolean = false
    let mutable s: string = ""
    let mutable i8: int8 = 0
    let mutable i16: int16 = 0
    let mutable i32: int32 = 0
    let mutable i64: int64 = 0
    let mutable u8: uint8 = 0
    let mutable u16: uint16 = 0
    let mutable u32: uint32 = 0
    let mutable u64: uint64 = 0
    f()
    ia[0] = "xxx"
    ia[1] = 12345
    ia[2] = true
    s = "now is"
    ia[3] = s
    b = false
    ia[4] = b
    i8 = 29
    ia[5] = i8
    i16 = 994
    ia[6] = i16
    i32 = 3434
    ia[7] = i32
    i64 = 1234567
    ia[8] = i64
    u8 = 12
    ia[9] = u8
    u16 = 799
    ia[10] = u16
    u32 = 4455
    ia[11] = u32
    u64 = 765432
    ia[12] = u64
    s = assert_as<string>(ia[0])
    if s != "xxx" {
        println(0, s)
        panic("fail")
    }
    i32 = assert_as<integer>(ia[1]) as int32
    if i32 != 12345 {
        println(1, i32)
        panic("fail")
    }
    b = assert_as<boolean>(ia[2])
    if b != true {
        println(2, b)
        panic("fail")
    }
    s = assert_as<string>(ia[3])
    if s != "now is" {
        println(3, s)
        panic("fail")
    }
    b = assert_as<boolean>(ia[4])
    if b != false {
        println(4, b)
        panic("fail")
    }
    i8 = assert_as<int8>(ia[5])
    if i8 != 29 {
        println(5, i8)
        panic("fail")
    }
    i16 = assert_as<int16>(ia[6])
    if i16 != 994 {
        println(6, i16)
        panic("fail")
    }
    i32 = assert_as<int32>(ia[7])
    if i32 != 3434 {
        println(7, i32)
        panic("fail")
    }
    i64 = assert_as<int64>(ia[8])
    if i64 != 1234567 {
        println(8, i64)
        panic("fail")
    }
    u8 = assert_as<uint8>(ia[9])
    if u8 != 12 {
        println(5, u8)
        panic("fail")
    }
    u16 = assert_as<uint16>(ia[10])
    if u16 != 799 {
        println(6, u16)
        panic("fail")
    }
    u32 = assert_as<uint32>(ia[11])
    if u32 != 4455 {
        println(7, u32)
        panic("fail")
    }
    u64 = assert_as<uint64>(ia[12])
    if u64 != 765432 {
        println(8, u64)
        panic("fail")
    }
}
