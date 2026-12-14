// asmcheck
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/issue77375.x
module codegen

export function range(n: integer) -> [integer] {
    let mutable m = ([integer])::with_length(n)
    {
        let mutable i = 0
        while i < n {
            m[i] = i
            i += 1
        }
    }
    for i in 0..<n {
        m[i] = i
    }
    for i in 0..<m.length() {
        m[i] = i
    }
    for i in 0..<m.length() {
        m[i] = i
    }
    return m
}

export function f(size: integer) {
    range(size)
}

function main() {
    f(-1)
}
