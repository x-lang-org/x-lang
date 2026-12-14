// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test the semantics of the select statement
// for basic empty/non-empty cases.

// X 0.0.1 — test/chan/select3.x
module main

import time

const ALWAYS = "function did not"

const NEVER = "function did"

function unreachable() {
    panic("control flow shouldn't reach here")
}

// Calls f and verifies that f always/never panics depending on signal.
function test_panic(signal: string, f: () -> unit) {
    defer function() {
        let mutable s = NEVER
        if recover() != nil {
            s = ALWAYS
        }
        if s != signal {
            panic(signal + " panic")
        }
    }()
    f()
}

// Calls f and empirically verifies that f always/never blocks depending on signal.
function test_block(signal: string, f: () -> unit) {
    let c = Channel<string>::new()
    concurrently { function() {
        f()
        c.send(NEVER)
    }() }
    concurrently { function() {
        if signal == NEVER {
            time::sleep(10 * time::SECOND)
        } else {
            time::sleep(10 * time::MILLISECOND)
        }
        c.send(ALWAYS)
    }() }
    if c.receive() != signal {
        panic(signal + " block")
    }
}

function main() {
    const ASYNC = 1
    let nilch: Channel<integer> = nil
    let closedch = Channel<integer>::new()
    closedch.close()
    test_block(ALWAYS, function() {
        nilch.send(7)
    })
    test_block(ALWAYS, function() {
        nilch.receive()
    })
    test_panic(NEVER, function() {
        wait race {
            nilch.send(7) => {
                unreachable()
            }
            _ => {
            }
        }
    })
    test_panic(NEVER, function() {
        wait race {
            nilch.receive() => {
                unreachable()
            }
            _ => {
            }
        }
    })
    test_block(NEVER, function() {
        let ch = Channel<integer>::new(ASYNC)
        ch.send(7)
    })
    test_block(NEVER, function() {
        {
            let mutable i = 0
            while i < 10 {
                if closedch.receive() != 0 {
                    panic("expected zero value when reading from closed channel")
                }
                {
                    let (x, ok) = closedch.receive()
                    if x != 0 or ok {
                        println("closedch:", x, ok)
                        panic("expected 0, false from closed channel")
                    }
                }
                i += 1
            }
        }
    })
    test_panic(ALWAYS, function() {
        closedch.send(7)
    })
    test_block(ALWAYS, function() {
        let ch = Channel<integer>::new()
        ch.receive()
    })
    test_block(ALWAYS, function() {
        wait race {
        }
    })
    test_block(ALWAYS, function() {
        wait race {
            nilch.receive() => {
                unreachable()
            }
        }
    })
    test_block(ALWAYS, function() {
        wait race {
            nilch.send(7) => {
                unreachable()
            }
        }
    })
    test_block(ALWAYS, function() {
        wait race {
            nilch.receive() => {
                unreachable()
            }
            nilch.send(7) => {
                unreachable()
            }
        }
    })
    test_block(ALWAYS, function() {
        let ch = Channel<integer>::new()
        wait race {
            ch.receive() => {
                unreachable()
            }
        }
    })
    test_block(NEVER, function() {
        wait race {
            _ => {
            }
        }
    })
    test_block(NEVER, function() {
        wait race {
            nilch.receive() => {
                unreachable()
            }
            _ => {
            }
        }
    })
    test_block(NEVER, function() {
        wait race {
            nilch.send(7) => {
                unreachable()
            }
            _ => {
            }
        }
    })
    test_block(NEVER, function() {
        let ch = Channel<integer>::new(ASYNC)
        wait race {
            ch.send(7) => {
            }
            _ => {
                unreachable()
            }
        }
    })
    test_block(NEVER, function() {
        let ch = Channel<integer>::new(ASYNC)
        ch.send(7)
        wait race {
            ch.receive() => {
            }
            _ => {
                unreachable()
            }
        }
    })
    test_block(NEVER, function() {
        wait race {
            closedch.receive() => {
            }
        }
    })
    test_block(NEVER, function() {
        wait race {
            let x = closedch.receive() => {
                _ = x
            }
        }
    })
    test_block(NEVER, function() {
        wait race {
            let (x, ok) = closedch.receive() => {
                (_, _) = (x, ok)
            }
        }
    })
    test_panic(ALWAYS, function() {
        wait race {
            closedch.send(7) => {
            }
        }
    })
    test_block(ALWAYS, function() {
        let c = Channel<integer>::new()
        wait race {
            c.send(1) => {
            }
            c.receive() => {
            }
        }
    })
}
