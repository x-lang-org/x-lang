// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/metrics_test.x
module runtime_test

import bytes
import internal.abi
import internal.goexperiment
import internal.profile
import internal.testenv
import os
import reflect
import runtime
import runtime.debug
import runtime.metrics
import runtime.pprof
import runtime.trace
import slices
import sort
import strings
import sync
import sync.atomic
import testing
import time
import unsafe

function prepare_all_metrics_samples() -> ({string: metrics::Description}, [metrics::Sample]) {
    let all = metrics::all()
    let mutable samples = ([metrics::Sample])::with_length(all.length())
    let mutable descs = ({string: metrics::Description})::new()
    for i in 0..<all.length() {
        samples[i].name = all[i].name
        descs[all[i].name] = all[i]
    }
    return (descs, samples)
}

export function test_read_metrics(mutable t: &testing::T) {
    runtime::gc()
    let limit = (512 * 1024 * 1024) as int64
    let old_limit = debug::set_memory_limit(limit)
    defer debug::set_memory_limit(old_limit)
    let gc_percent = 99
    let old_gc_percent = debug::set_gc_percent(gc_percent)
    defer debug::set_gc_percent(old_gc_percent)
    let mutable mstats = runtime::MemStats {}
    let (_, mutable samples) = prepare_all_metrics_samples()
    runtime::read_metrics_slow(&mstats, (&samples[0]) as unsafe::Pointer, samples.length(), samples.capacity())
    let check_uint64 = function(mutable t: &testing::T, m: string, got: uint64, want: uint64) {
        t.helper()
        if got != want {
            t.errorf("metric %q: got %d, want %d", m, got, want)
        }
    }
    let mutable allocs_by_size: &metrics::Float64Histogram = nil
    let mutable gc_pauses: &metrics::Float64Histogram = nil
    let mutable sched_pauses_total_gc: &metrics::Float64Histogram = nil
    let mutable tiny_allocs: uint64 = 0
    let mutable mallocs: uint64 = 0
    let mutable frees: uint64 = 0
    for i in 0..<samples.length() {
        {
            let name = samples[i].name
            when name is {
                "/cgo/go-to-c-calls:calls" => {
                    check_uint64(t, name, samples[i].value.uint64(), runtime::num_cgo_call() as uint64)
                }
                "/memory/classes/heap/free:bytes" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.heap_idle - mstats.heap_released)
                }
                "/memory/classes/heap/released:bytes" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.heap_released)
                }
                "/memory/classes/heap/objects:bytes" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.heap_alloc)
                }
                "/memory/classes/heap/unused:bytes" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.heap_inuse - mstats.heap_alloc)
                }
                "/memory/classes/heap/stacks:bytes" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.stack_inuse)
                }
                "/memory/classes/metadata/mcache/free:bytes" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.m_cache_sys - mstats.m_cache_inuse)
                }
                "/memory/classes/metadata/mcache/inuse:bytes" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.m_cache_inuse)
                }
                "/memory/classes/metadata/mspan/free:bytes" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.m_span_sys - mstats.m_span_inuse)
                }
                "/memory/classes/metadata/mspan/inuse:bytes" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.m_span_inuse)
                }
                "/memory/classes/metadata/other:bytes" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.gc_sys)
                }
                "/memory/classes/os-stacks:bytes" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.stack_sys - mstats.stack_inuse)
                }
                "/memory/classes/other:bytes" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.other_sys)
                }
                "/memory/classes/profiling/buckets:bytes" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.buck_hash_sys)
                }
                "/memory/classes/total:bytes" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.sys)
                }
                "/gc/heap/allocs-by-size:bytes" => {
                    let hist = samples[i].value.float64_histogram()
                    for (i, sc) in mstats.by_size[1..] {
                        {
                            let b = hist.buckets[i + 1]
                            let s = (sc.size + 1) as float
                            if b != s {
                                t.errorf("bucket does not match size class: got %f, want %f", b, s)
                                continue
                            }
                        }
                        {
                            let c = hist.counts[i]
                            let m = sc.mallocs
                            if c != m {
                                t.errorf("histogram counts do not much BySize for class %d: got %d, want %d", i, c, m)
                            }
                        }
                    }
                    allocs_by_size = hist
                }
                "/gc/heap/allocs:bytes" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.total_alloc)
                }
                "/gc/heap/frees-by-size:bytes" => {
                    let hist = samples[i].value.float64_histogram()
                    for (i, sc) in mstats.by_size[1..] {
                        {
                            let b = hist.buckets[i + 1]
                            let s = (sc.size + 1) as float
                            if b != s {
                                t.errorf("bucket does not match size class: got %f, want %f", b, s)
                                continue
                            }
                        }
                        {
                            let c = hist.counts[i]
                            let f = sc.frees
                            if c != f {
                                t.errorf("histogram counts do not match BySize for class %d: got %d, want %d", i, c, f)
                            }
                        }
                    }
                }
                "/gc/heap/frees:bytes" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.total_alloc - mstats.heap_alloc)
                }
                "/gc/heap/tiny/allocs:objects" => {
                    tiny_allocs = samples[i].value.uint64()
                }
                "/gc/heap/allocs:objects" => {
                    mallocs = samples[i].value.uint64()
                }
                "/gc/heap/frees:objects" => {
                    frees = samples[i].value.uint64()
                }
                "/gc/heap/live:bytes" => {
                    {
                        let live = samples[i].value.uint64()
                        if live > mstats.heap_sys {
                            t.errorf("live bytes: %d > heap sys: %d", live, mstats.heap_sys)
                        } else if live == 0 {
                            t.error("live bytes is 0")
                        }
                    }
                }
                "/gc/gomemlimit:bytes" => {
                    check_uint64(t, name, samples[i].value.uint64(), limit as uint64)
                }
                "/gc/heap/objects:objects" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.heap_objects)
                }
                "/gc/heap/goal:bytes" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.next_gc)
                }
                "/gc/gogc:percent" => {
                    check_uint64(t, name, samples[i].value.uint64(), gc_percent as uint64)
                }
                "/gc/cycles/automatic:gc-cycles" => {
                    check_uint64(t, name, samples[i].value.uint64(), (mstats.num_gc - mstats.num_forced_gc) as uint64)
                }
                "/gc/cycles/forced:gc-cycles" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.num_forced_gc as uint64)
                }
                "/gc/cycles/total:gc-cycles" => {
                    check_uint64(t, name, samples[i].value.uint64(), mstats.num_gc as uint64)
                }
                "/gc/pauses:seconds" => {
                    gc_pauses = samples[i].value.float64_histogram()
                }
                "/sched/pauses/total/gc:seconds" => {
                    sched_pauses_total_gc = samples[i].value.float64_histogram()
                }
            }
        }
    }
    let mutable non_tiny_allocs = 0 as uint64
    for c in allocs_by_size.counts {
        non_tiny_allocs += c
    }
    check_uint64(t, "/gc/heap/tiny/allocs:objects", tiny_allocs, mstats.mallocs - non_tiny_allocs)
    check_uint64(t, "/gc/heap/allocs:objects", mallocs, mstats.mallocs - tiny_allocs)
    check_uint64(t, "/gc/heap/frees:objects", frees, mstats.frees - tiny_allocs)
    if not slices::equal(gc_pauses.buckets, sched_pauses_total_gc.buckets) {
        t.errorf("/gc/pauses:seconds buckets %v do not match /sched/pauses/total/gc:seconds buckets %v", gc_pauses.buckets, sched_pauses_total_gc.counts)
    }
    if not slices::equal(gc_pauses.counts, sched_pauses_total_gc.counts) {
        t.errorf("/gc/pauses:seconds counts %v do not match /sched/pauses/total/gc:seconds counts %v", gc_pauses.counts, sched_pauses_total_gc.counts)
    }
}

