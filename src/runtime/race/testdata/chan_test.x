// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import runtime
import testing
import time

export function test_no_race_chan_sync(mutable t: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new()
    concurrently { function() {
            v = 1
            c.send(0)
        }() }
    c.receive()
    v = 2
}

export function test_no_race_chan_sync_rev(mutable t: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new()
    concurrently { function() {
            c.send(0)
            v = 2
        }() }
    v = 1
    c.receive()
}

export function test_no_race_chan_async(mutable t: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new(10)
    concurrently { function() {
            v = 1
            c.send(0)
        }() }
    c.receive()
    v = 2
}

export function test_race_chan_async_rev(mutable t: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new(10)
    concurrently { function() {
            c.send(0)
            v = 1
        }() }
    v = 2
    c.receive()
}

export function test_no_race_chan_async_close_recv(mutable t: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new(10)
    concurrently { function() {
            v = 1
            close(c)
        }() }
    function() {
        defer function() {
            recover()
            v = 2
        }()
        c.receive()
    }()
}

export function test_no_race_chan_async_close_recv2(mutable t: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new(10)
    concurrently { function() {
            v = 1
            close(c)
        }() }
    (_, _) = c.receive()
    v = 2
}

export function test_no_race_chan_async_close_recv3(mutable t: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new(10)
    concurrently { function() {
            v = 1
            close(c)
        }() }
    for _ in c {
    }
    v = 2
}

export function test_no_race_chan_sync_close_recv(mutable t: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new()
    concurrently { function() {
            v = 1
            close(c)
        }() }
    function() {
        defer function() {
            recover()
            v = 2
        }()
        c.receive()
    }()
}

export function test_no_race_chan_sync_close_recv2(mutable t: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new()
    concurrently { function() {
            v = 1
            close(c)
        }() }
    (_, _) = c.receive()
    v = 2
}

export function test_no_race_chan_sync_close_recv3(mutable t: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new()
    concurrently { function() {
            v = 1
            close(c)
        }() }
    for _ in c {
    }
    v = 2
}

export function test_race_chan_sync_close_send(mutable t: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new()
    concurrently { function() {
            v = 1
            close(c)
        }() }
    function() {
        defer function() {
            recover()
        }()
        c.send(0)
    }()
    v = 2
}

export function test_race_chan_async_close_send(mutable t: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new(10)
    concurrently { function() {
            v = 1
            close(c)
        }() }
    function() {
        defer function() {
            recover()
        }()
        loop {
            c.send(0)
        }
    }()
    v = 2
}

export function test_race_chan_close_close(mutable t: &testing::T) {
    let mutable compl = Channel<boolean>::new(2)
    let mutable v1 = 0
    let mutable v2 = 0
    _ = v1 + v2
    let mutable c = Channel<integer>::new()
    concurrently { function() {
            defer function() {
                if recover() != nil {
                    v2 = 2
                }
                compl.send(true)
            }()
            v1 = 1
            close(c)
        }() }
    concurrently { function() {
            defer function() {
                if recover() != nil {
                    v1 = 2
                }
                compl.send(true)
            }()
            v2 = 1
            close(c)
        }() }
    compl.receive()
    compl.receive()
}

export function test_race_chan_send_len(mutable t: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new(10)
    concurrently { function() {
            v = 1
            c.send(1)
        }() }
    while c.length() == 0 {
        runtime::gosched()
    }
    v = 2
}

export function test_race_chan_recv_len(mutable t: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new(10)
    c.send(1)
    concurrently { function() {
            v = 1
            c.receive()
        }() }
    while c.length() != 0 {
        runtime::gosched()
    }
    v = 2
}

export function test_race_chan_send_send(mutable t: &testing::T) {
    let mutable compl = Channel<boolean>::new(2)
    let mutable v1 = 0
    let mutable v2 = 0
    _ = v1 + v2
    let mutable c = Channel<integer>::new(1)
    concurrently { function() {
            v1 = 1
            wait race {
                c.send(1) => {
                }
                _ => {
                    v2 = 2
                }
            }
            compl.send(true)
        }() }
    concurrently { function() {
            v2 = 1
            wait race {
                c.send(1) => {
                }
                _ => {
                    v1 = 2
                }
            }
            compl.send(true)
        }() }
    compl.receive()
    compl.receive()
}

export function test_no_race_chan_ptr(mutable t: &testing::T) {
    struct Msg {
        x: integer,
    }
    let mutable c = Channel<&Msg>::new()
    concurrently { function() {
            c.send(&Msg { x: 1 })
        }() }
    let mutable m = c.receive()
    m.x = 2
}

