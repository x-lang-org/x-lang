// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests CPU profiling.

//x:build ignore

module main

import bytes
import context
import fmt
import internal.profile
import log
import os
import runtime
import runtime.pprof
import runtime.trace
import strings
import time

function main() {
    let mutable cpu_buf = &bytes::Buffer {}
    {
        let mutable err = pprof::start_cpu_profile(cpu_buf)
        if err != nil {
            log::fatalf("failed to start CPU profile: %v", err)
        }
    }
    {
        let mutable err_1 = trace::start(os::stdout)
        if err_1 != nil {
            log::fatalf("failed to start tracing: %v", err_1)
        }
    }
    let mutable dur = 100 * time::MILLISECOND
    function() {
        let mutable ctx = context::background()
        defer trace::start_region(ctx, "cpuHogger").end()
        pprof::do(ctx, pprof::labels("tracing", "on"), function(mutable ctx_1: context::Context) {
            cpu_hogger(cpu_hog1, &salt1, dur)
        })
        cpu_hogger(cpu_hog1, &salt1, dur)
    }()
    trace::stop()
    pprof::stop_cpu_profile()
    let (mutable prof, mutable err_2) = profile::parse(cpu_buf)
    if err_2 != nil {
        log::fatalf("failed to parse CPU profile: %v", err_2)
    }
    let mutable pprof_stacks = ({string: integer})::new()
    for s in prof.sample {
        if s.label["tracing"] != nil {
            let mutable fns: [string] = nil
            let mutable leaf: string = ""
            for loc in s.location {
                for line in loc.line {
                    fns = fns.appending(fmt::sprintf("%s:%d", line.function.name, line.line))
                    leaf = line.function.name
                }
            }
            when leaf is {
                "runtime._System" | "runtime._GC" | "runtime._ExternalCode" | "runtime._VDSO" => {
                    continue
                }
            }
            let mutable stack = strings::join(fns, "|")
            let mutable samples = (s.value[0] as integer)
            pprof_stacks[stack] += samples
        }
    }
    for (stack_1, samples_1) in pprof_stacks {
        fmt::fprintf(os::stderr, "%s\t%d\n", stack_1, samples_1)
    }
}

function cpu_hogger(mutable f: (x: integer) -> integer, mutable y: &integer, mutable dur: time::Duration) {
    let mutable t0 = time::now()
    let mutable accum = *y
    {
        let mutable i = 0
        while (i < 500) or (time::since(t0) < dur) {
            accum = f(accum)
            i += 1
        }
    }
    *y = accum
}

let mutable salt1 = 0

// The actual CPU hogging function.
// Must not call other functions nor access heap/globals in the loop,
// otherwise under race detector the samples will be in the race runtime.
function cpu_hog1(mutable x: integer) -> integer {
    return cpu_hog0(x, 1e5)
}

function cpu_hog0(mutable x: integer, mutable n: integer) -> integer {
    let mutable foo = x
    {
        let mutable i = 0
        while i < n {
            if (i % 1000) == 0 {
                runtime::gosched()
            }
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