export function test_read_metrics_consistency(mutable t: &testing::T) {
    runtime::gc()
    runtime::gc()
    runtime::gc()
    let oldmaxprocs = runtime::gomaxprocs(10)
    time::sleep(time::MILLISECOND)
    runtime::gomaxprocs(oldmaxprocs)
    let (descs, samples) = prepare_all_metrics_samples()
    metrics::read(samples)
    let mutable total_virtual = struct { got: uint64, want: uint64 } {}
    let mutable objects = struct { alloc: &metrics::Float64Histogram, free: &metrics::Float64Histogram, allocs: uint64, frees: uint64, allocd_bytes: uint64, freed_bytes: uint64, total: uint64, total_bytes: uint64 } {}
    let mutable gc = struct { num_gc: uint64, pauses: uint64 } {}
    let mutable total_scan = struct { got: uint64, want: uint64 } {}
    let mutable cpu = struct { gc_assist: float, gc_dedicated: float, gc_idle: float, gc_pause: float, gc_total: float, idle: float, user: float, scavenge_assist: float, scavenge_bg: float, scavenge_total: float, total: float } {}
    for i in 0..<samples.length() {
        let kind = samples[i].value.kind()
        {
            let want = descs[samples[i].name].kind
            if kind != want {
                t.errorf("supported metric %q has unexpected kind: got %d, want %d", samples[i].name, kind, want)
                continue
            }
        }
        if samples[i].name != "/memory/classes/total:bytes" and strings::has_prefix(samples[i].name, "/memory/classes") {
            let v = samples[i].value.uint64()
            total_virtual.want += v
            if v as int64 < 0 {
                t.errorf("%q has high/negative value: %d", samples[i].name, v)
            }
        }
        when samples[i].name is {
            "/cpu/classes/gc/mark/assist:cpu-seconds" => {
                cpu.gc_assist = samples[i].value.float64()
            }
            "/cpu/classes/gc/mark/dedicated:cpu-seconds" => {
                cpu.gc_dedicated = samples[i].value.float64()
            }
            "/cpu/classes/gc/mark/idle:cpu-seconds" => {
                cpu.gc_idle = samples[i].value.float64()
            }
            "/cpu/classes/gc/pause:cpu-seconds" => {
                cpu.gc_pause = samples[i].value.float64()
            }
            "/cpu/classes/gc/total:cpu-seconds" => {
                cpu.gc_total = samples[i].value.float64()
            }
            "/cpu/classes/idle:cpu-seconds" => {
                cpu.idle = samples[i].value.float64()
            }
            "/cpu/classes/scavenge/assist:cpu-seconds" => {
                cpu.scavenge_assist = samples[i].value.float64()
            }
            "/cpu/classes/scavenge/background:cpu-seconds" => {
                cpu.scavenge_bg = samples[i].value.float64()
            }
            "/cpu/classes/scavenge/total:cpu-seconds" => {
                cpu.scavenge_total = samples[i].value.float64()
            }
            "/cpu/classes/total:cpu-seconds" => {
                cpu.total = samples[i].value.float64()
            }
            "/cpu/classes/user:cpu-seconds" => {
                cpu.user = samples[i].value.float64()
            }
            "/memory/classes/total:bytes" => {
                total_virtual.got = samples[i].value.uint64()
            }
            "/memory/classes/heap/objects:bytes" => {
                objects.total_bytes = samples[i].value.uint64()
            }
            "/gc/heap/objects:objects" => {
                objects.total = samples[i].value.uint64()
            }
            "/gc/heap/allocs:bytes" => {
                objects.allocd_bytes = samples[i].value.uint64()
            }
            "/gc/heap/allocs:objects" => {
                objects.allocs = samples[i].value.uint64()
            }
            "/gc/heap/allocs-by-size:bytes" => {
                objects.alloc = samples[i].value.float64_histogram()
            }
            "/gc/heap/frees:bytes" => {
                objects.freed_bytes = samples[i].value.uint64()
            }
            "/gc/heap/frees:objects" => {
                objects.frees = samples[i].value.uint64()
            }
            "/gc/heap/frees-by-size:bytes" => {
                objects.free = samples[i].value.float64_histogram()
            }
            "/gc/cycles:gc-cycles" => {
                gc.num_gc = samples[i].value.uint64()
            }
            "/gc/pauses:seconds" => {
                let h = samples[i].value.float64_histogram()
                gc.pauses = 0
                for i in 0..<h.counts.length() {
                    gc.pauses += h.counts[i]
                }
            }
            "/gc/scan/heap:bytes" => {
                total_scan.want += samples[i].value.uint64()
            }
            "/gc/scan/globals:bytes" => {
                total_scan.want += samples[i].value.uint64()
            }
            "/gc/scan/stack:bytes" => {
                total_scan.want += samples[i].value.uint64()
            }
            "/gc/scan/total:bytes" => {
                total_scan.got = samples[i].value.uint64()
            }
            "/sched/gomaxprocs:threads" => {
                {
                    let got = samples[i].value.uint64()
                    let want = runtime::gomaxprocs(-1) as uint64
                    if got != want {
                        t.errorf("gomaxprocs doesn't match runtime.GOMAXPROCS: got %d, want %d", got, want)
                    }
                }
            }
            "/sched/goroutines:goroutines" => {
                if samples[i].value.uint64() < 1 {
                    t.error("number of goroutines is less than one")
                }
            }
        }
    }
    if runtime::GOOS == "linux" {
        if cpu.gc_dedicated <= 0 and cpu.gc_assist <= 0 and cpu.gc_idle <= 0 {
            t.errorf("found no time spent on GC work: %#v", cpu)
        }
        if cpu.gc_pause <= 0 {
            t.errorf("found no GC pauses: %f", cpu.gc_pause)
        }
        if cpu.idle <= 0 {
            t.errorf("found no idle time: %f", cpu.idle)
        }
        {
            let total = cpu.gc_dedicated + cpu.gc_assist + cpu.gc_idle + cpu.gc_pause
            if not within_epsilon(cpu.gc_total, total, 0.001) {
                t.errorf("calculated total GC CPU time not within %%0.1 of total: %f vs. %f", total, cpu.gc_total)
            }
        }
        {
            let total = cpu.scavenge_assist + cpu.scavenge_bg
            if not within_epsilon(cpu.scavenge_total, total, 0.001) {
                t.errorf("calculated total scavenge CPU not within %%0.1 of total: %f vs. %f", total, cpu.scavenge_total)
            }
        }
        if cpu.total <= 0 {
            t.errorf("found no total CPU time passed")
        }
        if cpu.user <= 0 {
            t.errorf("found no user time passed")
        }
        {
            let total = cpu.gc_total + cpu.scavenge_total + cpu.user + cpu.idle
            if not within_epsilon(cpu.total, total, 0.001) {
                t.errorf("calculated total CPU not within %%0.1 of total: %f vs. %f", total, cpu.total)
            }
        }
    }
    if total_virtual.got != total_virtual.want {
        t.errorf("\"/memory/classes/total:bytes\" does not match sum of /memory/classes/**: got %d, want %d", total_virtual.got, total_virtual.want)
    }
    {
        let got = objects.allocs - objects.frees
        let want = objects.total
        if got != want {
            t.errorf("mismatch between object alloc/free tallies and total: got %d, want %d", got, want)
        }
    }
    {
        let got = objects.allocd_bytes - objects.freed_bytes
        let want = objects.total_bytes
        if got != want {
            t.errorf("mismatch between object alloc/free tallies and total: got %d, want %d", got, want)
        }
    }
    {
        let b = objects.alloc.buckets.length()
        let c = objects.alloc.counts.length()
        if b != c + 1 {
            t.errorf("allocs-by-size has wrong bucket or counts length: %d buckets, %d counts", b, c)
        }
    }
    {
        let b = objects.free.buckets.length()
        let c = objects.free.counts.length()
        if b != c + 1 {
            t.errorf("frees-by-size has wrong bucket or counts length: %d buckets, %d counts", b, c)
        }
    }
    if objects.alloc.buckets.length() != objects.free.buckets.length() {
        t.error("allocs-by-size and frees-by-size buckets don't match in length")
    } else if objects.alloc.counts.length() != objects.free.counts.length() {
        t.error("allocs-by-size and frees-by-size counts don't match in length")
    } else {
        for i in 0..<objects.alloc.buckets.length() {
            let ba = objects.alloc.buckets[i]
            let bf = objects.free.buckets[i]
            if ba != bf {
                t.errorf("bucket %d is different for alloc and free hists: %f != %f", i, ba, bf)
            }
        }
        if not t.failed() {
            let mutable got_alloc: uint64 = 0
            let mutable got_free: uint64 = 0
            let want = objects.total
            for i in 0..<objects.alloc.counts.length() {
                if objects.alloc.counts[i] < objects.free.counts[i] {
                    t.errorf("found more allocs than frees in object dist bucket %d", i)
                    continue
                }
                got_alloc += objects.alloc.counts[i]
                got_free += objects.free.counts[i]
            }
            {
                let got = got_alloc - got_free
                if got != want {
                    t.errorf("object distribution counts don't match count of live objects: got %d, want %d", got, want)
                }
            }
            if got_alloc != objects.allocs {
                t.errorf("object distribution counts don't match total allocs: got %d, want %d", got_alloc, objects.allocs)
            }
            if got_free != objects.frees {
                t.errorf("object distribution counts don't match total allocs: got %d, want %d", got_free, objects.frees)
            }
        }
    }
    if gc.pauses < gc.num_gc * 2 {
        t.errorf("fewer pauses than expected: got %d, want at least %d", gc.pauses, gc.num_gc * 2)
    }
    if total_scan.got <= 0 {
        t.errorf("scannable GC space is empty: %d", total_scan.got)
    }
    if total_scan.got != total_scan.want {
        t.errorf("/gc/scan/total:bytes doesn't line up with sum of /gc/scan*: total %d vs. sum %d", total_scan.got, total_scan.want)
    }
}

