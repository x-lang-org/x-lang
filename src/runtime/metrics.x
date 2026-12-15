// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/metrics.x
module runtime

import internal.godebugs
import internal.runtime.atomic
import internal.runtime.gc as gc_pkg
import unsafe

//x:linkname metrics_sema runtime.metricsSema
// metrics is a map of runtime/metrics keys to data used by the runtime
// to sample each metric's value. metricsInit indicates it has been
// initialized.
// These fields are protected by metricsSema which should be
// locked/unlocked with metricsLock() / metricsUnlock().
let mutable metrics_sema: uint32 = 1

//x:linkname metrics_init runtime.metricsInit
let mutable metrics_init: boolean

let mutable metrics: {string: MetricData}

//x:linkname size_class_buckets runtime.sizeClassBuckets
let mutable size_class_buckets: [float]

//x:linkname time_hist_buckets runtime.timeHistBuckets
let mutable time_hist_buckets: [float]

struct MetricData {
    deps: StatDepSet,
    compute: (&StatAggregate, &MetricValue) -> unit,
}

//x:linkname metrics_lock runtime.metricsLock
function metrics_lock() {
    semacquire1(&metrics_sema, true, 0, 0, WAIT_REASON_SEMACQUIRE)
    if RACEENABLED_inner {
        raceacquire((&metrics_sema) as unsafe::Pointer)
    }
}

//x:linkname metrics_unlock runtime.metricsUnlock
function metrics_unlock() {
    if RACEENABLED_inner {
        racerelease((&metrics_sema) as unsafe::Pointer)
    }
    semrelease(&metrics_sema)
}

