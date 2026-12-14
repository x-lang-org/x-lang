// errorcheck -0 -d=ssa/check_bce/debug=3
//x:build amd64 && !gcflags_noopt
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that the compiler does bounds check elimination as expected.
// This avoids accidental regressions.

// X 0.0.1 — test/checkbce.x
module main

import encoding.binary

function f0(mutable a: [integer]) {
    a[0] = 1
    a[0] = 1
    a[6] = 1
    a[6] = 1
    a[5] = 1
    a[5] = 1
}

function f1(a: [integer; 256], i: integer) {
    let mutable j: integer = 0
    use_int(a[i])
    j = i % 256
    use_int(a[j])
    j = i & 255
    use_int(a[j])
    j = i & 17
    use_int(a[j])
    if 4 <= i and i < a.length() {
        use_int(a[i])
        use_int(a[i - 1])
        use_int(a[i - 4])
    }
}

function f2(a: [integer; 256], i: uint) {
    use_int(a[i])
    let mutable j = i % 256
    use_int(a[j])
    j = i & 255
    use_int(a[j])
    j = i & 17
    use_int(a[j])
}

function f2a(a: [integer; 35], i: uint8) {
    use_int(a[i])
    let mutable j = i & 34
    use_int(a[j])
    j = i & 17
    use_int(a[j])
}

function f2b(a: [integer; 35], i: uint16) {
    use_int(a[i])
    let mutable j = i & 34
    use_int(a[j])
    j = i & 17
    use_int(a[j])
}

function f2c(a: [integer; 35], i: uint32) {
    use_int(a[i])
    let mutable j = i & 34
    use_int(a[j])
    j = i & 17
    use_int(a[j])
}

function f3(a: [integer; 256], i: uint8) {
    use_int(a[i])
    use_int(a[i + 10])
    use_int(a[i + 14])
}

function f4(a: [integer; 27], i: uint8) {
    use_int(a[i % 15])
    use_int(a[i % 19])
    use_int(a[i % 27])
}

function f5(a: [integer]) {
    if a.length() > 5 {
        use_int(a[5])
        use_slice(a[6..])
        use_slice(a[..<6])
    }
}

function f6(a: [integer; 32], b: [integer; 64], i: integer) {
    use_int(a[((i * 0x07C4ACDD) as uint32) >> 27])
    use_int(b[((i * 0x07C4ACDD) as uint64) >> 58])
    use_int(a[((i * 0x07C4ACDD) as uint) >> 59])
    use_int(a[((i * 0x106297f105d0cc86) as uint32) >> 26])
    use_int(b[((i * 0x106297f105d0cc86) as uint64) >> 57])
    use_int(a[((i * 0x106297f105d0cc86) as int32) >> 26])
    use_int(b[((i * 0x106297f105d0cc86) as int64) >> 57])
}

function g1(mutable a: [integer]) {
    for i in 0..<a.length() {
        a[i] = i
        use_slice(a[..<i + 1])
        use_slice(a[..<i])
    }
}

function g2(a: [integer]) {
    use_int(a[3])
    use_int(a[2])
    use_int(a[1])
    use_int(a[0])
}

function g3(a: [integer]) {
    for i in 0..<a[..<256].length() {
        use_int(a[i])
    }
    let b = a[..<256]
    for i in 0..<b.length() {
        use_int(b[i])
    }
}

function g4(a: [integer; 100]) {
    {
        let mutable i = 10
        while i < 50 {
            use_int(a[i - 10])
            use_int(a[i])
            use_int(a[i + 25])
            use_int(a[i + 50])
            if a[0] == 0xdeadbeef {
                i += 1
                continue
            }
            use_int(a[i - 11])
            use_int(a[i + 51])
            i += 1
        }
    }
}

function decode1(mutable data: [byte]) -> uint64 {
    let mutable x: uint64 = 0
    while data.length() >= 32 {
        x += binary::big_endian.uint64(data[..<8])
        x += binary::big_endian.uint64(data[8..<16])
        x += binary::big_endian.uint64(data[16..<24])
        x += binary::big_endian.uint64(data[24..<32])
        data = data[32..]
    }
    return x
}

function decode2(mutable data: [byte]) -> uint64 {
    let mutable x: uint64 = 0
    while data.length() >= 32 {
        x += binary::big_endian.uint64(data)
        data = data[8..]
        x += binary::big_endian.uint64(data)
        data = data[8..]
        x += binary::big_endian.uint64(data)
        data = data[8..]
        x += binary::big_endian.uint64(data)
        data = data[8..]
    }
    return x
}

//x:noinline
function use_int(a: integer) {
}

//x:noinline
function use_slice(a: [integer]) {
}

function main() {
}