export function benchmark_read_metrics_latency(mutable b: &testing::B) {
    let stop = apply_gc_load(b)
    let mutable latencies = ([time::Duration])::with_capacity(1024)
    let (_, samples) = prepare_all_metrics_samples()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let start = time::now()
            metrics::read(samples)
            latencies = latencies.appending(time::since(start))
            i += 1
        }
    }
    b.stop_timer()
    stop()
    b.report_metric(0, "ns/op")
    b.report_metric(0, "B/op")
    b.report_metric(0, "allocs/op")
    sort::slice(latencies, function(i: integer, j: integer) -> boolean {
        return latencies[i] < latencies[j]
    })
    b.report_metric(latencies[latencies.length() * 50 / 100] as float, "p50-ns")
    b.report_metric(latencies[latencies.length() * 90 / 100] as float, "p90-ns")
    b.report_metric(latencies[latencies.length() * 99 / 100] as float, "p99-ns")
}

let mutable read_metrics_sink: [any; 1024]

export function test_read_metrics_cumulative(mutable t: &testing::T) {
    let descs = metrics::all()
    let mutable samples: [[metrics::Sample]; 2] = ([[metrics::Sample]; 2])::zero()
    samples[0] = ([metrics::Sample])::with_length(descs.length())
    samples[1] = ([metrics::Sample])::with_length(descs.length())
    let mutable total = 0
    for i in 0..<samples[0].length() {
        if not descs[i].cumulative {
            continue
        }
        samples[0][total].name = descs[i].name
        total += 1
    }
    samples[0] = samples[0][..<total]
    samples[1] = samples[1][..<total]
    samples[1].copy_from(samples[0])
    let mutable wg = sync::WaitGroup {}
    wg.add(1)
    let done = Channel<struct {}>::new()
    concurrently { function() {
        defer wg.done()
        loop {
            {
                let mutable i = 0
                while i < 10 {
                    runtime::add_cleanup(&(&integer)::zero(), function(_: struct {}) {
                    }, struct {})
                    runtime::set_finalizer(&(&integer)::zero(), function(_: &&integer) {
                    })
                    i += 1
                }
            }
            {
                let mutable i = 0
                while i < read_metrics_sink.length() {
                    read_metrics_sink[i] = ([byte])::with_length(1024)
                    wait race {
                        done.receive() => {
                            return
                        }
                        _ => {
                        }
                    }
                    i += 1
                }
            }
            runtime::gc()
        }
    }() }
    let sum = function(us: [uint64]) -> uint64 {
        let mutable total = 0 as uint64
        for u in us {
            total += u
        }
        return total
    }
    metrics::read(samples[0])
    {
        let mutable gen = 1
        while gen < 10 {
            metrics::read(samples[gen % 2])
            for i in 0..<samples[gen % 2].length() {
                let name = samples[gen % 2][i].name
                let v_new = samples[gen % 2][i].value
                let v_old = samples[1 - gen % 2][i].value
                when v_new.kind() is {
                    metrics::KIND_UINT64 => {
                        let new = v_new.uint64()
                        let old = v_old.uint64()
                        if new < old {
                            t.errorf("%s decreased: %d < %d", name, new, old)
                        }
                    }
                    metrics::KIND_FLOAT64 => {
                        let new = v_new.float64()
                        let old = v_old.float64()
                        if new < old {
                            t.errorf("%s decreased: %f < %f", name, new, old)
                        }
                    }
                    metrics::KIND_FLOAT64_HISTOGRAM => {
                        let new = sum(v_new.float64_histogram().counts)
                        let old = sum(v_old.float64_histogram().counts)
                        if new < old {
                            t.errorf("%s counts decreased: %d < %d", name, new, old)
                        }
                    }
                }
            }
            gen += 1
        }
    }
    done.close()
    wg.wait()
}

