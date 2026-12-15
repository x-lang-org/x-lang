// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/internal/trace/gc.x
module trace

import container.heap
import math
import sort
import strings
import time

// MutatorUtil is a change in mutator utilization at a particular
// time. Mutator utilization functions are represented as a
// time-ordered []MutatorUtil.
export struct MutatorUtil {
    export time: int64,
    export util: float,
}

// UtilFlags controls the behavior of MutatorUtilization.
export type UtilFlags = integer

// UTIL_STW means utilization should account for STW events.
// This includes non-GC STW events, which are typically user-requested.
export const UTIL_STW: UtilFlags = 1

// UTIL_BACKGROUND means utilization should account for
// background mark workers.
export const UTIL_BACKGROUND: UtilFlags = 2

// UTIL_ASSIST means utilization should account for mark
// assists.
export const UTIL_ASSIST: UtilFlags = 4

// UTIL_SWEEP means utilization should account for sweeping.
export const UTIL_SWEEP: UtilFlags = 8

// UTIL_PER_PROC means each P should be given a separate
// utilization function. Otherwise, there is a single function
// and each P is given a fraction of the utilization.
export const UTIL_PER_PROC: UtilFlags = 16

// mutator_utilization_v2 returns a set of mutator utilization functions
// for the given v2 trace, passed as an io.Reader. Each function will
// always end with 0 utilization. The bounds of each function are implicit
// in the first and last event; outside of these bounds each function is
// undefined.
// If the UtilPerProc flag is not given, this always returns a single
// utilization function. Otherwise, it returns one function per P.
export function mutator_utilization_v2(mutable events: [Event], flags: UtilFlags) -> [[MutatorUtil]] {
    // Set up a bunch of analysis state.
    struct PerP {
        gc: integer,
        series: integer,
    }
    struct ProcsCount {
        time: int64,
        n: integer,
    }
    let mutable out = ([[MutatorUtil]])::with_length(0)
    let mutable stw = 0
    let mutable ps = ([PerP])::with_length(0)
    let mutable in_gc = ({GoID: boolean})::new()
    let mutable states = ({GoID: GoState})::new()
    let mutable bg_mark = ({GoID: boolean})::new()
    let mutable procs = ([ProcsCount])::with_length(0)
    let mutable n_sync = 0
    let handle_stw = function(r: Range) -> boolean {
        return flags & UTIL_STW != 0 and is_gcstw(r)
    }
    let handle_mark_assist = function(r: Range) -> boolean {
        return flags & UTIL_ASSIST != 0 and is_gc_mark_assist(r)
    }
    let handle_sweep = function(r: Range) -> boolean {
        return flags & UTIL_SWEEP != 0 and is_gc_sweep(r)
    }
    let mutable last_ev: &Event = nil
    for i in 0..<events.length() {
        let ev = &events[i]
        last_ev = ev
        when ev.kind() is {
            EVENT_SYNC => {
                n_sync = ev.sync().n
            }
            EVENT_METRIC => {
                let m = ev.metric()
                if m.name != "/sched/gomaxprocs:threads" {
                    break
                }
                let gomaxprocs = m.value.uint64() as integer
                if ps.length() > gomaxprocs {
                    if flags & UTIL_PER_PROC != 0 {
                        for p in ps[gomaxprocs..] {
                            out[p.series] = add_util(out[p.series], MutatorUtil { time: ev.time() as int64, util: 0 })
                        }
                    }
                    ps = ps[..<gomaxprocs]
                }
                while ps.length() < gomaxprocs {
                    let mutable series = 0
                    if flags & UTIL_PER_PROC != 0 or out.length() == 0 {
                        series = out.length()
                        out = out.appending([MutatorUtil { time: ev.time() as int64, util: 1 }])
                    }
                    ps = ps.appending(PerP { series: series })
                }
                if procs.length() == 0 or gomaxprocs != procs[procs.length() - 1].n {
                    procs = procs.appending(ProcsCount { time: ev.time() as int64, n: gomaxprocs })
                }
            }
        }
        if ps.length() == 0 {
            continue
        }
        when ev.kind() is {
            EVENT_RANGE_ACTIVE => {
                if n_sync > 1 {
                    break
                }
                let r = ev.range()
                when {
                    handle_mark_assist(r) => {
                        if not states[ev.goroutine()].executing() {
                            break
                        }
                        {
                            if flags & UTIL_PER_PROC != 0 {
                                break
                            }
                            let mutable mi = 0
                            let mutable pi = 0
                            while mi < out[0].length() {
                                if pi < procs.length() - 1 and procs[pi + 1].time < out[0][mi].time {
                                    pi += 1
                                    continue
                                }
                                out[0][mi].util -= (1 as float) / (procs[pi].n as float)
                                if out[0][mi].util < 0 {
                                    out[0][mi].util = 0
                                }
                                mi += 1
                            }
                        }
                    }
                    handle_sweep(r) => {
                        if flags & UTIL_PER_PROC != 0 {
                            break
                        }
                        let mutable mi = 0
                        let mutable pi = 0
                        while mi < out[0].length() {
                            if pi < procs.length() - 1 and procs[pi + 1].time < out[0][mi].time {
                                pi += 1
                                continue
                            }
                            out[0][mi].util -= (1 as float) / (procs[pi].n as float)
                            if out[0][mi].util < 0 {
                                out[0][mi].util = 0
                            }
                            mi += 1
                        }
                    }
                }
                {
                    let r = ev.range()
                    if handle_stw(r) {
                        stw += 1
                    } else if handle_sweep(r) {
                        ps[ev.proc()].gc += 1
                    } else if handle_mark_assist(r) {
                        ps[ev.proc()].gc += 1
                        {
                            let g = r.scope.goroutine()
                            if g != NO_GOROUTINE {
                                in_gc[g] = true
                            }
                        }
                    }
                }
            }
            EVENT_RANGE_BEGIN => {
                let r = ev.range()
                if handle_stw(r) {
                    stw += 1
                } else if handle_sweep(r) {
                    ps[ev.proc()].gc += 1
                } else if handle_mark_assist(r) {
                    ps[ev.proc()].gc += 1
                    {
                        let g = r.scope.goroutine()
                        if g != NO_GOROUTINE {
                            in_gc[g] = true
                        }
                    }
                }
            }
            EVENT_RANGE_END => {
                let r = ev.range()
                if handle_stw(r) {
                    stw -= 1
                } else if handle_sweep(r) {
                    ps[ev.proc()].gc -= 1
                } else if handle_mark_assist(r) {
                    ps[ev.proc()].gc -= 1
                    {
                        let g = r.scope.goroutine()
                        if g != NO_GOROUTINE {
                            in_gc.remove(g)
                        }
                    }
                }
            }
            EVENT_STATE_TRANSITION => {
                let st = ev.state_transition()
                if st.resource.kind != RESOURCE_GOROUTINE {
                    break
                }
                let (old, new) = st.goroutine()
                let g = st.resource.goroutine()
                if in_gc[g] or bg_mark[g] {
                    if not old.executing() and new.executing() {
                        ps[ev.proc()].gc += 1
                    } else if old.executing() and not new.executing() {
                        ps[ev.proc()].gc -= 1
                    }
                }
                states[g] = new
            }
            EVENT_LABEL => {
                let l = ev.label()
                if flags & UTIL_BACKGROUND != 0 and strings::has_prefix(l.label, "GC ") and l.label != "GC (idle)" {
                    if not (flags & UTIL_PER_PROC != 0 and l.label == "GC (dedicated)") {
                        bg_mark[ev.goroutine()] = true
                        ps[ev.proc()].gc += 1
                    }
                }
            }
        }
        if flags & UTIL_PER_PROC == 0 {
            if ps.length() == 0 {
                continue
            }
            let mutable gc_ps = 0
            if stw > 0 {
                gc_ps = ps.length()
            } else {
                for i in 0..<ps.length() {
                    if ps[i].gc > 0 {
                        gc_ps += 1
                    }
                }
            }
            let mu = MutatorUtil { time: ev.time() as int64, util: 1 - (gc_ps as float) / (ps.length() as float) }
            out[0] = add_util(out[0], mu)
        } else {
            for i in 0..<ps.length() {
                let p = &ps[i]
                let mutable util = 1.0
                if stw > 0 or p.gc > 0 {
                    util = 0.0
                }
                out[p.series] = add_util(out[p.series], MutatorUtil { time: ev.time() as int64, util: util })
            }
        }
    }
    if last_ev == nil {
        return nil
    }
    let mu = MutatorUtil { time: last_ev.time() as int64, util: 0 }
    for i in 0..<ps.length() {
        out[ps[i].series] = add_util(out[ps[i].series], mu)
    }
    return out
}

