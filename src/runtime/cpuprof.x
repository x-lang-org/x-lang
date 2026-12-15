// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// CPU profiling.
//
// The signal handler for the profiling clock tick adds a new stack trace
// to a log of recent traces. The log is read by a user goroutine that
// turns it into formatted profile data. If the reader does not keep up
// with the log, those writes will be recorded as a count of lost records.
// The actual profile buffer is in profbuf.go.

// X 0.0.2 — src/runtime/cpuprof.x
module runtime

import internal.abi
import internal.runtime.sys
import unsafe

const MAX_CPU_PROF_STACK = 64

// PROF_BUF_WORD_COUNT is the size of the CPU profile buffer's storage for the
// header and stack of each sample, measured in 64-bit words. Every sample
// has a required header of two words. With a small additional header (a
// word or two) and stacks at the profiler's maximum length of 64 frames,
// that capacity can support 1900 samples or 19 thread-seconds at a 100 Hz
// sample rate, at a cost of 1 MiB.
const PROF_BUF_WORD_COUNT = 1 << 17

// PROF_BUF_TAG_COUNT is the size of the CPU profile buffer's storage for the
// task tags associated with each sample. A capacity of 1<<14 means
// room for 16k samples, or 160 thread-seconds at a 100 Hz sample rate.
const PROF_BUF_TAG_COUNT = 1 << 14

struct CpuProfile {
    lock: Mutex_inner,
    on: boolean,
    log: &ProfBuf_inner,
    extra: [uintptr; 1000],
    num_extra: integer,
    lost_extra: uint64,
    lost_atomic: uint64,
}

let mutable cpuprof: CpuProfile

//x:linkname set_cpu_profile_rate runtime.SetCPUProfileRate
// set_cpu_profile_rate sets the CPU profiling rate to hz samples per second.
// If hz <= 0, SetCPUProfileRate turns off profiling.
// If the profiler is on, the rate cannot be changed without first turning it off.
// Most clients should use the [runtime/pprof] package or
// the [testing] package's -test.cpuprofile flag instead of calling
// SetCPUProfileRate directly.
export function set_cpu_profile_rate(mutable hz: integer) {
    if hz < 0 {
        hz = 0
    }
    if hz > 1000000 {
        hz = 1000000
    }
    lock_inner(&cpuprof.lock)
    if hz > 0 {
        if cpuprof.on or cpuprof.log != nil {
            print("runtime: cannot set cpu profile rate until previous profile has finished.\n")
            unlock_inner(&cpuprof.lock)
            return
        }
        cpuprof.on = true
        cpuprof.log = new_prof_buf_inner(1, PROF_BUF_WORD_COUNT, PROF_BUF_TAG_COUNT)
        let hdr = ([uint64; 1]) { hz as uint64 }
        cpuprof.log.write_inner(nil, nanotime_inner(), hdr[..], nil)
        setcpuprofilerate(hz as int32)
    } else if cpuprof.on {
        setcpuprofilerate(0)
        cpuprof.on = false
        cpuprof.add_extra()
        cpuprof.log.close_inner()
    }
    unlock_inner(&cpuprof.lock)
}

// CpuProfile.add adds the stack trace to the profile.
// It is called from signal handlers and other limited environments
// and cannot allocate memory or acquire locks that might be
// held at the time of the signal, nor can it use substantial amounts
// of stack.
//x:nowritebarrierrec
function (mutable p: &CpuProfile).add(tag_ptr: &unsafe::Pointer, stk: [uintptr]) {
    while not prof.signal_lock.compare_and_swap(0, 1) {
        osyield()
    }
    if prof.hz.load() != 0 {
        if p.num_extra > 0 or p.lost_extra > 0 or p.lost_atomic > 0 {
            p.add_extra()
        }
        let hdr = ([uint64; 1]) { 1 }
        cpuprof.log.write_inner(tag_ptr, nanotime_inner(), hdr[..], stk)
    }
    prof.signal_lock.store(0)
}

