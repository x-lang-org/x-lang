// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test channel operations that test for blocking.
// Use several sizes and types of operands.

// X 0.0.1 — test/chan/nonblock.x
module main

import runtime
import time

function i32receiver(c: Channel<int32>, strobe: Channel<boolean>) {
    if c.receive() != 123 {
        panic("i32 value")
    }
    strobe.send(true)
}

function i32sender(c: Channel<int32>, strobe: Channel<boolean>) {
    c.send(234)
    strobe.send(true)
}

function i64receiver(c: Channel<int64>, strobe: Channel<boolean>) {
    if c.receive() != 123456 {
        panic("i64 value")
    }
    strobe.send(true)
}

function i64sender(c: Channel<int64>, strobe: Channel<boolean>) {
    c.send(234567)
    strobe.send(true)
}

function breceiver(c: Channel<boolean>, strobe: Channel<boolean>) {
    if not (c.receive()) {
        panic("b value")
    }
    strobe.send(true)
}

function bsender(c: Channel<boolean>, strobe: Channel<boolean>) {
    c.send(true)
    strobe.send(true)
}

function sreceiver(c: Channel<string>, strobe: Channel<boolean>) {
    if c.receive() != "hello" {
        panic("s value")
    }
    strobe.send(true)
}

function ssender(c: Channel<string>, strobe: Channel<boolean>) {
    c.send("hello again")
    strobe.send(true)
}

let ticker = time::tick(10 * 1000)

function sleep() {
    ticker.receive()
    ticker.receive()
    runtime::gosched()
    runtime::gosched()
    runtime::gosched()
}

const MAX_TRIES = 10000

function main() {
    let mutable i32: int32 = 0
    let mutable i64: int64 = 0
    let mutable b: boolean = false
    let mutable s: string = ""
    let sync = Channel<boolean>::new()
    {
        let mutable buffer = 0
        while buffer < 2 {
            let c32 = Channel<int32>::new(buffer)
            let c64 = Channel<int64>::new(buffer)
            let cb = Channel<boolean>::new(buffer)
            let cs = Channel<string>::new(buffer)
            wait race {
                i32 = c32.receive() => {
                    panic("blocked i32sender")
                }
                _ => {
                }
            }
            wait race {
                i64 = c64.receive() => {
                    panic("blocked i64sender")
                }
                _ => {
                }
            }
            wait race {
                b = cb.receive() => {
                    panic("blocked bsender")
                }
                _ => {
                }
            }
            wait race {
                s = cs.receive() => {
                    panic("blocked ssender")
                }
                _ => {
                }
            }
            concurrently { i32receiver(c32, sync) }
            let mutable try = 0
            label 'send32:
            loop {
                wait race {
                    c32.send(123) => {
                        break 'send32
                    }
                    _ => {
                        try += 1
                        if try > MAX_TRIES {
                            println("i32receiver buffer=", buffer)
                            panic("fail")
                        }
                        sleep()
                    }
                }
            }
            sync.receive()
            concurrently { i32sender(c32, sync) }
            if buffer > 0 {
                sync.receive()
            }
            try = 0
            label 'recv32:
            loop {
                wait race {
                    i32 = c32.receive() => {
                        break 'recv32
                    }
                    _ => {
                        try += 1
                        if try > MAX_TRIES {
                            println("i32sender buffer=", buffer)
                            panic("fail")
                        }
                        sleep()
                    }
                }
            }
            if i32 != 234 {
                panic("i32sender value")
            }
            if buffer == 0 {
                sync.receive()
            }
            concurrently { i64receiver(c64, sync) }
            try = 0
            label 'send64:
            loop {
                wait race {
                    c64.send(123456) => {
                        break 'send64
                    }
                    _ => {
                        try += 1
                        if try > MAX_TRIES {
                            panic("i64receiver")
                        }
                        sleep()
                    }
                }
            }
            sync.receive()
            concurrently { i64sender(c64, sync) }
            if buffer > 0 {
                sync.receive()
            }
            try = 0
            label 'recv64:
            loop {
                wait race {
                    i64 = c64.receive() => {
                        break 'recv64
                    }
                    _ => {
                        try += 1
                        if try > MAX_TRIES {
                            panic("i64sender")
                        }
                        sleep()
                    }
                }
            }
            if i64 != 234567 {
                panic("i64sender value")
            }
            if buffer == 0 {
                sync.receive()
            }
            concurrently { breceiver(cb, sync) }
            try = 0
            label 'send_bool:
            loop {
                wait race {
                    cb.send(true) => {
                        break 'send_bool
                    }
                    _ => {
                        try += 1
                        if try > MAX_TRIES {
                            panic("breceiver")
                        }
                        sleep()
                    }
                }
            }
            sync.receive()
            concurrently { bsender(cb, sync) }
            if buffer > 0 {
                sync.receive()
            }
            try = 0
            label 'recv_bool:
            loop {
                wait race {
                    b = cb.receive() => {
                        break 'recv_bool
                    }
                    _ => {
                        try += 1
                        if try > MAX_TRIES {
                            panic("bsender")
                        }
                        sleep()
                    }
                }
            }
            if not b {
                panic("bsender value")
            }
            if buffer == 0 {
                sync.receive()
            }
            concurrently { sreceiver(cs, sync) }
            try = 0
            label 'send_string:
            loop {
                wait race {
                    cs.send("hello") => {
                        break 'send_string
                    }
                    _ => {
                        try += 1
                        if try > MAX_TRIES {
                            panic("sreceiver")
                        }
                        sleep()
                    }
                }
            }
            sync.receive()
            concurrently { ssender(cs, sync) }
            if buffer > 0 {
                sync.receive()
            }
            try = 0
            label 'recv_string:
            loop {
                wait race {
                    s = cs.receive() => {
                        break 'recv_string
                    }
                    _ => {
                        try += 1
                        if try > MAX_TRIES {
                            panic("ssender")
                        }
                        sleep()
                    }
                }
            }
            if s != "hello again" {
                panic("ssender value")
            }
            if buffer == 0 {
                sync.receive()
            }
            buffer += 1
        }
    }
}