//x:linkname init_metrics runtime.initMetrics
// init_metrics initializes the metrics map if it hasn't been yet.
// metricsSema must be held.
function init_metrics() {
    if metrics_init {
        return
    }
    size_class_buckets = ([float])::with_length_and_capacity(gc_pkg::NUM_SIZE_CLASSES, gc_pkg::NUM_SIZE_CLASSES + 1)
    size_class_buckets[0] = 1
    {
        let mutable i = 1
        while i < gc_pkg::NUM_SIZE_CLASSES {
            size_class_buckets[i] = (gc_pkg::size_class_to_size[i] + 1) as float
            i += 1
        }
    }
    size_class_buckets = size_class_buckets.appending(float64_inf())
    time_hist_buckets = time_histogram_metrics_buckets_inner()
    metrics = {
        "/cgo/go-to-c-calls:calls": MetricData { compute: function(_: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = num_cgo_call() as uint64
        } },
        "/cpu/classes/gc/mark/assist:cpu-seconds": MetricData { deps: make_stat_dep_set(CPU_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_FLOAT64
            out.scalar = float64bits(ns_to_sec(in.cpu_stats.cpu_stats.gc_assist_time))
        } },
        "/cpu/classes/gc/mark/dedicated:cpu-seconds": MetricData { deps: make_stat_dep_set(CPU_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_FLOAT64
            out.scalar = float64bits(ns_to_sec(in.cpu_stats.cpu_stats.gc_dedicated_time))
        } },
        "/cpu/classes/gc/mark/idle:cpu-seconds": MetricData { deps: make_stat_dep_set(CPU_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_FLOAT64
            out.scalar = float64bits(ns_to_sec(in.cpu_stats.cpu_stats.gc_idle_time))
        } },
        "/cpu/classes/gc/pause:cpu-seconds": MetricData { deps: make_stat_dep_set(CPU_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_FLOAT64
            out.scalar = float64bits(ns_to_sec(in.cpu_stats.cpu_stats.gc_pause_time))
        } },
        "/cpu/classes/gc/total:cpu-seconds": MetricData { deps: make_stat_dep_set(CPU_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_FLOAT64
            out.scalar = float64bits(ns_to_sec(in.cpu_stats.cpu_stats.gc_total_time))
        } },
        "/cpu/classes/idle:cpu-seconds": MetricData { deps: make_stat_dep_set(CPU_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_FLOAT64
            out.scalar = float64bits(ns_to_sec(in.cpu_stats.cpu_stats.idle_time))
        } },
        "/cpu/classes/scavenge/assist:cpu-seconds": MetricData { deps: make_stat_dep_set(CPU_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_FLOAT64
            out.scalar = float64bits(ns_to_sec(in.cpu_stats.cpu_stats.scavenge_assist_time))
        } },
        "/cpu/classes/scavenge/background:cpu-seconds": MetricData { deps: make_stat_dep_set(CPU_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_FLOAT64
            out.scalar = float64bits(ns_to_sec(in.cpu_stats.cpu_stats.scavenge_bg_time))
        } },
        "/cpu/classes/scavenge/total:cpu-seconds": MetricData { deps: make_stat_dep_set(CPU_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_FLOAT64
            out.scalar = float64bits(ns_to_sec(in.cpu_stats.cpu_stats.scavenge_total_time))
        } },
        "/cpu/classes/total:cpu-seconds": MetricData { deps: make_stat_dep_set(CPU_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_FLOAT64
            out.scalar = float64bits(ns_to_sec(in.cpu_stats.cpu_stats.total_time))
        } },
        "/cpu/classes/user:cpu-seconds": MetricData { deps: make_stat_dep_set(CPU_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_FLOAT64
            out.scalar = float64bits(ns_to_sec(in.cpu_stats.cpu_stats.user_time))
        } },
        "/gc/cleanups/executed:cleanups": MetricData { deps: make_stat_dep_set(FINAL_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.final_stats.cleanups_executed
        } },
        "/gc/cleanups/queued:cleanups": MetricData { deps: make_stat_dep_set(FINAL_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.final_stats.cleanups_queued
        } },
        "/gc/cycles/automatic:gc-cycles": MetricData { deps: make_stat_dep_set(SYS_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.sys_stats.gc_cycles_done - in.sys_stats.gc_cycles_forced
        } },
        "/gc/cycles/forced:gc-cycles": MetricData { deps: make_stat_dep_set(SYS_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.sys_stats.gc_cycles_forced
        } },
        "/gc/cycles/total:gc-cycles": MetricData { deps: make_stat_dep_set(SYS_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.sys_stats.gc_cycles_done
        } },
        "/gc/finalizers/executed:finalizers": MetricData { deps: make_stat_dep_set(FINAL_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.final_stats.finalizers_executed
        } },
        "/gc/finalizers/queued:finalizers": MetricData { deps: make_stat_dep_set(FINAL_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.final_stats.finalizers_queued
        } },
        "/gc/scan/globals:bytes": MetricData { deps: make_stat_dep_set(GC_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.gc_stats.globals_scan
        } },
        "/gc/scan/heap:bytes": MetricData { deps: make_stat_dep_set(GC_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.gc_stats.heap_scan
        } },
        "/gc/scan/stack:bytes": MetricData { deps: make_stat_dep_set(GC_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.gc_stats.stack_scan
        } },
        "/gc/scan/total:bytes": MetricData { deps: make_stat_dep_set(GC_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.gc_stats.total_scan
        } },
        "/gc/heap/allocs-by-size:bytes": MetricData { deps: make_stat_dep_set(HEAP_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            let mutable hist = out.float64_hist_or_init(size_class_buckets)
            hist.counts[hist.counts.length() - 1] = in.heap_stats.heap_stats_delta.large_alloc_count
            for (i, count) in in.heap_stats.heap_stats_delta.small_alloc_count[1..] {
                hist.counts[i] = count
            }
        } },
        "/gc/heap/allocs:bytes": MetricData { deps: make_stat_dep_set(HEAP_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.heap_stats.total_allocated
        } },
        "/gc/heap/allocs:objects": MetricData { deps: make_stat_dep_set(HEAP_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.heap_stats.total_allocs
        } },
        "/gc/heap/frees-by-size:bytes": MetricData { deps: make_stat_dep_set(HEAP_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            let mutable hist = out.float64_hist_or_init(size_class_buckets)
            hist.counts[hist.counts.length() - 1] = in.heap_stats.heap_stats_delta.large_free_count
            for (i, count) in in.heap_stats.heap_stats_delta.small_free_count[1..] {
                hist.counts[i] = count
            }
        } },
        "/gc/heap/frees:bytes": MetricData { deps: make_stat_dep_set(HEAP_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.heap_stats.total_freed
        } },
        "/gc/heap/frees:objects": MetricData { deps: make_stat_dep_set(HEAP_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.heap_stats.total_frees
        } },
        "/gc/heap/goal:bytes": MetricData { deps: make_stat_dep_set(SYS_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.sys_stats.heap_goal
        } },
        "/gc/gomemlimit:bytes": MetricData { compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = gc_controller.memory_limit.load() as uint64
        } },
        "/gc/gogc:percent": MetricData { compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = gc_controller.gc_percent.load() as uint64
        } },
        "/gc/heap/live:bytes": MetricData { deps: make_stat_dep_set(HEAP_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = gc_controller.heap_marked
        } },
        "/gc/heap/objects:objects": MetricData { deps: make_stat_dep_set(HEAP_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.heap_stats.num_objects
        } },
        "/gc/heap/tiny/allocs:objects": MetricData { deps: make_stat_dep_set(HEAP_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.heap_stats.heap_stats_delta.tiny_alloc_count
        } },
        "/gc/limiter/last-enabled:gc-cycle": MetricData { compute: function(_: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = gc_cpu_limiter.last_enabled_cycle.load() as uint64
        } },
        "/gc/pauses:seconds": MetricData { compute: function(_: &StatAggregate, out: &MetricValue) {
            sched.stw_total_time_gc.write(out)
        } },
        "/gc/stack/starting-size:bytes": MetricData { compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = starting_stack_size as uint64
        } },
        "/memory/classes/heap/free:bytes": MetricData { deps: make_stat_dep_set(HEAP_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = (in.heap_stats.heap_stats_delta.committed - in.heap_stats.heap_stats_delta.in_heap - in.heap_stats.heap_stats_delta.in_stacks - in.heap_stats.heap_stats_delta.in_work_bufs) as uint64
        } },
        "/memory/classes/heap/objects:bytes": MetricData { deps: make_stat_dep_set(HEAP_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.heap_stats.in_objects
        } },
        "/memory/classes/heap/released:bytes": MetricData { deps: make_stat_dep_set(HEAP_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.heap_stats.heap_stats_delta.released as uint64
        } },
        "/memory/classes/heap/stacks:bytes": MetricData { deps: make_stat_dep_set(HEAP_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.heap_stats.heap_stats_delta.in_stacks as uint64
        } },
        "/memory/classes/heap/unused:bytes": MetricData { deps: make_stat_dep_set(HEAP_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = (in.heap_stats.heap_stats_delta.in_heap as uint64) - in.heap_stats.in_objects
        } },
        "/memory/classes/metadata/mcache/free:bytes": MetricData { deps: make_stat_dep_set(SYS_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.sys_stats.m_cache_sys - in.sys_stats.m_cache_in_use
        } },
        "/memory/classes/metadata/mcache/inuse:bytes": MetricData { deps: make_stat_dep_set(SYS_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.sys_stats.m_cache_in_use
        } },
        "/memory/classes/metadata/mspan/free:bytes": MetricData { deps: make_stat_dep_set(SYS_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.sys_stats.m_span_sys - in.sys_stats.m_span_in_use
        } },
        "/memory/classes/metadata/mspan/inuse:bytes": MetricData { deps: make_stat_dep_set(SYS_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.sys_stats.m_span_in_use
        } },
        "/memory/classes/metadata/other:bytes": MetricData { deps: make_stat_dep_set(HEAP_STATS_DEP, SYS_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = (in.heap_stats.heap_stats_delta.in_work_bufs as uint64) + in.sys_stats.gc_misc_sys
        } },
        "/memory/classes/os-stacks:bytes": MetricData { deps: make_stat_dep_set(SYS_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.sys_stats.stacks_sys
        } },
        "/memory/classes/other:bytes": MetricData { deps: make_stat_dep_set(SYS_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.sys_stats.other_sys
        } },
        "/memory/classes/profiling/buckets:bytes": MetricData { deps: make_stat_dep_set(SYS_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.sys_stats.buck_hash_sys
        } },
        "/memory/classes/total:bytes": MetricData { deps: make_stat_dep_set(HEAP_STATS_DEP, SYS_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = ((in.heap_stats.heap_stats_delta.committed + in.heap_stats.heap_stats_delta.released) as uint64) + in.sys_stats.stacks_sys + in.sys_stats.m_span_sys + in.sys_stats.m_cache_sys + in.sys_stats.buck_hash_sys + in.sys_stats.gc_misc_sys + in.sys_stats.other_sys
        } },
        "/sched/gomaxprocs:threads": MetricData { compute: function(_: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = gomaxprocs_inner as uint64
        } },
        "/sched/goroutines:goroutines": MetricData { deps: make_stat_dep_set(SCHED_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.sched_stats.g_total
        } },
        "/sched/goroutines/not-in-go:goroutines": MetricData { deps: make_stat_dep_set(SCHED_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.sched_stats.g_non_go
        } },
        "/sched/goroutines/running:goroutines": MetricData { deps: make_stat_dep_set(SCHED_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.sched_stats.g_running
        } },
        "/sched/goroutines/runnable:goroutines": MetricData { deps: make_stat_dep_set(SCHED_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.sched_stats.g_runnable
        } },
        "/sched/goroutines/waiting:goroutines": MetricData { deps: make_stat_dep_set(SCHED_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.sched_stats.g_waiting
        } },
        "/sched/goroutines-created:goroutines": MetricData { deps: make_stat_dep_set(SCHED_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.sched_stats.g_created
        } },
        "/sched/latencies:seconds": MetricData { compute: function(_: &StatAggregate, out: &MetricValue) {
            sched.time_to_run.write(out)
        } },
        "/sched/pauses/stopping/gc:seconds": MetricData { compute: function(_: &StatAggregate, out: &MetricValue) {
            sched.stw_stopping_time_gc.write(out)
        } },
        "/sched/pauses/stopping/other:seconds": MetricData { compute: function(_: &StatAggregate, out: &MetricValue) {
            sched.stw_stopping_time_other.write(out)
        } },
        "/sched/pauses/total/gc:seconds": MetricData { compute: function(_: &StatAggregate, out: &MetricValue) {
            sched.stw_total_time_gc.write(out)
        } },
        "/sched/pauses/total/other:seconds": MetricData { compute: function(_: &StatAggregate, out: &MetricValue) {
            sched.stw_total_time_other.write(out)
        } },
        "/sched/threads/total:threads": MetricData { deps: make_stat_dep_set(SCHED_STATS_DEP), compute: function(in: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_UINT64
            out.scalar = in.sched_stats.threads
        } },
        "/sync/mutex/wait/total:seconds": MetricData { compute: function(_: &StatAggregate, mutable out: &MetricValue) {
            out.kind = METRIC_KIND_FLOAT64
            out.scalar = float64bits(ns_to_sec(total_mutex_wait_time_nanos()))
        } },
    }
    for info in godebugs::all {
        if not info.opaque {
            metrics["/godebug/non-default-behavior/" + info.name + ":events"] = MetricData { compute: compute0 }
        }
    }
    metrics_init = true
}

