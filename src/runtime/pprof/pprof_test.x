// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !js

// Translated from go1.27.5 src/runtime/pprof/pprof_test.go
module pprof

import bytes
import context
import fmt
import internal.abi
import internal.profile
import internal.runtime.pprof.label as label_pkg
import internal.syscall.unix
import internal.testenv
import io
import iter
import math
import math.big
import os
import regexp
import runtime
import runtime.debug
import slices
import strconv
import strings
import sync
import sync.atomic
import testing
import time
import unsafe as _

//go:linkname cpu_hogger runtime/pprof.cpuHogger
function cpu_hogger(f: (integer) -> integer, mutable y: &integer, dur: time::Duration) {
    let t0 = time::now()
    let mutable accum = *y
    {
        let mutable i = 0
        while i < 500 or time::since(t0) < dur {
            accum = f(accum)
            i += 1
        }
    }
    *y = accum
}

let mutable salt1 = 0

let mutable salt2 = 0

//go:linkname cpu_hog1 runtime/pprof.cpuHog1
// The actual CPU hogging function.
// Must not call other functions nor access heap/globals in the loop,
// otherwise under race detector the samples will be in the race runtime.
function cpu_hog1(x: integer) -> integer {
    return cpu_hog0(x, 1e5)
}

//go:linkname cpu_hog0 runtime/pprof.cpuHog0
function cpu_hog0(x: integer, n: integer) -> integer {
    let mutable foo = x
    {
        let mutable i = 0
        while i < n {
            if foo > 0 {
                foo *= foo
            } else {
                foo *= foo + 1
            }
            i += 1
        }
    }
    return foo
}

//go:linkname cpu_hog2 runtime/pprof.cpuHog2
function cpu_hog2(x: integer) -> integer {
    let mutable foo = x
    {
        let mutable i = 0
        while i < 1e5 {
            if foo > 0 {
                foo *= foo
            } else {
                foo *= foo + 2
            }
            i += 1
        }
    }
    return foo
}

//go:linkname avoid_functions runtime/pprof.avoidFunctions
// Return a list of functions that we don't want to ever appear in CPU
// profiles. For gccgo, that list includes the sigprof handler itself.
function avoid_functions() -> [string] {
    if runtime::COMPILER == "gccgo" {
        return ["runtime.sigprof"]
    }
    return nil
}

//go:linkname test_cpu_profile runtime/pprof.TestCPUProfile
export function test_cpu_profile(t: &testing::T) {
    let matches = match_and_avoid_stacks(stack_contains, ["runtime/pprof.cpuHog1"], avoid_functions())
    test_cpu_profile_inner(t, matches, function(dur: time::Duration) {
        cpu_hogger(cpu_hog1, &salt1, dur)
    })
}

//go:linkname test_cpu_profile_multithreaded runtime/pprof.TestCPUProfileMultithreaded
export function test_cpu_profile_multithreaded(t: &testing::T) {
    defer runtime::gomaxprocs(runtime::gomaxprocs(2))
    let matches = match_and_avoid_stacks(stack_contains, ["runtime/pprof.cpuHog1", "runtime/pprof.cpuHog2"], avoid_functions())
    test_cpu_profile_inner(t, matches, function(dur: time::Duration) {
        let c = Channel<integer>::new()
        concurrently { function() {
            cpu_hogger(cpu_hog1, &salt1, dur)
            c.send(1)
        }() }
        cpu_hogger(cpu_hog2, &salt2, dur)
        c.receive()
    })
}

//go:linkname test_cpu_profile_multithread_magnitude runtime/pprof.TestCPUProfileMultithreadMagnitude
export function test_cpu_profile_multithread_magnitude(mutable t: &testing::T) {
    if runtime::GOOS != "linux" {
        t.skip("issue 35057 is only confirmed on Linux")
    }
    defer function() {
        if t.failed() {
            t.logf("Failure of this test may indicate that your system suffers from a known Linux kernel bug fixed on newer kernels. See https://golang.org/issue/49065.")
        }
    }()
    if testenv::builder() != "" and (runtime::GOARCH == "386" or runtime::GOARCH == "amd64") {
        if unix::kernel_version_ge(5, 9) and not unix::kernel_version_ge(5, 16) {
            testenv::skip_flaky(t, 49065)
        }
    }
    let mutable max_diff = 0.10
    if testing::short() {
        max_diff = 0.40
    }
    let compare = function(mutable a: time::Duration, mutable b: time::Duration, max_diff: float) -> Error {
        if a <= 0 or b <= 0 {
            return fmt::errorf("Expected both time reports to be positive")
        }
        if a < b {
            (a, b) = (b, a)
        }
        let diff = ((a - b) as float) / (a as float)
        if diff > max_diff {
            return fmt::errorf("CPU usage reports are too different (limit -%.1f%%, got -%.1f%%)", max_diff * 100, diff * 100)
        }
        return nil
    }
    for tc in [struct { name: string, workers: integer } { name: "serial", workers: 1 }, struct { name: string, workers: integer } { name: "parallel", workers: runtime::gomaxprocs(0) }] {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.logf("Running with %d workers", tc.workers)
            let mutable user_time: time::Duration = 0
            let mutable system_time: time::Duration = 0
            let matches = match_and_avoid_stacks(stack_contains, ["runtime/pprof.cpuHog1"], avoid_functions())
            let accept_profile = function(mutable t: &testing::T, p: &profile::Profile) -> boolean {
                if not matches(t, p) {
                    return false
                }
                let mutable ok = true
                for (i, unit_val) in ["count", "nanoseconds"] {
                    {
                        let have = p.sample_type[i].unit
                        let want = unit_val
                        if have != want {
                            t.logf("pN SampleType[%d]; %q != %q", i, have, want)
                            ok = false
                        }
                    }
                }
                let mutable value: time::Duration = 0
                for sample in p.sample {
                    value += (sample.value[1] as time::Duration) * time::NANOSECOND
                }
                let total_time = user_time + system_time
                t.logf("compare %s user + %s system = %s vs %s", user_time, system_time, total_time, value)
                {
                    let err = compare(total_time, value, max_diff)
                    if err != nil {
                        t.logf("compare got %v want nil", err)
                        ok = false
                    }
                }
                return ok
            }
            test_cpu_profile_inner(t, accept_profile, function(dur: time::Duration) {
                (user_time, system_time) = diff_cpu_time(t, function() {
                    let mutable wg = sync::WaitGroup {}
                    let mutable once = sync::Once {}
                    {
                        let mutable i = 0
                        while i < tc.workers {
                            wg.add(1)
                            concurrently { function() {
                                defer wg.done()
                                let mutable salt = 0
                                cpu_hogger(cpu_hog1, &salt, dur)
                                once.do(function() {
                                    salt1 = salt
                                })
                            }() }
                            i += 1
                        }
                    }
                    wg.wait()
                })
            })
        })
    }
}

//go:linkname contains_inlined_call runtime/pprof.containsInlinedCall
// contains_inlined_call reports whether the function body for the function f is
// known to contain an inlined function call within the first maxBytes bytes.
function contains_inlined_call(f: any, max_bytes: integer) -> boolean {
    let (_, found) = find_inlined_call(f, max_bytes)
    return found
}

//go:linkname find_inlined_call runtime/pprof.findInlinedCall
// find_inlined_call returns the PC of an inlined function call within
// the function body for the function f if any.
function find_inlined_call(f: any, max_bytes: integer) -> (uint64, boolean) {
    let mutable f_func = runtime::func_for_pc(abi::func_pcabi_internal(f) as uintptr)
    if f_func == nil or f_func.entry() == 0 {
        panic("failed to locate function entry")
    }
    {
        let mutable offset = 0
        while offset < max_bytes {
            let inner_pc = f_func.entry() + (offset as uintptr)
            let mutable inner = runtime::func_for_pc(inner_pc)
            if inner == nil {
                offset += 1
                continue
            }
            if inner.entry() != f_func.entry() {
                break
            }
            if inner.name() != f_func.name() {
                return (inner_pc as uint64, true)
            }
            offset += 1
        }
    }
    return (0, false)
}

//go:linkname test_cpu_profile_inlining runtime/pprof.TestCPUProfileInlining
export function test_cpu_profile_inlining(mutable t: &testing::T) {
    if not contains_inlined_call(inlined_caller, 4 << 10) {
        t.skip("Can't determine whether inlinedCallee was inlined into inlinedCaller.")
    }
    let matches = match_and_avoid_stacks(stack_contains, ["runtime/pprof.inlinedCallee", "runtime/pprof.inlinedCaller"], avoid_functions())
    let p = test_cpu_profile_inner(t, matches, function(dur: time::Duration) {
        cpu_hogger(inlined_caller, &salt1, dur)
    })
    for loc in p.location {
        let mutable has_inlined_caller_after_inlined_callee = false
        let mutable has_inlined_callee = false
        for line in loc.line {
            if line.function.name == "runtime/pprof.inlinedCallee" {
                has_inlined_callee = true
            }
            if has_inlined_callee and line.function.name == "runtime/pprof.inlinedCaller" {
                has_inlined_caller_after_inlined_callee = true
            }
        }
        if has_inlined_callee != has_inlined_caller_after_inlined_callee {
            t.fatalf("want inlinedCallee followed by inlinedCaller, got separate Location entries:\n%v", p)
        }
    }
}

//go:linkname inlined_caller runtime/pprof.inlinedCaller
function inlined_caller(mutable x: integer) -> integer {
    x = inlined_callee(x, 1e5)
    return x
}

//go:linkname inlined_callee runtime/pprof.inlinedCallee
function inlined_callee(x: integer, n: integer) -> integer {
    return cpu_hog0(x, n)
}

//go:linkname dump_callers runtime/pprof.dumpCallers
//go:noinline
function dump_callers(pcs: [uintptr]) {
    if pcs == nil {
        return
    }
    let skip = 2
    runtime::callers(skip, pcs)
}

//go:linkname inlined_caller_dump runtime/pprof.inlinedCallerDump
//go:noinline
function inlined_caller_dump(pcs: [uintptr]) {
    inlined_callee_dump(pcs)
}

//go:linkname inlined_callee_dump runtime/pprof.inlinedCalleeDump
function inlined_callee_dump(pcs: [uintptr]) {
    dump_callers(pcs)
}

interface InlineWrapperInterface {
    private function dump(stack: [uintptr])
}

struct InlineWrapper {}

function (h: InlineWrapper).dump(pcs: [uintptr]) {
    dump_callers(pcs)
}

//go:linkname inlined_wrapper_caller_dump runtime/pprof.inlinedWrapperCallerDump
function inlined_wrapper_caller_dump(pcs: [uintptr]) {
    let mutable h: InlineWrapperInterface = nil
    _ = &h
    h = &InlineWrapper {}
    h.dump(pcs)
}

//go:linkname test_cpu_profile_recursion runtime/pprof.TestCPUProfileRecursion
export function test_cpu_profile_recursion(mutable t: &testing::T) {
    let matches = match_and_avoid_stacks(stack_contains, ["runtime/pprof.inlinedCallee", "runtime/pprof.recursionCallee", "runtime/pprof.recursionCaller"], avoid_functions())
    let p = test_cpu_profile_inner(t, matches, function(dur: time::Duration) {
        cpu_hogger(recursion_caller, &salt1, dur)
    })
    for (i, loc) in p.location {
        let mutable recursion_func = 0
        for line in loc.line {
            {
                let name = line.function.name
                if name == "runtime/pprof.recursionCaller" or name == "runtime/pprof.recursionCallee" {
                    recursion_func += 1
                }
            }
        }
        if recursion_func > 1 {
            t.fatalf("want at most one recursionCaller or recursionCallee in one Location, got a violating Location (index: %d):\n%v", i, p)
        }
    }
}

//go:linkname recursion_caller runtime/pprof.recursionCaller
function recursion_caller(x: integer) -> integer {
    let y = recursion_callee(3, x)
    return y
}

//go:linkname recursion_callee runtime/pprof.recursionCallee
function recursion_callee(n: integer, x: integer) -> integer {
    if n == 0 {
        return 1
    }
    let y = inlined_callee(x, 1e4)
    return y * recursion_callee(n - 1, x)
}

//go:linkname recursion_chain_top runtime/pprof.recursionChainTop
function recursion_chain_top(x: integer, pcs: [uintptr]) {
    if x < 0 {
        return
    }
    recursion_chain_middle(x, pcs)
}

//go:linkname recursion_chain_middle runtime/pprof.recursionChainMiddle
function recursion_chain_middle(x: integer, pcs: [uintptr]) {
    recursion_chain_bottom(x, pcs)
}

//go:linkname recursion_chain_bottom runtime/pprof.recursionChainBottom
function recursion_chain_bottom(x: integer, pcs: [uintptr]) {
    dump_callers(pcs)
    recursion_chain_top(x - 1, pcs)
}

//go:linkname parse_profile runtime/pprof.parseProfile
function parse_profile(mutable t: &testing::T, val_bytes: [byte], f: (uintptr, [&profile::Location], {string: [string]}) -> unit) -> &profile::Profile {
    let (p, err) = profile::parse(bytes::new_reader(val_bytes))
    if err != nil {
        t.fatal(err)
    }
    for sample in p.sample {
        let count = sample.value[0] as uintptr
        f(count, sample.location, sample.label)
    }
    return p
}

