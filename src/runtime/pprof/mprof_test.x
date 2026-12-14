// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !js

// Translated from go1.27.5 src/runtime/pprof/mprof_test.go
module pprof

import bytes
import fmt
import internal.asan
import internal.profile
import reflect
import regexp
import runtime
import testing
import unsafe

let mutable mem_sink: any = nil

function allocate_transient1_m() {
    {
        let mutable i = 0
        while i < 1024 {
            mem_sink = &struct { x: [byte; 1024] } {}
            i += 1
        }
    }
}

//go:noinline
function allocate_transient2_m() {
    mem_sink = ([byte])::with_length(2 << 20)
}

function allocate_transient2_m_inline() {
    mem_sink = ([byte])::with_length(2 << 20)
}

export struct Obj32 {
    link: &Obj32,
    pad: [byte; 24],
}

let mutable persistent_mem_sink: &Obj32 = nil

function allocate_persistent1_k() {
    {
        let mutable i = 0
        while i < 32 {
            let obj = &Obj32 { link: persistent_mem_sink }
            persistent_mem_sink = obj
            i += 1
        }
    }
}

function allocate_reflect_transient() {
    mem_sink = ([byte])::with_length(2 << 20)
}

function allocate_reflect() {
    let rv = reflect::value_of(allocate_reflect_transient)
    rv.call(nil)
}

let mutable memory_profiler_run = 0