export function test_race_chan_wrong_send(mutable t: &testing::T) {
    let mutable v1 = 0
    let mutable v2 = 0
    _ = v1 + v2
    let mutable c = Channel<integer>::new(2)
    concurrently { function() {
            v1 = 1
            c.send(1)
        }() }
    concurrently { function() {
            v2 = 2
            c.send(2)
        }() }
    time::sleep(1e7)
    if c.receive() == 1 {
        v2 = 3
    } else {
        v1 = 3
    }
}

export function test_race_chan_wrong_close(mutable t: &testing::T) {
    let mutable v1 = 0
    let mutable v2 = 0
    _ = v1 + v2
    let mutable c = Channel<integer>::new(1)
    let mutable done = Channel<boolean>::new()
    concurrently { function() {
            defer function() {
                recover()
            }()
            v1 = 1
            c.send(1)
            done.send(true)
        }() }
    concurrently { function() {
            time::sleep(1e7)
            v2 = 2
            close(c)
            done.send(true)
        }() }
    time::sleep(2e7)
    {
        let (_, mutable who) = c.receive()
        if who {
            v2 = 2
        } else {
            v1 = 2
        }
    }
    done.receive()
    done.receive()
}

export function test_race_chan_send_close(mutable t: &testing::T) {
    let mutable compl = Channel<boolean>::new(2)
    let mutable c = Channel<integer>::new(1)
    concurrently { function() {
            defer function() {
                recover()
                compl.send(true)
            }()
            c.send(1)
        }() }
    concurrently { function() {
            time::sleep(10 * time::MILLISECOND)
            close(c)
            compl.send(true)
        }() }
    compl.receive()
    compl.receive()
}

export function test_race_chan_send_select_close(mutable t: &testing::T) {
    let mutable compl = Channel<boolean>::new(2)
    let mutable c = Channel<integer>::new(1)
    let mutable c1 = Channel<integer>::new()
    concurrently { function() {
            defer function() {
                recover()
                compl.send(true)
            }()
            time::sleep(10 * time::MILLISECOND)
            wait race {
                c.send(1) => {
                }
                c1.receive() => {
                }
            }
        }() }
    concurrently { function() {
            close(c)
            compl.send(true)
        }() }
    compl.receive()
    compl.receive()
}

export function test_race_select_read_write_async(mutable t: &testing::T) {
    let mutable done = Channel<boolean>::new()
    let mutable x = 0
    let mutable c1 = Channel<integer>::new(10)
    let mutable c2 = Channel<integer>::new(10)
    let mutable c3 = Channel<integer>::new()
    c2.send(1)
    concurrently { function() {
            wait race {
                c1.send(x) => {
                }
                c3.send(1) => {
                }
            }
            done.send(true)
        }() }
    wait race {
        x = c2.receive() => {
        }
        c3.send(1) => {
        }
    }
    done.receive()
}

export function test_race_select_read_write_sync(mutable t: &testing::T) {
    let mutable done = Channel<boolean>::new()
    let mutable x = 0
    let mutable c1 = Channel<integer>::new()
    let mutable c2 = Channel<integer>::new()
    let mutable c3 = Channel<integer>::new()
    concurrently { function() {
            c1.receive()
        }() }
    concurrently { function() {
            c2.send(1)
        }() }
    concurrently { function() {
            wait race {
                c1.send(x) => {
                }
                c3.send(1) => {
                }
            }
            done.send(true)
        }() }
    wait race {
        x = c2.receive() => {
        }
        c3.send(1) => {
        }
    }
    done.receive()
}

export function test_no_race_select_read_write_async(mutable t: &testing::T) {
    let mutable done = Channel<boolean>::new()
    let mutable x = 0
    let mutable c1 = Channel<integer>::new()
    let mutable c2 = Channel<integer>::new()
    concurrently { function() {
            wait race {
                c1.send(x) => {
                }
                c2.send(1) => {
                }
            }
            done.send(true)
        }() }
    wait race {
        x = c1.receive() => {
        }
        c2.send(1) => {
        }
    }
    done.receive()
}

export function test_race_chan_read_write_async(mutable t: &testing::T) {
    let mutable done = Channel<boolean>::new()
    let mutable c1 = Channel<integer>::new(10)
    let mutable c2 = Channel<integer>::new(10)
    c2.send(10)
    let mutable x = 0
    concurrently { function() {
            c1.send(x)
            done.send(true)
        }() }
    x = c2.receive()
    done.receive()
}

