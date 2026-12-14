// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package pprof writes runtime profiling data in the format expected
// by the pprof visualization tool.
//
// # Profiling a Go program
//
// The first step to profiling a Go program is to enable profiling.
// Support for profiling benchmarks built with the standard testing
// package is built into go test. For example, the following command
// runs benchmarks in the current directory and writes the CPU and
// memory profiles to cpu.prof and mem.prof:
//
//	go test -cpuprofile cpu.prof -memprofile mem.prof -bench .
//
// To add equivalent profiling support to a standalone program, add
// code like the following to your main function:
//
//	var cpuprofile = flag.String("cpuprofile", "", "write cpu profile to `file`")
//	var memprofile = flag.String("memprofile", "", "write memory profile to `file`")
//
//	func main() {
//	    flag.Parse()
//	    if *cpuprofile != "" {
//	        f, err := os.Create(*cpuprofile)
//	        if err != nil {
//	            log.Fatal("could not create CPU profile: ", err)
//	        }
//	        defer f.Close() // error handling omitted for example
//	        if err := pprof.StartCPUProfile(f); err != nil {
//	            log.Fatal("could not start CPU profile: ", err)
//	        }
//	        defer pprof.StopCPUProfile()
//	    }
//
//	    // ... rest of the program ...
//
//	    if *memprofile != "" {
//	        f, err := os.Create(*memprofile)
//	        if err != nil {
//	            log.Fatal("could not create memory profile: ", err)
//	        }
//	        defer f.Close() // error handling omitted for example
//	        runtime.GC() // get up-to-date statistics
//	        // Lookup("allocs") creates a profile similar to go test -memprofile.
//	        // Alternatively, use Lookup("heap") for a profile
//	        // that has inuse_space as the default index.
//	        if err := pprof.Lookup("allocs").WriteTo(f, 0); err != nil {
//	            log.Fatal("could not write memory profile: ", err)
//	        }
//	    }
//	}
//
// There is also a standard HTTP interface to profiling data. Adding
// the following line will install handlers under the /debug/pprof/
// URL to download live profiles:
//
//	import _ "net/http/pprof"
//
// See the net/http/pprof package for more details.
//
// Profiles can then be visualized with the pprof tool:
//
//	go tool pprof cpu.prof
//
// There are many commands available from the pprof command line.
// Commonly used commands include "top", which prints a summary of the
// top program hot-spots, and "web", which opens an interactive graph
// of hot-spots and their call graphs. Use "help" for information on
// all pprof commands.
//
// For more information about pprof, see
// https://github.com/google/pprof/blob/main/doc/README.md.

// Translated from go1.27.5 src/runtime/pprof/pprof.go
module pprof

import bufio
import cmp
import fmt
import internal.abi
import internal.profilerecord
import io
import runtime
import slices
import sort
import strings
import sync
import text.tabwriter
import time
import unsafe

// A Profile is a collection of stack traces showing the call sequences
// that led to instances of a particular event, such as allocation.
// Packages can create and maintain their own profiles; the most common
// use is for tracking resources that must be explicitly closed, such as files
// or network connections.
// A Profile's methods can be called from multiple tasks simultaneously.
// Each Profile has a unique name. A few profiles are predefined:
// task      - stack traces of all current tasks
// goroutineleak  - stack traces of all leaked tasks
// allocs         - a sampling of all past memory allocations
// heap           - a sampling of memory allocations of live objects
// threadcreate   - stack traces that led to the creation of new OS threads
// block          - stack traces that led to blocking on synchronization primitives
// mutex          - stack traces of holders of contended mutexes
// These predefined profiles maintain themselves and panic on an explicit
// `Profile.add` or `Profile.remove` method call.
// The CPU profile is not available as a Profile. It has a special API,
// the `start_cpu_profile` and `stop_cpu_profile` functions, because it streams
// output to a writer during profiling.
// # Heap profile
// The heap profile reports statistics as of the most recently completed
// garbage collection; it elides more recent allocation to avoid skewing
// the profile away from live data and toward garbage.
// If there has been no garbage collection at all, the heap profile reports
// all known allocations. This exception helps mainly in programs running
// without garbage collection enabled, usually for debugging purposes.
// The heap profile tracks both the allocation sites for all live objects in
// the application memory and for all objects allocated since the program start.
// Pprof's -inuse_space, -inuse_objects, -alloc_space, and -alloc_objects
// flags select which to display, defaulting to -inuse_space (live objects,
// scaled by size).
// # Allocs profile
// The allocs profile is the same as the heap profile but changes the default
// pprof display to -alloc_space, the total number of bytes allocated since
// the program began (including garbage-collected bytes).
// # Block profile
// The block profile tracks time spent blocked on synchronization primitives,
// such as `sync::Mutex`, `sync::RWMutex`, `sync::WaitGroup`, `sync::Cond`, and
// channel send/receive/select.
// Stack traces correspond to the location that blocked (for example,
// [sync.Mutex.Lock]).
// Sample values correspond to cumulative time spent blocked at that stack
// trace, subject to time-based sampling specified by
// `runtime::set_block_profile_rate`.
// # Mutex profile
// The mutex profile tracks contention on mutexes, such as `sync::Mutex`,
// `sync::RWMutex`, and runtime-internal locks.
// Stack traces correspond to the end of the critical section causing
// contention. For example, a lock held for a long time while other tasks
// are waiting to acquire the lock will report contention when the lock is
// finally unlocked (that is, at [sync.Mutex.Unlock]).
// Sample values correspond to the approximate cumulative time other tasks
// spent blocked waiting for the lock, subject to event-based sampling
// specified by `runtime::set_mutex_profile_fraction`. For example, if a caller
// holds a lock for 1s while 5 other tasks are waiting for the entire
// second to acquire the lock, its unlock call stack will report 5s of
// contention.
export struct Profile {
    name_field: string,
    mu: sync::Mutex,
    m: {any: [uintptr]},
    count_field: () -> integer,
    write: (io::Writer, integer) -> Error,
}