function within_epsilon(v1: float, v2: float, e: float) -> boolean {
    return v2 - v2 * e <= v1 and v1 <= v2 + v2 * e
}

export function test_mutex_wait_time_metric(mutable t: &testing::T) {
    let mutable sample: [metrics::Sample; 1] = ([metrics::Sample; 1])::zero()
    sample[0].name = "/sync/mutex/wait/total:seconds"
    let locks: [Locker2] = [&Mutex_local {}, &RwmutexWrite {}, &RwmutexReadWrite {}, &RwmutexWriteRead {}]
    for lock in locks {
        t.run(reflect::type_of(lock).elem().name(), function(mutable t: &testing::T) {
            metrics::read(sample[..])
            let before = (sample[0].value.float64() * 1e9) as time::Duration
            let min_mutex_wait_time = generate_mutex_wait_time(lock)
            metrics::read(sample[..])
            let after = (sample[0].value.float64() * 1e9) as time::Duration
            {
                let wt = after - before
                if wt < min_mutex_wait_time {
                    t.errorf("too little mutex wait time: got %s, want %s", wt, min_mutex_wait_time)
                }
            }
        })
    }
}

// Locker2 represents an API surface of two concurrent tasks
// locking the same resource, but through different APIs. It's intended
// to abstract over the relationship of two Lock calls or an RLock
// and a Lock call.
interface Locker2 {
    function lock1()
    function unlock1()
    function lock2()
    function unlock2()
}

struct Mutex_local {
    mu: sync::Mutex,
}

export function (mutable m: &Mutex_local).lock1() {
    m.mu.lock()
}

export function (mutable m: &Mutex_local).unlock1() {
    m.mu.unlock()
}

export function (mutable m: &Mutex_local).lock2() {
    m.mu.lock()
}

export function (mutable m: &Mutex_local).unlock2() {
    m.mu.unlock()
}

struct RwmutexWrite {
    mu: sync::RWMutex,
}

export function (mutable m: &RwmutexWrite).lock1() {
    m.mu.lock()
}

export function (mutable m: &RwmutexWrite).unlock1() {
    m.mu.unlock()
}

export function (mutable m: &RwmutexWrite).lock2() {
    m.mu.lock()
}

export function (mutable m: &RwmutexWrite).unlock2() {
    m.mu.unlock()
}

struct RwmutexReadWrite {
    mu: sync::RWMutex,
}

export function (mutable m: &RwmutexReadWrite).lock1() {
    m.mu.r_lock()
}

export function (mutable m: &RwmutexReadWrite).unlock1() {
    m.mu.r_unlock()
}

export function (mutable m: &RwmutexReadWrite).lock2() {
    m.mu.lock()
}

export function (mutable m: &RwmutexReadWrite).unlock2() {
    m.mu.unlock()
}

struct RwmutexWriteRead {
    mu: sync::RWMutex,
}

export function (mutable m: &RwmutexWriteRead).lock1() {
    m.mu.lock()
}

export function (mutable m: &RwmutexWriteRead).unlock1() {
    m.mu.unlock()
}

export function (mutable m: &RwmutexWriteRead).lock2() {
    m.mu.r_lock()
}

export function (mutable m: &RwmutexWriteRead).unlock2() {
    m.mu.r_unlock()
}

// generate_mutex_wait_time causes a couple of tasks
// to block a whole bunch of times on a sync.Mutex, returning
// the minimum amount of time that should be visible in the
// /sync/mutex-wait:seconds metric.
function generate_mutex_wait_time(mu: Locker2) -> time::Duration {
    *runtime::cas_g_status_always_track = true
    mu.lock1()
    let gc = Channel<&runtime::G>::new()
    let done = Channel<boolean>::new()
    concurrently { function() {
        gc.send(runtime::getg())
        loop {
            mu.lock2()
            mu.unlock2()
            if done.receive() {
                return
            }
        }
    }() }
    let gp = gc.receive()
    // Set the block time high enough so that it will always show up, even
    // on systems with coarse timer granularity.
    const BLOCK_TIME = 100 * time::MILLISECOND
    loop {
        if runtime::g_is_waiting_on_mutex(gp) {
            break
        }
        runtime::gosched()
    }
    time::sleep(BLOCK_TIME)
    mu.unlock1()
    done.send(true)
    *runtime::cas_g_status_always_track = false
    return BLOCK_TIME
}

// See issue #60276.
export function test_cpu_metrics_sleep(mutable t: &testing::T) {
    if runtime::GOOS == "wasip1" {
        t.skip("wasip1 currently busy-waits in idle time; test not applicable")
    }
    let names = [
        "/cpu/classes/idle:cpu-seconds", "/cpu/classes/gc/mark/assist:cpu-seconds",
        "/cpu/classes/gc/mark/dedicated:cpu-seconds", "/cpu/classes/gc/mark/idle:cpu-seconds",
        "/cpu/classes/gc/pause:cpu-seconds", "/cpu/classes/gc/total:cpu-seconds",
        "/cpu/classes/scavenge/assist:cpu-seconds", "/cpu/classes/scavenge/background:cpu-seconds",
        "/cpu/classes/scavenge/total:cpu-seconds", "/cpu/classes/total:cpu-seconds",
        "/cpu/classes/user:cpu-seconds"
    ]
    let prep = function() -> [metrics::Sample] {
        let mutable mm = ([metrics::Sample])::with_length(names.length())
        for i in 0..<names.length() {
            mm[i].name = names[i]
        }
        return mm
    }
    let m1 = prep()
    let m2 = prep()
    // Expected time spent idle.
    const DUR = 100 * time::MILLISECOND
    // MAX_FAILURES is the number of consecutive failures requires to cause the test to fail.
    const MAX_FAILURES = 10
    let mutable failure_idle_times = ([float])::with_capacity(MAX_FAILURES)
    let min_idle_cpu_seconds = DUR.seconds() * ((runtime::gomaxprocs(-1) as float) - 0.5)
    debug::free_os_memory()
    {
        let mutable retries = 0
        while retries < MAX_FAILURES {
            runtime::gc()
            metrics::read(m1)
            time::sleep(DUR)
            runtime::gc()
            metrics::read(m2)
            let dt = m2[0].value.float64() - m1[0].value.float64()
            if dt >= min_idle_cpu_seconds {
                return
            }
            failure_idle_times = failure_idle_times.appending(dt)
            retries += 1
        }
    }
    for (i, dt) in failure_idle_times {
        t.logf("try %2d: idle time = %.5fs\n", i + 1, dt)
    }
    t.logf("try %d breakdown:\n", failure_idle_times.length())
    for i in 0..<names.length() {
        if m1[i].value.kind() == metrics::KIND_BAD {
            continue
        }
        t.logf("\t%s %0.3f\n", names[i], m2[i].value.float64() - m1[i].value.float64())
    }
    t.errorf("time.Sleep did not contribute enough to \"idle\" class: minimum idle time = %.5fs", min_idle_cpu_seconds)
}