function add_util(mutable util: [MutatorUtil], mu: MutatorUtil) -> [MutatorUtil] {
    if util.length() > 0 {
        if mu.util == util[util.length() - 1].util {
            return util
        }
        if mu.time == util[util.length() - 1].time {
            if mu.util < util[util.length() - 1].util {
                util[util.length() - 1] = mu
            }
            return util
        }
    }
    return util.appending(mu)
}

// TotalUtil is total utilization, measured in nanoseconds. This is a
// separate type primarily to distinguish it from mean utilization,
// which is also a float64.
type TotalUtil = float

function total_util_of(mean_util: float, dur: int64) -> TotalUtil {
    return (mean_util * (dur as float)) as TotalUtil
}

// TotalUtil.mean returns the mean utilization over dur.
function (u: TotalUtil).mean(dur: time::Duration) -> float {
    return (u as float) / (dur as float)
}

// An MMUCurve is the minimum mutator utilization curve across
// multiple window sizes.
export struct MMUCurve {
    series: [MmuSeries],
}

struct MmuSeries {
    util: [MutatorUtil],
    sums: [TotalUtil],
    bands: [MmuBand],
    band_dur: int64,
}

struct MmuBand {
    min_util: float,
    cum_util: TotalUtil,
    integrator: Integrator,
}