//go:linkname profiles_inner runtime/pprof.profiles
// profiles_inner records all registered profiles.
let mutable profiles_inner: struct { mu: sync::Mutex, m: {string: &Profile} }

//go:linkname goroutine_profile runtime/pprof.goroutineProfile
let goroutine_profile = &Profile { name_field: "goroutine", count_field: count_goroutine, write: write_goroutine }

//go:linkname goroutine_leak_profile runtime/pprof.goroutineLeakProfile
let goroutine_leak_profile = &Profile { name_field: "goroutineleak", count_field: runtime_goroutineleakcount, write: write_goroutine_leak }

//go:linkname threadcreate_profile runtime/pprof.threadcreateProfile
let threadcreate_profile = &Profile { name_field: "threadcreate", count_field: count_thread_create, write: write_thread_create }

//go:linkname heap_profile runtime/pprof.heapProfile
let heap_profile = &Profile { name_field: "heap", count_field: count_heap, write: write_heap }

//go:linkname allocs_profile runtime/pprof.allocsProfile
let allocs_profile = &Profile { name_field: "allocs", count_field: count_heap, write: write_alloc }

//go:linkname block_profile runtime/pprof.blockProfile
let block_profile = &Profile { name_field: "block", count_field: count_block, write: write_block }

//go:linkname mutex_profile runtime/pprof.mutexProfile
let mutex_profile = &Profile { name_field: "mutex", count_field: count_mutex, write: write_mutex }

//go:linkname goroutine_leak_profile_lock runtime/pprof.goroutineLeakProfileLock
// goroutine_leak_profile_lock ensures that the task leak profile writer observes the
// leaked tasks discovered during the task leak detection GC cycle
// that was triggered by the profile request.
// This prevents a race condition between the garbage collector and the profile writer
// when multiple profile requests are issued concurrently: the status of leaked tasks
// is reset to _Gwaiting at the beginning of a leak detection cycle, which may lead the
// profile writer of another concurrent request to produce an incomplete profile.
// Example trace:
// G1                    | GC                          | G2
// ----------------------+-----------------------------+---------------------
// Request profile       | .                           | .
// .                     | .                           | Request profile
// .                     | [G1] Resets leaked g status | .
// .                     | [G1] Leaks detected         | .
// .                     | <New cycle>                 | .
// .                     | [G2] Resets leaked g status | .
// Write profile         | .                           | .
// .                     | [G2] Leaks detected         | .
// .                     | .                           | Write profile
// ----------------------+-----------------------------+---------------------
// Incomplete profile    |+++++++++++++++++++++++++++++| Complete profile
let mutable goroutine_leak_profile_lock: sync::Mutex

//go:linkname lock_profiles runtime/pprof.lockProfiles
function lock_profiles() {
    profiles_inner.mu.lock()
    if profiles_inner.m == nil {
        profiles_inner.m = {
            "goroutine": goroutine_profile,
            "threadcreate": threadcreate_profile,
            "heap": heap_profile,
            "allocs": allocs_profile,
            "block": block_profile,
            "mutex": mutex_profile,
            "goroutineleak": goroutine_leak_profile,
        }
    }
}

//go:linkname unlock_profiles runtime/pprof.unlockProfiles
function unlock_profiles() {
    profiles_inner.mu.unlock()
}

//go:linkname new_profile runtime/pprof.NewProfile
// new_profile creates a new profile with the given name.
// If a profile with that name already exists, NewProfile panics.
// The convention is to use a 'import/path.' prefix to create
// separate name spaces for each package.
// For compatibility with various tools that read pprof data,
// profile names should not contain spaces.
export function new_profile(name: string) -> &Profile {
    lock_profiles()
    defer unlock_profiles()
    if name == "" {
        panic("pprof: NewProfile with empty name")
    }
    if profiles_inner.m[name] != nil {
        panic("pprof: NewProfile name already in use: " + name)
    }
    let p = &Profile { name_field: name, m: ({any: [uintptr]})::new() }
    profiles_inner.m[name] = p
    return p
}

