// decompose Kernel — basis from rotation and scale, then scale, rotation,
// inverse and rotate back, 262144 times.
//
// Mirrors c/decompose.c: the scaled basis, the reciprocated transposed
// inverse and the fixed sample point are folded by float bit pattern.
import xlib.hash
import xlib.bench
import xlib.vecmath

const BODIES = 262144

class DecomposeState {
    public let mutable rot: [Quat]
    public let mutable scale: [Vec3]
    public new() {
        this.rot = [] as [Quat]
        this.scale = [] as [Vec3]
    }
}

function run(state: DecomposeState) -> integer {
    let mut h = 0
    let mut i = 0
    while i < BODIES {
        let b = basis_from_quat(state.rot[i])
        let s = state.scale[i]
        let sb = Basis()
        sb.xx = b.xx * s.x
        sb.xy = b.xy * s.x
        sb.xz = b.xz * s.x
        sb.yx = b.yx * s.y
        sb.yy = b.yy * s.y
        sb.yz = b.yz * s.y
        sb.zx = b.zx * s.z
        sb.zy = b.zy * s.z
        sb.zz = b.zz * s.z
        // Inverse of rotation+scale: reciprocated rows, then transposed.
        let inv = Basis()
        inv.xx = sb.xx / (s.x * s.x)
        inv.xy = sb.yx / (s.y * s.y)
        inv.xz = sb.zx / (s.z * s.z)
        inv.yx = sb.xy / (s.x * s.x)
        inv.yy = sb.yy / (s.y * s.y)
        inv.yz = sb.zy / (s.z * s.z)
        inv.zx = sb.xz / (s.x * s.x)
        inv.zy = sb.yz / (s.y * s.y)
        inv.zz = sb.zz / (s.z * s.z)
        let p = Vec3(1.0, 2.0, 3.0)
        let q = basis_mul_vec(sb, p)
        let r = basis_mul_vec(inv, q)
        h = hash_add(h, float_bits64(q.x))
        h = hash_add(h, float_bits64(q.y))
        h = hash_add(h, float_bits64(q.z))
        h = hash_add(h, float_bits64(r.x))
        h = hash_add(h, float_bits64(r.y))
        h = hash_add(h, float_bits64(r.z))
        h = hash_add(h, float_bits64(sb.xx))
        h = hash_add(h, float_bits64(sb.yy))
        h = hash_add(h, float_bits64(sb.zz))
        i = i + 1
    }
    h
}

function main() -> integer {
    let state = DecomposeState()
    let mut i = 0
    while i < BODIES {
        let hv = mix64(i ^ 0xdec0)
        state.rot.push(quat_norm(Quat((hv & 255) as float / 255.0 - 0.5,
                                      ((hv >> 8) & 255) as float / 255.0 - 0.5,
                                      ((hv >> 16) & 255) as float / 255.0 - 0.5,
                                      0.5)))
        state.scale.push(Vec3(0.5 + ((hv >> 24) & 63) as float * 0.25,
                              0.5 + ((hv >> 30) & 63) as float * 0.25,
                              0.5 + ((hv >> 36) & 63) as float * 0.25))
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
