// run
//x:build !gcflags_noopt
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that many initializations can be done at link time and
// generate no executable init functions.
// Also test that trivial func init are optimized away.

// X 0.0.1 — test/noinit.x
module main

import errors
import unsafe

export struct S {
    a: integer,
    b: integer,
    c: integer,
}

export struct SS {
    aa: S,
    bb: S,
    cc: S,
}

export struct SA {
    a: [integer; 3],
    b: [integer; 3],
    c: [integer; 3],
}

export struct SC {
    a: [integer],
    b: [integer],
    c: [integer],
}

let zero = 2

let one = 1

let pi = 3.14

let slice: [byte] = [1, 2, 3]

//x:linkname slice_int main.sliceInt
let slice_int = [1, 2, 3]

let hello = "hello, world"

let bytes = "hello, world" as [byte]

let four = 4

let five = 5

let x = 0.1

let y = "hello"

let nilslice: [byte] = nil

let nilmap: {string: integer} = nil

let nilfunc: () -> unit = nil

let nilchan: Channel<integer> = nil

let nilptr: &byte = nil

let a = ([integer; 3]) { 1001, 1002, 1003 }

let s = S { a: 1101, b: 1102, c: 1103 }

let c = [1201, 1202, 1203]

let aa = ([[integer; 3]; 3]) { ([integer; 3]) { 2001, 2002, 2003 }, ([integer; 3]) { 2004, 2005, 2006 }, ([integer; 3]) { 2007, 2008, 2009 } }

let as = ([S; 3]) { S { a: 2101, b: 2102, c: 2103 }, S { a: 2104, b: 2105, c: 2106 }, S { a: 2107, b: 2108, c: 2109 } }

let sa = SA { a: ([integer; 3]) { 3001, 3002, 3003 }, b: ([integer; 3]) { 3004, 3005, 3006 }, c: ([integer; 3]) { 3007, 3008, 3009 } }

let ss = SS { aa: S { a: 3101, b: 3102, c: 3103 }, bb: S { a: 3104, b: 3105, c: 3106 }, cc: S { a: 3107, b: 3108, c: 3109 } }

let ca: [[integer; 3]] = [([integer; 3]) { 4001, 4002, 4003 }, ([integer; 3]) { 4004, 4005, 4006 }, ([integer; 3]) { 4007, 4008, 4009 }]

let cs: [S] = [S { a: 4101, b: 4102, c: 4103 }, S { a: 4104, b: 4105, c: 4106 }, S { a: 4107, b: 4108, c: 4109 }]

let answers = ([integer; 156]) { 1101, 1102, 1103, 3101, 3102, 3103, 3104, 3105, 3106, 3107, 3108, 3109, 1001, 1201, 1301, 2101, 2102, 2103, 4101, 4102, 4103, 5101, 5102, 5103, 3001, 3004, 3007, 3201, 3204, 3207, 3301, 3304, 3307, 2001, 2201, 2301, 4001, 4201, 4301, 5001, 5201, 5301, 2002, 2202, 2302, 4002, 4202, 4302, 5002, 5202, 5302, 2003, 2203, 2303, 4003, 4203, 4303, 5003, 5203, 5303, 1002, 1202, 1302, 2104, 2105, 2106, 4104, 4105, 4106, 5104, 5105, 5106, 3002, 3005, 3008, 3202, 3205, 3208, 3302, 3305, 3308, 2004, 2204, 2304, 4004, 4204, 4304, 5004, 5204, 5304, 2005, 2205, 2305, 4005, 4205, 4305, 5005, 5205, 5305, 2006, 2206, 2306, 4006, 4206, 4306, 5006, 5206, 5306, 1003, 1203, 1303, 2107, 2108, 2109, 4107, 4108, 4109, 5107, 5108, 5109, 3003, 3006, 3009, 3203, 3206, 3209, 3303, 3306, 3309, 2007, 2207, 2307, 4007, 4207, 4307, 5007, 5207, 5307, 2008, 2208, 2308, 4008, 4208, 4308, 5008, 5208, 5308, 2009, 2209, 2309, 4009, 4209, 4309, 5009, 5209, 5309 }

let copy_zero = zero

let copy_one = one

let copy_pi = pi

let copy_slice = slice

//x:linkname copy_slice_int main.copy_sliceInt
let copy_slice_int = slice_int

let copy_four = four

let copy_five = five

let copy_x = x

// copy_y = y // static init of copied strings defeats link -X; see #34675
let copy_nilslice = nilslice

let copy_nilmap = nilmap

let copy_nilfunc = nilfunc

let copy_nilchan = nilchan

let copy_nilptr = nilptr

let copy_a = a

let copy_s = s

let copy_c = c

let copy_aa = aa

let copy_as = as

let copy_sa = sa

let copy_ss = ss

let copy_ca = ca

let copy_cs = cs

let copy_answers = answers

let mutable bx: boolean

let b0 = false

let b1 = true

let mutable fx: float32

//x:linkname f0_inner main.f0
let f0_inner = 0 as float32

let f1 = 1 as float32

let mutable gx: float

let g0 = 0 as float

