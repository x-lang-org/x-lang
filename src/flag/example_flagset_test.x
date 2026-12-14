// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/flag/example_flagset_test.go
module flag_test

import flag
import fmt
import time

export function example_flag_set() {
    let start = function(args: [string]) {
        let mutable fs = flag::new_flag_set("start", flag::CONTINUE_ON_ERROR)
        let addr = fs.string("addr", ":8080", "`address` to listen on")
        {
            let err = fs.parse(args)
            if err != nil {
                fmt::printf("error: %s", err)
                return
            }
        }
        fmt::printf("starting server on %s\n", *addr)
    }
    let stop = function(args: [string]) {
        let mutable fs = flag::new_flag_set("stop", flag::CONTINUE_ON_ERROR)
        let timeout = fs.duration("timeout", time::SECOND, "stop timeout duration")
        {
            let err = fs.parse(args)
            if err != nil {
                fmt::printf("error: %s", err)
                return
            }
        }
        fmt::printf("stopping server (timeout=%v)\n", *timeout)
    }
    let main = function(args: [string]) {
        let sub_args = args[2..]
        when args[1] is {
            "start" => {
                start(sub_args)
            }
            "stop" => {
                stop(sub_args)
            }
            _ => {
                fmt::printf("error: unknown command - %q\n", args[1])
            }
        }
    }
    main(["httpd", "start", "-addr", ":9999"])
    main(["httpd", "stop"])
    main(["http", "start", "-log-level", "verbose"])
}