// CpuProfile.add_non_go adds the non-Go stack trace to the profile.
// It is called from a non-Go thread, so we cannot use much stack at all,
// nor do anything that needs a g or an m.
// In particular, we can't call cpuprof.log.write.
// Instead, we copy the stack into cpuprof.extra,
// which will be drained the next time a Go thread
// gets the signal handling event.
//x:nosplit
//x:nowritebarrierrec
function (p: &CpuProfile).add_non_go(stk: [uintptr]) {
    while not prof.signal_lock.compare_and_swap(0, 1) {
        osyield()
    }
    if cpuprof.num_extra + 1 + stk.length() < cpuprof.extra.length() {
        let i = cpuprof.num_extra
        cpuprof.extra[i] = (1 + stk.length()) as uintptr
        cpuprof.extra[i + 1..].copy_from(stk)
        cpuprof.num_extra += 1 + stk.length()
    } else {
        cpuprof.lost_extra += 1
    }
    prof.signal_lock.store(0)
}

// CpuProfile.add_extra adds the "extra" profiling events,
// queued by addNonGo, to the profile log.
// addExtra is called either from a signal handler on a Go thread
// or from an ordinary task; either way it can use stack
// and has a g. The world may be stopped, though.
function (mutable p: &CpuProfile).add_extra() {
    let hdr = ([uint64; 1]) { 1 }
    {
        let mutable i = 0
        while i < p.num_extra {
            p.log.write_inner(nil, 0, hdr[..], p.extra[i + 1..<i + (p.extra[i] as integer)])
            i += p.extra[i] as integer
        }
    }
    p.num_extra = 0
    if p.lost_extra > 0 {
        let hdr = ([uint64; 1]) { p.lost_extra }
        let lost_stk = ([uintptr; 2]) { abi::func_pcabi_internal(lost_external_code) + sys::PC_QUANTUM, abi::func_pcabi_internal(external_code) + sys::PC_QUANTUM }
        p.log.write_inner(nil, 0, hdr[..], lost_stk[..])
        p.lost_extra = 0
    }
    if p.lost_atomic > 0 {
        let hdr = ([uint64; 1]) { p.lost_atomic }
        let lost_stk = ([uintptr; 2]) { abi::func_pcabi_internal(lost_sigprof_during_atomic64) + sys::PC_QUANTUM, abi::func_pcabi_internal(system) + sys::PC_QUANTUM }
        p.log.write_inner(nil, 0, hdr[..], lost_stk[..])
        p.lost_atomic = 0
    }
}

//x:linkname cpu_profile runtime.CPUProfile
// cpu_profile panics.
// It formerly provided raw access to chunks of
// a pprof-format profile generated by the runtime.
// The details of generating that format have changed,
// so this functionality has been removed.
// Deprecated: Use the [runtime/pprof] package,
// or the handlers in the [net/http/pprof] package,
// or the [testing] package's -test.cpuprofile flag instead.
export function cpu_profile() -> [byte] {
    panic("CPUProfile no longer available")
}

// runtime/pprof.runtime_cyclesPerSecond should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/grafana/pyroscope-go/godeltaprof
// - github.com/pyroscope-io/godeltaprof
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname pprof_cycles_per_second runtime/pprof.runtime_cyclesPerSecond
function pprof_cycles_per_second() -> int64 {
    return ticks_per_second()
}

// readProfile, provided to runtime/pprof, returns the next chunk of
// binary CPU profiling stack trace data, blocking until data is available.
// If profiling is turned off and all the profile data accumulated while it was
// on has been returned, readProfile returns eof=true.
// The caller must save the returned data and tags before calling readProfile again.
// The returned data contains a whole number of records, and tags contains
// exactly one entry per record.
// runtime_pprof_readProfile should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/pyroscope-io/pyroscope
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname runtime_pprof_read_profile runtime/pprof.readProfile
function runtime_pprof_read_profile() -> ([uint64], [unsafe::Pointer], boolean) {
    lock_inner(&cpuprof.lock)
    let mutable log = cpuprof.log
    unlock_inner(&cpuprof.lock)
    let mutable read_mode = PROF_BUF_BLOCKING_inner
    if GOOS == "darwin" or GOOS == "ios" {
        read_mode = PROF_BUF_NON_BLOCKING_inner
    }
    let (data, tags, eof) = log.read_inner(read_mode)
    if data.length() == 0 and eof {
        lock_inner(&cpuprof.lock)
        cpuprof.log = nil
        unlock_inner(&cpuprof.lock)
    }
    return (data, tags, eof)
}