//go:linkname test_cpu_profile_inner runtime/pprof.testCPUProfile
// test_cpu_profile_inner runs f under the CPU profiler, checking for some conditions specified by need,
// as interpreted by matches, and returns the parsed profile.
function test_cpu_profile_inner(mutable t: &testing::T, matches: ProfileMatchFunc, f: (time::Duration) -> unit) -> &profile::Profile {
    when runtime::GOOS is {
        "darwin" => {
            let (out, err) = testenv::command(t, "uname", "-a").combined_output()
            if err != nil {
                t.fatal(err)
            }
            let vers = out as string
            t.logf("uname -a: %v", vers)
        }
        "plan9" => {
            t.skip("skipping on plan9")
        }
        "wasip1" => {
            t.skip("skipping on wasip1")
        }
    }
    let broken = testenv::cpu_profiling_broken()
    let (mutable deadline, ok) = t.deadline()
    if broken or not ok {
        if broken and testing::short() {
            deadline = time::now().add(1 * time::SECOND)
        } else {
            deadline = time::now().add(10 * time::SECOND)
        }
    }
    let mutable duration = 5 * time::SECOND
    if testing::short() {
        duration = 100 * time::MILLISECOND
    }
    loop {
        let mutable prof = bytes::Buffer {}
        {
            let err = start_cpu_profile(&prof)
            if err != nil {
                t.fatal(err)
            }
        }
        f(duration)
        stop_cpu_profile()
        {
            let (p, ok) = profile_ok(t, matches, &prof, duration)
            if ok {
                return p
            }
        }
        duration *= 2
        if time::until(deadline) < duration {
            break
        }
        t.logf("retrying with %s duration", duration)
    }
    if broken {
        t.skipf("ignoring failure on %s/%s; see golang.org/issue/13841", runtime::GOOS, runtime::GOARCH)
    }
    if os::getenv("IN_QEMU") == "1" {
        t.skip("ignore the failure in QEMU; see golang.org/issue/9605")
    }
    t.fail_now()
    return nil
}

//go:linkname diff_cpu_time_impl runtime/pprof.diffCPUTimeImpl
let mutable diff_cpu_time_impl: (() -> unit) -> (time::Duration, time::Duration)

//go:linkname diff_cpu_time runtime/pprof.diffCPUTime
function diff_cpu_time(mutable t: &testing::T, f: () -> unit) -> (time::Duration, time::Duration) {
    {
        let fn = diff_cpu_time_impl
        if fn != nil {
            return fn(f)
        }
    }
    t.fatalf("cannot measure CPU time on GOOS=%s GOARCH=%s", runtime::GOOS, runtime::GOARCH)
    return (0, 0)
}

//go:linkname stack_contains runtime/pprof.stackContains
// stack_contains matches if a function named spec appears anywhere in the stack trace.
function stack_contains(spec: string, count: uintptr, stk: [&profile::Location], labels: {string: [string]}) -> boolean {
    for loc in stk {
        for line in loc.line {
            if strings::contains(line.function.name, spec) {
                return true
            }
        }
    }
    return false
}

type SampleMatchFunc = (string, uintptr, [&profile::Location], {string: [string]}) -> boolean

//go:linkname profile_ok runtime/pprof.profileOk
function profile_ok(mutable t: &testing::T, matches: ProfileMatchFunc, mutable prof: &bytes::Buffer, duration: time::Duration) -> (&profile::Profile, boolean) {
    let mutable ok: boolean = false
    ok = true
    let mutable samples: uintptr = 0
    let mutable buf = strings::Builder {}
    let p = parse_profile(t, prof.bytes(), function(count: uintptr, stk: [&profile::Location], labels: {string: [string]}) {
        fmt::fprintf(&buf, "%d:", count)
        fprint_stack(&buf, stk)
        fmt::fprintf(&buf, " labels: %v\n", labels)
        samples += count
        fmt::fprintf(&buf, "\n")
    })
    t.logf("total %d CPU profile samples collected:\n%s", samples, buf.string())
    if samples < 10 and runtime::GOOS == "windows" {
        t.log("too few samples on Windows (golang.org/issue/10842)")
        return (p, false)
    }
    {
        let ideal = (duration * 100 / time::SECOND) as uintptr
        if samples == 0 or (samples < ideal / 4 and samples < 10) {
            t.logf("too few samples; got %d, want at least %d, ideally %d", samples, ideal / 4, ideal)
            ok = false
        }
    }
    if matches != nil and not matches(t, p) {
        ok = false
    }
    return (p, ok)
}

type ProfileMatchFunc = (&testing::T, &profile::Profile) -> boolean

//go:linkname match_and_avoid_stacks runtime/pprof.matchAndAvoidStacks
function match_and_avoid_stacks(matches: SampleMatchFunc, need: [string], avoid: [string]) -> ProfileMatchFunc {
    return function(mutable t: &testing::T, p: &profile::Profile) -> boolean {
        let mutable ok: boolean = false
        ok = true
        let mutable have = ([uintptr])::with_length(need.length())
        let mutable avoid_samples = ([uintptr])::with_length(avoid.length())
        for sample in p.sample {
            let count = sample.value[0] as uintptr
            for (i, spec) in need {
                if matches(spec, count, sample.location, sample.label) {
                    have[i] += count
                }
            }
            for (i, name) in avoid {
                for loc in sample.location {
                    for line in loc.line {
                        if strings::contains(line.function.name, name) {
                            avoid_samples[i] += count
                        }
                    }
                }
            }
        }
        for (i, name) in avoid {
            let bad = avoid_samples[i]
            if bad != 0 {
                t.logf("found %d samples in avoid-function %s\n", bad, name)
                ok = false
            }
        }
        if need.length() == 0 {
            return ok
        }
        let mutable total: uintptr = 0
        for (i, name) in need {
            total += have[i]
            t.logf("found %d samples in expected function %s\n", have[i], name)
        }
        if total == 0 {
            t.logf("no samples in expected functions")
            ok = false
        }
        let min = 1 as uintptr
        for (i, name) in need {
            if have[i] < min {
                t.logf("%s has %d samples out of %d, want at least %d, ideally %d", name, have[i], total, min, total / (have.length() as uintptr))
                ok = false
            }
        }
        return ok
    }
}

//go:linkname test_cpu_profile_with_fork runtime/pprof.TestCPUProfileWithFork
// Fork can hang if preempted with signals frequently enough (see issue 5517).
// Ensure that we do not do this.
export function test_cpu_profile_with_fork(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    let (exe, err) = os::executable()
    if err != nil {
        t.fatal(err)
    }
    let mutable heap = 1 << 30
    if runtime::GOOS == "android" {
        heap = 100 << 20
    }
    if testing::short() {
        heap = 100 << 20
    }
    let mutable garbage = ([byte])::with_length(heap)
    let done = Channel<boolean>::new()
    concurrently { function() {
        for i in 0..<garbage.length() {
            garbage[i] = 42
        }
        done.send(true)
    }() }
    done.receive()
    let mutable prof = bytes::Buffer {}
    {
        let err = start_cpu_profile(&prof)
        if err != nil {
            t.fatal(err)
        }
    }
    defer stop_cpu_profile()
    {
        let mutable i = 0
        while i < 10 {
            testenv::command(t, exe, "-h").combined_output()
            i += 1
        }
    }
}

//go:linkname test_goroutine_switch runtime/pprof.TestGoroutineSwitch
// Test that profiler does not observe runtime.gogo as "user" task execution.
// If it did, it would see inconsistent state and would either record an incorrect stack
// or crash because the stack was malformed.
export function test_goroutine_switch(mutable t: &testing::T) {
    if runtime::COMPILER == "gccgo" {
        t.skip("not applicable for gccgo")
    }
    let mutable tries = 10
    let count = 1000000
    if testing::short() {
        tries = 1
    }
    {
        let mutable try = 0
        while try < tries {
            let mutable prof = bytes::Buffer {}
            {
                let err = start_cpu_profile(&prof)
                if err != nil {
                    t.fatal(err)
                }
            }
            {
                let mutable i = 0
                while i < count {
                    runtime::gosched()
                    i += 1
                }
            }
            stop_cpu_profile()
            parse_profile(t, prof.bytes(), function(count: uintptr, stk: [&profile::Location], _: {string: [string]}) {
                if stk.length() == 2 {
                    let name = stk[1].line[0].function.name
                    if name == "runtime._System" or name == "runtime._ExternalCode" or name == "runtime._GC" {
                        return
                    }
                }
                if stk.length() == 1 {
                    return
                }
                let name = stk[0].line[0].function.name
                if name == "gogo" {
                    let mutable buf = strings::Builder {}
                    fprint_stack(&buf, stk)
                    t.fatalf("found profile entry for gogo:\n%s", buf.string())
                }
            })
            try += 1
        }
    }
}

//go:linkname fprint_stack runtime/pprof.fprintStack
function fprint_stack(w: io::Writer, stk: [&profile::Location]) {
    if stk.length() == 0 {
        fmt::fprintf(w, " (stack empty)")
    }
    for loc in stk {
        fmt::fprintf(w, " %#x", loc.address)
        fmt::fprintf(w, " (")
        for (i, line) in loc.line {
            if i > 0 {
                fmt::fprintf(w, " ")
            }
            fmt::fprintf(w, "%s:%d", line.function.name, line.line)
        }
        fmt::fprintf(w, ")")
    }
}

//go:linkname test_math_big_divide runtime/pprof.TestMathBigDivide
// Test that profiling of division operations is okay, especially on ARM. See issue 6681.
export function test_math_big_divide(t: &testing::T) {
    test_cpu_profile_inner(t, nil, function(duration: time::Duration) {
        let t = time::after(duration)
        let mutable pi = &big::Int {}
        loop {
            {
                let mutable i = 0
                while i < 100 {
                    let n = big::new_int(2646693125139304345)
                    let d = big::new_int(842468587426513207)
                    pi.div(n, d)
                    i += 1
                }
            }
            wait race {
                t.receive() => {
                    return
                }
                _ => {
                }
            }
        }
    })
}

//go:linkname stack_contains_all runtime/pprof.stackContainsAll
// stack_contains_all matches if all functions in spec (comma-separated) appear somewhere in the stack trace.
function stack_contains_all(spec: string, count: uintptr, stk: [&profile::Location], labels: {string: [string]}) -> boolean {
    for f in strings::split(spec, ",") {
        if not stack_contains(f, count, stk, labels) {
            return false
        }
    }
    return true
}

//go:linkname test_morestack runtime/pprof.TestMorestack
export function test_morestack(t: &testing::T) {
    let matches = match_and_avoid_stacks(stack_contains_all, ["runtime.newstack,runtime/pprof.growstack"], avoid_functions())
    test_cpu_profile_inner(t, matches, function(duration: time::Duration) {
        let t = time::after(duration)
        let c = Channel<boolean>::new()
        loop {
            concurrently { function() {
                growstack1()
                wait race {
                    c.send(true) => {
                    }
                    time::after(duration).receive() => {
                    }
                }
            }() }
            wait race {
                t.receive() => {
                    return
                }
                c.receive() => {
                }
            }
        }
    })
}

//go:noinline
function growstack1() {
    growstack(10)
}

//go:noinline
function growstack(n: integer) {
    let buf: [byte; 8 << 18] = ([byte; 2097152])::zero()
    use(buf)
    if n > 0 {
        growstack(n - 1)
    }
}

//go:noinline
function use(x: [byte; 8 << 18]) {
}

