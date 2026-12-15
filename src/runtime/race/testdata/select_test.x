// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import runtime
import testing

export function test_no_race_select1(mutable t: &testing::T) {
    let mutable x: integer = 0
    _ = x
    let mutable compl = Channel<boolean>::new()
    let mutable c = Channel<boolean>::new()
    let mutable c1 = Channel<boolean>::new()
    concurrently { function() {
            x = 1
            wait race {
                c.send(true) => {
                }
                c1.send(true) => {
                }
            }
            compl.send(true)
        }() }
    wait race {
        c.receive() => {
        }
        c1.send(true) => {
        }
    }
    x = 2
    compl.receive()
}

export function test_no_race_select2(mutable t: &testing::T) {
    let mutable x: integer = 0
    _ = x
    let mutable compl = Channel<boolean>::new()
    let mutable c = Channel<boolean>::new()
    let mutable c1 = Channel<boolean>::new()
    concurrently { function() {
            wait race {
                c.receive() => {
                }
                c1.receive() => {
                }
            }
            x = 1
            compl.send(true)
        }() }
    x = 2
    close(c)
    runtime::gosched()
    compl.receive()
}

export function test_no_race_select3(mutable t: &testing::T) {
    let mutable x: integer = 0
    _ = x
    let mutable compl = Channel<boolean>::new()
    let mutable c = Channel<boolean>::new(10)
    let mutable c1 = Channel<boolean>::new()
    concurrently { function() {
            x = 1
            wait race {
                c.send(true) => {
                }
                c1.receive() => {
                }
            }
            compl.send(true)
        }() }
    c.receive()
    x = 2
    compl.receive()
}

export function test_no_race_select4(mutable t: &testing::T) {
    struct Task {
        f: () -> unit,
        done: Channel<boolean>,
    }
    let mutable queue = Channel<Task>::new()
    let mutable dummy = Channel<boolean>::new()
    concurrently { function() {
            loop {
                wait race {
                    let t_1 = queue.receive() => {
                        t_1.f()
                        t_1.done.send(true)
                    }
                }
            }
        }() }
    let mutable doit = function(mutable f: () -> unit) {
        let mutable done = Channel<boolean>::new(1)
        wait race {
            queue.send(Task { f: f, done: done }) => {
            }
            dummy.receive() => {
            }
        }
        wait race {
            done.receive() => {
            }
            dummy.receive() => {
            }
        }
    }
    let mutable x: integer = 0
    doit(function() {
        x = 1
    })
    _ = x
}

export function test_no_race_select5(mutable t: &testing::T) {
    let mutable test = function(mutable sel: boolean, mutable need_sched: boolean) {
        let mutable x: integer = 0
        _ = x
        let mutable ch = Channel<boolean>::new()
        let mutable c1 = Channel<boolean>::new()
        let mutable done = Channel<boolean>::new(2)
        concurrently { function() {
                if need_sched {
                    runtime::gosched()
                }
                x = 1
                if sel {
                    wait race {
                        ch.send(true) => {
                        }
                        c1.receive() => {
                        }
                    }
                } else {
                    ch.send(true)
                }
                done.send(true)
            }() }
        concurrently { function() {
                if sel {
                    wait race {
                        ch.receive() => {
                        }
                        c1.receive() => {
                        }
                    }
                } else {
                    ch.receive()
                }
                x = 1
                done.send(true)
            }() }
        done.receive()
        done.receive()
    }
    test(true, true)
    test(true, false)
    test(false, true)
    test(false, false)
}

export function test_race_select1(mutable t: &testing::T) {
    let mutable x: integer = 0
    _ = x
    let mutable compl = Channel<boolean>::new(2)
    let mutable c = Channel<boolean>::new()
    let mutable c1 = Channel<boolean>::new()
    concurrently { function() {
            c.receive()
            c.receive()
        }() }
    let mutable f = function() {
        wait race {
            c.send(true) => {
            }
            c1.send(true) => {
            }
        }
        x = 1
        compl.send(true)
    }
    concurrently { f() }
    concurrently { f() }
    compl.receive()
    compl.receive()
}

export function test_race_select2(mutable t: &testing::T) {
    let mutable x: integer = 0
    _ = x
    let mutable compl = Channel<boolean>::new()
    let mutable c = Channel<boolean>::new()
    let mutable c1 = Channel<boolean>::new()
    concurrently { function() {
            x = 1
            wait race {
                c.receive() => {
                }
                c1.receive() => {
                }
            }
            compl.send(true)
        }() }
    close(c)
    x = 2
    compl.receive()
}

export function test_race_select3(mutable t: &testing::T) {
    let mutable x: integer = 0
    _ = x
    let mutable compl = Channel<boolean>::new()
    let mutable c = Channel<boolean>::new()
    let mutable c1 = Channel<boolean>::new()
    concurrently { function() {
            x = 1
            wait race {
                c.send(true) => {
                }
                c1.send(true) => {
                }
            }
            compl.send(true)
        }() }
    x = 2
    wait race {
        c.receive() => {
        }
    }
    compl.receive()
}

export function test_race_select4(mutable t: &testing::T) {
    let mutable done = Channel<boolean>::new(1)
    let mutable x: integer = 0
    concurrently { function() {
            wait race {
                _ => {
                    x = 2
                }
            }
            done.send(true)
        }() }
    _ = x
    done.receive()
}

// The idea behind this test:
// there are two variables, access to one
// of them is synchronized, access to the other
// is not.
// Select must (unconditionally) choose the non-synchronized variable
// thus causing exactly one race.
// Currently this test doesn't look like it accomplishes
// this goal.
export function test_race_select5(mutable t: &testing::T) {
    let mutable done = Channel<boolean>::new(1)
    let mutable c1 = Channel<boolean>::new(1)
    let mutable c2 = Channel<boolean>::new()
    let mutable x: integer = 0
    let mutable y: integer = 0
    concurrently { function() {
            wait race {
                c1.send(true) => {
                    x = 1
                }
                c2.send(true) => {
                    y = 1
                }
            }
            done.send(true)
        }() }
    _ = x
    _ = y
    done.receive()
}
