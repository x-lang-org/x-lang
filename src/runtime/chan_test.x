// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/chan_test.go
module runtime_test

import internal.testenv
import math
import runtime
import sync
import sync.atomic
import testing
import time
import unsafe as _

//go:linkname test_chan runtime.TestChan
export function test_chan(mutable t: &testing::T) {
    defer runtime::gomaxprocs(runtime::gomaxprocs(4))
    let mutable n = 200
    if testing::short() {
        n = 20
    }
    {
        let mutable chan_cap = 0
        while chan_cap < n {
            {
                let c = Channel<integer>::new(chan_cap)
                let mutable recv1 = false
                concurrently { function() {
                    _ = c.receive()
                    recv1 = true
                }() }
                let mutable recv2 = false
                concurrently { function() {
                    (_, _) = c.receive()
                    recv2 = true
                }() }
                time::sleep(time::MILLISECOND)
                if recv1 or recv2 {
                    t.fatalf("chan[%d]: receive from empty chan", chan_cap)
                }
                wait race {
                    _ = c.receive() => {
                        t.fatalf("chan[%d]: receive from empty chan", chan_cap)
                    }
                    _ => {
                    }
                }
                wait race {
                    (_, _) = c.receive() => {
                        t.fatalf("chan[%d]: receive from empty chan", chan_cap)
                    }
                    _ => {
                    }
                }
                c.send(0)
                c.send(0)
            }
            {
                let c = Channel<integer>::new(chan_cap)
                {
                    let mutable i = 0
                    while i < chan_cap {
                        c.send(i)
                        i += 1
                    }
                }
                let mutable sent = 0 as uint32
                concurrently { function() {
                    c.send(0)
                    atomic::store_uint32(&sent, 1)
                }() }
                time::sleep(time::MILLISECOND)
                if atomic::load_uint32(&sent) != 0 {
                    t.fatalf("chan[%d]: send to full chan", chan_cap)
                }
                wait race {
                    c.send(0) => {
                        t.fatalf("chan[%d]: send to full chan", chan_cap)
                    }
                    _ => {
                    }
                }
                c.receive()
            }
            {
                let c = Channel<integer>::new(chan_cap)
                {
                    let mutable i = 0
                    while i < chan_cap {
                        c.send(i)
                        i += 1
                    }
                }
                c.close()
                {
                    let mutable i = 0
                    while i < chan_cap {
                        let v = c.receive()
                        if v != i {
                            t.fatalf("chan[%d]: received %v, expected %v", chan_cap, v, i)
                        }
                        i += 1
                    }
                }
                {
                    let v = c.receive()
                    if v != 0 {
                        t.fatalf("chan[%d]: received %v, expected %v", chan_cap, v, 0)
                    }
                }
                {
                    let (v, ok) = c.receive()
                    if v != 0 or ok {
                        t.fatalf("chan[%d]: received %v/%v, expected %v/%v", chan_cap, v, ok, 0, false)
                    }
                }
            }
            {
                let c = Channel<integer>::new(chan_cap)
                let done = Channel<boolean>::new()
                concurrently { function() {
                    let (v, ok) = c.receive()
                    done.send(v == 0 and ok == false)
                }() }
                time::sleep(time::MILLISECOND)
                c.close()
                if not (done.receive()) {
                    t.fatalf("chan[%d]: received non zero from closed chan", chan_cap)
                }
            }
            {
                let c = Channel<integer>::new(chan_cap)
                concurrently { function() {
                    {
                        let mutable i = 0
                        while i < 100 {
                            c.send(i)
                            i += 1
                        }
                    }
                }() }
                {
                    let mutable i = 0
                    while i < 100 {
                        let v = c.receive()
                        if v != i {
                            t.fatalf("chan[%d]: received %v, expected %v", chan_cap, v, i)
                        }
                        i += 1
                    }
                }
                concurrently { function() {
                    {
                        let mutable i = 0
                        while i < 100 {
                            c.send(i)
                            i += 1
                        }
                    }
                }() }
                {
                    let mutable i = 0
                    while i < 100 {
                        let (v, ok) = c.receive()
                        if not ok {
                            t.fatalf("chan[%d]: receive failed, expected %v", chan_cap, i)
                        }
                        if v != i {
                            t.fatalf("chan[%d]: received %v, expected %v", chan_cap, v, i)
                        }
                        i += 1
                    }
                }
                // Send 1000 integers in 4 tasks,
                // ensure that we receive what we send.
                const P = 4
                const L = 1000
                {
                    let mutable p = 0
                    while p < P {
                        concurrently { function() {
                            {
                                let mutable i = 0
                                while i < L {
                                    c.send(i)
                                    i += 1
                                }
                            }
                        }() }
                        p += 1
                    }
                }
                let done = Channel<{integer: integer}>::new()
                {
                    let mutable p = 0
                    while p < P {
                        concurrently { function() {
                            let mutable recv = ({integer: integer})::new()
                            {
                                let mutable i = 0
                                while i < L {
                                    let v = c.receive()
                                    recv[v] = recv[v] + 1
                                    i += 1
                                }
                            }
                            done.send(recv)
                        }() }
                        p += 1
                    }
                }
                let mutable recv = ({integer: integer})::new()
                {
                    let mutable p = 0
                    while p < P {
                        for (k, v) in done.receive() {
                            recv[k] = recv[k] + v
                        }
                        p += 1
                    }
                }
                if recv.length() != L {
                    t.fatalf("chan[%d]: received %v values, expected %v", chan_cap, recv.length(), L)
                }
                for v in recv.values() {
                    if v != P {
                        t.fatalf("chan[%d]: received %v values, expected %v", chan_cap, v, P)
                    }
                }
            }
            {
                let c = Channel<integer>::new(chan_cap)
                if c.length() != 0 or c.capacity() != chan_cap {
                    t.fatalf("chan[%d]: bad len/cap, expect %v/%v, got %v/%v", chan_cap, 0, chan_cap, c.length(), c.capacity())
                }
                {
                    let mutable i = 0
                    while i < chan_cap {
                        c.send(i)
                        i += 1
                    }
                }
                if c.length() != chan_cap or c.capacity() != chan_cap {
                    t.fatalf("chan[%d]: bad len/cap, expect %v/%v, got %v/%v", chan_cap, chan_cap, chan_cap, c.length(), c.capacity())
                }
            }
            chan_cap += 1
        }
    }
}