//go:linkname test_block_profile runtime/pprof.TestBlockProfile
export function test_block_profile(mutable t: &testing::T) {
    struct TestCase {
        name: string,
        f: (&testing::T) -> unit,
        stk: [string],
        re: string,
    }
    let tests = ([TestCase; 7]) { TestCase {
        name: "chan recv",
        f: block_chan_recv,
        stk: ["runtime.chanrecv1", "runtime/pprof.blockChanRecv", "runtime/pprof.TestBlockProfile"],
        re: "\n[0-9]+ [0-9]+ @( 0x[[:xdigit:]]+)+\n#\t0x[0-9a-f]+\truntime\\.chanrecv1\\+0x[0-9a-f]+\t.*runtime/chan.go:[0-9]+\n#\t0x[0-9a-f]+\truntime/pprof\\.blockChanRecv\\+0x[0-9a-f]+\t.*runtime/pprof/pprof_test.go:[0-9]+\n#\t0x[0-9a-f]+\truntime/pprof\\.TestBlockProfile\\+0x[0-9a-f]+\t.*runtime/pprof/pprof_test.go:[0-9]+\n",
    }, TestCase {
        name: "chan send",
        f: block_chan_send,
        stk: ["runtime.chansend1", "runtime/pprof.blockChanSend", "runtime/pprof.TestBlockProfile"],
        re: "\n[0-9]+ [0-9]+ @( 0x[[:xdigit:]]+)+\n#\t0x[0-9a-f]+\truntime\\.chansend1\\+0x[0-9a-f]+\t.*runtime/chan.go:[0-9]+\n#\t0x[0-9a-f]+\truntime/pprof\\.blockChanSend\\+0x[0-9a-f]+\t.*runtime/pprof/pprof_test.go:[0-9]+\n#\t0x[0-9a-f]+\truntime/pprof\\.TestBlockProfile\\+0x[0-9a-f]+\t.*runtime/pprof/pprof_test.go:[0-9]+\n",
    }, TestCase {
        name: "chan close",
        f: block_chan_close,
        stk: ["runtime.chanrecv1", "runtime/pprof.blockChanClose", "runtime/pprof.TestBlockProfile"],
        re: "\n[0-9]+ [0-9]+ @( 0x[[:xdigit:]]+)+\n#\t0x[0-9a-f]+\truntime\\.chanrecv1\\+0x[0-9a-f]+\t.*runtime/chan.go:[0-9]+\n#\t0x[0-9a-f]+\truntime/pprof\\.blockChanClose\\+0x[0-9a-f]+\t.*runtime/pprof/pprof_test.go:[0-9]+\n#\t0x[0-9a-f]+\truntime/pprof\\.TestBlockProfile\\+0x[0-9a-f]+\t.*runtime/pprof/pprof_test.go:[0-9]+\n",
    }, TestCase {
        name: "select recv async",
        f: block_select_recv_async,
        stk: ["runtime.selectgo", "runtime/pprof.blockSelectRecvAsync", "runtime/pprof.TestBlockProfile"],
        re: "\n[0-9]+ [0-9]+ @( 0x[[:xdigit:]]+)+\n#\t0x[0-9a-f]+\truntime\\.selectgo\\+0x[0-9a-f]+\t.*runtime/select.go:[0-9]+\n#\t0x[0-9a-f]+\truntime/pprof\\.blockSelectRecvAsync\\+0x[0-9a-f]+\t.*runtime/pprof/pprof_test.go:[0-9]+\n#\t0x[0-9a-f]+\truntime/pprof\\.TestBlockProfile\\+0x[0-9a-f]+\t.*runtime/pprof/pprof_test.go:[0-9]+\n",
    }, TestCase {
        name: "select send sync",
        f: block_select_send_sync,
        stk: ["runtime.selectgo", "runtime/pprof.blockSelectSendSync", "runtime/pprof.TestBlockProfile"],
        re: "\n[0-9]+ [0-9]+ @( 0x[[:xdigit:]]+)+\n#\t0x[0-9a-f]+\truntime\\.selectgo\\+0x[0-9a-f]+\t.*runtime/select.go:[0-9]+\n#\t0x[0-9a-f]+\truntime/pprof\\.blockSelectSendSync\\+0x[0-9a-f]+\t.*runtime/pprof/pprof_test.go:[0-9]+\n#\t0x[0-9a-f]+\truntime/pprof\\.TestBlockProfile\\+0x[0-9a-f]+\t.*runtime/pprof/pprof_test.go:[0-9]+\n",
    }, TestCase {
        name: "mutex",
        f: block_mutex,
        stk: ["sync.(*Mutex).Lock", "runtime/pprof.blockMutex", "runtime/pprof.TestBlockProfile"],
        re: "\n[0-9]+ [0-9]+ @( 0x[[:xdigit:]]+)+\n#\t0x[0-9a-f]+\tsync\\.\\(\\*Mutex\\)\\.Lock\\+0x[0-9a-f]+\t.*sync/mutex\\.go:[0-9]+\n#\t0x[0-9a-f]+\truntime/pprof\\.blockMutex\\+0x[0-9a-f]+\t.*runtime/pprof/pprof_test.go:[0-9]+\n#\t0x[0-9a-f]+\truntime/pprof\\.TestBlockProfile\\+0x[0-9a-f]+\t.*runtime/pprof/pprof_test.go:[0-9]+\n",
    }, TestCase {
        name: "cond",
        f: block_cond,
        stk: ["sync.(*Cond).Wait", "runtime/pprof.blockCond", "runtime/pprof.TestBlockProfile"],
        re: "\n[0-9]+ [0-9]+ @( 0x[[:xdigit:]]+)+\n#\t0x[0-9a-f]+\tsync\\.\\(\\*Cond\\)\\.Wait\\+0x[0-9a-f]+\t.*sync/cond\\.go:[0-9]+\n#\t0x[0-9a-f]+\truntime/pprof\\.blockCond\\+0x[0-9a-f]+\t.*runtime/pprof/pprof_test.go:[0-9]+\n#\t0x[0-9a-f]+\truntime/pprof\\.TestBlockProfile\\+0x[0-9a-f]+\t.*runtime/pprof/pprof_test.go:[0-9]+\n",
    } }
    runtime::set_block_profile_rate(1)
    defer runtime::set_block_profile_rate(0)
    for test in tests {
        test.f(t)
    }
    t.run("debug=1", function(mutable t: &testing::T) {
        let mutable w = strings::Builder {}
        lookup("block").write_to(&w, 1)
        let prof = w.string()
        if not strings::has_prefix(prof, "--- contention:\ncycles/second=") {
            t.fatalf("Bad profile header:\n%v", prof)
        }
        if strings::has_suffix(prof, "#\t0x0\n\n") {
            t.errorf("Useless 0 suffix:\n%v", prof)
        }
        for test in tests {
            if not regexp::must_compile(strings::replace_all(test.re, "\t", "\t+")).match_string(prof) {
                t.errorf("Bad %v entry, expect:\n%v\ngot:\n%v", test.name, test.re, prof)
            }
        }
    })
    t.run("proto", function(mutable t: &testing::T) {
        let mutable w = bytes::Buffer {}
        lookup("block").write_to(&w, 0)
        let (mutable p, err) = profile::parse(&w)
        if err != nil {
            t.fatalf("failed to parse profile: %v", err)
        }
        t.logf("parsed proto: %s", p)
        {
            let err = p.check_valid()
            if err != nil {
                t.fatalf("invalid profile: %v", err)
            }
        }
        let stks = profile_stacks(p)
        for test in tests {
            if not contains_stack(stks, test.stk) {
                t.errorf("No matching stack entry for %v, want %+v", test.name, test.stk)
            }
        }
    })
}

//go:linkname profile_stacks runtime/pprof.profileStacks
function profile_stacks(p: &profile::Profile) -> [[string]] {
    let mutable res: [[string]] = nil
    for s in p.sample {
        let mutable stk: [string] = nil
        for l in s.location {
            for line in l.line {
                stk = stk.appending(line.function.name)
            }
        }
        res = res.appending(stk)
    }
    return res
}

//go:linkname block_record_stacks runtime/pprof.blockRecordStacks
function block_record_stacks(records: [runtime::BlockProfileRecord]) -> [[string]] {
    let mutable res: [[string]] = nil
    for record in records {
        let mutable frames = runtime::callers_frames(record.stack_record.stack())
        let mutable stk: [string] = nil
        loop {
            let (frame, more) = frames.next()
            stk = stk.appending(frame.function)
            if not more {
                break
            }
        }
        res = res.appending(stk)
    }
    return res
}

//go:linkname contains_stack runtime/pprof.containsStack
function contains_stack(got: [[string]], want: [string]) -> boolean {
    for stk in got {
        if stk.length() < want.length() {
            continue
        }
        for (i, f) in want {
            if f != stk[i] {
                break
            }
            if i == want.length() - 1 {
                return true
            }
        }
    }
    return false
}

//go:linkname await_blocked_goroutine runtime/pprof.awaitBlockedGoroutine
// await_blocked_goroutine spins on runtime.Gosched until a runtime stack dump
// shows a task in the given state with a stack frame in
// runtime/pprof.<fName>.
function await_blocked_goroutine(mutable t: &testing::T, state: string, f_name: string, count: integer) {
    let re = fmt::sprintf("(?m)^goroutine \\d+ \\[%s\\]:\\n(?:.+\\n\\t.+\\n)*runtime/pprof\\.%s", regexp::quote_meta(state), f_name)
    let mutable r = regexp::must_compile(re)
    {
        let (deadline, ok) = t.deadline()
        if ok {
            {
                let d = time::until(deadline)
                if d > 1 * time::SECOND {
                    let mutable timer = time::after_func(d - 1 * time::SECOND, function() {
                        debug::set_traceback("all")
                        panic(fmt::sprintf("timed out waiting for %#q", re))
                    })
                    defer timer.stop()
                }
            }
        }
    }
    let mutable buf = ([byte])::with_length(64 << 10)
    loop {
        runtime::gosched()
        let n = runtime::stack(buf, true)
        if n == buf.length() {
            buf = ([byte])::with_length(2 * buf.length())
            continue
        }
        if r.find_all(buf[..<n], -1).length() >= count {
            return
        }
    }
}

//go:linkname block_chan_recv runtime/pprof.blockChanRecv
function block_chan_recv(t: &testing::T) {
    let c = Channel<boolean>::new()
    concurrently { function() {
        await_blocked_goroutine(t, "chan receive", "blockChanRecv", 1)
        c.send(true)
    }() }
    c.receive()
}

//go:linkname block_chan_send runtime/pprof.blockChanSend
function block_chan_send(t: &testing::T) {
    let c = Channel<boolean>::new()
    concurrently { function() {
        await_blocked_goroutine(t, "chan send", "blockChanSend", 1)
        c.receive()
    }() }
    c.send(true)
}

//go:linkname block_chan_close runtime/pprof.blockChanClose
function block_chan_close(t: &testing::T) {
    let c = Channel<boolean>::new()
    concurrently { function() {
        await_blocked_goroutine(t, "chan receive", "blockChanClose", 1)
        c.close()
    }() }
    c.receive()
}

//go:linkname block_select_recv_async runtime/pprof.blockSelectRecvAsync
function block_select_recv_async(t: &testing::T) {
    const NUM_TRIES = 3
    let c = Channel<boolean>::new(1)
    let c2 = Channel<boolean>::new(1)
    concurrently { function() {
        {
            let mutable i = 0
            while i < NUM_TRIES {
                await_blocked_goroutine(t, "select", "blockSelectRecvAsync", 1)
                c.send(true)
                i += 1
            }
        }
    }() }
    {
        let mutable i = 0
        while i < NUM_TRIES {
            wait race {
                c.receive() => {
                }
                c2.receive() => {
                }
            }
            i += 1
        }
    }
}

//go:linkname block_select_send_sync runtime/pprof.blockSelectSendSync
function block_select_send_sync(t: &testing::T) {
    let c = Channel<boolean>::new()
    let c2 = Channel<boolean>::new()
    concurrently { function() {
        await_blocked_goroutine(t, "select", "blockSelectSendSync", 1)
        c.receive()
    }() }
    wait race {
        c.send(true) => {
        }
        c2.send(true) => {
        }
    }
}

//go:linkname block_mutex runtime/pprof.blockMutex
function block_mutex(t: &testing::T) {
    let mutable mu = sync::Mutex {}
    mu.lock()
    concurrently { function() {
        await_blocked_goroutine(t, "sync.Mutex.Lock", "blockMutex", 1)
        mu.unlock()
    }() }
    mu.lock()
}

//go:linkname block_mutex_n runtime/pprof.blockMutexN
function block_mutex_n(t: &testing::T, n: integer, d: time::Duration) {
    let mutable wg = sync::WaitGroup {}
    let mutable mu = sync::Mutex {}
    mu.lock()
    concurrently { function() {
        await_blocked_goroutine(t, "sync.Mutex.Lock", "blockMutex", n)
        time::sleep(d)
        mu.unlock()
    }() }
    {
        let mutable i = 0
        while i < n {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                mu.lock()
                mu.unlock()
            }() }
            i += 1
        }
    }
    wg.wait()
}

//go:linkname block_cond runtime/pprof.blockCond
function block_cond(t: &testing::T) {
    let mutable mu = sync::Mutex {}
    let mutable c = sync::new_cond(&mu)
    mu.lock()
    concurrently { function() {
        await_blocked_goroutine(t, "sync.Cond.Wait", "blockCond", 1)
        mu.lock()
        c.signal()
        mu.unlock()
    }() }
    c.wait()
    mu.unlock()
}

//go:linkname test_block_profile_bias runtime/pprof.TestBlockProfileBias
// See http://golang.org/cl/299991.
export function test_block_profile_bias(mutable t: &testing::T) {
    let rate = 1000 as integer
    runtime::set_block_profile_rate(rate)
    defer runtime::set_block_profile_rate(0)
    block_frequent_short(rate)
    block_infrequent_long(rate)
    let mutable w = bytes::Buffer {}
    lookup("block").write_to(&w, 0)
    let (p, err) = profile::parse(&w)
    if err != nil {
        t.fatalf("failed to parse profile: %v", err)
    }
    t.logf("parsed proto: %s", p)
    let mutable il = (-1) as float
    let mutable fs = (-1) as float
    for s in p.sample {
        for l in s.location {
            for line in l.line {
                if s.value.length() < 2 {
                    t.fatal("block profile has less than 2 sample types")
                }
                if line.function.name == "runtime/pprof.blockInfrequentLong" {
                    il = s.value[1] as float
                } else if line.function.name == "runtime/pprof.blockFrequentShort" {
                    fs = s.value[1] as float
                }
            }
        }
    }
    if il == -1 or fs == -1 {
        t.fatal("block profile is missing expected functions")
    }
    // stddev of bias from 100 runs on local machine multiplied by 10x
    const THRESHOLD = 0.2
    {
        let bias = (il - fs) / il
        if math::abs(bias) > THRESHOLD {
            t.fatalf("bias: abs(%f) > %f", bias, THRESHOLD)
        } else {
            t.logf("bias: abs(%f) < %f", bias, THRESHOLD)
        }
    }
}

