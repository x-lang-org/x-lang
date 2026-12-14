// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/par/queue.go
module par

import fmt

// Queue manages a set of work items to be executed in parallel. The number of
// active work items is limited, and excess items are queued sequentially.
export struct Queue {
    max_active: integer,
    st: Channel<QueueState>,
}

struct QueueState {
    active: integer,
    backlog: [() -> unit],
    idle: Channel<struct {}>,
}

// new_queue returns a Queue that executes up to maxActive items in parallel.
// maxActive must be positive.
export function new_queue(max_active: integer) -> &Queue {
    if max_active < 1 {
        panic(fmt::sprintf("par.NewQueue called with nonpositive limit (%d)", max_active))
    }
    let q = &Queue { max_active: max_active, st: Channel<QueueState>::new(1) }
    q.st.send(QueueState {})
    return q
}

// Queue.add adds f as a work item in the queue.
// Add returns immediately, but the queue will be marked as non-idle until after
// f (and any subsequently-added work) has completed.
export function (q: &Queue).add(mutable f: () -> unit) {
    let mutable st = q.st.receive()
    if st.active == q.max_active {
        st.backlog = st.backlog.appending(f)
        q.st.send(st)
        return
    }
    if st.active == 0 {
        st.idle = nil
    }
    st.active += 1
    q.st.send(st)
    concurrently { function() {
        loop {
            f()
            let mutable st = q.st.receive()
            if st.backlog.length() == 0 {
                {
                    st.active -= 1
                    if st.active == 0 and st.idle != nil {
                        st.idle.close()
                    }
                }
                q.st.send(st)
                return
            }
            (f, st.backlog) = (st.backlog[0], st.backlog[1..])
            q.st.send(st)
        }
    }() }
}

// Queue.idle returns a channel that will be closed when q has no (active or enqueued)
// work outstanding.
export function (q: &Queue).idle() -> Channel<struct {}> {
    let mutable st = q.st.receive()
    defer function() {
        q.st.send(st)
    }()
    if st.idle == nil {
        st.idle = Channel<struct {}>::new()
        if st.active == 0 {
            st.idle.close()
        }
    }
    return st.idle
}