//go:linkname lookup runtime/pprof.Lookup
// lookup returns the profile with the given name, or nil if no such profile exists.
export function lookup(name: string) -> &Profile {
    lock_profiles()
    defer unlock_profiles()
    return profiles_inner.m[name]
}

//go:linkname profiles runtime/pprof.Profiles
// profiles returns a slice of all the known profiles, sorted by name.
export function profiles() -> [&Profile] {
    lock_profiles()
    defer unlock_profiles()
    let mutable all = ([&Profile])::with_capacity(profiles_inner.m.length())
    for p in profiles_inner.m.values() {
        all = all.appending(p)
    }
    slices::sort_func(all, function(a: &Profile, b: &Profile) -> integer {
        return strings::compare(a.name_field, b.name_field)
    })
    return all
}

// Profile.name returns this profile's name, which can be passed to `lookup` to reobtain the profile.
export function (p: &Profile).name() -> string {
    return p.name_field
}

// Profile.count returns the number of execution stacks currently in the profile.
export function (mutable p: &Profile).count() -> integer {
    p.mu.lock()
    defer p.mu.unlock()
    if p.count_field != nil {
        return p.count_field()
    }
    return p.m.length()
}

// Profile.add adds the current execution stack to the profile, associated with value.
// Add stores value in an internal map, so value must be suitable for use as
// a map key and will not be garbage collected until the corresponding
// call to `Profile.remove`. Add panics if the profile already contains a stack for value.
// The skip parameter has the same meaning as `runtime::caller`'s skip
// and controls where the stack trace begins. Passing skip=0 begins the
// trace in the function calling Add. For example, given this
// execution stack:
// Add
// called from rpc.NewClient
// called from mypkg.Run
// called from main.main
// Passing skip=0 begins the stack trace at the call to Add inside rpc.NewClient.
// Passing skip=1 begins the stack trace at the call to NewClient inside mypkg.Run.
export function (mutable p: &Profile).add(value: any, skip: integer) {
    if p.name_field == "" {
        panic("pprof: use of uninitialized Profile")
    }
    if p.write != nil {
        panic("pprof: Add called on built-in Profile " + p.name_field)
    }
    let mutable stk = ([uintptr])::with_length(32)
    let n = runtime::callers(skip + 1, stk[..])
    stk = stk[..<n]
    if stk.length() == 0 {
        stk = [abi::func_pcabi_internal(lost_profile_event)]
    }
    p.mu.lock()
    defer p.mu.unlock()
    if p.m[value] != nil {
        panic("pprof: Profile.Add of duplicate value")
    }
    p.m[value] = stk
}

// Profile.remove removes the execution stack associated with value from the profile.
// It is a no-op if the value is not in the profile.
export function (mutable p: &Profile).remove(value: any) {
    p.mu.lock()
    defer p.mu.unlock()
    p.m.remove(value)
}

// Profile.write_to writes a pprof-formatted snapshot of the profile to w.
// If a write to w returns an error, WriteTo returns that error.
// Otherwise, WriteTo returns nil.
// The debug parameter enables additional output.
// Passing debug=0 writes the gzip-compressed protocol buffer described
// in https://github.com/google/pprof/tree/main/proto#overview.
// Passing debug=1 writes the legacy text format with comments
// translating addresses to function names and line numbers, so that a
// programmer can read the profile without tools.
// The predefined profiles may assign meaning to other debug values;
// for example, when printing the "task" profile, debug=2 means to
// print the task stacks in the same form that a Go program uses
// when dying due to an unrecovered panic.
export function (mutable p: &Profile).write_to(w: io::Writer, debug: integer) -> Error {
    if p.name_field == "" {
        panic("pprof: use of zero Profile")
    }
    if p.write != nil {
        return p.write(w, debug)
    }
    p.mu.lock()
    let mutable all = ([[uintptr]])::with_capacity(p.m.length())
    for stk in p.m.values() {
        all = all.appending(stk)
    }
    p.mu.unlock()
    slices::sort_func(all, slices::compare)
    return print_count_profile(w, debug, p.name_field, all as StackProfile)
}

type StackProfile = [[uintptr]]

export function (x: StackProfile).len() -> integer {
    return x.length()
}

export function (x: StackProfile).stack(i: integer) -> [uintptr] {
    return x[i]
}

export function (x: StackProfile).label(i: integer) -> &LabelMap {
    return nil
}