//go:linkname test_nonblock_recv_race runtime.TestNonblockRecvRace
export function test_nonblock_recv_race(mutable t: &testing::T) {
    let mutable n = 10000
    if testing::short() {
        n = 100
    }
    {
        let mutable i = 0
        while i < n {
            let c = Channel<integer>::new(1)
            c.send(1)
            concurrently { function() {
                wait race {
                    c.receive() => {
                    }
                    _ => {
                        t.error("chan is not ready")
                    }
                }
            }() }
            c.close()
            c.receive()
            if t.failed() {
                return
            }
            i += 1
        }
    }
}

//go:linkname test_nonblock_select_race runtime.TestNonblockSelectRace
// This test checks that select acts on the state of the channels at one
// moment in the execution, not over a smeared time window.
// In the test, one task does:
// create c1, c2
// make c1 ready for receiving
// create second task
// make c2 ready for receiving
// make c1 no longer ready for receiving (if possible)
// The second task does a non-blocking select receiving from c1 and c2.
// From the time the second task is created, at least one of c1 and c2
// is always ready for receiving, so the select in the second task must
// always receive from one or the other. It must never execute the default case.
export function test_nonblock_select_race(mutable t: &testing::T) {
    let mutable n = 100000
    if testing::short() {
        n = 1000
    }
    let done = Channel<boolean>::new(1)
    {
        let mutable i = 0
        while i < n {
            let c1 = Channel<integer>::new(1)
            let c2 = Channel<integer>::new(1)
            c1.send(1)
            concurrently { function() {
                wait race {
                    c1.receive() => {
                    }
                    c2.receive() => {
                    }
                    _ => {
                        done.send(false)
                        return
                    }
                }
                done.send(true)
            }() }
            c2.send(1)
            wait race {
                c1.receive() => {
                }
                _ => {
                }
            }
            if not (done.receive()) {
                t.fatal("no chan is ready")
            }
            i += 1
        }
    }
}

//go:linkname test_nonblock_select_race2 runtime.TestNonblockSelectRace2
// Same as TestNonblockSelectRace, but close(c2) replaces c2 <- 1.
export function test_nonblock_select_race2(mutable t: &testing::T) {
    let mutable n = 100000
    if testing::short() {
        n = 1000
    }
    let done = Channel<boolean>::new(1)
    {
        let mutable i = 0
        while i < n {
            let c1 = Channel<integer>::new(1)
            let c2 = Channel<integer>::new()
            c1.send(1)
            concurrently { function() {
                wait race {
                    c1.receive() => {
                    }
                    c2.receive() => {
                    }
                    _ => {
                        done.send(false)
                        return
                    }
                }
                done.send(true)
            }() }
            c2.close()
            wait race {
                c1.receive() => {
                }
                _ => {
                }
            }
            if not (done.receive()) {
                t.fatal("no chan is ready")
            }
            i += 1
        }
    }
}

