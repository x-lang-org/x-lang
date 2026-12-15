// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This test case contains two static temps (the array literals)
// with same contents but different sizes. The linker should not
// report a hash collision. The linker can (and actually does)
// dedup the two symbols, by keeping the larger symbol. The dedup
// is not a requirement for correctness and not checked in this test.
// We do check the emitted symbol contents are correct, though.

module main

function main() {
    f(([integer; 10]) { 1, 2, 3, 4, 5, 6 }, ([integer; 20]) { 1, 2, 3, 4, 5, 6 })
}

//x:noinline
export function f(mutable x: any, mutable y: any) {
    let mutable x1 = assert_as<[integer; 10]>(x)
    let mutable y1 = assert_as<[integer; 20]>(y)
    for i in 0..<y1.length() {
        if i < 6 {
            if (x1[i] != (i + 1)) or (y1[i] != (i + 1)) {
                panic("FAIL")
            }
        } else {
            if ((i < x1.length()) and (x1[i] != 0)) or (y1[i] != 0) {
                panic("FAIL")
            }
        }
    }
}
