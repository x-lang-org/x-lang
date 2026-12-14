// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug311.x
module main

function main() {
    let mutable m = ({string: [byte; 1000]})::new()
    m["hi"] = ([byte; 1000]) { 1 }
    let v = m["hi"]
    for (k, vv) in m {
        if k != "hi" or v[..] as string != vv[..] as string {
            panic("bad iter")
        }
    }
}
