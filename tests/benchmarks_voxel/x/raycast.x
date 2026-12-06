// raycast Kernel — closest hit of 1024 rays against 1024 oriented boxes with
// the slab test.
//
// Mirrors c/raycast.c: the same box seeding, the same local-frame slab test,
// the same closest-positive-hit rule. Floats fold by bit pattern.
import xlib.hash
import xlib.bench
import xlib.vecmath

const BOXES = 1024
const RAYS = 1024

class RayState {
    public let mutable centre: [Vec3]
    public let mutable half: [Vec3]
    public let mutable basis: [Basis]
    public new() {
        this.centre = [] as [Vec3]
        this.half = [] as [Vec3]
        this.basis = [] as [Basis]
    }
}

// Returns the hit distance, or -1.0 for a miss.
function slab_hit(origin: Vec3, dir: Vec3, centre: Vec3, half: Vec3, basis: Basis) -> float {
    let o = vec3_sub(origin, centre)
    let lo = Vec3(basis.xx * o.x + basis.yx * o.y + basis.zx * o.z,
                  basis.xy * o.x + basis.yy * o.y + basis.zy * o.z,
                  basis.xz * o.x + basis.yz * o.y + basis.zz * o.z)
    let ld = Vec3(basis.xx * dir.x + basis.yx * dir.y + basis.zx * dir.z,
                  basis.xy * dir.x + basis.yy * dir.y + basis.zy * dir.z,
                  basis.xz * dir.x + basis.yz * dir.y + basis.zz * dir.z)
    let mut tmin = -1e30
    let mut tmax = 1e30
    let mut axis = 0
    while axis < 3 {
        let d = if axis == 0 { ld.x } else { if axis == 1 { ld.y } else { ld.z } }
        let oa = if axis == 0 { lo.x } else { if axis == 1 { lo.y } else { lo.z } }
        let hv = if axis == 0 { half.x } else { if axis == 1 { half.y } else { half.z } }
        if d > -1e-9 and d < 1e-9 {
            if oa < 0.0 - hv or oa > hv {
                return 0.0 - 1.0
            }
        } else {
            let t1 = (0.0 - hv - oa) / d
            let t2 = (hv - oa) / d
            let mut lo_t = t1
            let mut hi_t = t2
            if t1 > t2 {
                lo_t = t2
                hi_t = t1
            }
            if lo_t > tmin {
                tmin = lo_t
            }
            if hi_t < tmax {
                tmax = hi_t
            }
            if tmin > tmax {
                return 0.0 - 1.0
            }
        }
        axis = axis + 1
    }
    if tmax < 0.0 {
        return 0.0 - 1.0
    }
    if tmin < 0.0 {
        0.0
    } else {
        tmin
    }
}

function run(state: RayState) -> integer {
    let mut h = 0
    let mut hits = 0
    let mut misses = 0
    let mut i = 0
    while i < RAYS {
        let hh = mix64(i ^ 0x9e5)
        let origin = Vec3((hh & 255) as float - 128.0,
                          ((hh >> 8) & 255) as float - 128.0,
                          ((hh >> 16) & 255) as float - 128.0)
        let dir = vec3_norm(Vec3(((hh >> 24) & 255) as float - 128.0,
                                 ((hh >> 32) & 255) as float - 128.0,
                                 ((hh >> 40) & 255) as float - 128.0))
        let mut best = 1e30
        let mut best_idx = 0 - 1
        let mut b = 0
        while b < BOXES {
            let t = slab_hit(origin, dir, state.centre[b], state.half[b], state.basis[b])
            if t >= 0.0 and t < best {
                best = t
                best_idx = b
            }
            b = b + 1
        }
        if best_idx >= 0 {
            hits = hits + 1
            h = hash_add(h, (best_idx << 32) | i)
            h = hash_add(h, float_bits64(best))
        } else {
            misses = misses + 1
        }
        i = i + 1
    }
    hash_add(h, (hits << 32) | misses)
}

function main() -> integer {
    let state = RayState()
    let mut i = 0
    while i < BOXES {
        let hv = mix64(i ^ 0x5ab7)
        state.centre.push(Vec3((hv & 255) as float * 0.5 - 64.0,
                               ((hv >> 8) & 255) as float * 0.5 - 64.0,
                               ((hv >> 16) & 255) as float * 0.5 - 64.0))
        state.half.push(Vec3(0.5 + ((hv >> 24) & 63) as float * 0.25,
                              0.5 + ((hv >> 30) & 63) as float * 0.25,
                              0.5 + ((hv >> 36) & 63) as float * 0.25))
        let q = quat_norm(Quat(((hv >> 42) & 63) as float / 63.0 - 0.5,
                               ((hv >> 48) & 63) as float / 63.0 - 0.5,
                               ((hv >> 54) & 63) as float / 63.0 - 0.5,
                               0.75))
        state.basis.push(basis_from_quat(q))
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
    report("raycast", min_time(times), median_time(times), check)
    0
}