// Call f() and verify that the correct STW metrics increment. If isGC is true,
// fn triggers a GC STW. If isOther is true, fn triggers an other STW. If both
// are false, fn does not trigger any STW.
function test_sched_pause_metrics_inner(mutable t: &testing::T, fn: (&testing::T) -> unit, is_gc: boolean, is_other: boolean) {
    let mutable m: [metrics::Sample] = [metrics::Sample { name: "/sched/pauses/stopping/gc:seconds" }, metrics::Sample { name: "/sched/pauses/stopping/other:seconds" }, metrics::Sample { name: "/sched/pauses/total/gc:seconds" }, metrics::Sample { name: "/sched/pauses/total/other:seconds" }]
    let stopping_gc = &m[0]
    let stopping_other = &m[1]
    let total_gc = &m[2]
    let total_other = &m[3]
    let sample_count = function(s: &metrics::Sample) -> uint64 {
        let h = s.value.float64_histogram()
        let mutable n: uint64 = 0
        for c in h.counts {
            n += c
        }
        return n
    }
    metrics::read(m)
    let baseline_start_gc = sample_count(stopping_gc)
    let baseline_start_other = sample_count(stopping_other)
    let baseline_total_gc = sample_count(total_gc)
    let baseline_total_other = sample_count(total_other)
    fn(t)
    metrics::read(m)
    if is_gc {
        {
            let got = sample_count(stopping_gc)
            if got <= baseline_start_gc {
                t.errorf("/sched/pauses/stopping/gc:seconds sample count %d did not increase from baseline of %d", got, baseline_start_gc)
            }
        }
        {
            let got = sample_count(total_gc)
            if got <= baseline_total_gc {
                t.errorf("/sched/pauses/total/gc:seconds sample count %d did not increase from baseline of %d", got, baseline_total_gc)
            }
        }
    } else {
        {
            let got = sample_count(stopping_gc)
            if got != baseline_start_gc {
                t.errorf("/sched/pauses/stopping/gc:seconds sample count %d changed from baseline of %d", got, baseline_start_gc)
            }
        }
        {
            let got = sample_count(total_gc)
            if got != baseline_total_gc {
                t.errorf("/sched/pauses/total/gc:seconds sample count %d changed from baseline of %d", got, baseline_total_gc)
            }
        }
    }
    if is_other {
        {
            let got = sample_count(stopping_other)
            if got <= baseline_start_other {
                t.errorf("/sched/pauses/stopping/other:seconds sample count %d did not increase from baseline of %d", got, baseline_start_other)
            }
        }
        {
            let got = sample_count(total_other)
            if got <= baseline_total_other {
                t.errorf("/sched/pauses/total/other:seconds sample count %d did not increase from baseline of %d", got, baseline_total_other)
            }
        }
    } else {
        {
            let got = sample_count(stopping_other)
            if got != baseline_start_other {
                t.errorf("/sched/pauses/stopping/other:seconds sample count %d changed from baseline of %d", got, baseline_start_other)
            }
        }
        {
            let got = sample_count(total_other)
            if got != baseline_total_other {
                t.errorf("/sched/pauses/total/other:seconds sample count %d changed from baseline of %d", got, baseline_total_other)
            }
        }
    }
}

export function test_sched_pause_metrics(mutable t: &testing::T) {
    let tests: [struct { name: string, is_gc: boolean, is_none: boolean, fn: (&testing::T) -> unit }] = [struct { name: string, is_gc: boolean, is_none: boolean, fn: (&testing::T) -> unit } { name: "runtime/metrics.Read", is_none: true, fn: function(t: &testing::T) {
        let descs = metrics::all()
        let mutable all_samples = ([metrics::Sample])::with_length(descs.length())
        for i in 0..<all_samples.length() {
            all_samples[i].name = descs[i].name
        }
        metrics::read(all_samples)
    } }, struct { name: string, is_gc: boolean, is_none: boolean, fn: (&testing::T) -> unit } { name: "runtime.GC", is_gc: true, fn: function(t: &testing::T) {
        runtime::gc()
    } }, struct { name: string, is_gc: boolean, is_none: boolean, fn: (&testing::T) -> unit } { name: "runtime.GOMAXPROCS", fn: function(mutable t: &testing::T) {
        if runtime::GOARCH == "wasm" {
            t.skip("GOMAXPROCS >1 not supported on wasm")
        }
        let n = runtime::gomaxprocs(0)
        defer runtime::gomaxprocs(n)
        runtime::gomaxprocs(n + 1)
    } }, struct { name: string, is_gc: boolean, is_none: boolean, fn: (&testing::T) -> unit } { name: "runtime.GoroutineProfile", fn: function(t: &testing::T) {
        let s: [runtime::StackRecord; 1] = ([runtime::StackRecord; 1])::zero()
        runtime::goroutine_profile(s[..])
    } }, struct { name: string, is_gc: boolean, is_none: boolean, fn: (&testing::T) -> unit } { name: "runtime.ReadMemStats", fn: function(t: &testing::T) {
        let mutable mstats = runtime::MemStats {}
        runtime::read_mem_stats(&mstats)
    } }, struct { name: string, is_gc: boolean, is_none: boolean, fn: (&testing::T) -> unit } { name: "runtime.Stack", fn: function(t: &testing::T) {
        let b: [byte; 64] = ([byte; 64])::zero()
        runtime::stack(b[..], true)
    } }, struct { name: string, is_gc: boolean, is_none: boolean, fn: (&testing::T) -> unit } { name: "runtime/debug.WriteHeapDump", fn: function(mutable t: &testing::T) {
        if runtime::GOOS == "js" {
            t.skip("WriteHeapDump not supported on js")
        }
        let (mutable f, err) = os::create_temp(t.temp_dir(), "heapdumptest")
        if err != nil {
            t.fatalf("os.CreateTemp failed: %v", err)
        }
        defer os::remove(f.name())
        defer f.close()
        debug::write_heap_dump(f.fd())
    } }, struct { name: string, is_gc: boolean, is_none: boolean, fn: (&testing::T) -> unit } { name: "runtime/trace.Start", fn: function(mutable t: &testing::T) {
        if trace::is_enabled() {
            t.skip("tracing already enabled")
        }
        let mutable buf = bytes::Buffer {}
        {
            let err = trace::start(&buf)
            if err != nil {
                t.errorf("trace.Start err got %v want nil", err)
            }
        }
        trace::stop()
    } }]
    defer debug::set_gc_percent(debug::set_gc_percent(-1))
    runtime::gc()
    for tc in tests {
        t.run(tc.name, function(t: &testing::T) {
            let is_other = not tc.is_gc and not tc.is_none
            test_sched_pause_metrics_inner(t, tc.fn, tc.is_gc, is_other)
        })
    }
}

