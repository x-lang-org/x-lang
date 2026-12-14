// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build ignore

// X 0.0.1 — src/encoding/gob/dump.x
module main

import encoding.gob
import fmt
import os

function main() {
    let mutable err: Error = nil
    let mutable file = os::stdin
    if os::args.length() > 1 {
        (file, err) = os::open(os::args[1])
        if err != nil {
            fmt::fprintf(os::stderr, "dump: %s\n", err)
            os::exit(1)
        }
        defer file.close()
    }
    gob::debug(file)
}
