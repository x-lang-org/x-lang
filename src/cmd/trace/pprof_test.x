// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/trace/pprof_test.go
module main

import bytes
import net.http
import os
import runtime.trace
import strings
import testing
import testing.synctest
import time
import internal.trace as itrace
import internal.trace.testtrace
import internal.trace.traceviewer

// Regression test for go.dev/issue/74850.
export function test_syscall_profile74850(mutable t: &testing::T) {
    testtrace::must_have_syscall_events(t)
    let mutable buf = bytes::Buffer {}
    let mutable err = trace::start(&buf)
    if err != nil {
        t.common.fatalf("start tracing: %v", err)
    }
    synctest::test(t, function(t: &testing::T) {
        concurrently { hidden1(t) }
        concurrently { hidden2(t) }
        concurrently { visible(t) }
        synctest::wait()
        time::sleep(1 * time::MILLISECOND)
        synctest::wait()
    })
    trace::stop()
    if t.common.failed() {
        return
    }
    let mutable parsed: &ParsedTrace = nil
    (parsed, err) = parse_trace(&buf, buf.len() as int64)
    if err != nil {
        t.common.fatalf("parsing trace: %v", err)
    }
    let mutable records: [traceviewer::ProfileRecord] = nil
    (records, err) = pprof_by_goroutine(compute_pprof_syscall(), parsed)(&http::Request {})
    if err != nil {
        t.common.fatalf("failed to generate pprof: %v\n", err)
    }
    for r in records {
        t.common.logf("Record: n=%d, total=%v", r.count, r.time)
        for f in r.stack {
            t.common.logf("\t%s", f.func)
            t.common.logf("\t\t%s:%d @ 0x%x", f.file, f.line, f.pc)
        }
    }
    if records.length() == 0 {
        t.common.error("empty profile")
    }
    let want_symbols = ["cmd/trace.visible", "cmd/trace.hidden1", "cmd/trace.hidden2"]
    let mutable have_symbols = ([boolean])::with_length(want_symbols.length())
    for r in records {
        for f in r.stack {
            for (i, s) in want_symbols {
                if strings::contains(f.func, s) {
                    have_symbols[i] = true
                }
            }
        }
    }
    for (i, have) in have_symbols {
        if not have {
            t.common.errorf("expected %s in syscall profile", want_symbols[i])
        }
    }
}

// Regression test: pcsForStack must not panic when the stack has more than
// pprofMaxStack (128) frames. Before the fix, pcs[i] was written before
// checking i >= pcs.length(), causing an index-out-of-range panic.
export function test_fill_p_cs_overflow(mutable t: &testing::T) {
    let mutable pcs: [uint64; 128] = ([uint64; 128])::zero()
    let n = PPROF_MAX_STACK + 10
    let mutable frames = ([itrace::StackFrame])::with_length(n)
    for i in 0..<frames.length() {
        frames[i].pc = (0x1000 + i) as uint64
    }
    let stack = itrace::make_stack(frames)
    pcs_for_stack(stack, &pcs)
    {
        let mutable i = 0
        while i < PPROF_MAX_STACK {
            if pcs[i] != (0x1000 + i) as uint64 {
                t.common.errorf("pcs[%d] = %#x, want %#x", i, pcs[i], 0x1000 + i)
            }
            i += 1
        }
    }
}

function stat(mutable t: &testing::T) {
    let (_, err) = os::stat(".")
    if err != nil {
        t.common.errorf("os.Stat: %v", err)
    }
}

function hidden1(t: &testing::T) {
    stat(t)
}

function hidden2(t: &testing::T) {
    stat(t)
    stat(t)
}

function visible(t: &testing::T) {
    stat(t)
    time::sleep(1 * time::MILLISECOND)
}
