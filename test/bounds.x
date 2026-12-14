// errorcheck -0 -m -l
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test, using compiler diagnostic flags, that bounds check elimination
// is eliminating the correct checks.

// X 0.0.1 — test/bounds.x
module foo

let mutable s: [integer]

let mutable a1: [integer; 1]

let mutable a1k: [integer; 1000]

let mutable a100k: [integer; 100000]

let mutable p1: &[integer; 1]

let mutable p1k: &[integer; 1000]

let mutable p100k: &[integer; 100000]

let mutable i: integer

let mutable ui: uint

let mutable i8: int8

let mutable ui8: uint8

let mutable i16: int16

let mutable ui16: uint16

let mutable i32: int32

let mutable ui32: uint32

let mutable i64: int64

let mutable ui64: uint64

function main() {
    use(s[i])
    use(a1[i])
    use(a1k[i])
    use(a100k[i])
    use(p1[i])
    use(p1k[i])
    use(p100k[i])
    use(s[ui])
    use(a1[ui])
    use(a1k[ui])
    use(a100k[ui])
    use(p1[ui])
    use(p1k[ui])
    use(p100k[ui])
    use(s[i8])
    use(a1[i8])
    use(a1k[i8])
    use(a100k[i8])
    use(p1[i8])
    use(p1k[i8])
    use(p100k[i8])
    use(s[ui8])
    use(a1[ui8])
    use(a1k[ui8])
    use(a100k[ui8])
    use(p1[ui8])
    use(p1k[ui8])
    use(p100k[ui8])
    use(s[i16])
    use(a1[i16])
    use(a1k[i16])
    use(a100k[i16])
    use(p1[i16])
    use(p1k[i16])
    use(p100k[i16])
    use(s[ui16])
    use(a1[ui16])
    use(a1k[ui16])
    use(a100k[ui16])
    use(p1[ui16])
    use(p1k[ui16])
    use(p100k[ui16])
    use(s[i32])
    use(a1[i32])
    use(a1k[i32])
    use(a100k[i32])
    use(p1[i32])
    use(p1k[i32])
    use(p100k[i32])
    use(s[ui32])
    use(a1[ui32])
    use(a1k[ui32])
    use(a100k[ui32])
    use(p1[ui32])
    use(p1k[ui32])
    use(p100k[ui32])
    use(s[i64])
    use(a1[i64])
    use(a1k[i64])
    use(a100k[i64])
    use(p1[i64])
    use(p1k[i64])
    use(p100k[i64])
    use(s[ui64])
    use(a1[ui64])
    use(a1k[ui64])
    use(a100k[ui64])
    use(p1[ui64])
    use(p1k[ui64])
    use(p100k[ui64])
    use(s[i % 999])
    use(a1[i % 999])
    use(a1k[i % 999])
    use(a100k[i % 999])
    use(p1[i % 999])
    use(p1k[i % 999])
    use(p100k[i % 999])
    use(s[ui % 999])
    use(a1[ui % 999])
    use(a1k[ui % 999])
    use(a100k[ui % 999])
    use(p1[ui % 999])
    use(p1k[ui % 999])
    use(p100k[ui % 999])
    use(s[i % 1000])
    use(a1[i % 1000])
    use(a1k[i % 1000])
    use(a100k[i % 1000])
    use(p1[i % 1000])
    use(p1k[i % 1000])
    use(p100k[i % 1000])
    use(s[ui % 1000])
    use(a1[ui % 1000])
    use(a1k[ui % 1000])
    use(a100k[ui % 1000])
    use(p1[ui % 1000])
    use(p1k[ui % 1000])
    use(p100k[ui % 1000])
    use(s[i % 1001])
    use(a1[i % 1001])
    use(a1k[i % 1001])
    use(a100k[i % 1001])
    use(p1[i % 1001])
    use(p1k[i % 1001])
    use(p100k[i % 1001])
    use(s[ui % 1001])
    use(a1[ui % 1001])
    use(a1k[ui % 1001])
    use(a100k[ui % 1001])
    use(p1[ui % 1001])
    use(p1k[ui % 1001])
    use(p100k[ui % 1001])
    use(s[i & 999])
    use(a1[i & 999])
    use(a1k[i & 999])
    use(a100k[i & 999])
    use(p1[i & 999])
    use(p1k[i & 999])
    use(p100k[i & 999])
    use(s[ui & 999])
    use(a1[ui & 999])
    use(a1k[ui & 999])
    use(a100k[ui & 999])
    use(p1[ui & 999])
    use(p1k[ui & 999])
    use(p100k[ui & 999])
    use(s[i & 1000])
    use(a1[i & 1000])
    use(a1k[i & 1000])
    use(a100k[i & 1000])
    use(p1[i & 1000])
    use(p1k[i & 1000])
    use(p100k[i & 1000])
    use(s[ui & 1000])
    use(a1[ui & 1000])
    use(a1k[ui & 1000])
    use(a100k[ui & 1000])
    use(p1[ui & 1000])
    use(p1k[ui & 1000])
    use(p100k[ui & 1000])
    use(a1[i & ~(-1)])
    use(a1[i & ~0])
    use(a1[i & ~(-2)])
    use(a1[i & ~1])
    use(a1k[i & ~(-1)])
    use(a1k[i & ~0])
    use(a1k[i & ~(-2)])
    use(a1k[i & ~1])
    use(a1k[i8 & ~0])
    use(a1k[i8 & ~(-128)])
    use(a1k[ui8 & ~(1 as byte)])
    use(a1k[ui16 & ~(0xf000 as uint16)])
    use(a1k[ui16 & ~(0xff00 as uint16)])
    use(s[i32 >> 22])
    use(a1[i32 >> 22])
    use(a1k[i32 >> 22])
    use(a100k[i32 >> 22])
    use(p1[i32 >> 22])
    use(p1k[i32 >> 22])
    use(p100k[i32 >> 22])
    use(s[ui32 >> 22])
    use(a1[ui32 >> 22])
    use(a1k[ui32 >> 22])
    use(a100k[ui32 >> 22])
    use(p1[ui32 >> 22])
    use(p1k[ui32 >> 22])
    use(p100k[ui32 >> 22])
    use(s[i32 >> 23])
    use(a1[i32 >> 23])
    use(a1k[i32 >> 23])
    use(a100k[i32 >> 23])
    use(p1[i32 >> 23])
    use(p1k[i32 >> 23])
    use(p100k[i32 >> 23])
    use(s[ui32 >> 23])
    use(a1[ui32 >> 23])
    use(a1k[ui32 >> 23])
    use(a100k[ui32 >> 23])
    use(p1[ui32 >> 23])
    use(p1k[ui32 >> 23])
    use(p100k[ui32 >> 23])
    use(s[i / 1e6])
    use(a1[i / 1e6])
    use(a1k[i / 1e6])
    use(a100k[i / 1e6])
    use(p1[i / 1e6])
    use(p1k[i / 1e6])
    use(p100k[i / 1e6])
    use(s[ui / 1e6])
    use(a1[ui / 1e6])
    use(a1k[ui / 1e6])
    use(p1[ui / 1e6])
    use(p1k[ui / 1e6])
    use(s[i / 1e7])
    use(a1[i / 1e7])
    use(a1k[i / 1e7])
    use(a100k[i / 1e7])
    use(p1[i / 1e7])
    use(p1k[i / 1e7])
    use(p100k[i / 1e7])
    use(s[ui / 1e7])
    use(a1[ui / 1e7])
    use(p1[ui / 1e7])
}

let mutable sum: integer

function use(x: integer) {
    sum += x
}
