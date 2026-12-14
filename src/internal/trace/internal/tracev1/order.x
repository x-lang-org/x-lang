// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/internal/tracev1/order.go
module tracev1

import errors

struct OrderEvent {
    ev: Event,
    proc: &Proc,
}

type GStatus = integer

struct GState {
    seq: uint64,
    status: GStatus,
}

const G_DEAD: GStatus = 0

const G_RUNNABLE: GStatus = 1

const G_RUNNING: GStatus = 2

const G_WAITING: GStatus = 3

const UNORDERED = ~(0 as uint64)

const GARBAGE = ~(0 as uint64) - 1

const NOSEQ = ~(0 as uint64)

const SEQINC = ~(0 as uint64) - 1

// state_transition returns task state (sequence and status) when the event
// becomes ready for merging (init) and the task state after the event (next).
function state_transition(ev: &Event) -> (uint64, GState, GState) {
    let mutable g: uint64 = 0
    let mutable init = GState {}
    let mutable next = GState {}
    when ev.type is {
        EV_GO_CREATE => {
            g = ev.args[0]
            init = GState { seq: 0, status: G_DEAD }
            next = GState { seq: 1, status: G_RUNNABLE }
            return (g, init, next)
        }
        EV_GO_WAITING | EV_GO_IN_SYSCALL => {
            g = ev.g
            init = GState { seq: 1, status: G_RUNNABLE }
            next = GState { seq: 2, status: G_WAITING }
            return (g, init, next)
        }
        EV_GO_START | EV_GO_START_LABEL => {
            g = ev.g
            init = GState { seq: ev.args[1], status: G_RUNNABLE }
            next = GState { seq: ev.args[1] + 1, status: G_RUNNING }
            return (g, init, next)
        }
        EV_GO_START_LOCAL => {
            g = ev.g
            init = GState { seq: NOSEQ, status: G_RUNNABLE }
            next = GState { seq: SEQINC, status: G_RUNNING }
            return (g, init, next)
        }
        EV_GO_BLOCK | EV_GO_BLOCK_SEND | EV_GO_BLOCK_RECV | EV_GO_BLOCK_SELECT | EV_GO_BLOCK_SYNC | EV_GO_BLOCK_COND | EV_GO_BLOCK_NET | EV_GO_SLEEP | EV_GO_SYS_BLOCK | EV_GO_BLOCK_GC => {
            g = ev.g
            init = GState { seq: NOSEQ, status: G_RUNNING }
            next = GState { seq: NOSEQ, status: G_WAITING }
            return (g, init, next)
        }
        EV_GO_SCHED | EV_GO_PREEMPT => {
            g = ev.g
            init = GState { seq: NOSEQ, status: G_RUNNING }
            next = GState { seq: NOSEQ, status: G_RUNNABLE }
            return (g, init, next)
        }
        EV_GO_UNBLOCK | EV_GO_SYS_EXIT => {
            g = ev.args[0]
            init = GState { seq: ev.args[1], status: G_WAITING }
            next = GState { seq: ev.args[1] + 1, status: G_RUNNABLE }
            return (g, init, next)
        }
        EV_GO_UNBLOCK_LOCAL | EV_GO_SYS_EXIT_LOCAL => {
            g = ev.args[0]
            init = GState { seq: NOSEQ, status: G_WAITING }
            next = GState { seq: SEQINC, status: G_RUNNABLE }
            return (g, init, next)
        }
        EV_GC_START => {
            g = GARBAGE
            init = GState { seq: ev.args[0], status: G_DEAD }
            next = GState { seq: ev.args[0] + 1, status: G_DEAD }
            return (g, init, next)
        }
        _ => {
            g = UNORDERED
            return (g, init, next)
        }
    }
}

function transition_ready(g: uint64, curr: GState, init: GState) -> boolean {
    return g == UNORDERED or ((init.seq == NOSEQ or init.seq == curr.seq) and init.status == curr.status)
}

function transition(mutable gs: {uint64: GState}, g: uint64, init: GState, mutable next: GState) -> Error {
    if g == UNORDERED {
        return nil
    }
    let curr = gs[g]
    if not transition_ready(g, curr, init) {
        return errors::new("encountered impossible goroutine state transition")
    }
    when next.seq is {
        NOSEQ => {
            next.seq = curr.seq
        }
        SEQINC => {
            next.seq = curr.seq + 1
        }
    }
    gs[g] = next
    return nil
}

type OrderEventList = [OrderEvent]

export function (l: &OrderEventList).less(i: integer, j: integer) -> boolean {
    return (*l)[i].ev.ts < (*l)[j].ev.ts
}

export function (mutable h: &OrderEventList).push(x: OrderEvent) {
    *h = (*h).appending(x)
    heap_up(h, (*h).length() - 1)
}

export function (mutable h: &OrderEventList).pop() -> OrderEvent {
    let n = (*h).length() - 1
    ((*h)[0], (*h)[n]) = ((*h)[n], (*h)[0])
    heap_down(h, 0, n)
    let x = (*h)[(*h).length() - 1]
    *h = (*h)[..<(*h).length() - 1]
    return x
}

function heap_up(mutable h: &OrderEventList, mutable j: integer) {
    loop {
        let i = (j - 1) / 2
        if i == j or not h.less(j, i) {
            break
        }
        ((*h)[i], (*h)[j]) = ((*h)[j], (*h)[i])
        j = i
    }
}

function heap_down(mutable h: &OrderEventList, i0: integer, n: integer) -> boolean {
    let mutable i = i0
    loop {
        let j1 = 2 * i + 1
        if j1 >= n or j1 < 0 {
            break
        }
        let mutable j = j1
        {
            let j2 = j1 + 1
            if j2 < n and h.less(j2, j1) {
                j = j2
            }
        }
        if not h.less(j, i) {
            break
        }
        ((*h)[i], (*h)[j]) = ((*h)[j], (*h)[i])
        i = j
    }
    return i > i0
}
