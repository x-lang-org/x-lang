// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 10253: cmd/7g: bad codegen, probably regopt related

// X 0.0.1 — test/fixedbugs/issue10253.x
module main

function main() {
    if not eq() {
        panic("wrong value")
    }
}

let text = "abc"

let s = &Str { text: text }

function eq() -> boolean {
    return text[0] == s.text[0]
}

struct Str {
    text: string,
}
