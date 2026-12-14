// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/mud.go
module trace

import cmp
import math
import slices

// Mud is an updatable mutator utilization distribution.
// This is a continuous distribution of duration over mutator
// utilization. For example, the integral from mutator utilization a
// to b is the total duration during which the mutator utilization was
// in the range [a, b].
// This distribution is *not* normalized (it is not a probability
// distribution). This makes it easier to work with as it's being
// updated.
// It is represented as the sum of scaled uniform distribution
// functions and Dirac delta functions (which are treated as
// degenerate uniform distributions).
struct Mud {
    sorted: [Edge],
    unsorted: [Edge],
    track_mass: float,
    track_bucket: integer,
    track_sum: float,
    hist: [float; MUD_DEGREE],
}

// MUD_DEGREE is the number of buckets in the MUD summary
// histogram.
const MUD_DEGREE = 1024

struct Edge {
    x: float,
    delta: float,
    dirac: float,
}

// Mud.add adds a uniform function over [l, r] scaled so the total weight
// of the uniform is area. If l==r, this adds a Dirac delta function.
function (mutable d: &Mud).add(mutable l: float, mutable r: float, area: float) {
    if area == 0 {
        return
    }
    if r < l {
        (l, r) = (r, l)
    }
    if l == r {
        d.unsorted = d.unsorted.appending(Edge { x: l, delta: 0, dirac: area })
    } else {
        let delta = area / (r - l)
        d.unsorted = d.unsorted.appending_all([Edge { x: l, delta: delta, dirac: 0 }, Edge { x: r, delta: -delta, dirac: 0 }])
    }
    let mutable h = &d.hist
    let (lb_float, mutable lf) = math::modf(l * MUD_DEGREE)
    let mutable lb = lb_float as integer
    if lb >= MUD_DEGREE {
        (lb, lf) = (MUD_DEGREE - 1, 1)
    }
    if l == r {
        h[lb] += area
    } else {
        let (rb_float, mutable rf) = math::modf(r * MUD_DEGREE)
        let mutable rb = rb_float as integer
        if rb >= MUD_DEGREE {
            (rb, rf) = (MUD_DEGREE - 1, 1)
        }
        if lb == rb {
            h[lb] += area
        } else {
            let per_bucket = area / (r - l) / MUD_DEGREE
            h[lb] += per_bucket * (1 - lf)
            h[rb] += per_bucket * rf
            {
                let mutable i = lb + 1
                while i < rb {
                    h[i] += per_bucket
                    i += 1
                }
            }
        }
    }
    {
        let thresh = (d.track_bucket as float) / MUD_DEGREE
        if l < thresh {
            if r < thresh {
                d.track_sum += area
            } else {
                d.track_sum += area * (thresh - l) / (r - l)
            }
            if d.track_sum >= d.track_mass {
                d.set_track_mass(d.track_mass)
            }
        }
    }
}

// Mud.set_track_mass sets the mass to track the inverse cumulative sum for.
// Specifically, mass is a cumulative duration, and the mutator
// utilization bounds for this duration can be queried using
// approxInvCumulativeSum.
function (mutable d: &Mud).set_track_mass(mass: float) {
    d.track_mass = mass
    let mutable sum = 0.0
    for (i, val) in d.hist[..] {
        let new_sum = sum + val
        if new_sum > mass {
            d.track_bucket = i
            d.track_sum = sum
            return
        }
        sum = new_sum
    }
    d.track_bucket = d.hist.length()
    d.track_sum = sum
}

// Mud.approx_inv_cumulative_sum is like invCumulativeSum, but specifically
// operates on the tracked mass and returns an upper and lower bound
// approximation of the inverse cumulative sum.
// The true inverse cumulative sum will be in the range [lower, upper).
function (d: &Mud).approx_inv_cumulative_sum() -> (float, float, boolean) {
    if d.track_bucket == d.hist.length() {
        return (math::nan(), math::nan(), false)
    }
    return ((d.track_bucket as float) / MUD_DEGREE, ((d.track_bucket + 1) as float) / MUD_DEGREE, true)
}

// Mud.inv_cumulative_sum returns x such that the integral of d from -∞ to x
// is y. If the total weight of d is less than y, it returns the
// maximum of the distribution and false.
// Specifically, y is a cumulative duration, and invCumulativeSum
// returns the mutator utilization x such that at least y time has
// been spent with mutator utilization <= x.
function (mutable d: &Mud).inv_cumulative_sum(y: float) -> (float, boolean) {
    if d.sorted.length() == 0 and d.unsorted.length() == 0 {
        return (math::nan(), false)
    }
    let edges = d.unsorted
    slices::sort_func(edges, function(a: Edge, b: Edge) -> integer {
        return cmp::compare(a.x, b.x)
    })
    d.unsorted = nil
    if d.sorted == nil {
        d.sorted = edges
    } else {
        let old_sorted = d.sorted
        let mutable new_sorted = ([Edge])::with_length(old_sorted.length() + edges.length())
        let mutable i = 0
        let mutable j = 0
        for o in 0..<new_sorted.length() {
            if i >= old_sorted.length() {
                new_sorted[o..].copy_from(edges[j..])
                break
            } else if j >= edges.length() {
                new_sorted[o..].copy_from(old_sorted[i..])
                break
            } else if old_sorted[i].x < edges[j].x {
                new_sorted[o] = old_sorted[i]
                i += 1
            } else {
                new_sorted[o] = edges[j]
                j += 1
            }
        }
        d.sorted = new_sorted
    }
    let mutable csum = 0.0
    let mutable rate = 0.0
    let mutable prev_x = 0.0
    for e in d.sorted {
        let mutable new_csum = csum + (e.x - prev_x) * rate
        if new_csum >= y {
            if rate == 0 {
                return (e.x, true)
            }
            return ((y - csum) / rate + prev_x, true)
        }
        new_csum += e.dirac
        if new_csum >= y {
            return (e.x, true)
        }
        (csum, prev_x) = (new_csum, e.x)
        rate += e.delta
    }
    return (prev_x, false)
}
