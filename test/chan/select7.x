// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test select when discarding a value.

// X 0.0.1 — test/chan/select7.x
module main

import runtime

function recv1(c: Channel<integer>) {
    c.receive()
}

function recv2(c: Channel<integer>) {
    wait race {
        c.receive() => {
        }
    }
}

function recv3(c: Channel<integer>) {
    let c2 = Channel<integer>::new()
    wait race {
        c.receive() => {
        }
        c2.receive() => {
        }
    }
}

function send1(recv: (Channel<integer>) -> unit) {
    let c = Channel<integer>::new()
    concurrently { recv(c) }
    runtime::gosched()
    c.send(1)
}

function send2(recv: (Channel<integer>) -> unit) {
    let c = Channel<integer>::new()
    concurrently { recv(c) }
    runtime::gosched()
    wait race {
        c.send(1) => {
        }
    }
}

function send3(recv: (Channel<integer>) -> unit) {
    let c = Channel<integer>::new()
    concurrently { recv(c) }
    runtime::gosched()
    let c2 = Channel<integer>::new()
    wait race {
        c.send(1) => {
        }
        c2.send(1) => {
        }
    }
}

function main() {
    send1(recv1)
    send2(recv1)
    send3(recv1)
    send1(recv2)
    send2(recv2)
    send3(recv2)
    send1(recv3)
    send2(recv3)
    send3(recv3)
}
