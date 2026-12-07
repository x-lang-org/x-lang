// flood Kernel — 6-connected BFS labelling of a 128^3 grid at ~30% fill.
//
// Mirrors c/flood.c: the same occupancy rule ((mix64(i) & 255) < 77), the
// same six-neighbour order, and the same label/count checksum folding.
import xlib.hash
import xlib.bench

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
    let mutable i = 0
    while i < CELLS {
        label[i] = 0
        i = i + 1
    }
    let mutable h = 0
    let mutable next_label = 0
    let mutable seed = 0
    while seed < CELLS {
        if solid[seed] == 1 and label[seed] == 0 {
            next_label = next_label + 1
            label[seed] = next_label
            let mutable qhead = 0
            let mutable qtail = 0
            queue[qtail] = seed
            qtail = qtail + 1
            let mutable count = 0
            while qhead < qtail {
                let cell = queue[qhead]
                qhead = qhead + 1
                count = count + 1
                let z = cell % N
                let y = (cell / N) % N
                let x = cell / (N * N)
                // six neighbours in the same fixed order as the C reference
                // Six neighbours in the same fixed order as the C reference.
                // Each check is written out so no per-cell array is built.
                if x > 0 {
                    let c = cell - N * N
                    if solid[c] == 1 and label[c] == 0 {
                        label[c] = next_label
                        queue[qtail] = c
                        qtail = qtail + 1
                    }
                }
                if x + 1 < N {
                    let c = cell + N * N
                    if solid[c] == 1 and label[c] == 0 {
                        label[c] = next_label
                        queue[qtail] = c
                        qtail = qtail + 1
                    }
                }
                if y > 0 {
                    let c = cell - N
                    if solid[c] == 1 and label[c] == 0 {
                        label[c] = next_label
                        queue[qtail] = c
                        qtail = qtail + 1
                    }
                }
                if y + 1 < N {
                    let c = cell + N
                    if solid[c] == 1 and label[c] == 0 {
                        label[c] = next_label
                        queue[qtail] = c
                        qtail = qtail + 1
                    }
                }
                if z > 0 {
                    let c = cell - 1
                    if solid[c] == 1 and label[c] == 0 {
                        label[c] = next_label
                        queue[qtail] = c
                        qtail = qtail + 1
                    }
                }
                if z + 1 < N {
                    let c = cell + 1
                    if solid[c] == 1 and label[c] == 0 {
                        label[c] = next_label
                        queue[qtail] = c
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
    let mutable i = 0
    // solid stores 1 for solid, 0 for empty; queue/label pre-sized.
    while i < CELLS {
        if (mix64(i) & 255) < 77 {
            f.solid.push(1)
        } else {
            f.solid.push(0)
        }
        f.queue.push(0)
        f.label.push(0)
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
