// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Memory statistics

// X 0.0.2 — src/runtime/mstats.x
module runtime

import internal.runtime.atomic
import internal.runtime.gc as gc_pkg
import unsafe

struct Mstats {
    heap_stats: ConsistentHeapStats,
    stacks_sys: SysMemStat,
    mspan_sys: SysMemStat,
    mcache_sys: SysMemStat,
    buckhash_sys: SysMemStat,
    gc_misc_sys: SysMemStat,
    other_sys: SysMemStat,
    last_gc_unix: uint64,
    pause_total_ns: uint64,
    pause_ns: [uint64; 256],
    pause_end: [uint64; 256],
    numgc: uint32,
    numforcedgc: uint32,
    gc_cpu_fraction: float,
    last_gc_nanotime: uint64,
    last_heap_in_use: uint64,
    last_scan_stats: [SizeClassScanStats; gc_pkg::NUM_SIZE_CLASSES],
    enablegc: boolean,
}

let mutable memstats: Mstats

// A MemStats records statistics about the memory allocator.
export struct MemStats {
    export alloc: uint64,
    export total_alloc: uint64,
    export sys: uint64,
    export lookups: uint64,
    export mallocs: uint64,
    export frees: uint64,
    export heap_alloc: uint64,
    export heap_sys: uint64,
    export heap_idle: uint64,
    export heap_inuse: uint64,
    export heap_released: uint64,
    export heap_objects: uint64,
    export stack_inuse: uint64,
    export stack_sys: uint64,
    export m_span_inuse: uint64,
    export m_span_sys: uint64,
    export m_cache_inuse: uint64,
    export m_cache_sys: uint64,
    export buck_hash_sys: uint64,
    export gc_sys: uint64,
    export other_sys: uint64,
    export next_gc: uint64,
    export last_gc: uint64,
    export pause_total_ns: uint64,
    export pause_ns: [uint64; 256],
    export pause_end: [uint64; 256],
    export num_gc: uint32,
    export num_forced_gc: uint32,
    export gccpu_fraction: float,
    export enable_gc: boolean,
    export debug_gc: boolean,
    export by_size: [struct { export size: uint32, export mallocs: uint64, export frees: uint64 }; 61],
}

function init() {
    {
        let offset = unsafe::offsetof(memstats.heap_stats)
        if offset % 8 != 0 {
            println(offset)
            throw("memstats.heapStats not aligned to 8 bytes")
        }
    }
    {
        let size = unsafe::sizeof(HeapStatsDelta {})
        if size % 8 != 0 {
            println(size)
            throw("heapStatsDelta not a multiple of 8 bytes in size")
        }
    }
}

//x:linkname read_mem_stats runtime.ReadMemStats
// read_mem_stats populates m with memory allocator statistics.
// The returned memory allocator statistics are up to date as of the
// call to ReadMemStats. This is in contrast with a heap profile,
// which is a snapshot as of the most recently completed garbage
// collection cycle.
export function read_mem_stats(m: &MemStats) {
    _ = m.alloc
    let stw = stop_the_world(STW_READ_MEM_STATS)
    systemstack(function() {
        readmemstats_m(m)
    })
    start_the_world(stw)
}

//x:linkname double_check_read_mem_stats_inner runtime.doubleCheckReadMemStats
// double_check_read_mem_stats_inner controls a double-check mode for ReadMemStats that
// ensures consistency between the values that ReadMemStats is using and the
// runtime-internal stats.
let double_check_read_mem_stats_inner = false

