// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/flag/example_func_test.go
module flag_test

import errors
import flag
import fmt
import net
import os

export function example_func() {
    let mutable fs = flag::new_flag_set("ExampleFunc", flag::CONTINUE_ON_ERROR)
    fs.set_output(os::stdout)
    let mutable ip: net::IP = nil
    fs.func("ip", "`IP address` to parse", function(s: string) -> Error {
        ip = net::parse_ip(s)
        if ip == nil {
            return errors::new("could not parse IP")
        }
        return nil
    })
    fs.parse(["-ip", "127.0.0.1"])
    fmt::printf("{ip: %v, loopback: %t}\n\n", ip, ip.is_loopback())
    fs.parse(["-ip", "256.0.0.1"])
    fmt::printf("{ip: %v, loopback: %t}\n\n", ip, ip.is_loopback())
}

export function example_bool_func() {
    let mutable fs = flag::new_flag_set("ExampleBoolFunc", flag::CONTINUE_ON_ERROR)
    fs.set_output(os::stdout)
    fs.bool_func("log", "logs a dummy message", function(s: string) -> Error {
        fmt::println("dummy message:", s)
        return nil
    })
    fs.parse(["-log"])
    fs.parse(["-log=0"])
}
