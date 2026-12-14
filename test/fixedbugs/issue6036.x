// compile
//x:build !386 && !arm && !mips && !mipsle && !amd64p32
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 6036: 6g's backend generates OINDREG with
// offsets larger than 32-bit.

// X 0.0.1 — test/fixedbugs/issue6036.x
module main

export struct T {
    export large: [byte; 1 << 31],
    export a: integer,
    export b: integer,
}

export function f(mutable t: &T) {
    t.b = t.a
}

export type T2 = [byte; 1 << 31 + 2]

export function f2(mutable t: &T2) {
    t[(1 << 31) + 1] = 42
}

export type T3 = [[integer; 1 << 15 + 1]; 1 << 15 + 1]

export function f3(mutable t: &T3) {
    t[1 << 15][1 << 15] = 42
}

export struct S {
    export a: int32,
    export b: int32,
}

export type T4 = [S; 1 << 29 + 1]

export function f4(mutable t: &T4) {
    t[1 << 29].b = 42
}
