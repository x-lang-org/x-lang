// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue83036.x
module main

import fmt

let mutable seen: [boolean]

let mutable calls: integer

let mutable sink: () -> unit

//x:noinline
function wait(refusing: boolean) -> boolean {
    seen = seen.appending(refusing)
    return true
}

//x:noinline
function probe() -> boolean {
    calls += 1
    return calls >= 3
}

function note() {
    if sink != nil {
        sink()
    }
}

function loop_count(first: boolean) {
    let mutable refusing = false
    {
        let mutable w = not first
        loop {
            if w and not wait(refusing) {
                note()
                return
            }
            if probe() {
                return
            }
            refusing = true
            w = true
        }
    }
}

function main() {
    for first in [false, true] {
        seen = nil
        calls = 0
        loop_count(first)
        let mutable want = "[false true true]"
        if first {
            want = "[true true]"
        }
        {
            let got = fmt::sprint(seen)
            if got != want {
                panic(fmt::sprintf("first=%v: got %s, want %s", first, got, want))
            }
        }
    }
}