// readmemstats_m populates stats for internal runtime values.
// The world must be stopped.
function readmemstats_m(mutable stats: &MemStats) {
    assert_world_stopped()
    systemstack(flushallmcaches)
    let mutable cons_stats = HeapStatsDelta {}
    memstats.heap_stats.unsafe_read(&cons_stats)
    let mutable total_alloc = cons_stats.large_alloc
    let mutable n_malloc = cons_stats.large_alloc_count
    let mutable total_free = cons_stats.large_free
    let mutable n_free = cons_stats.large_free_count
    let mutable by_size: [struct { export size: uint32, export mallocs: uint64, export frees: uint64 }; gc_pkg::NUM_SIZE_CLASSES] = ([struct { export size: uint32, export mallocs: uint64, export frees: uint64 }; 68])::zero()
    for i in 0..<by_size.length() {
        by_size[i].size = gc_pkg::size_class_to_size[i] as uint32
        let a = cons_stats.small_alloc_count[i]
        total_alloc += a * (gc_pkg::size_class_to_size[i] as uint64)
        n_malloc += a
        by_size[i].mallocs = a
        let f = cons_stats.small_free_count[i]
        total_free += f * (gc_pkg::size_class_to_size[i] as uint64)
        n_free += f
        by_size[i].frees = f
    }
    n_free += cons_stats.tiny_alloc_count
    n_malloc += cons_stats.tiny_alloc_count
    let stack_in_use = cons_stats.in_stacks as uint64
    let gc_work_buf_in_use = cons_stats.in_work_bufs as uint64
    let total_mapped = gc_controller.heap_in_use.load() + gc_controller.heap_free.load() + gc_controller.heap_released.load() + memstats.stacks_sys.load() + memstats.mspan_sys.load() + memstats.mcache_sys.load() + memstats.buckhash_sys.load() + memstats.gc_misc_sys.load() + memstats.other_sys.load() + stack_in_use + gc_work_buf_in_use
    let heap_goal = gc_controller.heap_goal()
    if double_check_read_mem_stats_inner {
        lock_inner(&sched.sysmonlock)
        lock_inner(&trace.lock)
        if gc_controller.heap_in_use.load() != cons_stats.in_heap as uint64 {
            print("runtime: heapInUse=", gc_controller.heap_in_use.load(), "\n")
            print("runtime: consistent value=", cons_stats.in_heap, "\n")
            throw("heapInUse and consistent stats are not equal")
        }
        if gc_controller.heap_released.load() != cons_stats.released as uint64 {
            print("runtime: heapReleased=", gc_controller.heap_released.load(), "\n")
            print("runtime: consistent value=", cons_stats.released, "\n")
            throw("heapReleased and consistent stats are not equal")
        }
        let heap_retained = gc_controller.heap_in_use.load() + gc_controller.heap_free.load()
        let cons_retained = (cons_stats.committed - cons_stats.in_stacks - cons_stats.in_work_bufs) as uint64
        if heap_retained != cons_retained {
            print("runtime: global value=", heap_retained, "\n")
            print("runtime: consistent value=", cons_retained, "\n")
            throw("measures of the retained heap are not equal")
        }
        if gc_controller.total_alloc.load() != total_alloc {
            print("runtime: totalAlloc=", gc_controller.total_alloc.load(), "\n")
            print("runtime: consistent value=", total_alloc, "\n")
            throw("totalAlloc and consistent stats are not equal")
        }
        if gc_controller.total_free.load() != total_free {
            print("runtime: totalFree=", gc_controller.total_free.load(), "\n")
            print("runtime: consistent value=", total_free, "\n")
            throw("totalFree and consistent stats are not equal")
        }
        if gc_controller.mapped_ready.load() != total_mapped - (cons_stats.released as uint64) {
            print("runtime: mappedReady=", gc_controller.mapped_ready.load(), "\n")
            print("runtime: totalMapped=", total_mapped, "\n")
            print("runtime: released=", cons_stats.released as uint64, "\n")
            print("runtime: totalMapped-released=", total_mapped - (cons_stats.released as uint64), "\n")
            throw("mappedReady and other memstats are not equal")
        }
        unlock_inner(&trace.lock)
        unlock_inner(&sched.sysmonlock)
    }
    stats.alloc = total_alloc - total_free
    stats.total_alloc = total_alloc
    stats.sys = total_mapped
    stats.mallocs = n_malloc
    stats.frees = n_free
    stats.heap_alloc = total_alloc - total_free
    stats.heap_sys = gc_controller.heap_in_use.load() + gc_controller.heap_free.load() + gc_controller.heap_released.load()
    stats.heap_idle = gc_controller.heap_free.load() + gc_controller.heap_released.load()
    stats.heap_inuse = gc_controller.heap_in_use.load()
    stats.heap_released = gc_controller.heap_released.load()
    stats.heap_objects = n_malloc - n_free
    stats.stack_inuse = stack_in_use
    stats.stack_sys = stack_in_use + memstats.stacks_sys.load()
    stats.m_span_inuse = mheap_.spanalloc.inuse as uint64
    stats.m_span_sys = memstats.mspan_sys.load()
    stats.m_cache_inuse = mheap_.cachealloc.inuse as uint64
    stats.m_cache_sys = memstats.mcache_sys.load()
    stats.buck_hash_sys = memstats.buckhash_sys.load()
    stats.gc_sys = memstats.gc_misc_sys.load() + gc_work_buf_in_use
    stats.other_sys = memstats.other_sys.load()
    stats.next_gc = heap_goal
    stats.last_gc = memstats.last_gc_unix
    stats.pause_total_ns = memstats.pause_total_ns
    stats.pause_ns = memstats.pause_ns
    stats.pause_end = memstats.pause_end
    stats.num_gc = memstats.numgc
    stats.num_forced_gc = memstats.numforcedgc
    stats.gccpu_fraction = memstats.gc_cpu_fraction
    stats.enable_gc = true
    stats.by_size[..].copy_from(by_size[..])
}

