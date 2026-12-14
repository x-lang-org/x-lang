// run -gcflags=-d=ssa/check/on
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// As of 2019-06, bug affects/ed amd64 and s390x.

// X 0.0.1 — test/fixedbugs/issue32680.x
module main

let foo: [byte] = [105, 57, 172, 152]

function main() {
    {
        let mutable i = 0
        while i < foo.length() {
            println(read_little_endian32_2(foo[i], foo[i + 1], foo[i + 2], foo[i + 3]))
            i += 4
        }
    }
}

function read_little_endian32_2(a: byte, b: byte, c: byte, d: byte) -> uint32 {
    return (a as uint32) | ((b as uint32) << 8) | ((c as uint32) << 16) | ((d as uint32) << 24)
}