// A countProfile is a set of stack traces to be printed as counts
// grouped by stack trace. There are multiple implementations:
// all that matters is that we can find out how many traces there are
// and obtain each trace in turn.
interface CountProfile {
    function len() -> integer
    function stack(i: integer) -> [uintptr]
    function label(i: integer) -> &LabelMap
}

//go:linkname expand_inlined_frames runtime/pprof.expandInlinedFrames
// expand_inlined_frames copies the call stack from pcs into dst, expanding any
// PCs corresponding to inlined calls into the corresponding PCs for the inlined
// functions. Returns the number of frames copied to dst.
function expand_inlined_frames(mutable dst: [uintptr], pcs: [uintptr]) -> integer {
    let mutable cf = runtime::callers_frames(pcs)
    let mutable n: integer = 0
    while n < dst.length() {
        let (f, more) = cf.next()
        dst[n] = f.pc + 1
        n += 1
        if not more {
            break
        }
    }
    return n
}

//go:linkname print_count_cycle_profile runtime/pprof.printCountCycleProfile
// print_count_cycle_profile outputs block profile records (for block or mutex profiles)
// as the pprof-proto format output. Translations from cycle count to time duration
// are done because The proto expects count and time (nanoseconds) instead of count
// and the number of cycles for block, contention profiles.
function print_count_cycle_profile(w: io::Writer, count_name: string, cycle_name: string, records: [profilerecord::BlockProfileRecord]) -> Error {
    let mutable b = new_profile_builder(w)
    b.pb_value_type(TAG_PROFILE_PERIOD_TYPE, count_name, "count")
    b.pb.int64_opt(TAG_PROFILE_PERIOD, 1)
    b.pb_value_type(TAG_PROFILE_SAMPLE_TYPE, count_name, "count")
    b.pb_value_type(TAG_PROFILE_SAMPLE_TYPE, cycle_name, "nanoseconds")
    let cpu_g_hz = (pprof_cycles_per_second() as float) / 1e9
    let mutable values: [int64] = [0, 0]
    let mutable locs: [uint64] = nil
    let expanded_stack = pprof_make_prof_stack()
    for r in records {
        values[0] = r.count
        values[1] = ((r.cycles as float) / cpu_g_hz) as int64
        let n = expand_inlined_frames(expanded_stack, r.stack)
        locs = b.append_locs_for_stack(locs[..<0], expanded_stack[..<n])
        b.pb_sample(values, locs, nil)
    }
    return b.build()
}

//go:linkname print_count_profile runtime/pprof.printCountProfile
// print_count_profile prints a countProfile at the specified debug level.
// The profile will be in compressed proto format unless debug is nonzero.
function print_count_profile(w: io::Writer, debug: integer, name: string, p: CountProfile) -> Error {
    let mutable buf = strings::Builder {}
    let key = function(stk: [uintptr], mutable lbls: &LabelMap) -> string {
        buf.reset()
        fmt::fprintf(&buf, "@")
        for pc in stk {
            fmt::fprintf(&buf, " %#x", pc)
        }
        if lbls != nil {
            buf.write_string("\n# labels: ")
            buf.write_string(lbls.string())
        }
        return buf.string()
    }
    let mutable count = ({string: integer})::new()
    let mutable index = ({string: integer})::new()
    let mutable keys: [string] = nil
    let n = p.len()
    {
        let mutable i = 0
        while i < n {
            let k = key(p.stack(i), p.label(i))
            if count[k] == 0 {
                index[k] = i
                keys = keys.appending(k)
            }
            count[k] += 1
            i += 1
        }
    }
    sort::sort(&KeysByCount { keys: keys, count: count })
    if debug > 0 {
        let mutable tw = tabwriter::new_writer(w, 1, 8, 1, '\t', 0)
        fmt::fprintf(tw, "%s profile: total %d\n", name, p.len())
        for k in keys {
            fmt::fprintf(tw, "%d %s\n", count[k], k)
            print_stack_record(tw, p.stack(index[k]), false)
        }
        return tw.flush()
    }
    let mutable b = new_profile_builder(w)
    b.pb_value_type(TAG_PROFILE_PERIOD_TYPE, name, "count")
    b.pb.int64_opt(TAG_PROFILE_PERIOD, 1)
    b.pb_value_type(TAG_PROFILE_SAMPLE_TYPE, name, "count")
    let mutable values: [int64] = [0]
    let mutable locs: [uint64] = nil
    for k in keys {
        values[0] = count[k] as int64
        locs = b.append_locs_for_stack(locs[..<0], p.stack(index[k]))
        let idx = index[k]
        let mutable labels: () -> unit = nil
        if p.label(idx) != nil {
            labels = function() {
                for lbl in p.label(idx).set.list {
                    b.pb_label(TAG_SAMPLE_LABEL, lbl.key, lbl.value, 0)
                }
            }
        }
        b.pb_sample(values, locs, labels)
    }
    return b.build()
}

// KeysByCount sorts keys with higher counts first, breaking ties by key string order.
struct KeysByCount {
    keys: [string],
    count: {string: integer},
}