//x:linkname read_gc_stats runtime/debug.readGCStats
function read_gc_stats(pauses: &[uint64]) {
    systemstack(function() {
        read_gc_stats_m(pauses)
    })
}

//x:linkname read_gc_stats_m runtime.readGCStats_m
// read_gc_stats_m must be called on the system stack because it acquires the heap
// lock. See mheap for details.
//x:systemstack
function read_gc_stats_m(mutable pauses: &[uint64]) {
    let mutable p = *pauses
    if p.capacity() < memstats.pause_ns.length() + 3 {
        throw("short slice passed to readGCStats")
    }
    lock_inner(&mheap_.lock)
    let mutable n = memstats.numgc
    if n > memstats.pause_ns.length() as uint32 {
        n = memstats.pause_ns.length() as uint32
    }
    p = p[..<p.capacity()]
    {
        let mutable i = 0 as uint32
        while i < n {
            let j = (memstats.numgc - 1 - i) % (memstats.pause_ns.length() as uint32)
            p[i] = memstats.pause_ns[j]
            p[n + i] = memstats.pause_end[j]
            i += 1
        }
    }
    p[n + n] = memstats.last_gc_unix
    p[n + n + 1] = memstats.numgc as uint64
    p[n + n + 2] = memstats.pause_total_ns
    unlock_inner(&mheap_.lock)
    *pauses = p[..<n + n + 3]
}

// flushmcache flushes the mcache of allp[i].
// The world must be stopped.
//x:nowritebarrier
function flushmcache(i: integer) {
    assert_world_stopped()
    let p = allp[i]
    let mutable c = p.mcache
    if c == nil {
        return
    }
    c.release_all()
    stackcache_clear(c)
}

// flushallmcaches flushes the mcaches of all Ps.
// The world must be stopped.
//x:nowritebarrier
function flushallmcaches() {
    assert_world_stopped()
    {
        let mutable i = 0
        while i < gomaxprocs_inner as integer {
            flushmcache(i)
            i += 1
        }
    }
}

// SysMemStat represents a global system statistic that is managed atomically.
// This type must structurally be a uint64 so that mstats aligns with MemStats.
type SysMemStat = uint64

// SysMemStat.load atomically reads the value of the stat.
// Must be nosplit as it is called in runtime initialization, e.g. newosproc0.
//x:nosplit
function (s: &SysMemStat).load() -> uint64 {
    return atomic::load64(s as &uint64)
}

// SysMemStat.add atomically adds the sysMemStat by n.
// Must be nosplit as it is called in runtime initialization, e.g. newosproc0.
//x:nosplit
function (s: &SysMemStat).add(n: int64) {
    let val = atomic::xadd64(s as &uint64, n)
    if (n > 0 and val as int64 < n) or (n < 0 and (val as int64) + n < n) {
        print("runtime: val=", val, " n=", n, "\n")
        throw("sysMemStat overflow")
    }
}

