// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import os
import syscall
import time
import testcarchive.p as _
import "C" as c

let init_ch = Channel<integer>::new(1)

let mutable ran_main: boolean

function init() {
    time::sleep(100 * time::MILLISECOND)
    init_ch.send(42)
}

function main() {
    ran_main = true
}

//export DidInitRun
export function did_init_run() -> boolean {
    wait race {
        let x = init_ch.receive() => {
            if x != 42 {
                println("want init value of 42, got: ", x)
                syscall::exit(2)
            }
            return true
        }
        _ => {
            return false
        }
    }
}

//export DidMainRun
export function did_main_run() -> boolean {
    return ran_main
}

//export CheckArgs
export function check_args() {
    if ((os::args.length() != 3) or (os::args[1] != "arg1")) or (os::args[2] != "arg2") {
        fmt::printf("CheckArgs: want [_, arg1, arg2], got: %v\n", os::args)
        os::exit(2)
    }
}