export function test_race_chan_read_write_sync(mutable t: &testing::T) {
    let mutable done = Channel<boolean>::new()
    let mutable c1 = Channel<integer>::new()
    let mutable c2 = Channel<integer>::new()
    concurrently { function() {
            c1.receive()
        }() }
    concurrently { function() {
            c2.send(10)
        }() }
    let mutable x = 0
    concurrently { function() {
            c1.send(x)
            done.send(true)
        }() }
    x = c2.receive()
    done.receive()
}

export function test_no_race_chan_read_write_async(mutable t: &testing::T) {
    let mutable done = Channel<boolean>::new()
    let mutable c1 = Channel<integer>::new(10)
    let mutable x = 0
    concurrently { function() {
            c1.send(x)
            done.send(true)
        }() }
    x = c1.receive()
    done.receive()
}

export function test_no_race_producer_consumer_unbuffered(mutable t: &testing::T) {
    struct Task {
        f: () -> unit,
        done: Channel<boolean>,
    }
    let mutable queue = Channel<Task>::new()
    concurrently { function() {
            let mutable t_1 = queue.receive()
            t_1.f()
            t_1.done.send(true)
        }() }
    let mutable doit = function(mutable f: () -> unit) {
        let mutable done = Channel<boolean>::new(1)
        queue.send(Task { f: f, done: done })
        done.receive()
    }
    let mutable x = 0
    doit(function() {
        x = 1
    })
    _ = x
}

export function test_race_chan_itself_send(mutable t: &testing::T) {
    let mutable compl = Channel<boolean>::new(1)
    let mutable c = Channel<integer>::new(10)
    concurrently { function() {
            c.send(0)
            compl.send(true)
        }() }
    c = Channel<integer>::new(20)
    compl.receive()
}

export function test_race_chan_itself_recv(mutable t: &testing::T) {
    let mutable compl = Channel<boolean>::new(1)
    let mutable c = Channel<integer>::new(10)
    c.send(1)
    concurrently { function() {
            c.receive()
            compl.send(true)
        }() }
    time::sleep(1e7)
    c = Channel<integer>::new(20)
    compl.receive()
}

export function test_race_chan_itself_nil(mutable t: &testing::T) {
    let mutable c = Channel<integer>::new(10)
    concurrently { function() {
            c.send(0)
        }() }
    time::sleep(1e7)
    c = nil
    _ = c
}

export function test_race_chan_itself_close(mutable t: &testing::T) {
    let mutable compl = Channel<boolean>::new(1)
    let mutable c = Channel<integer>::new()
    concurrently { function() {
            close(c)
            compl.send(true)
        }() }
    c = Channel<integer>::new()
    compl.receive()
}

export function test_race_chan_itself_len(mutable t: &testing::T) {
    let mutable compl = Channel<boolean>::new(1)
    let mutable c = Channel<integer>::new()
    concurrently { function() {
            _ = c.length()
            compl.send(true)
        }() }
    c = Channel<integer>::new()
    compl.receive()
}

export function test_race_chan_itself_cap(mutable t: &testing::T) {
    let mutable compl = Channel<boolean>::new(1)
    let mutable c = Channel<integer>::new()
    concurrently { function() {
            _ = c.capacity()
            compl.send(true)
        }() }
    c = Channel<integer>::new()
    compl.receive()
}

export function test_no_race_chan_close_len(mutable t: &testing::T) {
    let mutable c = Channel<integer>::new(10)
    let mutable r = Channel<integer>::new(10)
    concurrently { function() {
            r.send(c.length())
        }() }
    concurrently { function() {
            close(c)
            r.send(0)
        }() }
    r.receive()
    r.receive()
}

export function test_no_race_chan_close_cap(mutable t: &testing::T) {
    let mutable c = Channel<integer>::new(10)
    let mutable r = Channel<integer>::new(10)
    concurrently { function() {
            r.send(c.capacity())
        }() }
    concurrently { function() {
            close(c)
            r.send(0)
        }() }
    r.receive()
    r.receive()
}

export function test_race_chan_close_send(mutable t: &testing::T) {
    let mutable compl = Channel<boolean>::new(1)
    let mutable c = Channel<integer>::new(10)
    concurrently { function() {
            close(c)
            compl.send(true)
        }() }
    c.send(0)
    compl.receive()
}

