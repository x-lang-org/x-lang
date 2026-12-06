// sweep Kernel — sort-and-sweep broadphase over 16384 boxes.
//
// Mirrors c/sweep.c: boxes project onto x, the stable merge sort orders
// endpoints by lo_x, and the sweep counts y/z overlaps. Float inputs and the
// sort order are identical across languages.
import xlib.hash
import xlib.bench

const BOXES = 16384

class SweepState {
    public let mutable lo_x: [float]
    public let mutable lo_y: [float]
    public let mutable lo_z: [float]
    public let mutable hi_x: [float]
    public let mutable hi_y: [float]
    public let mutable hi_z: [float]
    public new() {
        this.lo_x = [] as [float]
        this.lo_y = [] as [float]
        this.lo_z = [] as [float]
        this.hi_x = [] as [float]
        this.hi_y = [] as [float]
        this.hi_z = [] as [float]
    }
}

function merge_sort(lo_x: [float], idx: [integer], tmp: [integer], start: integer, n: integer) -> unit {
    if n <= 1 {
        return
    }
    let mid = n / 2
    merge_sort(lo_x, idx, tmp, start, mid)
    merge_sort(lo_x, idx, tmp, start + mid, n - mid)
    let mut i = 0
    let mut j = mid
    let mut k = 0
    while i < mid and j < n {
        if lo_x[idx[start + i]] <= lo_x[idx[start + j]] {
            tmp[start + k] = idx[start + i]
            i = i + 1
            k = k + 1
        } else {
            tmp[start + k] = idx[start + j]
            j = j + 1
            k = k + 1
        }
    }
    while i < mid {
        tmp[start + k] = idx[start + i]
        i = i + 1
        k = k + 1
    }
    while j < n {
        tmp[start + k] = idx[start + j]
        j = j + 1
        k = k + 1
    }
    let mut m = 0
    while m < n {
        idx[start + m] = tmp[start + m]
        m = m + 1
    }
}

function run(state: SweepState) -> integer {
    let lo_x = state.lo_x
    let lo_y = state.lo_y
    let lo_z = state.lo_z
    let hi_x = state.hi_x
    let hi_y = state.hi_y
    let hi_z = state.hi_z
    let order = [] as [integer]
    let tmp = [] as [integer]
    let mut i = 0
    while i < BOXES {
        order.push(i)
        tmp.push(0)
        i = i + 1
    }
    merge_sort(lo_x, order, tmp, 0, BOXES)
    let mut h = 0
    let mut overlaps = 0
    let mut a = 0
    while a < BOXES {
        let ia = order[a]
        let mut b = a + 1
        let mut cont = true
        while b < BOXES and cont {
            let ib = order[b]
            if lo_x[ib] > hi_x[ia] {
                cont = false
            } else {
                if lo_y[ib] <= hi_y[ia] and hi_y[ib] >= lo_y[ia] and lo_z[ib] <= hi_z[ia] and hi_z[ib] >= lo_z[ia] {
                    overlaps = overlaps + 1
                    if (overlaps & 1023) == 0 {
                        h = hash_add(h, (ia << 32) | ib)
                    }
                }
                b = b + 1
            }
        }
        a = a + 1
    }
    h = hash_add(h, overlaps)
    i = 0
    while i < BOXES {
        h = hash_add(h, order[i])
        i = i + 1024
    }
    h
}

function main() -> integer {
    let state = SweepState()
    let mut i = 0
    while i < BOXES {
        let hv = mix64(i ^ 0x5e57)
        let cx = (hv & 1023) as float * 0.25
        let cy = ((hv >> 10) & 1023) as float * 0.25
        let cz = ((hv >> 20) & 1023) as float * 0.25
        let ex = 0.25 + ((hv >> 30) & 31) as float * 0.125
        let ey = 0.25 + ((hv >> 35) & 31) as float * 0.125
        let ez = 0.25 + ((hv >> 40) & 31) as float * 0.125
        state.lo_x.push(cx - ex)
        state.hi_x.push(cx + ex)
        state.lo_y.push(cy - ey)
        state.hi_y.push(cy + ey)
        state.lo_z.push(cz - ez)
        state.hi_z.push(cz + ez)
        i = i + 1
    }
    let n = reps()
    let mut check = run(state)
    let times = [] as [integer]
    let mut r = 0
    while r < n {
        let t0 = now_ns()
        check = run(state)
        let t1 = now_ns()
        times.push(t1 - t0)
        r = r + 1
    }
    sort_times(times)
    report("sweep", min_time(times), median_time(times), check)
    0
}