//go:linkname block_frequent_short runtime/pprof.blockFrequentShort
// block_frequent_short produces 100000 block events with an average duration of
// rate / 10.
function block_frequent_short(rate: integer) {
    {
        let mutable i = 0
        while i < 100000 {
            blockevent((rate / 10) as int64, 1)
            i += 1
        }
    }
}

//go:linkname block_infrequent_long runtime/pprof.blockInfrequentLong
// block_infrequent_long produces 10000 block events with an average duration of
// rate.
function block_infrequent_long(rate: integer) {
    {
        let mutable i = 0
        while i < 10000 {
            blockevent(rate as int64, 1)
            i += 1
        }
    }
}

// Used by TestBlockProfileBias.
//go:linkname blockevent runtime.blockevent
extern function blockevent(cycles: int64, skip: integer)

//go:linkname test_mutex_profile runtime/pprof.TestMutexProfile
export function test_mutex_profile(mutable t: &testing::T) {
    let old = runtime::set_mutex_profile_fraction(1)
    defer runtime::set_mutex_profile_fraction(old)
    if old != 0 {
        t.fatalf("need MutexProfileRate 0, got %d", old)
    }
    const N = 100
    const D = 100 * time::MILLISECOND
    let start = time::now()
    block_mutex_n(t, N, D)
    let block_mutex_n_time = time::since(start)
    t.run("debug=1", function(mutable t: &testing::T) {
        let mutable w = strings::Builder {}
        lookup("mutex").write_to(&w, 1)
        let mutable prof = w.string()
        t.logf("received profile: %v", prof)
        if not strings::has_prefix(prof, "--- mutex:\ncycles/second=") {
            t.errorf("Bad profile header:\n%v", prof)
        }
        prof = strings::trim(prof, "\n")
        let lines = strings::split(prof, "\n")
        if lines.length() < 6 {
            t.fatalf("expected >=6 lines, got %d %q\n%s", lines.length(), prof, prof)
        }
        let r2 = "^\\d+ \\d+ @(?: 0x[[:xdigit:]]+)+"
        {
            let (ok, err) = regexp::match_string(r2, lines[3])
            if err != nil or not ok {
                t.errorf("%q didn't match %q", lines[3], r2)
            }
        }
        let r3 = "^#.*runtime/pprof.blockMutex.*$"
        {
            let (ok, err) = regexp::match_string(r3, lines[5])
            if err != nil or not ok {
                t.errorf("%q didn't match %q", lines[5], r3)
            }
        }
        t.log(prof)
    })
    t.run("proto", function(mutable t: &testing::T) {
        let mutable w = bytes::Buffer {}
        lookup("mutex").write_to(&w, 0)
        let (mutable p, err) = profile::parse(&w)
        if err != nil {
            t.fatalf("failed to parse profile: %v", err)
        }
        t.logf("parsed proto: %s", p)
        {
            let err = p.check_valid()
            if err != nil {
                t.fatalf("invalid profile: %v", err)
            }
        }
        let stks = profile_stacks(p)
        for want in [["sync.(*Mutex).Unlock", "runtime/pprof.blockMutexN.func1"]] {
            if not contains_stack(stks, want) {
                t.errorf("No matching stack entry for %+v", want)
            }
        }
        let mutable i = 0
        while i < p.sample_type.length() {
            if p.sample_type[i].unit == "nanoseconds" {
                break
            }
            i += 1
        }
        if i >= p.sample_type.length() {
            t.fatalf("profile did not contain nanoseconds sample")
        }
        let mutable total = 0 as int64
        for s in p.sample {
            total += s.value[i]
        }
        let d = total as time::Duration
        let lo = (N * D * 9 / 10) as time::Duration
        let hi = (N as time::Duration) * block_mutex_n_time * 11 / 10
        if d < lo or d > hi {
            for s in p.sample {
                t.logf("sample: %s", s.value[i] as time::Duration)
            }
            t.fatalf("profile samples total %v, want within range [%v, %v] (target: %v)", d, lo, hi, N * D)
        }
    })
    t.run("records", function(mutable t: &testing::T) {
        let mutable records: [runtime::BlockProfileRecord] = nil
        loop {
            let (n, ok) = runtime::mutex_profile(records)
            if ok {
                records = records[..<n]
                break
            }
            records = ([runtime::BlockProfileRecord])::with_length(n * 2)
        }
        let stks = block_record_stacks(records)
        let want = ["sync.(*Mutex).Unlock", "runtime/pprof.blockMutexN.func1", "runtime.goexit"]
        if not contains_stack(stks, want) {
            t.errorf("No matching stack entry for %+v", want)
        }
    })
}

//go:linkname test_mutex_profile_rate_adjust runtime/pprof.TestMutexProfileRateAdjust
export function test_mutex_profile_rate_adjust(mutable t: &testing::T) {
    let old = runtime::set_mutex_profile_fraction(1)
    defer runtime::set_mutex_profile_fraction(old)
    if old != 0 {
        t.fatalf("need MutexProfileRate 0, got %d", old)
    }
    let read_profile = function() -> (int64, int64) {
        let mutable contentions: int64 = 0
        let mutable delay: int64 = 0
        let mutable w = bytes::Buffer {}
        lookup("mutex").write_to(&w, 0)
        let (mutable p, err) = profile::parse(&w)
        if err != nil {
            t.fatalf("failed to parse profile: %v", err)
        }
        t.logf("parsed proto: %s", p)
        {
            let err = p.check_valid()
            if err != nil {
                t.fatalf("invalid profile: %v", err)
            }
        }
        for s in p.sample {
            let mutable match: boolean = false
            let mutable runtime_internal: boolean = false
            for l in s.location {
                for line in l.line {
                    if line.function.name == "runtime/pprof.blockMutex.func1" {
                        match = true
                    }
                    if line.function.name == "runtime.unlock" {
                        runtime_internal = true
                    }
                }
            }
            if match and not runtime_internal {
                contentions += s.value[0]
                delay += s.value[1]
            }
        }
        return (contentions, delay)
    }
    block_mutex(t)
    let (contentions, delay) = read_profile()
    if contentions == 0 {
        t.fatal("did not see expected function in profile")
    }
    runtime::set_mutex_profile_fraction(0)
    let (new_contentions, new_delay) = read_profile()
    if new_contentions != contentions or new_delay != delay {
        t.fatalf("sample value changed: got [%d, %d], want [%d, %d]", new_contentions, new_delay, contentions, delay)
    }
}

function func1(c: Channel<integer>) {
    c.receive()
}

function func2(c: Channel<integer>) {
    c.receive()
}

function func3(c: Channel<integer>) {
    c.receive()
}

function func4(c: Channel<integer>) {
    c.receive()
}