export function (x: &KeysByCount).len() -> integer {
    return x.keys.length()
}

export function (mutable x: &KeysByCount).swap(i: integer, j: integer) {
    (x.keys[i], x.keys[j]) = (x.keys[j], x.keys[i])
}

export function (x: &KeysByCount).less(i: integer, j: integer) -> boolean {
    let ki = x.keys[i]
    let kj = x.keys[j]
    let ci = x.count[ki]
    let cj = x.count[kj]
    if ci != cj {
        return ci > cj
    }
    return ki < kj
}

//go:linkname print_stack_record runtime/pprof.printStackRecord
// print_stack_record prints the function + source line information
// for a single stack trace.
function print_stack_record(w: io::Writer, stk: [uintptr], all_frames: boolean) {
    let mutable show = all_frames
    let mutable frames = runtime::callers_frames(stk)
    loop {
        let (frame, more) = frames.next()
        let name = frame.function
        if name == "" {
            show = true
            fmt::fprintf(w, "#\t%#x\n", frame.pc)
        } else if name != "runtime.goexit" and (show or not (strings::has_prefix(name, "runtime.") or strings::has_prefix(name, "internal/runtime/"))) {
            show = true
            fmt::fprintf(w, "#\t%#x\t%s+%#x\t%s:%d\n", frame.pc, name, frame.pc - frame.entry, frame.file, frame.line)
        }
        if not more {
            break
        }
    }
    if not show {
        print_stack_record(w, stk, true)
        return
    }
    fmt::fprintf(w, "\n")
}

//go:linkname write_heap_profile runtime/pprof.WriteHeapProfile
// write_heap_profile is shorthand for [Lookup]("heap").WriteTo(w, 0).
// It is preserved for backwards compatibility.
export function write_heap_profile(w: io::Writer) -> Error {
    return write_heap(w, 0)
}

//go:linkname count_heap runtime/pprof.countHeap
// count_heap returns the number of records in the heap profile.
function count_heap() -> integer {
    let (n, _) = runtime::mem_profile(nil, true)
    return n
}

//go:linkname write_heap runtime/pprof.writeHeap
// write_heap writes the current runtime heap profile to w.
function write_heap(w: io::Writer, debug: integer) -> Error {
    return write_heap_internal(w, debug, "")
}

//go:linkname write_alloc runtime/pprof.writeAlloc
// write_alloc writes the current runtime heap profile to w
// with the total allocation space as the default sample type.
function write_alloc(w: io::Writer, debug: integer) -> Error {
    return write_heap_internal(w, debug, "alloc_space")
}