//go:linkname test_self_select runtime.TestSelfSelect
export function test_self_select(mutable t: &testing::T) {
    defer runtime::gomaxprocs(runtime::gomaxprocs(2))
    for chan_cap in [0, 10] {
        let mutable wg = sync::WaitGroup {}
        wg.add(2)
        let c = Channel<integer>::new(chan_cap)
        {
            let mutable p = 0
            while p < 2 {
                concurrently { function() {
                    defer wg.done()
                    {
                        let mutable i = 0
                        while i < 1000 {
                            if p == 0 or i % 2 == 0 {
                                wait race {
                                    c.send(p) => {
                                    }
                                    let v = c.receive() => {
                                        if chan_cap == 0 and v == p {
                                            t.errorf("self receive")
                                            return
                                        }
                                    }
                                }
                            } else {
                                wait race {
                                    let v = c.receive() => {
                                        if chan_cap == 0 and v == p {
                                            t.errorf("self receive")
                                            return
                                        }
                                    }
                                    c.send(p) => {
                                    }
                                }
                            }
                            i += 1
                        }
                    }
                }() }
                p += 1
            }
        }
        wg.wait()
    }
}

//go:linkname test_select_stress runtime.TestSelectStress
export function test_select_stress(t: &testing::T) {
    defer runtime::gomaxprocs(runtime::gomaxprocs(10))
    let mutable c: [Channel<integer>; 4] = ([Channel<integer>; 4])::zero()
    c[0] = Channel<integer>::new()
    c[1] = Channel<integer>::new()
    c[2] = Channel<integer>::new(2)
    c[3] = Channel<integer>::new(3)
    let mutable n_1 = 1e5 as integer
    if testing::short() {
        n_1 /= 10
    }
    let mutable wg = sync::WaitGroup {}
    wg.add(10)
    {
        let mutable k = 0
        while k < 4 {
            concurrently { function() {
                {
                    let mutable i = 0
                    while i < n_1 {
                        c[k].send(0)
                        i += 1
                    }
                }
                wg.done()
            }() }
            concurrently { function() {
                {
                    let mutable i = 0
                    while i < n_1 {
                        c[k].receive()
                        i += 1
                    }
                }
                wg.done()
            }() }
            k += 1
        }
    }
    concurrently { function() {
        let mutable n: [integer; 4] = ([integer; 4])::zero()
        let mutable c1 = c
        {
            let mutable i = 0
            while i < 4 * n_1 {
                wait race {
                    c1[3].send(0) => {
                        n[3] += 1
                        if n[3] == n_1 {
                            c1[3] = nil
                        }
                    }
                    c1[2].send(0) => {
                        n[2] += 1
                        if n[2] == n_1 {
                            c1[2] = nil
                        }
                    }
                    c1[0].send(0) => {
                        n[0] += 1
                        if n[0] == n_1 {
                            c1[0] = nil
                        }
                    }
                    c1[1].send(0) => {
                        n[1] += 1
                        if n[1] == n_1 {
                            c1[1] = nil
                        }
                    }
                }
                i += 1
            }
        }
        wg.done()
    }() }
    concurrently { function() {
        let mutable n: [integer; 4] = ([integer; 4])::zero()
        let mutable c1 = c
        {
            let mutable i = 0
            while i < 4 * n_1 {
                wait race {
                    c1[0].receive() => {
                        n[0] += 1
                        if n[0] == n_1 {
                            c1[0] = nil
                        }
                    }
                    c1[1].receive() => {
                        n[1] += 1
                        if n[1] == n_1 {
                            c1[1] = nil
                        }
                    }
                    c1[2].receive() => {
                        n[2] += 1
                        if n[2] == n_1 {
                            c1[2] = nil
                        }
                    }
                    c1[3].receive() => {
                        n[3] += 1
                        if n[3] == n_1 {
                            c1[3] = nil
                        }
                    }
                }
                i += 1
            }
        }
        wg.done()
    }() }
    wg.wait()
}