//go:linkname test_goroutine_counts runtime/pprof.TestGoroutineCounts
export function test_goroutine_counts(mutable t: &testing::T) {
    defer runtime::gomaxprocs(runtime::gomaxprocs(1))
    let c = Channel<integer>::new()
    {
        let mutable i = 0
        while i < 100 {
            when {
                i % 10 == 0 => {
                    concurrently { func1(c) }
                }
                i % 2 == 0 => {
                    concurrently { func2(c) }
                }
                _ => {
                    concurrently { func3(c) }
                }
            }
            {
                let mutable j = 0
                while j < 5 {
                    runtime::gosched()
                    j += 1
                }
            }
            i += 1
        }
    }
    let ctx = context::background()
    do(ctx, labels("label", "value"), function(_: context::Context) {
        {
            let mutable i = 0
            while i < 89 {
                when {
                    i % 10 == 0 => {
                        concurrently { func1(c) }
                    }
                    i % 2 == 0 => {
                        concurrently { func2(c) }
                    }
                    _ => {
                        concurrently { func3(c) }
                    }
                }
                {
                    let mutable j = 0
                    while j < 5 {
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    })
    set_goroutine_labels(with_labels(context::background(), labels("self-label", "self-value")))
    defer set_goroutine_labels(context::background())
    let mutable garbage = &(&integer)::zero()
    let fing_ready = Channel<struct {}>::new()
    runtime::set_finalizer(garbage, function(v: &&integer) {
        do(context::background(), labels("fing-label", "fing-value"), function(ctx: context::Context) {
            fing_ready.close()
            c.receive()
        })
    })
    garbage = nil
    {
        let mutable i = 0
        while i < 2 {
            runtime::gc()
            i += 1
        }
    }
    fing_ready.receive()
    let mutable w = bytes::Buffer {}
    let mutable goroutine_prof = lookup("goroutine")
    goroutine_prof.write_to(&w, 1)
    let prof = w.string()
    let mutable labels_1 = LabelMap { set: label_pkg::new_set(labels("label", "value").list) }
    let label_str = "\n# labels: " + labels_1.string()
    let mutable self_label = LabelMap { set: label_pkg::new_set(labels("self-label", "self-value").list) }
    let self_label_str = "\n# labels: " + self_label.string()
    let mutable fing_label = LabelMap { set: label_pkg::new_set(labels("fing-label", "fing-value").list) }
    let fing_label_str = "\n# labels: " + fing_label.string()
    let ordered_prefix = [
        "\n50 @ ", "\n44 @", label_str, "\n40 @", "\n36 @", label_str, "\n10 @", "\n9 @",
        label_str, "\n1 @"
    ]
    if not contains_in_order(prof, ordered_prefix.appending(self_label_str)...) {
        t.errorf("expected sorted goroutine counts with Labels:\n%s", prof)
    }
    if not contains_in_order(prof, ordered_prefix.appending(fing_label_str)...) {
        t.errorf("expected sorted goroutine counts with Labels:\n%s", prof)
    }
    w.reset()
    goroutine_prof.write_to(&w, 0)
    let (mutable p, err) = profile::parse(&w)
    if err != nil {
        t.errorf("error parsing protobuf profile: %v", err)
    }
    {
        let err = p.check_valid()
        if err != nil {
            t.errorf("protobuf profile is invalid: %v", err)
        }
    }
    let expected_labels = {
        50: ({string: string})::new(),
        44: { "label": "value" },
        40: ({string: string})::new(),
        36: { "label": "value" },
        10: ({string: string})::new(),
        9: { "label": "value" },
        1: { "self-label": "self-value", "fing-label": "fing-value" },
    }
    if not contains_counts_labels(p, expected_labels) {
        t.errorf("expected count profile to contain goroutines with counts and labels %v, got %v", expected_labels, p)
    }
    c.close()
    time::sleep(10 * time::MILLISECOND)
}

//go:linkname contains_in_order runtime/pprof.containsInOrder
function contains_in_order(mutable s: string, all: [string]...) -> boolean {
    for t in all {
        let mutable ok: boolean = false
        {
            (_, s, ok) = strings::cut(s, t)
            if not ok {
                return false
            }
        }
    }
    return true
}

//go:linkname contains_counts_labels runtime/pprof.containsCountsLabels
function contains_counts_labels(prof: &profile::Profile, count_labels: {int64: {string: string}}) -> boolean {
    let mutable m = ({int64: integer})::new()
    struct Nkey {
        count: int64,
        key: string,
        val: string,
    }
    let mutable n = ({Nkey: integer})::new()
    for (c, kv) in count_labels {
        m[c] += 1
        for (k, v) in kv {
            n[Nkey { count: c, key: k, val: v }] += 1
        }
    }
    for s in prof.sample {
        if s.value.length() != 1 {
            return false
        }
        m[s.value[0]] -= 1
        for (k, vs) in s.label {
            for v in vs {
                n[Nkey { count: s.value[0], key: k, val: v }] -= 1
            }
        }
    }
    for n in m.values() {
        if n > 0 {
            return false
        }
    }
    for ncnt in n.values() {
        if ncnt != 0 {
            return false
        }
    }
    return true
}

//go:linkname goroutine_leak_example runtime/pprof.goroutineLeakExample
// Inlining disabled to make identification simpler.
//go:noinline
function goroutine_leak_example() {
    Channel<struct {}>::new().receive()
    panic("unreachable")
}

//go:linkname test_goroutine_leak_profile_concurrency runtime/pprof.TestGoroutineLeakProfileConcurrency
export function test_goroutine_leak_profile_concurrency(mutable t: &testing::T) {
    const LEAK_COUNT = 3
    testenv::must_have_parallelism(t)
    let mutable regex_leak_count = regexp::must_compile("goroutineleak profile: total ")
    let mutable white_space = regexp::must_compile("\\s+")
    let mutable goroutine_prof = lookup("goroutine")
    let mutable goroutine_leak_prof = goroutine_leak_profile
    let count_leaks = function(mutable t: &testing::T, prof_text: string) -> int64 {
        t.helper()
        let mutable parts = regex_leak_count.split(prof_text, -1)
        if parts.length() < 2 {
            t.fatalf("goroutineleak profile does not contain 'goroutineleak profile: total ': %s\nparts: %v", prof_text, parts)
        }
        parts = white_space.split(parts[1], -1)
        let (count, err) = strconv::parse_int(parts[0], 10, 64)
        if err != nil {
            t.fatalf("goroutineleak profile count is not a number: %s\nerror: %v", prof_text, err)
        }
        return count
    }
    let check_frame = function(mutable t: &testing::T, i: integer, j: integer, locations: [&profile::Location], func_name: string) {
        if locations.length() <= i {
            t.errorf("leaked goroutine stack locations: out of range index %d, length %d", i, locations.length())
            return
        }
        let location = locations[i]
        if location.line.length() <= j {
            t.errorf("leaked goroutine stack location lines: out of range index %d, length %d", j, location.line.length())
            return
        }
        if location.line[j].function.name != func_name {
            t.errorf("leaked goroutine stack expected %s as location[%d].Line[%d] but found %s (%s:%d)", func_name, i, j, location.line[j].function.name, location.line[j].function.filename, location.line[j].line)
        }
    }
    let check_leak_stack = function(mutable t: &testing::T) -> (uintptr, [&profile::Location], {string: [string]}) -> unit {
        return function(pc: uintptr, locations: [&profile::Location], _: {string: [string]}) {
            if pc != LEAK_COUNT {
                t.errorf("expected %d leaked goroutines with specific stack configurations, but found %d", LEAK_COUNT, pc)
                return
            }
            if locations.length() < 4 or locations.length() > 5 {
                let mutable message = fmt::sprintf("leaked goroutine stack expected 4 or 5 locations but found %d", locations.length())
                for location in locations {
                    for line in location.line {
                        message += fmt::sprintf("\n%s:%d", line.function.name, line.line)
                    }
                }
                t.errorf("%s", message)
                return
            }
            check_frame(t, 0, 0, locations, "runtime.gopark")
            check_frame(t, 1, 0, locations, "runtime.chanrecv")
            check_frame(t, 2, 0, locations, "runtime.chanrecv1")
            check_frame(t, 3, 0, locations, "runtime/pprof.goroutineLeakExample")
            if locations.length() == 5 {
                check_frame(t, 4, 0, locations, "runtime/pprof.TestGoroutineLeakProfileConcurrency.func4")
            }
        }
    }
    // Leak some tasks that will feature in the task leak profile
    const TOTAL_LEAKED = LEAK_COUNT * 2
    {
        let mutable i = 0
        while i < LEAK_COUNT {
            concurrently { goroutine_leak_example() }
            concurrently { function() {
                goroutine_leak_example()
                panic("unreachable")
            }() }
            i += 1
        }
    }
    let mutable attempts = 0
    let start_time = time::now()
    let mutable wait_for = 10 * time::MILLISECOND
    loop {
        time::sleep(wait_for)
        let mutable w = strings::Builder {}
        goroutine_leak_prof.write_to(&w, 1)
        let n = count_leaks(t, w.string())
        if n >= TOTAL_LEAKED {
            break
        }
        attempts += 1
        t.logf("waiting for leak: attempt %d (t=%s): found %d leaked goroutines", attempts, time::since(start_time), n)
        wait_for *= 2
        if wait_for > time::SECOND {
            wait_for = time::SECOND
        }
    }
    t.run("profile contains leak", function(t: &testing::T) {
        let mutable w = strings::Builder {}
        goroutine_leak_prof.write_to(&w, 0)
        parse_profile(t, w.string() as [byte], check_leak_stack(t))
    })
    t.run("leak persists between sequential profiling runs", function(t: &testing::T) {
        {
            let mutable i = 0
            while i < 2 {
                let mutable w = strings::Builder {}
                goroutine_leak_prof.write_to(&w, 0)
                parse_profile(t, w.string() as [byte], check_leak_stack(t))
                i += 1
            }
        }
    })
    let quick_check_for_goroutine = function(mutable t: &testing::T, prof_type: string, leak: string, prof_text: string) {
        if not strings::contains(prof_text, leak) {
            t.errorf("%s profile does not contain expected leaked goroutine %s: %s", prof_type, leak, prof_text)
        }
    }
    // TODO(thepudds,vsaioc): the next two subtests would ideally find totalLeaked tasks,
    // but in rare cases they seem to be 1 short, leading to intermittent flakes. Perhaps this
    // is "expected" due to a convervative scan keeping something alive or some other rare event.
    // Deflake for now by allowing a small margin of error. #79452 is for finding a true root
    // cause, improving this test, or adjusting the leak profiler if warranted.
    const MIN_WANT_LEAKS = TOTAL_LEAKED - 1
    t.run("overlapping profile requests", function(mutable t: &testing::T) {
        let mutable ctx = context::background()
        let mutable cancel: context::CancelFunc = nil
        (ctx, cancel) = context::with_timeout(ctx, time::SECOND)
        defer cancel()
        let mutable wg = sync::WaitGroup {}
        {
            let mutable i = 0
            while i < 2 {
                wg.add(1)
                do(ctx, labels("i", fmt::sprint(i)), function(_: context::Context) {
                    concurrently { function() {
                        defer wg.done()
                        while ctx.err() == nil {
                            let mutable w = strings::Builder {}
                            goroutine_leak_prof.write_to(&w, 1)
                            let got = count_leaks(t, w.string())
                            if got < MIN_WANT_LEAKS or got > TOTAL_LEAKED {
                                t.errorf("expected at least %d and at most %d goroutines leaked, got %d: %s", MIN_WANT_LEAKS, TOTAL_LEAKED, got, w.string())
                            }
                            quick_check_for_goroutine(t, "goroutineleak", "runtime/pprof.goroutineLeakExample", w.string())
                        }
                    }() }
                })
                i += 1
            }
        }
        wg.wait()
    })
    t.run("overlapping goroutine and goroutine leak profile requests", function(mutable t: &testing::T) {
        let mutable ctx = context::background()
        let mutable cancel: context::CancelFunc = nil
        (ctx, cancel) = context::with_timeout(ctx, time::SECOND)
        defer cancel()
        let mutable wg = sync::WaitGroup {}
        {
            let mutable i = 0
            while i < 2 {
                wg.add(2)
                do(ctx, labels("i", fmt::sprint(i)), function(_: context::Context) {
                    concurrently { function() {
                        defer wg.done()
                        while ctx.err() == nil {
                            let mutable w = strings::Builder {}
                            goroutine_leak_prof.write_to(&w, 1)
                            let got = count_leaks(t, w.string())
                            if got < MIN_WANT_LEAKS or got > TOTAL_LEAKED {
                                t.errorf("expected at least %d and at most %d goroutines leaked, got %d: %s", MIN_WANT_LEAKS, TOTAL_LEAKED, got, w.string())
                            }
                            quick_check_for_goroutine(t, "goroutineleak", "runtime/pprof.goroutineLeakExample", w.string())
                        }
                    }() }
                    concurrently { function() {
                        defer wg.done()
                        while ctx.err() == nil {
                            let mutable w = strings::Builder {}
                            goroutine_prof.write_to(&w, 1)
                            quick_check_for_goroutine(t, "goroutine", "runtime/pprof.goroutineLeakExample", w.string())
                        }
                    }() }
                })
                i += 1
            }
        }
        wg.wait()
    })
}

//go:linkname test_goroutine_profile_concurrency runtime/pprof.TestGoroutineProfileConcurrency
export function test_goroutine_profile_concurrency(mutable t: &testing::T) {
    testenv::must_have_parallelism(t)
    let mutable goroutine_prof = lookup("goroutine")
    let profiler_calls = function(s: string) -> integer {
        return strings::count(s, "\truntime/pprof.runtime_goroutineProfileWithLabels+")
    }
    let includes_finalizer_or_cleanup = function(s: string) -> boolean {
        return strings::contains(s, "runtime.runFinalizers") or strings::contains(s, "runtime.runCleanups")
    }
    t.run("overlapping profile requests", function(mutable t: &testing::T) {
        let mutable ctx = context::background()
        let mutable cancel: context::CancelFunc = nil
        (ctx, cancel) = context::with_timeout(ctx, 10 * time::SECOND)
        defer cancel()
        let mutable wg = sync::WaitGroup {}
        {
            let mutable i = 0
            while i < 2 {
                wg.add(1)
                do(ctx, labels("i", fmt::sprint(i)), function(_: context::Context) {
                    concurrently { function() {
                        defer wg.done()
                        while ctx.err() == nil {
                            let mutable w = strings::Builder {}
                            goroutine_prof.write_to(&w, 1)
                            let prof = w.string()
                            let count = profiler_calls(prof)
                            if count >= 2 {
                                t.logf("prof %d\n%s", count, prof)
                                cancel()
                            }
                        }
                    }() }
                })
                i += 1
            }
        }
        wg.wait()
    })
    t.run("finalizer not present", function(mutable t: &testing::T) {
        let mutable w = strings::Builder {}
        goroutine_prof.write_to(&w, 1)
        let prof = w.string()
        if includes_finalizer_or_cleanup(prof) {
            t.errorf("profile includes finalizer or cleanup (but should be marked as system):\n%s", prof)
        }
    })
    t.run("finalizer present", function(mutable t: &testing::T) {
        // T is a pointer type so it won't be allocated by the tiny
        // allocator, which can lead to its finalizer not being called
        // during this test
        type T = &byte
        let mutable obj = &T::zero()
        let ch1 = Channel<integer>::new()
        let ch2 = Channel<integer>::new()
        defer ch2.close()
        runtime::set_finalizer(obj, function(_: any) {
            ch1.close()
            ch2.receive()
        })
        obj = nil
        {
            let mutable i = 10
            while i >= 0 {
                wait race {
                    ch1.receive() => {
                    }
                    _ => {
                        if i == 0 {
                            t.fatalf("finalizer did not run")
                        }
                        runtime::gc()
                    }
                }
                i -= 1
            }
        }
        let mutable w = strings::Builder {}
        goroutine_prof.write_to(&w, 1)
        let prof = w.string()
        if not includes_finalizer_or_cleanup(prof) {
            t.errorf("profile does not include finalizer (and it should be marked as user):\n%s", prof)
        }
    })
    let test_launches = function(mutable t: &testing::T) {
        let mutable done = sync::WaitGroup {}
        defer done.wait()
        let mutable ctx = context::background()
        let mutable cancel: context::CancelFunc = nil
        (ctx, cancel) = context::with_cancel(ctx)
        defer cancel()
        let ch = Channel<integer>::new()
        defer ch.close()
        let mutable ready = sync::WaitGroup {}
        ready.add(1)
        done.add(1)
        concurrently { function() {
            defer done.done()
            {
                let mutable i = 0
                while ctx.err() == nil {
                    set_goroutine_labels(with_labels(ctx, labels(t.name() + "-loop-i", fmt::sprint(i))))
                    done.add(1)
                    concurrently { function() {
                        ch.receive()
                        done.done()
                    }() }
                    {
                        let mutable j = 0
                        while j < i {
                            runtime::gosched()
                            j += 1
                        }
                    }
                    if i == 0 {
                        ready.done()
                    }
                    i += 1
                }
            }
        }() }
        ready.add(1)
        let mutable churn: (integer) -> unit = nil
        churn = function(i: integer) {
            set_goroutine_labels(with_labels(ctx, labels(t.name() + "-churn-i", fmt::sprint(i))))
            if i == 0 {
                ready.done()
            } else if i % 16 == 0 {
                runtime::gosched()
            }
            if ctx.err() == nil {
                concurrently { churn(i + 1) }
            }
        }
        concurrently { function() {
            churn(0)
        }() }
        ready.wait()
        let mutable w: [bytes::Buffer; 3] = ([bytes::Buffer; 3])::zero()
        for i in 0..<w.length() {
            goroutine_prof.write_to(&w[i], 0)
        }
        for i in 0..<w.length() {
            let (p, err) = profile::parse(bytes::new_reader(w[i].bytes()))
            if err != nil {
                t.errorf("error parsing protobuf profile: %v", err)
            }
            let mutable counts = ({string: integer})::new()
            for s in p.sample {
                let label = s.label[t.name() + "-loop-i"]
                if label.length() > 0 {
                    counts[label[0]] += 1
                }
            }
            {
                let mutable j = 0
                let max = counts.length() - 1
                while j <= max {
                    let n = counts[fmt::sprint(j)]
                    if n == 1 or (n == 2 and j == max) {
                        j += 1
                        continue
                    }
                    t.errorf("profile #%d's goroutines with label loop-i:%d; %d != 1 (or 2 for the last entry, %d)", i + 1, j, n, max)
                    t.logf("counts %v", counts)
                    break
                    j += 1
                }
            }
        }
    }
    let mutable runs = 100
    if testing::short() {
        runs = 5
    }
    {
        let mutable i = 0
        while i < runs {
            t.run("goroutine launches", test_launches)
            i += 1
        }
    }
}

//go:linkname test_goroutine_profile_coro runtime/pprof.TestGoroutineProfileCoro
// Regression test for #69998.
export function test_goroutine_profile_coro(t: &testing::T) {
    testenv::must_have_parallelism(t)
    let mutable goroutine_prof = lookup("goroutine")
    let iter_func = function() {
        let (p, stop) = iter::pull2(function(yield: (integer, integer) -> boolean) {
            {
                let mutable i = 0
                while i < 10000 {
                    if not yield(i, i) {
                        return
                    }
                    i += 1
                }
            }
        })
        defer stop()
        loop {
            let (_, _, ok) = p()
            if not ok {
                break
            }
        }
    }
    let mutable wg = sync::WaitGroup {}
    let done = Channel<struct {}>::new()
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        loop {
            iter_func()
            wait race {
                done.receive() => {
                }
                _ => {
                }
            }
        }
    }() }
    goroutine_prof.write_to(io::discard, 1)
}

//go:linkname test_goroutine_profile_issue74090 runtime/pprof.TestGoroutineProfileIssue74090
// This test tries to provoke a situation wherein the finalizer task is
// erroneously inspected by the task profiler in such a way that could
// cause a crash. See go.dev/issue/74090.
export function test_goroutine_profile_issue74090(t: &testing::T) {
    testenv::must_have_parallelism(t)
    let mutable goroutine_prof = lookup("goroutine")
    // T is a pointer type so it won't be allocated by the tiny
    // allocator, which can lead to its finalizer not being called
    // during this test.
    type T = &byte
    for _ in 0..<10 {
        let mutable objs: [&T] = nil
        for _ in 0..<10000 {
            let obj = &T::zero()
            runtime::set_finalizer(obj, function(_: any) {
            })
            objs = objs.appending(obj)
        }
        objs = nil
        runtime::gc()
        let mutable w = strings::Builder {}
        goroutine_prof.write_to(&w, 1)
    }
}

//go:linkname benchmark_goroutine runtime/pprof.BenchmarkGoroutine
export function benchmark_goroutine(mutable b: &testing::B) {
    let with_idle = function(n: integer, fn: (&testing::B) -> unit) -> (&testing::B) -> unit {
        return function(b: &testing::B) {
            let c = Channel<integer>::new()
            let mutable ready = sync::WaitGroup {}
            let mutable done = sync::WaitGroup {}
            defer function() {
                c.close()
                done.wait()
            }()
            {
                let mutable i = 0
                while i < n {
                    ready.add(1)
                    done.add(1)
                    concurrently { function() {
                        ready.done()
                        c.receive()
                        done.done()
                    }() }
                    i += 1
                }
            }
            ready.wait()
            {
                let mutable i = 0
                while i < 5 {
                    runtime::gosched()
                    i += 1
                }
            }
            fn(b)
        }
    }
    let with_churn = function(fn: (&testing::B) -> unit) -> (&testing::B) -> unit {
        return function(mutable b: &testing::B) {
            let mutable ctx = context::background()
            let mutable cancel: context::CancelFunc = nil
            (ctx, cancel) = context::with_cancel(ctx)
            defer cancel()
            let mutable ready = sync::WaitGroup {}
            ready.add(1)
            let mutable count: int64 = 0
            let mutable churn: (integer) -> unit = nil
            churn = function(i: integer) {
                set_goroutine_labels(with_labels(ctx, labels("churn-i", fmt::sprint(i))))
                atomic::add_int64(&count, 1)
                if i == 0 {
                    ready.done()
                }
                if ctx.err() == nil {
                    concurrently { churn(i + 1) }
                }
            }
            concurrently { function() {
                churn(0)
            }() }
            ready.wait()
            fn(b)
            b.report_metric((atomic::load_int64(&count) as float) / (b.n as float), "concurrent_launches/op")
        }
    }
    let bench_write_to = function(mutable b: &testing::B) {
        let mutable goroutine_prof = lookup("goroutine")
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                goroutine_prof.write_to(io::discard, 0)
                i += 1
            }
        }
        b.stop_timer()
    }
    let bench_goroutine_profile = function(mutable b: &testing::B) {
        let p = ([runtime::StackRecord])::with_length(10000)
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                runtime::goroutine_profile(p)
                i += 1
            }
        }
        b.stop_timer()
    }
    for n in [50, 500, 5000] {
        b.run(fmt::sprintf("Profile.WriteTo idle %d", n), with_idle(n, bench_write_to))
        b.run(fmt::sprintf("Profile.WriteTo churn %d", n), with_idle(n, with_churn(bench_write_to)))
        b.run(fmt::sprintf("runtime.GoroutineProfile churn %d", n), with_idle(n, with_churn(bench_goroutine_profile)))
    }
}

