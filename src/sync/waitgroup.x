// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/waitgroup.go
module sync

import internal.race
import internal.synctest
import sync.atomic
import unsafe

// A WaitGroup is a counting semaphore typically used to wait
// for a group of tasks or tasks to finish.
// Typically, a main task will start tasks, each in a new
// task, by calling `WaitGroup.go` and then wait for all tasks to
// complete by calling `WaitGroup.wait`. For example:
// var wg sync.WaitGroup
// wg.Go(task1)
// wg.Go(task2)
// wg.Wait()
// A WaitGroup may also be used for tracking tasks without using Go to
// start new tasks by using `WaitGroup.add` and `WaitGroup.done`.
// The previous example can be rewritten using explicitly created
// tasks along with Add and Done:
// var wg sync.WaitGroup
// wg.Add(1)
// go func() {
// defer wg.Done()
// task1()
// }()
// wg.Add(1)
// go func() {
// defer wg.Done()
// task2()
// }()
// wg.Wait()
// This pattern is common in code that predates `WaitGroup.go`.
// A WaitGroup must not be copied after first use.
export struct WaitGroup {
    no_copy: NoCopy,
    state: atomic::Uint64,
    sema: uint32,
}

// WAIT_GROUP_BUBBLE_FLAG indicates that a WaitGroup is associated with a synctest bubble.
const WAIT_GROUP_BUBBLE_FLAG = 0x8000_0000

// WaitGroup.add adds delta, which may be negative, to the `WaitGroup` task counter.
// If the counter becomes zero, all tasks blocked on `WaitGroup.wait` are released.
// If the counter goes negative, Add panics.
// Callers should prefer `WaitGroup.go`.
// Note that calls with a positive delta that occur when the counter is zero
// must happen before a Wait. Calls with a negative delta, or calls with a
// positive delta that start when the counter is greater than zero, may happen
// at any time.
// Typically this means the calls to Add should execute before the statement
// creating the task or other event to be waited for.
// If a WaitGroup is reused to wait for several independent sets of events,
// new Add calls must happen after all previous Wait calls have returned.
// See the WaitGroup example.
export function (mutable wg: &WaitGroup).add(delta: integer) {
    if race::ENABLED {
        if delta < 0 {
            race::release_merge(wg as unsafe::Pointer)
        }
        race::disable()
        defer race::enable()
    }
    let mutable bubbled = false
    if synctest::is_in_bubble() {
        when synctest::associate(wg) is {
            synctest::UNBUBBLED => {
            }
            synctest::OTHER_BUBBLE => {
                fatal("sync: WaitGroup.Add called from multiple synctest bubbles")
            }
            synctest::CURRENT_BUBBLE => {
                bubbled = true
                let state = wg.state.or(WAIT_GROUP_BUBBLE_FLAG)
                if state != 0 and state & WAIT_GROUP_BUBBLE_FLAG == 0 {
                    fatal("sync: WaitGroup.Add called from inside and outside synctest bubble")
                }
            }
        }
    }
    let state = wg.state.add((delta as uint64) << 32)
    if state & WAIT_GROUP_BUBBLE_FLAG != 0 and not bubbled {
        fatal("sync: WaitGroup.Add called from inside and outside synctest bubble")
    }
    let v = (state >> 32) as int32
    let mutable w = (state & 0x7fffffff) as uint32
    if race::ENABLED and delta > 0 and v == delta as int32 {
        race::read((&wg.sema) as unsafe::Pointer)
    }
    if v < 0 {
        panic("sync: negative WaitGroup counter")
    }
    if w != 0 and delta > 0 and v == delta as int32 {
        panic("sync: WaitGroup misuse: Add called concurrently with Wait")
    }
    if v > 0 or w == 0 {
        return
    }
    if wg.state.load() != state {
        panic("sync: WaitGroup misuse: Add called concurrently with Wait")
    }
    wg.state.store(0)
    if bubbled {
        synctest::disassociate(wg)
    }
    while w != 0 {
        runtime_semrelease(&wg.sema, false, 0)
        w -= 1
    }
}

// WaitGroup.done decrements the `WaitGroup` task counter by one.
// It is equivalent to Add(-1).
// Callers should prefer `WaitGroup.go`.
// In the terminology of [the Go memory model], a call to Done
// "synchronizes before" the return of any Wait call that it unblocks.
// [the Go memory model]: https://go.dev/ref/mem
export function (mutable wg: &WaitGroup).done() {
    wg.add(-1)
}

// WaitGroup.wait blocks until the `WaitGroup` task counter is zero.
export function (mutable wg: &WaitGroup).wait() {
    if race::ENABLED {
        race::disable()
    }
    loop {
        let state = wg.state.load()
        let v = (state >> 32) as int32
        let w = (state & 0x7fffffff) as uint32
        if v == 0 {
            if race::ENABLED {
                race::enable()
                race::acquire(wg as unsafe::Pointer)
            }
            if w == 0 and state & WAIT_GROUP_BUBBLE_FLAG != 0 and synctest::is_associated(wg) {
                if wg.state.compare_and_swap(state, 0) {
                    synctest::disassociate(wg)
                }
            }
            return
        }
        if wg.state.compare_and_swap(state, state + 1) {
            if race::ENABLED and w == 0 {
                race::write((&wg.sema) as unsafe::Pointer)
            }
            let mutable synctest_durable = false
            if state & WAIT_GROUP_BUBBLE_FLAG != 0 and synctest::is_in_bubble() {
                if race::ENABLED {
                    race::enable()
                }
                if synctest::is_associated(wg) {
                    synctest_durable = true
                }
                if race::ENABLED {
                    race::disable()
                }
            }
            runtime_semacquire_wait_group(&wg.sema, synctest_durable)
            let is_reset = wg.state.load() != 0
            if race::ENABLED {
                race::enable()
                race::acquire(wg as unsafe::Pointer)
            }
            if is_reset {
                panic("sync: WaitGroup is reused before previous Wait has returned")
            }
            return
        }
    }
}

// WaitGroup.go calls f in a new task and adds that task to the `WaitGroup`.
// When f returns, the task is removed from the WaitGroup.
// The function f must not panic.
// If the WaitGroup is empty, Go must happen before a `WaitGroup.wait`.
// Typically, this simply means Go is called to start tasks before Wait is called.
// If the WaitGroup is not empty, Go may happen at any time.
// This means a task started by Go may itself call Go.
// If a WaitGroup is reused to wait for several independent sets of tasks,
// new Go calls must happen after all previous Wait calls have returned.
// In the terminology of [the Go memory model], the return from f
// "synchronizes before" the return of any Wait call that it unblocks.
// [the Go memory model]: https://go.dev/ref/mem
export function (mutable wg: &WaitGroup).go(f: () -> unit) {
    wg.add(1)
    concurrently { function() {
        defer function() {
            {
                let x = recover()
                if x != nil {
                    panic(x)
                }
            }
            wg.done()
        }()
        f()
    }() }
}
