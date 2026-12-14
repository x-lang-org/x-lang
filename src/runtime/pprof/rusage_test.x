// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/runtime/pprof/rusage_test.go
module pprof

import syscall
import time
import unsafe as _

function init() {
    diff_cpu_time_impl = diff_cpu_time_r_usage
}

//go:linkname diff_cpu_time_r_usage runtime/pprof.diffCPUTimeRUsage
function diff_cpu_time_r_usage(f: () -> unit) -> (time::Duration, time::Duration) {
    let mutable user: time::Duration = 0
    let mutable system: time::Duration = 0
    let mutable ok = true
    let mutable before = syscall::Rusage {}
    let mutable after = syscall::Rusage {}
    let mutable err = syscall::getrusage(syscall::RUSAGE_SELF, &before)
    if err != nil {
        ok = false
    }
    f()
    err = syscall::getrusage(syscall::RUSAGE_SELF, &after)
    if err != nil {
        ok = false
    }
    if not ok {
        return (0, 0)
    }
    user = (after.utime.nano() - before.utime.nano()) as time::Duration
    system = (after.stime.nano() - before.stime.nano()) as time::Duration
    return (user, system)
}