function compute0(_: &StatAggregate, mutable out: &MetricValue) {
    out.kind = METRIC_KIND_UINT64
    out.scalar = 0
}

type MetricReader = () -> uint64

function (f: MetricReader).compute(_: &StatAggregate, mutable out: &MetricValue) {
    out.kind = METRIC_KIND_UINT64
    out.scalar = f()
}

//x:linkname godebug_register_metric internal/godebug.registerMetric
function godebug_register_metric(name: string, read: () -> uint64) {
    metrics_lock()
    init_metrics()
    let (mutable d, ok) = metrics[name]
    if not ok {
        throw("runtime: unexpected metric registration for " + name)
    }
    d.compute = (read as MetricReader).compute
    metrics[name] = d
    metrics_unlock()
}

// StatDep is a dependency on a group of statistics
// that a metric might have.
type StatDep = uint

const HEAP_STATS_DEP: StatDep = 0

const SYS_STATS_DEP: StatDep = 1

const CPU_STATS_DEP: StatDep = 2

const GC_STATS_DEP: StatDep = 3

const FINAL_STATS_DEP: StatDep = 4

const SCHED_STATS_DEP: StatDep = 5

const NUM_STATS_DEPS: StatDep = 6

// StatDepSet represents a set of statDeps.
// Under the hood, it's a bitmap.
type StatDepSet = [uint64; 1]

