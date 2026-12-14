// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// TODO: This test could be implemented on all (most?) UNIXes if we
// added syscall.Tgkill more widely.
// We skip all of these tests under race mode because our test thread
// spends all of its time in the race runtime, which isn't a safe
// point.
//go:build (amd64 || arm64 || loong64 || ppc64 || ppc64le) && linux && !race

// Translated from go1.27.5 src/runtime/debug_test.go
module runtime_test

import fmt
import internal.abi
import internal.asan
import internal.msan
import math
import os
import regexp
import runtime
import runtime.debug
import sync.atomic
import syscall
import testing
import unsafe as _

//go:linkname start_debug_call_worker runtime.startDebugCallWorker
function start_debug_call_worker(mutable t: &testing::T) -> (&runtime::G, () -> unit) {
    let mutable g: &runtime::G = any::zero()
    skip_under_debugger(t)
    if msan::ENABLED or asan::ENABLED {
        t.skip("debugCallV2 is injected erroneously during asan/msan runtime calls; skipping")
    }
    let ogomaxprocs = runtime::gomaxprocs(8)
    let ogcpercent = debug::set_gc_percent(-1)
    runtime::gc()
    let ready = Channel<&runtime::G>::new(1)
    let mutable stop: uint32 = 0
    let done = Channel<Error>::new()
    concurrently { debug_call_worker(ready, &stop, done) }
    g = ready.receive()
    return (g, function() {
        atomic::store_uint32(&stop, 1)
        let err = done.receive()
        if err != nil {
            t.fatal(err)
        }
        runtime::gomaxprocs(ogomaxprocs)
        debug::set_gc_percent(ogcpercent)
    })
}

//go:linkname debug_call_worker runtime.debugCallWorker
function debug_call_worker(ready: Channel<&runtime::G>, stop: &uint32, done: Channel<Error>) {
    runtime::lock_os_thread()
    defer runtime::unlock_os_thread()
    ready.send(runtime::getg())
    let mutable x = 2
    debug_call_worker2(stop, &x)
    if x != 1 {
        done.send(fmt::errorf("want x = 2, got %d; register pointer not adjusted?", x))
    }
    done.close()
}

//go:linkname debug_call_worker2 runtime.debugCallWorker2
// Don't inline this function, since we want to test adjusting
// pointers in the arguments.
//go:noinline
function debug_call_worker2(stop: &uint32, mutable x: &integer) {
    while atomic::load_uint32(stop) == 0 {
        *x += 1
    }
    *x = 1
}

//go:linkname debug_call_t_kill runtime.debugCallTKill
function debug_call_t_kill(tid: integer) -> Error {
    return syscall::tgkill(syscall::getpid(), tid, syscall::SIGTRAP)
}

//go:linkname skip_under_debugger runtime.skipUnderDebugger
// skip_under_debugger skips the current test when running under a
// debugger (specifically if this process has a tracer). This is
// Linux-specific.
function skip_under_debugger(mutable t: &testing::T) {
    let pid = syscall::getpid()
    let (status, err) = os::read_file(fmt::sprintf("/proc/%d/status", pid))
    if err != nil {
        t.logf("couldn't get proc tracer: %s", err)
        return
    }
    let mutable re = regexp::must_compile("TracerPid:\\s+([0-9]+)")
    let sub = re.find_submatch(status)
    if sub == nil {
        t.logf("couldn't find proc tracer PID")
        return
    }
    if sub[1] as string == "0" {
        return
    }
    t.skip("test will deadlock under a debugger")
}

