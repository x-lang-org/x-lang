// boxbox Kernel — 8 frames of box-box SAT with warm starting over 8192 pairs.
//
// Mirrors c/boxbox.c: 15 separating axes (3 A, 3 B, 9 cross products), the
// per-axis overlap reduced to a manifold depth, and warm-start impulses that
// grow with depth and frame. Floats fold by bit pattern.
import xlib.hash
import xlib.bench
import xlib.vecmath

const PAIRS = 8192
const FRAMES = 8

class BoxBoxState {
    public let mutable rot: [Quat]
    public let mutable pos: [Vec3]
    public let mutable half: [Vec3]
    public let mutable impulse: [Vec3]
    public new() {
        this.rot = [] as [Quat]
        this.pos = [] as [Vec3]
        this.half = [] as [Vec3]
        this.impulse = [] as [Vec3]
    }
}

// Separating-axis test; returns the manifold depth (negative when separated).
// The two bases and the 15 candidate axes are kept in scalars / a fixed
// array, so a pair test allocates nothing.
function sat_depth(ra: Quat, pa: Vec3, rb: Quat, pb: Vec3, half: Vec3) -> float {
    // basis_from_quat(ra) / basis_from_quat(rb), same association order as C.
    let rax = ra.x
    let ray = ra.y
    let raz = ra.z
    let raw = ra.w
    let axx = rax * rax
    let ayy = ray * ray
    let azz = raz * raz
    let axy = rax * ray
    let axz = rax * raz
    let ayz = ray * raz
    let awx = raw * rax
    let awy = raw * ray
    let awz = raw * raz
    let ba_xx = 1.0 - 2.0 * (ayy + azz)
    let ba_xy = 2.0 * (axy - awz)
    let ba_xz = 2.0 * (axz + awy)
    let ba_yx = 2.0 * (axy + awz)
    let ba_yy = 1.0 - 2.0 * (axx + azz)
    let ba_yz = 2.0 * (ayz - awx)
    let ba_zx = 2.0 * (axz - awy)
    let ba_zy = 2.0 * (ayz + awx)
    let ba_zz = 1.0 - 2.0 * (axx + ayy)

    let rbx = rb.x
    let rby = rb.y
    let rbz = rb.z
    let rbw = rb.w
    let bxx = rbx * rbx
    let byy = rby * rby
    let bzz = rbz * rbz
    let bxy = rbx * rby
    let bxz = rbx * rbz
    let byz = rby * rbz
    let bwx = rbw * rbx
    let bwy = rbw * rby
    let bwz = rbw * rbz
    let bb_xx = 1.0 - 2.0 * (byy + bzz)
    let bb_xy = 2.0 * (bxy - bwz)
    let bb_xz = 2.0 * (bxz + bwy)
    let bb_yx = 2.0 * (bxy + bwz)
    let bb_yy = 1.0 - 2.0 * (bxx + bzz)
    let bb_yz = 2.0 * (byz - bwx)
    let bb_zx = 2.0 * (bxz - bwy)
    let bb_zy = 2.0 * (byz + bwx)
    let bb_zz = 1.0 - 2.0 * (bxx + byy)

    // 6 face axes followed by the 9 edge crosses, in the C order.
    let mut axes: [float; 45]
    axes[0] = ba_xx
    axes[1] = ba_xy
    axes[2] = ba_xz
    axes[3] = ba_yx
    axes[4] = ba_yy
    axes[5] = ba_yz
    axes[6] = ba_zx
    axes[7] = ba_zy
    axes[8] = ba_zz
    axes[9] = bb_xx
    axes[10] = bb_xy
    axes[11] = bb_xz
    axes[12] = bb_yx
    axes[13] = bb_yy
    axes[14] = bb_yz
    axes[15] = bb_zx
    axes[16] = bb_zy
    axes[17] = bb_zz
    let mut i = 0
    while i < 3 {
        let mut j = 0
        while j < 3 {
            let ax = axes[i * 3]
            let ay = axes[i * 3 + 1]
            let az = axes[i * 3 + 2]
            let bx = axes[9 + j * 3]
            let by = axes[9 + j * 3 + 1]
            let bz = axes[9 + j * 3 + 2]
            let slot = 18 + (i * 3 + j) * 3
            axes[slot] = ay * bz - az * by
            axes[slot + 1] = az * bx - ax * bz
            axes[slot + 2] = ax * by - ay * bx
            j = j + 1
        }
        i = i + 1
    }
    let pax = pa.x
    let pay = pa.y
    let paz = pa.z
    let pbx = pb.x
    let pby = pb.y
    let pbz = pb.z
    let hx = half.x
    let hy = half.y
    let hz = half.z
    let mut best = 1e30
    let mut a = 0
    while a < 15 {
        let nx0 = axes[a * 3]
        let ny0 = axes[a * 3 + 1]
        let nz0 = axes[a * 3 + 2]
        let len = sqrt(nx0 * nx0 + ny0 * ny0 + nz0 * nz0)
        if len >= 1e-9 {
            let inv = 1.0 / len
            let nx = nx0 * inv
            let ny = ny0 * inv
            let nz = nz0 * inv
            let ea_x = hx * (ba_xx * nx + ba_xy * ny + ba_xz * nz)
            let ea_y = hy * (ba_yx * nx + ba_yy * ny + ba_yz * nz)
            let ea_z = hz * (ba_zx * nx + ba_zy * ny + ba_zz * nz)
            let ea = fabs(ea_x) + fabs(ea_y) + fabs(ea_z)
            let eb_x = hx * (bb_xx * nx + bb_xy * ny + bb_xz * nz)
            let eb_y = hy * (bb_yx * nx + bb_yy * ny + bb_yz * nz)
            let eb_z = hz * (bb_zx * nx + bb_zy * ny + bb_zz * nz)
            let eb = fabs(eb_x) + fabs(eb_y) + fabs(eb_z)
            let dist0 = nx * (pbx - pax) + ny * (pby - pay) + nz * (pbz - paz)
            let dist = fabs(dist0)
            let overlap = ea + eb - dist
            if overlap < 0.0 {
                return 0.0 - 1.0
            }
            if overlap < best {
                best = overlap
            }
        }
        a = a + 1
    }
    best
}