// HeapStatsDelta contains deltas of various runtime memory statistics
// that need to be updated together in order for them to be kept
// consistent with one another.
struct HeapStatsDelta {
    committed: int64,
    released: int64,
    in_heap: int64,
    in_stacks: int64,
    in_work_bufs: int64,
    tiny_alloc_count: uint64,
    large_alloc: uint64,
    large_alloc_count: uint64,
    small_alloc_count: [uint64; gc_pkg::NUM_SIZE_CLASSES],
    large_free: uint64,
    large_free_count: uint64,
    small_free_count: [uint64; gc_pkg::NUM_SIZE_CLASSES],
}

// HeapStatsDelta.merge adds in the deltas from b into a.
function (mutable a: &HeapStatsDelta).merge(b: &HeapStatsDelta) {
    a.committed += b.committed
    a.released += b.released
    a.in_heap += b.in_heap
    a.in_stacks += b.in_stacks
    a.in_work_bufs += b.in_work_bufs
    a.tiny_alloc_count += b.tiny_alloc_count
    a.large_alloc += b.large_alloc
    a.large_alloc_count += b.large_alloc_count
    for i in 0..<b.small_alloc_count.length() {
        a.small_alloc_count[i] += b.small_alloc_count[i]
    }
    a.large_free += b.large_free
    a.large_free_count += b.large_free_count
    for i in 0..<b.small_free_count.length() {
        a.small_free_count[i] += b.small_free_count[i]
    }
}

// ConsistentHeapStats represents a set of various memory statistics
// whose updates must be viewed completely to get a consistent
// state of the world.
// To write updates to memory stats use the acquire and release
// methods. To obtain a consistent global snapshot of these statistics,
// use read.
struct ConsistentHeapStats {
    stats: [HeapStatsDelta; 3],
    gen: atomic::Uint32,
    no_p_lock: Mutex_inner,
}

// ConsistentHeapStats.acquire returns a heapStatsDelta to be updated. In effect,
// it acquires the shard for writing. release must be called
// as soon as the relevant deltas are updated.
// The returned heapStatsDelta must be updated atomically.
// The caller's P must not change between acquire and
// release. This also means that the caller should not
// acquire a P or release its P in between. A P also must
// not acquire a given consistentHeapStats if it hasn't
// yet released it.
// nosplit because a stack growth in this function could
// lead to a stack allocation that could reenter the
// function.
//x:nosplit
function (mutable m: &ConsistentHeapStats).acquire() -> &HeapStatsDelta {
    {
        let mutable pp = getg_inner().m.p.ptr()
        if pp != nil {
            let seq = pp.stats_seq.add(1)
            if seq % 2 == 0 {
                print("runtime: seq=", seq, "\n")
                throw("bad sequence number")
            }
        } else {
            lock_inner(&m.no_p_lock)
        }
    }
    let gen = m.gen.load() % 3
    return &m.stats[gen]
}

// ConsistentHeapStats.release indicates that the writer is done modifying
// the delta. The value returned by the corresponding
// acquire must no longer be accessed or modified after
// release is called.
// The caller's P must not change between acquire and
// release. This also means that the caller should not
// acquire a P or release its P in between.
// nosplit because a stack growth in this function could
// lead to a stack allocation that causes another acquire
// before this operation has completed.
//x:nosplit
function (mutable m: &ConsistentHeapStats).release() {
    {
        let mutable pp = getg_inner().m.p.ptr()
        if pp != nil {
            let seq = pp.stats_seq.add(1)
            if seq % 2 != 0 {
                print("runtime: seq=", seq, "\n")
                throw("bad sequence number")
            }
        } else {
            unlock_inner(&m.no_p_lock)
        }
    }
}

// ConsistentHeapStats.unsafe_read aggregates the delta for this shard into out.
// Unsafe because it does so without any synchronization. The
// world must be stopped.
function (mutable m: &ConsistentHeapStats).unsafe_read(mutable out: &HeapStatsDelta) {
    assert_world_stopped()
    for i in 0..<m.stats.length() {
        out.merge(&m.stats[i])
    }
}