//x:linkname make_stat_dep_set runtime.makeStatDepSet
// make_stat_dep_set creates a new statDepSet from a list of statDeps.
function make_stat_dep_set(deps: [StatDep]...) -> StatDepSet {
    let mutable s: StatDepSet = StatDepSet::zero()
    for d in deps {
        s[d / 64] |= 1 << (d % 64)
    }
    return s
}

// StatDepSet.difference returns set difference of s from b as a new set.
function (s: StatDepSet).difference(b: StatDepSet) -> StatDepSet {
    let mutable c: StatDepSet = StatDepSet::zero()
    for i in 0..<s.length() {
        c[i] = s[i] & ~b[i]
    }
    return c
}

// StatDepSet.union returns the union of the two sets as a new set.
function (s: StatDepSet).union(b: StatDepSet) -> StatDepSet {
    let mutable c: StatDepSet = StatDepSet::zero()
    for i in 0..<s.length() {
        c[i] = s[i] | b[i]
    }
    return c
}

// StatDepSet.empty returns true if there are no dependencies in the set.
function (s: &StatDepSet).empty() -> boolean {
    for c in s {
        if c != 0 {
            return false
        }
    }
    return true
}

// StatDepSet.has returns true if the set contains a given statDep.
function (s: &StatDepSet).has(d: StatDep) -> boolean {
    return s[d / 64] & (1 << (d % 64)) != 0
}

