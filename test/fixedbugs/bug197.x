// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug197.x
module main

export type T = integer

export type U = integer

let mutable x: integer

let t: T = 0 as integer

let t1: T = x as integer

let u: U = 0 as integer

let u1: U = x as integer

export type S = string

let mutable s: S

let s1 = s + "hello"

let s2 = "hello" + s

let s3 = s + ("hello" as string)

let s4 = ("hello" as string) + s

let mutable r: string

let r1 = r + "hello"

let r2 = "hello" + r

let r3 = r + ("hello" as string)

let r4 = ("hello" as string) + r
