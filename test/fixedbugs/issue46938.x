// run -gcflags="-d=checkptr"
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue46938.x
module main

import strings
import unsafe

function main() {
    defer function() {
        let err = recover()
        if err == nil {
            panic("expected panic")
        }
        {
            let got = (assert_as<Error>(err)).error()
            if not strings::contains(got, "slice bounds out of range") {
                panic("expected panic slice out of bound, got " + got)
            }
        }
    }()
    let mutable s = ([int64])::with_length(100)
    let p = (&s[0]) as unsafe::Pointer
    let n = 1000
    _ = (p as &[int64; 10])[..<n].clip()
}
