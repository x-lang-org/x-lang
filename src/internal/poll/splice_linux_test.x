// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/splice_linux_test.go
module poll_test

import internal.poll
import runtime
import sync
import sync.atomic
import testing
import time
import unsafe as _

//go:linkname close_hook internal/poll.closeHook
let mutable close_hook: atomic::Value

function init() {
    let close_func = poll::close_func
    poll::close_func = function(fd: integer) -> Error {
        {
            let v = close_hook.load()
            if v != nil {
                {
                    let hook = assert_as<(integer) -> unit>(v)
                    if hook != nil {
                        hook(fd)
                    }
                }
            }
        }
        return close_func(fd)
    }
}

//go:linkname test_splice_pipe_pool internal/poll.TestSplicePipePool
export function test_splice_pipe_pool(mutable t: &testing::T) {
    const N = 64
    let mutable p: &poll::SplicePipe = any::zero()
    let mutable ps: [&poll::SplicePipe] = nil
    let mutable all_f_ds: [integer] = nil
    let mutable pending_f_ds = sync::Map {}
    let mutable err: Error = nil
    close_hook.store(function(fd: integer) {
        pending_f_ds.delete(fd)
    })
    t.cleanup(function() {
        close_hook.store(nil as (integer) -> unit)
    })
    {
        let mutable i = 0
        while i < N {
            (p, err) = poll::get_pipe()
            if err != nil {
                t.skipf("failed to create pipe due to error(%v), skip this test", err)
            }
            let (_, pwfd) = poll::get_pipe_fds(p)
            all_f_ds = all_f_ds.appending(pwfd)
            pending_f_ds.store(pwfd, struct {})
            ps = ps.appending(p)
            i += 1
        }
    }
    for _range_v in ps {
        p = _range_v
        poll::put_pipe(p)
    }
    ps = nil
    p = nil
    let mutable timeout = 5 * time::MINUTE
    {
        let (deadline, ok) = t.deadline()
        if ok {
            timeout = time::until(deadline)
            timeout -= timeout / 10
        }
    }
    let mutable expired_time = time::new_timer(timeout)
    defer expired_time.stop()
    loop {
        runtime::gc()
        time::sleep(10 * time::MILLISECOND)
        let mutable leaked_f_ds: [integer] = nil
        pending_f_ds.range(function(k: any, v: any) -> boolean {
            leaked_f_ds = leaked_f_ds.appending(assert_as<integer>(k))
            return true
        })
        if leaked_f_ds.length() == 0 {
            break
        }
        wait race {
            expired_time.c.receive() => {
                t.logf("all descriptors: %v", all_f_ds)
                t.fatalf("leaked descriptors: %v", leaked_f_ds)
            }
            _ => {
            }
        }
    }
}

//go:linkname benchmark_splice_pipe internal/poll.BenchmarkSplicePipe
export function benchmark_splice_pipe(mutable b: &testing::B) {
    b.run("SplicePipeWithPool", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                let (p, err) = poll::get_pipe()
                if err != nil {
                    i += 1
                    continue
                }
                poll::put_pipe(p)
                i += 1
            }
        }
    })
    b.run("SplicePipeWithoutPool", function(mutable b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                let p = poll::new_pipe()
                if p == nil {
                    b.skip("newPipe returned nil")
                }
                poll::destroy_pipe(p)
                i += 1
            }
        }
    })
}

//go:linkname benchmark_splice_pipe_pool_parallel internal/poll.BenchmarkSplicePipePoolParallel
export function benchmark_splice_pipe_pool_parallel(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            let (p, err) = poll::get_pipe()
            if err != nil {
                continue
            }
            poll::put_pipe(p)
        }
    })
}

//go:linkname benchmark_splice_pipe_native_parallel internal/poll.BenchmarkSplicePipeNativeParallel
export function benchmark_splice_pipe_native_parallel(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            let p = poll::new_pipe()
            if p == nil {
                b.skip("newPipe returned nil")
            }
            poll::destroy_pipe(p)
        }
    })
}
