// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import flag
import fmt
import os
import runtime.pprof
import time

let output = flag::string_val("output", "", "pprof profile output file")

function main() {
    flag::parse()
    if *output == "" {
        fmt::fprintf(os::stderr, "usage: %s -output file.pprof\n", os::args[0])
        os::exit(2)
    }
    let (mutable f, mutable err) = os::create(*output)
    if err != nil {
        fmt::fprintln(os::stderr, err)
        os::exit(2)
    }
    defer f.close()
    {
        let mutable err_1 = pprof::start_cpu_profile(f)
        if err_1 != nil {
            fmt::fprintln(os::stderr, err_1)
            os::exit(2)
        }
    }
    defer pprof::stop_cpu_profile()
    let mutable start = time::now()
    while time::since(start) < time::SECOND {
    }
}