let g1 = 1 as float

let mutable ix: integer

let i0 = 0

let i1 = 1

let mutable jx: uint

let j0 = 0 as uint

let j1 = 1 as uint

let mutable cx: complex32

let c0 = 0 as complex32

let c1 = 1 as complex32

let mutable dx: complex64

let d0 = 0 as complex64

let d1 = 1 as complex64

let mutable sx: [integer]

let s0 = [0, 0, 0]

let s1 = [1, 2, 3]

function fi() -> integer {
    return 1
}

let mutable ax: [integer; 10]

let a0 = ([integer; 10]) { 0, 0, 0 }

let a1 = ([integer; 10]) { 1, 2, 3, 4 }

export struct T {
    export x: integer,
    export y: integer,
}

let mutable tx: T

let t0 = T {}

let t0a = T { x: 0, y: 0 }

let t0b = T { x: 0 }

let t1 = T { x: 1, y: 2 }

let t1a = T { x: 3, y: 4 }

let mutable psx: &[integer]

let ps0 = &[0, 0, 0]

let ps1 = &[1, 2, 3]

let mutable pax: &[integer; 10]

let pa0 = &([integer; 10]) { 0, 0, 0 }

let pa1 = &([integer; 10]) { 1, 2, 3 }

let mutable ptx: &T

let pt0 = &T {}

let pt0a = &T { x: 0, y: 0 }

let pt0b = &T { x: 0 }

let pt1 = &T { x: 1, y: 2 }

let pt1a = &T { x: 3, y: 4 }

// var copy_bx = bx
let copy_b0 = b0

let copy_b1 = b1

// var copy_fx = fx
let copy_f0 = f0_inner

let copy_f1 = f1

// var copy_gx = gx
let copy_g0 = g0

let copy_g1 = g1

// var copy_ix = ix
let copy_i0 = i0

let copy_i1 = i1

// var copy_jx = jx
let copy_j0 = j0

let copy_j1 = j1

// var copy_cx = cx
let copy_c0 = c0

let copy_c1 = c1

// var copy_dx = dx
let copy_d0 = d0

let copy_d1 = d1

// var copy_sx = sx
let copy_s0 = s0

let copy_s1 = s1

// var copy_ax = ax
let copy_a0 = a0

let copy_a1 = a1

// var copy_tx = tx
let copy_t0 = t0

let copy_t0a = t0a

let copy_t0b = t0b

let copy_t1 = t1

let copy_t1a = t1a

// var copy_psx = psx
let copy_ps0 = ps0

let copy_ps1 = ps1

// var copy_pax = pax
let copy_pa0 = pa0

let copy_pa1 = pa1

// var copy_ptx = ptx
let copy_pt0 = pt0

let copy_pt0a = pt0a

let copy_pt0b = pt0b

let copy_pt1 = pt1

let copy_pt1a = pt1a

export type T1 = integer

export function (t: &T1).m() {
}

export interface Mer {
    function m()
}

//x:linkname byte_val main.Byte
export let mutable byte_val: byte

//x:linkname ptr_byte main.PtrByte
export let ptr_byte: unsafe::Pointer = (&byte_val) as unsafe::Pointer

//x:linkname lit_sx_init main.LitSXInit
export let lit_sx_init = &S { a: 1, b: 2, c: 3 }

//x:linkname lit_s_any_x_init main.LitSAnyXInit
export let lit_s_any_x_init: any = &S { a: 4, b: 5, c: 6 }

//x:linkname fs main.FS
export function fs(x: integer, y: integer, z: integer) -> &S {
    return &S { a: x, b: y, c: z }
}

//x:linkname fsa main.FSA
export function fsa(x: integer, y: integer, z: integer) -> any {
    return &S { a: x, b: y, c: z }
}

//x:linkname f3 main.F3
export function f3(x: integer) -> &S {
    return &S { a: x, b: x, c: x }
}

//x:linkname lit_s_call_x_init main.LitSCallXInit
export let lit_s_call_x_init = fs(7, 8, 9)

//x:linkname lit_s_any_call_x_init main.LitSAnyCallXInit
export let lit_s_any_call_x_init: any = fsa(10, 11, 12)

//x:linkname lit_s_repeat main.LitSRepeat
export let lit_s_repeat = f3(1 + 2)

//x:linkname f0 main.F0
export function f0() -> &S {
    return &S { a: 1, b: 2, c: 3 }
}

//x:linkname lit_s_no_args main.LitSNoArgs
export let lit_s_no_args = f0()

//x:linkname my_error main.myError
let my_error = errors::new("mine")

function gopherize(s: string) -> string {
    return "gopher gopher gopher " + s
}

let animals = gopherize("badger")

function init() {
}

function init() {
    if false {
    }
}

function init() {
    while false {
    }
}

struct InitTask {
    state: uint32,
    nfns: uint32,
}

//x:linkname main_inittask main..inittask
let mutable main_inittask: InitTask

function main() {
    {
        let nfns = main_inittask.nfns
        if nfns != 0 {
            println(nfns)
            panic("unexpected init funcs")
        }
    }
}