export function test_runtime_lock_metrics_and_profile(mutable t: &testing::T) {
    let old = runtime::set_mutex_profile_fraction(0)
    defer runtime::set_mutex_profile_fraction(old)
    if old != 0 {
        t.fatalf("need MutexProfileRate 0, got %d", old)
    }
    t.logf("NumCPU %d", runtime::num_cpu())
    t.logf("GOMAXPROCS %d", runtime::gomaxprocs(0))
    {
        let min_cpu = 2
        if runtime::num_cpu() < min_cpu {
            t.skipf("creating and observing contention on runtime-internal locks requires NumCPU >= %d", min_cpu)
        }
    }
    let load_profile = function(mutable t: &testing::T) -> &profile::Profile {
        let mutable w = bytes::Buffer {}
        pprof::lookup("mutex").write_to(&w, 0)
        let (mutable p, err) = profile::parse(&w)
        if err != nil {
            t.fatalf("failed to parse profile: %v", err)
        }
        {
            let err = p.check_valid()
            if err != nil {
                t.fatalf("invalid profile: %v", err)
            }
        }
        return p
    }
    let measure_delta = function(mutable t: &testing::T, fn: () -> unit) -> (float, float, &profile::Profile) {
        let mutable metric_growth: float = 0.0
        let mutable profile_growth: float = 0.0
        let mutable p: &profile::Profile = nil
        let before_profile = load_profile(t)
        let before_metrics: [metrics::Sample] = [metrics::Sample { name: "/sync/mutex/wait/total:seconds" }]
        metrics::read(before_metrics)
        fn()
        let mutable after_profile = load_profile(t)
        let after_metrics: [metrics::Sample] = [metrics::Sample { name: "/sync/mutex/wait/total:seconds" }]
        metrics::read(after_metrics)
        let sum_samples = function(p: &profile::Profile, i: integer) -> int64 {
            let mutable sum: int64 = 0
            for s in p.sample {
                sum += s.value[i]
            }
            return sum
        }
        metric_growth = after_metrics[0].value.float64() - before_metrics[0].value.float64()
        profile_growth = ((sum_samples(after_profile, 1) - sum_samples(before_profile, 1)) as float) * time::NANOSECOND.seconds()
        p = after_profile.copy()
        if before_profile.sample.length() > 0 {
            let err = p.merge(before_profile, -1)
            if err != nil {
                t.fatalf("Merge profiles: %v", err)
            }
        }
        return (metric_growth, profile_growth, p)
    }
    let testcase = function(strict_timing: boolean, mutable accept_stacks: [[string]], workers: integer, fn: () -> boolean) -> (&testing::T) -> (float, [int64], int64, int64, () -> unit) {
        return function(mutable t: &testing::T) -> (float, [int64], int64, int64, () -> unit) {
            let mutable metric_growth: float = 0.0
            let mutable profile_growth: [int64] = nil
            let mutable n: int64 = 0
            let mutable value: int64 = 0
            let (_re_0_0, total_profile_growth, p) = measure_delta(t, function() {
                let mutable started = sync::WaitGroup {}
                let mutable stopped = sync::WaitGroup {}
                started.add(workers)
                stopped.add(workers)
                {
                    let mutable i = 0
                    while i < workers {
                        let mutable w = &ContentionWorker { before: function() {
                            started.done()
                            started.wait()
                        }, after: function() {
                            stopped.done()
                        }, fn: fn }
                        concurrently { w.run() }
                        i += 1
                    }
                }
                stopped.wait()
            })
            metric_growth = _re_0_0
            if total_profile_growth == 0 {
                t.errorf("no increase in mutex profile")
            }
            if metric_growth == 0 and strict_timing {
                t.errorf("no increase in /sync/mutex/wait/total:seconds metric")
            }
            t.logf("lock contention growth in runtime/pprof's view  (%fs)", total_profile_growth)
            t.logf("lock contention growth in runtime/metrics' view (%fs)", metric_growth)
            accept_stacks = (nil as [[string]]).extend(accept_stacks)
            for (i, stk) in accept_stacks {
                if goexperiment::STATIC_LOCK_RANKING {
                    if not slices::contains_func(stk, function(s: string) -> boolean {
                        return s == "runtime.systemstack" or s == "runtime.mcall" or s == "runtime.mstart"
                    }) {
                        stk = ([string]) { "runtime.unlockWithRank" }.extend(stk)
                    }
                }
                accept_stacks[i] = stk
            }
            let mutable stks: [[string]] = nil
            let mutable values = ([[int64; 2]])::with_length(accept_stacks.length() + 1)
            for s in p.sample {
                let mutable have: [string] = nil
                for loc in s.location {
                    for line in loc.line {
                        have = have.appending(line.function.name)
                    }
                }
                stks = stks.appending(have)
                let mutable found = false
                for (i, stk) in accept_stacks {
                    if slices::equal(have, stk) {
                        values[i][0] += s.value[0]
                        values[i][1] += s.value[1]
                        found = true
                        break
                    }
                }
                if not found {
                    values[values.length() - 1][0] += s.value[0]
                    values[values.length() - 1][1] += s.value[1]
                }
            }
            profile_growth = ([int64])::with_length(accept_stacks.length() + 1)
            profile_growth[profile_growth.length() - 1] = values[values.length() - 1][1]
            for (i, stk) in accept_stacks {
                n += values[i][0]
                value += values[i][1]
                profile_growth[i] = values[i][1]
                t.logf("stack %v has samples totaling n=%d value=%d", stk, values[i][0], values[i][1])
            }
            if n == 0 and value == 0 {
                t.logf("profile:\n%s", p)
                for have in stks {
                    t.logf("have stack %v", have)
                }
                for stk in accept_stacks {
                    t.errorf("want stack %v", stk)
                }
            }
            return (metric_growth, profile_growth, n, value, function() {
                t.logf("profile:\n%s", p)
            })
        }
    }
    let name = t.name()
    t.run("runtime.lock", function(mutable t: &testing::T) {
        defer debug::set_gc_percent(debug::set_gc_percent(-1))
        let mutable mus = ([runtime::Mutex])::with_length(200)
        let mutable need_contention = atomic::Int64 {}
        let base_delay = 100 * time::MICROSECOND
        let fast_delay_micros = base_delay.microseconds()
        let slow_delay_micros = base_delay.microseconds() * 4
        const FAST_ROLE = 0
        const SLOW_ROLE = 1
        const WORKER_COUNT = 2
        if runtime::gomaxprocs(0) < WORKER_COUNT {
            t.skipf("contention on runtime-internal locks requires GOMAXPROCS >= %d", WORKER_COUNT)
        }
        let mutable min_ticks = ([[int64]])::with_length(WORKER_COUNT)
        let mutable max_ticks = ([[int64]])::with_length(WORKER_COUNT)
        for i in 0..<min_ticks.length() {
            min_ticks[i] = ([int64])::with_length(mus.length())
            max_ticks[i] = ([int64])::with_length(mus.length())
        }
        let mutable id = atomic::Int32 {}
        let fn = function() -> boolean {
            let n = need_contention.load() as integer
            if n < 0 {
                return false
            }
            let mu = &mus[n]
            let id = id.add(1) as integer
            let role = (id + n) % WORKER_COUNT
            let mutable marker = fast_marker_frame
            let mutable delay_micros = fast_delay_micros
            if role == SLOW_ROLE {
                (marker, delay_micros) = (slow_marker_frame, slow_delay_micros)
            }
            marker(function() {
                let t0 = runtime::cputicks()
                runtime::lock(mu)
                max_ticks[role][n] = runtime::cputicks() - t0
                min_ticks[role][n] = 0
                while need_contention.load() as integer == n {
                    if runtime::mutex_contended(mu) {
                        let t1 = runtime::cputicks()
                        {
                            let start = runtime::nanotime()
                            while (runtime::nanotime() - start) / 1000 < delay_micros {
                                runtime::usleep((1 + delay_micros / 8) as uint32)
                            }
                        }
                        min_ticks[role][n] = runtime::cputicks() - t1
                        break
                    }
                    runtime::usleep((1 + delay_micros / 8) as uint32)
                }
                runtime::unlock(mu)
                need_contention.store((n - 1) as int64)
            })
            return true
        }
        let mutable stks = ([[string]])::with_length(2)
        for i in 0..<stks.length() {
            let mutable marker = "runtime_test.fast_marker_frame"
            if i == SLOW_ROLE {
                marker = "runtime_test.slow_marker_frame"
            }
            stks[i] = [
                "runtime.unlock", "runtime_test." + name + ".func4.1.1", marker,
                "runtime_test." + name + ".func4.1", "runtime_test.(*ContentionWorker).run"
            ]
        }
        t.run("sample-1", function(mutable t: &testing::T) {
            let old = runtime::set_mutex_profile_fraction(1)
            defer runtime::set_mutex_profile_fraction(old)
            need_contention.store((mus.length() - 1) as int64)
            let (metric_growth, profile_growth, n, _, explain) = testcase(true, stks, WORKER_COUNT, fn)(t)
            defer function() {
                if t.failed() {
                    explain()
                }
            }()
            t.run("metric", function(mutable t: &testing::T) {
                testenv::skip_flaky(t, 64253)
                {
                    let have = metric_growth
                    let want = base_delay.seconds() * (mus.length() as float)
                    if have < want {
                        t.errorf("runtime/metrics reported less than the known minimum contention duration (%fs < %fs)", have, want)
                    }
                }
            })
            {
                let have = n
                let want = mus.length() as int64
                if have != want {
                    t.errorf("mutex profile reported contention count different from the known true count (%d != %d)", have, want)
                }
            }
            let mutable slow_min_ticks: int64 = 0
            let mutable fast_min_ticks: int64 = 0
            for (role, ticks) in min_ticks {
                for delta in ticks {
                    if role == SLOW_ROLE {
                        slow_min_ticks += delta
                    } else {
                        fast_min_ticks += delta
                    }
                }
            }
            let mutable slow_max_ticks: int64 = 0
            let mutable fast_max_ticks: int64 = 0
            for (role, ticks) in max_ticks {
                for delta in ticks {
                    if role == SLOW_ROLE {
                        slow_max_ticks += delta
                    } else {
                        fast_max_ticks += delta
                    }
                }
            }
            let cpu_g_hz = (runtime::cycles_per_second() as float) / 1e9
            for set in (([struct { name: string, prof_time: int64, min_time: int64, max_time: int64 }]) { struct { name: string, prof_time: int64, min_time: int64, max_time: int64 } {
                name: "slow",
                prof_time: profile_growth[SLOW_ROLE],
                min_time: ((slow_min_ticks as float) / cpu_g_hz) as int64,
                max_time: ((fast_max_ticks as float) / cpu_g_hz) as int64,
            }, struct { name: string, prof_time: int64, min_time: int64, max_time: int64 } {
                name: "fast",
                prof_time: profile_growth[FAST_ROLE],
                min_time: ((fast_min_ticks as float) / cpu_g_hz) as int64,
                max_time: ((slow_max_ticks as float) / cpu_g_hz) as int64,
            } }) {
                t.logf("profile's view of delays due to %q critical section:                 %dns", set.name, set.prof_time)
                t.logf("test's view of known-contended time within %q critical section:      %dns", set.name, set.min_time)
                t.logf("test's view of lock duration before critical sections other than %q: %dns", set.name, set.max_time)
                if set.prof_time < set.min_time {
                    t.errorf("profile undercounted %q critical section", set.name)
                }
                if set.prof_time > set.max_time {
                    t.errorf("profile overcounted %q critical section", set.name)
                }
            }
            let mutable total_profile_growth: float = 0.0
            for growth in profile_growth {
                total_profile_growth += (growth as float) * time::NANOSECOND.seconds()
            }
            const SLOP = 1.5
            t.run("compare timers", function(mutable t: &testing::T) {
                testenv::skip_flaky(t, 64253)
                if total_profile_growth > SLOP * metric_growth or metric_growth > SLOP * total_profile_growth {
                    t.errorf("views differ by more than %fx", SLOP)
                }
            })
        })
        t.run("sample-2", function(mutable t: &testing::T) {
            testenv::skip_flaky(t, 64253)
            let old = runtime::set_mutex_profile_fraction(2)
            defer runtime::set_mutex_profile_fraction(old)
            need_contention.store((mus.length() - 1) as int64)
            let (metric_growth, profile_growth, n, _, explain) = testcase(true, stks, WORKER_COUNT, fn)(t)
            defer function() {
                if t.failed() {
                    explain()
                }
            }()
            // With 100 trials and profile fraction of 2, we expect to capture
            // 50 samples. Allow the test to pass if we get at least 20 samples;
            // the CDF of the binomial distribution says there's less than a
            // 1e-9 chance of that, which is an acceptably low flakiness rate.
            const SAMPLING_SLOP = 2.5
            {
                let have = metric_growth
                let want = base_delay.seconds() * (mus.length() as float)
                if SAMPLING_SLOP * have < want {
                    t.errorf("runtime/metrics reported less than the known minimum contention duration (%f * %fs < %fs)", SAMPLING_SLOP, have, want)
                }
            }
            {
                let have = n
                let want = mus.length() as int64
                if have as float > (want as float) * SAMPLING_SLOP or want as float > (have as float) * SAMPLING_SLOP {
                    t.errorf("mutex profile reported contention count too different from the expected count (%d far from %d)", have, want)
                }
            }
            let mutable total_profile_growth: float = 0.0
            for growth in profile_growth {
                total_profile_growth += (growth as float) * time::NANOSECOND.seconds()
            }
            const TIMER_SLOP = 1.5 * SAMPLING_SLOP
            if total_profile_growth > TIMER_SLOP * metric_growth or metric_growth > TIMER_SLOP * total_profile_growth {
                t.errorf("views differ by more than %fx", TIMER_SLOP)
            }
        })
    })
    t.run("runtime.semrelease", function(mutable t: &testing::T) {
        testenv::skip_flaky(t, 64253)
        let old = runtime::set_mutex_profile_fraction(1)
        defer runtime::set_mutex_profile_fraction(old)
        const WORKERS = 3
        if runtime::gomaxprocs(0) < WORKERS {
            t.skipf("creating and observing contention on runtime-internal semaphores requires GOMAXPROCS >= %d", WORKERS)
        }
        let mutable sem: uint32 = 1
        let mutable tries = atomic::Int32 {}
        tries.store(10_000_000)
        let mutable saw_contention = atomic::Int32 {}
        let need: int32 = 1
        let fn = function() -> boolean {
            if saw_contention.load() >= need {
                return false
            }
            if tries.add(-1) < 0 {
                return false
            }
            runtime::semacquire(&sem)
            runtime::semrelease1(&sem, false, 0)
            if runtime::mutex_contended(runtime::sem_root_lock(&sem)) {
                saw_contention.add(1)
            }
            return true
        }
        let stks: [[string]] = [["runtime.unlock", "runtime.semrelease1", "runtime_test.test_runtime_lock_metrics_and_profile.func5.1", "runtime_test.(*ContentionWorker).run"], [
            "runtime.unlock", "runtime.semacquire1", "runtime.semacquire",
            "runtime_test.test_runtime_lock_metrics_and_profile.func5.1",
            "runtime_test.(*ContentionWorker).run"
        ]]
        testcase(false, stks, WORKERS, fn)(t)
        {
            let remaining = tries.load()
            if remaining >= 0 {
                t.logf("finished test early (%d tries remaining)", remaining)
            }
        }
    })
}

