// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore

// Translated from go1.27.5 src/encoding/gob/dump.go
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
