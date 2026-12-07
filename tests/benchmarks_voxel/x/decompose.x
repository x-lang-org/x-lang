// decompose Kernel — basis from rotation and scale, then scale, rotation,
// inverse and rotate back, 262144 times.
//
// Mirrors c/decompose.c: the scaled basis, the reciprocated transposed
// inverse and the fixed sample point are folded by float bit pattern.
//
// State is structure-of-arrays over flat [float] lists (rot[i*4..],
// scale[i*3..]) and the basis lives in nine scalars, so the hot loop runs
// without any per-body objects.
import xlib.hash
import xlib.bench
import xlib.vecmath

const BODIES = 262144

class DecomposeState {
    public let mutable rot: [float]
    public let mutable scale: [float]
    public new() {
        this.rot = [] as [float]
        this.scale = [] as [float]
    }
}

function run(state: DecomposeState) -> integer {
    let rot = state.rot
    let scale = state.scale
    let mut h = 0
    let mut i = 0
    while i < BODIES {
        let b4 = i * 4
        let qx = rot[b4]
        let qy = rot[b4 + 1]
        let qz = rot[b4 + 2]
        let qw = rot[b4 + 3]
        // basis_from_quat, the same association order as the C reference.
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

        let b3 = i * 3
        let sx = scale[b3]
        let sy = scale[b3 + 1]
        let sz = scale[b3 + 2]
        // Scaled basis rows.
        let sb_xx = b_xx * sx
        let sb_xy = b_xy * sx
        let sb_xz = b_xz * sx
        let sb_yx = b_yx * sy
        let sb_yy = b_yy * sy
        let sb_yz = b_yz * sy
        let sb_zx = b_zx * sz
        let sb_zy = b_zy * sz
        let sb_zz = b_zz * sz
        // Inverse of rotation+scale: reciprocated rows, then transposed.
        let inv_xx = sb_xx / (sx * sx)
        let inv_xy = sb_yx / (sy * sy)
        let inv_xz = sb_zx / (sz * sz)
        let inv_yx = sb_xy / (sx * sx)
        let inv_yy = sb_yy / (sy * sy)
        let inv_yz = sb_zy / (sz * sz)
        let inv_zx = sb_xz / (sx * sx)
        let inv_zy = sb_yz / (sy * sy)
        let inv_zz = sb_zz / (sz * sz)
        // Rotate a fixed sample point through the scaled basis and back.
        let q0 = sb_xx * 1.0 + sb_xy * 2.0 + sb_xz * 3.0
        let q1 = sb_yx * 1.0 + sb_yy * 2.0 + sb_yz * 3.0
        let q2 = sb_zx * 1.0 + sb_zy * 2.0 + sb_zz * 3.0
        let r0 = inv_xx * q0 + inv_xy * q1 + inv_xz * q2
        let r1 = inv_yx * q0 + inv_yy * q1 + inv_yz * q2
        let r2 = inv_zx * q0 + inv_zy * q1 + inv_zz * q2
        h = hash_add(h, float_bits64(q0))
        h = hash_add(h, float_bits64(q1))
        h = hash_add(h, float_bits64(q2))
        h = hash_add(h, float_bits64(r0))
        h = hash_add(h, float_bits64(r1))
        h = hash_add(h, float_bits64(r2))
        h = hash_add(h, float_bits64(sb_xx))
        h = hash_add(h, float_bits64(sb_yy))
        h = hash_add(h, float_bits64(sb_zz))
        i = i + 1
    }
    h
}

function main() -> integer {
    let state = DecomposeState()
    let mut i = 0
    while i < BODIES {
        let hv = mix64(i ^ 0xdec0)
        let qx = (hv & 255) as float / 255.0 - 0.5
        let qy = ((hv >> 8) & 255) as float / 255.0 - 0.5
        let qz = ((hv >> 16) & 255) as float / 255.0 - 0.5
        let qw = 0.5
        let l = sqrt(qx * qx + qy * qy + qz * qz + qw * qw)
        if l < 1e-9 {
            state.rot.push(0.0)
            state.rot.push(0.0)
            state.rot.push(0.0)
            state.rot.push(1.0)
        } else {
            let inv = 1.0 / l
            state.rot.push(qx * inv)
            state.rot.push(qy * inv)
            state.rot.push(qz * inv)
            state.rot.push(qw * inv)
        }
        state.scale.push(0.5 + ((hv >> 24) & 63) as float * 0.25)
        state.scale.push(0.5 + ((hv >> 30) & 63) as float * 0.25)
        state.scale.push(0.5 + ((hv >> 36) & 63) as float * 0.25)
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
    report("decompose", min_time(times), median_time(times), check)
    0
}
