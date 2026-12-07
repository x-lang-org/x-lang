// transform Kernel — 8 frames of scene-graph propagation over 65536 nodes.
//
// Mirrors c/transform.c: parents precede children (one pass per frame), node
// matrices come from rotation/translation/scale, and every 256th node's MVP
// product folds into the checksum by float bit pattern. Root rotations are
// restored at the start of each repetition.
//
// State is structure-of-arrays over flat [float]/[integer] lists (rot 4N,
// trans 3N, world 16N), and the basis/matrix math is inlined so each node is
// processed without heap objects or per-node list index checks.
import xlib.hash
import xlib.bench
import xlib.vecmath
import std.array

const NODES = 65536
const FRAMES = 8

class TransformState {
    public let mutable rot: [float]
    public let mutable trans: [float]
    public let mutable scale: [float]
    public let mutable parent: [integer]
    public let mutable world: [float]
    public let mutable base_rot: [float]
    public new() {
        this.rot = [] as [float]
        this.trans = [] as [float]
        this.scale = [] as [float]
        this.parent = [] as [integer]
        this.world = [] as [float]
        this.base_rot = [] as [float]
    }
}

function run(state: TransformState) -> integer {
    let rot = state.rot
    let trans = state.trans
    let scale = state.scale
    let parent = state.parent
    let world = state.world
    let base_rot = state.base_rot
    // Restore the baseline rotations so repetitions are identical.
    let mut i = 0
    while i < NODES {
        rot[i * 4] = base_rot[i * 4]
        rot[i * 4 + 1] = base_rot[i * 4 + 1]
        rot[i * 4 + 2] = base_rot[i * 4 + 2]
        rot[i * 4 + 3] = base_rot[i * 4 + 3]
        i = i + 1
    }
    let eye = Vec3(0.0, 32.0, 96.0)
    let view = mat4_look_at(eye, Vec3(0.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0))
    let proj = mat4_perspective(16.0 / 9.0, 0.875)
    let vp = mat4_mul(proj, view)
    let mut h = 0
    let mut frame = 0
    while frame < FRAMES {
        i = 0
        while i < NODES {
            let r4 = i * 4
            let qx = rot[r4]
            let qy = rot[r4 + 1]
            let qz = rot[r4 + 2]
            let qw = rot[r4 + 3]
            // basis_from_quat, same association order as the reference.
            let xx = qx * qx
            let yy = qy * qy
            let zz = qz * qz
            let xy = qx * qy
            let xz = qx * qz
            let yz = qy * qz
            let wx = qw * qx
            let wy = qw * qy
            let wz = qw * qz
            let b_xx = 1.0 - 2.0 * (yy + zz)
            let b_xy = 2.0 * (xy - wz)
            let b_xz = 2.0 * (xz + wy)
            let b_yx = 2.0 * (xy + wz)
            let b_yy = 1.0 - 2.0 * (xx + zz)
            let b_yz = 2.0 * (yz - wx)
            let b_zx = 2.0 * (xz - wy)
            let b_zy = 2.0 * (yz + wx)
            let b_zz = 1.0 - 2.0 * (xx + yy)
            let s = scale[i]
            // node_matrix: the scaled basis plus the translation row.
            let mut m: [float; 16] = [1.0, 0.0, 0.0, 0.0,
                                      0.0, 1.0, 0.0, 0.0,
                                      0.0, 0.0, 1.0, 0.0,
                                      0.0, 0.0, 0.0, 1.0]
            m[0] = b_xx * s
            m[5] = b_yy * s
            m[10] = b_zz * s
            m[1] = b_xy * s
            m[2] = b_xz * s
            m[4] = b_yx * s
            m[6] = b_yz * s
            m[8] = b_zx * s
            m[9] = b_zy * s
            m[12] = trans[i * 3]
            m[13] = trans[i * 3 + 1]
            m[14] = trans[i * 3 + 2]
            let pi = parent[i]
            if pi < 0 {
                let wb = i * 16
                let mut k = 0
                while k < 16 {
                    world[wb + k] = m[k]
                    k = k + 1
                }
            } else {
                // mat4_load(world, parent * 16)
                let pb = pi * 16
                let mut pw: [float; 16] = [0.0, 0.0, 0.0, 0.0,
                                           0.0, 0.0, 0.0, 0.0,
                                           0.0, 0.0, 0.0, 0.0,
                                           0.0, 0.0, 0.0, 0.0]
                let mut k = 0
                while k < 16 {
                    pw[k] = world[pb + k]
                    k = k + 1
                }
                // mat4_mul(local, parent_world): local * parent
                let wb = i * 16
                let mut nw: [float; 16] = [0.0, 0.0, 0.0, 0.0,
                                           0.0, 0.0, 0.0, 0.0,
                                           0.0, 0.0, 0.0, 0.0,
                                           0.0, 0.0, 0.0, 0.0]
                let mut row = 0
                while row < 4 {
                    let rr = row * 4
                    let mut col = 0
                    while col < 4 {
                        nw[rr + col] = m[rr] * pw[col] + m[rr + 1] * pw[4 + col] + m[rr + 2] * pw[8 + col] + m[rr + 3] * pw[12 + col]
                        col = col + 1
                    }
                    row = row + 1
                }
                k = 0
                while k < 16 {
                    world[wb + k] = nw[k]
                    k = k + 1
                }
            }
            i = i + 1
        }
        i = 0
        while i < NODES {
            let wb = i * 16
            // Only the diagonal of mat4_mul(world[i], vp) is folded.
            let d0 = world[wb] * vp[0] + world[wb + 1] * vp[4] + world[wb + 2] * vp[8] + world[wb + 3] * vp[12]
            let d1 = world[wb + 4] * vp[1] + world[wb + 5] * vp[5] + world[wb + 6] * vp[9] + world[wb + 7] * vp[13]
            let d2 = world[wb + 8] * vp[2] + world[wb + 9] * vp[6] + world[wb + 10] * vp[10] + world[wb + 11] * vp[14]
            let d3 = world[wb + 12] * vp[3] + world[wb + 13] * vp[7] + world[wb + 14] * vp[11] + world[wb + 15] * vp[15]
            h = hash_add(h, float_bits64(d0))
            h = hash_add(h, float_bits64(d1))
            h = hash_add(h, float_bits64(d2))
            h = hash_add(h, float_bits64(d3))
            i = i + 256
        }
        i = 0
        while i < NODES {
            // quat_norm(quat_mul(rot[i], dq))
            let r4 = i * 4
            let ax = rot[r4]
            let ay = rot[r4 + 1]
            let az = rot[r4 + 2]
            let aw = rot[r4 + 3]
            let nx = aw * 0.001 + ax * 0.9999 + ay * 0.003 - az * 0.002
            let ny = aw * 0.002 - ax * 0.003 + ay * 0.9999 + az * 0.001
            let nz = aw * 0.003 + ax * 0.002 - ay * 0.001 + az * 0.9999
            let nw = aw * 0.9999 - ax * 0.001 - ay * 0.002 - az * 0.003
            let l = sqrt(nx * nx + ny * ny + nz * nz + nw * nw)
            if l < 1e-9 {
                rot[r4] = 0.0
                rot[r4 + 1] = 0.0
                rot[r4 + 2] = 0.0
                rot[r4 + 3] = 1.0
            } else {
                let inv = 1.0 / l
                rot[r4] = nx * inv
                rot[r4 + 1] = ny * inv
                rot[r4 + 2] = nz * inv
                rot[r4 + 3] = nw * inv
            }
            i = i + 16
        }
        frame = frame + 1
    }
    h
}

