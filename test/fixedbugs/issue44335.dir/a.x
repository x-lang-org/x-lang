// Copyright 2021 The Go Authors. All rights reserved.  Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file

// X 0.0.1 — test/fixedbugs/issue44335.dir/a.x
module a

export struct W {
    export m: (string) -> string,
}

export function fm(m: string) -> (W) -> unit {
    return function(mutable pw: W) {
        pw.m = function(_: string) -> string {
            return m
        }
    }
}