// new_mmu_curve returns an MMU curve for the given mutator utilization
// function.
export function new_mmu_curve(utils: [[MutatorUtil]]) -> &MMUCurve {
    let mutable series = ([MmuSeries])::with_length(utils.length())
    for (i, util) in utils {
        series[i] = new_mmu_series(util)
    }
    return &MMUCurve { series: series }
}

// bands_per_series_inner is the number of bands to divide each series into.
// This is only changed by tests.
let bands_per_series_inner = 1000

function new_mmu_series(util: [MutatorUtil]) -> MmuSeries {
    let mutable sums = ([TotalUtil])::with_length(util.length())
    let mutable prev = MutatorUtil {}
    let mutable sum: TotalUtil = 0.0
    for (j, u) in util {
        sum += total_util_of(prev.util, u.time - prev.time)
        sums[j] = sum
        prev = u
    }
    let mutable num_bands = bands_per_series_inner
    if num_bands > util.length() {
        num_bands = util.length()
    }
    let dur = util[util.length() - 1].time - util[0].time
    let mutable band_dur = (dur + (num_bands as int64) - 1) / (num_bands as int64)
    if band_dur < 1 {
        band_dur = 1
    }
    let mutable bands = ([MmuBand])::with_length(num_bands + 1)
    let mutable s = MmuSeries { util: util, sums: sums, bands: bands, band_dur: band_dur }
    let mutable left_sum = Integrator { u: &s, pos: 0 }
    for i in 0..<bands.length() {
        let (start_time, end_time) = s.band_time(i)
        let cum_util = left_sum.advance(start_time)
        let pred_idx = left_sum.pos
        let mutable min_util = 1.0
        {
            let mutable i = pred_idx
            while i < util.length() and util[i].time < end_time {
                min_util = math::min(min_util, util[i].util)
                i += 1
            }
        }
        bands[i] = MmuBand { min_util: min_util, cum_util: cum_util, integrator: left_sum }
    }
    return s
}

function (s: &MmuSeries).band_time(i: integer) -> (int64, int64) {
    let mutable start: int64 = 0
    let mutable end: int64 = 0
    start = (i as int64) * s.band_dur + s.util[0].time
    end = start + s.band_dur
    return (start, end)
}

struct BandUtil {
    series: integer,
    i: integer,
    util_bound: float,
}

