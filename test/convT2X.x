// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test conversion from non-interface types to the empty interface.

// X 0.0.1 — test/convT2X.x
module main

export interface J {
    function method()
}

export type U16 = uint16

export type U32 = uint32

export type U64 = uint64

export type U128 = [uint64; 2]

export type F32 = float32

export type F64 = float

export type C128 = complex64

export type S = string

export type B = [byte]

export type M = {integer: integer}

export type C = Channel<integer>

export struct Z {}

export function (U16).method() {
}

export function (U32).method() {
}

export function (U64).method() {
}

export function (U128).method() {
}

export function (F32).method() {
}

export function (F64).method() {
}

export function (C128).method() {
}

export function (S).method() {
}

export function (B).method() {
}

export function (M).method() {
}

export function (C).method() {
}

export function (Z).method() {
}

let u16 = 1 as U16

let u32 = 2 as U32

let u64 = 3 as U64

let u128 = U128 { 4, 5 }

let f32 = 6 as F32

let f64 = 7 as F64

let c128 = (8 + 9i) as C128

let s = "10" as S

let b = "11" as B

let m = { 12: 13 }

let c = C::new(14)

let z = Z {}

let p = &z

let pp = &p

let iu16: any = u16

let iu32: any = u32

let iu64: any = u64

let iu128: any = u128

let if32: any = f32

let if64: any = f64

let ic128: any = c128

let is: any = s

let ib: any = b

let im: any = m

let ic: any = c

let iz: any = z

let ip: any = p

let ipp: any = pp

let ju16: J = u16

let ju32: J = u32

let ju64: J = u64

let ju128: J = u128

let jf32: J = f32

let jf64: J = f64

let jc128: J = c128

let js: J = s

let jb: J = b

let jm: J = m

let jc: J = c

let jz: J = z

let jp: J = p

function second(a: [any]...) -> any {
    return a[1]
}

function main() {
    if u16 != iu16 {
        panic("u16 != iu16")
    }
    if u16 != ju16 {
        panic("u16 != ju16")
    }
    if u32 != iu32 {
        panic("u32 != iu32")
    }
    if u32 != ju32 {
        panic("u32 != ju32")
    }
    if u64 != iu64 {
        panic("u64 != iu64")
    }
    if u64 != ju64 {
        panic("u64 != ju64")
    }
    if u128 != iu128 {
        panic("u128 != iu128")
    }
    if u128 != ju128 {
        panic("u128 != ju128")
    }
    if f32 != if32 {
        panic("f32 != if32")
    }
    if f32 != jf32 {
        panic("f32 != jf32")
    }
    if f64 != if64 {
        panic("f64 != if64")
    }
    if f64 != jf64 {
        panic("f64 != jf64")
    }
    if c128 != ic128 {
        panic("c128 != ic128")
    }
    if c128 != jc128 {
        panic("c128 != jc128")
    }
    if s != is {
        panic("s != is")
    }
    if s != js {
        panic("s != js")
    }
    if c != ic {
        panic("c != ic")
    }
    if c != jc {
        panic("c != jc")
    }
    if z != iz {
        panic("z != iz")
    }
    if z != jz {
        panic("z != jz")
    }
    if p != ip {
        panic("p != ip")
    }
    if p != jp {
        panic("p != jp")
    }
    if pp != ipp {
        panic("pp != ipp")
    }
    {
        let got = second(z, p, pp, u16, u32, u64, u128, f32, f64, c128, s, b, m, c)
        if got != ip {
            println("second: got", got, "want", ip)
            panic("fail")
        }
    }
    // Test that non-interface types can be sent on a chan interface{}.
    const N = 100
    let uc = Channel<any>::new()
    concurrently { function() {
        {
            let mutable i = 0
            while i < N {
                wait race {
                    uc.send(nil) => {
                    }
                    uc.send(u32) => {
                    }
                    uc.send(u64) => {
                    }
                    uc.send(u128) => {
                    }
                }
                i += 1
            }
        }
    }() }
    {
        let mutable i = 0
        while i < N {
            {
                let got = uc.receive()
                if got != nil and got != u32 and got != u64 and got != u128 {
                    println("recv: i", i, "got", got)
                    panic("fail")
                }
            }
            i += 1
        }
    }
}