//go:linkname test_select_fairness runtime.TestSelectFairness
export function test_select_fairness(mutable t: &testing::T) {
    const TRIALS = 10000
    if runtime::GOOS == "linux" and runtime::GOARCH == "ppc64le" {
        testenv::skip_flaky(t, 22047)
    }
    let c1 = Channel<byte>::new(TRIALS + 1)
    let c2 = Channel<byte>::new(TRIALS + 1)
    {
        let mutable i = 0
        while i < TRIALS + 1 {
            c1.send(1)
            c2.send(2)
            i += 1
        }
    }
    let c3 = Channel<byte>::new()
    let c4 = Channel<byte>::new()
    let out = Channel<byte>::new()
    let done = Channel<byte>::new()
    let mutable wg = sync::WaitGroup {}
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        loop {
            let mutable b: byte = 0
            wait race {
                b = c3.receive() => {
                }
                b = c4.receive() => {
                }
                b = c1.receive() => {
                }
                b = c2.receive() => {
                }
            }
            wait race {
                out.send(b) => {
                }
                done.receive() => {
                    return
                }
            }
        }
    }() }
    let mutable cnt1 = 0
    let mutable cnt2 = 0
    {
        let mutable i = 0
        while i < TRIALS {
            {
                let b = out.receive()
                when b is {
                    1 => {
                        cnt1 += 1
                    }
                    2 => {
                        cnt2 += 1
                    }
                    _ => {
                        t.fatalf("unexpected value %d on channel", b)
                    }
                }
            }
            i += 1
        }
    }
    // If the select in the task is fair,
    // cnt1 and cnt2 should be about the same value.
    // See if we're more than 10 sigma away from the expected value.
    // 10 sigma is a lot, but we're ok with some systematic bias as
    // long as it isn't too severe.
    const MEAN = TRIALS * 0.5
    const VARIANCE = TRIALS * 0.5 * (1 - 0.5)
    let stddev = math::sqrt(VARIANCE)
    if math::abs((cnt1 - MEAN) as float) > 10 * stddev {
        t.errorf("unfair select: in %d trials, results were %d, %d", TRIALS, cnt1, cnt2)
    }
    done.close()
    wg.wait()
}

//go:linkname test_chan_send_interface runtime.TestChanSendInterface
export function test_chan_send_interface(t: &testing::T) {
    struct Mt {}
    let m = &Mt {}
    let c = Channel<any>::new(1)
    c.send(m)
    wait race {
        c.send(m) => {
        }
        _ => {
        }
    }
    wait race {
        c.send(m) => {
        }
        c.send(&Mt {}) => {
        }
        _ => {
        }
    }
}

//go:linkname test_pseudo_random_send runtime.TestPseudoRandomSend
export function test_pseudo_random_send(mutable t: &testing::T) {
    let n = 100
    for chan_cap in [0, n] {
        let c = Channel<integer>::new(chan_cap)
        let mutable l = ([integer])::with_length(n)
        let mutable m = sync::Mutex {}
        m.lock()
        concurrently { function() {
            {
                let mutable i = 0
                while i < n {
                    runtime::gosched()
                    l[i] = c.receive()
                    i += 1
                }
            }
            m.unlock()
        }() }
        {
            let mutable i = 0
            while i < n {
                wait race {
                    c.send(1) => {
                    }
                    c.send(0) => {
                    }
                }
                i += 1
            }
        }
        m.lock()
        let mutable n0 = 0
        let mutable n1 = 0
        for i in l {
            n0 += (i + 1) % 2
            n1 += i
        }
        if n0 <= n / 10 or n1 <= n / 10 {
            t.errorf("Want pseudorandom, got %d zeros and %d ones (chan cap %d)", n0, n1, chan_cap)
        }
    }
}

//go:linkname test_multi_consumer runtime.TestMultiConsumer
export function test_multi_consumer(mutable t: &testing::T) {
    const NWORK = 23
    const NITER = 271828
    let pn = [2, 3, 7, 11, 13, 17, 19, 23, 27, 31]
    let q = Channel<integer>::new(NWORK * 3)
    let r = Channel<integer>::new(NWORK * 3)
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < NWORK {
            wg.add(1)
            concurrently { function(w: integer) {
                for v in q {
                    if pn[w % pn.length()] == v {
                        runtime::gosched()
                    }
                    r.send(v)
                }
                wg.done()
            }(i) }
            i += 1
        }
    }
    let mutable expect = 0
    concurrently { function() {
        {
            let mutable i = 0
            while i < NITER {
                let v = pn[i % pn.length()]
                expect += v
                q.send(v)
                i += 1
            }
        }
        q.close()
        wg.wait()
        r.close()
    }() }
    let mutable n = 0
    let mutable s = 0
    for v in r {
        n += 1
        s += v
    }
    if n != NITER or s != expect {
        t.errorf("Expected sum %d (got %d) from %d iter (saw %d)", expect, s, NITER, n)
    }
}

//go:linkname test_shrink_stack_during_blocked_send runtime.TestShrinkStackDuringBlockedSend
export function test_shrink_stack_during_blocked_send(mutable t: &testing::T) {
    // make sure that channel operations still work when we are
    // blocked on a channel send and we shrink the stack.
    // NOTE: this test probably won't fail unless stack1.go:stackDebug
    // is set to >= 1.
    const N = 10
    let c = Channel<integer>::new()
    let done = Channel<struct {}>::new()
    concurrently { function() {
        {
            let mutable i = 0
            while i < N {
                c.send(i)
                stack_growth_recursive(20)
                i += 1
            }
        }
        done.send(struct {})
    }() }
    {
        let mutable i = 0
        while i < N {
            let x = c.receive()
            if x != i {
                t.errorf("bad channel read: want %d, got %d", i, x)
            }
            time::sleep(1 * time::MILLISECOND)
            runtime::gc()
            i += 1
        }
    }
    done.receive()
}

