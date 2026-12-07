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
    public let mutable centre: [float]
    public let mutable half: [float]
    public let mutable basis: [float]
    public new() {
        this.centre = [] as [float]
        this.half = [] as [float]
        this.basis = [] as [float]
    }
}

function run(state: RayState) -> integer {
    let centre = state.centre
    let half = state.half
    let basis = state.basis
    let mut h = 0
    let mut hits = 0
    let mut misses = 0
    let mut i = 0
    while i < RAYS {
        let hh = mix64(i ^ 0x9e5)
        let ox = (hh & 255) as float - 128.0
        let oy = ((hh >> 8) & 255) as float - 128.0
        let oz = ((hh >> 16) & 255) as float - 128.0
        // vec3_norm of the direction, same expression order as the C reference.
        let dx0 = ((hh >> 24) & 255) as float - 128.0
        let dy0 = ((hh >> 32) & 255) as float - 128.0
        let dz0 = ((hh >> 40) & 255) as float - 128.0
        let dl = sqrt(dx0 * dx0 + dy0 * dy0 + dz0 * dz0)
        let mut dx = 0.0
        let mut dy = 0.0
        let mut dz = 0.0
        if dl < 1e-9 {
            dx = 0.0
            dy = 0.0
            dz = 0.0
        } else {
            let inv = 1.0 / dl
            dx = dx0 * inv
            dy = dy0 * inv
            dz = dz0 * inv
        }
        let mut best = 1e30
        let mut best_idx = 0 - 1
        let mut b = 0
        while b < BOXES {
            let b3 = b * 3
            let b9 = b * 9
            let cx = centre[b3]
            let cy = centre[b3 + 1]
            let cz = centre[b3 + 2]
            let lox = ox - cx
            let loy = oy - cy
            let loz = oz - cz
            let bxx = basis[b9]
            let bxy = basis[b9 + 1]
            let bxz = basis[b9 + 2]
            let byx = basis[b9 + 3]
            let byy = basis[b9 + 4]
            let byz = basis[b9 + 5]
            let bzx = basis[b9 + 6]
            let bzy = basis[b9 + 7]
            let bzz = basis[b9 + 8]
            // Local-frame origin and direction (transposed basis multiply).
            let lx = bxx * lox + byx * loy + bzx * loz
            let ly = bxy * lox + byy * loy + bzy * loz
            let lz = bxz * lox + byz * loy + bzz * loz
            let ldx = bxx * dx + byx * dy + bzx * dz
            let ldy = bxy * dx + byy * dy + bzy * dz
            let ldz = bxz * dx + byz * dy + bzz * dz
            let hx = half[b3]
            let hy = half[b3 + 1]
            let hz = half[b3 + 2]
            let mut tmin = -1e30
            let mut tmax = 1e30
            let mut alive = true
            // Axis 0.
            if ldx > -1e-9 and ldx < 1e-9 {
                if lx < 0.0 - hx or lx > hx {
                    alive = false
                }
            } else {
                let t1 = (0.0 - hx - lx) / ldx
                let t2 = (hx - lx) / ldx
                let mut lo_t = t1
                let mut hi_t = t2
                if t1 > t2 {
                    lo_t = t2
                    hi_t = t1
                }
                if lo_t > tmin { tmin = lo_t }
                if hi_t < tmax { tmax = hi_t }
                if tmin > tmax { alive = false }
            }
            // Axis 1.
            if alive {
                if ldy > -1e-9 and ldy < 1e-9 {
                    if ly < 0.0 - hy or ly > hy {
                        alive = false
                    }
                } else {
                    let t1 = (0.0 - hy - ly) / ldy
                    let t2 = (hy - ly) / ldy
                    let mut lo_t = t1
                    let mut hi_t = t2
                    if t1 > t2 {
                        lo_t = t2
                        hi_t = t1
                    }
                    if lo_t > tmin { tmin = lo_t }
                    if hi_t < tmax { tmax = hi_t }
                    if tmin > tmax { alive = false }
                }
            }
            // Axis 2.
            if alive {
                if ldz > -1e-9 and ldz < 1e-9 {
                    if lz < 0.0 - hz or lz > hz {
                        alive = false
                    }
                } else {
                    let t1 = (0.0 - hz - lz) / ldz
                    let t2 = (hz - lz) / ldz
                    let mut lo_t = t1
                    let mut hi_t = t2
                    if t1 > t2 {
                        lo_t = t2
                        hi_t = t1
                    }
                    if lo_t > tmin { tmin = lo_t }
                    if hi_t < tmax { tmax = hi_t }
                    if tmin > tmax { alive = false }
                }
            }
            if alive {
                let mut t = tmin
                if tmax < 0.0 {
                    alive = false
                } else if tmin < 0.0 {
                    t = 0.0
                }
                if alive and t >= 0.0 and t < best {
                    best = t
                    best_idx = b
                }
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
        state.centre.push((hv & 255) as float * 0.5 - 64.0)
        state.centre.push(((hv >> 8) & 255) as float * 0.5 - 64.0)
        state.centre.push(((hv >> 16) & 255) as float * 0.5 - 64.0)
        state.half.push(0.5 + ((hv >> 24) & 63) as float * 0.25)
        state.half.push(0.5 + ((hv >> 30) & 63) as float * 0.25)
        state.half.push(0.5 + ((hv >> 36) & 63) as float * 0.25)
        // quat_norm(Quat(...)) then basis_from_quat, inlined.
        let qx0 = ((hv >> 42) & 63) as float / 63.0 - 0.5
        let qy0 = ((hv >> 48) & 63) as float / 63.0 - 0.5
        let qz0 = ((hv >> 54) & 63) as float / 63.0 - 0.5
        let qw0 = 0.75
        let ql = sqrt(qx0 * qx0 + qy0 * qy0 + qz0 * qz0 + qw0 * qw0)
        let mut qx = 0.0
        let mut qy = 0.0
        let mut qz = 0.0
        let mut qw = 1.0
        if ql < 1e-9 {
            qx = 0.0
            qy = 0.0
            qz = 0.0
            qw = 1.0
        } else {
            let inv = 1.0 / ql
            qx = qx0 * inv
            qy = qy0 * inv
            qz = qz0 * inv
            qw = qw0 * inv
        }
        let xx = qx * qx
        let yy = qy * qy
        let zz = qz * qz
        let xy = qx * qy
        let xz = qx * qz
        let yz = qy * qz
        let wx = qw * qx
        let wy = qw * qy
        let wz = qw * qz
        state.basis.push(1.0 - 2.0 * (yy + zz))
        state.basis.push(2.0 * (xy - wz))
        state.basis.push(2.0 * (xz + wy))
        state.basis.push(2.0 * (xy + wz))
        state.basis.push(1.0 - 2.0 * (xx + zz))
        state.basis.push(2.0 * (yz - wx))
        state.basis.push(2.0 * (xz - wy))
        state.basis.push(2.0 * (yz + wx))
        state.basis.push(1.0 - 2.0 * (xx + yy))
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