// HeapStatsAggregate represents memory stats obtained from the
// runtime. This set of stats is grouped together because they
// depend on each other in some way to make sense of the runtime's
// current heap memory use. They're also sharded across Ps, so it
// makes sense to grab them all at once.
struct HeapStatsAggregate {
    heap_stats_delta: HeapStatsDelta,
    in_objects: uint64,
    num_objects: uint64,
    total_allocated: uint64,
    total_freed: uint64,
    total_allocs: uint64,
    total_frees: uint64,
}

function (self_recv: &HeapStatsAggregate).merge(b: &HeapStatsDelta) {
    self_recv.heap_stats_delta.merge(b)
}

// HeapStatsAggregate.compute populates the heapStatsAggregate with values from the runtime.
function (mutable a: &HeapStatsAggregate).compute() {
    memstats.heap_stats.read(&a.heap_stats_delta)
    a.total_allocs = a.heap_stats_delta.large_alloc_count
    a.total_frees = a.heap_stats_delta.large_free_count
    a.total_allocated = a.heap_stats_delta.large_alloc
    a.total_freed = a.heap_stats_delta.large_free
    for i in 0..<a.heap_stats_delta.small_alloc_count.length() {
        let na = a.heap_stats_delta.small_alloc_count[i]
        let nf = a.heap_stats_delta.small_free_count[i]
        a.total_allocs += na
        a.total_frees += nf
        a.total_allocated += na * (gc_pkg::size_class_to_size[i] as uint64)
        a.total_freed += nf * (gc_pkg::size_class_to_size[i] as uint64)
    }
    a.in_objects = a.total_allocated - a.total_freed
    a.num_objects = a.total_allocs - a.total_frees
}