// ConsistentHeapStats.unsafe_clear clears the shard.
// Unsafe because the world must be stopped and values should
// be donated elsewhere before clearing.
function (m: &ConsistentHeapStats).unsafe_clear() {
    assert_world_stopped()
    m.stats[..].clear()
}

// ConsistentHeapStats.read takes a globally consistent snapshot of m
// and puts the aggregated value in out. Even though out is a
// heapStatsDelta, the resulting values should be complete and
// valid statistic values.
// Not safe to call concurrently. The world must be stopped
// or metricsSema must be held.
function (mutable m: &ConsistentHeapStats).read(mutable out: &HeapStatsDelta) {
    let mp = acquirem_inner()
    let curr_gen = m.gen.load()
    let mutable prev_gen = curr_gen - 1
    if curr_gen == 0 {
        prev_gen = 2
    }
    lock_inner(&m.no_p_lock)
    m.gen.swap((curr_gen + 1) % 3)
    unlock_inner(&m.no_p_lock)
    for p in allp {
        while p.stats_seq.load() % 2 != 0 {
        }
    }
    m.stats[curr_gen].merge(&m.stats[prev_gen])
    m.stats[prev_gen] = HeapStatsDelta {}
    *out = m.stats[curr_gen]
    releasem_inner(mp)
}

struct CpuStats {
    export gc_assist_time: int64,
    export gc_dedicated_time: int64,
    export gc_idle_time: int64,
    export gc_pause_time: int64,
    export gc_total_time: int64,
    export scavenge_assist_time: int64,
    export scavenge_bg_time: int64,
    export scavenge_total_time: int64,
    export idle_time: int64,
    export user_time: int64,
    export total_time: int64,
}

// CpuStats.accumulate_gc_pause_time add dt*stwProcs to the GC CPU pause time stats. dt should be
// the actual time spent paused, for orthogonality. maxProcs should be GOMAXPROCS,
// not work.stwprocs, since this number must be comparable to a total time computed
// from GOMAXPROCS.
function (mutable s: &CpuStats).accumulate_gc_pause_time(dt: int64, max_procs: int32) {
    let cpu = dt * (max_procs as int64)
    s.gc_pause_time += cpu
    s.gc_total_time += cpu
}

// CpuStats.accumulate takes a cpuStats and adds in the current state of all GC CPU
// counters.
// gcMarkPhase indicates that we're in the mark phase and that certain counter
// values should be used.
function (mutable s: &CpuStats).accumulate(now: int64, gc_mark_phase: boolean) {
    let mutable mark_assist_cpu: int64 = 0
    let mutable mark_dedicated_cpu: int64 = 0
    let mutable mark_fractional_cpu: int64 = 0
    let mutable mark_idle_cpu: int64 = 0
    if gc_mark_phase {
        mark_assist_cpu = gc_controller.assist_time.load()
        mark_dedicated_cpu = gc_controller.dedicated_mark_time.load()
        mark_fractional_cpu = gc_controller.fractional_mark_time.load()
        mark_idle_cpu = gc_controller.idle_mark_time.load()
    }
    let scav_assist_cpu = scavenge.assist_time.load()
    let scav_bg_cpu = scavenge.background_time.load()
    s.gc_assist_time += mark_assist_cpu
    s.gc_dedicated_time += mark_dedicated_cpu + mark_fractional_cpu
    s.gc_idle_time += mark_idle_cpu
    s.gc_total_time += mark_assist_cpu + mark_dedicated_cpu + mark_fractional_cpu + mark_idle_cpu
    s.scavenge_assist_time += scav_assist_cpu
    s.scavenge_bg_time += scav_bg_cpu
    s.scavenge_total_time += scav_assist_cpu + scav_bg_cpu
    s.total_time = sched.totaltime + (now - sched.procresizetime) * (gomaxprocs_inner as int64)
    s.idle_time += sched.idle_time.load()
    s.user_time = s.total_time - (s.gc_total_time + s.scavenge_total_time + s.idle_time)
}
