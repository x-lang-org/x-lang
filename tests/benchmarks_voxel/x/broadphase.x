// broadphase Kernel — 16 frames of 4096 tumbling boxes through a proxy hash
// grid and pair counting.
//
// Mirrors c/broadphase.c: each frame tumbles every box, refits the fat
// bounds from the rotated extents, rebuilds the proxy grid and queries the
// 27 neighbouring cells for overlapping AABBs.
import xlib.hash
import xlib.bench
import xlib.vecmath

const BOXES = 4096
const FRAMES = 16
const GRID = 32
const CELL = 8.0

class BroadState {
    public let mutable centre: [Vec3]
    public let mutable half: [Vec3]
    public let mutable rot: [Quat]
    public let mutable min_x: [float]
    public let mutable min_y: [float]
    public let mutable min_z: [float]
    public let mutable max_x: [float]
    public let mutable max_y: [float]
    public let mutable max_z: [float]
    public let mutable bucket: [integer]
    public let mutable next: [integer]
    public new() {
        this.centre = [] as [Vec3]
        this.half = [] as [Vec3]
        this.rot = [] as [Quat]
        this.min_x = [] as [float]
        this.min_y = [] as [float]
        this.min_z = [] as [float]
        this.max_x = [] as [float]
        this.max_y = [] as [float]
        this.max_z = [] as [float]
        this.bucket = [] as [integer]
        this.next = [] as [integer]
    }
}

function cell_index(cx: float, cy: float, cz: float) -> integer {
    let mut x = (cx / CELL) as integer
    let mut y = (cy / CELL) as integer
    let mut z = (cz / CELL) as integer
    if x < 0 { x = 0 }
    if y < 0 { y = 0 }
    if z < 0 { z = 0 }
    if x >= GRID { x = GRID - 1 }
    if y >= GRID { y = GRID - 1 }
    if z >= GRID { z = GRID - 1 }
    (z * GRID + y) * GRID + x
}

function run(state: BroadState) -> integer {
    // Restore the initial rotations/centres so repetitions are identical.
    let mut i = 0
    while i < BOXES {
        let hv = mix64(i ^ 0x8a02)
        state.centre[i] = Vec3((hv & 255) as float * 0.5,
                               ((hv >> 8) & 255) as float * 0.5,
                               ((hv >> 16) & 255) as float * 0.5)
        state.rot[i] = quat_norm(Quat(((hv >> 24) & 63) as float / 63.0 - 0.5, 0.1, 0.2, 0.9))
        i = i + 1
    }
    let mut h = 0
    let mut pairs = 0
    let mut frame = 0
    while frame < FRAMES {
        i = 0
        while i < BOXES {
            state.rot[i] = quat_norm(quat_mul(state.rot[i], Quat(0.001, 0.002, 0.0015, 0.9999)))
            state.centre[i] = vec3_add(state.centre[i], Vec3(0.05, 0.0 - 0.02, 0.03))
            let basis = basis_from_quat(state.rot[i])
            let ex = state.half[i].x * fabs(basis.xx) + state.half[i].y * fabs(basis.xy) + state.half[i].z * fabs(basis.xz)
            let ey = state.half[i].x * fabs(basis.yx) + state.half[i].y * fabs(basis.yy) + state.half[i].z * fabs(basis.yz)
            let ez = state.half[i].x * fabs(basis.zx) + state.half[i].y * fabs(basis.zy) + state.half[i].z * fabs(basis.zz)
            state.min_x[i] = state.centre[i].x - ex
            state.max_x[i] = state.centre[i].x + ex
            state.min_y[i] = state.centre[i].y - ey
            state.max_y[i] = state.centre[i].y + ey
            state.min_z[i] = state.centre[i].z - ez
            state.max_z[i] = state.centre[i].z + ez
            i = i + 1
        }
        // Rebuild the proxy hash grid.
        i = 0
        while i < GRID * GRID * GRID {
            state.bucket[i] = 0 - 1
            i = i + 1
        }
        i = BOXES - 1
        while i >= 0 {
            let c = cell_index(state.centre[i].x, state.centre[i].y, state.centre[i].z)
            state.next[i] = state.bucket[c]
            state.bucket[c] = i
            i = i - 1
        }
        // Query each proxy against its cell and the 27 neighbours.
        i = 0
        while i < BOXES {
            let ci = cell_index(state.centre[i].x, state.centre[i].y, state.centre[i].z)
            let gx = ci % GRID
            let gy = (ci / GRID) % GRID
            let gz = ci / (GRID * GRID)
            let mut dz = 0 - 1
            while dz <= 1 {
                let mut dy = 0 - 1
                while dy <= 1 {
                    let mut dx = 0 - 1
                    while dx <= 1 {
                        let nx = gx + dx
                        let ny = gy + dy
                        let nz = gz + dz
                        if nx >= 0 and ny >= 0 and nz >= 0 and nx < GRID and ny < GRID and nz < GRID {
                            let nc = (nz * GRID + ny) * GRID + nx
                            let mut j = state.bucket[nc]
                            while j >= 0 {
                                if j > i {
                                    if state.min_x[i] <= state.max_x[j] and state.max_x[i] >= state.min_x[j] and state.min_y[i] <= state.max_y[j] and state.max_y[i] >= state.min_y[j] and state.min_z[i] <= state.max_z[j] and state.max_z[i] >= state.min_z[j] {
                                        pairs = pairs + 1
                                        h = hash_add(h, (i << 32) | j)
                                    }
                                }
                                j = state.next[j]
                            }
                        }
                        dx = dx + 1
                    }
                    dy = dy + 1
                }
                dz = dz + 1
            }
            i = i + 1
        }
        frame = frame + 1
    }
    hash_add(h, pairs)
}

function main() -> integer {
    let state = BroadState()
    let mut i = 0
    while i < BOXES {
        let hv = mix64(i ^ 0x8a02)
        state.centre.push(Vec3((hv & 255) as float * 0.5,
                               ((hv >> 8) & 255) as float * 0.5,
                               ((hv >> 16) & 255) as float * 0.5))
        state.half.push(Vec3(0.5, 0.75, 1.0))
        state.rot.push(quat_norm(Quat(((hv >> 24) & 63) as float / 63.0 - 0.5, 0.1, 0.2, 0.9)))
        state.min_x.push(0.0)
        state.min_y.push(0.0)
        state.min_z.push(0.0)
        state.max_x.push(0.0)
        state.max_y.push(0.0)
        state.max_z.push(0.0)
        state.next.push(0)
        i = i + 1
    }
    i = 0
    while i < GRID * GRID * GRID {
        state.bucket.push(0)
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
    report("broadphase", min_time(times), median_time(times), check)
    0
}