function slow_marker_frame(fn: () -> unit) {
    fn()
}

function fast_marker_frame(fn: () -> unit) {
    fn()
}

// ContentionWorker provides cleaner call stacks for lock contention profile tests
struct ContentionWorker {
    before: () -> unit,
    fn: () -> boolean,
    after: () -> unit,
}

function (w: &ContentionWorker).run() {
    defer w.after()
    w.before()
    while w.fn() {
    }
}

export function test_cpu_stats(mutable t: &testing::T) {
    runtime::gc()
    runtime::gc()
    runtime::gc()
    let oldmaxprocs = runtime::gomaxprocs(10)
    time::sleep(time::MILLISECOND)
    runtime::gomaxprocs(oldmaxprocs)
    let stats = runtime::read_cpu_stats()
    let gc_total = stats.gc_assist_time + stats.gc_dedicated_time + stats.gc_idle_time + stats.gc_pause_time
    if gc_total != stats.gc_total_time {
        t.errorf("manually computed total does not match GCTotalTime: %d cpu-ns vs. %d cpu-ns", gc_total, stats.gc_total_time)
    }
    let scav_total = stats.scavenge_assist_time + stats.scavenge_bg_time
    if scav_total != stats.scavenge_total_time {
        t.errorf("manually computed total does not match ScavengeTotalTime: %d cpu-ns vs. %d cpu-ns", scav_total, stats.scavenge_total_time)
    }
    let total = gc_total + scav_total + stats.idle_time + stats.user_time
    if total != stats.total_time {
        t.errorf("manually computed overall total does not match TotalTime: %d cpu-ns vs. %d cpu-ns", total, stats.total_time)
    }
    if total == 0 {
        t.error("total time is zero")
    }
    if gc_total == 0 {
        t.error("GC total time is zero")
    }
    if stats.idle_time == 0 {
        t.error("idle time is zero")
    }
}

