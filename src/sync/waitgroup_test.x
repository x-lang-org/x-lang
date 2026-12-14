// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/waitgroup_test.go
module sync_test

import bytes
import internal.testenv
import os
import os.exec
import strings
import sync as .
import sync.atomic
import testing
import unsafe as _

//go:linkname test_wait_group_inner sync.testWaitGroup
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

//go:linkname test_wait_group sync.TestWaitGroup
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

//go:linkname test_wait_group_misuse sync.TestWaitGroupMisuse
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

//go:linkname test_wait_group_race sync.TestWaitGroupRace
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

//go:linkname test_wait_group_align sync.TestWaitGroupAlign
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

//go:linkname test_wait_group_go sync.TestWaitGroupGo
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

//go:linkname test_issue76126 sync.TestIssue76126
// This test ensures that an unhandled panic in a Go task terminates
// the process without causing Wait to unblock; previously there was a race.
export function test_issue76126(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    if os::getenv("SYNC_TEST_CHILD") != "1" {
        let mutable cmd = exec::command(os::args[0], "-test.run=^TestIssue76126$")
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
    let mutable wg: WaitGroup = sync::WaitGroup {}
    wg.go(function() {
        panic("test")
    })
    wg.wait()
    panic("Wait returned")
}

//go:linkname benchmark_wait_group_uncontended sync.BenchmarkWaitGroupUncontended
export function benchmark_wait_group_uncontended(mutable b: &testing::B) {
    struct PaddedWaitGroup {
        export wait_group: WaitGroup,
        pad: [uint8; 128],
    }
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable wg = PaddedWaitGroup {}
        while pb.next() {
            wg.wait_group.add(1)
            wg.wait_group.done()
            wg.wait_group.wait()
        }
    })
}

//go:linkname benchmark_wait_group_add_done_inner sync.benchmarkWaitGroupAddDone
function benchmark_wait_group_add_done_inner(mutable b: &testing::B, local_work: integer) {
    let mutable wg: WaitGroup = sync::WaitGroup {}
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

//go:linkname benchmark_wait_group_add_done sync.BenchmarkWaitGroupAddDone
export function benchmark_wait_group_add_done(b: &testing::B) {
    benchmark_wait_group_add_done_inner(b, 0)
}

//go:linkname benchmark_wait_group_add_done_work sync.BenchmarkWaitGroupAddDoneWork
export function benchmark_wait_group_add_done_work(b: &testing::B) {
    benchmark_wait_group_add_done_inner(b, 100)
}

//go:linkname benchmark_wait_group_wait_inner sync.benchmarkWaitGroupWait
function benchmark_wait_group_wait_inner(mutable b: &testing::B, local_work: integer) {
    let mutable wg: WaitGroup = sync::WaitGroup {}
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

//go:linkname benchmark_wait_group_wait sync.BenchmarkWaitGroupWait
export function benchmark_wait_group_wait(b: &testing::B) {
    benchmark_wait_group_wait_inner(b, 0)
}

//go:linkname benchmark_wait_group_wait_work sync.BenchmarkWaitGroupWaitWork
export function benchmark_wait_group_wait_work(b: &testing::B) {
    benchmark_wait_group_wait_inner(b, 100)
}

//go:linkname benchmark_wait_group_actually_wait sync.BenchmarkWaitGroupActuallyWait
export function benchmark_wait_group_actually_wait(mutable b: &testing::B) {
    b.report_allocs()
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            let mutable wg: WaitGroup = sync::WaitGroup {}
            wg.add(1)
            concurrently { function() {
                wg.done()
            }() }
            wg.wait()
        }
    })
}