// SysStatsAggregate represents system memory stats obtained
// from the runtime. This set of stats is grouped together because
// they're all relatively cheap to acquire and generally independent
// of one another and other runtime memory stats. The fact that they
// may be acquired at different times, especially with respect to
// heapStatsAggregate, means there could be some skew, but because of
// these stats are independent, there's no real consistency issue here.
struct SysStatsAggregate {
    stacks_sys: uint64,
    m_span_sys: uint64,
    m_span_in_use: uint64,
    m_cache_sys: uint64,
    m_cache_in_use: uint64,
    buck_hash_sys: uint64,
    gc_misc_sys: uint64,
    other_sys: uint64,
    heap_goal: uint64,
    gc_cycles_done: uint64,
    gc_cycles_forced: uint64,
}

// SysStatsAggregate.compute populates the sysStatsAggregate with values from the runtime.
function (mutable a: &SysStatsAggregate).compute() {
    a.stacks_sys = memstats.stacks_sys.load()
    a.buck_hash_sys = memstats.buckhash_sys.load()
    a.gc_misc_sys = memstats.gc_misc_sys.load()
    a.other_sys = memstats.other_sys.load()
    a.heap_goal = gc_controller.heap_goal()
    a.gc_cycles_done = memstats.numgc as uint64
    a.gc_cycles_forced = memstats.numforcedgc as uint64
    systemstack(function() {
        lock_inner(&mheap_.lock)
        a.m_span_sys = memstats.mspan_sys.load()
        a.m_span_in_use = mheap_.spanalloc.inuse as uint64
        a.m_cache_sys = memstats.mcache_sys.load()
        a.m_cache_in_use = mheap_.cachealloc.inuse as uint64
        unlock_inner(&mheap_.lock)
    })
}

// CpuStatsAggregate represents CPU stats obtained from the runtime
// acquired together to avoid skew and inconsistencies.
struct CpuStatsAggregate {
    export cpu_stats: CpuStats,
}

function (self_recv: &CpuStatsAggregate).accumulate(now: int64, gc_mark_phase: boolean) {
    self_recv.cpu_stats.accumulate(now, gc_mark_phase)
}

function (self_recv: &CpuStatsAggregate).accumulate_gc_pause_time(dt: int64, max_procs: int32) {
    self_recv.cpu_stats.accumulate_gc_pause_time(dt, max_procs)
}

// CpuStatsAggregate.compute populates the cpuStatsAggregate with values from the runtime.
function (mutable a: &CpuStatsAggregate).compute() {
    a.cpu_stats = work.cpu_stats
}

// GcStatsAggregate represents various GC stats obtained from the runtime
// acquired together to avoid skew and inconsistencies.
struct GcStatsAggregate {
    heap_scan: uint64,
    stack_scan: uint64,
    globals_scan: uint64,
    total_scan: uint64,
}

// GcStatsAggregate.compute populates the gcStatsAggregate with values from the runtime.
function (mutable a: &GcStatsAggregate).compute() {
    a.heap_scan = gc_controller.heap_scan.load()
    a.stack_scan = gc_controller.last_stack_scan.load()
    a.globals_scan = gc_controller.globals_scan.load()
    a.total_scan = a.heap_scan + a.stack_scan + a.globals_scan
}

// FinalStatsAggregate represents various finalizer/cleanup stats obtained
// from the runtime acquired together to avoid skew and inconsistencies.
struct FinalStatsAggregate {
    finalizers_queued: uint64,
    finalizers_executed: uint64,
    cleanups_queued: uint64,
    cleanups_executed: uint64,
}

// FinalStatsAggregate.compute populates the finalStatsAggregate with values from the runtime.
function (mutable a: &FinalStatsAggregate).compute() {
    (a.finalizers_queued, a.finalizers_executed) = fin_read_queue_stats()
    (a.cleanups_queued, a.cleanups_executed) = gc_cleanups.read_queue_stats()
}