//go:linkname test_no_shrink_stack_while_parking runtime.TestNoShrinkStackWhileParking
export function test_no_shrink_stack_while_parking(t: &testing::T) {
    if runtime::GOOS == "netbsd" and runtime::GOARCH == "arm64" {
        testenv::skip_flaky(t, 49382)
    }
    if runtime::GOOS == "openbsd" {
        testenv::skip_flaky(t, 51482)
    }
    // The goal of this test is to trigger a "racy sudog adjustment"
    // throw. Basically, there's a window between when a task
    // becomes available for preemption for stack scanning (and thus,
    // stack shrinking) but before the task has fully parked on a
    // channel. See issue 40641 for more details on the problem.
    // The way we try to induce this failure is to set up two
    // tasks: a sender and a receiver that communicate across
    // a channel. We try to set up a situation where the sender
    // grows its stack temporarily then *fully* blocks on a channel
    // often. Meanwhile a GC is triggered so that we try to get a
    // mark worker to shrink the sender's stack and race with the
    // sender parking.
    // Unfortunately the race window here is so small that we
    // either need a ridiculous number of iterations, or we add
    // "usleep(1000)" to park_m, just before the unlockf call.
    const N = 10
    let send = function(c: Channel<integer>, done: Channel<struct {}>) {
        {
            let mutable i = 0
            while i < N {
                c.send(i)
                stack_growth_recursive(20)
                i += 1
            }
        }
        done.send(struct {})
    }
    let recv = function(c: Channel<integer>, done: Channel<struct {}>) {
        {
            let mutable i = 0
            while i < N {
                time::sleep(10 * time::MICROSECOND)
                c.receive()
                i += 1
            }
        }
        done.send(struct {})
    }
    {
        let mutable i = 0
        while i < N * 20 {
            let c = Channel<integer>::new()
            let done = Channel<struct {}>::new()
            concurrently { recv(c, done) }
            concurrently { send(c, done) }
            time::sleep(50 * time::MICROSECOND)
            runtime::gc()
            done.receive()
            done.receive()
            i += 1
        }
    }
}

//go:linkname test_select_duplicate_channel runtime.TestSelectDuplicateChannel
export function test_select_duplicate_channel(t: &testing::T) {
    let c = Channel<integer>::new()
    let d = Channel<integer>::new()
    let e = Channel<integer>::new()
    concurrently { function() {
        wait race {
            c.receive() => {
            }
            c.receive() => {
            }
            d.receive() => {
            }
        }
        e.send(9)
    }() }
    time::sleep(time::MILLISECOND)
    concurrently { function() {
        c.receive()
    }() }
    time::sleep(time::MILLISECOND)
    d.send(7)
    e.receive()
    c.send(8)
}

//go:linkname test_select_stack_adjust runtime.TestSelectStackAdjust
export function test_select_stack_adjust(mutable t: &testing::T) {
    let c = Channel<&integer>::new()
    let d = Channel<&integer>::new()
    let ready1 = Channel<boolean>::new()
    let ready2 = Channel<boolean>::new()
    let f = function(ready: Channel<boolean>, dup: boolean) {
        stack_growth_recursive((10 << 10) / (128 * 8))
        ready.send(true)
        let mutable val = 42
        let mutable cx: &integer = nil
        cx = &val
        let mutable c2: Channel<&integer> = nil
        let mutable d2: Channel<&integer> = nil
        if dup {
            c2 = c
            d2 = d
        }
        wait race {
            cx = c.receive() => {
            }
            c2.receive() => {
            }
            d.receive() => {
            }
            d2.receive() => {
            }
        }
        if cx != &val {
            t.error("cx no longer points to val")
        } else if val != 42 {
            t.error("val changed")
        } else {
            *cx = 43
            if val != 43 {
                t.error("changing *cx failed to change val")
            }
        }
        ready.send(true)
    }
    concurrently { f(ready1, false) }
    concurrently { f(ready2, true) }
    ready1.receive()
    ready2.receive()
    time::sleep(10 * time::MILLISECOND)
    runtime::gc()
    d.close()
    ready1.receive()
    ready2.receive()
}

struct Struct0 {}