//go:linkname write_heap_internal runtime/pprof.writeHeapInternal
function write_heap_internal(mutable w: io::Writer, debug: integer, default_sample_type: string) -> Error {
    let mutable mem_stats: &runtime::MemStats = nil
    if debug != 0 {
        mem_stats = &runtime::MemStats {}
        runtime::read_mem_stats(mem_stats)
    }
    let mutable p: [profilerecord::MemProfileRecord] = nil
    let (mutable n, mutable ok) = pprof_mem_profile_internal(nil, true)
    loop {
        p = ([profilerecord::MemProfileRecord])::with_length(n + 50)
        (n, ok) = pprof_mem_profile_internal(p, true)
        if ok {
            p = p[0..<n]
            break
        }
    }
    if debug == 0 {
        return write_heap_proto(w, p, runtime::mem_profile_rate as int64, default_sample_type)
    }
    slices::sort_func(p, function(mutable a: profilerecord::MemProfileRecord, mutable b: profilerecord::MemProfileRecord) -> integer {
        return cmp::compare(a.in_use_bytes(), b.in_use_bytes())
    })
    let mutable b = bufio::new_writer(w)
    let mutable tw = tabwriter::new_writer(b, 1, 8, 1, '\t', 0)
    w = tw
    let mutable total = runtime::MemProfileRecord {}
    for i in 0..<p.length() {
        let r = &p[i]
        total.alloc_bytes += r.alloc_objects * r.object_size
        total.alloc_objects += r.alloc_objects
        total.free_bytes += r.free_objects * r.object_size
        total.free_objects += r.free_objects
    }
    let rate = 2 * runtime::mem_profile_rate
    let in_use_bytes = total.in_use_bytes()
    let mutable alloc_bytes = total.alloc_bytes
    if in_use_bytes == alloc_bytes {
        alloc_bytes += 1
    }
    fmt::fprintf(w, "heap profile: %d: %d [%d: %d] @ heap/%d\n", total.in_use_objects(), in_use_bytes, total.alloc_objects, alloc_bytes, rate)
    for i in 0..<p.length() {
        let mutable r = &p[i]
        fmt::fprintf(w, "%d: %d [%d: %d] @", r.in_use_objects(), r.in_use_bytes(), r.alloc_objects, r.alloc_objects * r.object_size)
        for pc in r.stack {
            fmt::fprintf(w, " %#x", pc)
        }
        fmt::fprintf(w, "\n")
        print_stack_record(w, r.stack, false)
    }
    let s = mem_stats
    fmt::fprintf(w, "\n# runtime.MemStats\n")
    fmt::fprintf(w, "# Alloc = %d\n", s.alloc)
    fmt::fprintf(w, "# TotalAlloc = %d\n", s.total_alloc)
    fmt::fprintf(w, "# Sys = %d\n", s.sys)
    fmt::fprintf(w, "# Lookups = %d\n", s.lookups)
    fmt::fprintf(w, "# Mallocs = %d\n", s.mallocs)
    fmt::fprintf(w, "# Frees = %d\n", s.frees)
    fmt::fprintf(w, "# HeapAlloc = %d\n", s.heap_alloc)
    fmt::fprintf(w, "# HeapSys = %d\n", s.heap_sys)
    fmt::fprintf(w, "# HeapIdle = %d\n", s.heap_idle)
    fmt::fprintf(w, "# HeapInuse = %d\n", s.heap_inuse)
    fmt::fprintf(w, "# HeapReleased = %d\n", s.heap_released)
    fmt::fprintf(w, "# HeapObjects = %d\n", s.heap_objects)
    fmt::fprintf(w, "# Stack = %d / %d\n", s.stack_inuse, s.stack_sys)
    fmt::fprintf(w, "# MSpan = %d / %d\n", s.m_span_inuse, s.m_span_sys)
    fmt::fprintf(w, "# MCache = %d / %d\n", s.m_cache_inuse, s.m_cache_sys)
    fmt::fprintf(w, "# BuckHashSys = %d\n", s.buck_hash_sys)
    fmt::fprintf(w, "# GCSys = %d\n", s.gc_sys)
    fmt::fprintf(w, "# OtherSys = %d\n", s.other_sys)
    fmt::fprintf(w, "# NextGC = %d\n", s.next_gc)
    fmt::fprintf(w, "# LastGC = %d\n", s.last_gc)
    fmt::fprintf(w, "# PauseNs = %d\n", s.pause_ns)
    fmt::fprintf(w, "# PauseEnd = %d\n", s.pause_end)
    fmt::fprintf(w, "# NumGC = %d\n", s.num_gc)
    fmt::fprintf(w, "# NumForcedGC = %d\n", s.num_forced_gc)
    fmt::fprintf(w, "# GCCPUFraction = %v\n", s.gccpu_fraction)
    fmt::fprintf(w, "# DebugGC = %v\n", s.debug_gc)
    add_max_rss(w)
    tw.flush()
    return b.flush()
}

//go:linkname count_thread_create runtime/pprof.countThreadCreate
// count_thread_create returns the size of the current ThreadCreateProfile.
function count_thread_create() -> integer {
    let (n, _) = runtime::thread_create_profile(nil)
    return n
}

//go:linkname write_thread_create runtime/pprof.writeThreadCreate
// write_thread_create writes the current runtime ThreadCreateProfile to w.
function write_thread_create(w: io::Writer, debug: integer) -> Error {
    return write_runtime_profile(w, debug, "threadcreate", function(p: [profilerecord::StackRecord], _: [unsafe::Pointer]) -> (integer, boolean) {
        return pprof_thread_create_internal(p)
    })
}

//go:linkname count_goroutine runtime/pprof.countGoroutine
// count_goroutine returns the number of tasks.
function count_goroutine() -> integer {
    return runtime::num_goroutine()
}

//go:linkname write_goroutine runtime/pprof.writeGoroutine
// write_goroutine writes the current runtime GoroutineProfile to w.
function write_goroutine(w: io::Writer, debug: integer) -> Error {
    if debug >= 2 {
        return write_goroutine_stacks(w)
    }
    return write_runtime_profile(w, debug, "goroutine", pprof_goroutine_profile_with_labels)
}

//go:linkname write_goroutine_leak runtime/pprof.writeGoroutineLeak
// write_goroutine_leak first invokes a GC cycle that performs task leak detection.
// It then writes the task profile, filtering for leaked tasks.
function write_goroutine_leak(w: io::Writer, debug: integer) -> Error {
    goroutine_leak_profile_lock.lock()
    defer goroutine_leak_profile_lock.unlock()
    runtime_goroutine_leak_gc()
    if debug >= 2 {
        return write_goroutine_stacks(w)
    }
    return write_runtime_profile(w, debug, "goroutineleak", pprof_goroutine_leak_profile_with_labels)
}

