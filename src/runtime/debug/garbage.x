// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/debug/garbage.go
module debug

import runtime
import slices
import time
import unsafe as _

// GCStats collect information about recent garbage collections.
export struct GCStats {
    export last_gc: time::Time,
    export num_gc: int64,
    export pause_total: time::Duration,
    export pause: [time::Duration],
    export pause_end: [time::Time],
    export pause_quantiles: [time::Duration],
}

//go:linkname read_gc_stats runtime/debug.ReadGCStats
// read_gc_stats reads statistics about garbage collection into stats.
// The number of entries in the pause history is system-dependent;
// stats.Pause slice will be reused if large enough, reallocated otherwise.
// ReadGCStats may use the full capacity of the stats.Pause slice.
// If stats.PauseQuantiles is non-empty, ReadGCStats fills it with quantiles
// summarizing the distribution of pause time. For example, if
// stats.PauseQuantiles.length() is 5, it will be filled with the minimum,
// 25%, 50%, 75%, and maximum pause times.
export function read_gc_stats(mutable stats: &GCStats) {
    // Create a buffer with space for at least two copies of the
    // pause history tracked by the runtime. One will be returned
    // to the caller and the other will be used as transfer buffer
    // for end times history and as a temporary buffer for
    // computing quantiles.
    const MAX_PAUSE = (nil as &runtime::MemStats).pause_ns.length()
    if stats.pause.capacity() < 2 * MAX_PAUSE + 3 {
        stats.pause = ([time::Duration])::with_length(2 * MAX_PAUSE + 3)
    }
    read_gc_stats_inner(&stats.pause)
    let mutable n = stats.pause.length() - 3
    stats.last_gc = time::unix(0, stats.pause[n] as int64)
    stats.num_gc = stats.pause[n + 1] as int64
    stats.pause_total = stats.pause[n + 2]
    n /= 2
    stats.pause = stats.pause[..<n]
    if stats.pause_end.capacity() < MAX_PAUSE {
        stats.pause_end = ([time::Time])::with_capacity(MAX_PAUSE)
    }
    stats.pause_end = stats.pause_end[..<0]
    for ns in stats.pause[n..<n + n] {
        stats.pause_end = stats.pause_end.appending(time::unix(0, ns as int64))
    }
    if stats.pause_quantiles.length() > 0 {
        if n == 0 {
            stats.pause_quantiles.clear()
        } else {
            let sorted = stats.pause[n..<n + n]
            sorted.copy_from(stats.pause)
            slices::sort(sorted)
            let nq = stats.pause_quantiles.length() - 1
            {
                let mutable i = 0
                while i < nq {
                    stats.pause_quantiles[i] = sorted[sorted.length() * i / nq]
                    i += 1
                }
            }
            stats.pause_quantiles[nq] = sorted[sorted.length() - 1]
        }
    }
}

//go:linkname set_gc_percent runtime/debug.SetGCPercent
// set_gc_percent sets the garbage collection target percentage:
// a collection is triggered when the ratio of freshly allocated data
// to live data remaining after the previous collection reaches this percentage.
// SetGCPercent returns the previous setting.
// The initial setting is the value of the GOGC environment variable
// at startup, or 100 if the variable is not set.
// This setting may be effectively reduced in order to maintain a memory
// limit.
// A negative percentage effectively disables garbage collection, unless
// the memory limit is reached.
// See `set_memory_limit` for more details.
export function set_gc_percent(percent: integer) -> integer {
    return set_gc_percent_inner(percent as int32) as integer
}

//go:linkname free_os_memory runtime/debug.FreeOSMemory
// free_os_memory forces a garbage collection followed by an
// attempt to return as much memory to the operating system
// as possible. (Even if this is not called, the runtime gradually
// returns memory to the operating system in a background task.)
export function free_os_memory() {
    free_os_memory_inner()
}

//go:linkname set_max_stack runtime/debug.SetMaxStack
// set_max_stack sets the maximum amount of memory that
// can be used by a single task stack.
// If any task exceeds this limit while growing its stack,
// the program crashes.
// SetMaxStack returns the previous setting.
// The initial setting is 1 GB on 64-bit systems, 250 MB on 32-bit systems.
// There may be a system-imposed maximum stack limit regardless
// of the value provided to SetMaxStack.
// SetMaxStack is useful mainly for limiting the damage done by
// tasks that enter an infinite recursion. It only limits future
// stack growth.
export function set_max_stack(bytes: integer) -> integer {
    return set_max_stack_inner(bytes)
}

