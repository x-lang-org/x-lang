// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/sync/waitgroup_test.x
module sync_test

import bytes
import internal.testenv
import os
import os.exec
import strings
import sync as .
import sync.atomic
import testing
import sync as sync_pkg

function test_wait_group_inner(mutable t: &testing::T, mutable wg1: &WaitGroup, mutable wg2: &WaitGroup) {
    let n = 16
    wg1.add(n)
    wg2.add(n)
    let exited = Channel<boolean>::new(n)
    {
        let mutable i = 0
        while i != n {
            concurrently { function() {
                wg1.done()
                wg2.wait()
                exited.send(true)
            }() }
            i += 1
        }
    }
    wg1.wait()
    {
        let mutable i = 0
        while i != n {
            wait race {
                exited.receive() => {
                    t.fatal("WaitGroup released group too soon")
                }
                _ => {
                }
            }
            wg2.done()
            i += 1
        }
    }
    {
        let mutable i = 0
        while i != n {
            exited.receive()
            i += 1
        }
    }
}

export function test_wait_group(t: &testing::T) {
    let wg1 = &WaitGroup {}
    let wg2 = &WaitGroup {}
    {
        let mutable i = 0
        while i != 8 {
            test_wait_group_inner(t, wg1, wg2)
            i += 1
        }
    }
}

export function test_wait_group_misuse(mutable t: &testing::T) {
    defer function() {
        let err = recover()
        if err != "sync: negative WaitGroup counter" {
            t.fatalf("Unexpected panic: %#v", err)
        }
    }()
    let mutable wg = &WaitGroup {}
    wg.add(1)
    wg.done()
    wg.done()
    t.fatal("Should panic")
}

export function test_wait_group_race(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 1000 {
            let mutable wg = &WaitGroup {}
            let n = &int32::zero()
            wg.add(1)
            concurrently { function() {
                atomic::add_int32(n, 1)
                wg.done()
            }() }
            wg.add(1)
            concurrently { function() {
                atomic::add_int32(n, 1)
                wg.done()
            }() }
            wg.wait()
            if atomic::load_int32(n) != 2 {
                t.fatal("Spurious wakeup from Wait")
            }
            i += 1
        }
    }
}

export function test_wait_group_align(t: &testing::T) {
    struct X {
        x: byte,
        wg: WaitGroup,
    }
    let mutable x = X {}
    x.wg.add(1)
    concurrently { function(mutable x: &X) {
        x.wg.done()
    }(&x) }
    x.wg.wait()
}

export function test_wait_group_go(mutable t: &testing::T) {
    let mutable wg = &WaitGroup {}
    let mutable i: integer = 0
    wg.go(function() {
        i += 1
    })
    wg.wait()
    if i != 1 {
        t.fatalf("got %d, want 1", i)
    }
}

// This test ensures that an unhandled panic in a Go task terminates
// the process without causing Wait to unblock; previously there was a race.
export function test_issue76126(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    if os::getenv("SYNC_TEST_CHILD") != "1" {
        let mutable cmd = exec::command(os::args[0], "-test.run=^test_issue76126$")
        cmd.env = os::environ().appending("SYNC_TEST_CHILD=1")
        let mutable buf = &bytes::Buffer {}
        cmd.stderr = buf
        cmd.run()
        let got = buf.string()
        if not strings::contains(got, "panic: test") {
            t.errorf("missing panic: test\n%s", got)
        }
        return
    }
    let mutable wg: WaitGroup = sync_pkg::WaitGroup {}
    wg.go(function() {
        panic("test")
    })
    wg.wait()
    panic("Wait returned")
}

export function benchmark_wait_group_uncontended(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable wg = PaddedWaitGroup_waitgroup_test_0 {}
        while pb.next() {
            wg.wait_group.add(1)
            wg.wait_group.done()
            wg.wait_group.wait()
        }
    })
}

function benchmark_wait_group_add_done_inner(mutable b: &testing::B, local_work: integer) {
    let mutable wg: WaitGroup = sync_pkg::WaitGroup {}
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable foo = 0
        while pb.next() {
            wg.add(1)
            {
                let mutable i = 0
                while i < local_work {
                    foo *= 2
                    foo /= 2
                    i += 1
                }
            }
            wg.done()
        }
        _ = foo
    })
}

export function benchmark_wait_group_add_done(b: &testing::B) {
    benchmark_wait_group_add_done_inner(b, 0)
}

export function benchmark_wait_group_add_done_work(b: &testing::B) {
    benchmark_wait_group_add_done_inner(b, 100)
}

function benchmark_wait_group_wait_inner(mutable b: &testing::B, local_work: integer) {
    let mutable wg: WaitGroup = sync_pkg::WaitGroup {}
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable foo = 0
        while pb.next() {
            wg.wait()
            {
                let mutable i = 0
                while i < local_work {
                    foo *= 2
                    foo /= 2
                    i += 1
                }
            }
        }
        _ = foo
    })
}

export function benchmark_wait_group_wait(b: &testing::B) {
    benchmark_wait_group_wait_inner(b, 0)
}

export function benchmark_wait_group_wait_work(b: &testing::B) {
    benchmark_wait_group_wait_inner(b, 100)
}

export function benchmark_wait_group_actually_wait(mutable b: &testing::B) {
    b.report_allocs()
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            let mutable wg: WaitGroup = sync_pkg::WaitGroup {}
            wg.add(1)
            concurrently { function() {
                wg.done()
            }() }
            wg.wait()
        }
    })
}

struct PaddedWaitGroup_waitgroup_test_0 {
    export wait_group: WaitGroup,
    pad: [uint8; 128],
}

export function (self_recv: &PaddedWaitGroup_waitgroup_test_0).add(delta: integer) {
    self_recv.wait_group.add(delta)
}

export function (self_recv: &PaddedWaitGroup_waitgroup_test_0).done() {
    self_recv.wait_group.done()
}

export function (self_recv: &PaddedWaitGroup_waitgroup_test_0).go(f: () -> unit) {
    self_recv.wait_group.go(f)
}

export function (self_recv: &PaddedWaitGroup_waitgroup_test_0).wait() {
    self_recv.wait_group.wait()
}