//go:linkname write_goroutine_stacks runtime/pprof.writeGoroutineStacks
function write_goroutine_stacks(w: io::Writer) -> Error {
    let mutable buf = ([byte])::with_length(1 << 20)
    {
        let mutable i = 0
        loop {
            let n = runtime::stack(buf, true)
            if n < buf.length() {
                buf = buf[..<n]
                break
            }
            if buf.length() >= 64 << 20 {
                break
            }
            buf = ([byte])::with_length(2 * buf.length())
            i += 1
        }
    }
    let (_, err) = w.write(buf)
    return err
}

//go:linkname write_runtime_profile runtime/pprof.writeRuntimeProfile
function write_runtime_profile(w: io::Writer, debug: integer, name: string, fetch: ([profilerecord::StackRecord], [unsafe::Pointer]) -> (integer, boolean)) -> Error {
    let mutable p: [profilerecord::StackRecord] = nil
    let mutable labels: [unsafe::Pointer] = nil
    let (mutable n, mutable ok) = fetch(nil, nil)
    loop {
        p = ([profilerecord::StackRecord])::with_length(n + 10)
        labels = ([unsafe::Pointer])::with_length(n + 10)
        (n, ok) = fetch(p, labels)
        if ok {
            p = p[0..<n]
            break
        }
    }
    return print_count_profile(w, debug, name, &RuntimeProfile { stk: p, labels: labels })
}

struct RuntimeProfile {
    stk: [profilerecord::StackRecord],
    labels: [unsafe::Pointer],
}

export function (p: &RuntimeProfile).len() -> integer {
    return p.stk.length()
}

export function (p: &RuntimeProfile).stack(i: integer) -> [uintptr] {
    return p.stk[i].stack
}

export function (p: &RuntimeProfile).label(i: integer) -> &LabelMap {
    return p.labels[i] as &LabelMap
}

let mutable cpu: struct { export mutex: sync::Mutex, profiling: boolean, done: Channel<boolean> }

//go:linkname start_cpu_profile runtime/pprof.StartCPUProfile
// start_cpu_profile enables CPU profiling for the current process.
// While profiling, the profile will be buffered and written to w.
// StartCPUProfile returns an error if profiling is already enabled.
// On Unix-like systems, StartCPUProfile does not work by default for
// Go code built with -buildmode=c-archive or -buildmode=c-shared.
// StartCPUProfile relies on the SIGPROF signal, but that signal will
// be delivered to the main program's SIGPROF signal handler (if any)
// not to the one used by Go. To make it work, call [os/signal.Notify]
// for `syscall::SIGPROF`, but note that doing so may break any profiling
// being done by the main program.
export function start_cpu_profile(w: io::Writer) -> Error {
    // The runtime routines allow a variable profiling rate,
    // but in practice operating systems cannot trigger signals
    // at more than about 500 Hz, and our processing of the
    // signal is not cheap (mostly getting the stack trace).
    // 100 Hz is a reasonable choice: it is frequent enough to
    // produce useful data, rare enough not to bog down the
    // system, and a nice round number to make it easy to
    // convert sample counts to seconds. Instead of requiring
    // each client to specify the frequency, we hard code it.
    const HZ = 100
    cpu.mutex.lock()
    defer cpu.mutex.unlock()
    if cpu.done == nil {
        cpu.done = Channel<boolean>::new()
    }
    if cpu.profiling {
        return fmt::errorf("cpu profiling already in use")
    }
    cpu.profiling = true
    runtime::set_cpu_profile_rate(HZ)
    concurrently { profile_writer(w) }
    return nil
}

//go:linkname read_profile runtime/pprof.readProfile
// readProfile, provided by the runtime, returns the next chunk of
// binary CPU profiling stack trace data, blocking until data is available.
// If profiling is turned off and all the profile data accumulated while it was
// on has been returned, readProfile returns eof=true.
// The caller must save the returned data and tags before calling readProfile again.
extern function read_profile() -> ([uint64], [unsafe::Pointer], boolean)

//go:linkname profile_writer runtime/pprof.profileWriter
function profile_writer(w: io::Writer) {
    let mutable b = new_profile_builder(w)
    let mutable err: Error = nil
    loop {
        if runtime::GOOS == "darwin" or runtime::GOOS == "ios" {
            time::sleep(100 * time::MILLISECOND)
        }
        let (data, tags, eof) = read_profile()
        {
            let e = b.add_cpu_data(data, tags)
            if e != nil and err == nil {
                err = e
            }
        }
        if eof {
            break
        }
    }
    if err != nil {
        panic("runtime/pprof: converting profile: " + err.error())
    }
    b.build()
    cpu.done.send(true)
}

//go:linkname stop_cpu_profile runtime/pprof.StopCPUProfile
// stop_cpu_profile stops the current CPU profile, if any.
// StopCPUProfile only returns after all the writes for the
// profile have completed.
export function stop_cpu_profile() {
    cpu.mutex.lock()
    defer cpu.mutex.unlock()
    if not cpu.profiling {
        return
    }
    cpu.profiling = false
    runtime::set_cpu_profile_rate(0)
    cpu.done.receive()
}

