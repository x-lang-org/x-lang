// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The file contains tests that cannot run under race detector for some reason.
//
//go:build !race

// Translated from go1.27.5 src/runtime/norace_test.go
module runtime_test

import runtime
import testing
import unsafe as _

//go:linkname benchmark_syscall runtime.BenchmarkSyscall
// Syscall tests split stack between Entersyscall and Exitsyscall under race detector.
export function benchmark_syscall(b: &testing::B) {
    benchmark_syscall_inner(b, 0, 1)
}

//go:linkname benchmark_syscall_work runtime.BenchmarkSyscallWork
export function benchmark_syscall_work(b: &testing::B) {
    benchmark_syscall_inner(b, 100, 1)
}

//go:linkname benchmark_syscall_excess runtime.BenchmarkSyscallExcess
export function benchmark_syscall_excess(b: &testing::B) {
    benchmark_syscall_inner(b, 0, 4)
}

//go:linkname benchmark_syscall_excess_work runtime.BenchmarkSyscallExcessWork
export function benchmark_syscall_excess_work(b: &testing::B) {
    benchmark_syscall_inner(b, 100, 4)
}

//go:linkname benchmark_syscall_inner runtime.benchmarkSyscall
function benchmark_syscall_inner(mutable b: &testing::B, work: integer, excess: integer) {
    b.set_parallelism(excess)
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable foo = 42
        while pb.next() {
            runtime::entersyscall()
            {
                let mutable i = 0
                while i < work {
                    foo *= 2
                    foo /= 2
                    i += 1
                }
            }
            runtime::exitsyscall()
        }
        _ = foo
    })
}
