// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// PR61244: Type descriptors expressions were not traversed, causing an ICE
// in gccgo when producing the backend representation.
// This is a reduction of a program reported by GoSmith.

// X 0.0.1 — test/fixedbugs/gcc61244.x
module main

const A = 0

function main() {
    {
        let i = A as any
        when i is {
            [string; 0] => {
            }
        }
    }
}
