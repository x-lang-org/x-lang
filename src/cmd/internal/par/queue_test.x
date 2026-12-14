// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/par/queue_test.go
module par

import sync
import testing

export function test_queue_idle(mutable t: &testing::T) {
    let mutable q = new_queue(1)
    wait race {
        q.idle().receive() => {
        }
        _ => {
            t.common.errorf("NewQueue(1) is not initially idle.")
        }
    }
    let started = Channel<struct {}>::new()
    let unblock = Channel<struct {}>::new()
    q.add(function() {
        started.close()
        unblock.receive()
    })
    started.receive()
    let idle = q.idle()
    wait race {
        idle.receive() => {
            t.common.errorf("NewQueue(1) is marked idle while processing work.")
        }
        _ => {
        }
    }
    unblock.close()
    idle.receive()
}

export function test_queue_backlog(mutable t: &testing::T) {
    const MAX_ACTIVE = 2
    const TOTAL_WORK = 3 * MAX_ACTIVE
    let mutable q = new_queue(MAX_ACTIVE)
    t.common.logf("q = NewQueue(%d)", MAX_ACTIVE)
    let mutable wg = sync::WaitGroup {}
    wg.add(TOTAL_WORK)
    let mutable started = ([Channel<struct {}>])::with_length(TOTAL_WORK)
    let unblock = Channel<struct {}>::new()
    for i in 0..<started.length() {
        started[i] = Channel<struct {}>::new()
        let i = i
        q.add(function() {
            started[i].close()
            unblock.receive()
            wg.done()
        })
    }
    for (i, c) in started {
        if i < MAX_ACTIVE {
            c.receive()
        } else {
            wait race {
                c.receive() => {
                    t.common.errorf("Work item %d started before previous items finished.", i)
                }
                _ => {
                }
            }
        }
    }
    unblock.close()
    for c in started[MAX_ACTIVE..] {
        c.receive()
    }
    wg.wait()
}