//go:linkname benchmark_make_chan runtime.BenchmarkMakeChan
export function benchmark_make_chan(mutable b: &testing::B) {
    b.run("Byte", function(b: &testing::B) {
        let mutable x: Channel<byte> = nil
        {
            let mutable i = 0
            while i < b.n {
                x = Channel<byte>::new(8)
                i += 1
            }
        }
        x.close()
    })
    b.run("Int", function(b: &testing::B) {
        let mutable x: Channel<integer> = nil
        {
            let mutable i = 0
            while i < b.n {
                x = Channel<integer>::new(8)
                i += 1
            }
        }
        x.close()
    })
    b.run("Ptr", function(b: &testing::B) {
        let mutable x: Channel<&byte> = nil
        {
            let mutable i = 0
            while i < b.n {
                x = Channel<&byte>::new(8)
                i += 1
            }
        }
        x.close()
    })
    b.run("Struct", function(mutable b: &testing::B) {
        b.run("0", function(b: &testing::B) {
            let mutable x: Channel<Struct0> = nil
            {
                let mutable i = 0
                while i < b.n {
                    x = Channel<Struct0>::new(8)
                    i += 1
                }
            }
            x.close()
        })
        b.run("32", function(b: &testing::B) {
            let mutable x: Channel<Struct32> = nil
            {
                let mutable i = 0
                while i < b.n {
                    x = Channel<Struct32>::new(8)
                    i += 1
                }
            }
            x.close()
        })
        b.run("40", function(b: &testing::B) {
            let mutable x: Channel<Struct40> = nil
            {
                let mutable i = 0
                while i < b.n {
                    x = Channel<Struct40>::new(8)
                    i += 1
                }
            }
            x.close()
        })
    })
}

//go:linkname benchmark_chan_nonblocking runtime.BenchmarkChanNonblocking
export function benchmark_chan_nonblocking(mutable b: &testing::B) {
    let myc = Channel<integer>::new()
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            wait race {
                myc.receive() => {
                }
                _ => {
                }
            }
        }
    })
}

//go:linkname benchmark_select_uncontended runtime.BenchmarkSelectUncontended
export function benchmark_select_uncontended(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        let myc1 = Channel<integer>::new(1)
        let myc2 = Channel<integer>::new(1)
        myc1.send(0)
        while pb.next() {
            wait race {
                myc1.receive() => {
                    myc2.send(0)
                }
                myc2.receive() => {
                    myc1.send(0)
                }
            }
        }
    })
}

//go:linkname benchmark_select_sync_contended runtime.BenchmarkSelectSyncContended
export function benchmark_select_sync_contended(mutable b: &testing::B) {
    let myc1 = Channel<integer>::new()
    let myc2 = Channel<integer>::new()
    let myc3 = Channel<integer>::new()
    let done = Channel<integer>::new()
    b.run_parallel(function(mutable pb: &testing::PB) {
        concurrently { function() {
            loop {
                wait race {
                    myc1.send(0) => {
                    }
                    myc2.send(0) => {
                    }
                    myc3.send(0) => {
                    }
                    done.receive() => {
                        return
                    }
                }
            }
        }() }
        while pb.next() {
            wait race {
                myc1.receive() => {
                }
                myc2.receive() => {
                }
                myc3.receive() => {
                }
            }
        }
    })
    done.close()
}

//go:linkname benchmark_select_async_contended runtime.BenchmarkSelectAsyncContended
export function benchmark_select_async_contended(mutable b: &testing::B) {
    let procs = runtime::gomaxprocs(0)
    let myc1 = Channel<integer>::new(procs)
    let myc2 = Channel<integer>::new(procs)
    b.run_parallel(function(mutable pb: &testing::PB) {
        myc1.send(0)
        while pb.next() {
            wait race {
                myc1.receive() => {
                    myc2.send(0)
                }
                myc2.receive() => {
                    myc1.send(0)
                }
            }
        }
    })
}

//go:linkname benchmark_select_nonblock runtime.BenchmarkSelectNonblock
export function benchmark_select_nonblock(mutable b: &testing::B) {
    let myc1 = Channel<integer>::new()
    let myc2 = Channel<integer>::new()
    let myc3 = Channel<integer>::new(1)
    let myc4 = Channel<integer>::new(1)
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            wait race {
                myc1.receive() => {
                }
                _ => {
                }
            }
            wait race {
                myc2.send(0) => {
                }
                _ => {
                }
            }
            wait race {
                myc3.receive() => {
                }
                _ => {
                }
            }
            wait race {
                myc4.send(0) => {
                }
                _ => {
                }
            }
        }
    })
}

//go:linkname benchmark_chan_uncontended runtime.BenchmarkChanUncontended
export function benchmark_chan_uncontended(mutable b: &testing::B) {
    const C = 100
    b.run_parallel(function(mutable pb: &testing::PB) {
        let myc = Channel<integer>::new(C)
        while pb.next() {
            {
                let mutable i = 0
                while i < C {
                    myc.send(0)
                    i += 1
                }
            }
            {
                let mutable i = 0
                while i < C {
                    myc.receive()
                    i += 1
                }
            }
        }
    })
}