//go:linkname test_debug_call runtime.TestDebugCall
export function test_debug_call(mutable t: &testing::T) {
    let (g, after) = start_debug_call_worker(t)
    defer after()
    struct StackArgs {
        x0: integer,
        x1: float,
        y0_ret: integer,
        y1_ret: float,
    }
    let fn = function(x: integer, y: float) -> (integer, float) {
        return (x + 1, y + 1.0)
    }
    let mutable args: &StackArgs = nil
    let mutable regs = abi::RegArgs {}
    let mutable int_regs = regs.ints[..]
    let mutable float_regs = regs.floats[..]
    let fval = 42.0 as float
    if int_regs.length() > 0 {
        int_regs[0] = 42
        float_regs[0] = math::float64bits(fval)
    } else {
        args = &StackArgs { x0: 42, x1: 42.0 }
    }
    {
        let (_, err) = runtime::inject_debug_call(g, fn, &regs, args, debug_call_t_kill, false)
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable result0: integer = 0
    let mutable result1: float = 0.0
    if int_regs.length() > 0 {
        result0 = int_regs[0] as integer
        result1 = math::float64frombits(float_regs[0])
    } else {
        result0 = args.y0_ret
        result1 = args.y1_ret
    }
    if result0 != 43 {
        t.errorf("want 43, got %d", result0)
    }
    if result1 != fval + 1 {
        t.errorf("want 43, got %f", result1)
    }
}

//go:linkname test_debug_call_large runtime.TestDebugCallLarge
export function test_debug_call_large(mutable t: &testing::T) {
    let (g, after) = start_debug_call_worker(t)
    defer after()
    // Inject a call with a large call frame.
    const N = 128
    let mutable args: struct { in: [integer; N], out: [integer; N] } = struct { in: [integer; 128], out: [integer; 128] } {}
    let fn = function(in: [integer; N]) -> [integer; N] {
        let mutable out: [integer; N] = ([integer; 128])::zero()
        for i in 0..<in.length() {
            out[i] = in[i] + 1
        }
        return out
    }
    let mutable want: [integer; N] = ([integer; 128])::zero()
    for i in 0..<args.in.length() {
        args.in[i] = i
        want[i] = i + 1
    }
    {
        let (_, err) = runtime::inject_debug_call(g, fn, nil, &args, debug_call_t_kill, false)
        if err != nil {
            t.fatal(err)
        }
    }
    if want != args.out {
        t.fatalf("want %v, got %v", want, args.out)
    }
}

//go:linkname test_debug_call_gc runtime.TestDebugCallGC
export function test_debug_call_gc(mutable t: &testing::T) {
    let (g, after) = start_debug_call_worker(t)
    defer after()
    {
        let (_, err) = runtime::inject_debug_call(g, runtime::gc, nil, nil, debug_call_t_kill, false)
        if err != nil {
            t.fatal(err)
        }
    }
}

//go:linkname test_debug_call_grow_stack runtime.TestDebugCallGrowStack
export function test_debug_call_grow_stack(mutable t: &testing::T) {
    let (g, after) = start_debug_call_worker(t)
    defer after()
    {
        let (_, err) = runtime::inject_debug_call(g, function() {
            grow_stack(nil)
        }, nil, nil, debug_call_t_kill, false)
        if err != nil {
            t.fatal(err)
        }
    }
}

//go:linkname debug_call_unsafe_point_worker runtime.debugCallUnsafePointWorker
//go:nosplit
function debug_call_unsafe_point_worker(mutable gpp: &&runtime::G, ready: &uint32, stop: &uint32) {
    runtime::lock_os_thread()
    defer runtime::unlock_os_thread()
    *gpp = runtime::getg()
    while atomic::load_uint32(stop) == 0 {
        atomic::store_uint32(ready, 1)
    }
}

//go:linkname test_debug_call_unsafe_point runtime.TestDebugCallUnsafePoint
export function test_debug_call_unsafe_point(mutable t: &testing::T) {
    skip_under_debugger(t)
    defer runtime::gomaxprocs(runtime::gomaxprocs(8))
    runtime::gc()
    defer debug::set_gc_percent(debug::set_gc_percent(-1))
    let mutable g: &runtime::G = any::zero()
    let mutable ready: uint32 = 0
    let mutable stop: uint32 = 0
    defer atomic::store_uint32(&stop, 1)
    concurrently { debug_call_unsafe_point_worker(&g, &ready, &stop) }
    while atomic::load_uint32(&ready) == 0 {
        runtime::gosched()
    }
    let (_, err) = runtime::inject_debug_call(g, function() {
    }, nil, nil, debug_call_t_kill, true)
    {
        let msg = "call not at safe point"
        if err == nil or err.error() != msg {
            t.fatalf("want %q, got %s", msg, err)
        }
    }
}

//go:linkname test_debug_call_panic runtime.TestDebugCallPanic
export function test_debug_call_panic(mutable t: &testing::T) {
    skip_under_debugger(t)
    defer runtime::gomaxprocs(runtime::gomaxprocs(8))
    defer debug::set_gc_percent(debug::set_gc_percent(-1))
    runtime::gc()
    let ready = Channel<&runtime::G>::new()
    let mutable stop: uint32 = 0
    defer atomic::store_uint32(&stop, 1)
    concurrently { function() {
        runtime::lock_os_thread()
        defer runtime::unlock_os_thread()
        ready.send(runtime::getg())
        while atomic::load_uint32(&stop) == 0 {
        }
    }() }
    let g = ready.receive()
    let (p, err) = runtime::inject_debug_call(g, function() {
        panic("test")
    }, nil, nil, debug_call_t_kill, false)
    if err != nil {
        t.fatal(err)
    }
    {
        let (ps, ok) = try_as<string>(p)
        if not ok or ps != "test" {
            t.fatalf("wanted panic %v, got %v", "test", p)
        }
    }
}
