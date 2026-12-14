// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue48033.x
module main

import fmt
import strings

struct App {
    export name: string,
}

function bug() -> () -> unit {
    return function() {
        if true {
            return
        }
        let xx: [App] = []
        let mutable gapp = App {}
        for app in xx {
            if strings::to_upper("") == app.name {
                fmt::printf("%v\n", app)
                gapp = app
            }
        }
        fmt::println(gapp)
    }
}

function main() {
    bug()
}
