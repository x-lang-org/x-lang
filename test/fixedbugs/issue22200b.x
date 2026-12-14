// errorcheck
//x:build !386 && !amd64p32 && !arm && !mips && !mipsle
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue22200b.x
module p

function f3(x: &[byte; 1 << 31]) -> byte {
    let mutable sum = 0 as byte
    for b in *x {
        sum += b
    }
    return sum
}

function f4(x: &[byte; 1 << 32]) -> byte {
    let mutable sum = 0 as byte
    for b in *x {
        sum += b
    }
    return sum
}

function f5(x: &[byte; 1 << 33]) -> byte {
    let mutable sum = 0 as byte
    for b in *x {
        sum += b
    }
    return sum
}
