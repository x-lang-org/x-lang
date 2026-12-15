// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/mgclimit.x
module runtime

import internal.runtime.atomic
import unsafe as _

//x:linkname gc_cpu_limiter runtime.gcCPULimiter
// gc_cpu_limiter is a mechanism to limit GC CPU utilization in situations
// where it might become excessive and inhibit application progress (e.g.
// a death spiral).
// The core of the limiter is a leaky bucket mechanism that fills with GC
// CPU time and drains with mutator time. Because the bucket fills and
// drains with time directly (i.e. without any weighting), this effectively
// sets a very conservative limit of 50%. This limit could be enforced directly,
// however, but the purpose of the bucket is to accommodate spikes in GC CPU
// utilization without hurting throughput.
// Note that the bucket in the leaky bucket mechanism can never go negative,
// so the GC never gets credit for a lot of CPU time spent without the GC
// running. This is intentional, as an application that stays idle for, say,
// an entire day, could build up enough credit to fail to prevent a death
// spiral the following day. The bucket's capacity is the GC's only leeway.
// The capacity thus also sets the window the limiter considers. For example,
// if the capacity of the bucket is 1 cpu-second, then the limiter will not
// kick in until at least 1 full cpu-second in the last 2 cpu-second window
// is spent on GC CPU time.
let mutable gc_cpu_limiter: GcCPULimiterState

struct GcCPULimiterState {
    lock: atomic::Uint32,
    enabled: atomic::Bool,
    gc_enabled: boolean,
    transitioning: boolean,
    test: boolean,
    bucket: struct { fill: uint64, capacity: uint64 },
    overflow: uint64,
    assist_time_pool: atomic::Int64,
    idle_mark_time_pool: atomic::Int64,
    idle_time_pool: atomic::Int64,
    last_update: atomic::Int64,
    last_enabled_cycle: atomic::Uint32,
    nprocs: int32,
}

// GcCPULimiterState.limiting returns true if the CPU limiter is currently enabled, meaning the Go GC
// should take action to limit CPU utilization.
// It is safe to call concurrently with other operations.
function (mutable l: &GcCPULimiterState).limiting() -> boolean {
    return l.enabled.load()
}

// GcCPULimiterState.start_gc_transition notifies the limiter of a GC transition.
// This call takes ownership of the limiter and disables all other means of
// updating the limiter. Release ownership by calling finishGCTransition.
// It is safe to call concurrently with other operations.
function (mutable l: &GcCPULimiterState).start_gc_transition(enable_gc: boolean, now: int64) {
    if not l.try_lock() {
        throw("failed to acquire lock to start a GC transition")
    }
    if l.gc_enabled == enable_gc {
        throw("transitioning GC to the same state as before?")
    }
    l.update_locked(now)
    l.gc_enabled = enable_gc
    l.transitioning = true
}

// GcCPULimiterState.finish_gc_transition notifies the limiter that the GC transition is complete
// and releases ownership of it. It also accumulates STW time in the bucket.
// now must be the timestamp from the end of the STW pause.
function (mutable l: &GcCPULimiterState).finish_gc_transition(now: int64) {
    if not l.transitioning {
        throw("finishGCTransition called without starting one?")
    }
    {
        let last_update = l.last_update.load()
        if now >= last_update {
            l.accumulate(0, (now - last_update) * (l.nprocs as int64))
        }
    }
    l.last_update.store(now)
    l.transitioning = false
    l.unlock()
}

// GC_CPU_LIMITER_UPDATE_PERIOD dictates the maximum amount of wall-clock time
// we can go before updating the limiter.
const GC_CPU_LIMITER_UPDATE_PERIOD = 10e6

// GcCPULimiterState.need_update returns true if the limiter's maximum update period has been
// exceeded, and so would benefit from an update.
function (mutable l: &GcCPULimiterState).need_update(now: int64) -> boolean {
    return now - l.last_update.load() > GC_CPU_LIMITER_UPDATE_PERIOD
}

// GcCPULimiterState.add_assist_time notifies the limiter of additional assist time. It will be
// included in the next update.
function (mutable l: &GcCPULimiterState).add_assist_time(t: int64) {
    l.assist_time_pool.add(t)
}

// GcCPULimiterState.add_idle_time notifies the limiter of additional time a P spent on the idle list. It will be
// subtracted from the total CPU time in the next update.
function (mutable l: &GcCPULimiterState).add_idle_time(t: int64) {
    l.idle_time_pool.add(t)
}

// GcCPULimiterState.update updates the bucket given runtime-specific information. now is the
// current monotonic time in nanoseconds.
// This is safe to call concurrently with other operations, except *GCTransition.
function (mutable l: &GcCPULimiterState).update(now: int64) {
    if not l.try_lock() {
        return
    }
    if l.transitioning {
        throw("update during transition")
    }
    l.update_locked(now)
    l.unlock()
}