// SchedStatsAggregate contains stats about the scheduler, including
// an approximate count of tasks in each state.
struct SchedStatsAggregate {
    g_total: uint64,
    g_running: uint64,
    g_runnable: uint64,
    g_non_go: uint64,
    g_waiting: uint64,
    g_created: uint64,
    threads: uint64,
}

// SchedStatsAggregate.compute populates the schedStatsAggregate with values from the runtime.
function (mutable a: &SchedStatsAggregate).compute() {
    lock_inner(&sched.lock)
    a.threads = (mcount() as uint64) - (extra_m_in_use.load() as uint64) - (extra_m_length.load() as uint64)
    a.g_created += sched.goroutines_created.load()
    for p in allp {
        if p == nil or p.status == PDEAD {
            break
        }
        a.g_created += p.goroutines_created
        when p.status is {
            PRUNNING => {
                {
                    let (thread, ok) = set_block_on_exit_syscall(p)
                    if ok {
                        thread.resume()
                        a.g_non_go += 1
                    } else {
                        a.g_running += 1
                    }
                }
            }
            PGCSTOP => {
            }
        }
        loop {
            let h = atomic::load(&p.runqhead)
            let t = atomic::load(&p.runqtail)
            let next = atomic::loaduintptr((&p.runnext) as &uintptr)
            let mutable runnable = (t - h) as int32
            if atomic::load(&p.runqhead) != h or runnable < 0 {
                continue
            }
            if next != 0 {
                runnable += 1
            }
            a.g_runnable += runnable as uint64
            break
        }
    }
    a.g_runnable += sched.runq.size as uint64
    let n_gsyscall_no_p = sched.n_gsyscall_no_p.load()
    if n_gsyscall_no_p >= 0 {
        a.g_non_go += n_gsyscall_no_p as uint64
    }
    a.g_total = gcount(true) as uint64
    if a.g_total < a.g_running + a.g_runnable + a.g_non_go {
        a.g_waiting = 0
    } else {
        a.g_waiting = a.g_total - (a.g_running + a.g_runnable + a.g_non_go)
    }
    unlock_inner(&sched.lock)
}

//x:linkname ns_to_sec runtime.nsToSec
// ns_to_sec takes a duration in nanoseconds and converts it to seconds as
// a float64.
function ns_to_sec(ns: int64) -> float {
    return (ns as float) / 1e9
}

// StatAggregate is the main driver of the metrics implementation.
// It contains multiple aggregates of runtime statistics, as well
// as a set of these aggregates that it has populated. The aggregates
// are populated lazily by its ensure method.
struct StatAggregate {
    ensured: StatDepSet,
    heap_stats: HeapStatsAggregate,
    sys_stats: SysStatsAggregate,
    cpu_stats: CpuStatsAggregate,
    gc_stats: GcStatsAggregate,
    final_stats: FinalStatsAggregate,
    sched_stats: SchedStatsAggregate,
}

// StatAggregate.ensure populates statistics aggregates determined by deps if they
// haven't yet been populated.
function (mutable a: &StatAggregate).ensure(deps: &StatDepSet) {
    let mutable missing = deps.difference(a.ensured)
    if missing.empty() {
        return
    }
    {
        let mutable i = 0 as StatDep
        while i < NUM_STATS_DEPS {
            if not missing.has(i) {
                i += 1
                continue
            }
            when i is {
                HEAP_STATS_DEP => {
                    a.heap_stats.compute()
                }
                SYS_STATS_DEP => {
                    a.sys_stats.compute()
                }
                CPU_STATS_DEP => {
                    a.cpu_stats.compute()
                }
                GC_STATS_DEP => {
                    a.gc_stats.compute()
                }
                FINAL_STATS_DEP => {
                    a.final_stats.compute()
                }
                SCHED_STATS_DEP => {
                    a.sched_stats.compute()
                }
            }
            i += 1
        }
    }
    a.ensured = a.ensured.union(missing)
}

