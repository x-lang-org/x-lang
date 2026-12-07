// flood Kernel — 6-connected BFS labelling of a 128^3 grid at ~30% fill.
//
// Mirrors c/flood.c: the same occupancy rule ((mix64(i) & 255) < 77), the
// same six-neighbour order, and the same label/count checksum folding.
import xlib.hash
import xlib.bench
import std.array

const N = 128
const CELLS = N * N * N

class FloodState {
    public let mutable solid: [integer]
    public let mutable queue: [integer]
    public let mutable label: [integer]

    public new() {
        this.solid = [] as [integer]
        this.queue = [] as [integer]
        this.label = [] as [integer]
    }
}

function run(f: FloodState) -> integer {
    let solid = f.solid
    let queue = f.queue
    let label = f.label
    // Reset one array instead of two: 0 = empty cell, 1 = solid and
    // unlabelled, k+1 = label k. The BFS then probes a single stream.
    let mutable i = 0
    while i < CELLS {
        unsafe { x_list_set_int_unchecked(label, i, x_list_get_int_unchecked(solid, i)) }
        i = i + 1
    }
    let mutable h = 0
    let mutable next_label = 0
    let mutable seed = 0
    while seed < CELLS {
        let mut la = 0
        unsafe { la = x_list_get_int_unchecked(label, seed) }
        if la == 1 {
            next_label = next_label + 1
            unsafe { x_list_set_int_unchecked(label, seed, next_label + 1) }
            let mutable qhead = 0
            let mutable qtail = 0
            unsafe { x_list_set_int_unchecked(queue, qtail, seed) }
            qtail = qtail + 1
            let mutable count = 0
            while qhead < qtail {
                let mut cell = 0
                unsafe { cell = x_list_get_int_unchecked(queue, qhead) }
                qhead = qhead + 1
                count = count + 1
                let z = cell % N
                let y = (cell / N) % N
                let x = cell / (N * N)
                // Six neighbours in the same fixed order as the C reference.
                // Every edge test proves its slot index, so the six probes
                // are explicit unchecked accesses.
                let mut c = 0
                let mut la = 0
                if x > 0 {
                    c = cell - N * N
                    unsafe { la = x_list_get_int_unchecked(label, c) }
                    if la == 1 {
                        unsafe {
                            x_list_set_int_unchecked(label, c, next_label + 1)
                            x_list_set_int_unchecked(queue, qtail, c)
                        }
                        qtail = qtail + 1
                    }
                }
                if x + 1 < N {
                    c = cell + N * N
                    unsafe { la = x_list_get_int_unchecked(label, c) }
                    if la == 1 {
                        unsafe {
                            x_list_set_int_unchecked(label, c, next_label + 1)
                            x_list_set_int_unchecked(queue, qtail, c)
                        }
                        qtail = qtail + 1
                    }
                }
                if y > 0 {
                    c = cell - N
                    unsafe { la = x_list_get_int_unchecked(label, c) }
                    if la == 1 {
                        unsafe {
                            x_list_set_int_unchecked(label, c, next_label + 1)
                            x_list_set_int_unchecked(queue, qtail, c)
                        }
                        qtail = qtail + 1
                    }
                }
                if y + 1 < N {
                    c = cell + N
                    unsafe { la = x_list_get_int_unchecked(label, c) }
                    if la == 1 {
                        unsafe {
                            x_list_set_int_unchecked(label, c, next_label + 1)
                            x_list_set_int_unchecked(queue, qtail, c)
                        }
                        qtail = qtail + 1
                    }
                }
                if z > 0 {
                    c = cell - 1
                    unsafe { la = x_list_get_int_unchecked(label, c) }
                    if la == 1 {
                        unsafe {
                            x_list_set_int_unchecked(label, c, next_label + 1)
                            x_list_set_int_unchecked(queue, qtail, c)
                        }
                        qtail = qtail + 1
                    }
                }
                if z + 1 < N {
                    c = cell + 1
                    unsafe { la = x_list_get_int_unchecked(label, c) }
                    if la == 1 {
                        unsafe {
                            x_list_set_int_unchecked(label, c, next_label + 1)
                            x_list_set_int_unchecked(queue, qtail, c)
                        }
                        qtail = qtail + 1
                    }
                }
            }
            let hi = next_label << 32
            h = hash_add(h, hi | count)
        }
        seed = seed + 1
    }
    hash_add(h, next_label)
}

function main() -> integer {
    let f = FloodState()
    // One allocation per array, then straight-line fills whose index is the
    // loop variable (no per-element bounds test).
    f.solid = array_filled_int(CELLS, 0)
    f.queue = array_filled_int(CELLS, 0)
    f.label = array_filled_int(CELLS, 0)
    let solid = f.solid
    let mut i = 0
    while i < CELLS {
        let mut v = i
        v = v ^ (v >> 30)
        v = v * 0xbf58476d1ce4e5b9
        v = v ^ (v >> 27)
        v = v * 0x94d049bb133111eb
        v = v ^ (v >> 31)
        if (v & 255) < 77 {
            solid[i] = 1
        }
        i = i + 1
    }
    let n = reps()
    let mutable check = run(f)
    let times = [] as [integer]
    let mutable r = 0
    while r < n {
        let t0 = now_ns()
        check = run(f)
        let t1 = now_ns()
        times.push(t1 - t0)
        r = r + 1
    }
    sort_times(times)
    report("flood", min_time(times), median_time(times), check)
    0
}
