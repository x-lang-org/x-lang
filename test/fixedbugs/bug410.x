// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Used to run 6g out of registers.  Issue 2669.

// X 0.0.1 — test/fixedbugs/bug410.x
module p

struct Y {
    num: integer,
}

function zzz() {
    let k = ([byte])::with_length(10)
    let arr = ([&Y])::with_length(0)
    for s in 0..<arr.length() {
        let mutable x = ([byte])::with_length(10)
        {
            let mutable i = 0
            while i < 100 {
                x[i] ^= k[i - arr[s].num % 3]
                i += 1
            }
        }
    }
}