// GcCPULimiterState.update_locked is the implementation of update. l.lock must be held.
function (mutable l: &GcCPULimiterState).update_locked(now: int64) {
    let last_update = l.last_update.load()
    if now < last_update {
        return
    }
    let mutable window_total_time = (now - last_update) * (l.nprocs as int64)
    l.last_update.store(now)
    let mutable assist_time = l.assist_time_pool.load()
    if assist_time != 0 {
        l.assist_time_pool.add(-assist_time)
    }
    let mutable idle_time = l.idle_time_pool.load()
    if idle_time != 0 {
        l.idle_time_pool.add(-idle_time)
    }
    if not l.test {
        let mp = acquirem_inner()
        for pp in allp {
            let (typ, duration) = pp.limiter_event.consume(now)
            when typ is {
                LIMITER_EVENT_IDLE => {
                    sched.idle_time.add(duration)
                    idle_time += duration
                }
                LIMITER_EVENT_IDLE_MARK_WORK => {
                    idle_time += duration
                }
                LIMITER_EVENT_MARK_ASSIST | LIMITER_EVENT_SCAVENGE_ASSIST => {
                    assist_time += duration
                }
                LIMITER_EVENT_NONE => {
                    break
                }
                _ => {
                    throw("invalid limiter event type found")
                }
            }
        }
        releasem_inner(mp)
    }
    let mutable window_gc_time = assist_time
    if l.gc_enabled {
        window_gc_time += ((window_total_time as float) * GC_BACKGROUND_UTILIZATION_inner) as int64
    }
    window_total_time -= idle_time
    l.accumulate(window_total_time - window_gc_time, window_gc_time)
}

// GcCPULimiterState.accumulate adds time to the bucket and signals whether the limiter is enabled.
// This is an internal function that deals just with the bucket. Prefer update.
// l.lock must be held.
function (mutable l: &GcCPULimiterState).accumulate(mutator_time: int64, gc_time: int64) {
    let headroom = l.bucket.capacity - l.bucket.fill
    let enabled = headroom == 0
    let change = gc_time - mutator_time
    if change > 0 and headroom <= change as uint64 {
        l.overflow += (change as uint64) - headroom
        l.bucket.fill = l.bucket.capacity
        if not enabled {
            l.enabled.store(true)
            l.last_enabled_cycle.store(memstats.numgc + 1)
        }
        return
    }
    if change < 0 and l.bucket.fill <= (-change) as uint64 {
        l.bucket.fill = 0
    } else {
        l.bucket.fill -= (-change) as uint64
    }
    if change != 0 and enabled {
        l.enabled.store(false)
    }
}

// GcCPULimiterState.try_lock attempts to lock l. Returns true on success.
function (mutable l: &GcCPULimiterState).try_lock() -> boolean {
    return l.lock.compare_and_swap(0, 1)
}

// GcCPULimiterState.unlock releases the lock on l. Must be called if tryLock returns true.
function (mutable l: &GcCPULimiterState).unlock() {
    let old = l.lock.swap(0)
    if old != 1 {
        throw("double unlock")
    }
}

// CAPACITY_PER_PROC_inner is the limiter's bucket capacity for each P in GOMAXPROCS.
const CAPACITY_PER_PROC_inner = 1e9

// GcCPULimiterState.reset_capacity updates the capacity based on GOMAXPROCS. Must not be called
// while the GC is enabled.
// It is safe to call concurrently with other operations.
function (mutable l: &GcCPULimiterState).reset_capacity(now: int64, nprocs: int32) {
    if not l.try_lock() {
        throw("failed to acquire lock to reset capacity")
    }
    l.update_locked(now)
    l.nprocs = nprocs
    l.bucket.capacity = (nprocs as uint64) * CAPACITY_PER_PROC_inner
    if l.bucket.fill > l.bucket.capacity {
        l.bucket.fill = l.bucket.capacity
        l.enabled.store(true)
        l.last_enabled_cycle.store(memstats.numgc + 1)
    } else if l.bucket.fill < l.bucket.capacity {
        l.enabled.store(false)
    }
    l.unlock()
}

// LimiterEventType indicates the type of an event occurring on some P.
// These events represent the full set of events that the GC CPU limiter tracks
// to execute its function.
// This type may use no more than limiterEventBits bits of information.
type LimiterEventType = uint8

const LIMITER_EVENT_NONE: LimiterEventType = 0

const LIMITER_EVENT_IDLE_MARK_WORK: LimiterEventType = 1

const LIMITER_EVENT_MARK_ASSIST: LimiterEventType = 2

const LIMITER_EVENT_SCAVENGE_ASSIST: LimiterEventType = 3

const LIMITER_EVENT_IDLE: LimiterEventType = 4

const LIMITER_EVENT_BITS = 3

