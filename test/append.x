// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Semi-exhaustive test for the append predeclared function.

// X 0.0.1 — test/append.x
module main

import fmt
import reflect

function verify(name: string, result: any, expected: any) {
    if not reflect::deep_equal(result, expected) {
        panic(name)
    }
}

function main() {
    for t in tests {
        verify(t.name, t.result, t.expected)
    }
    verify_struct()
    verify_interface()
    verify_type()
}

let zero: integer = 0

let one: integer = 1

let tests: [struct { name: string, result: any, expected: any }] = [
    struct { name: string, result: any, expected: any } { name: "bool a", result: append(nil as [boolean]), expected: nil as [boolean] },
    struct { name: string, result: any, expected: any } { name: "bool b", result: (nil as [boolean]).appending(true), expected: ([boolean]) { true } },
    struct { name: string, result: any, expected: any } { name: "bool c", result: (nil as [boolean]).appending_all([true, false, true, true]), expected: ([boolean]) { true, false, true, true } },
    struct { name: string, result: any, expected: any } { name: "bool d", result: append([true, false, true]), expected: ([boolean]) { true, false, true } },
    struct { name: string, result: any, expected: any } { name: "bool e", result: [true, false, true].appending(false), expected: ([boolean]) { true, false, true, false } },
    struct { name: string, result: any, expected: any } { name: "bool f", result: [true, false, true].appending_all([false, false, false]), expected: ([boolean]) { true, false, true, false, false, false } },
    struct { name: string, result: any, expected: any } { name: "bool g", result: (nil as [boolean]).extend([true]), expected: ([boolean]) { true } },
    struct { name: string, result: any, expected: any } { name: "bool h", result: (nil as [boolean]).extend([true, false, true, false]), expected: ([boolean]) { true, false, true, false } },
    struct { name: string, result: any, expected: any } { name: "bool i", result: [true, false, true].extend([true]), expected: ([boolean]) { true, false, true, true } },
    struct { name: string, result: any, expected: any } { name: "bool j", result: [true, false, true].extend([true, true, true]), expected: ([boolean]) { true, false, true, true, true, true } },
    struct { name: string, result: any, expected: any } { name: "byte a", result: append(nil as [byte]), expected: nil as [byte] },
    struct { name: string, result: any, expected: any } { name: "byte b", result: (nil as [byte]).appending(0), expected: ([byte]) { 0 } },
    struct { name: string, result: any, expected: any } { name: "byte c", result: (nil as [byte]).appending_all([0, 1, 2, 3]), expected: ([byte]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "byte d", result: append([0, 1, 2]), expected: ([byte]) { 0, 1, 2 } },
    struct { name: string, result: any, expected: any } { name: "byte e", result: [0, 1, 2].appending(3), expected: ([byte]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "byte f", result: [0, 1, 2].appending_all([3, 4, 5]), expected: ([byte]) { 0, 1, 2, 3, 4, 5 } },
    struct { name: string, result: any, expected: any } { name: "byte g", result: (nil as [byte]).extend([0]), expected: ([byte]) { 0 } },
    struct { name: string, result: any, expected: any } { name: "byte h", result: (nil as [byte]).extend([0, 1, 2, 3]), expected: ([byte]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "byte i", result: [0, 1, 2].extend([3]), expected: ([byte]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "byte j", result: [0, 1, 2].extend([3, 4, 5]), expected: ([byte]) { 0, 1, 2, 3, 4, 5 } },
    struct { name: string, result: any, expected: any } { name: "bytestr a", result: (nil as [byte]).extend("0"), expected: "0" as [byte] },
    struct { name: string, result: any, expected: any } { name: "bytestr b", result: (nil as [byte]).extend("0123"), expected: "0123" as [byte] },
    struct { name: string, result: any, expected: any } { name: "bytestr c", result: ("012" as [byte]).extend("3"), expected: "0123" as [byte] },
    struct { name: string, result: any, expected: any } { name: "bytestr d", result: ("012" as [byte]).extend("345"), expected: "012345" as [byte] },
    struct { name: string, result: any, expected: any } { name: "int16 a", result: append(nil as [int16]), expected: nil as [int16] },
    struct { name: string, result: any, expected: any } { name: "int16 b", result: (nil as [int16]).appending(0), expected: ([int16]) { 0 } },
    struct { name: string, result: any, expected: any } { name: "int16 c", result: (nil as [int16]).appending_all([0, 1, 2, 3]), expected: ([int16]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "int16 d", result: append([0, 1, 2]), expected: ([int16]) { 0, 1, 2 } },
    struct { name: string, result: any, expected: any } { name: "int16 e", result: [0, 1, 2].appending(3), expected: ([int16]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "int16 f", result: [0, 1, 2].appending_all([3, 4, 5]), expected: ([int16]) { 0, 1, 2, 3, 4, 5 } },
    struct { name: string, result: any, expected: any } { name: "int16 g", result: (nil as [int16]).extend([0]), expected: ([int16]) { 0 } },
    struct { name: string, result: any, expected: any } { name: "int16 h", result: (nil as [int16]).extend([0, 1, 2, 3]), expected: ([int16]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "int16 i", result: [0, 1, 2].extend([3]), expected: ([int16]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "int16 j", result: [0, 1, 2].extend([3, 4, 5]), expected: ([int16]) { 0, 1, 2, 3, 4, 5 } },
    struct { name: string, result: any, expected: any } { name: "uint32 a", result: append(nil as [uint32]), expected: nil as [uint32] },
    struct { name: string, result: any, expected: any } { name: "uint32 b", result: (nil as [uint32]).appending(0), expected: ([uint32]) { 0 } },
    struct { name: string, result: any, expected: any } { name: "uint32 c", result: (nil as [uint32]).appending_all([0, 1, 2, 3]), expected: ([uint32]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "uint32 d", result: append([0, 1, 2]), expected: ([uint32]) { 0, 1, 2 } },
    struct { name: string, result: any, expected: any } { name: "uint32 e", result: [0, 1, 2].appending(3), expected: ([uint32]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "uint32 f", result: [0, 1, 2].appending_all([3, 4, 5]), expected: ([uint32]) { 0, 1, 2, 3, 4, 5 } },
    struct { name: string, result: any, expected: any } { name: "uint32 g", result: (nil as [uint32]).extend([0]), expected: ([uint32]) { 0 } },
    struct { name: string, result: any, expected: any } { name: "uint32 h", result: (nil as [uint32]).extend([0, 1, 2, 3]), expected: ([uint32]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "uint32 i", result: [0, 1, 2].extend([3]), expected: ([uint32]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "uint32 j", result: [0, 1, 2].extend([3, 4, 5]), expected: ([uint32]) { 0, 1, 2, 3, 4, 5 } },
    struct { name: string, result: any, expected: any } { name: "float64 a", result: append(nil as [float]), expected: nil as [float] },
    struct { name: string, result: any, expected: any } { name: "float64 b", result: (nil as [float]).appending(0), expected: ([float]) { 0 } },
    struct { name: string, result: any, expected: any } { name: "float64 c", result: (nil as [float]).appending_all([0, 1, 2, 3]), expected: ([float]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "float64 d", result: append([0, 1, 2]), expected: ([float]) { 0, 1, 2 } },
    struct { name: string, result: any, expected: any } { name: "float64 e", result: [0, 1, 2].appending(3), expected: ([float]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "float64 f", result: [0, 1, 2].appending_all([3, 4, 5]), expected: ([float]) { 0, 1, 2, 3, 4, 5 } },
    struct { name: string, result: any, expected: any } { name: "float64 g", result: (nil as [float]).extend([0]), expected: ([float]) { 0 } },
    struct { name: string, result: any, expected: any } { name: "float64 h", result: (nil as [float]).extend([0, 1, 2, 3]), expected: ([float]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "float64 i", result: [0, 1, 2].extend([3]), expected: ([float]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "float64 j", result: [0, 1, 2].extend([3, 4, 5]), expected: ([float]) { 0, 1, 2, 3, 4, 5 } },
    struct { name: string, result: any, expected: any } { name: "complex128 a", result: append(nil as [complex64]), expected: nil as [complex64] },
    struct { name: string, result: any, expected: any } { name: "complex128 b", result: (nil as [complex64]).appending(0), expected: ([complex64]) { 0 } },
    struct { name: string, result: any, expected: any } { name: "complex128 c", result: (nil as [complex64]).appending_all([0, 1, 2, 3]), expected: ([complex64]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "complex128 d", result: append([0, 1, 2]), expected: ([complex64]) { 0, 1, 2 } },
    struct { name: string, result: any, expected: any } { name: "complex128 e", result: [0, 1, 2].appending(3), expected: ([complex64]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "complex128 f", result: [0, 1, 2].appending_all([3, 4, 5]), expected: ([complex64]) { 0, 1, 2, 3, 4, 5 } },
    struct { name: string, result: any, expected: any } { name: "complex128 g", result: (nil as [complex64]).extend([0]), expected: ([complex64]) { 0 } },
    struct { name: string, result: any, expected: any } { name: "complex128 h", result: (nil as [complex64]).extend([0, 1, 2, 3]), expected: ([complex64]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "complex128 i", result: [0, 1, 2].extend([3]), expected: ([complex64]) { 0, 1, 2, 3 } },
    struct { name: string, result: any, expected: any } { name: "complex128 j", result: [0, 1, 2].extend([3, 4, 5]), expected: ([complex64]) { 0, 1, 2, 3, 4, 5 } },
    struct { name: string, result: any, expected: any } { name: "string a", result: append(nil as [string]), expected: nil as [string] },
    struct { name: string, result: any, expected: any } { name: "string b", result: (nil as [string]).appending("0"), expected: ([string]) { "0" } },
    struct { name: string, result: any, expected: any } { name: "string c", result: (nil as [string]).appending_all(["0", "1", "2", "3"]), expected: ([string]) { "0", "1", "2", "3" } },
    struct { name: string, result: any, expected: any } { name: "string d", result: append(["0", "1", "2"]), expected: ([string]) { "0", "1", "2" } },
    struct { name: string, result: any, expected: any } { name: "string e", result: ["0", "1", "2"].appending("3"), expected: ([string]) { "0", "1", "2", "3" } },
    struct { name: string, result: any, expected: any } { name: "string f", result: ["0", "1", "2"].appending_all(["3", "4", "5"]), expected: ([string]) { "0", "1", "2", "3", "4", "5" } },
    struct { name: string, result: any, expected: any } { name: "string g", result: (nil as [string]).extend(["0"]), expected: ([string]) { "0" } },
    struct { name: string, result: any, expected: any } { name: "string h", result: (nil as [string]).extend(["0", "1", "2", "3"]), expected: ([string]) { "0", "1", "2", "3" } },
    struct { name: string, result: any, expected: any } { name: "string i", result: ["0", "1", "2"].extend(["3"]), expected: ([string]) { "0", "1", "2", "3" } },
    struct { name: string, result: any, expected: any } { name: "string j", result: ["0", "1", "2"].extend(["3", "4", "5"]), expected: ([string]) { "0", "1", "2", "3", "4", "5" } },
    struct { name: string, result: any, expected: any } { name: "make a", result: (nil as [string]).extend(([string])::with_length(0)), expected: nil as [string] },
    struct { name: string, result: any, expected: any } { name: "make b", result: (nil as [string]).extend(([string])::with_length(0)), expected: nil as [string] },
    struct { name: string, result: any, expected: any } { name: "make c", result: (nil as [struct {}]).extend(([struct {}])::with_length(0)), expected: nil as [struct {}] },
    struct { name: string, result: any, expected: any } { name: "make d", result: (nil as [struct {}]).extend(([struct {}])::with_length(2)), expected: ([struct {}])::with_length(2) },
    struct { name: string, result: any, expected: any } { name: "make e", result: [0, 1].extend(([integer])::with_length(0)), expected: ([integer]) { 0, 1 } },
    struct { name: string, result: any, expected: any } { name: "make f", result: [0, 1].extend(([integer])::with_length(2)), expected: ([integer]) { 0, 1, 0, 0 } },
    struct { name: string, result: any, expected: any } { name: "make g", result: [&zero, &one].extend(([&integer])::with_length(0)), expected: ([&integer]) { &zero, &one } },
    struct { name: string, result: any, expected: any } { name: "make h", result: [&zero, &one].extend(([&integer])::with_length(2)), expected: ([&integer]) { &zero, &one, nil, nil } }
]

function verify_struct() {
    struct T {
        a: string,
        b: string,
        c: string,
    }
    type S = [T]
    let mutable e = S::with_length(100)
    for i in 0..<e.length() {
        e[i] = T { a: "foo", b: fmt::sprintf("%d", i), c: "bar" }
    }
    verify("struct a", append(nil as S), nil as S)
    verify("struct b", (nil as S).appending(e[0]), e[0..<1])
    verify("struct c", (nil as S).appending_all([e[0], e[1], e[2]]), e[0..<3])
    verify("struct d", append(e[0..<1]), e[0..<1])
    verify("struct e", e[0..<1].appending(e[1]), e[0..<2])
    verify("struct f", e[0..<1].appending_all([e[1], e[2], e[3]]), e[0..<4])
    verify("struct g", append(e[0..<3]), e[0..<3])
    verify("struct h", e[0..<3].appending(e[3]), e[0..<4])
    verify("struct i", e[0..<3].appending_all([e[3], e[4], e[5], e[6]]), e[0..<7])
    for i in 0..<e.length() {
        verify("struct j", (nil as S).extend(e[0..<i]), e[0..<i])
        let input = S::with_length(i)
        input.copy_from(e[0..<i])
        verify("struct k", input.extend(e[i..]), e)
        verify("struct k - input modified", input, e[0..<i])
    }
    let s = S::with_length_and_capacity(10, 20)
    let mutable r = S::with_length(s.length() + e.length())
    for (i, x) in e {
        r[s.length() + i] = x
    }
    verify("struct l", append(s), s)
    verify("struct m", s.extend(e), r)
}

function verify_interface() {
    interface T {}
    type S = [T]
    let mutable e = S::with_length(100)
    for i in 0..<e.length() {
        when i % 4 is {
            0 => {
                e[i] = i
            }
            1 => {
                e[i] = "foo"
            }
            2 => {
                e[i] = fmt::sprintf("%d", i)
            }
            3 => {
                e[i] = i as float
            }
        }
    }
    verify("interface a", append(nil as S), nil as S)
    verify("interface b", (nil as S).appending(e[0]), e[0..<1])
    verify("interface c", (nil as S).appending_all([e[0], e[1], e[2]]), e[0..<3])
    verify("interface d", append(e[0..<1]), e[0..<1])
    verify("interface e", e[0..<1].appending(e[1]), e[0..<2])
    verify("interface f", e[0..<1].appending_all([e[1], e[2], e[3]]), e[0..<4])
    verify("interface g", append(e[0..<3]), e[0..<3])
    verify("interface h", e[0..<3].appending(e[3]), e[0..<4])
    verify("interface i", e[0..<3].appending_all([e[3], e[4], e[5], e[6]]), e[0..<7])
    for i in 0..<e.length() {
        verify("interface j", (nil as S).extend(e[0..<i]), e[0..<i])
        let input = S::with_length(i)
        input.copy_from(e[0..<i])
        verify("interface k", input.extend(e[i..]), e)
        verify("interface k - input modified", input, e[0..<i])
    }
    let s = S::with_length_and_capacity(10, 20)
    let mutable r = S::with_length(s.length() + e.length())
    for (i, x) in e {
        r[s.length() + i] = x
    }
    verify("interface l", append(s), s)
    verify("interface m", s.extend(e), r)
}

export type T1 = [integer]

export type T2 = [integer]

function verify_type() {
    let t1 = [1]
    let t2 = [2]
    verify("T1", t1.extend(t2), T1 { 1, 2 })
}
