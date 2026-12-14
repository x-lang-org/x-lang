// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/base/startheap.go
module base

import fmt
import os
import runtime
import runtime.debug as debug_pkg
import runtime.metrics
import sync

// for_each_gc calls fn each GC cycle until it returns false.
function for_each_gc(fn: () -> boolean) {
    type T = [byte; 32]
    let mutable finalizer: (&T) -> unit = nil
    finalizer = function(p: &T) {
        if fn() {
            runtime::set_finalizer(p, finalizer)
        }
    }
    finalizer(&T::zero())
}

// adjust_starting_heap modifies GOGC so that GC should not occur until the heap
// grows to the requested size.  This is intended but not promised, though it
// is true-mostly, depending on when the adjustment occurs and on the
// compiler's input and behavior.  Once the live heap is approximately half
// this size, GOGC is reset to its value when AdjustStartingHeap was called;
// subsequent GCs may reduce the heap below the requested size, but this
// function does not affect that.
// logHeapTweaks (-d=gcadjust=1) enables logging of GOGC adjustment events.
// The temporarily requested GOGC is derated from what would be the "obvious"
// value necessary to hit the starting heap goal because the obvious
// (goal/live-1)*100 value seems to grow RSS a little more than it "should"
// (compared to GOMEMLIMIT, e.g.) and the assumption is that the GC's control
// algorithms are tuned for GOGC near 100, and not tuned for huge values of
// GOGC.  Different derating factors apply for "lo" and "hi" values of GOGC;
// lo is below derateBreak, hi is above derateBreak.  The derating factors,
// expressed as integer percentages, are derateLoPct and derateHiPct.
// 60-75 is an okay value for derateLoPct, 30-65 seems like a good value for
// derateHiPct, and 600 seems like a good value for derateBreak.  If these
// are zero, defaults are used instead.
// NOTE: If you think this code would help startup time in your own
// application and you decide to use it, please benchmark first to see if it
// actually works for you (it may not: the Go compiler is not typical), and
// whatever the outcome, please leave a comment on bug #56546.  This code
// uses supported interfaces, but depends more than we like on
// current+observed behavior of the garbage collector, so if many people need
// this feature, we should consider/propose a better way to accomplish it.
export function adjust_starting_heap(requested_heap_goal: uint64, mutable derate_break: uint64, mutable derate_lo_pct: uint64, mutable derate_hi_pct: uint64, log_heap_tweaks: boolean) {
    let mp = runtime::gomaxprocs(0)
    const S_HGOAL = "/gc/heap/goal:bytes"
    const S_HCOUNT = "/gc/cycles/total:gc-cycles"
    const S_HALLOCS = "/gc/heap/allocs:bytes"
    const S_HFREES = "/gc/heap/frees:bytes"
    let sample: [metrics::Sample] = [metrics::Sample { name: S_HGOAL }, metrics::Sample { name: S_HCOUNT }, metrics::Sample { name: S_HALLOCS }, metrics::Sample { name: S_HFREES }]
    const SH_GOAL = 0
    const SH_COUNT = 1
    const SH_ALLOCS = 2
    const SH_FREES = 3
    const MB = 1_000_000
    if derate_break == 0 {
        derate_break = 600
    }
    if derate_lo_pct == 0 {
        derate_lo_pct = 70
    }
    if derate_hi_pct == 0 {
        derate_hi_pct = 55
    }
    let gogc_derate = function(my_gogc: uint64) -> uint64 {
        if my_gogc < derate_break {
            return my_gogc * derate_lo_pct / 100
        }
        return my_gogc * derate_hi_pct / 100
    }
    metrics::read(sample)
    for s in sample {
        if s.value.kind() == metrics::KIND_BAD {
            if log_heap_tweaks {
                fmt::fprintf(os::stderr, "GCAdjust: Regret unexpected KindBad for metric %s\n", s.name)
            }
            return
        }
    }
    let current_goal = sample[SH_GOAL].value.uint64()
    let mutable my_gogc = 100 * requested_heap_goal / current_goal
    my_gogc = gogc_derate(my_gogc)
    if my_gogc <= 125 {
        return
    }
    if log_heap_tweaks {
        let sample = (nil as [metrics::Sample]).extend(sample)
        at_exit(function() {
            metrics::read(sample)
            let goal = sample[SH_GOAL].value.uint64()
            let count = sample[SH_COUNT].value.uint64()
            let old_gogc = debug_pkg::set_gc_percent(100)
            if old_gogc == 100 {
                fmt::fprintf(os::stderr, "GCAdjust: AtExit goal %dMB gogc %d count %d maxprocs %d\n", goal / MB, old_gogc, count, mp)
            } else {
                let in_use = sample[SH_ALLOCS].value.uint64() - sample[SH_FREES].value.uint64()
                let over_pct = 100 * ((in_use as integer) - (requested_heap_goal as integer)) / (requested_heap_goal as integer)
                fmt::fprintf(os::stderr, "GCAdjust: AtExit goal %dMB gogc %d count %d maxprocs %d overPct %d\n", goal / MB, old_gogc, count, mp, over_pct)
            }
        })
    }
    let original_gogc = debug_pkg::set_gc_percent(my_gogc as integer)
    let mutable for_each_gc_lock = sync::Mutex {}
    let adjust_func = function() -> boolean {
        for_each_gc_lock.lock()
        defer for_each_gc_lock.unlock()
        metrics::read(sample)
        let goal = sample[SH_GOAL].value.uint64()
        let count = sample[SH_COUNT].value.uint64()
        if goal <= requested_heap_goal {
            if log_heap_tweaks {
                fmt::fprintf(os::stderr, "GCAdjust: Reuse GOGC adjust, current goal %dMB, count is %d, current gogc %d\n", goal / MB, count, my_gogc)
            }
            return true
        }
        let calc_live = 100 * goal / (100 + my_gogc)
        if 2 * calc_live < requested_heap_goal {
            my_gogc = 100 * requested_heap_goal / calc_live - 100
            my_gogc = gogc_derate(my_gogc)
            if my_gogc > 125 {
                let old_gogc = debug_pkg::set_gc_percent(my_gogc as integer)
                if log_heap_tweaks {
                    let in_use = sample[SH_ALLOCS].value.uint64() - sample[SH_FREES].value.uint64()
                    metrics::read(sample)
                    let new_goal = sample[SH_GOAL].value.uint64()
                    let pct_off = 100 * ((new_goal as int64) - (requested_heap_goal as int64)) / (requested_heap_goal as int64)
                    if pct_off < 2 {
                        fmt::fprintf(os::stderr, "GCAdjust: Retry GOGC adjust, current goal %dMB, count is %d, gogc was %d, is now %d, calcLive %dMB pctOff %d\n", goal / MB, count, old_gogc, my_gogc, calc_live / MB, pct_off)
                    } else {
                        fmt::fprintf(os::stderr, "GCAdjust: Retry GOGC adjust, current goal %dMB, count is %d, gogc was %d, is now %d, calcLive %dMB pctOff %d inUse %dMB\n", goal / MB, count, old_gogc, my_gogc, calc_live / MB, pct_off, in_use / MB)
                    }
                }
                return true
            }
        }
        let old_gogc = debug_pkg::set_gc_percent(original_gogc)
        if log_heap_tweaks {
            let in_use = sample[SH_ALLOCS].value.uint64() - sample[SH_FREES].value.uint64()
            let over_pct = 100 * ((in_use as integer) - (requested_heap_goal as integer)) / (requested_heap_goal as integer)
            fmt::fprintf(os::stderr, "GCAdjust: Reset GOGC adjust, old goal %dMB, count is %d, gogc was %d, gogc is now %d, calcLive %dMB inUse %dMB overPct %d\n", goal / MB, count, old_gogc, original_gogc, calc_live / MB, in_use / MB, over_pct)
        }
        return false
    }
    for_each_gc(adjust_func)
}