type BandUtilHeap = [BandUtil]

export function (h: BandUtilHeap).len() -> integer {
    return h.length()
}

export function (h: BandUtilHeap).less(i: integer, j: integer) -> boolean {
    return h[i].util_bound < h[j].util_bound
}

export function (mutable h: BandUtilHeap).swap(i: integer, j: integer) {
    (h[i], h[j]) = (h[j], h[i])
}

export function (mutable h: &BandUtilHeap).push(x: any) {
    *h = (*h).appending(assert_as<BandUtil>(x))
}

export function (mutable h: &BandUtilHeap).pop() -> any {
    let x = (*h)[(*h).length() - 1]
    *h = (*h)[..<(*h).length() - 1]
    return x
}

// UtilWindow is a specific window at Time.
export struct UtilWindow {
    export time: int64,
    export mutator_util: float,
}

type UtilHeap = [UtilWindow]

export function (h: UtilHeap).len() -> integer {
    return h.length()
}

export function (h: UtilHeap).less(i: integer, j: integer) -> boolean {
    if h[i].mutator_util != h[j].mutator_util {
        return h[i].mutator_util > h[j].mutator_util
    }
    return h[i].time > h[j].time
}

export function (mutable h: UtilHeap).swap(i: integer, j: integer) {
    (h[i], h[j]) = (h[j], h[i])
}

export function (mutable h: &UtilHeap).push(x: any) {
    *h = (*h).appending(assert_as<UtilWindow>(x))
}

export function (mutable h: &UtilHeap).pop() -> any {
    let x = (*h)[(*h).length() - 1]
    *h = (*h)[..<(*h).length() - 1]
    return x
}

// An accumulator takes a windowed mutator utilization function and
// tracks various statistics for that function.
struct Accumulator {
    mmu: float,
    bound: float,
    n_worst: integer,
    w_heap: UtilHeap,
    mud: &Mud,
    precise_mass: float,
    last_time: int64,
    last_mu: float,
}

// Accumulator.reset_time declares a discontinuity in the windowed mutator
// utilization function by resetting the current time.
function (mutable acc: &Accumulator).reset_time() {
    acc.last_time = math::MAX_INT64
}

// Accumulator.add_mu adds a point to the windowed mutator utilization function at
// (time, mu). This must be called for monotonically increasing values
// of time.
// It returns true if further calls to addMU would be pointless.
function (mutable acc: &Accumulator).add_mu(time: int64, mu: float, window: time::Duration) -> boolean {
    if mu < acc.mmu {
        acc.mmu = mu
    }
    acc.bound = acc.mmu
    if acc.n_worst == 0 {
        return mu == 0
    }
    if acc.w_heap.length() < acc.n_worst or mu < acc.w_heap[0].mutator_util {
        for (i, ui) in acc.w_heap {
            if time + (window as int64) > ui.time and ui.time + (window as int64) > time {
                if ui.mutator_util <= mu {
                    jump 'keep
                } else {
                    heap::remove(&acc.w_heap, i)
                    break
                }
            }
        }
        heap::push(&acc.w_heap, UtilWindow { time: time, mutator_util: mu })
        if acc.w_heap.length() > acc.n_worst {
            heap::pop(&acc.w_heap)
        }
        label 'keep:
    }
    if acc.w_heap.length() < acc.n_worst {
        acc.bound = 1.0
    } else {
        acc.bound = math::max(acc.bound, acc.w_heap[0].mutator_util)
    }
    if acc.mud != nil {
        if acc.last_time != math::MAX_INT64 {
            acc.mud.add(acc.last_mu, mu, (time - acc.last_time) as float)
        }
        (acc.last_time, acc.last_mu) = (time, mu)
        {
            let (_, mud_bound, ok) = acc.mud.approx_inv_cumulative_sum()
            if ok {
                acc.bound = math::max(acc.bound, mud_bound)
            } else {
                acc.bound = 1
            }
        }
        return false
    }
    return acc.w_heap.length() == acc.n_worst and acc.w_heap[0].mutator_util == 0
}