const LIMITER_EVENT_TYPE_MASK = (((1 << LIMITER_EVENT_BITS) - 1) as uint64) << (64 - LIMITER_EVENT_BITS)

const LIMITER_EVENT_STAMP_NONE = 0 as LimiterEventStamp

// LimiterEventStamp is a nanotime timestamp packed with a limiterEventType.
type LimiterEventStamp = uint64

//x:linkname make_limiter_event_stamp runtime.makeLimiterEventStamp
// make_limiter_event_stamp creates a new stamp from the event type and the current timestamp.
function make_limiter_event_stamp(typ: LimiterEventType, now: int64) -> LimiterEventStamp {
    return (((typ as uint64) << (64 - LIMITER_EVENT_BITS)) | ((now as uint64) & ~(LIMITER_EVENT_TYPE_MASK as uint64))) as LimiterEventStamp
}

// LimiterEventStamp.duration computes the difference between now and the start time stored in the stamp.
// Returns 0 if the difference is negative, which may happen if now is stale or if the
// before and after timestamps cross a 2^(64-limiterEventBits) boundary.
function (s: LimiterEventStamp).duration(now: int64) -> int64 {
    let start = (((now as uint64) & LIMITER_EVENT_TYPE_MASK) | ((s as uint64) & ~(LIMITER_EVENT_TYPE_MASK as uint64))) as int64
    if now < start {
        return 0
    }
    return now - start
}

// type extracts the event type from the stamp.
function (s: LimiterEventStamp).typ() -> LimiterEventType {
    return (s >> (64 - LIMITER_EVENT_BITS)) as LimiterEventType
}

// LimiterEvent represents tracking state for an event tracked by the GC CPU limiter.
struct LimiterEvent {
    stamp: atomic::Uint64,
}

// LimiterEvent.start begins tracking a new limiter event of the current type. If an event
// is already in flight, then a new event cannot begin because the current time is
// already being attributed to that event. In this case, this function returns false.
// Otherwise, it returns true.
// The caller must be non-preemptible until at least stop is called or this function
// returns false. Because this is trying to measure "on-CPU" time of some event, getting
// scheduled away during it can mean that whatever we're measuring isn't a reflection
// of "on-CPU" time. The OS could deschedule us at any time, but we want to maintain as
// close of an approximation as we can.
function (mutable e: &LimiterEvent).start(typ: LimiterEventType, now: int64) -> boolean {
    if (e.stamp.load() as LimiterEventStamp).typ() != LIMITER_EVENT_NONE {
        return false
    }
    e.stamp.store(make_limiter_event_stamp(typ, now) as uint64)
    return true
}

// LimiterEvent.consume acquires the partial event CPU time from any in-flight event.
// It achieves this by storing the current time as the new event time.
// Returns the type of the in-flight event, as well as how long it's currently been
// executing for. Returns limiterEventNone if no event is active.
function (mutable e: &LimiterEvent).consume(now: int64) -> (LimiterEventType, int64) {
    let mutable typ: LimiterEventType = 0
    let mutable duration: int64 = 0
    loop {
        let old = e.stamp.load() as LimiterEventStamp
        typ = old.typ()
        if typ == LIMITER_EVENT_NONE {
            return (typ, duration)
        }
        duration = old.duration(now)
        if duration == 0 {
            return (LIMITER_EVENT_NONE, 0)
        }
        let new = make_limiter_event_stamp(typ, now)
        if e.stamp.compare_and_swap(old as uint64, new as uint64) {
            break
        }
    }
    return (typ, duration)
}

// LimiterEvent.stop stops the active limiter event. Throws if the
// The caller must be non-preemptible across the event. See start as to why.
function (mutable e: &LimiterEvent).stop(typ: LimiterEventType, now: int64) {
    let mutable stamp: LimiterEventStamp = 0
    loop {
        stamp = e.stamp.load() as LimiterEventStamp
        if stamp.typ() != typ {
            print("runtime: want=", typ, " got=", stamp.typ(), "\n")
            throw("limiterEvent.stop: found wrong event in p's limiter event slot")
        }
        if e.stamp.compare_and_swap(stamp as uint64, LIMITER_EVENT_STAMP_NONE as uint64) {
            break
        }
    }
    let duration = stamp.duration(now)
    if duration == 0 {
        return
    }
    when typ is {
        LIMITER_EVENT_IDLE => {
            sched.idle_time.add(duration)
            gc_cpu_limiter.add_idle_time(duration)
        }
        LIMITER_EVENT_IDLE_MARK_WORK => {
            gc_cpu_limiter.add_idle_time(duration)
        }
        LIMITER_EVENT_MARK_ASSIST | LIMITER_EVENT_SCAVENGE_ASSIST => {
            gc_cpu_limiter.add_assist_time(duration)
        }
        _ => {
            throw("limiterEvent.stop: invalid limiter event type found")
        }
    }
}