//go:linkname count_block runtime/pprof.countBlock
// count_block returns the number of records in the blocking profile.
function count_block() -> integer {
    let (n, _) = runtime::block_profile(nil)
    return n
}

//go:linkname count_mutex runtime/pprof.countMutex
// count_mutex returns the number of records in the mutex profile.
function count_mutex() -> integer {
    let (n, _) = runtime::mutex_profile(nil)
    return n
}

//go:linkname write_block runtime/pprof.writeBlock
// write_block writes the current blocking profile to w.
function write_block(w: io::Writer, debug: integer) -> Error {
    return write_profile_internal(w, debug, "contention", pprof_block_profile_internal)
}

//go:linkname write_mutex runtime/pprof.writeMutex
// write_mutex writes the current mutex profile to w.
function write_mutex(w: io::Writer, debug: integer) -> Error {
    return write_profile_internal(w, debug, "mutex", pprof_mutex_profile_internal)
}

//go:linkname write_profile_internal runtime/pprof.writeProfileInternal
// write_profile_internal writes the current blocking or mutex profile depending on the passed parameters.
function write_profile_internal(mutable w: io::Writer, debug: integer, name: string, runtime_profile: ([profilerecord::BlockProfileRecord]) -> (integer, boolean)) -> Error {
    let mutable p: [profilerecord::BlockProfileRecord] = nil
    let (mutable n, mutable ok) = runtime_profile(nil)
    loop {
        p = ([profilerecord::BlockProfileRecord])::with_length(n + 50)
        (n, ok) = runtime_profile(p)
        if ok {
            p = p[..<n]
            break
        }
    }
    slices::sort_func(p, function(a: profilerecord::BlockProfileRecord, b: profilerecord::BlockProfileRecord) -> integer {
        return cmp::compare(b.cycles, a.cycles)
    })
    if debug <= 0 {
        return print_count_cycle_profile(w, "contentions", "delay", p)
    }
    let mutable b = bufio::new_writer(w)
    let mutable tw = tabwriter::new_writer(b, 1, 8, 1, '\t', 0)
    w = tw
    fmt::fprintf(w, "--- %v:\n", name)
    fmt::fprintf(w, "cycles/second=%v\n", pprof_cycles_per_second())
    if name == "mutex" {
        fmt::fprintf(w, "sampling period=%d\n", runtime::set_mutex_profile_fraction(-1))
    }
    let expanded_stack = pprof_make_prof_stack()
    for i in 0..<p.length() {
        let r = &p[i]
        fmt::fprintf(w, "%v %v @", r.cycles, r.count)
        let n = expand_inlined_frames(expanded_stack, r.stack)
        let stack = expanded_stack[..<n]
        for pc in stack {
            fmt::fprintf(w, " %#x", pc)
        }
        fmt::fprint(w, "\n")
        if debug > 0 {
            print_stack_record(w, stack, true)
        }
    }
    if tw != nil {
        tw.flush()
    }
    return b.flush()
}

//go:linkname pprof_goroutine_profile_with_labels runtime.pprof_goroutineProfileWithLabels
extern function pprof_goroutine_profile_with_labels(p: [profilerecord::StackRecord], labels: [unsafe::Pointer]) -> (integer, boolean)

//go:linkname pprof_goroutine_leak_profile_with_labels runtime.pprof_goroutineLeakProfileWithLabels
extern function pprof_goroutine_leak_profile_with_labels(p: [profilerecord::StackRecord], labels: [unsafe::Pointer]) -> (integer, boolean)

//go:linkname pprof_cycles_per_second runtime/pprof.runtime_cyclesPerSecond
extern function pprof_cycles_per_second() -> int64

//go:linkname pprof_mem_profile_internal runtime.pprof_memProfileInternal
extern function pprof_mem_profile_internal(p: [profilerecord::MemProfileRecord], inuse_zero: boolean) -> (integer, boolean)

//go:linkname pprof_block_profile_internal runtime.pprof_blockProfileInternal
extern function pprof_block_profile_internal(p: [profilerecord::BlockProfileRecord]) -> (integer, boolean)

//go:linkname pprof_mutex_profile_internal runtime.pprof_mutexProfileInternal
extern function pprof_mutex_profile_internal(p: [profilerecord::BlockProfileRecord]) -> (integer, boolean)

//go:linkname pprof_thread_create_internal runtime.pprof_threadCreateInternal
extern function pprof_thread_create_internal(p: [profilerecord::StackRecord]) -> (integer, boolean)

//go:linkname pprof_fpunwind_expand runtime.pprof_fpunwindExpand
extern function pprof_fpunwind_expand(dst: [uintptr], src: [uintptr]) -> integer

//go:linkname pprof_make_prof_stack runtime.pprof_makeProfStack
extern function pprof_make_prof_stack() -> [uintptr]