// MMUCurve.mmu returns the minimum mutator utilization for the given time
// window. This is the minimum utilization for all windows of this
// duration across the execution. The returned value is in the range
// [0, 1].
export function (mutable c: &MMUCurve).mmu(window: time::Duration) -> float {
    let mutable acc = Accumulator { mmu: 1.0, bound: 1.0 }
    c.mmu_inner(window, &acc)
    return acc.mmu
}

// MMUCurve.examples returns n specific examples of the lowest mutator
// utilization for the given window size. The returned windows will be
// disjoint (otherwise there would be a huge number of
// mostly-overlapping windows at the single lowest point). There are
// no guarantees on which set of disjoint windows this returns.
export function (mutable c: &MMUCurve).examples(window: time::Duration, n: integer) -> [UtilWindow] {
    let mutable acc = Accumulator { mmu: 1.0, bound: 1.0, n_worst: n }
    c.mmu_inner(window, &acc)
    sort::sort(sort::reverse(acc.w_heap))
    return acc.w_heap as [UtilWindow]
}

// MMUCurve.mud returns mutator utilization distribution quantiles for the
// given window size.
// The mutator utilization distribution is the distribution of mean
// mutator utilization across all windows of the given window size in
// the trace.
// The minimum mutator utilization is the minimum (0th percentile) of
// this distribution. (However, if only the minimum is desired, it's
// more efficient to use the MMU method.)
export function (mutable c: &MMUCurve).mud(window: time::Duration, quantiles: [float]) -> [float] {
    if quantiles.length() == 0 {
        return ([float])::with_length(0)
    }
    let mutable max_q = quantiles[0]
    for q in quantiles {
        if q > max_q {
            max_q = q
        }
    }
    let mutable duration: int64 = 0
    for s in c.series {
        let duration1 = s.util[s.util.length() - 1].time - s.util[0].time
        if duration1 >= window as int64 {
            duration += duration1 - (window as int64)
        }
    }
    let q_mass = (duration as float) * max_q
    let mutable acc = Accumulator { mmu: 1.0, bound: 1.0, precise_mass: q_mass, mud: &Mud {} }
    acc.mud.set_track_mass(q_mass)
    c.mmu_inner(window, &acc)
    let mutable out = ([float])::with_length(quantiles.length())
    for i in 0..<out.length() {
        let (mutable mu, _) = acc.mud.inv_cumulative_sum((duration as float) * quantiles[i])
        if math::is_nan(mu) {
            mu = acc.mmu
        }
        out[i] = mu
    }
    return out
}

function (mutable c: &MMUCurve).mmu_inner(window: time::Duration, mutable acc: &Accumulator) {
    if window <= 0 {
        acc.mmu = 0
        return
    }
    let mutable band_u: BandUtilHeap = nil
    let mutable windows = ([time::Duration])::with_length(c.series.length())
    for (i, s) in c.series {
        windows[i] = window
        {
            let max = (s.util[s.util.length() - 1].time - s.util[0].time) as time::Duration
            if window > max {
                windows[i] = max
            }
        }
        let band_u1 = s.mk_band_util(i, windows[i]) as BandUtilHeap
        if band_u == nil {
            band_u = band_u1
        } else {
            band_u = band_u.extend(band_u1)
        }
    }
    heap::init(&band_u)
    while band_u.length() > 0 and band_u[0].util_bound < acc.bound {
        let i = band_u[0].series
        c.series[i].band_mmu(band_u[0].i, windows[i], acc)
        heap::pop(&band_u)
    }
}