//go:linkname empty_call_stack_test_run runtime/pprof.emptyCallStackTestRun
let mutable empty_call_stack_test_run: int64

//go:linkname test_empty_call_stack runtime/pprof.TestEmptyCallStack
// Issue 18836.
export function test_empty_call_stack(mutable t: &testing::T) {
    let name = fmt::sprintf("test18836_%d", empty_call_stack_test_run)
    empty_call_stack_test_run += 1
    t.parallel()
    let mutable buf = strings::Builder {}
    let mutable p = new_profile(name)
    p.add("foo", 47674)
    p.write_to(&buf, 1)
    p.remove("foo")
    let got = buf.string()
    let prefix = name + " profile: total 1\n"
    if not strings::has_prefix(got, prefix) {
        t.fatalf("got:\n\t%q\nwant prefix:\n\t%q\n", got, prefix)
    }
    let lostevent = "lostProfileEvent"
    if not strings::contains(got, lostevent) {
        t.fatalf("got:\n\t%q\ndoes not contain:\n\t%q\n", got, lostevent)
    }
}

//go:linkname stack_contains_labeled runtime/pprof.stackContainsLabeled
// stack_contains_labeled takes a spec like funcname;key=value and matches if the stack has that key
// and value and has funcname somewhere in the stack.
function stack_contains_labeled(spec: string, count: uintptr, stk: [&profile::Location], labels: {string: [string]}) -> boolean {
    let (base, kv, mutable ok) = strings::cut(spec, ";")
    if not ok {
        panic("no semicolon in key/value spec")
    }
    let mutable k: string = ""
    let mutable v: string = ""
    (k, v, ok) = strings::cut(kv, "=")
    if not ok {
        panic("missing = in key/value spec")
    }
    if not slices::contains(labels[k], v) {
        return false
    }
    return stack_contains(base, count, stk, labels)
}

//go:linkname test_cpu_profile_label runtime/pprof.TestCPUProfileLabel
export function test_cpu_profile_label(t: &testing::T) {
    let matches = match_and_avoid_stacks(stack_contains_labeled, ["runtime/pprof.cpuHogger;key=value"], avoid_functions())
    test_cpu_profile_inner(t, matches, function(dur: time::Duration) {
        do(context::background(), labels("key", "value"), function(_: context::Context) {
            cpu_hogger(cpu_hog1, &salt1, dur)
        })
    })
}

//go:linkname test_label_race runtime/pprof.TestLabelRace
export function test_label_race(t: &testing::T) {
    testenv::must_have_parallelism(t)
    let matches = match_and_avoid_stacks(stack_contains_labeled, ["runtime/pprof.cpuHogger;key=value"], nil)
    test_cpu_profile_inner(t, matches, function(dur: time::Duration) {
        let start = time::now()
        let mutable wg = sync::WaitGroup {}
        while time::since(start) < dur {
            let mutable salts: [integer; 10] = ([integer; 10])::zero()
            {
                let mutable i = 0
                while i < 10 {
                    wg.add(1)
                    concurrently { function(j: integer) {
                        do(context::background(), labels("key", "value"), function(_: context::Context) {
                            cpu_hogger(cpu_hog1, &salts[j], time::MILLISECOND)
                        })
                        wg.done()
                    }(i) }
                    i += 1
                }
            }
            wg.wait()
        }
    })
}

//go:linkname test_goroutine_profile_label_race runtime/pprof.TestGoroutineProfileLabelRace
export function test_goroutine_profile_label_race(mutable t: &testing::T) {
    testenv::must_have_parallelism(t)
    t.run("reset", function(t: &testing::T) {
        let mutable ctx = context::background()
        let mutable cancel: context::CancelFunc = nil
        (ctx, cancel) = context::with_cancel(ctx)
        defer cancel()
        concurrently { function() {
            let mutable goroutine_prof = lookup("goroutine")
            while ctx.err() == nil {
                let mutable w = strings::Builder {}
                goroutine_prof.write_to(&w, 1)
                let prof = w.string()
                if strings::contains(prof, "loop-i") {
                    cancel()
                }
            }
        }() }
        {
            let mutable i = 0
            while ctx.err() == nil {
                do(ctx, labels("loop-i", fmt::sprint(i)), function(ctx: context::Context) {
                })
                i += 1
            }
        }
    })
    t.run("churn", function(t: &testing::T) {
        let mutable ctx = context::background()
        let mutable cancel: context::CancelFunc = nil
        (ctx, cancel) = context::with_cancel(ctx)
        defer cancel()
        let mutable ready = sync::WaitGroup {}
        ready.add(1)
        let mutable churn: (integer) -> unit = nil
        churn = function(i: integer) {
            set_goroutine_labels(with_labels(ctx, labels("churn-i", fmt::sprint(i))))
            if i == 0 {
                ready.done()
            }
            if ctx.err() == nil {
                concurrently { churn(i + 1) }
            }
        }
        concurrently { function() {
            churn(0)
        }() }
        ready.wait()
        let mutable goroutine_prof = lookup("goroutine")
        {
            let mutable i = 0
            while i < 10 {
                goroutine_prof.write_to(io::discard, 1)
                i += 1
            }
        }
    })
}

//go:linkname test_label_systemstack runtime/pprof.TestLabelSystemstack
// test_label_systemstack makes sure CPU profiler samples of tasks running
// on systemstack include the correct pprof labels. See issue #48577
export function test_label_systemstack(mutable t: &testing::T) {
    let gogc = debug::set_gc_percent(100)
    debug::set_gc_percent(gogc)
    let matches = match_and_avoid_stacks(stack_contains_labeled, ["runtime.systemstack;key=value"], avoid_functions())
    let p = test_cpu_profile_inner(t, matches, function(dur: time::Duration) {
        do(context::background(), labels("key", "value"), function(ctx: context::Context) {
            parallel_label_hog(ctx, dur, gogc)
        })
    })
    for s in p.sample {
        let is_labeled = s.label != nil and slices::contains(s.label["key"], "value")
        let mutable may_be_labeled: boolean = false
        let mutable must_be_labeled: string = ""
        let mutable must_not_be_labeled: string = ""
        for loc in s.location {
            for l in loc.line {
                when l.function.name is {
                    "runtime/pprof.labelHog" | "runtime/pprof.parallelLabelHog" | "runtime/pprof.parallelLabelHog.func1" => {
                        must_be_labeled = l.function.name
                    }
                    "runtime/pprof.Do" => {
                        may_be_labeled = true
                    }
                    "runtime.bgsweep" | "runtime.bgscavenge" | "runtime.forcegchelper" | "runtime.gcBgMarkWorker" | "runtime.runFinalizers" | "runtime.runCleanups" | "runtime.sysmon" => {
                        must_not_be_labeled = l.function.name
                    }
                    "gogo" | "gosave_systemstack_switch" | "racecall" => {
                        may_be_labeled = true
                    }
                }
                if strings::has_prefix(l.function.name, "runtime.") {
                    may_be_labeled = true
                }
            }
        }
        let error_stack = function(f: string, args: [any]...) {
            let mutable buf = strings::Builder {}
            fprint_stack(&buf, s.location)
            t.errorf("%s: %s", fmt::sprintf(f, args...), buf.string())
        }
        if must_be_labeled != "" and must_not_be_labeled != "" {
            error_stack("sample contains both %s, which must be labeled, and %s, which must not be labeled", must_be_labeled, must_not_be_labeled)
            continue
        }
        if must_be_labeled != "" or must_not_be_labeled != "" {
            may_be_labeled = false
        }
        if may_be_labeled {
            continue
        }
        if must_be_labeled != "" and not is_labeled {
            error_stack("sample must be labeled because of %s, but is not", must_be_labeled)
        }
        if must_not_be_labeled != "" and is_labeled {
            error_stack("sample must not be labeled because of %s, but is", must_not_be_labeled)
        }
    }
}

//go:linkname label_hog runtime/pprof.labelHog
// label_hog is designed to burn CPU time in a way that a high number of CPU
// samples end up running on systemstack.
function label_hog(stop: Channel<struct {}>, gogc: integer) {
    runtime::gc()
    {
        let mutable i = 0
        loop {
            wait race {
                stop.receive() => {
                    return
                }
                _ => {
                    debug::set_gc_percent(gogc)
                }
            }
            i += 1
        }
    }
}

//go:linkname parallel_label_hog runtime/pprof.parallelLabelHog
// parallel_label_hog runs GOMAXPROCS tasks running labelHog.
function parallel_label_hog(ctx: context::Context, dur: time::Duration, gogc: integer) {
    let mutable wg = sync::WaitGroup {}
    let stop = Channel<struct {}>::new()
    {
        let mutable i = 0
        while i < runtime::gomaxprocs(0) {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                label_hog(stop, gogc)
            }() }
            i += 1
        }
    }
    time::sleep(dur)
    stop.close()
    wg.wait()
}

