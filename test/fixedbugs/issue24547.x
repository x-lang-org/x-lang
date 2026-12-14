// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// When computing method sets with shadowed methods, make sure we
// compute whether a method promotion involved a pointer traversal
// based on the promoted method, not the shadowed method.

// X 0.0.1 — test/fixedbugs/issue24547.x
module main

import bytes
import fmt

struct Mystruct {
    f: integer,
}

export function (t: Mystruct).string() -> string {
    return "FAIL"
}

function main() {
    struct Deep {
        mystruct: Mystruct,
    }
    let mutable s = struct { deep: Deep, export buffer: &bytes::Buffer } { deep: Deep {}, buffer: bytes::new_buffer_string("ok") }
    {
        let got = s.buffer.string()
        if got != "ok" {
            panic(got)
        }
    }
    let i: fmt::Stringer = s
    {
        let got = i.string()
        if got != "ok" {
            panic(got)
        }
    }
}