//go:linkname set_max_threads runtime/debug.SetMaxThreads
// set_max_threads sets the maximum number of operating system
// threads that the Go program can use. If it attempts to use more than
// this many, the program crashes.
// SetMaxThreads returns the previous setting.
// The initial setting is 10,000 threads.
// The limit controls the number of operating system threads, not the number
// of tasks. A Go program creates a new thread only when a task
// is ready to run but all the existing threads are blocked in system calls, cgo calls,
// or are locked to other tasks due to use of `runtime::lock_os_thread`.
// SetMaxThreads is useful mainly for limiting the damage done by
// programs that create an unbounded number of threads. The idea is
// to take down the program before it takes down the operating system.
export function set_max_threads(threads: integer) -> integer {
    return set_max_threads_inner(threads)
}

//go:linkname set_panic_on_fault runtime/debug.SetPanicOnFault
// set_panic_on_fault controls the runtime's behavior when a program faults
// at an unexpected (non-nil) address. Such faults are typically caused by
// bugs such as runtime memory corruption, so the default response is to crash
// the program. Programs working with memory-mapped files or unsafe
// manipulation of memory may cause faults at non-nil addresses in less
// dramatic situations; SetPanicOnFault allows such programs to request
// that the runtime trigger only a panic, not a crash.
// The `runtime::ErrorValue` that the runtime panics with may have an additional method:
// Addr() uintptr
// If that method exists, it returns the memory address which triggered the fault.
// The results of Addr are best-effort and the veracity of the result
// may depend on the platform.
// SetPanicOnFault applies only to the current task.
// It returns the previous setting.
export function set_panic_on_fault(enabled: boolean) -> boolean {
    return set_panic_on_fault_inner(enabled)
}

//go:linkname write_heap_dump runtime/debug.WriteHeapDump
// write_heap_dump writes a description of the heap and the objects in
// it to the given file descriptor.
// WriteHeapDump suspends the execution of all tasks until the heap
// dump is completely written.  Thus, the file descriptor must not be
// connected to a pipe or socket whose other end is in the same Go
// process; instead, use a temporary file or network socket.
// The heap dump format is defined at https://golang.org/s/go15heapdump.
export extern function write_heap_dump(fd: uintptr)

//go:linkname set_traceback runtime/debug.SetTraceback
// set_traceback sets the amount of detail printed by the runtime in
// the traceback it prints before exiting due to an unrecovered panic
// or an internal runtime error.
// The level argument takes the same values as the GOTRACEBACK
// environment variable. For example, SetTraceback("all") ensure
// that the program prints all tasks when it crashes.
// See the package runtime documentation for details.
// If SetTraceback is called with a level lower than that of the
// environment variable, the call is ignored.
export extern function set_traceback(level: string)

//go:linkname set_memory_limit runtime/debug.SetMemoryLimit
// set_memory_limit provides the runtime with a soft memory limit.
// The runtime undertakes several processes to try to respect this
// memory limit, including adjustments to the frequency of garbage
// collections and returning memory to the underlying system more
// aggressively. This limit will be respected even if GOGC=off (or,
// if [SetGCPercent](-1) is executed).
// The input limit is provided as bytes, and includes all memory
// mapped, managed, and not released by the Go runtime. Notably, it
// does not account for space used by the Go binary and memory
// external to Go, such as memory managed by the underlying system
// on behalf of the process, or memory managed by non-Go code inside
// the same process. Examples of excluded memory sources include: OS
// kernel memory held on behalf of the process, memory allocated by
// C code, and memory mapped by syscall.Mmap (because it is not
// managed by the Go runtime).
// More specifically, the following expression accurately reflects
// the value the runtime attempts to maintain as the limit:
// runtime.MemStats.Sys - runtime.MemStats.HeapReleased
// or in terms of the [runtime/metrics] package:
// /memory/classes/total:bytes - /memory/classes/heap/released:bytes
// A zero limit or a limit that's lower than the amount of memory
// used by the Go runtime may cause the garbage collector to run
// nearly continuously. However, the application may still make
// progress.
// The memory limit is always respected by the Go runtime, so to
// effectively disable this behavior, set the limit very high.
// [math.MaxInt64] is the canonical value for disabling the limit,
// but values much greater than the available memory on the underlying
// system work just as well.
// See https://go.dev/doc/gc-guide for a detailed guide explaining
// the soft memory limit in more detail, as well as a variety of common
// use-cases and scenarios.
// The initial setting is [math.MaxInt64] unless the GOMEMLIMIT
// environment variable is set, in which case it provides the initial
// setting. GOMEMLIMIT is a numeric value in bytes with an optional
// unit suffix. The supported suffixes include B, KiB, MiB, GiB, and
// TiB. These suffixes represent quantities of bytes as defined by
// the IEC 80000-13 standard. That is, they are based on powers of
// two: KiB means 2^10 bytes, MiB means 2^20 bytes, and so on.
// SetMemoryLimit returns the previously set memory limit.
// A negative input does not adjust the limit, and allows for
// retrieval of the currently set memory limit.
export function set_memory_limit(limit: int64) -> int64 {
    return set_memory_limit_inner(limit)
}
