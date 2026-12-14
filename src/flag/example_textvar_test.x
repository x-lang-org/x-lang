// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/flag/example_textvar_test.go
module flag_test

import flag
import fmt
import net
import os

export function example_text_var() {
    let mutable fs = flag::new_flag_set("ExampleTextVar", flag::CONTINUE_ON_ERROR)
    fs.set_output(os::stdout)
    let mutable ip: net::IP = nil
    fs.text_var(&ip, "ip", net::i_pv4(192, 168, 0, 100), "`IP address` to parse")
    fs.parse(["-ip", "127.0.0.1"])
    fmt::printf("{ip: %v}\n\n", ip)
    ip = nil
    fs.parse(["-ip", "256.0.0.1"])
    fmt::printf("{ip: %v}\n\n", ip)
}
