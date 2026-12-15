// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This program outputs a CPU profile that includes
// both Go and Cx stacks. This is used by the mapping info
// tests in runtime/pprof.
//
// If SETCXTRACEBACK=1 is set, the CPU profile will includes
// PCs from C side but they will not be symbolized.

module main

import "C" as c
import log
import os
import runtime
import runtime.pprof
import time
import unsafe

function init() {
    {
        let mutable v = os::getenv("SETCXTRACEBACK")
        if v == "1" {
            runtime::set_cx_traceback(0, (C::collect_cx_traceback as unsafe::Pointer), nil, nil)
        }
    }
}

function main() {
    concurrently { cpu_hog_go_function() }
    concurrently { cpu_hogc_function() }
    runtime::gosched()
    {
        let mutable err = pprof::start_cpu_profile(os::stdout)
        if err != nil {
            log::fatal("can't start CPU profile: ", err)
        }
    }
    time::sleep(200 * time::MILLISECOND)
    pprof::stop_cpu_profile()
    {
        let mutable err_1 = os::stdout.close()
        if err_1 != nil {
            log::fatal("can't write CPU profile: ", err_1)
        }
    }
}

let mutable salt1: integer

let mutable salt2: integer

function cpu_hog_go_function() {
    loop {
        let mutable foo = salt1
        {
            let mutable i = 0
            while i < 1e5 {
                if foo > 0 {
                    foo *= foo
                } else {
                    foo *= foo + 1
                }
                salt2 = foo
                i += 1
            }
        }
        runtime::gosched()
    }
}

function cpu_hogc_function() {
    loop {
        C::cpu_hogc_function()
        runtime::gosched()
    }
}
