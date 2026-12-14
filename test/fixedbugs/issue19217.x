// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19217.x
module foo

import encoding.binary

export struct DbBuilder {
    arr: [integer],
}

export function (mutable bld: &DbBuilder).finish() -> Error {
    defer bld.finish()
    let hash: [byte] = nil
    for ixw in bld.arr {
        loop {
            if ixw != 0 {
                panic("ixw != 0")
            }
            ixw -= 1
            label 'insert_one:
            loop {
                {
                    let mutable i = 0
                    while i < 1 {
                        if binary::little_endian.uint16(hash[i..]) == 0 {
                            break 'insert_one
                        }
                        i += 1
                    }
                }
            }
        }
    }
    return nil
}
