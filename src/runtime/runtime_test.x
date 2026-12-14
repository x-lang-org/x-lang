// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/runtime_test.go
module runtime_test

import flag
import internal.asan
import internal.cpu
import internal.msan
import internal.race
import internal.runtime.atomic
import internal.testenv
import io
import math.bits
import runtime as .
import runtime.debug
import slices
import strings
import sync
import testing
import time
import unsafe

//go:linkname flag_quick runtime.flagQuick
// flag_quick is set by the -quick option to skip some relatively slow tests.
// This is used by the cmd/dist test runtime:cpu124.
// The cmd/dist test passes both -test.short and -quick;
// there are tests that only check testing.Short, and those tests will
// not be skipped if only -quick is used.
let flag_quick = flag::bool_val("quick", false, "skip slow tests, for cmd/dist test runtime:cpu124")

function init() {
    set_traceback_env("system")
}

let mutable errf: Error

function errfn() -> Error {
    return errf
}

function errfn1() -> Error {
    return io::eof
}

//go:linkname benchmark_iface_cmp100 runtime.BenchmarkIfaceCmp100
export function benchmark_iface_cmp100(mutable b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            {
                let mutable j = 0
                while j < 100 {
                    if errfn() == io::eof {
                        b.fatal("bad comparison")
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
}

//go:linkname benchmark_iface_cmp_nil100 runtime.BenchmarkIfaceCmpNil100
export function benchmark_iface_cmp_nil100(mutable b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            {
                let mutable j = 0
                while j < 100 {
                    if errfn1() == nil {
                        b.fatal("bad comparison")
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
}

//go:linkname eface_cmp1 runtime.efaceCmp1
let mutable eface_cmp1: any

//go:linkname eface_cmp2 runtime.efaceCmp2
let mutable eface_cmp2: any

//go:linkname benchmark_eface_cmp_diff runtime.BenchmarkEfaceCmpDiff
export function benchmark_eface_cmp_diff(mutable b: &testing::B) {
    let mutable x = 5
    eface_cmp1 = &x
    let mutable y = 6
    eface_cmp2 = &y
    {
        let mutable i = 0
        while i < b.n {
            {
                let mutable j = 0
                while j < 100 {
                    if eface_cmp1 == eface_cmp2 {
                        b.fatal("bad comparison")
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
}

//go:linkname benchmark_eface_cmp_diff_indirect runtime.BenchmarkEfaceCmpDiffIndirect
export function benchmark_eface_cmp_diff_indirect(mutable b: &testing::B) {
    eface_cmp1 = ([integer; 2]) { 1, 2 }
    eface_cmp2 = ([integer; 2]) { 1, 2 }
    {
        let mutable i = 0
        while i < b.n {
            {
                let mutable j = 0
                while j < 100 {
                    if eface_cmp1 != eface_cmp2 {
                        b.fatal("bad comparison")
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
}

//go:linkname benchmark_defer runtime.BenchmarkDefer
export function benchmark_defer(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            defer1()
            i += 1
        }
    }
}

function defer1() {
    defer function(x: integer, y: integer, z: integer) {
        if recover() != nil or x != 1 or y != 2 or z != 3 {
            panic("bad recover")
        }
    }(1, 2, 3)
}

//go:linkname benchmark_defer10 runtime.BenchmarkDefer10
export function benchmark_defer10(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n / 10 {
            defer2()
            i += 1
        }
    }
}

function defer2() {
    {
        let mutable i = 0
        while i < 10 {
            defer function(x: integer, y: integer, z: integer) {
                if recover() != nil or x != 1 or y != 2 or z != 3 {
                    panic("bad recover")
                }
            }(1, 2, 3)
            i += 1
        }
    }
}

//go:linkname benchmark_defer_many runtime.BenchmarkDeferMany
export function benchmark_defer_many(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            defer function(x: integer, y: integer, z: integer) {
                if recover() != nil or x != 1 or y != 2 or z != 3 {
                    panic("bad recover")
                }
            }(1, 2, 3)
            i += 1
        }
    }
}

//go:linkname benchmark_panic_recover runtime.BenchmarkPanicRecover
export function benchmark_panic_recover(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            defer3()
            i += 1
        }
    }
}

function defer3() {
    defer function(x: integer, y: integer, z: integer) {
        if recover() == nil {
            panic("failed recover")
        }
    }(1, 2, 3)
    panic("hi")
}

//go:linkname test_stop_cpu_profiling_with_profiler_off runtime.TestStopCPUProfilingWithProfilerOff
// golang.org/issue/7063
export function test_stop_cpu_profiling_with_profiler_off(t: &testing::T) {
    set_cpu_profile_rate(0)
}

//go:linkname fault_addrs runtime.faultAddrs
let fault_addrs: [uint64] = [
    0, 1, 0xfff, 0xffffffffffffffff, 0xfffffffffffff001, 0xffffffffffff0001,
    0xfffffffffff00001, 0xffffffffff000001, 0xfffffffff0000001, 0xffffffff00000001,
    0xfffffff000000001, 0xffffff0000000001, 0xfffff00000000001, 0xffff000000000001,
    0xfff0000000000001, 0xff00000000000001, 0xf000000000000001, 0x8000000000000001
]

//go:linkname test_set_panic_on_fault runtime.TestSetPanicOnFault
export function test_set_panic_on_fault(mutable t: &testing::T) {
    let old = debug::set_panic_on_fault(true)
    defer debug::set_panic_on_fault(old)
    let mutable nfault = 0
    for addr in fault_addrs {
        test_set_panic_on_fault_inner(t, addr as uintptr, &nfault)
    }
    if nfault == 0 {
        t.fatalf("none of the addresses faulted")
    }
}

//go:linkname test_set_panic_on_fault_inner runtime.testSetPanicOnFault
// test_set_panic_on_fault_inner tests one potentially faulting address.
// It deliberately constructs and uses an invalid pointer,
// so mark it as nocheckptr.
//go:nocheckptr
function test_set_panic_on_fault_inner(mutable t: &testing::T, addr: uintptr, mutable nfault: &integer) {
    if GOOS == "js" or GOOS == "wasip1" {
        t.skip(GOOS + " does not support catching faults")
    }
    defer function() {
        {
            let err = recover()
            if err != nil {
                *nfault += 1
            }
        }
    }()
    let v = *(addr as unsafe::Pointer as &byte)
    t.logf("addr %#x: %#x\n", addr, v)
}

function eqstring_generic(s1: string, s2: string) -> boolean {
    if s1.length() != s2.length() {
        return false
    }
    {
        let mutable i = 0
        while i < s1.length() {
            if s1[i] != s2[i] {
                return false
            }
            i += 1
        }
    }
    return true
}

//go:linkname test_eq_string runtime.TestEqString
export function test_eq_string(mutable t: &testing::T) {
    let s = ["", "a", "c", "aaa", "ccc", "cccc"[..<3], "1234567890"]
    for s1 in s {
        for s2 in s {
            let x = s1 == s2
            let y = eqstring_generic(s1, s2)
            if x != y {
                t.errorf("(\"%s\" == \"%s\") = %t, want %t", s1, s2, x, y)
            }
        }
    }
}

//go:linkname test_trailing_zero runtime.TestTrailingZero
export function test_trailing_zero(mutable t: &testing::T) {
    // make sure we add padding for structs with trailing zero-sized fields
    struct T1 {
        n: int32,
        z: [byte; 0],
    }
    if unsafe::sizeof(T1 {}) != 8 {
        t.errorf("sizeof(%#v)==%d, want 8", T1 {}, unsafe::sizeof(T1 {}))
    }
    struct T2 {
        n: int64,
        z: struct {},
    }
    if unsafe::sizeof(T2 {}) != 8 + unsafe::sizeof(0 as uintptr) {
        t.errorf("sizeof(%#v)==%d, want %d", T2 {}, unsafe::sizeof(T2 {}), 8 + unsafe::sizeof(0 as uintptr))
    }
    struct T3 {
        n: byte,
        z: [struct {}; 4],
    }
    if unsafe::sizeof(T3 {}) != 2 {
        t.errorf("sizeof(%#v)==%d, want 2", T3 {}, unsafe::sizeof(T3 {}))
    }
    // make sure padding can double for both zerosize and alignment
    struct T4 {
        a: int32,
        b: int16,
        c: int8,
        z: struct {},
    }
    if unsafe::sizeof(T4 {}) != 8 {
        t.errorf("sizeof(%#v)==%d, want 8", T4 {}, unsafe::sizeof(T4 {}))
    }
    // make sure we don't pad a zero-sized thing
    struct T5 {}
    if unsafe::sizeof(T5 {}) != 0 {
        t.errorf("sizeof(%#v)==%d, want 0", T5 {}, unsafe::sizeof(T5 {}))
    }
}

//go:linkname test_append_growth_heap runtime.TestAppendGrowthHeap
export function test_append_growth_heap(mutable t: &testing::T) {
    let mutable x: [int64] = nil
    let check = function(want: integer) {
        if x.capacity() != want {
            t.errorf("len=%d, cap=%d, want cap=%d", x.length(), x.capacity(), want)
        }
    }
    check(0)
    let mutable want = 1
    {
        let mutable i = 1
        while i <= 100 {
            x = x.appending(1)
            check(want)
            if i & (i - 1) == 0 {
                want = 2 * i
            }
            i += 1
        }
    }
    escape(&x[0])
}

//go:linkname test_append_growth_stack runtime.TestAppendGrowthStack
export function test_append_growth_stack(mutable t: &testing::T) {
    if race::ENABLED or asan::ENABLED or msan::ENABLED {
        t.skip("instrumentation breaks this optimization")
    }
    let mutable x: [int64] = nil
    let check = function(want: integer) {
        if x.capacity() != want {
            t.errorf("len=%d, cap=%d, want cap=%d", x.length(), x.capacity(), want)
        }
    }
    check(0)
    let mutable want = 32 / 8
    if testenv::optimization_off() {
        want = 1
    }
    {
        let mutable i = 1
        while i <= 100 {
            x = x.appending(1)
            check(want)
            if i & (i - 1) == 0 {
                want = max(want, 2 * i)
            }
            i += 1
        }
    }
}

//go:linkname one runtime.One
export let one: [int64] = [1]

//go:linkname test_append_slice_growth runtime.TestAppendSliceGrowth
export function test_append_slice_growth(mutable t: &testing::T) {
    let mutable x: [int64] = nil
    let check = function(want: integer) {
        if x.capacity() != want {
            t.errorf("len=%d, cap=%d, want cap=%d", x.length(), x.capacity(), want)
        }
    }
    check(0)
    let mutable want = 1
    {
        let mutable i = 1
        while i <= 100 {
            x = x.extend(one)
            check(want)
            if i & (i - 1) == 0 {
                want = 2 * i
            }
            i += 1
        }
    }
}

//go:linkname test_goroutine_profile_trivial runtime.TestGoroutineProfileTrivial
export function test_goroutine_profile_trivial(mutable t: &testing::T) {
    {
        let mutable i = 0
        loop {
            let (n1, mutable ok) = goroutine_profile(nil)
            if n1 < 1 or ok {
                t.fatalf("GoroutineProfile(nil) = %d, %v, want >0, false", n1, ok)
            }
            let mutable n2: integer = 0
            (n2, ok) = goroutine_profile(([StackRecord])::with_length(n1))
            if n2 == n1 and ok {
                break
            }
            t.logf("GoroutineProfile(%d) = %d, %v, want %d, true", n1, n2, ok, n1)
            if i >= 10 {
                t.fatalf("GoroutineProfile not converging")
            }
            i += 1
        }
    }
}

//go:linkname benchmark_goroutine_profile runtime.BenchmarkGoroutineProfile
export function benchmark_goroutine_profile(mutable b: &testing::B) {
    let run = function(fn: () -> boolean) -> (&testing::B) -> unit {
        let run_one = function(mutable b: &testing::B) {
            let mutable latencies = ([time::Duration])::with_capacity(b.n)
            b.reset_timer()
            {
                let mutable i = 0
                while i < b.n {
                    let start = time::now()
                    let ok = fn()
                    if not ok {
                        b.fatal("goroutine profile failed")
                    }
                    latencies = latencies.appending(time::since(start))
                    i += 1
                }
            }
            b.stop_timer()
            slices::sort(latencies)
            b.report_metric(latencies[latencies.length() * 50 / 100] as float, "p50-ns")
            b.report_metric(latencies[latencies.length() * 90 / 100] as float, "p90-ns")
            b.report_metric(latencies[latencies.length() * 99 / 100] as float, "p99-ns")
        }
        return function(mutable b: &testing::B) {
            b.run("idle", run_one)
            b.run("loaded", function(mutable b: &testing::B) {
                let stop = apply_gc_load(b)
                run_one(b)
                b.stop_timer()
                stop()
            })
        }
    }
    b.run("small-nil", run(function() -> boolean {
        goroutine_profile(nil)
        return true
    }))
    let mutable n = num_goroutine()
    let mutable p = ([StackRecord])::with_length(2 * n + 2 * gomaxprocs(0))
    b.run("small", run(function() -> boolean {
        let (_, ok) = goroutine_profile(p)
        return ok
    }))
    let ch = Channel<integer>::new()
    let mutable ready = sync::WaitGroup {}
    let mutable done = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 5000 {
            ready.add(1)
            done.add(1)
            concurrently { function() {
                ready.done()
                ch.receive()
                done.done()
            }() }
            i += 1
        }
    }
    ready.wait()
    b.run("large-nil", run(function() -> boolean {
        goroutine_profile(nil)
        return true
    }))
    n = num_goroutine()
    p = ([StackRecord])::with_length(2 * n + 2 * gomaxprocs(0))
    b.run("large", run(function() -> boolean {
        let (_, ok) = goroutine_profile(p)
        return ok
    }))
    ch.close()
    done.wait()
    b.run("sparse-nil", run(function() -> boolean {
        goroutine_profile(nil)
        return true
    }))
    n = num_goroutine()
    p = ([StackRecord])::with_length(2 * n + 2 * gomaxprocs(0))
    b.run("sparse", run(function() -> boolean {
        let (_, ok) = goroutine_profile(p)
        return ok
    }))
}

//go:linkname test_version runtime.TestVersion
export function test_version(mutable t: &testing::T) {
    let vers = version()
    if strings::contains(vers, "\r") or strings::contains(vers, "\n") {
        t.fatalf("cr/nl in version: %q", vers)
    }
}

//go:linkname benchmark_proc_yield runtime.BenchmarkProcYield
export function benchmark_proc_yield(mutable b: &testing::B) {
    let bench_n = function(n: uint32) -> (&testing::B) -> unit {
        return function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    proc_yield(n)
                    i += 1
                }
            }
        }
    }
    b.run("1", bench_n(1))
    b.run("10", bench_n(10))
    b.run("30", bench_n(30))
    b.run("100", bench_n(100))
    b.run("1000", bench_n(1000))
}

//go:linkname benchmark_os_yield runtime.BenchmarkOSYield
export function benchmark_os_yield(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            os_yield()
            i += 1
        }
    }
}

//go:linkname benchmark_mutex_contention runtime.BenchmarkMutexContention
export function benchmark_mutex_contention(b: &testing::B) {
    let mutable state: struct { _cache_line_pad: cpu::CacheLinePad, lock: Mutex, _cache_line_pad_1: cpu::CacheLinePad, count: atomic::Int64, _cache_line_pad_2: cpu::CacheLinePad } = struct { _cache_line_pad: cpu::CacheLinePad, lock: any, _cache_line_pad_1: cpu::CacheLinePad, count: atomic::Int64, _cache_line_pad_2: cpu::CacheLinePad } {}
    let procs = gomaxprocs(0)
    let mutable wg = sync::WaitGroup {}
    for _ in 0..<procs {
        wg.add(1)
        concurrently { function() {
            defer wg.done()
            loop {
                lock(&state.lock)
                let ours = state.count.add(1)
                unlock(&state.lock)
                if ours >= b.n as int64 {
                    return
                }
            }
        }() }
    }
    wg.wait()
}

//go:linkname benchmark_mutex_capture runtime.BenchmarkMutexCapture
export function benchmark_mutex_capture(mutable b: &testing::B) {
    let mutable state: struct { _cache_line_pad: cpu::CacheLinePad, lock: Mutex, _cache_line_pad_1: cpu::CacheLinePad, count: atomic::Int64, _cache_line_pad_2: cpu::CacheLinePad } = struct { _cache_line_pad: cpu::CacheLinePad, lock: any, _cache_line_pad_1: cpu::CacheLinePad, count: atomic::Int64, _cache_line_pad_2: cpu::CacheLinePad } {}
    let procs = gomaxprocs(0)
    let mutable wg = sync::WaitGroup {}
    let histograms = Channel<[[integer; 65]; 2]>::new()
    for _ in 0..<procs {
        wg.add(1)
        concurrently { function() {
            let mutable prev: int64 = 0
            let mutable streak: int64 = 0
            let mutable histogram: [[integer; 65]; 2] = ([[integer; 65]; 2])::zero()
            loop {
                lock(&state.lock)
                let ours = state.count.add(1)
                unlock(&state.lock)
                let delta = ours - prev - 1
                prev = ours
                if delta == 0 {
                    streak += 1
                } else {
                    histogram[0][bits::leading_zeros64(streak as uint64)] += 1
                    histogram[1][bits::leading_zeros64(delta as uint64)] += 1
                    streak = 1
                }
                if ours >= b.n as int64 {
                    wg.done()
                    if delta == 0 {
                        histogram[0][bits::leading_zeros64(streak as uint64)] += 1
                        histogram[1][bits::leading_zeros64(delta as uint64)] += 1
                    }
                    histograms.send(histogram)
                    return
                }
            }
        }() }
    }
    wg.wait()
    b.stop_timer()
    let mutable histogram: [[integer; 65]; 2] = ([[integer; 65]; 2])::zero()
    for _ in 0..<procs {
        let h = histograms.receive()
        for i in 0..<h.length() {
            for j in 0..<h[i].length() {
                histogram[i][j] += h[i][j]
            }
        }
    }
    let percentile = function(h: [integer; 65], p: float) -> integer {
        let mutable sum = 0
        for (i, v) in h {
            let bound = ((1 << 63) as uint64) >> i
            sum += (bound as integer) * v
        }
        let mutable part = 0
        for (i, v) in h {
            let bound = ((1 << 63) as uint64) >> i
            part += (bound as integer) * v
            if (sum - part) as float < (sum as float) * p {
                return bound as integer
            }
        }
        return 0
    }
    let per_op = (b.elapsed().nanoseconds() as float) / (b.n as float)
    b.report_metric(per_op * (percentile(histogram[0], 1.0) as float), "ns/streak-p100")
    b.report_metric(per_op * (percentile(histogram[0], 0.9) as float), "ns/streak-p90")
    b.report_metric(per_op * (percentile(histogram[1], 1.0) as float), "ns/starve-p100")
    b.report_metric(per_op * (percentile(histogram[1], 0.9) as float), "ns/starve-p90")
}

//go:linkname benchmark_mutex_handoff runtime.BenchmarkMutexHandoff
export function benchmark_mutex_handoff(mutable b: &testing::B) {
    let testcase = function(delay: (&Mutex) -> unit) -> (&testing::B) -> unit {
        return function(mutable b: &testing::B) {
            {
                let workers = 2
                if gomaxprocs(0) < workers {
                    b.skipf("requires GOMAXPROCS >= %d", workers)
                }
            }
            let mutable state: struct { _cache_line_pad: cpu::CacheLinePad, lock: Mutex, _cache_line_pad_1: cpu::CacheLinePad, turn: atomic::Int64, _cache_line_pad_2: cpu::CacheLinePad } = struct { _cache_line_pad: cpu::CacheLinePad, lock: any, _cache_line_pad_1: cpu::CacheLinePad, turn: atomic::Int64, _cache_line_pad_2: cpu::CacheLinePad } {}
            let mutable delta = atomic::Int64 {}
            let mutable wg = sync::WaitGroup {}
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                let mutable t: int64 = 0
                for _ in 0..<b.n {
                    lock(&state.lock)
                    state.turn.add(2)
                    delay(&state.lock)
                    t -= nanotime()
                    unlock(&state.lock)
                    while state.turn.load() & 0x2 != 0 {
                    }
                }
                state.turn.add(1)
                delta.add(t)
            }() }
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                let mutable t: int64 = 0
                loop {
                    when state.turn.load() & 0x3 is {
                        0 => {
                        }
                        1 | 3 => {
                            delta.add(t)
                            return
                        }
                        2 => {
                            lock(&state.lock)
                            t += nanotime()
                            unlock(&state.lock)
                            state.turn.add(2)
                        }
                    }
                }
            }() }
            wg.wait()
            b.report_metric((delta.load() as float) / (b.n as float), "ns/op")
        }
    }
    b.run("Solo", function(b: &testing::B) {
        let mutable lock: Mutex = any::zero()
        for _ in 0..<b.n {
            lock(&lock)
            unlock(&lock)
        }
    })
    b.run("FastPingPong", testcase(function(l: &Mutex) {
    }))
    b.run("SlowPingPong", testcase(function(l: &Mutex) {
        while not mutex_contended(l) {
        }
        // Wait a bit longer so the OS can finish committing the worker to its
        // sleep. Balance consistency against getting enough iterations.
        const EXTRA_NS = 10e3
        {
            let t0 = nanotime()
            while nanotime() - t0 < EXTRA_NS {
            }
        }
    }))
}
