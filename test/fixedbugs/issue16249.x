// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Liveness calculations were wrong for a result parameter pushed onto
// the heap in a function that used defer.  Program would crash with
//     runtime: bad pointer in frame main.A at 0xc4201e6838: 0x1

// X 0.0.1 — test/fixedbugs/issue16249.x
module main

import errors

let mutable sink: any

//x:noinline
function f(err: &Error) {
    if err != nil {
        sink = err
    }
}

//x:noinline
export function a(n: int64, m: int64) -> (int64, Error) {
    let mutable res: int64 = 0
    let mutable err: Error = nil
    defer f(&err)
    if n < 0 {
        err = errors::new("No negative")
        return (res, err)
    }
    if n <= 1 {
        res = n
        return (res, err)
    }
    res = b(m)
    (res, err) = a(n - 1, m)
    res += 1
    return (res, err)
}

// b does a little bit of recursion dribbling not-zero onto the stack.
//x:noinline
export function b(n: int64) -> int64 {
    if n <= 1 {
        return n
    }
    return 1 + b(n - 1)
}

function main() {
    let (mutable x, mutable e) = a(0, 0)
    {
        let mutable j = 0
        while j < 4 {
            {
                let mutable i = 0
                while i < 1000 {
                    (x, e) = a(i as int64, j as int64)
                    i += 1
                }
            }
            j += 1
        }
    }
    (_, _) = (x, e)
}
