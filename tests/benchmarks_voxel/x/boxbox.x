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

// Separting-axis test; returns the manifold depth (negative when separated).
function sat_depth(ra: Quat, pa: Vec3, rb: Quat, pb: Vec3, half: Vec3) -> float {
    let ba = basis_from_quat(ra)
    let bb = basis_from_quat(rb)
    let axes = [] as [Vec3]
    axes.push(Vec3(ba.xx, ba.xy, ba.xz))
    axes.push(Vec3(ba.yx, ba.yy, ba.yz))
    axes.push(Vec3(ba.zx, ba.zy, ba.zz))
    axes.push(Vec3(bb.xx, bb.xy, bb.xz))
    axes.push(Vec3(bb.yx, bb.yy, bb.yz))
    axes.push(Vec3(bb.zx, bb.zy, bb.zz))
    let mut i = 0
    while i < 3 {
        let mut j = 0
        while j < 3 {
            axes.push(vec3_cross(axes[i], axes[3 + j]))
            j = j + 1
        }
        i = i + 1
    }
    let mut best = 1e30
    let mut a = 0
    while a < 15 {
        let n0 = axes[a]
        let len = vec3_len(n0)
        if len >= 1e-9 {
            let n = vec3_scale(n0, 1.0 / len)
            let ea_x = half.x * (ba.xx * n.x + ba.xy * n.y + ba.xz * n.z)
            let ea_y = half.y * (ba.yx * n.x + ba.yy * n.y + ba.yz * n.z)
            let ea_z = half.z * (ba.zx * n.x + ba.zy * n.y + ba.zz * n.z)
            let ea = fabs(ea_x) + fabs(ea_y) + fabs(ea_z)
            let eb_x = half.x * (bb.xx * n.x + bb.xy * n.y + bb.xz * n.z)
            let eb_y = half.y * (bb.yx * n.x + bb.yy * n.y + bb.yz * n.z)
            let eb_z = half.z * (bb.zx * n.x + bb.zy * n.y + bb.zz * n.z)
            let eb = fabs(eb_x) + fabs(eb_y) + fabs(eb_z)
            let dist0 = n.x * (pb.x - pa.x) + n.y * (pb.y - pa.y) + n.z * (pb.z - pa.z)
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
