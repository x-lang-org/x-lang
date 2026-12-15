// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import plugin

function init() {
    let (_, mutable err) = plugin::open("issue75102.so")
    if err == nil {
        panic("unexpected success to open a different version plugin")
    }
}

function main() {
    fmt::println("done")
}