function (c: &MmuSeries).mk_band_util(series: integer, window: time::Duration) -> [BandUtil] {
    let min_bands = (((window as int64) + c.band_dur - 1) / c.band_dur) as integer
    let max_bands = (((window as int64) + 2 * (c.band_dur - 1)) / c.band_dur) as integer
    if window > 1 and max_bands < 2 {
        panic("maxBands < 2")
    }
    let tail_dur = (window as int64) % c.band_dur
    let mutable n_util = c.bands.length() - max_bands + 1
    if n_util < 0 {
        n_util = 0
    }
    let mutable band_u = ([BandUtil])::with_length(n_util)
    for i in 0..<band_u.length() {
        let mutable util: TotalUtil = 0.0
        let l = c.bands[i].min_util
        let r1 = c.bands[i + min_bands - 1].min_util
        let r2 = c.bands[i + max_bands - 1].min_util
        let min_band = math::min(l, math::min(r1, r2))
        if min_bands == 1 {
            util += total_util_of(min_band, window as int64)
        } else {
            util += total_util_of(min_band, c.band_dur)
            let mutable mid_band = 0.0
            when {
                min_band == l => {
                    mid_band = math::min(r1, r2)
                }
                min_band == r1 => {
                    mid_band = math::min(l, r2)
                }
                min_band == r2 => {
                    mid_band = math::min(l, r1)
                }
            }
            util += total_util_of(mid_band, tail_dur)
        }
        if min_bands > 2 {
            util += c.bands[i + min_bands - 1].cum_util - c.bands[i + 1].cum_util
        }
        band_u[i] = BandUtil { series: series, i: i, util_bound: util.mean(window) }
    }
    return band_u
}

// MmuSeries.band_mmu computes the precise minimum mutator utilization for
// windows with a left edge in band bandIdx.
function (mutable c: &MmuSeries).band_mmu(band_idx: integer, window: time::Duration, mutable acc: &Accumulator) {
    let util = c.util
    let mutable left = c.bands[band_idx].integrator
    let mutable right = left
    let (mutable time, mutable end_time) = c.band_time(band_idx)
    {
        let util_end = util[util.length() - 1].time - (window as int64)
        if util_end < end_time {
            end_time = util_end
        }
    }
    acc.reset_time()
    loop {
        let mu = (right.advance(time + (window as int64)) - left.advance(time)).mean(window)
        if acc.add_mu(time, mu, window) {
            break
        }
        if time == end_time {
            break
        }
        let min_time = time + (((mu - acc.bound) * (window as float)) as int64)
        {
            let t1 = left.next(time)
            let t2 = right.next(time + (window as int64)) - (window as int64)
            if t1 < t2 {
                time = t1
            } else {
                time = t2
            }
        }
        if time < min_time {
            time = min_time
        }
        if time >= end_time {
            time = end_time
        }
    }
}

// An integrator tracks a position in a utilization function and
// integrates it.
struct Integrator {
    u: &MmuSeries,
    pos: integer,
}

// Integrator.advance returns the integral of the utilization function from 0 to
// time. advance must be called on monotonically increasing values of
// times.
function (mutable in: &Integrator).advance(time: int64) -> TotalUtil {
    let util = in.u.util
    let mutable pos = in.pos
    // Advance pos until pos+1 is time's strict successor (making
    // pos time's non-strict predecessor).
    // Very often, this will be nearby, so we optimize that case,
    // but it may be arbitrarily far away, so we handled that
    // efficiently, too.
    const MAX_SEQ = 8
    if pos + MAX_SEQ < util.length() and util[pos + MAX_SEQ].time > time {
        while pos + 1 < util.length() and util[pos + 1].time <= time {
            pos += 1
        }
    } else {
        let mutable l = pos
        let mutable r = util.length()
        while l < r {
            let h = (((l + r) as uint) >> 1) as integer
            if util[h].time <= time {
                l = h + 1
            } else {
                r = h
            }
        }
        pos = l - 1
    }
    in.pos = pos
    let mutable partial: TotalUtil = 0.0
    if time != util[pos].time {
        partial = total_util_of(util[pos].util, time - util[pos].time)
    }
    return in.u.sums[pos] + partial
}

// Integrator.next returns the smallest time t' > time of a change in the
// utilization function.
function (in: &Integrator).next(time: int64) -> int64 {
    for u in in.u.util[in.pos..] {
        if u.time > time {
            return u.time
        }
    }
    return (1 << 63) - 1
}

function is_gcstw(r: Range) -> boolean {
    return strings::has_prefix(r.name, "stop-the-world") and strings::contains(r.name, "GC")
}

function is_gc_mark_assist(r: Range) -> boolean {
    return r.name == "GC mark assist"
}

function is_gc_sweep(r: Range) -> boolean {
    return r.name == "GC incremental sweep"
}
