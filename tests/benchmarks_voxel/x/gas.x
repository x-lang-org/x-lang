// gas Kernel — 4 substeps of a particle gas solver over 8192 particles and
// 4 stirring boxes.
//
// Mirrors c/gas.c: rebuilt spatial hash each substep, 27-cell neighbour
// pressure, box pushes, position integration. Folds position sums and a
// velocity sample by float bit pattern.
import xlib.hash
import xlib.bench
import xlib.vecmath

const PARTICLES = 8192
const BOXES = 4
const SUBSTEPS = 4
const CELL = 2
const GRID = 96

class GasState {
    public let mutable pos: [Vec3]
    public let mutable vel: [Vec3]
    public let mutable cell: [integer]
    public let mutable sorted: [integer]
    public let mutable boxpos: [float]
    public new() {
        this.pos = [] as [Vec3]
        this.vel = [] as [Vec3]
        this.cell = [] as [integer]
        this.sorted = [] as [integer]
        this.boxpos = [] as [float]
    }
}

function cell_of(p: Vec3) -> integer {
    let mut cx = ((p.x + 96.0) / (CELL as float)) as integer
    let mut cy = ((p.y + 96.0) / (CELL as float)) as integer
    let mut cz = ((p.z + 96.0) / (CELL as float)) as integer
    if cx < 0 { cx = 0 }
    if cy < 0 { cy = 0 }
    if cz < 0 { cz = 0 }
    if cx >= GRID { cx = GRID - 1 }
    if cy >= GRID { cy = GRID - 1 }
    if cz >= GRID { cz = GRID - 1 }
    (cz * GRID + cy) * GRID + cx
}

function run(state: GasState) -> integer {
    let pos = state.pos
    let vel = state.vel
    let cell = state.cell
    let sorted = state.sorted
    let boxpos = state.boxpos
    // Restore the initial state.
    let mut i = 0
    while i < PARTICLES {
        let hv = mix64(i ^ 0x6a5)
        pos[i] = Vec3((hv & 1023) as float * 0.1875 - 96.0,
                      ((hv >> 10) & 1023) as float * 0.1875 - 96.0,
                      ((hv >> 20) & 1023) as float * 0.1875 - 96.0)
        vel[i] = Vec3(((hv >> 30) & 31) as float * 0.01 - 0.15,
                      ((hv >> 35) & 31) as float * 0.01 - 0.15,
                      ((hv >> 40) & 31) as float * 0.01 - 0.15)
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
        i = 0
        while i < PARTICLES {
            cell[i] = cell_of(pos[i])
            sorted[i] = i
            i = i + 1
        }
        // Insertion sort by cell id (stable).
        i = 1
        while i < PARTICLES {
            let keyi = sorted[i]
            let key = cell[keyi]
            let mut j = i - 1
            while j >= 0 and cell[sorted[j]] > key {
                sorted[j + 1] = sorted[j]
                j = j - 1
            }
            sorted[j + 1] = keyi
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
                            let mut q = 0
                            while q < PARTICLES {
                                let j2 = sorted[q]
                                if cell[j2] == nc and j2 != idx {
                                    let d = vec3_sub(pos[j2], pos[idx])
                                    let len2 = vec3_dot(d, d)
                                    if len2 > 1e-9 and len2 < 4.0 {
                                        let f = 0.05 / (len2 + 0.5)
                                        px = px - d.x * f
                                        py = py - d.y * f
                                        pz = pz - d.z * f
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
            vel[idx] = vec3_add(vel[idx], Vec3(px, py, pz))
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
                let d = vec3_sub(pos[i], Vec3(bx, by, bz))
                let ax = fabs(d.x)
                let ay = fabs(d.y)
                let az = fabs(d.z)
                if ax < 2.0 and ay < 2.0 and az < 2.0 {
                    vel[i] = vec3_add(vel[i], Vec3(d.x * 0.05, d.y * 0.05, d.z * 0.05))
                }
                i = i + 1
            }
            b = b + 1
        }
        // Integrate positions.
        i = 0
        while i < PARTICLES {
            pos[i] = vec3_add(pos[i], vec3_scale(vel[i], 0.05))
            i = i + 1
        }
        let mut psum = 0.0
        i = 0
        while i < PARTICLES {
            let one = pos[i].x + pos[i].y + pos[i].z
            psum = psum + one
            i = i + 1
        }
        h = hash_add(h, float_bits64(psum))
        h = hash_add(h, float_bits64(vel[sub * 2048].x))
        sub = sub + 1
    }
    h
}

function main() -> integer {
    let state = GasState()
    let mut i = 0
    while i < PARTICLES {
        let hv = mix64(i ^ 0x6a5)
        state.pos.push(Vec3((hv & 1023) as float * 0.1875 - 96.0,
                            ((hv >> 10) & 1023) as float * 0.1875 - 96.0,
                            ((hv >> 20) & 1023) as float * 0.1875 - 96.0))
        state.vel.push(Vec3(((hv >> 30) & 31) as float * 0.01 - 0.15,
                            ((hv >> 35) & 31) as float * 0.01 - 0.15,
                            ((hv >> 40) & 31) as float * 0.01 - 0.15))
        state.cell.push(0)
        state.sorted.push(0)
        i = i + 1
    }
    i = 0
    while i < BOXES * 3 {
        state.boxpos.push(0.0)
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
    report("gas", min_time(times), median_time(times), check)
    0
}
