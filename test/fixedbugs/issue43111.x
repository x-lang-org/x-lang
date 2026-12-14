// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue43111.x
module main

let mutable ch: Channel<integer>

let mutable x: integer

function f() -> integer {
    ch.close()
    ch = nil
    return 0
}

function g() -> integer {
    ch = nil
    x = 0
    return 0
}

function main() {
    let nilch: Channel<integer> = nil
    let mutable v: integer = 0
    let mutable ok: boolean = false
    (_, _) = (v, ok)
    ch = Channel<integer>::new()
    wait race {
        ch.receive() => {
        }
        nilch.send(f()) => {
        }
    }
    ch = Channel<integer>::new()
    wait race {
        v = ch.receive() => {
        }
        nilch.send(f()) => {
        }
    }
    ch = Channel<integer>::new()
    wait race {
        let v = ch.receive() => {
            _ = v
        }
        nilch.send(f()) => {
        }
    }
    ch = Channel<integer>::new()
    wait race {
        (v, ok) = ch.receive() => {
        }
        nilch.send(f()) => {
        }
    }
    ch = Channel<integer>::new()
    wait race {
        let (v, ok) = ch.receive() => {
            (_, _) = (v, ok)
        }
        nilch.send(f()) => {
        }
    }
    let ch1 = Channel<integer>::new(1)
    ch = ch1
    x = 42
    wait race {
        ch.send(x) => {
        }
        nilch.send(g()) => {
        }
    }
    {
        let got = ch1.receive()
        if got != 42 {
            panic(got)
        }
    }
}
