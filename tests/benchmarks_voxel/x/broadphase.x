// broadphase Kernel — 16 frames of 4096 tumbling boxes through a proxy hash
// grid and pair counting.
//
// Mirrors c/broadphase.c: each frame tumbles every box, refits the fat
// bounds from the rotated extents, rebuilds the proxy grid and queries the
// 27 neighbouring cells for overlapping AABBs.
//
// State is structure-of-arrays over flat [float]/[integer] lists (centre 3N,
// half 3N, rot 4N, bounds per box), and the quaternion/basis math is inlined
// so a box step allocates nothing.
import xlib.hash
import xlib.bench
import xlib.vecmath
import std.array

const BOXES = 4096
const FRAMES = 16
const GRID = 32
const CELL = 8.0

class BroadState {
    public let mutable centre: [float]
    public let mutable half: [float]
    public let mutable rot: [float]
    public let mutable min_x: [float]
    public let mutable min_y: [float]
    public let mutable min_z: [float]
    public let mutable max_x: [float]
    public let mutable max_y: [float]
    public let mutable max_z: [float]
    public let mutable bucket: [integer]
    public let mutable next: [integer]
    public new() {
        this.centre = [] as [float]
        this.half = [] as [float]
        this.rot = [] as [float]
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
    let centre = state.centre
    let half = state.half
    let rot = state.rot
    let min_x = state.min_x
    let min_y = state.min_y
    let min_z = state.min_z
    let max_x = state.max_x
    let max_y = state.max_y
    let max_z = state.max_z
    let bucket = state.bucket
    let next = state.next
    // Restore the initial rotations/centres so repetitions are identical.
    let mut i = 0
    while i < BOXES {
        let hv = mix64(i ^ 0x8a02)
        let b3 = i * 3
        centre[b3] = (hv & 255) as float * 0.5
        centre[b3 + 1] = ((hv >> 8) & 255) as float * 0.5
        centre[b3 + 2] = ((hv >> 16) & 255) as float * 0.5
        // quat_norm(Quat(qx, 0.1, 0.2, 0.9))
        let qx = ((hv >> 24) & 63) as float / 63.0 - 0.5
        let qy = 0.1
        let qz = 0.2
        let qw = 0.9
        let l = sqrt(qx * qx + qy * qy + qz * qz + qw * qw)
        let b4 = i * 4
        if l < 1e-9 {
            rot[b4] = 0.0
            rot[b4 + 1] = 0.0
            rot[b4 + 2] = 0.0
            rot[b4 + 3] = 1.0
        } else {
            let inv = 1.0 / l
            rot[b4] = qx * inv
            rot[b4 + 1] = qy * inv
            rot[b4 + 2] = qz * inv
            rot[b4 + 3] = qw * inv
        }
        i = i + 1
    }
    let mut h = 0
    let mut pairs = 0
    let mut frame = 0
    while frame < FRAMES {
        i = 0
        while i < BOXES {
            let b4 = i * 4
            let ax = rot[b4]
            let ay = rot[b4 + 1]
            let az = rot[b4 + 2]
            let aw = rot[b4 + 3]
            // quat_mul(rot, Quat(0.001, 0.002, 0.0015, 0.9999))
            let nx = aw * 0.001 + ax * 0.9999 + ay * 0.0015 - az * 0.002
            let ny = aw * 0.002 - ax * 0.0015 + ay * 0.9999 + az * 0.001
            let nz = aw * 0.0015 + ax * 0.002 - ay * 0.001 + az * 0.9999
            let nw = aw * 0.9999 - ax * 0.001 - ay * 0.002 - az * 0.0015
            // quat_norm
            let l = sqrt(nx * nx + ny * ny + nz * nz + nw * nw)
            let mut rx = nx
            let mut ry = ny
            let mut rz = nz
            let mut rw = nw
            if l < 1e-9 {
                rx = 0.0
                ry = 0.0
                rz = 0.0
                rw = 1.0
            } else {
                let inv = 1.0 / l
                rx = nx * inv
                ry = ny * inv
                rz = nz * inv
                rw = nw * inv
            }
            rot[b4] = rx
            rot[b4 + 1] = ry
            rot[b4 + 2] = rz
            rot[b4 + 3] = rw
            let b3 = i * 3
            let cx = centre[b3] + 0.05
            let cy = centre[b3 + 1] + (0.0 - 0.02)
            let cz = centre[b3 + 2] + 0.03
            centre[b3] = cx
            centre[b3 + 1] = cy
            centre[b3 + 2] = cz
            // basis_from_quat, same association order as the reference.
            let xx = rx * rx
            let yy = ry * ry
            let zz = rz * rz
            let xy = rx * ry
            let xz = rx * rz
            let yz = ry * rz
            let wx = rw * rx
            let wy = rw * ry
            let wz = rw * rz
            let b_xx = 1.0 - 2.0 * (yy + zz)
            let b_xy = 2.0 * (xy - wz)
            let b_xz = 2.0 * (xz + wy)
            let b_yx = 2.0 * (xy + wz)
            let b_yy = 1.0 - 2.0 * (xx + zz)
            let b_yz = 2.0 * (yz - wx)
            let b_zx = 2.0 * (xz - wy)
            let b_zy = 2.0 * (yz + wx)
            let b_zz = 1.0 - 2.0 * (xx + yy)
            let hx = half[b3]
            let hy = half[b3 + 1]
            let hz = half[b3 + 2]
            let ex = hx * fabs(b_xx) + hy * fabs(b_xy) + hz * fabs(b_xz)
            let ey = hx * fabs(b_yx) + hy * fabs(b_yy) + hz * fabs(b_yz)
            let ez = hx * fabs(b_zx) + hy * fabs(b_zy) + hz * fabs(b_zz)
            min_x[i] = cx - ex
            max_x[i] = cx + ex
            min_y[i] = cy - ey
            max_y[i] = cy + ey
            min_z[i] = cz - ez
            max_z[i] = cz + ez
            i = i + 1
        }
        // Rebuild the proxy hash grid.
        i = 0
        while i < GRID * GRID * GRID {
            bucket[i] = 0 - 1
            i = i + 1
        }
        i = BOXES - 1
        while i >= 0 {
            let c = cell_index(centre[i * 3], centre[i * 3 + 1], centre[i * 3 + 2])
            // c is clamped to [0, GRID^3) by cell_index; i is a box index.
            unsafe {
                x_list_set_int_unchecked(next, i, x_list_get_int_unchecked(bucket, c))
                x_list_set_int_unchecked(bucket, c, i)
            }
            i = i - 1
        }
        // Query each proxy against its cell and the 27 neighbours.
        i = 0
        while i < BOXES {
            let ci = cell_index(centre[i * 3], centre[i * 3 + 1], centre[i * 3 + 2])
            let gx = ci % GRID
            let gy = (ci / GRID) % GRID
            let gz = ci / (GRID * GRID)
            let ix = min_x[i]
            let iX = max_x[i]
            let iy = min_y[i]
            let iY = max_y[i]
            let iz = min_z[i]
            let iZ = max_z[i]
            let mut dz = 0 - 1
            while dz <= 1 {
                let mut dy = 0 - 1
                while dy <= 1 {
                    let mut dx = 0 - 1
                    while dx <= 1 {
                        let nx2 = gx + dx
                        let ny2 = gy + dy
                        let nz2 = gz + dz
                        if nx2 >= 0 and ny2 >= 0 and nz2 >= 0 and nx2 < GRID and ny2 < GRID and nz2 < GRID {
                            let nc = (nz2 * GRID + ny2) * GRID + nx2
                            // The grid cells are clamped and every chain entry
                            // is a box index, so the probes need no bounds test.
                            let mut j = 0
                            unsafe { j = x_list_get_int_unchecked(bucket, nc) }
                            while j >= 0 {
                                if j > i {
                                    let mut jx0 = 0.0
                                    let mut jx1 = 0.0
                                    let mut jy0 = 0.0
                                    let mut jy1 = 0.0
                                    let mut jz0 = 0.0
                                    let mut jz1 = 0.0
                                    unsafe {
                                        jx0 = x_list_get_double_unchecked(min_x, j)
                                        jx1 = x_list_get_double_unchecked(max_x, j)
                                        jy0 = x_list_get_double_unchecked(min_y, j)
                                        jy1 = x_list_get_double_unchecked(max_y, j)
                                        jz0 = x_list_get_double_unchecked(min_z, j)
                                        jz1 = x_list_get_double_unchecked(max_z, j)
                                    }
                                    if ix <= jx1 and iX >= jx0 and iy <= jy1 and iY >= jy0 and iz <= jz1 and iZ >= jz0 {
                                        pairs = pairs + 1
                                        h = hash_add(h, (i << 32) | j)
                                    }
                                }
                                unsafe { j = x_list_get_int_unchecked(next, j) }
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
        state.centre.push((hv & 255) as float * 0.5)
        state.centre.push(((hv >> 8) & 255) as float * 0.5)
        state.centre.push(((hv >> 16) & 255) as float * 0.5)
        state.half.push(0.5)
        state.half.push(0.75)
        state.half.push(1.0)
        // quat_norm(Quat(qx, 0.1, 0.2, 0.9))
        let qx = ((hv >> 24) & 63) as float / 63.0 - 0.5
        let l = sqrt(qx * qx + 0.1 * 0.1 + 0.2 * 0.2 + 0.9 * 0.9)
        if l < 1e-9 {
            state.rot.push(0.0)
            state.rot.push(0.0)
            state.rot.push(0.0)
            state.rot.push(1.0)
        } else {
            let inv = 1.0 / l
            state.rot.push(qx * inv)
            state.rot.push(0.1 * inv)
            state.rot.push(0.2 * inv)
            state.rot.push(0.9 * inv)
        }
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