export function test_no_race_chan_mutex(mutable t: &testing::T) {
    let mutable done = Channel<struct {}>::new()
    let mutable mtx = Channel<struct {}>::new(1)
    let mutable data = 0
    _ = data
    concurrently { function() {
            mtx.send(struct {} {})
            data = 42
            mtx.receive()
            done.send(struct {} {})
        }() }
    mtx.send(struct {} {})
    data = 43
    mtx.receive()
    done.receive()
}

export function test_no_race_select_mutex(mutable t: &testing::T) {
    let mutable done = Channel<struct {}>::new()
    let mutable mtx = Channel<struct {}>::new(1)
    let mutable aux = Channel<boolean>::new()
    let mutable data = 0
    _ = data
    concurrently { function() {
            wait race {
                mtx.send(struct {} {}) => {
                }
                aux.receive() => {
                }
            }
            data = 42
            wait race {
                mtx.receive() => {
                }
                aux.receive() => {
                }
            }
            done.send(struct {} {})
        }() }
    wait race {
        mtx.send(struct {} {}) => {
        }
        aux.receive() => {
        }
    }
    data = 43
    wait race {
        mtx.receive() => {
        }
        aux.receive() => {
        }
    }
    done.receive()
}

export function test_race_chan_sem(mutable t: &testing::T) {
    let mutable done = Channel<struct {}>::new()
    let mutable mtx = Channel<boolean>::new(2)
    let mutable data = 0
    _ = data
    concurrently { function() {
            mtx.send(true)
            data = 42
            mtx.receive()
            done.send(struct {} {})
        }() }
    mtx.send(true)
    data = 43
    mtx.receive()
    done.receive()
}

export function test_no_race_chan_wait_group(mutable t: &testing::T) {
    const N = 10
    let mutable chan_wg = Channel<boolean>::new(N / 2)
    let mutable data = ([integer])::with_length(N)
    {
        let mutable i = 0
        while i < N {
            chan_wg.send(true)
            concurrently { function(mutable i_1: integer) {
                    data[i_1] = 42
                    chan_wg.receive()
                }(i) }
            i += 1
        }
    }
    {
        let mutable i_2 = 0
        while i_2 < chan_wg.capacity() {
            chan_wg.send(true)
            i_2 += 1
        }
    }
    {
        let mutable i_3 = 0
        while i_3 < N {
            _ = data[i_3]
            i_3 += 1
        }
    }
}

// Test that sender synchronizes with receiver even if the sender was blocked.
export function test_no_race_blocked_send_sync(mutable t: &testing::T) {
    let mutable c = Channel<&integer>::new(1)
    c.send(nil)
    concurrently { function() {
            let mutable i = 42
            c.send(&i)
        }() }
    time::sleep(10 * time::MILLISECOND)
    c.receive()
    let mutable p = c.receive()
    if *p != 42 {
        t.fatal()
    }
}

// The same as TestNoRaceBlockedSendSync above, but sender unblock happens in a select.
export function test_no_race_blocked_select_send_sync(mutable t: &testing::T) {
    let mutable c = Channel<&integer>::new(1)
    c.send(nil)
    concurrently { function() {
            let mutable i = 42
            c.send(&i)
        }() }
    time::sleep(10 * time::MILLISECOND)
    c.receive()
    wait race {
        let p = c.receive() => {
            if *p != 42 {
                t.fatal()
            }
        }
        Channel<integer>::new().receive() => {
        }
    }
}

// Test that close synchronizes with a read from the empty closed channel.
// See https://golang.org/issue/36714.
export function test_no_race_close_happens_before_read(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 100 {
            let mutable loc: integer = 0
            let mutable write = Channel<struct {}>::new()
            let mutable read = Channel<struct {}>::new()
            concurrently { function() {
                    wait race {
                        write.receive() => {
                            _ = loc
                        }
                        _ => {
                        }
                    }
                    close(read)
                }() }
            concurrently { function() {
                    loc = 1
                    close(write)
                }() }
            read.receive()
            i += 1
        }
    }
}

// Test that we call the proper race detector function when c.elemsize==0.
// See https://github.com/golang/go/issues/42598
export function test_no_race_elem_size0(mutable t: &testing::T) {
    let mutable x: integer = 0
    let mutable y: integer = 0
    let mutable c = Channel<struct {}>::new(2)
    c.send(struct {} {})
    c.send(struct {} {})
    concurrently { function() {
            x += 1
            c.receive()
        }() }
    concurrently { function() {
            y += 1
            c.receive()
        }() }
    time::sleep(10 * time::MILLISECOND)
    c.send(struct {} {})
    c.send(struct {} {})
    x += 1
    y += 1
}
