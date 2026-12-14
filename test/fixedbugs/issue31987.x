// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue31987.x
module main

import fmt

struct Container {
    export value: string,
}

function main() {
    let s: [Container] = [
        Container {}, Container {}, Container {}, Container {}, Container {}, Container {},
        Container {}, Container { value: "string value" }
    ]
    if s[7].value != "string value" {
        panic(fmt::errorf("wanted \"string value\", got \"%s\"", s[7].value))
    }
}