export function test_memory_profiler(mutable t: &testing::T) {
    if asan::ENABLED {
        t.common.skip("extra allocations with -asan throw off the test; see #70079")
    }
    let old_rate = runtime::mem_profile_rate
    runtime::mem_profile_rate = 1
    defer function() {
        runtime::mem_profile_rate = old_rate
    }()
    {
        let mutable i = 0
        while i < 1024 {
            mem_sink = ([byte])::with_length(1024)
            i += 1
        }
    }
    allocate_transient1_m()
    allocate_transient2_m()
    allocate_transient2_m_inline()
    allocate_persistent1_k()
    allocate_reflect()
    mem_sink = nil
    runtime::gc()
    memory_profiler_run += 1
    let tests: [struct { stk: [string], legacy: string }] = [
        struct { stk: [string], legacy: string } { stk: ["runtime/pprof.allocatePersistent1K", "runtime/pprof.TestMemoryProfiler"], legacy: fmt::sprintf("%v: %v \\[%v: %v\\] @( 0x[0-9,a-f]+){4,6}\n#\t0x[0-9,a-f]+\truntime/pprof\\.allocatePersistent1K\\+0x[0-9,a-f]+\t.*runtime/pprof/mprof_test\\.go:48\n#\t0x[0-9,a-f]+\truntime/pprof\\.TestMemoryProfiler\\+0x[0-9,a-f]+\t.*runtime/pprof/mprof_test\\.go:87\n", 32 * memory_profiler_run, 1024 * memory_profiler_run, 32 * memory_profiler_run, 1024 * memory_profiler_run) },
        struct { stk: [string], legacy: string } { stk: ["runtime/pprof.allocateTransient1M", "runtime/pprof.TestMemoryProfiler"], legacy: fmt::sprintf("0: 0 \\[%v: %v\\] @ 0x[0-9,a-f]+ 0x[0-9,a-f]+ 0x[0-9,a-f]+ 0x[0-9,a-f]+ 0x[0-9,a-f]+ 0x[0-9,a-f]+\n#\t0x[0-9,a-f]+\truntime/pprof\\.allocateTransient1M\\+0x[0-9,a-f]+\t.*runtime/pprof/mprof_test.go:25\n#\t0x[0-9,a-f]+\truntime/pprof\\.TestMemoryProfiler\\+0x[0-9,a-f]+\t.*runtime/pprof/mprof_test.go:84\n", (1 << 10) * memory_profiler_run, (1 << 20) * memory_profiler_run) },
        struct { stk: [string], legacy: string } { stk: ["runtime/pprof.allocateTransient2M", "runtime/pprof.TestMemoryProfiler"], legacy: fmt::sprintf("0: 0 \\[%v: %v\\] @ 0x[0-9,a-f]+ 0x[0-9,a-f]+ 0x[0-9,a-f]+ 0x[0-9,a-f]+ 0x[0-9,a-f]+ 0x[0-9,a-f]+\n#\t0x[0-9,a-f]+\truntime/pprof\\.allocateTransient2M\\+0x[0-9,a-f]+\t.*runtime/pprof/mprof_test.go:31\n#\t0x[0-9,a-f]+\truntime/pprof\\.TestMemoryProfiler\\+0x[0-9,a-f]+\t.*runtime/pprof/mprof_test.go:85\n", memory_profiler_run, (2 << 20) * memory_profiler_run) },
        struct { stk: [string], legacy: string } { stk: ["runtime/pprof.allocateTransient2MInline", "runtime/pprof.TestMemoryProfiler"], legacy: fmt::sprintf("0: 0 \\[%v: %v\\] @ 0x[0-9,a-f]+ 0x[0-9,a-f]+ 0x[0-9,a-f]+ 0x[0-9,a-f]+ 0x[0-9,a-f]+ 0x[0-9,a-f]+\n#\t0x[0-9,a-f]+\truntime/pprof\\.allocateTransient2MInline\\+0x[0-9,a-f]+\t.*runtime/pprof/mprof_test.go:35\n#\t0x[0-9,a-f]+\truntime/pprof\\.TestMemoryProfiler\\+0x[0-9,a-f]+\t.*runtime/pprof/mprof_test.go:86\n", memory_profiler_run, (2 << 20) * memory_profiler_run) },
        struct { stk: [string], legacy: string } { stk: ["runtime/pprof.allocateReflectTransient"], legacy: fmt::sprintf("0: 0 \\[%v: %v\\] @( 0x[0-9,a-f]+)+\n#\t0x[0-9,a-f]+\truntime/pprof\\.allocateReflectTransient\\+0x[0-9,a-f]+\t.*runtime/pprof/mprof_test.go:56\n", memory_profiler_run, (2 << 20) * memory_profiler_run) }
    ]
    t.run("debug=1", function(mutable t: &testing::T) {
        let mutable buf = bytes::Buffer {}
        {
            let err = lookup("heap").write_to(&buf, 1)
            if err != nil {
                t.common.fatalf("failed to write heap profile: %v", err)
            }
        }
        for test in tests {
            if not regexp::must_compile(test.legacy).match(buf.bytes()) {
                t.common.fatalf("The entry did not match:\n%v\n\nProfile:\n%v\n", test.legacy, buf.string())
            }
        }
    })
    t.run("proto", function(mutable t: &testing::T) {
        let mutable buf = bytes::Buffer {}
        {
            let err = lookup("heap").write_to(&buf, 0)
            if err != nil {
                t.common.fatalf("failed to write heap profile: %v", err)
            }
        }
        let (p, err) = profile::parse(&buf)
        if err != nil {
            t.common.fatalf("failed to parse heap profile: %v", err)
        }
        t.common.logf("Profile = %v", p)
        let stks = profile_stacks(p)
        for test in tests {
            if not contains_stack(stks, test.stk) {
                t.common.fatalf("No matching stack entry for %q\n\nProfile:\n%v\n", test.stk, p)
            }
        }
        if not contains_inlined_call(test_memory_profiler, 4 << 10) {
            t.common.logf("Can't determine whether allocateTransient2MInline was inlined into TestMemoryProfiler.")
            return
        }
        for loc in p.location {
            let mutable inlined_caller = false
            let mutable inlined_callee = false
            for line in loc.line {
                if line.function.name == "runtime/pprof.allocateTransient2MInline" {
                    inlined_callee = true
                }
                if inlined_callee and line.function.name == "runtime/pprof.TestMemoryProfiler" {
                    inlined_caller = true
                }
            }
            if inlined_callee != inlined_caller {
                t.common.errorf("want allocateTransient2MInline after TestMemoryProfiler in one location, got separate location entries:\n%v", loc)
            }
        }
    })
}