//go:linkname benchmark_chan_contended runtime.BenchmarkChanContended
export function benchmark_chan_contended(mutable b: &testing::B) {
    const C = 100
    let myc = Channel<integer>::new(C * runtime::gomaxprocs(0))
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            {
                let mutable i = 0
                while i < C {
                    myc.send(0)
                    i += 1
                }
            }
            {
                let mutable i = 0
                while i < C {
                    myc.receive()
                    i += 1
                }
            }
        }
    })
}

//go:linkname benchmark_chan_sync_inner runtime.benchmarkChanSync
function benchmark_chan_sync_inner(b: &testing::B, work: integer) {
    const CALLS_PER_SCHED = 1000
    let procs = 2
    let mutable n = (b.n / CALLS_PER_SCHED / procs * procs) as int32
    let c = Channel<boolean>::new(procs)
    let myc = Channel<integer>::new()
    {
        let mutable p = 0
        while p < procs {
            concurrently { function() {
                loop {
                    let i = atomic::add_int32(&n, -1)
                    if i < 0 {
                        break
                    }
                    {
                        let mutable g = 0
                        while g < CALLS_PER_SCHED {
                            if i % 2 == 0 {
                                myc.receive()
                                local_work(work)
                                myc.send(0)
                                local_work(work)
                            } else {
                                myc.send(0)
                                local_work(work)
                                myc.receive()
                                local_work(work)
                            }
                            g += 1
                        }
                    }
                }
                c.send(true)
            }() }
            p += 1
        }
    }
    {
        let mutable p = 0
        while p < procs {
            c.receive()
            p += 1
        }
    }
}

//go:linkname benchmark_chan_sync runtime.BenchmarkChanSync
export function benchmark_chan_sync(b: &testing::B) {
    benchmark_chan_sync_inner(b, 0)
}

//go:linkname benchmark_chan_sync_work runtime.BenchmarkChanSyncWork
export function benchmark_chan_sync_work(b: &testing::B) {
    benchmark_chan_sync_inner(b, 1000)
}

//go:linkname benchmark_chan_prod_cons runtime.benchmarkChanProdCons
function benchmark_chan_prod_cons(b: &testing::B, chan_size: integer, local_work: integer) {
    const CALLS_PER_SCHED = 1000
    let procs = runtime::gomaxprocs(-1)
    let mutable n = (b.n / CALLS_PER_SCHED) as int32
    let c = Channel<boolean>::new(2 * procs)
    let myc = Channel<integer>::new(chan_size)
    {
        let mutable p = 0
        while p < procs {
            concurrently { function() {
                let mutable foo = 0
                while atomic::add_int32(&n, -1) >= 0 {
                    {
                        let mutable g = 0
                        while g < CALLS_PER_SCHED {
                            {
                                let mutable i = 0
                                while i < local_work {
                                    foo *= 2
                                    foo /= 2
                                    i += 1
                                }
                            }
                            myc.send(1)
                            g += 1
                        }
                    }
                }
                myc.send(0)
                c.send(foo == 42)
            }() }
            concurrently { function() {
                let mutable foo = 0
                loop {
                    let v = myc.receive()
                    if v == 0 {
                        break
                    }
                    {
                        let mutable i = 0
                        while i < local_work {
                            foo *= 2
                            foo /= 2
                            i += 1
                        }
                    }
                }
                c.send(foo == 42)
            }() }
            p += 1
        }
    }
    {
        let mutable p = 0
        while p < procs {
            c.receive()
            c.receive()
            p += 1
        }
    }
}

//go:linkname benchmark_chan_prod_cons0 runtime.BenchmarkChanProdCons0
export function benchmark_chan_prod_cons0(b: &testing::B) {
    benchmark_chan_prod_cons(b, 0, 0)
}

//go:linkname benchmark_chan_prod_cons10 runtime.BenchmarkChanProdCons10
export function benchmark_chan_prod_cons10(b: &testing::B) {
    benchmark_chan_prod_cons(b, 10, 0)
}

//go:linkname benchmark_chan_prod_cons100 runtime.BenchmarkChanProdCons100
export function benchmark_chan_prod_cons100(b: &testing::B) {
    benchmark_chan_prod_cons(b, 100, 0)
}

//go:linkname benchmark_chan_prod_cons_work0 runtime.BenchmarkChanProdConsWork0
export function benchmark_chan_prod_cons_work0(b: &testing::B) {
    benchmark_chan_prod_cons(b, 0, 100)
}

//go:linkname benchmark_chan_prod_cons_work10 runtime.BenchmarkChanProdConsWork10
export function benchmark_chan_prod_cons_work10(b: &testing::B) {
    benchmark_chan_prod_cons(b, 10, 100)
}

