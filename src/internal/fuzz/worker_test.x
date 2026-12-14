// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/fuzz/worker_test.go
module fuzz

import context
import errors
import flag
import fmt
import internal.race
import io
import os
import os.signal
import reflect
import strconv
import testing
import time

let benchmark_worker_flag = flag::bool("benchmarkworker", false, "")

export function test_main(mutable m: &testing::M) {
    flag::parse()
    if *benchmark_worker_flag {
        run_benchmark_worker()
        return
    }
    os::exit(m.run())
}

export function benchmark_worker_fuzz_overhead(mutable b: &testing::B) {
    if race::ENABLED {
        b.common.skip("TODO(48504): fix and re-enable")
    }
    let orig_env = os::getenv("GODEBUG")
    defer function() {
        os::setenv("GODEBUG", orig_env)
    }()
    os::setenv("GODEBUG", fmt::sprintf("%s,fuzzseed=123", orig_env))
    let mutable ws = &WorkerServer { fuzz_fn: function(_: CorpusEntry) -> (time::Duration, Error) {
        return (time::SECOND, nil)
    }, worker_comm: WorkerComm { mem_mu: Channel<&SharedMem>::new(1) } }
    let (mutable mem, err) = shared_mem_temp_file(WORKER_SHARED_MEM_SIZE)
    if err != nil {
        b.common.fatalf("failed to create temporary shared memory file: %s", err)
    }
    defer function() {
        {
            let err = mem.close()
            if err != nil {
                b.common.error(err)
            }
        }
    }()
    let initial_val: [any] = [([byte])::with_length(32)]
    let encoded_vals = marshal_corpus_file(initial_val...)
    mem.set_value(encoded_vals)
    ws.worker_comm.mem_mu.send(mem)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            ws.m = new_mutator()
            mem.set_value(encoded_vals)
            mem.header().count = 0
            ws.fuzz(context::background(), FuzzArgs { limit: 1 })
            i += 1
        }
    }
}

// benchmark_worker_ping acts as the coordinator and measures the time it takes
// a worker to respond to N pings. This is a rough measure of our RPC latency.
export function benchmark_worker_ping(mutable b: &testing::B) {
    if race::ENABLED {
        b.common.skip("TODO(48504): fix and re-enable")
    }
    b.set_parallelism(1)
    let mutable w = new_worker_for_test(b)
    {
        let mutable i = 0
        while i < b.n {
            {
                let err = w.client.ping(context::background())
                if err != nil {
                    b.common.fatal(err)
                }
            }
            i += 1
        }
    }
}

// benchmark_worker_fuzz acts as the coordinator and measures the time it takes
// a worker to mutate a given input and call a trivial fuzz function N times.
export function benchmark_worker_fuzz(mutable b: &testing::B) {
    if race::ENABLED {
        b.common.skip("TODO(48504): fix and re-enable")
    }
    b.set_parallelism(1)
    let mutable w = new_worker_for_test(b)
    let mutable entry = CorpusEntry { values: [nil as [byte]] }
    entry.data = marshal_corpus_file(entry.values...)
    {
        let mutable i = 0 as int64
        while i < b.n as int64 {
            let args = FuzzArgs { limit: (b.n as int64) - i, timeout: WORKER_FUZZ_DURATION }
            let (_, resp, _, err) = w.client.fuzz(context::background(), entry, args)
            if err != nil {
                b.common.fatal(err)
            }
            if resp.err != "" {
                b.common.fatal(resp.err)
            }
            if resp.count == 0 {
                b.common.fatal("worker did not make progress")
            }
            i += resp.count
        }
    }
}

// new_worker_for_test creates and starts a worker process for testing or
// benchmarking. The worker process calls RunFuzzWorker, which responds to
// RPC messages until it's stopped. The process is stopped and cleaned up
// automatically when the test is done.
function new_worker_for_test(tb: testing::TB) -> &Worker {
    tb.helper()
    let (c, mutable err) = new_coordinator(CoordinateFuzzingOpts { types: [reflect::type_of(nil as [byte])], log: io::discard })
    if err != nil {
        tb.fatal(err)
    }
    let dir = ""
    let bin_path = os::args[0]
    let args = os::args[1..].appending("-benchmarkworker")
    let env = os::environ()
    let mutable w: &Worker = nil
    (w, err) = new_worker(c, dir, bin_path, args, env)
    if err != nil {
        tb.fatal(err)
    }
    tb.cleanup(function() {
        {
            let err = w.cleanup()
            if err != nil {
                tb.error(err)
            }
        }
    })
    {
        let err = w.start_and_ping(context::background())
        if err != nil {
            tb.fatal(err)
        }
    }
    tb.cleanup(function() {
        {
            let err = w.stop()
            if err != nil {
                tb.error(err)
            }
        }
    })
    return w
}

function run_benchmark_worker() {
    let (ctx, cancel) = signal::notify_context(context::background(), os::interrupt)
    defer cancel()
    let fn = function(_: CorpusEntry) -> Error {
        return nil
    }
    {
        let err = run_fuzz_worker(ctx, fn)
        if err != nil and err != ctx.err() {
            panic(err)
        }
    }
}

export function benchmark_worker_minimize(mutable b: &testing::B) {
    if race::ENABLED {
        b.common.skip("TODO(48504): fix and re-enable")
    }
    let mutable ws = &WorkerServer { worker_comm: WorkerComm { mem_mu: Channel<&SharedMem>::new(1) } }
    let (mutable mem, err) = shared_mem_temp_file(WORKER_SHARED_MEM_SIZE)
    if err != nil {
        b.common.fatalf("failed to create temporary shared memory file: %s", err)
    }
    defer function() {
        {
            let err = mem.close()
            if err != nil {
                b.common.error(err)
            }
        }
    }()
    ws.worker_comm.mem_mu.send(mem)
    let bytes = ([byte])::with_length(1024)
    let ctx = context::background()
    {
        let mutable sz = 1
        while sz <= bytes.length() {
            let input: [any] = [bytes[..<sz]]
            let encoded_vals = marshal_corpus_file(input...)
            mem = ws.worker_comm.mem_mu.receive()
            mem.set_value(encoded_vals)
            ws.worker_comm.mem_mu.send(mem)
            b.run(strconv::itoa(sz), function(mutable b: &testing::B) {
                let mutable i = 0
                ws.fuzz_fn = function(_: CorpusEntry) -> (time::Duration, Error) {
                    if i == 0 {
                        i += 1
                        return (time::SECOND, errors::new("initial failure for deflake"))
                    }
                    return (time::SECOND, nil)
                }
                {
                    let mutable i = 0
                    while i < b.n {
                        b.set_bytes(sz as int64)
                        ws.minimize(ctx, MinimizeArgs {})
                        i += 1
                    }
                }
            })
            sz <<= 1
        }
    }
}
