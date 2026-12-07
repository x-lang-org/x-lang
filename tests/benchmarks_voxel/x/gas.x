// gas Kernel — 4 substeps of a particle gas solver over 8192 particles and
// 4 stirring boxes.
//
// Mirrors c/gas.c: spatial hash rebuilt each substep (cell size 2 units),
// 27-cell neighbour pressure, box pushes, position integration. Folds
// position sums and a velocity sample by float bit pattern.
//
// State is structure-of-arrays over flat [float]/[integer] lists. The hash
// order is built by a stable counting sort instead of an insertion sort, and
// each neighbour cell is visited through its contiguous run of the sorted
// order: both produce exactly the order the reference's linear scan visits
// (sorted ascending, stable within a cell), so the floating-point folds stay
// bit-identical.
import xlib.hash
import xlib.bench

const PARTICLES = 8192
const BOXES = 4
const SUBSTEPS = 4
const CELL = 2
const GRID = 96
const CELLS = GRID * GRID * GRID

class GasState {
    public let mutable pos: [float]
    public let mutable vel: [float]
    public let mutable cell: [integer]
    public let mutable sorted: [integer]
    public let mutable boxpos: [float]
    public let mutable count: [integer]
    public let mutable start: [integer]
    public let mutable cursor: [integer]
    public new() {
        this.pos = [] as [float]
        this.vel = [] as [float]
        this.cell = [] as [integer]
        this.sorted = [] as [integer]
        this.boxpos = [] as [float]
        this.count = [] as [integer]
        this.start = [] as [integer]
        this.cursor = [] as [integer]
    }
}