//go:linkname benchmark_chan_prod_cons_work100 runtime.BenchmarkChanProdConsWork100
export function benchmark_chan_prod_cons_work100(b: &testing::B) {
    benchmark_chan_prod_cons(b, 100, 100)
}

//go:linkname benchmark_select_prod_cons runtime.BenchmarkSelectProdCons
export function benchmark_select_prod_cons(b: &testing::B) {
    const CALLS_PER_SCHED = 1000
    let procs = runtime::gomaxprocs(-1)
    let mutable n = (b.n / CALLS_PER_SCHED) as int32
    let c = Channel<boolean>::new(2 * procs)
    let myc = Channel<integer>::new(128)
    let myclose = Channel<boolean>::new()
    {
        let mutable p = 0
        while p < procs {
            concurrently { function() {
                let mutable foo = 0
                let mytimer = time::after(time::HOUR)
                while atomic::add_int32(&n, -1) >= 0 {
                    {
                        let mutable g = 0
                        while g < CALLS_PER_SCHED {
                            {
                                let mutable i = 0
                                while i < 100 {
                                    foo *= 2
                                    foo /= 2
                                    i += 1
                                }
                            }
                            wait race {
                                myc.send(1) => {
                                }
                                mytimer.receive() => {
                                }
                                myclose.receive() => {
                                }
                            }
                            g += 1
                        }
                    }
                }
                myc.send(0)
                c.send(foo == 42)
            }() }
            concurrently { function() {
                let mutable foo = 0
                let mytimer = time::after(time::HOUR)
                label 'loop:
                loop {
                    wait race {
                        let v = myc.receive() => {
                            if v == 0 {
                                break 'loop
                            }
                        }
                        mytimer.receive() => {
                        }
                        myclose.receive() => {
                        }
                    }
                    {
                        let mutable i = 0
                        while i < 100 {
                            foo *= 2
                            foo /= 2
                            i += 1
                        }
                    }
                }
                c.send(foo == 42)
            }() }
            p += 1
        }
    }
    {
        let mutable p = 0
        while p < procs {
            c.receive()
            c.receive()
            p += 1
        }
    }
}

//go:linkname benchmark_receive_data_from_closed_chan runtime.BenchmarkReceiveDataFromClosedChan
export function benchmark_receive_data_from_closed_chan(mutable b: &testing::B) {
    let count = b.n
    let ch = Channel<struct {}>::new(count)
    {
        let mutable i = 0
        while i < count {
            ch.send(struct {})
            i += 1
        }
    }
    ch.close()
    b.reset_timer()
    for _ in ch {
    }
}

//go:linkname benchmark_chan_creation runtime.BenchmarkChanCreation
export function benchmark_chan_creation(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            let myc = Channel<integer>::new(1)
            myc.send(0)
            myc.receive()
        }
    })
}

//go:linkname benchmark_chan_sem runtime.BenchmarkChanSem
export function benchmark_chan_sem(mutable b: &testing::B) {
    struct Empty {}
    let myc = Channel<Empty>::new(runtime::gomaxprocs(0))
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            myc.send(Empty {})
            myc.receive()
        }
    })
}

//go:linkname benchmark_chan_popular runtime.BenchmarkChanPopular
export function benchmark_chan_popular(b: &testing::B) {
    const N = 1000
    let c = Channel<boolean>::new()
    let mutable a: [Channel<boolean>] = nil
    let mutable wg = sync::WaitGroup {}
    wg.add(N)
    {
        let mutable j = 0
        while j < N {
            let d = Channel<boolean>::new()
            a = a.appending(d)
            concurrently { function() {
                {
                    let mutable i = 0
                    while i < b.n {
                        wait race {
                            c.receive() => {
                            }
                            d.receive() => {
                            }
                        }
                        i += 1
                    }
                }
                wg.done()
            }() }
            j += 1
        }
    }
    {
        let mutable i = 0
        while i < b.n {
            for d in a {
                d.send(true)
            }
            i += 1
        }
    }
    wg.wait()
}

//go:linkname benchmark_chan_closed runtime.BenchmarkChanClosed
export function benchmark_chan_closed(mutable b: &testing::B) {
    let c = Channel<struct {}>::new()
    c.close()
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            wait race {
                c.receive() => {
                }
                _ => {
                    b.error("Unreachable")
                }
            }
        }
    })
}

//go:linkname always_false runtime.alwaysFalse
let always_false = false

//go:linkname work_sink runtime.workSink
let mutable work_sink = 0

//go:linkname local_work runtime.localWork
function local_work(w: integer) {
    let mutable foo = 0
    {
        let mutable i = 0
        while i < w {
            foo /= foo + 1
            i += 1
        }
    }
    if always_false {
        work_sink += foo
    }
}