export function test_metric_heap_unused_large_object_overflow(mutable t: &testing::T) {
    let done = Channel<struct {}>::new()
    let mutable wg = sync::WaitGroup {}
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        loop {
            for _ in 0..<10 {
                abi::escape(([byte])::with_length(1 << 20))
            }
            runtime::gc()
            wait race {
                done.receive() => {
                    return
                }
                _ => {
                }
            }
        }
    }() }
    let s: [metrics::Sample] = [metrics::Sample { name: "/memory/classes/heap/unused:bytes" }]
    for _ in 0..<1000 {
        metrics::read(s)
        if s[0].value.uint64() > 1 << 40 {
            t.errorf("overflow")
            break
        }
    }
    done.send(struct {})
    wg.wait()
}

export function test_read_metrics_cleanups(mutable t: &testing::T) {
    runtime::gc()
    runtime::block_until_empty_cleanup_queue((1 * time::SECOND) as int64)
    let mutable before: [metrics::Sample; 2] = ([metrics::Sample; 2])::zero()
    before[0].name = "/gc/cleanups/queued:cleanups"
    before[1].name = "/gc/cleanups/executed:cleanups"
    let after = before
    metrics::read(before[..])
    const N = 10
    {
        let mutable i = 0
        while i < N {
            runtime::add_cleanup(&(&integer)::zero(), function(_: struct {}) {
            }, struct {})
            i += 1
        }
    }
    runtime::gc()
    runtime::block_until_empty_cleanup_queue((1 * time::SECOND) as int64)
    metrics::read(after[..])
    {
        let v0 = before[0].value.uint64()
        let v1 = after[0].value.uint64()
        if v0 + N != v1 {
            t.errorf("expected %s difference to be exactly %d, got %d -> %d", before[0].name, N, v0, v1)
        }
    }
    {
        let v0 = before[1].value.uint64()
        let v1 = after[1].value.uint64()
        if v0 + N != v1 {
            t.errorf("expected %s difference to be exactly %d, got %d -> %d", before[1].name, N, v0, v1)
        }
    }
}

export function test_read_metrics_finalizers(mutable t: &testing::T) {
    runtime::gc()
    runtime::block_until_empty_finalizer_queue((1 * time::SECOND) as int64)
    let mutable before: [metrics::Sample; 2] = ([metrics::Sample; 2])::zero()
    before[0].name = "/gc/finalizers/queued:finalizers"
    before[1].name = "/gc/finalizers/executed:finalizers"
    let after = before
    metrics::read(before[..])
    const N = 10
    {
        let mutable i = 0
        while i < N {
            runtime::set_finalizer(&(&integer)::zero(), function(_: &&integer) {
            })
            i += 1
        }
    }
    runtime::gc()
    runtime::gc()
    runtime::block_until_empty_finalizer_queue((1 * time::SECOND) as int64)
    metrics::read(after[..])
    {
        let v0 = before[0].value.uint64()
        let v1 = after[0].value.uint64()
        if v0 + N != v1 {
            t.errorf("expected %s difference to be exactly %d, got %d -> %d", before[0].name, N, v0, v1)
        }
    }
    {
        let v0 = before[1].value.uint64()
        let v1 = after[1].value.uint64()
        if v0 + N != v1 {
            t.errorf("expected %s difference to be exactly %d, got %d -> %d", before[1].name, N, v0, v1)
        }
    }
}

export function test_read_metrics_sched(mutable t: &testing::T) {
    let output = run_test_prog(t, "testprog", "SchedMetrics")
    let want = "OK\n"
    if output != want {
        t.fatalf("output:\n%s\n\nwanted:\n%s", output, want)
    }
}