function main() -> integer {
    let state = TransformState()
    // One allocation per array, then a straight-line fill: every write is
    // indexed by the loop variable, so the range guard removes the per-store
    // bounds test.
    state.rot = array_filled_double(NODES * 4, 0.0)
    state.base_rot = array_filled_double(NODES * 4, 0.0)
    state.trans = array_filled_double(NODES * 3, 0.0)
    state.scale = array_filled_double(NODES, 0.0)
    state.parent = array_filled_int(NODES, 0)
    state.world = array_filled_double(NODES * 16, 0.0)
    let rot = state.rot
    let base_rot = state.base_rot
    let trans = state.trans
    let scale = state.scale
    let parent = state.parent
    let mut i = 0
    while i < NODES {
        let mut hv = i ^ 0x7fa3
        hv = hv ^ (hv >> 30)
        hv = hv * 0xbf58476d1ce4e5b9
        hv = hv ^ (hv >> 27)
        hv = hv * 0x94d049bb133111eb
        hv = hv ^ (hv >> 31)
        let qx = (hv & 255) as float / 255.0 - 0.5
        let qy = ((hv >> 8) & 255) as float / 255.0 - 0.5
        let qz = ((hv >> 16) & 255) as float / 255.0 - 0.5
        let qw = ((hv >> 24) & 255) as float / 255.0 - 0.5
        let l = sqrt(qx * qx + qy * qy + qz * qz + qw * qw)
        let r4 = i * 4
        if l < 1e-9 {
            rot[r4] = 0.0
            rot[r4 + 1] = 0.0
            rot[r4 + 2] = 0.0
            rot[r4 + 3] = 1.0
            base_rot[r4] = 0.0
            base_rot[r4 + 1] = 0.0
            base_rot[r4 + 2] = 0.0
            base_rot[r4 + 3] = 1.0
        } else {
            let inv = 1.0 / l
            rot[r4] = qx * inv
            rot[r4 + 1] = qy * inv
            rot[r4 + 2] = qz * inv
            rot[r4 + 3] = qw * inv
            base_rot[r4] = qx * inv
            base_rot[r4 + 1] = qy * inv
            base_rot[r4 + 2] = qz * inv
            base_rot[r4 + 3] = qw * inv
        }
        let b3 = i * 3
        trans[b3] = ((hv >> 32) & 255) as float - 128.0
        trans[b3 + 1] = ((hv >> 40) & 255) as float - 128.0
        trans[b3 + 2] = ((hv >> 48) & 255) as float - 128.0
        scale[i] = 1.0 + ((hv >> 56) as float) / 64.0
        let mut pi = 0
        if (i % 16) == 0 {
            pi = 0 - 1
        } else {
            pi = i - (i % 16) + (i % 4)
        }
        if pi >= i {
            pi = 0 - 1
        }
        parent[i] = pi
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
    report("transform", min_time(times), median_time(times), check)
    0
}