function run(state: GasState) -> integer {
    let pos = state.pos
    let vel = state.vel
    let cell = state.cell
    let sorted = state.sorted
    let boxpos = state.boxpos
    let count = state.count
    let start = state.start
    let cursor = state.cursor
    // Restore the initial state.
    let mut i = 0
    while i < PARTICLES {
        let hv = mix64(i ^ 0x6a5)
        pos[i * 3] = (hv & 1023) as float * 0.1875 - 96.0
        pos[i * 3 + 1] = ((hv >> 10) & 1023) as float * 0.1875 - 96.0
        pos[i * 3 + 2] = ((hv >> 20) & 1023) as float * 0.1875 - 96.0
        vel[i * 3] = ((hv >> 30) & 31) as float * 0.01 - 0.15
        vel[i * 3 + 1] = ((hv >> 35) & 31) as float * 0.01 - 0.15
        vel[i * 3 + 2] = ((hv >> 40) & 31) as float * 0.01 - 0.15
        i = i + 1
    }
    let mut b = 0
    while b < BOXES {
        boxpos[b * 3] = 0.0
        boxpos[b * 3 + 1] = (b as float) * 8.0 - 12.0
        boxpos[b * 3 + 2] = 0.0
        b = b + 1
    }
    let mut h = 0
    let mut sub = 0
    while sub < SUBSTEPS {
        // Cell ids and their histogram.
        i = 0
        while i < CELLS {
            count[i] = 0
            i = i + 1
        }
        i = 0
        while i < PARTICLES {
            let p3 = i * 3
            let mut cx = ((pos[p3] + 96.0) / (CELL as float)) as integer
            let mut cy = ((pos[p3 + 1] + 96.0) / (CELL as float)) as integer
            let mut cz = ((pos[p3 + 2] + 96.0) / (CELL as float)) as integer
            if cx < 0 { cx = 0 }
            if cy < 0 { cy = 0 }
            if cz < 0 { cz = 0 }
            if cx >= GRID { cx = GRID - 1 }
            if cy >= GRID { cy = GRID - 1 }
            if cz >= GRID { cz = GRID - 1 }
            let ci = (cz * GRID + cy) * GRID + cx
            cell[i] = ci
            count[ci] = count[ci] + 1
            i = i + 1
        }
        // Prefix sums: start[c] is the first slot of cell c in sorted order.
        let mut acc = 0
        let mut c = 0
        while c < CELLS {
            start[c] = acc
            cursor[c] = acc
            acc = acc + count[c]
            c = c + 1
        }
        start[CELLS] = acc
        // Stable placement: ascending particle index within each cell, the
        // same order the reference's stable insertion sort produces.
        i = 0
        while i < PARTICLES {
            let ci = cell[i]
            let at = cursor[ci]
            cursor[ci] = at + 1
            sorted[at] = i
            i = i + 1
        }
        // Neighbour pressure from the 27 surrounding cells.
        let mut s = 0
        while s < PARTICLES {
            let idx = sorted[s]
            let ci = cell[idx]
            let cx = ci % GRID
            let cy = (ci / GRID) % GRID
            let cz = ci / (GRID * GRID)
            let ip = idx * 3
            let ix = pos[ip]
            let iy = pos[ip + 1]
            let iz = pos[ip + 2]
            let mut px = 0.0
            let mut py = 0.0
            let mut pz = 0.0
            let mut dz = 0 - 1
            while dz <= 1 {
                let mut dy = 0 - 1
                while dy <= 1 {
                    let mut dx = 0 - 1
                    while dx <= 1 {
                        let nx = cx + dx
                        let ny = cy + dy
                        let nz = cz + dz
                        if nx >= 0 and ny >= 0 and nz >= 0 and nx < GRID and ny < GRID and nz < GRID {
                            let nc = (nz * GRID + ny) * GRID + nx
                            let qend = start[nc + 1]
                            let mut q = start[nc]
                            while q < qend {
                                let j2 = sorted[q]
                                if j2 != idx {
                                    let jp = j2 * 3
                                    let dx2 = pos[jp] - ix
                                    let dy2 = pos[jp + 1] - iy
                                    let dz2 = pos[jp + 2] - iz
                                    let len2 = dx2 * dx2 + dy2 * dy2 + dz2 * dz2
                                    if len2 > 1e-9 and len2 < 4.0 {
                                        let f = 0.05 / (len2 + 0.5)
                                        px = px - dx2 * f
                                        py = py - dy2 * f
                                        pz = pz - dz2 * f
                                    }
                                }
                                q = q + 1
                            }
                        }
                        dx = dx + 1
                    }
                    dy = dy + 1
                }
                dz = dz + 1
            }
            vel[ip] = vel[ip] + px
            vel[ip + 1] = vel[ip + 1] + py
            vel[ip + 2] = vel[ip + 2] + pz
            s = s + 1
        }
        // Stirring boxes push particles out of their volumes.
        b = 0
        while b < BOXES {
            let bx = boxpos[b * 3]
            let by = boxpos[b * 3 + 1]
            let bz = boxpos[b * 3 + 2]
            i = 0
            while i < PARTICLES {
                let p3 = i * 3
                let dx2 = pos[p3] - bx
                let dy2 = pos[p3 + 1] - by
                let dz2 = pos[p3 + 2] - bz
                let ax = fabs(dx2)
                let ay = fabs(dy2)
                let az = fabs(dz2)
                if ax < 2.0 and ay < 2.0 and az < 2.0 {
                    vel[p3] = vel[p3] + dx2 * 0.05
                    vel[p3 + 1] = vel[p3 + 1] + dy2 * 0.05
                    vel[p3 + 2] = vel[p3 + 2] + dz2 * 0.05
                }
                i = i + 1
            }
            b = b + 1
        }
        // Integrate positions.
        i = 0
        while i < PARTICLES {
            let p3 = i * 3
            pos[p3] = pos[p3] + vel[p3] * 0.05
            pos[p3 + 1] = pos[p3 + 1] + vel[p3 + 1] * 0.05
            pos[p3 + 2] = pos[p3 + 2] + vel[p3 + 2] * 0.05
            i = i + 1
        }
        let mut psum = 0.0
        i = 0
        while i < PARTICLES {
            let one = pos[i * 3] + pos[i * 3 + 1] + pos[i * 3 + 2]
            psum = psum + one
            i = i + 1
        }
        h = hash_add(h, float_bits64(psum))
        h = hash_add(h, float_bits64(vel[(sub * 2048) * 3]))
        sub = sub + 1
    }
    h
}

function main() -> integer {
    let state = GasState()
    let mut i = 0
    while i < PARTICLES {
        let hv = mix64(i ^ 0x6a5)
        state.pos.push((hv & 1023) as float * 0.1875 - 96.0)
        state.pos.push(((hv >> 10) & 1023) as float * 0.1875 - 96.0)
        state.pos.push(((hv >> 20) & 1023) as float * 0.1875 - 96.0)
        state.vel.push(((hv >> 30) & 31) as float * 0.01 - 0.15)
        state.vel.push(((hv >> 35) & 31) as float * 0.01 - 0.15)
        state.vel.push(((hv >> 40) & 31) as float * 0.01 - 0.15)
        state.cell.push(0)
        state.sorted.push(0)
        i = i + 1
    }
    i = 0
    while i < BOXES * 3 {
        state.boxpos.push(0.0)
        i = i + 1
    }
    i = 0
    while i < CELLS {
        state.count.push(0)
        state.start.push(0)
        state.cursor.push(0)
        i = i + 1
    }
    state.start.push(0)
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
    report("gas", min_time(times), median_time(times), check)
    0
}