function run(state: BoxBoxState) -> integer {
    // Restore the warm-start state so every repetition is identical.
    let mut i = 0
    while i < PAIRS {
        state.impulse[i] = Vec3(0.0, 0.0, 0.0)
        i = i + 1
    }
    let mut h = 0
    let mut frame = 0
    while frame < FRAMES {
        i = 0
        while i < PAIRS {
            let depth = sat_depth(state.rot[i * 2], state.pos[i * 2], state.rot[i * 2 + 1],
                                  state.pos[i * 2 + 1], state.half[i])
            if depth >= 0.0 {
                let add = vec3_scale(Vec3(0.1, 0.2, 0.3), depth * 0.25 + (frame as float) * 0.01)
                state.impulse[i] = vec3_add(state.impulse[i], add)
                h = hash_add(h, float_bits64(depth))
                h = hash_add(h, float_bits64(state.impulse[i].x))
                h = hash_add(h, float_bits64(state.impulse[i].y))
                h = hash_add(h, float_bits64(state.impulse[i].z))
            }
            i = i + 1
        }
        frame = frame + 1
    }
    h
}

function main() -> integer {
    let state = BoxBoxState()
    let mut i = 0
    while i < PAIRS {
        let hv = mix64(i ^ 0xbb0)
        let mut k = 0
        while k < 2 {
            state.rot.push(quat_norm(Quat(((hv >> (k * 8)) & 255) as float / 255.0 - 0.5,
                                          ((hv >> (k * 8 + 8)) & 255) as float / 255.0 - 0.5,
                                          ((hv >> (k * 8 + 16)) & 255) as float / 255.0 - 0.5,
                                          0.6)))
            state.pos.push(Vec3(((hv >> (k * 8)) & 63) as float * 0.5,
                                ((hv >> (k * 8 + 8)) & 63) as float * 0.5,
                                ((hv >> (k * 8 + 16)) & 63) as float * 0.5))
            k = k + 1
        }
        state.half.push(Vec3(0.5, 0.75, 1.0))
        state.impulse.push(Vec3(0.0, 0.0, 0.0))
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
    report("boxbox", min_time(times), median_time(times), check)
    0
}