// MetricKind is a runtime copy of runtime/metrics.ValueKind and
// must be kept structurally identical to that type.
type MetricKind = integer

// These values must be kept identical to their corresponding Kind* values
// in the runtime/metrics package.
const METRIC_KIND_BAD: MetricKind = 0

const METRIC_KIND_UINT64: MetricKind = 1

const METRIC_KIND_FLOAT64: MetricKind = 2

const METRIC_KIND_FLOAT64_HISTOGRAM: MetricKind = 3

// MetricSample is a runtime copy of runtime/metrics.Sample and
// must be kept structurally identical to that type.
struct MetricSample {
    name: string,
    value: MetricValue,
}

// MetricValue is a runtime copy of runtime/metrics.Sample and
// must be kept structurally identical to that type.
struct MetricValue {
    kind: MetricKind,
    scalar: uint64,
    pointer: unsafe::Pointer,
}

// MetricValue.float64_hist_or_init tries to pull out an existing float64Histogram
// from the value, but if none exists, then it allocates one with
// the given buckets.
function (mutable v: &MetricValue).float64_hist_or_init(buckets: [float]) -> &MetricFloat64Histogram {
    let mutable hist: &MetricFloat64Histogram = nil
    if v.kind == METRIC_KIND_FLOAT64_HISTOGRAM and v.pointer != nil {
        hist = v.pointer as &MetricFloat64Histogram
    } else {
        v.kind = METRIC_KIND_FLOAT64_HISTOGRAM
        hist = &MetricFloat64Histogram {}
        v.pointer = hist as unsafe::Pointer
    }
    hist.buckets = buckets
    if hist.counts.length() != hist.buckets.length() - 1 {
        hist.counts = ([uint64])::with_length(buckets.length() - 1)
    }
    return hist
}

// MetricFloat64Histogram is a runtime copy of runtime/metrics.Float64Histogram
// and must be kept structurally identical to that type.
struct MetricFloat64Histogram {
    counts: [uint64],
    buckets: [float],
}

// agg is used by readMetrics, and is protected by metricsSema.
// Managed as a global variable because its pointer will be
// an argument to a dynamically-defined function, and we'd
// like to avoid it escaping to the heap.
let mutable agg: StatAggregate

struct MetricName {
    name: string,
    kind: MetricKind,
}

// read_metric_names is the implementation of runtime/metrics.readMetricNames,
// used by the runtime/metrics test and otherwise unreferenced.
//x:linkname read_metric_names runtime/metrics_test.runtime_readMetricNames
function read_metric_names() -> [string] {
    metrics_lock()
    init_metrics()
    let n = metrics.length()
    metrics_unlock()
    let mutable list = ([string])::with_capacity(n)
    metrics_lock()
    for name in metrics.keys() {
        list = list.appending(name)
    }
    metrics_unlock()
    return list
}

// read_metrics is the implementation of runtime/metrics.Read.
//x:linkname read_metrics runtime/metrics.runtime_readMetrics
function read_metrics(samplesp: unsafe::Pointer, len: integer, cap: integer) {
    metrics_lock()
    init_metrics()
    read_metrics_locked(samplesp, len, cap)
    metrics_unlock()
}

//x:linkname read_metrics_locked runtime.readMetricsLocked
// read_metrics_locked is the internal, locked portion of readMetrics.
// Broken out for more robust testing. metricsLock must be held and
// initMetrics must have been called already.
function read_metrics_locked(samplesp: unsafe::Pointer, len: integer, cap: integer) {
    let mutable sl = Slice { array: samplesp, len: len, cap: cap }
    let mutable samples = *((&sl) as unsafe::Pointer as &[MetricSample])
    agg = StatAggregate {}
    for i in 0..<samples.length() {
        let mutable sample = &samples[i]
        let (mutable data, ok) = metrics[sample.name]
        if not ok {
            sample.value.kind = METRIC_KIND_BAD
            continue
        }
        agg.ensure(&data.deps)
        data.compute(&agg, &sample.value)
    }
}
