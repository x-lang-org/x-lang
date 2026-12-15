// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import os

function main() {
    if os::args.length() != 2 {
        fatal("usage: callback testname")
    }
    when os::args[1] is {
        _ => {
            fatal("unknown test %q", os::args[1])
        }
        "Call" => {
            test_call()
        }
        "Callback" => {
            test_callback()
        }
    }
    println("OK")
}

function fatal(mutable f: string, mutable args: [any]...) {
    fmt::fprintln(os::stderr, fmt::sprintf(f, args...))
    os::exit(1)
}

export struct GoCallback {
}

export function (mutable p: &GoCallback).run() -> string {
    return "GoCallback.Run"
}

function test_call() {
    let mutable c = new_caller()
    let mutable cb = new_callback()
    c.set_callback(cb)
    let mutable s = c.call()
    if s != "Callback::run" {
        fatal("unexpected string from Call: %q", s)
    }
    c.del_callback()
}

function test_callback() {
    let mutable c = new_caller()
    let mutable cb = new_director_callback(&GoCallback {})
    c.set_callback(cb)
    let mutable s = c.call()
    if s != "GoCallback.Run" {
        fatal("unexpected string from Call with callback: %q", s)
    }
    c.del_callback()
    delete_director_callback(cb)
}