//go:linkname test_atomic_load_store64 runtime/pprof.TestAtomicLoadStore64
// Check that there is no deadlock when the program receives SIGPROF while in
// 64bit atomics' critical section. Used to happen on mips{,le}. See #20146.
export function test_atomic_load_store64(mutable t: &testing::T) {
    let (mutable f, err) = os::create_temp("", "profatomic")
    if err != nil {
        t.fatalf("TempFile: %v", err)
    }
    defer os::remove(f.name())
    defer f.close()
    {
        let err = start_cpu_profile(f)
        if err != nil {
            t.fatal(err)
        }
    }
    defer stop_cpu_profile()
    let mutable flag: uint64 = 0
    let done = Channel<boolean>::new(1)
    concurrently { function() {
        while atomic::load_uint64(&flag) == 0 {
            runtime::gosched()
        }
        done.send(true)
    }() }
    time::sleep(50 * time::MILLISECOND)
    atomic::store_uint64(&flag, 1)
    done.receive()
}

//go:linkname test_traceback_all runtime/pprof.TestTracebackAll
export function test_traceback_all(mutable t: &testing::T) {
    let (mutable f, err) = os::create_temp("", "proftraceback")
    if err != nil {
        t.fatalf("TempFile: %v", err)
    }
    defer os::remove(f.name())
    defer f.close()
    {
        let err = start_cpu_profile(f)
        if err != nil {
            t.fatal(err)
        }
    }
    defer stop_cpu_profile()
    let ch = Channel<integer>::new()
    defer ch.close()
    let count = 10
    {
        let mutable i = 0
        while i < count {
            concurrently { function() {
                ch.receive()
            }() }
            i += 1
        }
    }
    let mutable n = 10000
    if testing::short() {
        n = 500
    }
    let buf = ([byte])::with_length(10 * 1024)
    {
        let mutable i = 0
        while i < n {
            runtime::stack(buf, true)
            i += 1
        }
    }
}

//go:linkname test_try_add runtime/pprof.TestTryAdd
// test_try_add tests the cases that are hard to test with real program execution.
// For example, the current go compilers may not always inline functions
// involved in recursion but that may not be true in the future compilers. This
// tests such cases by using fake call sequences and forcing the profile build
// utilizing translateCPUProfile defined in proto_test.go
export function test_try_add(mutable t: &testing::T) {
    {
        let (_, found) = find_inlined_call(inlined_caller_dump, 4 << 10)
        if not found {
            t.skip("Can't determine whether anything was inlined into inlinedCallerDump.")
        }
    }
    let mutable pcs = ([uintptr])::with_length(2)
    inlined_caller_dump(pcs)
    let mutable inlined_caller_stack = ([uint64])::with_length(2)
    for i in 0..<pcs.length() {
        inlined_caller_stack[i] = pcs[i] as uint64
    }
    let wrapper_p_cs = ([uintptr])::with_length(1)
    inlined_wrapper_caller_dump(wrapper_p_cs)
    {
        let (_, found) = find_inlined_call(recursion_chain_bottom, 4 << 10)
        if not found {
            t.skip("Can't determine whether anything was inlined into recursionChainBottom.")
        }
    }
    pcs = ([uintptr])::with_length(6)
    recursion_chain_top(1, pcs)
    let mutable recursion_stack = ([uint64])::with_length(pcs.length())
    for i in 0..<pcs.length() {
        recursion_stack[i] = pcs[i] as uint64
    }
    let period = (2000 * 1000) as int64
    let test_cases: [struct { name: string, input: [uint64], count: integer, want_locs: [[string]], want_samples: [&profile::Sample] }] = [struct { name: string, input: [uint64], count: integer, want_locs: [[string]], want_samples: [&profile::Sample] } {
        name: "full_stack_trace",
        input: [3, 0, 500, 5, 0, 50, inlined_caller_stack[0], inlined_caller_stack[1]],
        count: 2,
        want_locs: [["runtime/pprof.inlinedCalleeDump", "runtime/pprof.inlinedCallerDump"]],
        want_samples: [&profile::Sample { value: [50, 50 * period], location: [&profile::Location { id: 1 }] }],
    }, struct { name: string, input: [uint64], count: integer, want_locs: [[string]], want_samples: [&profile::Sample] } {
        name: "bug35538",
        input: [
            3, 0, 500, 7, 0, 10, inlined_caller_stack[0], inlined_caller_stack[1],
            inlined_caller_stack[0], inlined_caller_stack[1], 5, 0, 20, inlined_caller_stack[0],
            inlined_caller_stack[1]
        ],
        count: 3,
        want_locs: [["runtime/pprof.inlinedCalleeDump", "runtime/pprof.inlinedCallerDump"]],
        want_samples: [&profile::Sample { value: [10, 10 * period], location: [&profile::Location { id: 1 }, &profile::Location { id: 1 }] }, &profile::Sample { value: [20, 20 * period], location: [&profile::Location { id: 1 }] }],
    }, struct { name: string, input: [uint64], count: integer, want_locs: [[string]], want_samples: [&profile::Sample] } {
        name: "bug38096",
        input: [3, 0, 500, 4, 0, 0, 4242],
        count: 2,
        want_locs: [["runtime/pprof.lostProfileEvent"]],
        want_samples: [&profile::Sample { value: [4242, 4242 * period], location: [&profile::Location { id: 1 }] }],
    }, struct { name: string, input: [uint64], count: integer, want_locs: [[string]], want_samples: [&profile::Sample] } {
        name: "directly_recursive_func_is_not_inlined",
        input: [
            3, 0, 500, 5, 0, 30, inlined_caller_stack[0], inlined_caller_stack[0], 4, 0, 40,
            inlined_caller_stack[0]
        ],
        count: 3,
        want_locs: [["runtime/pprof.inlinedCalleeDump"], ["runtime/pprof.inlinedCallerDump"]],
        want_samples: [&profile::Sample { value: [30, 30 * period], location: [&profile::Location { id: 1 }, &profile::Location { id: 1 }, &profile::Location { id: 2 }] }, &profile::Sample { value: [40, 40 * period], location: [&profile::Location { id: 1 }, &profile::Location { id: 2 }] }],
    }, struct { name: string, input: [uint64], count: integer, want_locs: [[string]], want_samples: [&profile::Sample] } {
        name: "recursion_chain_inline",
        input: [
            3, 0, 500, 9, 0, 10, recursion_stack[0], recursion_stack[1], recursion_stack[2],
            recursion_stack[3], recursion_stack[4], recursion_stack[5]
        ],
        count: 2,
        want_locs: [["runtime/pprof.recursionChainBottom"], ["runtime/pprof.recursionChainMiddle", "runtime/pprof.recursionChainTop", "runtime/pprof.recursionChainBottom"], ["runtime/pprof.recursionChainMiddle", "runtime/pprof.recursionChainTop", "runtime/pprof.TestTryAdd"]],
        want_samples: [&profile::Sample { value: [10, 10 * period], location: [&profile::Location { id: 1 }, &profile::Location { id: 2 }, &profile::Location { id: 3 }] }],
    }, struct { name: string, input: [uint64], count: integer, want_locs: [[string]], want_samples: [&profile::Sample] } {
        name: "truncated_stack_trace_later",
        input: [
            3, 0, 500, 5, 0, 50, inlined_caller_stack[0], inlined_caller_stack[1], 4, 0, 60,
            inlined_caller_stack[0]
        ],
        count: 3,
        want_locs: [["runtime/pprof.inlinedCalleeDump", "runtime/pprof.inlinedCallerDump"]],
        want_samples: [&profile::Sample { value: [50, 50 * period], location: [&profile::Location { id: 1 }] }, &profile::Sample { value: [60, 60 * period], location: [&profile::Location { id: 1 }] }],
    }, struct { name: string, input: [uint64], count: integer, want_locs: [[string]], want_samples: [&profile::Sample] } {
        name: "truncated_stack_trace_first",
        input: [
            3, 0, 500, 4, 0, 70, inlined_caller_stack[0], 5, 0, 80, inlined_caller_stack[0],
            inlined_caller_stack[1]
        ],
        count: 3,
        want_locs: [["runtime/pprof.inlinedCalleeDump", "runtime/pprof.inlinedCallerDump"]],
        want_samples: [&profile::Sample { value: [70, 70 * period], location: [&profile::Location { id: 1 }] }, &profile::Sample { value: [80, 80 * period], location: [&profile::Location { id: 1 }] }],
    }, struct { name: string, input: [uint64], count: integer, want_locs: [[string]], want_samples: [&profile::Sample] } {
        name: "truncated_stack_trace_only",
        input: [3, 0, 500, 4, 0, 70, inlined_caller_stack[0]],
        count: 2,
        want_locs: [["runtime/pprof.inlinedCalleeDump", "runtime/pprof.inlinedCallerDump"]],
        want_samples: [&profile::Sample { value: [70, 70 * period], location: [&profile::Location { id: 1 }] }],
    }, struct { name: string, input: [uint64], count: integer, want_locs: [[string]], want_samples: [&profile::Sample] } {
        name: "truncated_stack_trace_twice",
        input: [
            3, 0, 500, 4, 0, 70, inlined_caller_stack[0], 5, 0, 80, inlined_caller_stack[1],
            inlined_caller_stack[0]
        ],
        count: 3,
        want_locs: [["runtime/pprof.inlinedCalleeDump", "runtime/pprof.inlinedCallerDump"], ["runtime/pprof.inlinedCallerDump"]],
        want_samples: [&profile::Sample { value: [70, 70 * period], location: [&profile::Location { id: 1 }] }, &profile::Sample { value: [80, 80 * period], location: [&profile::Location { id: 2 }, &profile::Location { id: 1 }] }],
    }, struct { name: string, input: [uint64], count: integer, want_locs: [[string]], want_samples: [&profile::Sample] } {
        name: "expand_wrapper_function",
        input: [3, 0, 500, 4, 0, 50, wrapper_p_cs[0] as uint64],
        count: 2,
        want_locs: [["runtime/pprof.inlineWrapper.dump"]],
        want_samples: [&profile::Sample { value: [50, 50 * period], location: [&profile::Location { id: 1 }] }],
    }]
    for tc in test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            let (p, err) = translate_cpu_profile(tc.input, tc.count)
            if err != nil {
                t.fatalf("translating profile: %v", err)
            }
            t.logf("Profile: %v\n", p)
            let mutable got_loc: [[string]] = nil
            for loc in p.location {
                let mutable names: [string] = nil
                for line in loc.line {
                    names = names.appending(line.function.name)
                }
                got_loc = got_loc.appending(names)
            }
            {
                let got = fmt_json(got_loc)
                let want = fmt_json(tc.want_locs)
                if got != want {
                    t.errorf("Got Location = %+v\n\twant %+v", got, want)
                }
            }
            let mutable got_samples: [&profile::Sample] = nil
            for sample in p.sample {
                let mutable locs: [&profile::Location] = nil
                for loc in sample.location {
                    locs = locs.appending(&profile::Location { id: loc.id })
                }
                got_samples = got_samples.appending(&profile::Sample { value: sample.value, location: locs })
            }
            {
                let got = fmt_json(got_samples)
                let want = fmt_json(tc.want_samples)
                if got != want {
                    t.errorf("Got Samples = %+v\n\twant %+v", got, want)
                }
            }
        })
    }
}

//go:linkname test_time_vdso runtime/pprof.TestTimeVDSO
export function test_time_vdso(mutable t: &testing::T) {
    if runtime::GOOS == "android" {
        testenv::skip_flaky(t, 48655)
    }
    let matches = match_and_avoid_stacks(stack_contains, ["time.now"], avoid_functions())
    let p = test_cpu_profile_inner(t, matches, function(dur: time::Duration) {
        let t0 = time::now()
        loop {
            let t = time::now()
            if t.sub(t0) >= dur {
                return
            }
        }
    })
    for sample in p.sample {
        let mutable seen_now: boolean = false
        for loc in sample.location {
            for line in loc.line {
                if line.function.name == "time.now" {
                    if seen_now {
                        t.fatalf("unexpected recursive time.now")
                    }
                    seen_now = true
                }
            }
        }
    }
}

