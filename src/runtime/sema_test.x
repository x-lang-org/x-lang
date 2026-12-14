// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/sema_test.go
module runtime_test

import fmt
import runtime as .
import sync
import sync.atomic
import testing
import unsafe as _

//go:linkname test_sema_handoff runtime.TestSemaHandoff
// test_sema_handoff checks that when semrelease+handoff is
// requested, the G that releases the semaphore yields its
// P directly to the first waiter in line.
// See issue 33747 for discussion.
export function test_sema_handoff(mutable t: &testing::T) {
    const ITER = 10000
    let mutable ok = 0
    {
        let mutable i = 0
        while i < ITER {
            if test_sema_handoff_inner() {
                ok += 1
            }
            i += 1
        }
    }
    if ok < ITER * 2 / 3 {
        t.fatal("direct handoff < 2/3:", ok, ITER)
    }
}

//go:linkname test_sema_handoff1 runtime.TestSemaHandoff1
export function test_sema_handoff1(mutable t: &testing::T) {
    if gomaxprocs(-1) <= 1 {
        t.skip("GOMAXPROCS <= 1")
    }
    defer gomaxprocs(gomaxprocs(-1))
    gomaxprocs(1)
    test_sema_handoff(t)
}

//go:linkname test_sema_handoff2 runtime.TestSemaHandoff2
export function test_sema_handoff2(mutable t: &testing::T) {
    if gomaxprocs(-1) <= 2 {
        t.skip("GOMAXPROCS <= 2")
    }
    defer gomaxprocs(gomaxprocs(-1))
    gomaxprocs(2)
    test_sema_handoff(t)
}

//go:linkname test_sema_handoff_inner runtime.testSemaHandoff
function test_sema_handoff_inner() -> boolean {
    let mutable sema: uint32 = 0
    let mutable res: uint32 = 0
    let done = Channel<struct {}>::new()
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < gomaxprocs(-1) {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                loop {
                    wait race {
                        done.receive() => {
                            return
                        }
                        _ => {
                        }
                    }
                    gosched()
                }
            }() }
            i += 1
        }
    }
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        semacquire(&sema)
        atomic::compare_and_swap_uint32(&res, 0, 1)
        semrelease1(&sema, true, 0)
        done.close()
    }() }
    while sem_nwait(&sema) == 0 {
        gosched()
    }
    semrelease1(&sema, true, 0)
    atomic::compare_and_swap_uint32(&res, 0, 2)
    wg.wait()
    return res == 1
}

//go:linkname benchmark_sem_table runtime.BenchmarkSemTable
export function benchmark_sem_table(mutable b: &testing::B) {
    for n in [1000, 2000, 4000, 8000] {
        b.run(fmt::sprintf("OneAddrCollision/n=%d", n), function(mutable b: &testing::B) {
            let tab = escape(&SemTable::zero())
            let mutable u = ([uint32])::with_length(sem_table_size + 1)
            b.reset_timer()
            {
                let mutable j = 0
                while j < b.n {
                    {
                        let mutable i = 0
                        while i < n {
                            if i < n / 2 {
                                tab.enqueue(&u[0])
                            } else {
                                tab.enqueue(&u[sem_table_size])
                            }
                            i += 1
                        }
                    }
                    {
                        let mutable i = 0
                        while i < n {
                            let mutable ok: boolean = false
                            if i < n / 2 {
                                ok = tab.dequeue(&u[0])
                            } else {
                                ok = tab.dequeue(&u[sem_table_size])
                            }
                            if not ok {
                                b.fatal("failed to dequeue")
                            }
                            i += 1
                        }
                    }
                    j += 1
                }
            }
        })
        b.run(fmt::sprintf("ManyAddrCollision/n=%d", n), function(mutable b: &testing::B) {
            let tab = escape(&SemTable::zero())
            let mutable u = ([uint32])::with_length(n * sem_table_size)
            b.reset_timer()
            {
                let mutable j = 0
                while j < b.n {
                    {
                        let mutable i = 0
                        while i < n {
                            tab.enqueue(&u[i * sem_table_size])
                            i += 1
                        }
                    }
                    {
                        let mutable i = 0
                        while i < n {
                            if not tab.dequeue(&u[i * sem_table_size]) {
                                b.fatal("failed to dequeue")
                            }
                            i += 1
                        }
                    }
                    j += 1
                }
            }
        })
    }
}