//go:linkname test_profiler_stack_depth runtime/pprof.TestProfilerStackDepth
export function test_profiler_stack_depth(mutable t: &testing::T) {
    t.cleanup(disable_sampling())
    const DEPTH = 128
    concurrently { produce_profile_events(t, DEPTH) }
    await_blocked_goroutine(t, "chan receive", "goroutineDeep", 1)
    let tests: [struct { profiler: string, prefix: [string] }] = [struct { profiler: string, prefix: [string] } { profiler: "heap", prefix: ["runtime/pprof.allocDeep"] }, struct { profiler: string, prefix: [string] } { profiler: "block", prefix: ["runtime.chanrecv1", "runtime/pprof.blockChanDeep"] }, struct { profiler: string, prefix: [string] } { profiler: "mutex", prefix: ["sync.(*Mutex).Unlock", "runtime/pprof.blockMutexDeep"] }, struct { profiler: string, prefix: [string] } { profiler: "goroutine", prefix: ["runtime.gopark", "runtime.chanrecv", "runtime.chanrecv1", "runtime/pprof.goroutineDeep"] }]
    for test in tests {
        t.run(test.profiler, function(mutable t: &testing::T) {
            let mutable buf = bytes::Buffer {}
            {
                let err = lookup(test.profiler).write_to(&buf, 0)
                if err != nil {
                    t.fatalf("failed to write heap profile: %v", err)
                }
            }
            let (p, err) = profile::parse(&buf)
            if err != nil {
                t.fatalf("failed to parse heap profile: %v", err)
            }
            t.logf("Profile = %v", p)
            let stks = profile_stacks(p)
            let mutable matched_stacks: [[string]] = nil
            for stk in stks {
                if not has_prefix(stk, test.prefix) {
                    continue
                }
                matched_stacks = matched_stacks.appending(stk)
                if stk.length() != DEPTH {
                    continue
                }
                {
                    let root_fn = stk[DEPTH - 1]
                    let want_fn = "runtime/pprof.produceProfileEvents"
                    if root_fn != want_fn {
                        continue
                    }
                }
                return
            }
            for stk in matched_stacks {
                t.logf("matched stack=%s", stk)
                if stk.length() != DEPTH {
                    t.errorf("want stack depth = %d, got %d", DEPTH, stk.length())
                    continue
                }
                {
                    let root_fn = stk[DEPTH - 1]
                    let want_fn = "runtime/pprof.allocDeep"
                    if root_fn != want_fn {
                        t.errorf("want stack stack root %s, got %v", want_fn, root_fn)
                    }
                }
            }
        })
    }
}

//go:linkname has_prefix runtime/pprof.hasPrefix
function has_prefix(stk: [string], prefix: [string]) -> boolean {
    return prefix.length() <= stk.length() and slices::equal(stk[..<prefix.length()], prefix)
}

//go:linkname alloc_deep runtime/pprof.allocDeep
// alloc_deep calls itself n times before calling fn.
function alloc_deep(n: integer) {
    if n > 1 {
        alloc_deep(n - 1)
        return
    }
    mem_sink = ([byte])::with_length(1 << 20)
}

//go:linkname block_chan_deep runtime/pprof.blockChanDeep
// block_chan_deep produces a block profile event at stack depth n, including the
// caller.
function block_chan_deep(t: &testing::T, n: integer) {
    if n > 1 {
        block_chan_deep(t, n - 1)
        return
    }
    let ch = Channel<struct {}>::new()
    concurrently { function() {
        await_blocked_goroutine(t, "chan receive", "blockChanDeep", 1)
        ch.send(struct {})
    }() }
    ch.receive()
}

//go:linkname block_mutex_deep runtime/pprof.blockMutexDeep
// block_mutex_deep produces a block profile event at stack depth n, including the
// caller.
function block_mutex_deep(t: &testing::T, n: integer) {
    if n > 1 {
        block_mutex_deep(t, n - 1)
        return
    }
    let mutable mu = sync::Mutex {}
    concurrently { function() {
        mu.lock()
        mu.lock()
    }() }
    await_blocked_goroutine(t, "sync.Mutex.Lock", "blockMutexDeep", 1)
    mu.unlock()
}

//go:linkname goroutine_deep runtime/pprof.goroutineDeep
// goroutine_deep blocks at stack depth n, including the caller until the test is
// finished.
function goroutine_deep(mutable t: &testing::T, n: integer) {
    if n > 1 {
        goroutine_deep(t, n - 1)
        return
    }
    let wait = Channel<struct {}>::new(1)
    t.cleanup(function() {
        wait.send(struct {})
    })
    wait.receive()
}

//go:linkname produce_profile_events runtime/pprof.produceProfileEvents
// produce_profile_events produces pprof events at the given stack depth and then
// blocks in goroutineDeep until the test completes. The stack traces are
// guaranteed to have exactly the desired depth with produceProfileEvents as
// their root frame which is expected by TestProfilerStackDepth.
function produce_profile_events(t: &testing::T, depth: integer) {
    alloc_deep(depth - 1)
    block_chan_deep(t, depth - 2)
    block_mutex_deep(t, depth - 2)
    mem_sink = nil
    runtime::gc()
    goroutine_deep(t, depth - 4)
}

//go:linkname get_profile_stacks runtime/pprof.getProfileStacks
function get_profile_stacks(collect: ([runtime::BlockProfileRecord]) -> (integer, boolean), file_line: boolean, pcs: boolean) -> [string] {
    let mutable n: integer = 0
    let mutable ok: boolean = false
    let mutable p: [runtime::BlockProfileRecord] = nil
    loop {
        p = ([runtime::BlockProfileRecord])::with_length(n)
        (n, ok) = collect(p)
        if ok {
            p = p[..<n]
            break
        }
    }
    let mutable stacks: [string] = nil
    for r in p {
        let mutable stack = strings::Builder {}
        for (i, pc) in r.stack_record.stack() {
            if i > 0 {
                stack.write_byte('\n')
            }
            if pcs {
                fmt::fprintf(&stack, "%x ", pc)
            }
            let mutable f = runtime::func_for_pc(pc - 1)
            stack.write_string(f.name())
            if file_line {
                stack.write_byte(' ')
                let (file, line) = f.file_line(pc - 1)
                stack.write_string(file)
                stack.write_byte(':')
                stack.write_string(strconv::itoa(line))
            }
        }
        stacks = stacks.appending(stack.string())
    }
    return stacks
}

//go:linkname test_mutex_block_full_aggregation runtime/pprof.TestMutexBlockFullAggregation
export function test_mutex_block_full_aggregation(mutable t: &testing::T) {
    let mutable m = sync::Mutex {}
    let prev = runtime::set_mutex_profile_fraction(-1)
    defer runtime::set_mutex_profile_fraction(prev)
    const FRACTION = 1
    const ITERS = 100
    const WORKERS = 2
    runtime::set_mutex_profile_fraction(FRACTION)
    runtime::set_block_profile_rate(1)
    defer runtime::set_block_profile_rate(0)
    let mutable wg = sync::WaitGroup {}
    wg.add(WORKERS)
    for _ in 0..<WORKERS {
        concurrently { function() {
            for _ in 0..<ITERS {
                m.lock()
                time::sleep(time::MILLISECOND)
                m.unlock()
            }
            wg.done()
        }() }
    }
    wg.wait()
    let assert_no_duplicates = function(name: string, collect: ([runtime::BlockProfileRecord]) -> (integer, boolean)) {
        let stacks = get_profile_stacks(collect, true, true)
        let mutable seen = ({string: struct {}})::new()
        for s in stacks {
            {
                let (_, ok) = seen[s]
                if ok {
                    t.errorf("saw duplicate entry in %s profile with stack:\n%s", name, s)
                }
            }
            seen[s] = struct {}
        }
        if seen.length() == 0 {
            t.errorf("did not see any samples in %s profile for this test", name)
        }
    }
    t.run("mutex", function(t: &testing::T) {
        assert_no_duplicates("mutex", runtime::mutex_profile)
    })
    t.run("block", function(t: &testing::T) {
        assert_no_duplicates("block", runtime::block_profile)
    })
}

//go:linkname inline_a runtime/pprof.inlineA
function inline_a(mu: &sync::Mutex, wg: &sync::WaitGroup) {
    inline_b(mu, wg)
}

//go:linkname inline_b runtime/pprof.inlineB
function inline_b(mu: &sync::Mutex, wg: &sync::WaitGroup) {
    inline_c(mu, wg)
}

//go:linkname inline_c runtime/pprof.inlineC
function inline_c(mutable mu: &sync::Mutex, mutable wg: &sync::WaitGroup) {
    defer wg.done()
    mu.lock()
    mu.unlock()
}

//go:linkname inline_d runtime/pprof.inlineD
function inline_d(mu: &sync::Mutex, wg: &sync::WaitGroup) {
    inline_e(mu, wg)
}

//go:linkname inline_e runtime/pprof.inlineE
function inline_e(mu: &sync::Mutex, wg: &sync::WaitGroup) {
    inline_f(mu, wg)
}

//go:linkname inline_f runtime/pprof.inlineF
function inline_f(mutable mu: &sync::Mutex, mutable wg: &sync::WaitGroup) {
    defer wg.done()
    mu.unlock()
}

//go:linkname test_block_mutex_profile_inline_expansion runtime/pprof.TestBlockMutexProfileInlineExpansion
export function test_block_mutex_profile_inline_expansion(mutable t: &testing::T) {
    runtime::set_block_profile_rate(1)
    defer runtime::set_block_profile_rate(0)
    let prev = runtime::set_mutex_profile_fraction(1)
    defer runtime::set_mutex_profile_fraction(prev)
    let mutable mu = sync::Mutex {}
    let mutable wg = sync::WaitGroup {}
    wg.add(2)
    mu.lock()
    concurrently { inline_a(&mu, &wg) }
    await_blocked_goroutine(t, "sync.Mutex.Lock", "inlineC", 1)
    concurrently { inline_d(&mu, &wg) }
    wg.wait()
    let tcs: [struct { export name: string, export collect: ([runtime::BlockProfileRecord]) -> (integer, boolean), export sub_stack: string }] = [struct { export name: string, export collect: ([runtime::BlockProfileRecord]) -> (integer, boolean), export sub_stack: string } { name: "mutex", collect: runtime::mutex_profile, sub_stack: "sync.(*Mutex).Unlock\nruntime/pprof.inlineF\nruntime/pprof.inlineE\nruntime/pprof.inlineD" }, struct { export name: string, export collect: ([runtime::BlockProfileRecord]) -> (integer, boolean), export sub_stack: string } { name: "block", collect: runtime::block_profile, sub_stack: "sync.(*Mutex).Lock\nruntime/pprof.inlineC\nruntime/pprof.inlineB\nruntime/pprof.inlineA" }]
    for tc in tcs {
        t.run(tc.name, function(mutable t: &testing::T) {
            let stacks = get_profile_stacks(tc.collect, false, false)
            for s in stacks {
                if strings::contains(s, tc.sub_stack) {
                    return
                }
            }
            t.error("did not see expected stack")
            t.logf("wanted:\n%s", tc.sub_stack)
            t.logf("got: %s", stacks)
        })
    }
}

//go:linkname test_profile_record_null_padding runtime/pprof.TestProfileRecordNullPadding
export function test_profile_record_null_padding(mutable t: &testing::T) {
    t.cleanup(disable_sampling())
    mem_sink = ([byte])::with_length(1)
    time::after(time::MILLISECOND).receive()
    block_mutex(t)
    runtime::gc()
    test_profile_record_null_padding_inner(t, "MutexProfile", runtime::mutex_profile)
    test_profile_record_null_padding_inner(t, "GoroutineProfile", runtime::goroutine_profile)
    test_profile_record_null_padding_inner(t, "BlockProfile", runtime::block_profile)
    test_profile_record_null_padding_inner(t, "MemProfile/inUseZero=true", function(p: [runtime::MemProfileRecord]) -> (integer, boolean) {
        return runtime::mem_profile(p, true)
    })
    test_profile_record_null_padding_inner(t, "MemProfile/inUseZero=false", function(p: [runtime::MemProfileRecord]) -> (integer, boolean) {
        return runtime::mem_profile(p, false)
    })
}

function test_profile_record_null_padding_inner<T: runtime::StackRecord | runtime::MemProfileRecord | runtime::BlockProfileRecord>(mutable t: &testing::T, name: string, fn: ([T]) -> (integer, boolean)) {
    let stack0 = function(sr: &T) -> &[uintptr; 32] {
        when sr as any is {
            &runtime::StackRecord as t => {
                return &t.stack0
            }
            &runtime::MemProfileRecord as t => {
                return &t.stack0
            }
            &runtime::BlockProfileRecord as t => {
                return &t.stack_record.stack0
            }
            _ => {
                panic(fmt::sprintf("unexpected type %T", sr))
            }
        }
    }
    t.run(name, function(mutable t: &testing::T) {
        let mutable p: [T] = nil
        loop {
            let (n, ok) = fn(p)
            if ok {
                p = p[..<n]
                break
            }
            p = ([T])::with_length(n * 2)
            for i in 0..<p.length() {
                let mutable s0 = stack0(&p[i])
                for j in 0..<s0.length() {
                    s0[j] = ~(0 as uintptr)
                }
            }
        }
        if p.length() == 0 {
            t.fatal("no records found")
        }
        for sr in p {
            for (i, v) in stack0(&sr) {
                if v == ~(0 as uintptr) {
                    t.fatalf("record p[%d].Stack0 is not null padded: %+v", i, sr)
                }
            }
        }
    })
}

//go:linkname disable_sampling runtime/pprof.disableSampling
// disable_sampling configures the profilers to capture all events, otherwise
// it's difficult to assert anything.
function disable_sampling() -> () -> unit {
    let old_mem_rate = runtime::mem_profile_rate
    runtime::mem_profile_rate = 1
    runtime::set_block_profile_rate(1)
    let old_mutex_rate = runtime::set_mutex_profile_fraction(1)
    return function() {
        runtime::mem_profile_rate = old_mem_rate
        runtime::set_block_profile_rate(0)
        runtime::set_mutex_profile_fraction(old_mutex_rate)
    }
}
